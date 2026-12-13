// SC-BAL-02. Two-slot fixture for the locked, surveyed Club reference view.
// The host supplies a fresh certificate on each accepted tick and revokes it on
// any camera, field or weather change. No receipt is inferred from point wind.
#pragma once

#include "ambient_balloon.hpp"
#include <array>
#include <limits>

namespace ambient_balloon {

struct TransferClearance {
	uint64_t field = 0, weather = 0, view = 0;
	int64_t through_tick = -1; // Inclusive horizon, including solo departure and presentation drain.
	int far_slots = 0;
	bool fixed_reference = false;
};

struct TransferSlot {
	uint64_t id = 0;
	int skin = 0;
	Pose pose{};
};

class TransferDirector {
	static constexpr int64_t first_start = 110720;
	static constexpr int64_t period = 150720;
	static constexpr int64_t blend = 7680;
	static constexpr int64_t drain = 12;
	static constexpr int64_t reserve_lead = 1200;
	static constexpr int64_t full_pass = period + blend + drain;
	// Leave ample headroom for signed deadlines. The native host caps absolute
	// tickets at 2^48. The additional bound also protects standalone callers.
	static constexpr int64_t max_tick = std::numeric_limits<int64_t>::max() - 2 * full_pass;
	std::array<Director, 2> motion_{};
	std::array<uint64_t, 2> ids_{};
	std::array<int, 6> skins_{{0, 1, 2, 3, 4, 5}};
	TransferClearance owner_{};
	uint64_t motion_seed_ = 0;
	int lead_ = 0, override_ = -1;
	int64_t last_ = -1, start_ = 0, exit_ = 0;
	bool reserved_ = false, visible_ = false;

	static uint64_t next_random(uint64_t &state) {
		uint64_t h = (state += UINT64_C(0x9e3779b97f4a7c15));
		h = (h ^ (h >> 30)) * UINT64_C(0xbf58476d1ce4e5b9);
		h = (h ^ (h >> 27)) * UINT64_C(0x94d049bb133111eb);
		return h ^ (h >> 31);
	}

	int skin_for(uint64_t id) const { return override_ < 0 ? skins_[(id - 1) % skins_.size()] : override_; }

	bool fixed_view(const TransferClearance &c) const {
		return c.fixed_reference && c.view == owner_.view && c.far_slots >= 1;
	}

	bool transfer_certified(const TransferClearance &c) const {
		return fixed_view(c) && c.far_slots >= 2 && c.through_tick >= start_ + full_pass;
	}

	bool stop() {
		ids_ = {};
		visible_ = reserved_ = false;
		return false;
	}

  public:
	bool bind(int64_t tick, uint64_t seed, int skin, const AirSample &air, const TransferClearance &c) {
		*this = TransferDirector{};
		if (tick < 0 || tick > max_tick || c.field == 0 || c.weather == 0 || c.view == 0 || !c.fixed_reference ||
			c.far_slots < 1 || skin < -1 || skin > 5 || c.through_tick < tick + first_start + blend + drain ||
			!(std::abs(air.wind_e + 1.5) <= 1e-8))
			return false;
		motion_seed_ = seed;
		for (unsigned i = 5; i > 0; --i)
			std::swap(skins_[i], skins_[next_random(seed) % (i + 1)]);
		override_ = skin;
		if (!motion_[0].bind(tick, motion_seed_, skin_for(1), air, Entry::transfer_lead))
			return false;
		ids_[0] = 1;
		last_ = tick;
		start_ = tick + first_start;
		exit_ = start_ + blend + drain;
		owner_ = c;
		visible_ = true;
		reserved_ = transfer_certified(c);
		return true;
	}

	template <typename Sampler> bool accept(int64_t tick, const TransferClearance &c, Sampler &&sample) {
		if (ids_[lead_] == 0)
			return false;
		if (tick < last_ || tick - last_ > 1 || tick > max_tick || c.field != owner_.field ||
			c.weather != owner_.weather || c.through_tick < exit_)
			return stop();
		const bool same_tick = tick == last_;
		last_ = tick;
		visible_ = fixed_view(c);
		const int incoming = 1 - lead_;
		// Revocation never changes the lead's path, burner or exit. Even a
		// same-tick camera cut revokes a queued/admitted successor.
		if (!transfer_certified(c)) {
			reserved_ = false;
			ids_[incoming] = 0;
		} else if (tick <= start_ - reserve_lead) {
			reserved_ = true;
		}
		if (same_tick)
			return true;
		const bool lead_alive = motion_[lead_].accept(tick, sample);
		if (!lead_alive && tick != exit_)
			return stop();
		if (ids_[incoming]) {
			if (!motion_[incoming].accept(tick, sample))
				ids_[incoming] = 0;
		} else if (tick == start_ && reserved_) {
			const uint64_t next_id = ids_[lead_] + 1;
			const AirSample air = sample(520.0, 495.0, -105.0, tick);
			if (motion_[incoming].bind(tick, motion_seed_ + next_id, skin_for(next_id), air, Entry::transfer_successor))
				ids_[incoming] = next_id;
		}
		if (!lead_alive) {
			ids_[lead_] = 0;
			if (ids_[incoming] == 0)
				return stop();
			lead_ = incoming;
			start_ += period;
			exit_ = start_ + blend + drain;
			reserved_ = transfer_certified(c);
		}
		return true;
	}

	// Slots keep physical indices and integer identities until retirement; zero
	// coverage costs zero draws. Rendering never advances or reserves a pass.
	std::array<TransferSlot, 2> present(double fraction, double sun_elevation = -4.0,
									   bool reduced_flashes = false) const {
		std::array<TransferSlot, 2> out{};
		if (!(fraction >= 0.0 && fraction <= 1.0))
			return out;
		for (int i = 0; i < 2; ++i) {
			if (!ids_[i])
				continue;
			out[i] = {ids_[i], motion_[i].skin(), motion_[i].present(fraction, sun_elevation, reduced_flashes)};
			if (!visible_)
				out[i].pose.coverage = 0.0;
		}
		const int incoming = 1 - lead_;
		if (visible_ && ids_[incoming]) {
			const double t = std::clamp((double(last_ - start_ - drain) + fraction) / double(blend), 0.0, 1.0);
			const double entering = t * t * (3.0 - 2.0 * t);
			// Preserve a slot's own vertical clearance fade during the overlap.
			out[incoming].pose.coverage = std::min(out[incoming].pose.coverage, entering);
			out[lead_].pose.coverage = std::min(out[lead_].pose.coverage, 1.0 - entering);
		}
		return out;
	}
};

} // namespace ambient_balloon
