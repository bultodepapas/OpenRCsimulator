// CAM-FPV-01e: evaluate one detached display pose without constructing a vehicle kernel.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/transform3d.hpp>

#include <cmath>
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

} // namespace nk::fpv

class OpenRCNativeFpvOptics : public godot::RefCounted {
	GDCLASS(OpenRCNativeFpvOptics, godot::RefCounted)

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("compose", "datum", "mount", "joints"), &OpenRCNativeFpvOptics::compose);
	}

public:
	godot::Transform3D compose(const godot::Transform3D &datum, const godot::Transform3D &mount,
			const godot::Basis &joints) const {
		return nk::fpv::compose(datum, mount, joints);
	}
};
