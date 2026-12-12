// NK-3 weather provider ownership guard. The stage uses no reference callbacks;
// this guard only checks that its once-validated source objects and inputs still
// match. prepare_weather_guard builds all watch records; weather_guard_matches
// performs no configuration construction, decoding, hashing, serialization or
// weather evaluation. The session and simulation Nodes are held by ObjectID,
// so their native stage owner cannot create a reference cycle.
#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <initializer_list>
#include <string>
#include <utility>

#include "nk_guard_plan.hpp"
#include "nk_guard_profile.hpp"
#include <vector>

namespace nk {

class WeatherGuard {
	friend struct GuardPair; // NK-11 D1 (nk_guard_pair.hpp)
	using Variant = godot::Variant;
	using Object = godot::Object;
	using Dictionary = godot::Dictionary;
	using Array = godot::Array;
	using StringName = godot::StringName;

	// Property, dictionary entry, and array entry point to an already-owned
	// parent. A container record also pins identity and its initial size.
	enum class Parent { Property, DictionaryEntry, ArrayEntry };
	struct Watch {
		Parent source = Parent::Property;
		Variant parent;
		StringName property;
		Variant key;
		int64_t index = 0;
		Variant expected;
		int64_t container_size = -1;
	};
	static constexpr std::size_t kMaxWatches = 65536;
	static constexpr int kMaxDepth = 32;

	bool ready_ = false;
	bool helicopter_ = false;
	uint64_t session_id_ = 0;
	uint64_t sim_id_ = 0;
	Variant session_script_;
	Variant sim_script_;
	Variant model_;
	Variant model_script_;
	Variant environment_;
	Variant environment_script_;
	Variant field_;
	Variant field_script_;
	Variant spatial_;
	Variant spatial_script_;
	Variant thermal_;
	Variant thermal_script_;
	Variant turbulence_;
	double fixed_dt_ = 0.0;
	double dt_ = 0.0;
	int64_t physics_rate_ = 0;
	uint64_t engine_id_ = 0;
	int64_t aux_size_ = 0;
	int64_t turbulence_aux_index_ = -1;
	std::vector<Watch> watches_;
	// NK-5h per-tick plan (see nk_configuration_guard.hpp): property watches and the nested watches engine equality
	// cannot settle, then one engine deep equality per property container against its preparation snapshot.
	bool plan_ready_ = false;
	std::vector<std::size_t> plan_watches_;
	std::vector<std::pair<std::size_t, Variant>> plan_snapshots_;
	// NK-11i (owner decision, 2026-12-03): NativeStage freezes the live providers' containers once the kernel accepted
	// the stage (NativeWeather.freeze_providers). With frozen_rule_ the plan proves a root that is read-only all the
	// way down by its identity, as ConfigurationGuard does since NK-6p; off, every root keeps its deep snapshot.
	// frozen_rule_ survives preparation (set_frozen_rule). Preparation builds both plans, so switching never reads live
	// state: the other one waits in other_*. The counts describe the active plan; the counters its passes.
	bool frozen_rule_ = true;
	int64_t frozen_available_ = 0; // property roots read-only all the way down
	int64_t plan_frozen_roots_ = 0; // of those, proved by identity (0 with the rule off)
	std::vector<std::size_t> other_watches_;
	std::vector<std::pair<std::size_t, Variant>> other_snapshots_;
	int64_t other_frozen_roots_ = 0;
	mutable int64_t frozen_passes_ = 0; // plan passes that proved a root by identity
	mutable int64_t frozen_eligible_ = 0; // plan passes with a frozen root available, rule on or off

	// Interned once with the guard, never manufactured during the tick check.
	StringName p_session_ = "session";
	StringName p_sim_ = "sim";
	StringName p_model_ = "model";
	StringName p_environment_ = "environment";
	StringName p_weather_ = "weather";
	StringName p_spatial_ = "_spatial";
	StringName p_thermal_ = "_thermal_field";
	StringName p_turbulence_ = "turbulence";
	StringName p_fixed_dt_ = "_fixed_dt";
	StringName p_physics_rate_ = "physics_ticks_per_second";
	StringName p_aux_ = "aux";
	StringName p_turbulence_index_ = "_turbulence_aux_index";
	StringName p_pending_ = "_weather_pending_reset";
	StringName p_ready_to_fly_ = "_ready_to_fly";

