// NK-11 D1: the weather and configuration guards in one call (OpenRCNativeKernel::guards_match).
//
// The answer is exactly weather_guard_matches(session) && configuration_guard_matches(session). When both guards are
// prepared for the same owners (shared() at preparation), the weather guard's opening check proves the configuration
// guard's: the same session (ObjectDB) and simulation instances, the session's `sim`, the session, simulation, model
// and environment scripts, `sim.model` and `session.environment`, and the aux size. The configuration guard then runs
// only its remaining layout checks and its watches, in its own order, after the weather guard. Every check is a
// property read without side effects (no guarded property has a getter), so skipping a repeated one changes no
// answer. Otherwise the two guards run unchanged, in today's order.
#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/variant.hpp>

#include "nk_configuration_guard.hpp"
#include "nk_weather_guard.hpp"

namespace nk {

struct GuardPair {
	static bool same(const godot::Variant &a, const godot::Variant &b) {
		return a.get_type() == b.get_type() && godot::UtilityFunctions::is_same(a, b);
	}

	// Whether the weather guard's opening check proves the configuration guard's. Both guards are immutable between
	// preparations, so the kernel computes this once after each.
	static bool shared(const WeatherGuard &weather, const ConfigurationGuard &configuration) {
		return weather.ready_ && configuration.ready_ && weather.session_id_ == configuration.session_id_ &&
				weather.sim_id_ == configuration.sim_id_ && same(weather.session_script_, configuration.session_script_) &&
				same(weather.sim_script_, configuration.sim_script_) && same(weather.model_, configuration.vehicle_) &&
				same(weather.model_script_, configuration.vehicle_script_) && same(weather.environment_, configuration.environment_) &&
				same(weather.environment_script_, configuration.environment_script_) && weather.aux_size_ == configuration.aux_size_;
	}

	// `leaf_refs`: the configuration guard compares its held packed leaves without their parent lookup (Watch::held);
	// the answer is the same.
	static bool matches(bool shared, const WeatherGuard &weather, const ConfigurationGuard &configuration, godot::Object *session,
			bool leaf_refs = false) {
		if (!shared) return weather.weather_guard_matches(session) && configuration.matches(session, true, leaf_refs);
		if (!weather.weather_guard_matches(session)) return false;
		godot::Object *sim = godot::ObjectDB::get_instance(configuration.sim_id_); // non-null: the weather guard found it
		return configuration.layout_and_watches_match(session, sim, true, true, leaf_refs);
	}
};

} // namespace nk
