// RCB-03. Matching reference and cell layout in app/physics/boat/model.gd.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <algorithm>
#include <cmath>

namespace godot {
class OpenRCBoatHull : public RefCounted {
	GDCLASS(OpenRCBoatHull, RefCounted)

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("slide", "vn", "ve", "spin", "dt"), &OpenRCBoatHull::slide);
		ClassDB::bind_method(D_METHOD("wake_sample", "body", "plane", "wash"), &OpenRCBoatHull::wake_sample);
		ClassDB::bind_method(D_METHOD("hull_loads", "body", "plane", "cells", "damage"), &OpenRCBoatHull::hull_loads, DEFVAL(0.0));
	}

	// The transom is linear from keel to chine. Clip each half separately,
	// including the one-sided cut possible with a dry keel at high heel.
	static double wet_span(double keel, double chine) {
		if (keel <= 0.0 && chine <= 0.0) return 0.0;
		if (keel >= 0.0 && chine >= 0.0) return 1.0;
		return std::max(keel, chine) / std::abs(keel - chine);
	}

public:
	// RCB-06. Same finite stop as impact.gd. The hull cannot reverse
	// under dry friction when its stopping time is shorter than one tick.
	PackedFloat64Array slide(double vn, double ve, double spin, double dt) const {
		const double speed = std::sqrt(vn*vn + ve*ve);
		const double drag = 5.4 + 1.5*speed;
		const double moving = std::min(dt, speed / drag);
		const double gain = speed > 0.0 ? std::max(0.0, 1.0 - dt*drag/speed) : 0.0;
		const double travel = 0.5*(1.0 + gain)*moving;
		PackedFloat64Array result;
		result.resize(5);
		auto *v = result.ptrw();
		v[0] = vn*travel;
		v[1] = ve*travel;
		v[2] = vn*gain;
		v[3] = ve*gain;
		v[4] = spin / (1.0 + dt*9.0);
		return result;
	}

	// Render-only observation. Transform the transom point and the horizontal forward
	// axis directly from the accepted body. No scene transform is read by physics.
	PackedFloat64Array wake_sample(const PackedFloat64Array &body, const PackedFloat64Array &plane, double wash) const {
		if (body.size() != 13 || plane.size() != 8 || !std::isfinite(plane[0])) return {};
		const auto *b = body.ptr();
		const double w = b[6], x = b[7], y = b[8], z = b[9];
		const double fn = 1.0 - 2.0 * (y*y + z*z), fe = 2.0 * (x*y + w*z);
		const double dn = 2.0 * (x*z + w*y), de = 2.0 * (y*z - w*x), dd = 1.0 - 2.0 * (x*x + y*y);
		const auto *s = plane.ptr();
		const double depth = s[0] - 0.1472*s[1] + 0.034*s[3];
		const double edge = depth - 0.0675 * 0.3249196962329063 * s[3];
		const double port = wet_span(depth, edge - 0.0675*s[2]);
		const double starboard = wet_span(depth, edge + 0.0675*s[2]);
		const double contact = std::max(port, starboard);
		const double u = b[3] + 0.034*b[11];
		const double v = b[4] - 0.1472*b[12] - 0.034*b[10];
		const double h = b[5] + 0.1472*b[11];
		const double vertical = u*s[4] + v*s[5] + h*s[6];
		const double speed = contact > 0.0 ? std::sqrt(std::max(0.0, u*u + v*v + h*h - vertical*vertical)) : 0.0;
		if (dd <= 0.0 || fn*fn + fe*fe < 0.01 || (speed < 0.12 && wash < 0.025)) return {};
		const double closing = u*s[1] + v*s[2] + h*s[3] - s[7];
		PackedFloat64Array sample;
		sample.resize(9);
		auto *out = sample.ptrw();
		out[0] = b[0] - 0.1472*fn + 0.034*dn;
		out[1] = b[1] - 0.1472*fe + 0.034*de;
		out[2] = fn;
		out[3] = fe;
		out[4] = speed;
		out[5] = b[2] - 0.1472*s[4] + 0.034*s[6] - depth;
		out[6] = port;
		out[7] = starboard;
		out[8] = std::clamp((closing - 0.25) / 1.5, 0.0, 1.0);
		return sample;
	}

	PackedFloat64Array hull_loads(const PackedFloat64Array &body, const PackedFloat64Array &plane,
			const PackedFloat64Array &cells, double damage) const {
		if (body.size() != 13 || plane.size() != 8 || !cells.size() || cells.size() % 6) return {};
		const auto *b = body.ptr(), *s = plane.ptr(), *c = cells.ptr();
		const double u = b[3], v = b[4], w = b[5], p = b[10], q = b[11], r = b[12];
		const double dx = s[4], dy = s[5], dz = s[6];
		// RCB-03. Same planing law and pressure distribution as model.gd.
		const double lift_scale = 499.0 * 0.37 * std::max(0.0, dz);
		double middle = 0.0, slope = 0.0, share = 4.0;
		double sum = 0.0, first = 0.0, second = 0.0;
		for (int64_t i = 0; i < cells.size(); i += 6) {
			const double h = s[0] + c[i] * s[1] + c[i+1] * s[2];
			const double hb = h + c[i+2] * s[3], ht = h + c[i+3] * s[3];
			if (std::max(hb, ht) <= 0.0) continue;
			const double depth = std::min(hb, ht) < 0.0 ? std::max(hb, ht) / std::abs(s[3]) : c[i+2] - c[i+3];
			const double wet = c[i+4] * std::min(1.0, depth / 0.012);
			sum += wet;
			first += wet * c[i];
			second += wet * c[i] * c[i];
		}
		if (sum > 0.0) {
			middle = first / sum;
			const double spread = std::max(0.0, second / sum - middle * middle);
			slope = 1.0 / std::sqrt(12.0 * (spread + 0.0001));
			share = 1.0 / (0.25 + spread * slope * slope);
		}
		const double resistance = 2.0 * (1.0 + damage);
		PackedFloat64Array result;
		result.resize(6);
		auto *loads = result.ptrw();
		std::fill_n(loads, 6, 0.0);
		for (int64_t i = 0; i < cells.size(); i += 6) {
			const double x = c[i], y = c[i+1], bottom = c[i+2], top = c[i+3], area = c[i+4], rise = c[i+5];
			const double h = s[0] + x * s[1] + y * s[2];
			const double hb = h + bottom * s[3], ht = h + top * s[3];
			if (std::max(hb, ht) <= 0.0) continue;
			const double depth = std::min(hb, ht) < 0.0 ? std::max(hb, ht) / std::abs(s[3]) : bottom - top;
			const double z = s[3] > 0.0 ? bottom - 0.5 * depth : top + 0.5 * depth;
			const double wet = area * std::min(1.0, depth / 0.012);
			const double vx = u + q * z - r * y - dx * s[7];
			const double vy = v + r * x - p * z - dy * s[7];
			const double vz = w + p * y - q * x - dz * s[7];
			const double heave = vx * dx + vy * dy + vz * dz;
			const double up = 998.0 * 9.80665 * area * depth + wet * heave * (690.0 + 260.0 * std::max(0.0, heave));
			// Pressure acts normal to the bottom and only against entry: no positive work.
			const double shape = 0.5 + (x - middle) * slope;
			const double pressure = share * shape * shape;
			const double entry = vz + rise * vx;
			const double lift = vx > 0.0 && entry > 0.0
				? lift_scale * pressure * wet * vx * std::min(entry, 0.30 * vx) : 0.0;
			const double ax = -up * dx - wet * vx * (0.9 + resistance * std::abs(vx)) - lift * rise;
			const double ay = -up * dy - wet * vy * (95.0 + 110.0 * pressure * std::abs(vx) + 420.0 * std::abs(vy));
			const double az = -up * dz - lift;
			loads[0] += ax;
			loads[1] += ay;
			loads[2] += az;
			loads[3] += y * az - z * ay;
			loads[4] += z * ax - x * az;
			loads[5] += x * ay - y * ax;
		}
		return result;
	}
};
} // namespace godot

extern "C" GDExtensionBool GDE_EXPORT openrc_boat_init(GDExtensionInterfaceGetProcAddress proc,
		GDExtensionClassLibraryPtr library, GDExtensionInitialization *info) {
	using namespace godot;
	GDExtensionBinding::InitObject init(proc, library, info);
	init.register_initializer([](ModuleInitializationLevel level) {
		if (level == MODULE_INITIALIZATION_LEVEL_SCENE) ClassDB::register_class<OpenRCBoatHull>();
	});
	init.register_terminator([](ModuleInitializationLevel) {});
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