	static bool same_bits(double a, double b) { return std::memcmp(&a, &b, sizeof(double)) == 0; }

	template <typename P, typename T>
	static bool same_packed(const Variant &a, const Variant &b) {
		const P left = a;
		const P right = b;
		return left.size() == right.size() && (left.size() == 0 ||
				std::memcmp(left.ptr(), right.ptr(), static_cast<std::size_t>(left.size()) * sizeof(T)) == 0);
	}

	// Types are checked before values, and signed zero/NaN payloads remain
	// significant. Configurations have bounded trees of only these types.
	static bool same_scalar(const Variant &a, const Variant &b) {
		if (a.get_type() != b.get_type()) return false;
		switch (a.get_type()) {
			case Variant::NIL:
			case Variant::BOOL:
			case Variant::INT:
			case Variant::STRING:
			case Variant::STRING_NAME:
				return a == b;
			case Variant::FLOAT:
				return same_bits(static_cast<double>(a), static_cast<double>(b));
			case Variant::PACKED_FLOAT64_ARRAY:
				return same_packed<godot::PackedFloat64Array, double>(a, b);
			case Variant::PACKED_FLOAT32_ARRAY:
				return same_packed<godot::PackedFloat32Array, float>(a, b);
			case Variant::PACKED_INT64_ARRAY:
				return same_packed<godot::PackedInt64Array, int64_t>(a, b);
			case Variant::PACKED_INT32_ARRAY:
				return same_packed<godot::PackedInt32Array, int32_t>(a, b);
			case Variant::PACKED_BYTE_ARRAY:
				return same_packed<godot::PackedByteArray, uint8_t>(a, b);
			case Variant::PACKED_STRING_ARRAY:
				return a == b;
			default:
				return false;
		}
	}

	static Variant detached_scalar(const Variant &value) {
		switch (value.get_type()) {
			case Variant::PACKED_FLOAT64_ARRAY: return godot::PackedFloat64Array(value).duplicate();
			case Variant::PACKED_FLOAT32_ARRAY: return godot::PackedFloat32Array(value).duplicate();
			case Variant::PACKED_INT64_ARRAY: return godot::PackedInt64Array(value).duplicate();
			case Variant::PACKED_INT32_ARRAY: return godot::PackedInt32Array(value).duplicate();
			case Variant::PACKED_BYTE_ARRAY: return godot::PackedByteArray(value).duplicate();
			default: return value;
		}
	}

	static bool container(const Variant &value) {
		return value.get_type() == Variant::DICTIONARY || value.get_type() == Variant::ARRAY;
	}

	static int64_t container_size(const Variant &value) {
		if (value.get_type() == Variant::DICTIONARY) return Dictionary(value).size();
		if (value.get_type() == Variant::ARRAY) return Array(value).size();
		return -1;
	}

	// Construct watchers from the real live object and detached GDScript
	// baseline. Reject any mismatch at preparation, including malformed types,
	// omitted keys, and differing signed zeros. The guard freezes nothing (NativeStage does).
	bool append_watch(Watch watch, const Variant &live, const Variant &expected, int depth) {
		if (depth > kMaxDepth || watches_.size() >= kMaxWatches || live.get_type() != expected.get_type()) return false;
		if (!container(live)) {
			if (!same_scalar(live, expected)) return false;
			watch.expected = detached_scalar(expected);
			watches_.push_back(std::move(watch));
			return true;
		}
		const int64_t size = container_size(live);
		if (size < 0 || size != container_size(expected) || static_cast<std::size_t>(size) > kMaxWatches) return false;
		watch.expected = live; // exact live reference, not the detached content
		watch.container_size = size;
		watches_.push_back(std::move(watch));
		if (live.get_type() == Variant::DICTIONARY) {
			const Dictionary current = live;
			const Dictionary saved = expected;
			const Array keys = saved.keys(); // preparation only
			for (int64_t i = 0; i < keys.size(); ++i) {
				const Variant key = keys[i];
				if (!current.has(key)) return false;
				Watch child;
				child.source = Parent::DictionaryEntry;
				child.parent = live;
				child.key = key;
				if (!append_watch(std::move(child), current[key], saved[key], depth + 1)) return false;
			}
		} else {
			const Array current = live;
			const Array saved = expected;
			for (int64_t i = 0; i < size; ++i) {
				Watch child;
				child.source = Parent::ArrayEntry;
				child.parent = live;
				child.index = i;
				if (!append_watch(std::move(child), current[i], saved[i], depth + 1)) return false;
			}
		}
		return true;
	}

