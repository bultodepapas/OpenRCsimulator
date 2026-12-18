// Render-only GDExtension. Paint samples absolute ticks. Liquid resets on seeks.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>
#include <algorithm>
#include <cmath>

namespace {
using namespace godot;

class OpenRCPaintMotion : public RefCounted {
	GDCLASS(OpenRCPaintMotion, RefCounted)

	const StringName setter{"set_shader_parameter"};
	const StringName uniform{"motion"};
	uint64_t last_material = 0;
	int64_t last_tick = 0;
	int64_t last_period = 0;

	// Render-space, bounded slosh. Never write to the simulation.
	Vector3 previous_velocity, tilt, rate;
	int64_t water_tick = -1;
	double previous_pitch = 0.0;

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("coolant", "velocity", "axis", "tick"), &OpenRCPaintMotion::coolant);
		ClassDB::bind_method(D_METHOD("slosh", "velocity", "tick"), &OpenRCPaintMotion::slosh);
		ClassDB::bind_method(D_METHOD("seek", "material", "tick", "period"), &OpenRCPaintMotion::seek);
	}

public:
	// A damped oscillator driven by changes in world velocity. Integrate only
	// the elapsed accepted ticks. Discard stale history after a seek or stall.
	Vector3 slosh(Vector3 velocity, int64_t tick) {
		const int64_t steps = tick - water_tick;
		if (steps == 0) return tilt;
		if (water_tick < 0 || steps < 0 || steps > 60) {
			tilt = rate = Vector3();
		} else {
			Vector3 drive = (velocity - previous_velocity) * (240.0 / (9.81 * steps));
			drive.y = 0;
			drive = drive.limit_length(0.24);
			for (int64_t i = 0; i < steps; ++i) {
				rate += ((drive - tilt) * 36.0 - rate * 4.8) / 240.0;
				tilt += rate / 240.0;
			}
		}
		previous_velocity = velocity;
		water_tick = tick;
		return tilt;
	}

	// Critical Mass: horizontal surface slopes and their rates in world XZ.
	// The long surge and short transverse mode have different restoring forces.
	// The values approximate g*k*tanh(k*depth) for this hull, with visual damping.
	Vector4 coolant(Vector3 velocity, Vector3 axis, int64_t tick) {
		const int64_t steps = tick - water_tick;
		if (steps == 0) return Vector4(tilt.x, tilt.z, rate.x, rate.z);
		if (water_tick < 0 || steps < 0 || steps > 60) {
			tilt = rate = Vector3();
		} else {
			Vector3 a = (velocity - previous_velocity) * (240.0 / steps);
			const double gravity = std::clamp(9.81 + a.y, 3.0, 18.0);
			a.y = 0;
			const Vector3 drive = (a / gravity).limit_length(0.36);
			const Vector3 longitudinal(axis.x, 0, axis.z);
			// A pitching wall carries some liquid with it. Fade the long mode
			// as the shaft approaches vertical, without a singular projection.
			const Vector3 carry = longitudinal * (0.32 * (axis.y - previous_pitch) / steps);
			for (int64_t i = 0; i < steps; ++i) {
				const Vector3 error = drive - tilt;
				const Vector3 correction = rate * 2.6 - error * 31.0;
				rate += (error * 34.0 - rate * 4.0 +
						longitudinal * longitudinal.dot(correction)) / 240.0;
				tilt = (tilt + rate / 240.0 - carry).limit_length(0.48);
			}
		}
		previous_velocity = velocity;
		previous_pitch = axis.y;
		water_tick = tick;
		return Vector4(tilt.x, tilt.z, rate.x, rate.z);
	}

	// Unit rotor for ribbon displacement, counter-current and a travelling crest.
	bool seek(Object *material, int64_t tick, int64_t period) {
		if (!material || period <= 0) return false;
		const uint64_t id = material->get_instance_id();
		if (last_material == id && last_tick == tick && last_period == period) return false;
		last_material = id;
		last_tick = tick;
		last_period = period;
		const double u = double(tick % period) / double(period);
		const double angle = 6.283185307179586 * u;
		const double x = std::cos(angle), y = std::sin(angle);
		// Twice per loop the leading edge accelerates, then hangs at the turn.
		const double cross = 2.0 * x * y;
		const double travel = u + 0.055 * cross;
		material->call(setter, uniform, Vector4(x, y, cross, travel - std::floor(travel)));
		return true;
	}
};

void initialize(ModuleInitializationLevel level) {
	if (level == MODULE_INITIALIZATION_LEVEL_SCENE) ClassDB::register_class<OpenRCPaintMotion>();
}
void terminate(ModuleInitializationLevel) {}
} // namespace

extern "C" GDExtensionBool GDE_EXPORT openrc_paint_motion_init(
		GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
		GDExtensionInitialization *initialization) {
	godot::GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer(initialize);
	init.register_terminator(terminate);
	init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
