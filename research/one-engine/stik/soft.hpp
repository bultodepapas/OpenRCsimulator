// Flat, constant-mass subset of HullContact.terminal and prop_disc_depth.
// Forces still belong to nk::stage_evaluate. These predicates inspect endpoints only.
#pragma once

#include "nk_stage.hpp"

namespace stik {

struct SoftRules {
	nk::Vec3 axis{}, hub{};
	nk::R radius, min_rpm, crush, energy;

	static nk::R depth(const nk::R* s, const nk::Rotation& rotation, const nk::Vec3& arm) {
		return s[2] + rotation[6]*arm[0] + rotation[7]*arm[1] + rotation[8]*arm[2];
	}

	// Grade only new penetrations against the previous velocity and attitude.
	// A point already sliding can still exceed the absolute depth limit.
	int terminal(const nk::R* previous, const nk::R* s, const nk::StageModel& stage, nk::R mass) const {
		const auto& hull = stage.hull;
		if (-s[2] > hull.reach) return -1;
		const auto now = nk::wheel_rotation(s), before = nk::wheel_rotation(previous);
		const nk::R inverse[] = {previous[6],-previous[7],-previous[8],-previous[9]};
		const nk::R up[] = {0.,0.,-1.};
		const auto normal = nk::q_rotate3(inverse, up);
		const nk::Vec3 rates{previous[10],previous[11],previous[12]};
		nk::R worst = 0;
		int hit = -1;
		for (size_t i = 0; i < hull.points.size(); i += 3) {
			const nk::Vec3 arm{hull.points[i],hull.points[i+1],hull.points[i+2]};
			const auto d = depth(s, now, arm);
			if (d <= 0.) continue;
			if (d > crush) return int(i/3);
			if (depth(previous, before, arm) > 0.) continue;
			auto point = nk::cross3(rates, arm);
			for (size_t j = 0; j < 3; ++j) point[j] = previous[3+j]+point[j];
			const auto speed = nk::maxf(0., nk::q_rotate3(previous+6, point.data())[2]);
			const auto angular = nk::cross3(arm, normal);
			const auto product = nk::live_hull_inertia_mul(stage.inverse, angular);
			const auto effective = nk::minf(1./(1./mass + nk::dot3(angular,product)), mass);
			const auto specific = .5*effective*speed*speed/mass;
			if (specific >= energy && specific > worst) {
				worst = specific;
				hit = int(i/3);
			}
		}
		return hit;
	}

	bool strike(const nk::R* s, nk::R rpm) const {
		if (rpm < min_rpm) return false;
		const auto r = nk::wheel_rotation(s);
		nk::Vec3 p{r[6],r[7],r[8]};
		const auto along = nk::dot3(p, axis);
		for (size_t i = 0; i < 3; ++i) p[i] -= along*axis[i];
		const auto length = nk::sqrt_(nk::dot3(p,p));
		auto lowest = hub;
		if (length > 1.e-9)
			for (size_t i = 0; i < 3; ++i) lowest[i] += p[i]*(radius/length);
		return depth(s, r, lowest) > 0.;
	}
};

} // namespace stik