	bool append_fields(const Variant &provider, const Variant &values,
			std::initializer_list<const char *> names) {
		if (provider.get_type() != Variant::OBJECT || values.get_type() != Variant::DICTIONARY) return false;
		Object *object = provider;
		const Dictionary saved = values;
		if (!object || saved.size() != static_cast<int64_t>(names.size())) return false;
		for (const char *name : names) {
			const godot::String key(name);
			if (!saved.has(key)) return false;
			Watch watch;
			watch.source = Parent::Property;
			watch.parent = provider; // Variant keeps RefCounted provider alive
			watch.property = StringName(name);
			if (!append_watch(std::move(watch), object->get(StringName(name)), saved[key], 0)) return false;
		}
		return true;
	}

	bool watch_matches(const Watch &watch) const {
		Variant current;
		switch (watch.source) {
			case Parent::Property: {
				Object *provider = watch.parent;
				if (!provider) return false;
				current = provider->get(watch.property);
				break;
			}
			case Parent::DictionaryEntry: {
				const Dictionary parent = watch.parent;
				// Dictionary::get does not construct a keys array. The missing-key
				// ambiguity matters only when the retrieved value is NIL.
				current = parent.get(watch.key, Variant());
				if (current.get_type() == Variant::NIL && !parent.has(watch.key)) return false;
				break;
			}
			case Parent::ArrayEntry: {
				const Array parent = watch.parent;
				if (watch.index < 0 || watch.index >= parent.size()) return false;
				current = parent[watch.index];
				break;
			}
		}
		if (watch.container_size >= 0) {
			return current.get_type() == watch.expected.get_type() &&
					godot::UtilityFunctions::is_same(current, watch.expected) && container_size(current) == watch.container_size;
		}
		return same_scalar(current, watch.expected);
	}

	// NK-5h: the same plan as ConfigurationGuard::build_plan (rules in nk_guard_plan.hpp).
	// NK-11i: with the frozen rule, ConfigurationGuard's NK-6p rule too: a root container read-only all the way down needs
	// no snapshot, and an entry of a read-only container no watch unless it is a packed array (its elements stay
	// writable in place under a read-only parent). The root's own watch still proves its identity and size.
	bool build_plan_for(bool rule, std::vector<std::size_t> &plan_watches, std::vector<std::pair<std::size_t, Variant>> &plan_snapshots,
			int64_t &frozen_roots, int64_t &available) const {
		plan_watches.clear();
		plan_snapshots.clear();
		frozen_roots = 0;
		available = 0;
		const auto refuse = [&] {
			plan_watches.clear();
			plan_snapshots.clear();
			return false;
		};
		// Every root container must fit the plan's path budget (nk_guard_plan.hpp kPlanPathBudget).
		for (const Watch &watch : watches_) {
			if (watch.source != Parent::Property || watch.container_size < 0) continue;
			int64_t remaining = guard_plan::kPlanPathBudget;
			if (!guard_plan::within_budget(watch.expected, remaining, 0, kMaxDepth)) return refuse();
		}
		for (std::size_t i = 0; i < watches_.size(); ++i) {
			const Watch &watch = watches_[i];
			if (watch.source == Parent::Property) {
				plan_watches.push_back(i);
				if (watch.container_size >= 0 && guard_plan::frozen(watch.expected, 0, kMaxDepth)) {
					++available;
					if (rule) {
						++frozen_roots;
						continue;
					}
				}
				if (watch.container_size >= 0) {
					const Variant snapshot = watch.expected.duplicate(true);
					if (snapshot.get_type() != watch.expected.get_type() || godot::UtilityFunctions::is_same(snapshot, watch.expected) ||
							!(snapshot == watch.expected)) {
						return refuse();
					}
					plan_snapshots.emplace_back(i, snapshot);
				}
				continue;
			}
			if (rule && ((watch.source == Parent::DictionaryEntry && Dictionary(watch.parent).is_read_only()) ||
					(watch.source == Parent::ArrayEntry && Array(watch.parent).is_read_only()))) {
				if (guard_plan::packed(watch.expected)) plan_watches.push_back(i);
				continue;
			}
			if (watch.container_size >= 0) {
				bool refused = false;
				if (guard_plan::holds_retained(watch.expected, 0, kMaxDepth, refused)) plan_watches.push_back(i);
				if (refused) return refuse();
				continue;
			}
			switch (guard_plan::classify_scalar(watch.expected)) {
				case guard_plan::Leaf::Retained: plan_watches.push_back(i); break;
				case guard_plan::Leaf::Refuse: return refuse();
				case guard_plan::Leaf::Exact: break;
			}
		}
		return true;
	}

