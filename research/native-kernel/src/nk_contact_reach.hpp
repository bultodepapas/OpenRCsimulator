// NK-5d: conservative contact reach for the session's accepted tick (post_tick contact resolution).
// It never finds a contact. It only proves that none can exist this tick, so the GDScript sweep would
// return "no hit": every box the GDScript sweeps test lies inside one superset box around the tick's
// centre-of-gravity motion, widened by three times a reach radius at least the GDScript one (radius plus a
// rotational chord of at most twice the radius) and by explicit rounding margins.
//
// NK-11d (tight, the default; set_tight(false) restores the box above for A/B on one binary): each bit gets the box of
// the GDScript reject it stands in for, widened only by rounding slack.
// - kSceneryClear (FlightSession._scenery_hit and stage_contact_clear skip SceneryCollision.first_hit[_sampled]):
//   SceneryCollision.contacts returns no contact when no proxy of its bins meets its broad envelope, the centre-of-
//   gravity path widened on every axis by R + chord, R the largest crash-hull point norm (it probes the hull only;
//   gear and propeller reach does not apply) and chord = R (1 - cos(acos(c))) + 1e-9, c = min(|q0.q1|, 1). Bins and
//   broken damage groups only remove proxies, so a box that contains the envelope and meets no proxy implies no contact.
//   Exactly, 1 - cos(acos(c)) = 1 - c on [0, 1]. With the platform acos within a relative 1e-9 and cos within an
//   absolute 1e-12 (libm errors are a few 1e-16), the reference's value is at most (1 - c)(1 + 2.5e-9) + 1e-12, as
//   |cos(x) - cos(acos c)| <= |x - acos c| acos(c)(1 + 1e-9) and acos(c)^2 <= (pi^2 / 4)(1 - c). chord_bound,
//   R' ((1 - c)(1 + 1e-8) + 1e-11) + 2e-9 with R' >= R, exceeds that and the reference's three roundings.
// - kLakeClear (skips LakeCollision.first_hit[_sampled]): its height reject compares the deepest centre plus R plus
//   R (1 - cos 1 deg) + 1e-9 with the threshold, R the largest hull, gear or propeller reach (extra_reach is for these
//   probes); its bank reject tests the centre path widened by R horizontally. One box widened by R' (1 + 1.6e-4) + 1e-6
//   (1 - cos 1 deg = 1.5230e-4) contains both.
// Each radius is the reference's own (the same products and sums in the same order) times 1 + 1e-9 plus 1e-6 m, and
// each box edge moves out by 1e-9 of its magnitude: far above the reference's few roundings.
#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <unordered_map>
#include <vector>

namespace nk {

class ContactReach {
public:
	static constexpr double kCell = 32.0;
	static constexpr int64_t kMaxProxies = 1 << 22;
	static constexpr int64_t kMaxCellsPerProxy = 64;
	static constexpr int64_t kMaxQueryCells = 256;
	static constexpr double kMaxGridCoordinate = 1.0e12; // keeps cell indices far from integer overflow
	static constexpr int kSceneryClear = 1;
	static constexpr int kLakeClear = 2;
	static constexpr double kLakeRotationPad = 1.6e-4; // > 1 - cos(1 degree), LakeCollision's rotational chord factor
	// NK-11d counters: calls, refusals before any box, then per bit: proved (lake: by height or by bank), refused by
	// geometry (a proxy or the lake within the box, or the query too large), not asked (no world, no lake).
	enum Count { kCountCalls, kCountRefused, kCountSceneryClear, kCountSceneryReached, kCountSceneryUnprepared,
		kCountLakeClearHeight, kCountLakeClearBank, kCountLakeReached, kCountLakeAbsent, kCountSize };

	void clear() {
		ready_ = false;
		bounds_.clear();
		grid_.clear();
		large_.clear();
	}

