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

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("seek", "material", "tick", "period"), &OpenRCPaintMotion::seek);
	}

public:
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