	// At preparation only: the active plan (frozen_rule_) and the other one, both from the prepared state.
	bool build_plan() {
		int64_t available = 0;
		plan_ready_ = build_plan_for(frozen_rule_, plan_watches_, plan_snapshots_, plan_frozen_roots_, frozen_available_) &&
				build_plan_for(!frozen_rule_, other_watches_, other_snapshots_, other_frozen_roots_, available);
		if (!plan_ready_) {
			plan_watches_.clear();
			plan_snapshots_.clear();
			other_watches_.clear();
			other_snapshots_.clear();
			plan_frozen_roots_ = other_frozen_roots_ = 0;
		}
		return plan_ready_;
	}

	bool watches_match(bool use_plan) const {
		if (use_plan && plan_ready_) {
			for (const std::size_t i : plan_watches_) if (!watch_matches(watches_[i])) return false;
			for (const auto &root : plan_snapshots_) if (!(root.second == watches_[root.first].expected)) return false;
			return true;
		}
		for (const Watch &watch : watches_) if (!watch_matches(watch)) return false;
		return true;
	}

	static Dictionary failure(const char *message) {
		Dictionary out;
		out["ok"] = false;
		out["reason"] = godot::String(message);
		return out;
	}

	static bool object_variant(const Variant &value) {
		return value.get_type() == Variant::OBJECT && static_cast<Object *>(value) != nullptr;
	}

	static bool instance_matches(const Variant &current, const Variant &expected) {
		return current.get_type() == expected.get_type() && godot::UtilityFunctions::is_same(current, expected);
	}