	// bounds: six values per proxy (north min/max, east min/max, down min/max), all finite with min <= max.
	bool prepare(const std::vector<double> &bounds) {
		clear();
		if (bounds.empty() || bounds.size() % 6 != 0 || static_cast<int64_t>(bounds.size() / 6) > kMaxProxies) return false;
		for (double value : bounds) if (!std::isfinite(value)) return false;
		const int32_t count = static_cast<int32_t>(bounds.size() / 6);
		for (int32_t i = 0; i < count; ++i) {
			const double *b = bounds.data() + static_cast<size_t>(i) * 6;
			if (!(b[0] <= b[1]) || !(b[2] <= b[3]) || !(b[4] <= b[5])) return false;
			if (std::fabs(b[0]) > kMaxGridCoordinate || std::fabs(b[1]) > kMaxGridCoordinate ||
					std::fabs(b[2]) > kMaxGridCoordinate || std::fabs(b[3]) > kMaxGridCoordinate) {
				large_.push_back(i); // checked on every query
				continue;
			}
			const int64_t n0 = cell(b[0]), n1 = cell(b[1]), e0 = cell(b[2]), e1 = cell(b[3]);
			// Compare each span before multiplying, so the product cannot overflow.
			if (n1 - n0 >= kMaxCellsPerProxy || e1 - e0 >= kMaxCellsPerProxy || (n1 - n0 + 1) * (e1 - e0 + 1) > kMaxCellsPerProxy) {
				large_.push_back(i);
				continue;
			}
			for (int64_t n = n0; n <= n1; ++n) for (int64_t e = e0; e <= e1; ++e) grid_[key(n, e)].push_back(i);
		}
		bounds_ = bounds;
		ready_ = true;
		return true;
	}

	bool ready() const { return ready_; }
	// NK-11d: kept across clear() and prepare().
	void set_tight(bool tight) { tight_ = tight; }
	bool tight() const { return tight_; }
	int64_t count(int index) const { return index >= 0 && index < kCountSize ? counts_[index] : 0; }
	void reset_counts() {
		for (int64_t &value : counts_) value = 0;
	}

	// previous/candidate: 13-value rigid-body states (position first). hull: body points, three per point.
	// extra_reach: any further probe distance from the centre of gravity (gear contacts, propeller disc).
	// lake_threshold: the GDScript lake reject's highest possible water "down" minus its contact epsilon,
	// or NaN for no lake. lake_bank (NK-6g, optional): LakeCollision._polygon_bounds of the bank, north min/max then
	// east min/max; the sweep's horizontal reject tests its swept probe box against it. Returns
	// kSceneryClear | kLakeClear bits that are proven; 0 on any doubt.
	int reach_clear(const double *previous, const double *candidate, const double *hull, int64_t hull_size,
			double extra_reach, double lake_threshold, const double *lake_bank = nullptr) const {
		++counts_[kCountCalls];
		if (previous == nullptr || candidate == nullptr || hull == nullptr || hull_size <= 0 || hull_size % 3 != 0) return refuse();
		if (!std::isfinite(extra_reach) || extra_reach < 0.0) return refuse();
		double hull_radius = 0.0;
		for (int64_t i = 0; i < hull_size; i += 3) {
			const double r = std::sqrt(hull[i] * hull[i] + hull[i + 1] * hull[i + 1] + hull[i + 2] * hull[i + 2]);
			if (!std::isfinite(r)) return refuse();
			hull_radius = std::max(hull_radius, r);
		}
		const double radius = std::max(extra_reach, hull_radius);
		// At least the GDScript radius, then radius + rotational chord (<= 2 radius + 1e-9) + slack.
		const double reach = radius * (1.0 + 1.0e-9) + 1.0e-6;
		double pad = 3.0 * reach + 1.0e-6;
		double lake_pad = pad;
		if (tight_) {
			// NK-11d: the scenery envelope (hull only) and the lake rejects' box, as proved above.
			const double hull_reach = hull_radius * (1.0 + 1.0e-9) + 1.0e-6;
			const double chord = chord_bound(previous, candidate, hull_reach);
			if (!(chord >= 0.0)) return refuse();
			pad = hull_reach + chord;
			lake_pad = reach * (1.0 + kLakeRotationPad) + 1.0e-6;
		}
		double lo[3], hi[3], lake_lo[3], lake_hi[3];
		for (int axis = 0; axis < 3; ++axis) {
			const double a = previous[axis], b = candidate[axis];
			if (!std::isfinite(a) || !std::isfinite(b)) return refuse();
			lo[axis] = std::min(a, b) - pad;
			hi[axis] = std::max(a, b) + pad;
			const double slack = 1.0e-9 * (std::fabs(lo[axis]) + std::fabs(hi[axis]) + 1.0);
			lo[axis] -= slack;
			hi[axis] += slack;
			if (!std::isfinite(lo[axis]) || !std::isfinite(hi[axis])) return refuse();
			lake_lo[axis] = std::min(a, b) - lake_pad;
			lake_hi[axis] = std::max(a, b) + lake_pad;
			const double lake_slack = 1.0e-9 * (std::fabs(lake_lo[axis]) + std::fabs(lake_hi[axis]) + 1.0);
			lake_lo[axis] -= lake_slack;
			lake_hi[axis] += lake_slack;
			if (!std::isfinite(lake_lo[axis]) || !std::isfinite(lake_hi[axis])) return refuse();
		}
		int mask = 0;
		if (!ready_) {
			++counts_[kCountSceneryUnprepared];
		} else if (scenery_clear(lo, hi)) {
			mask |= kSceneryClear;
			++counts_[kCountSceneryClear];
		} else {
			++counts_[kCountSceneryReached];
		}
		if (!std::isfinite(lake_threshold)) {
			++counts_[kCountLakeAbsent];
		} else if (lake_hi[2] < lake_threshold) {
			mask |= kLakeClear;
			++counts_[kCountLakeClearHeight];
		} else if (lake_bank != nullptr && std::isfinite(lake_bank[0]) && std::isfinite(lake_bank[1]) &&
				std::isfinite(lake_bank[2]) && std::isfinite(lake_bank[3]) && (lake_bank[1] < lake_lo[0] ||
				lake_bank[0] > lake_hi[0] || lake_bank[3] < lake_lo[1] || lake_bank[2] > lake_hi[1])) {
			// NK-6g: the sweep's box (CG path widened by its radius) lies inside lake_lo/lake_hi; missing the bank box
			// misses it too.
			mask |= kLakeClear;
			++counts_[kCountLakeClearBank];
		} else {
			++counts_[kCountLakeReached];
		}
		return mask;
	}

private:
	bool ready_ = false;
	bool tight_ = true; // NK-11d
	mutable int64_t counts_[kCountSize] = {};
	std::vector<double> bounds_;
	std::unordered_map<int64_t, std::vector<int32_t>> grid_;
	std::vector<int32_t> large_;

