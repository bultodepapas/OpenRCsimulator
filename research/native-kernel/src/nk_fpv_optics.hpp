// CAM-FPV-01e: evaluate one detached display pose without constructing a vehicle kernel.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>

namespace nk::fpv {

inline bool valid_frame(const godot::Transform3D &frame) {
	const auto determinant = frame.basis.determinant();
	return frame.is_finite() && std::isfinite(determinant) && determinant > 0;
}

inline godot::Transform3D invalid_frame() {
	const auto inf = std::numeric_limits<godot::real_t>::infinity();
	return godot::Transform3D(godot::Basis(), godot::Vector3(inf, inf, inf));
}


inline godot::Transform3D compose(const godot::Transform3D &datum, const godot::Transform3D &mount,
		const godot::Basis &joints) {
	if (!valid_frame(datum) || !valid_frame(mount) || !joints.is_finite() || joints.determinant() <= 0 ||
			!(joints.transposed() * joints).is_equal_approx(godot::Basis())) {
		return invalid_frame();
	}
	// Parent scale carries the attachment point. Only rotations carry the optical axes.
	const auto axes = datum.basis.orthonormalized() * mount.basis.orthonormalized() * joints;
	const godot::Transform3D result(axes, datum.xform(mount.origin));
	return valid_frame(result) ? result : invalid_frame();
}

// These wire values match FpvGimbal.Command in the presentation input owner.
enum JointCommand : int64_t { ANGLE, RATE, HOLD };

struct JointAngles {
	double yaw;
	double pitch;
};

inline double step_axis(double angle, int64_t mode, double demand, double positive, double negative,
		double slew, double dt) {
	if (mode == HOLD) {
		return angle;
	}
	if (mode == RATE) {
		const double rate = std::clamp(demand, -slew, slew);
		return std::clamp(angle + rate * dt, -negative, positive);
	}
	const double target = std::clamp(demand, -negative, positive);
	const double delta = target - angle;
	const double travel = slew * dt;
	return std::abs(delta) <= travel ? target : angle + std::copysign(travel, delta);
}

inline bool step_joints(JointAngles &angles, int64_t mode, const godot::Vector2 &demand,
		const godot::Vector2 &positive, const godot::Vector2 &negative, const godot::Vector2 &slew, double dt) {
	if (mode < ANGLE || mode > HOLD || !std::isfinite(dt) || dt <= 0 || !demand.is_finite() ||
			!positive.is_finite() || !negative.is_finite() || !slew.is_finite()) {
		return false;
	}
	const double current[2] = {angles.yaw, angles.pitch};
	const double maximum[2] = {180, 90};
	for (int axis = 0; axis < 2; ++axis) {
		if (!std::isfinite(current[axis]) || positive[axis] < 0 || positive[axis] > maximum[axis] ||
				negative[axis] < 0 || negative[axis] > maximum[axis] || slew[axis] < 0 ||
				(slew[axis] == 0 && (positive[axis] != 0 || negative[axis] != 0)) ||
				current[axis] < -negative[axis] || current[axis] > positive[axis]) {
			return false;
		}
	}
	angles.yaw = step_axis(angles.yaw, mode, demand.x, positive.x, negative.x, slew.x, dt);
	angles.pitch = step_axis(angles.pitch, mode, demand.y, positive.y, negative.y, slew.y, dt);
	return true;
}

} // namespace nk::fpv

class OpenRCNativeFpvOptics : public godot::RefCounted {
	GDCLASS(OpenRCNativeFpvOptics, godot::RefCounted)

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("compose", "datum", "mount", "joints"), &OpenRCNativeFpvOptics::compose);
		godot::ClassDB::bind_method(godot::D_METHOD("step_joints_v1", "yaw", "pitch", "mode", "demand",
				"positive", "negative", "slew", "dt"), &OpenRCNativeFpvOptics::step_joints_v1);
	}

public:
	godot::PackedFloat64Array step_joints_v1(double yaw, double pitch, int64_t mode, const godot::Vector2 &demand,
			const godot::Vector2 &positive, const godot::Vector2 &negative, const godot::Vector2 &slew, double dt) const {
		nk::fpv::JointAngles next{yaw, pitch};
		godot::PackedFloat64Array result;
		if (nk::fpv::step_joints(next, mode, demand, positive, negative, slew, dt)) {
			result.resize(2);
			result.set(0, next.yaw);
			result.set(1, next.pitch);
		}
		return result;
	}

	godot::Transform3D compose(const godot::Transform3D &datum, const godot::Transform3D &mount,
			const godot::Basis &joints) const {
		return nk::fpv::compose(datum, mount, joints);
	}
};
