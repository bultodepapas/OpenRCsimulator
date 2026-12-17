// Render-only GDExtension. Sample absolute ticks so a replay seek needs no history.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>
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

protected:
	static void _bind_methods() {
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