	bool capture(Object *session, Object *identity) {
		if (!session || !identity) return false;
		const Variant identity_session = identity->get(p_session_);
		const Variant identity_sim = identity->get(p_sim_);
		if (!object_variant(identity_session) || !object_variant(identity_sim)) return false;
		Object *owner = identity_session;
		Object *sim = identity_sim;
		if (owner != session || godot::ObjectDB::get_instance(owner->get_instance_id()) != owner ||
				godot::ObjectDB::get_instance(sim->get_instance_id()) != sim) return false;
		session_id_ = owner->get_instance_id();
		sim_id_ = sim->get_instance_id();
		const Variant kind = identity->get("owner_kind");
		if (kind.get_type() != Variant::STRING) return false;
		const godot::String owner_kind = kind;
		if (owner_kind == godot::String("helicopter")) helicopter_ = true;
		else if (owner_kind != godot::String("fixed_wing")) return false;
		session_script_ = identity->get("session_script");
		sim_script_ = identity->get("sim_script");
		model_ = identity->get("model");
		model_script_ = identity->get("model_script");
		environment_ = identity->get("environment");
		environment_script_ = identity->get("environment_script");
		field_ = identity->get("field");
		field_script_ = identity->get("field_script");
		spatial_ = identity->get("spatial");
		spatial_script_ = identity->get("spatial_script");
		thermal_ = identity->get("thermal");
		thermal_script_ = identity->get("thermal_script");
		turbulence_ = identity->get("turbulence");
		if (!instance_matches(owner->get_script(), session_script_) ||
				static_cast<Object *>(owner->get(p_sim_)) != sim || !instance_matches(sim->get_script(), sim_script_) ||
				!instance_matches(sim->get(p_model_), model_) || !object_variant(model_)) return false;
		Object *model = model_;
		if (!instance_matches(model->get_script(), model_script_)) return false;
		const Variant expected_dt = identity->get("dt");
		const Variant expected_aux_size = identity->get("aux_size");
		const Variant expected_index = identity->get("turbulence_aux_index");
		const Variant fixed_dt = sim->get(p_fixed_dt_);
		if (!object_variant(model_) || !object_variant(environment_) || !object_variant(field_) ||
				turbulence_.get_type() != Variant::CALLABLE || expected_dt.get_type() != Variant::FLOAT ||
				expected_aux_size.get_type() != Variant::INT || expected_index.get_type() != Variant::INT ||
				fixed_dt.get_type() != Variant::FLOAT) return false;
		dt_ = static_cast<double>(expected_dt);
		fixed_dt_ = static_cast<double>(fixed_dt);
		aux_size_ = static_cast<int64_t>(expected_aux_size);
		turbulence_aux_index_ = static_cast<int64_t>(expected_index);
		if (!std::isfinite(dt_) || dt_ <= 0.0 || !std::isfinite(fixed_dt_) || aux_size_ < 0) return false;
		if (fixed_dt_ <= 0.0) {
			const StringName engine_name("Engine");
			auto raw_engine = godot::gdextension_interface::global_get_singleton(engine_name._native_ptr());
			Object *engine = raw_engine ? godot::internal::get_object_instance_binding(raw_engine) : nullptr;
			if (!engine) return false;
			engine_id_ = engine->get_instance_id();
			const Variant rate = engine->get(p_physics_rate_);
			if (rate.get_type() != Variant::INT || static_cast<int64_t>(rate) <= 0) return false;
			physics_rate_ = static_cast<int64_t>(rate);
			if (!same_bits(dt_, 1.0 / static_cast<double>(physics_rate_))) return false;
		} else if (!same_bits(dt_, fixed_dt_)) {
			return false;
		}
		// Validate every owner and script before touching provider properties.
		// Script fields are plain variables only on the admitted built-in scripts.
		ready_ = true;
		if (!weather_guard_matches(session)) return false;
		if (!append_fields(field_, identity->get("field_values"), {
				"_config", "_atmosphere", "_atmosphere_active", "_vertical_air", "_rho", "_engine_charge",
				"_mean_ned", "_gust_ned", "_gust_duration_s", "_gust_period_s", "_gust_delay_s", "_has_gust",
				"_calm", "_turbulent", "_turbulence_rms", "_turbulence_tau", "_turbulence_seed"})) return false;
		if (object_variant(spatial_)) {
			if (!append_fields(spatial_, identity->get("spatial_values"), {
					"_config", "_reference_speed", "_roughness_length", "_displacement_height", "_wall_height", "_surface_top",
					"_free_air_join_height", "_direction_cosine", "_direction_sine", "_log_denominator", "_wall_scale",
					"_wall_scale_slope", "_gust_transition_height", "_gust_values", "_gust_max_duration", "_turbulence_rms", "_modes", "_band"})) return false;
			if (object_variant(thermal_)) {
				if (!append_fields(thermal_, identity->get("thermal_values"), {"_config"})) return false;
			} else if (thermal_.get_type() != Variant::NIL) return false;
		} else if (spatial_.get_type() != Variant::NIL || thermal_.get_type() != Variant::NIL) return false;
		ready_ = true;
		if (!matches(session, false)) return false;
		build_plan(); // a refused plan keeps the full leaf walk
		return weather_guard_matches(session);
	}

public:
	// An unsuccessful preparation disarms the previous guard. identity is the
	// result of NativeWeather.prepare, already validated against the reference.
	Dictionary prepare_weather_guard(Object *session, Object *identity) {
		ready_ = false;
		watches_.clear();
		WeatherGuard candidate;
		candidate.frozen_rule_ = frozen_rule_; // NK-11i: the switch and its counters outlive a preparation
		if (!candidate.capture(session, identity)) return failure("weather guard source differs from its validated identity");
		candidate.frozen_passes_ = frozen_passes_;
		candidate.frozen_eligible_ = frozen_eligible_;
		*this = std::move(candidate);
		Dictionary out;
		out["ok"] = true;
		out["reason"] = "";
		return out;
	}

