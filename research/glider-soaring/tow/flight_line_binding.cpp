// SG-08/10 research binding. Does not register a flight stage or replace the installed kernel.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>

#include "flight_line.hpp"

namespace {
using godot::Dictionary;
using godot::PackedFloat64Array;

template <size_t N>
PackedFloat64Array pack(const std::array<nk::R, N> &values) {
	PackedFloat64Array result;
	result.resize(N);
	std::copy_n(values.begin(), N, result.ptrw());
	return result;
}

class OpenRCTowLine : public godot::RefCounted {
	GDCLASS(OpenRCTowLine, godot::RefCounted)

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("evaluate", "tug_body", "glider_body",
				"tug_hook_frd", "glider_hook_frd", "length_m", "stiffness_n_m", "damping_ns_m",
				"attached"), &OpenRCTowLine::evaluate);
	}

public:
	Dictionary evaluate(const PackedFloat64Array &tug_body, const PackedFloat64Array &glider_body,
			const PackedFloat64Array &tug_hook_frd, const PackedFloat64Array &glider_hook_frd,
			double length_m, double stiffness_n_m, double damping_ns_m, bool attached) const {
		if (tug_body.size() != nk::kTickBody || glider_body.size() != nk::kTickBody ||
				tug_hook_frd.size() != 3 || glider_hook_frd.size() != 3) return {};
		std::array<nk::R, nk::kTickBody> t, g;
		tow::Vec arm_t, arm_g;
		std::copy_n(tug_body.ptr(), t.size(), t.begin());
		std::copy_n(glider_body.ptr(), g.size(), g.begin());
		std::copy_n(tug_hook_frd.ptr(), arm_t.size(), arm_t.begin());
		std::copy_n(glider_hook_frd.ptr(), arm_g.size(), arm_g.begin());

		tow::Line line;
		if (!tow::evaluate_line(t.data(), g.data(), arm_t, arm_g, length_m, stiffness_n_m,
				damping_ns_m, attached, line)) return {};
		Dictionary out;
		out["a"] = pack(line.hooks[tow::tug].position);
		out["b"] = pack(line.hooks[tow::glider].position);
		out["tug"] = pack(line.loads[tow::tug]);
		out["glider"] = pack(line.loads[tow::glider]);
		out["tension"] = line.tension.v;
		out["length_m"] = length_m;
		out["distance"] = line.distance.v;
		out["rate"] = line.rate.v;
		out["energy"] = line.stored.v;
		out["attached"] = attached;
		return out;
	}
};

void initialize(godot::ModuleInitializationLevel level) {
	if (level == godot::MODULE_INITIALIZATION_LEVEL_SCENE)
		godot::ClassDB::register_class<OpenRCTowLine>();
}

void terminate(godot::ModuleInitializationLevel) {}
} // namespace

extern "C" GDExtensionBool GDE_EXPORT openrc_tow_line_init(
		GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
		GDExtensionInitialization *initialization) {
	godot::GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer(initialize);
	init.register_terminator(terminate);
	init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
