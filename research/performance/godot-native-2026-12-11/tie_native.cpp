// NK-6d. Historical report-time witness using the production solver with synthetic linear rates.
#include <array>
#include <cmath>
#include <cstdio>
#include <stdexcept>

#include "nk_tick.hpp"

namespace {
using nk::R;
using nk::ResourceEvent;
using nk::ResourceSurface;
constexpr double base = 0.5;
constexpr double u = 0x1p-53;
constexpr int rpm = nk::kTickBody, fuel = rpm + 1, mode = rpm + 18;
constexpr int stopped = rpm + 19, count = stopped + 1; // Extra latch owned by the test.

void require(bool ok, const char *message) {
	if (!ok) throw std::runtime_error(message);
}

bool rates(const R *s, R, R *rate) {
	std::fill_n(rate, count, R(0.0));
	if (s[stopped].v == 0.0) rate[rpm] = -1.0;
	if (s[mode].v == 1.0) rate[fuel] = -1.0;
	return true;
}

bool project(const ResourceEvent &event, const std::vector<R> &s, R, std::vector<R> &out, int &) {
	out = s;
	if (event.surface == ResourceSurface::RotorStop) {
		out[rpm] = 0.0;
		out[stopped] = 1.0;
		return s[stopped].v == 0.0;
	}
	out[fuel] = 0.0;
	out[mode] = 0.0;
	return s[mode].v == 1.0;
}

struct Pair {
	// In report order. Fields are the surface index, published time relative to base,
	// signed analytical error, bracket width and signed residual divided by unit slope.
	std::array<std::array<double, 5>, 2> rows{};
	int outside = 0;
};

Pair run(int gap, bool prefer_b, bool reverse) {
	const double targets[] = {base, base + gap * u};
	std::array<R, count> state{};
	state[nk::kTickAtt] = 1.0;
	state[rpm] = targets[0];
	state[fuel] = targets[1];
	state[mode] = 1.0; // Main tank, no feed line inventory or unusable reserve.
	ResourceEvent a, b;
	a.id = "rotor_stop";
	a.unit = "rpm";
	a.priority = prefer_b ? 10 : 0;
	a.surface = ResourceSurface::RotorStop;
	b.id = "main_tank_unusable";
	b.unit = "kg";
	b.priority = prefer_b ? 0 : 10;
	b.surface = ResourceSurface::MainTankUnusable;
	b.has_enabled = true;
	std::vector<ResourceEvent> events{a, b};
	if (reverse) std::reverse(events.begin(), events.end());
	for (int i = 0; i < 2; ++i) events[i].index = i;

	nk::ResourceGlowLayout layout;
	nk::TickRk4Scratch scratch;
	scratch.size(count);
	std::vector<R> out;
	std::vector<nk::ResourceReport> reports;
	bool ok = false;
	auto status = nk::resource_advance(state.data(), count, 0.0, 1.0, rates, nullptr,
			events, layout, project, ok, out, reports, scratch);
	require(status == nk::TickStatus::Ok && ok && reports.size() == 2 && out.size() == count, "advance");
	require(out[stopped].v == 1.0 && out[mode].v == 0.0 && out[rpm].v == 0.0 && out[fuel].v == 0.0,
			"projections");
	const bool tied = gap * u <= nk::kResourceTimeTol;
	const int first = prefer_b && tied ? 1 : 0;
	Pair pair;
	for (int i = 0; i < 2; ++i) {
		const auto &r = reports[i];
		const int id = i == 0 ? first : 1 - first;
		require(r.event && r.event->id == (id == 0 ? a.id : b.id), "order");
		const double at = r.time_s.v, width = r.time_error.v, residual = r.residual.v;
		const double error = at - targets[id];
		require(std::isfinite(at) && width >= 0.0 && width <= nk::kResourceTimeTol &&
				std::abs(residual) <= r.event->tolerance.v, "report bounds");
		// RK4 uses (dt / 6) * (-6). Test the timestamps and the state residual independently.
		require(std::abs(at - targets[tied ? first : id]) <= u, "timestamp");
		require(std::abs(residual + error) <= 2.0 * u, "linear residual");
		if (std::abs(error) > width) ++pair.outside;
		pair.rows[i] = {double(id), (at - base) / u, error / u, width / u, residual / u};
	}
	return pair;
}
} // namespace

int main() {
	int cases = 0, outside = 0;
	for (int gap : {0, 2048, 6755, 9007, 9008}) {
		for (bool prefer_b : {false, true}) {
			const auto forward = run(gap, prefer_b, false);
			const auto reverse = run(gap, prefer_b, true);
			require(forward.rows == reverse.rows, "declaration order");
			require(forward.outside == (gap == 6755 || gap == 9007 ? 1 : 0), "historical result changed");
			std::printf("TIE_NATIVE_PAIR gap=%d prefer=%c", gap, prefer_b ? 'B' : 'A');
			for (auto r : forward.rows)
				std::printf(" [%c,%.17g,%.17g,%.17g,%.17g]", r[0] == 0.0 ? 'A' : 'B', r[1], r[2], r[3], r[4]);
			std::printf("\n");
			cases += 2;
			outside += forward.outside + reverse.outside;
		}
	}
	std::printf("TIE_NATIVE_DONE cases=%d reports=%d outside_width=%d\n", cases, cases * 2, outside);
}