	bool weather_guard_matches(Object *session) const {
		if (ready_ && plan_ready_ && frozen_available_ > 0) { // NK-11i counters (admission rule 5)
			++frozen_eligible_;
			if (plan_frozen_roots_ > 0) ++frozen_passes_;
		}
		return matches(session, true);
	}

	// NK-11i: NativeStage.native_weather_frozen_enabled. Off, every root container keeps its deep snapshot (the plan
	// before NK-11i); both plans refuse the same changes. Swaps in the plan preparation built; not per tick.
	void set_frozen_rule(bool enabled) {
		if (frozen_rule_ == enabled) return;
		frozen_rule_ = enabled;
		plan_watches_.swap(other_watches_);
		plan_snapshots_.swap(other_snapshots_);
		std::swap(plan_frozen_roots_, other_frozen_roots_);
	}

	// NK-11i diagnostics: the plan's frozen roots and the guard passes since the kernel was created.
	Dictionary frozen_stats() const {
		Dictionary out;
		out["rule"] = frozen_rule_;
		out["available"] = frozen_available_;
		out["plan_frozen_roots"] = plan_frozen_roots_;
		out["answers"] = frozen_passes_;
		out["eligible"] = frozen_eligible_;
		return out;
	}

	// NK-11 research diagnostic (weather_guard_profile): the per-tick plan split by category, in ns per pass, as
	// ConfigurationGuard::plan_profile. opening_ns (owners, scripts, clock, pending reset, aux size, providers) +
	// watches_ns + snapshots_ns make whole_ns, each timed apart. `categories`: the plan's watches by provider (field,
	// spatial, thermal) or nesting and by what they compare; `snapshots`: each root's deep compare.
	[[gnu::noinline, gnu::cold]] Dictionary profile(Object *session, int64_t iterations) const {
		Dictionary out;
		if (!ready_ || !session || iterations < 1) return out;
		bool sink = true;
		const double whole = guard_profile::timed(iterations, [&] { sink = matches(session, true) && sink; });
		out["whole_ns"] = whole;
		out["full_ns"] = guard_profile::timed(iterations, [&] { sink = matches(session, false) && sink; });
		out["plan_ready"] = plan_ready_;
		out["plan_watches"] = static_cast<int64_t>(plan_watches_.size());
		out["plan_snapshots"] = static_cast<int64_t>(plan_snapshots_.size());
		out["plan_frozen_roots"] = plan_frozen_roots_;
		out["watches"] = static_cast<int64_t>(watches_.size());
		if (plan_ready_) {
			const double watches = guard_profile::timed(iterations, [&] {
				for (const std::size_t i : plan_watches_) sink = watch_matches(watches_[i]) && sink;
			});
			const double snapshots = guard_profile::timed(iterations, [&] {
				for (const auto &root : plan_snapshots_) sink = (root.second == watches_[root.first].expected) && sink;
			});
			out["opening_ns"] = whole - watches - snapshots;
			out["watches_ns"] = watches;
			out["snapshots_ns"] = snapshots;
			const auto provider = [&](const Variant &parent) -> std::string {
				if (godot::UtilityFunctions::is_same(parent, field_)) return "field";
				if (godot::UtilityFunctions::is_same(parent, spatial_)) return "spatial";
				if (godot::UtilityFunctions::is_same(parent, thermal_)) return "thermal";
				return "owned";
			};
			guard_profile::Groups groups;
			for (const std::size_t i : plan_watches_) {
				const Watch &watch = watches_[i];
				const std::string owner = watch.source == Parent::Property ? "root " + provider(watch.parent) : "nested";
				groups.add(owner + " " + guard_profile::kind(watch.expected, watch.container_size), i);
			}
			const auto read = [&](std::size_t i) -> Variant {
				const Watch &watch = watches_[i];
				switch (watch.source) {
					case Parent::Property: return static_cast<Object *>(watch.parent)->get(watch.property);
					case Parent::DictionaryEntry: return Dictionary(watch.parent).get(watch.key, Variant());
					case Parent::ArrayEntry: return Array(watch.parent)[watch.index];
				}
				return Variant();
			};
			out["categories"] = guard_profile::rows(groups, iterations, [&](std::size_t i) { return watch_matches(watches_[i]); },
					read, sink);
			Dictionary roots;
			for (const auto &root : plan_snapshots_) {
				const Watch &watch = watches_[root.first];
				Dictionary row;
				row["equal_ns"] = guard_profile::timed(iterations, [&] { sink = (root.second == watch.expected) && sink; });
				row["size"] = watch.container_size;
				roots[godot::String((provider(watch.parent) + ".").c_str()) + godot::String(watch.property)] = row;
			}
			out["snapshots"] = roots;
		}
		out["sink"] = sink;
		return out;
	}