	static int64_t cell(double value) { return static_cast<int64_t>(std::floor(value / kCell)); }

	int refuse() const {
		++counts_[kCountRefused];
		return 0;
	}

	// NK-11d: at least SceneryCollision._rotational_chord_padding(q0, q1, R) for R <= reach (proof above); -1 for a
	// nonfinite attitude. The dot product is SceneryCollision._dot4's, in its order; a sign flip changes nothing.
	static double chord_bound(const double *previous, const double *candidate, double reach) {
		double dot = 0.0;
		for (int k = 6; k < 10; ++k) dot += previous[k] * candidate[k];
		const double c = std::fabs(dot);
		if (!std::isfinite(c)) return -1.0;
		return reach * ((1.0 - std::min(c, 1.0)) * (1.0 + 1.0e-8) + 1.0e-11) + 2.0e-9;
	}
	// Distinct cells may share a key only far outside the grid range; a shared bucket adds checks, never hides one.
	static int64_t key(int64_t n, int64_t e) {
		return static_cast<int64_t>((static_cast<uint64_t>(n) << 32) ^ static_cast<uint64_t>(static_cast<uint32_t>(e)));
	}

	bool overlaps(int32_t index, const double *lo, const double *hi) const {
		const double *b = bounds_.data() + static_cast<size_t>(index) * 6;
		return b[1] >= lo[0] && b[0] <= hi[0] && b[3] >= lo[1] && b[2] <= hi[1] && b[5] >= lo[2] && b[4] <= hi[2];
	}

	bool scenery_clear(const double *lo, const double *hi) const {
		for (int32_t index : large_) if (overlaps(index, lo, hi)) return false;
		for (int axis = 0; axis < 2; ++axis) {
			if (std::fabs(lo[axis]) > kMaxGridCoordinate || std::fabs(hi[axis]) > kMaxGridCoordinate) return false;
		}
		const int64_t n0 = cell(lo[0]), n1 = cell(hi[0]), e0 = cell(lo[1]), e1 = cell(hi[1]);
		if (n1 < n0 || e1 < e0 || n1 - n0 >= kMaxQueryCells || e1 - e0 >= kMaxQueryCells ||
				(n1 - n0 + 1) * (e1 - e0 + 1) > kMaxQueryCells) return false;
		for (int64_t n = n0; n <= n1; ++n) {
			for (int64_t e = e0; e <= e1; ++e) {
				const auto found = grid_.find(key(n, e));
				if (found == grid_.end()) continue;
				for (int32_t index : found->second) if (overlaps(index, lo, hi)) return false;
			}
		}
		return true;
	}
};

} // namespace nk