	bool plan_ready() const { return plan_ready_; }

private:
	bool matches(Object *session, bool use_plan) const {
		if (!ready_ || !session || godot::ObjectDB::get_instance(session_id_) != session) return false;
		Object *sim = godot::ObjectDB::get_instance(sim_id_);
		if (!sim || !instance_matches(session->get_script(), session_script_) ||
				static_cast<Object *>(session->get(p_sim_)) != sim || !instance_matches(sim->get_script(), sim_script_) ||
				!instance_matches(sim->get(p_model_), model_)) return false;
		Object *model = model_;
		if (!model || !instance_matches(model->get_script(), model_script_)) return false;
		const Variant pending = session->get(helicopter_ ? p_ready_to_fly_ : p_pending_);
		const Variant fixed = sim->get(p_fixed_dt_);
		const Variant aux = sim->get(p_aux_);
		if (pending.get_type() != Variant::BOOL || static_cast<bool>(pending) != helicopter_ || fixed.get_type() != Variant::FLOAT ||
				aux.get_type() != Variant::PACKED_FLOAT64_ARRAY ||
				godot::PackedFloat64Array(aux).size() != aux_size_) return false;
		const double live_fixed_dt = static_cast<double>(fixed);
		// First reset commits the same effective fallback dt into the simulation.
		// This is the only permitted change to a captured unset raw clock.
		const bool captured_raw_clock = same_bits(live_fixed_dt, fixed_dt_);
		if (!captured_raw_clock && !(engine_id_ != 0 && same_bits(live_fixed_dt, dt_))) return false;
		if (!helicopter_) {
			const Variant index = session->get(p_turbulence_index_);
			if (index.get_type() != Variant::INT || static_cast<int64_t>(index) != turbulence_aux_index_) return false;
		}
		if (engine_id_ != 0 && captured_raw_clock) {
			Object *engine = godot::ObjectDB::get_instance(engine_id_);
			if (!engine) return false;
			const Variant rate = engine->get(p_physics_rate_);
			if (rate.get_type() != Variant::INT || static_cast<int64_t>(rate) != physics_rate_) return false;
		}
		if (!instance_matches(session->get(p_environment_), environment_)) return false;
		Object *environment = environment_;
		if (!environment || !instance_matches(environment->get_script(), environment_script_) ||
				!instance_matches(environment->get(p_weather_), field_) ||
				!instance_matches(environment->get(p_turbulence_), turbulence_)) return false;
		Object *field = field_;
		if (!field || !instance_matches(field->get_script(), field_script_) ||
				!instance_matches(field->get(p_spatial_), spatial_)) return false;
		if (object_variant(spatial_)) {
			Object *spatial = spatial_;
			if (!instance_matches(spatial->get_script(), spatial_script_) ||
					!instance_matches(spatial->get(p_thermal_), thermal_)) return false;
			if (object_variant(thermal_)) {
				Object *thermal = thermal_;
				if (!instance_matches(thermal->get_script(), thermal_script_)) return false;
			}
		}
		return watches_match(use_plan);
	}
};

} // namespace nk
