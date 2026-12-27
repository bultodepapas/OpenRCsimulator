// NK-3 research GDExtension: prepared fixed-wing stage-evaluator components (terrain + lake, GP-02 wheels, aero).
// Not installed into app/; the oracle loads it at run time. Inputs are decoded once by prepare_ground/prepare_aero
// (D6: unknown keys or unsupported laws are refused so callers keep the GDScript reference); per-call methods take
// packed float64 arrays and never touch the source dictionaries. Simulation values are double scalars only.

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/aabb.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/string_name.hpp>

#include <chrono>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <memory>
#include <initializer_list>
#include <limits>
#include <string>
#include <utility>
#include <vector>

#include "nk_aero.hpp"
#include "nk_decoder.hpp"
#include "nk_method_timing.hpp"
#include "nk_stage.hpp"
#include "nk_wheels.hpp"
#include "nk_weather_binding.hpp"
#include "nk_electric_binding.hpp"
#include "nk_wake_binding.hpp"
#include "nk_wake_spatial_binding.hpp"
#include "nk_glow_binding.hpp"
#include "nk_helicopter_binding.hpp"
#include "nk_liquid_binding.hpp"
#include "nk_prescribed_binding.hpp"
#include "nk_gear_binding.hpp"
#include "nk_weather_guard.hpp"
#include "nk_point_sampler.hpp"
#include "nk_configuration_guard.hpp"
#include "nk_guard_pair.hpp"
#include "nk_soundscape.hpp"
#include "nk_soundscape_core.hpp"
#include "nk_ground_audio_core.hpp"
#include "nk_mechanical_audio_core.hpp"
#include "nk_audio_rows.hpp"
#include "nk_glow_voice_render.hpp"
#include "nk_shadow_parts.hpp"
#include "nk_substeps.hpp"
#include "nk_stats_speed.hpp"
#include "nk_stats_sample.hpp"
#include "nk_macos_domain_guard.hpp"
#include "nk_macos_start_guard.hpp"
#include "nk_stage_snapshot.hpp"
#include "nk_contact_reach.hpp"
#include "nk_rc_track_binding.hpp"
#include "nk_rc_track_crossing.hpp"
#include "nk_pre_step.hpp"
#include "nk_tick.hpp"
#include "nk_glow_voice.hpp"
#include "nk_glow_finish.hpp"
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/classes/ref.hpp>

namespace {

using godot::Array;
using godot::Dictionary;
using godot::PackedFloat64Array;
using godot::PackedStringArray;
using godot::String;
using godot::Variant;

constexpr int kStateSize = 13;
// Refusal diagnostics deliberately retain bounded copies; execution is sized
// to the validated layout and is not subject to this diagnostic limit.
constexpr int kMaxDiagnosticContinuousSize = 64;
constexpr int kMaxDiagnosticAuxSize = 4096;
constexpr int kMaxDiagnosticInputSize = 256;
constexpr const char *kBackend = "native";
// Bump on any change to the stage contract (inputs, layout, outputs); the app loader and receipt must agree.
constexpr const char *kBackendVersion = "openrc-native-kernel-stage-v2";
constexpr int kAbi = 2;
// Law identities the port mirrors; the oracle compares them with the loaded GDScript constants.
constexpr const char *kAeroLaw = "section-plane-source-weighted-wake-velocity-v4";
constexpr const char *kRollingLaw = "wheel-positive-terrain-excess-v2";

using nk::Decoder;
using nk::decode_lake;

bool read_state(const PackedFloat64Array &s) { return s.size() == kStateSize; }

// Packed float64 input -> left-first scalars (bit copy).
template <int N>
void load(const PackedFloat64Array &in, nk::R (&out)[N]) {
	const double *src = in.ptr();
	for (int i = 0; i < N; ++i) {
		out[i] = src[i];
	}
}

PackedFloat64Array pack(const nk::R *values, int count) {
	PackedFloat64Array out;
	out.resize(count);
	double *dst = out.ptrw();
	for (int i = 0; i < count; ++i) {
		dst[i] = values[i].v;
	}
	return out;
}

PackedFloat64Array pack(const std::vector<nk::R> &values) {
	return pack(values.data(), static_cast<int>(values.size()));
}

bool decode_tail(Decoder &dec, const Dictionary &tail, nk::Tail &out, bool vertical) {
	out = nk::Tail();
	out.present = true;
	if (vertical) {
		if (!dec.only(tail, "surfaces.vertical", {"area", "position", "lift_slope", "control_effectiveness", "incidence"})) {
			return false;
		}
	} else if (!dec.only(tail, "surfaces.horizontal", {"area", "position", "lift_slope", "control_effectiveness",
			"incidence", "downwash_gradient", "free_slope", "elevator_tau", "downwash_per_cl", "free_incidence",
			"wing_cl0", "downwash_lag_length", "elevator_camber_fraction", "elevator_camber_gain"})) {
		return false;
	}
	std::vector<nk::R> position;
	if (!dec.number(tail, "area", out.area, true) || !dec.vec(tail, "position", position, true, 3)) {
		return false;
	}
	for (int i = 0; i < 3; ++i) {
		out.position[i] = position[i];
	}
	out.free = !vertical && tail.has("free_slope");
	if (tail.has("elevator_camber_fraction") || tail.has("elevator_camber_gain")) {
		nk::R fraction, tau;
		if (!out.free || !dec.number(tail, "elevator_camber_fraction", fraction, true) ||
				!dec.number(tail, "elevator_tau", tau, true) ||
				!dec.number(tail, "elevator_camber_gain", out.elevator_camber_gain, true) ||
				!std::isfinite(tau) || !std::isfinite(out.elevator_camber_gain) ||
				!(fraction >= 0.0 && fraction <= 1.0) || out.elevator_camber_gain != tau * fraction) {
			return dec.fail("invalid elevator camber gain");
		}
	}
	if (out.free) {
		return dec.number(tail, "free_slope", out.free_slope, true) &&
			dec.number(tail, "elevator_tau", out.elevator_tau, true) &&
			dec.number(tail, "downwash_per_cl", out.downwash_per_cl, true) &&
			dec.number(tail, "free_incidence", out.free_incidence, true);
	}
	return dec.number(tail, "lift_slope", out.lift_slope, true) &&
		dec.number(tail, "control_effectiveness", out.control_effectiveness, true) &&
		dec.number(tail, "incidence", out.incidence, true);
}

bool decode_aero(Decoder &dec, const Dictionary &model, nk::AeroModel &m) {
	m = nk::AeroModel();
	Dictionary capabilities;
	if (!dec.dict(model, "capabilities", capabilities, false)) {
		return false;
	}
	Dictionary reference, aero, envelope, surfaces, ground_effect;
	if (!dec.dict(model, "reference", reference, true) || !dec.dict(model, "aero", aero, true) ||
			!dec.dict(model, "envelope", envelope, true) || !dec.dict(model, "surfaces", surfaces, true)) {
		return false;
	}
	if (envelope.is_empty()) {
		return dec.fail("pure-oracle model (empty envelope) not ported");
	}
	if (!dec.only(reference, "reference", {"S", "b", "c", "geometric_chord", "arp_le", "planform", "chords"}) ||
			!dec.only(envelope, "envelope", {"a1", "a2", "n1", "n2", "b1", "b2", "CD90", "CL_max", "CL_min",
				"station_ys", "strip_slope", "strip_cl0", "induced_map", "strip_alpha_zero", "strip_row_sum",
				"station_chords", "ground_effect", "wing_polar"}) ||
			!dec.only(surfaces, "surfaces", {"wing_aileron_effectiveness", "attached_limit", "tail_local_limit",
				"tail_stall_end", "tail_CD0", "tail_k", "tail_CD90", "body_cn_beta", "wing_body_cl_beta", "body_cy_beta",
				"body_crossflow_area", "body_crossflow_position", "wing_cm_ac", "wing_separated_force_offset", "wing_separated_cl_beta",
				"separated_rotation_cm", "wing_separated_aileron", "station_incidence",
				"horizontal", "vertical", "tailless"}) ||
			!dec.only(aero, "aero", {"CL0", "CLa", "CLadot", "CLq", "CLde", "CLda_each", "CD0", "CL_minD", "k_induced",
				"CDda_each", "CDdr", "CDde", "CYb", "CYp", "CYr", "CYdr", "Clb", "Clp", "Clr", "Clda_right", "Clda_left",
				"Cldr", "Cm0", "Cma", "Cmq", "Cmde", "Cmda_each", "Cnb", "Cnp", "Cnr", "Cnda_right", "Cnda_left",
				"Cndr"})) {
		return false;
	}
	std::vector<nk::R> arp, cg;
	if (!dec.number(reference, "S", m.S, true) || !dec.number(reference, "b", m.b, true) ||
			!dec.number(reference, "c", m.c, true) || !dec.vec(reference, "arp_le", arp, true, 3) ||
			!dec.vec(model, "cg_le", cg, true, 3)) {
		return false;
	}
	for (int i = 0; i < 3; ++i) {
		m.arp[i] = arp[i];
		m.cg[i] = cg[i];
	}
	struct Named {
		const char *key;
		nk::R *slot;
	};
	const Named coefficients[] = {{"CL0", &m.CL0}, {"CLa", &m.CLa}, {"CLq", &m.CLq}, {"CLde", &m.CLde},
		{"CLda_each", &m.CLda_each}, {"CD0", &m.CD0}, {"CL_minD", &m.CL_minD}, {"k_induced", &m.k_induced},
		{"CDda_each", &m.CDda_each}, {"CDdr", &m.CDdr}, {"CDde", &m.CDde}, {"CYb", &m.CYb}, {"CYp", &m.CYp},
		{"CYr", &m.CYr}, {"CYdr", &m.CYdr}, {"Clb", &m.Clb}, {"Clp", &m.Clp}, {"Clr", &m.Clr},
		{"Clda_right", &m.Clda_right}, {"Clda_left", &m.Clda_left}, {"Cldr", &m.Cldr}, {"Cm0", &m.Cm0},
		{"Cma", &m.Cma}, {"Cmq", &m.Cmq}, {"Cmde", &m.Cmde}, {"Cmda_each", &m.Cmda_each}, {"Cnb", &m.Cnb},
		{"Cnp", &m.Cnp}, {"Cnr", &m.Cnr}, {"Cnda_right", &m.Cnda_right}, {"Cnda_left", &m.Cnda_left},
		{"Cndr", &m.Cndr}};
	for (const Named &entry : coefficients) {
		if (!dec.number(aero, entry.key, *entry.slot, true)) {
			return false;
		}
	}
	const Named env_numbers[] = {{"a1", &m.a1}, {"a2", &m.a2}, {"n1", &m.n1}, {"n2", &m.n2}, {"b1", &m.b1},
		{"b2", &m.b2}, {"CD90", &m.CD90}};
	for (const Named &entry : env_numbers) {
		if (!dec.number(envelope, entry.key, *entry.slot, true)) {
			return false;
		}
	}
	if (!dec.vec(envelope, "station_ys", m.ys, true) || !dec.number(envelope, "strip_slope", m.strip_slope, false, m.CLa) ||
			!dec.vec(envelope, "strip_cl0", m.strip_cl0, false) || !dec.vec(envelope, "induced_map", m.induced_map, false) ||
			!dec.vec(envelope, "strip_row_sum", m.strip_row_sum, false) ||
			!dec.vec(envelope, "station_chords", m.station_chords, false)) {
		return false;
	}
	const int stations = static_cast<int>(m.ys.size());
	if (stations < 1 || stations > 16) {
		return dec.fail("station count outside 1..16");
	}
	// Prepared tables are copied verbatim. Recomputing tangents or geometry here would change rounding.
	if (envelope.has("wing_polar")) {
		Dictionary polar;
		if (!dec.dict(envelope, "wing_polar", polar, true) ||
				!dec.only(polar, "wing_polar", {"positive", "negative", "cd0", "cd90", "slope", "offset",
					"spanwise_progression", "strip_factor"}) ||
				!dec.number(polar, "cd0", m.polar.cd0, true) || !dec.number(polar, "cd90", m.polar.cd90, true) ||
				!dec.number(polar, "slope", m.polar.slope, true) || !dec.number(polar, "offset", m.polar.offset, true) ||
				!dec.vec(polar, "strip_factor", m.polar.strip_factor, false)) {
			return false;
		}
		if (!m.polar.strip_factor.empty() && static_cast<int>(m.polar.strip_factor.size()) != stations) {
			return dec.fail("wing polar strip_factor size");
		}
		for (nk::R factor : m.polar.strip_factor) {
			if (!nk::is_finite(factor) || factor <= 0.0) return dec.fail("wing polar strip_factor must be finite and positive");
		}
		for (const char *side : {"positive", "negative"}) {
			Dictionary branch;
			nk::WingPolarBranch &b = std::string(side) == "positive" ? m.polar.positive : m.polar.negative;
			if (!dec.dict(polar, side, branch, true) || !dec.only(branch, "wing_polar branch", {"angles", "values", "tangents"}) ||
					!dec.vec(branch, "angles", b.angles, true) || !dec.vec(branch, "values", b.values, true) ||
					!dec.vec(branch, "tangents", b.tangents, true)) {
				return false;
			}
			if (b.angles.size() < 4 || b.angles.size() > 64 || b.values.size() != b.angles.size() * 3 ||
					b.tangents.size() != b.values.size()) {
				return dec.fail("wing polar branch dimensions");
			}
			for (size_t i = 0; i < b.angles.size(); ++i) {
				if (!nk::is_finite(b.angles[i]) || (i > 0 && b.angles[i] <= b.angles[i - 1])) {
					return dec.fail("wing polar angles must be finite and increasing");
				}
			}
			for (size_t i = 0; i < b.values.size(); ++i) {
				if (!nk::is_finite(b.values[i]) || !nk::is_finite(b.tangents[i])) {
					return dec.fail("nonfinite wing polar table");
				}
			}
		}
		m.polar.enabled = true;
	}
	if (capabilities.has("flaps") && String(capabilities["flaps"]) == String("simulated")) {
		Dictionary flap;
		if (!dec.dict(model, "flaps", flap, true) || !dec.only(flap, "flaps", {"max_angle_deg", "takeoff_angle_deg",
				"takeoff_fraction", "inner_span_m", "outer_span_m", "hinge_fraction", "chord_fraction", "lift_effectiveness",
				"thin_airfoil_moment_per_cl", "extension_time", "retraction_time", "max_speed_mps",
				"elevator_mix_per_flap_fraction", "effective_angle_limit_deg", "profile_drag_coefficient",
				"aerodynamic_gain", "station_coverage", "stall_shift_fraction", "lift_reference_offset_m"}) ||
				!dec.vec(flap, "station_coverage", m.flaps.station_coverage, true, stations)) {
			return false;
		}
		const Named flap_numbers[] = {{"hinge_fraction", &m.flaps.hinge_fraction}, {"chord_fraction", &m.flaps.chord_fraction},
			{"lift_effectiveness", &m.flaps.lift_effectiveness}, {"thin_airfoil_moment_per_cl", &m.flaps.thin_airfoil_moment_per_cl},
			{"effective_angle_limit_deg", &m.flaps.effective_angle_limit_deg}, {"profile_drag_coefficient", &m.flaps.profile_drag_coefficient}};
		for (const Named &entry : flap_numbers) {
			if (!dec.number(flap, entry.key, *entry.slot, true) || !nk::is_finite(*entry.slot)) {
				return dec.fail("invalid flap scalar");
			}
		}
		if (!dec.number(flap, "aerodynamic_gain", m.flaps.aerodynamic_gain, false, 1.0) ||
				!dec.number(flap, "stall_shift_fraction", m.flaps.stall_shift_fraction, false) ||
				!dec.number(flap, "lift_reference_offset_m", m.flaps.lift_reference_offset_m, false)) {
			return false;
		}
		m.flaps.has_stall_shift_fraction = flap.has("stall_shift_fraction");
		m.flaps.has_lift_reference_offset_m = flap.has("lift_reference_offset_m");
		m.flaps.enabled = true;
	}
	if (surfaces.has("tailless")) {
		Dictionary tailless;
		if (!dec.dict(surfaces, "tailless", tailless, true) || !dec.only(tailless, "surfaces.tailless",
				{"station_x_authored", "elevon_coverage", "elevon_chord_fraction", "station_x", "station_shift",
					"tau", "thin_airfoil_tau", "moment_per_rad"}) ||
				!dec.vec(tailless, "station_x", m.tailless.station_x, true, stations) ||
				!dec.vec(tailless, "elevon_coverage", m.tailless.elevon_coverage, true, stations) ||
				!dec.number(tailless, "tau", m.tailless.tau, true) ||
				!dec.number(tailless, "moment_per_rad", m.tailless.moment_per_rad, true)) {
			return false;
		}
		if (surfaces.has("horizontal") || static_cast<int>(m.station_chords.size()) != stations) {
			return dec.fail("tailless model needs station chords and no horizontal tail");
		}
	}
	m.has_strip_alpha_zero = envelope.has("strip_alpha_zero");
	if (!dec.number(envelope, "strip_alpha_zero", m.strip_alpha_zero, false, 0.0)) {
		return false;
	}
	if (static_cast<int>(m.induced_map.size()) == stations * stations && static_cast<int>(m.strip_cl0.size()) != stations) {
		return dec.fail("coupled induced map without one strip_cl0 per station");
	}
	if (!dec.dict(envelope, "ground_effect", ground_effect, false)) {
		return false;
	}
	m.ground_effect = envelope.has("ground_effect");
	if (m.ground_effect) {
		// FWU-24: the tailless law (no horizontal tail) carries the induced pair only; conventional wings need both pairs.
		m.ge_downwash = m.tailless.station_x.empty();
		if (!dec.only(ground_effect, "envelope.ground_effect", {"induced_coefficient", "induced_exponent",
					"downwash_coefficient", "downwash_exponent"}) ||
				!dec.number(ground_effect, "induced_coefficient", m.ge_induced_coefficient, true) ||
				!dec.number(ground_effect, "induced_exponent", m.ge_induced_exponent, true) ||
				!dec.number(ground_effect, "downwash_coefficient", m.ge_downwash_coefficient, m.ge_downwash) ||
				!dec.number(ground_effect, "downwash_exponent", m.ge_downwash_exponent, m.ge_downwash)) {
			return false;
		}
		if (!m.ge_downwash && (ground_effect.has("downwash_coefficient") || ground_effect.has("downwash_exponent"))) {
			return dec.fail("tailless ground effect has no tail downwash constants");
		}
		if (!m.has_strip_alpha_zero || static_cast<int>(m.strip_row_sum.size()) != stations || !envelope.has("strip_slope")) {
			return dec.fail("ground effect without strip_slope, strip_alpha_zero and strip_row_sum");
		}
	}
	const Named surface_numbers[] = {{"wing_aileron_effectiveness", &m.wing_aileron_effectiveness},
		{"attached_limit", &m.attached_limit}, {"tail_local_limit", &m.tail_local_limit},
		{"tail_stall_end", &m.tail_stall_end}, {"tail_CD0", &m.tail_CD0}, {"tail_k", &m.tail_k},
		{"tail_CD90", &m.tail_CD90}};
	for (const Named &entry : surface_numbers) {
		if (!dec.number(surfaces, entry.key, *entry.slot, true)) {
			return false;
		}
	}
	if (!dec.number(surfaces, "body_cn_beta", m.body_cn_beta, false, 0.0) ||
			!dec.number(surfaces, "wing_body_cl_beta", m.wing_body_cl_beta, false, 0.0) ||
			!dec.number(surfaces, "body_cy_beta", m.body_cy_beta, false, 0.0) ||
			!dec.number(surfaces, "body_crossflow_area", m.body_crossflow_area, false, 0.0) ||
			!dec.number(surfaces, "wing_cm_ac", m.wing_cm_ac, false, 0.0) ||
			!dec.number(surfaces, "wing_separated_force_offset", m.wing_separated_force_offset, false, 0.0) ||
			!dec.number(surfaces, "wing_separated_cl_beta", m.wing_separated_cl_beta, false, 0.0) ||
			!dec.number(surfaces, "separated_rotation_cm", m.separated_rotation_cm, false, 0.0) ||
			!dec.number(surfaces, "wing_separated_aileron", m.wing_separated_aileron, false, 0.0) ||
			!dec.vec(surfaces, "station_incidence", m.station_incidence, false)) {
		return false;
	}
	if (!nk::is_finite(m.wing_separated_force_offset) || m.wing_separated_force_offset < 0.0 || m.wing_separated_force_offset > 0.25) {
		return dec.fail("wing_separated_force_offset range");
	}
	if (!nk::is_finite(m.wing_separated_cl_beta) || m.wing_separated_cl_beta < -0.3 || m.wing_separated_cl_beta > 0.0 ||
			!nk::is_finite(m.separated_rotation_cm) || m.separated_rotation_cm < -2.0 || m.separated_rotation_cm > 0.0 ||
			!nk::is_finite(m.wing_separated_aileron) || m.wing_separated_aileron < 0.0 || m.wing_separated_aileron > 1.0) {
		return dec.fail("separated wing term range");
	}
	std::vector<nk::R> crossflow_position;
	if (!dec.vec(surfaces, "body_crossflow_position", crossflow_position, false, 3)) {
		return false;
	}
	if (surfaces.has("body_crossflow_position")) {
		if (!(m.body_crossflow_area > 0.0)) {
			return dec.fail("body_crossflow_position requires a positive body_crossflow_area");
		}
		m.has_body_crossflow_position = true;
		for (int i = 0; i < 3; ++i) {
			if (!nk::is_finite(crossflow_position[i])) {
				return dec.fail("body_crossflow_position must be finite");
			}
			m.body_crossflow_position[i] = crossflow_position[i];
		}
	}
	if (!m.station_incidence.empty() && static_cast<int>(m.station_incidence.size()) != stations) {
		return dec.fail("station_incidence size");
	}
	if (m.wing_cm_ac.v != 0.0 && static_cast<int>(m.station_chords.size()) != stations) {
		return dec.fail("wing_cm_ac without one station chord per station");
	}
	if (surfaces.has("wing_separated_force_offset") && (m.flaps.enabled || !m.tailless.station_x.empty())) {
		return dec.fail("wing_separated_force_offset requires a conventional wing without flaps");
	}
	if ((surfaces.has("wing_separated_cl_beta") || surfaces.has("separated_rotation_cm") ||
			surfaces.has("wing_separated_aileron")) && (m.flaps.enabled || !m.tailless.station_x.empty())) {
		return dec.fail("separated wing terms require a conventional wing without flaps");
	}
	Dictionary vertical, horizontal;
	if (!dec.dict(surfaces, "vertical", vertical, true) || !decode_tail(dec, vertical, m.vertical, true)) {
		return false;
	}
	if (surfaces.has("horizontal")) {
		if (!dec.dict(surfaces, "horizontal", horizontal, true) || !decode_tail(dec, horizontal, m.horizontal, false)) {
			return false;
		}
	}
	if (m.ground_effect && m.ge_downwash && !(m.horizontal.present && m.horizontal.free)) {
		return dec.fail("ground effect requires the E0a2 horizontal tail");
	}
	return true;
}

// Preparation-only projection. Moving geometry remains validated by GearBinding.
Dictionary fixed_gear_source(const Dictionary &gear) {
	Dictionary base = gear.duplicate(true);
	base.erase("retraction");
	if (base.has("contacts") && base["contacts"].get_type() == Variant::ARRAY) {
		Array contacts = base["contacts"];
		for (int64_t i = 0; i < contacts.size(); ++i) {
			if (contacts[i].get_type() == Variant::DICTIONARY) {
				Dictionary contact = contacts[i];
				contact.erase("retraction_path");
			}
		}
	}
	return base;
}

bool decode_gear(Decoder &dec, const Dictionary &gear, nk::PreparedGear &out) {
	out = nk::PreparedGear();
	if (gear.is_empty()) {
		out.empty = true;
		return true;
	}
	out.empty = false;
	if (!dec.only(gear, "landing_gear", {"contacts", "reach", "heave_omega", "static_sag", "rolling_resistance",
				"side_friction", "tan_peak_slip", "substeps", "breakaway_factor", "rolling_reference_radius",
				"rolling_reference_radius_provenance"}) ||
			!dec.number(gear, "reach", out.reach, true) ||
			!dec.number(gear, "side_friction", out.side_friction, false, 0.0) ||
			!dec.number(gear, "rolling_resistance", out.rolling_resistance, false, 0.0) ||
			!dec.number(gear, "tan_peak_slip", out.tan_peak_slip, false, 1.0) ||
			!dec.number(gear, "breakaway_factor", out.breakaway_factor, false, 1.0) ||
			!dec.number(gear, "rolling_reference_radius", out.rolling_reference_radius, false, nk::kReferenceRadius)) {
		return false;
	}
	if (!gear.has("contacts") || gear["contacts"].get_type() != Variant::ARRAY) {
		return dec.fail("missing contacts array");
	}
	const Array contacts = gear["contacts"];
	for (int64_t i = 0; i < contacts.size(); ++i) {
		if (contacts[i].get_type() != Variant::DICTIONARY) {
			return dec.fail("contact is not a Dictionary");
		}
		const Dictionary c = contacts[i];
		nk::WheelContact w;
		std::vector<nk::R> position;
		if (!dec.only(c, "landing_gear.contacts[]", {"name", "position", "stiffness", "damping", "max_compression",
					"max_steering", "damping_onset", "anchor_stiffness", "anchor_damping", "id", "wheel_radius",
					"wheel_inertia", "spin_relaxation", "brake_torque", "brake_availability", "wheel_provenance"}) ||
				!dec.vec(c, "position", position, true, 3) || !dec.number(c, "stiffness", w.stiffness, true) ||
				!dec.number(c, "damping", w.damping, true) ||
				!dec.number(c, "damping_onset", w.damping_onset, false, 0.0) ||
				!dec.number(c, "max_steering", w.max_steering, false, 0.0) ||
				!dec.number(c, "anchor_stiffness", w.anchor_stiffness, false, 0.0) ||
				!dec.number(c, "anchor_damping", w.anchor_damping, false, 0.0) ||
				!dec.number(c, "wheel_radius", w.wheel_radius, false, nk::kReferenceRadius) ||
				!dec.number(c, "wheel_inertia", w.wheel_inertia, false, 0.00003) ||
				!dec.number(c, "spin_relaxation", w.spin_relaxation, false, 0.03) ||
				!dec.number(c, "brake_torque", w.brake_torque, false, 0.0)) {
			return false;
		}
		for (int k = 0; k < 3; ++k) {
			w.position[k] = position[k];
		}
		// NK-5i: Ground.collapsed's travel limit, read without new refusals: a missing or non-numeric value stays NAN
		// and only the endpoint facts that would compare it refuse.
		if (c.has("max_compression")) {
			const Variant limit = c["max_compression"];
			if (limit.get_type() == Variant::FLOAT) {
				w.max_compression = static_cast<double>(limit);
			} else if (limit.get_type() == Variant::INT) {
				w.max_compression = static_cast<double>(static_cast<int64_t>(limit));
			}
		}
		out.contacts.push_back(w);
	}
	return true;
}

bool decode_helicopter_lake(const Dictionary &lake, nk::LakeTerrain &out) {
	Decoder dec;
	return decode_lake(dec, lake, out);
}

bool decode_prop(Decoder &dec, const Dictionary &prop, nk::PropModel &out) {
	out = nk::PropModel();
	// Geometry-only decoder. Source, wake and shaft admission belongs to the complete stage decoder.
	if (!dec.only(prop, "propulsion", {"max_rpm", "idle_rpm", "lag", "diameter", "offset", "ct", "cp", "rotor_inertia",
				"id", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force", "stopped_drag"})) {
		return false;
	}
	std::vector<nk::R> offset;
	if (!dec.number(prop, "diameter", out.diameter, true) || !dec.vec(prop, "offset", offset, true, 3) ||
			!dec.vec(prop, "ct", out.ct, true) || !dec.vec(prop, "cp", out.cp, true) ||
			!dec.number(prop, "rotor_inertia", out.rotor_inertia, true) || !dec.number(prop, "cp_min", out.cp_min, false, 0.0)) {
		return false;
	}
	if (out.ct.size() < 4 || out.ct.size() % 2 != 0 || out.cp.size() < 4 || out.cp.size() % 2 != 0) {
		return dec.fail("propeller ct/cp tables need at least two [J, value] rows");
	}
	for (int i = 0; i < 3; ++i) {
		out.offset[i] = offset[i];
	}
	out.has_axis = prop.has("axis");
	if (out.has_axis) {
		std::vector<nk::R> axis;
		if (!dec.vec(prop, "axis", axis, true, 3)) {
			return false;
		}
		for (int i = 0; i < 3; ++i) {
			if (!nk::is_finite(axis[i])) {
				return dec.fail("nonfinite propeller axis");
			}
			out.axis[i] = axis[i];
		}
	}
	if (!dec.vec(prop, "normal_force", out.normal_force, false) ||
			!dec.vec(prop, "pfactor_moment", out.pfactor_moment, false)) {
		return false;
	}
	if (prop.has("hover_h_force") &&
			(!dec.number(prop, "hover_h_force", out.hover_h_force, true) || !is_finite(out.hover_h_force) ||
				out.hover_h_force < .001 || out.hover_h_force > .1 || !out.has_axis || out.normal_force.empty())) {
		return dec.fail("invalid hover H-force model");
	}
	if (prop.has("stopped_drag") &&
			(!dec.number(prop, "stopped_drag", out.stopped_drag, true) || !is_finite(out.stopped_drag) ||
				out.stopped_drag < .001 || out.stopped_drag > .2)) {
		return dec.fail("invalid stopped propeller drag");
	}
	for (const auto *table : {&out.normal_force, &out.pfactor_moment}) {
		if (!table->empty() && (table->size() < 4 || table->size() % 2 != 0)) {
			return dec.fail("propeller crossflow table dimensions");
		}
	}
	return true;
}

bool decode_hull(Decoder &dec, const Dictionary &prepared, nk::HullPrepared &out, bool geometry_only = false) {
	out = nk::HullPrepared();
	if (prepared.is_empty()) {
		return true;
	}
	if (!dec.only(prepared, "hull", {"points", "stiffness", "damping", "reach", "mass", "inertia", "surfaces", "lake",
				"lake_bounds_ne_m", "terminal_j_per_kg", "crash_depth_m", "geometry_only"})) {
		return false;
	}
	if (prepared.has("geometry_only") && (prepared["geometry_only"].get_type() != Variant::BOOL ||
			!geometry_only || !static_cast<bool>(prepared["geometry_only"]))) return dec.fail("unexpected geometry-only hull");
	if (geometry_only && !prepared.has("geometry_only")) return dec.fail("missing geometry-only hull marker");
	out.present = true;
	if (!dec.vec(prepared, "points", out.points, true) || !dec.vec(prepared, "stiffness", out.stiffness, !geometry_only) ||
			!dec.vec(prepared, "damping", out.damping, !geometry_only) || !dec.number(prepared, "reach", out.reach, true) ||
			!dec.vec(prepared, "surfaces", out.surfaces, false)) {
		return false;
	}
	const size_t count = out.points.size() / 3;
	if (out.points.empty() || out.points.size() % 3 != 0 || (!geometry_only && (out.stiffness.size() != count || out.damping.size() != count))) {
		return dec.fail("hull points/stiffness/damping sizes");
	}
	if (!out.surfaces.empty() && out.surfaces.size() % nk::kAirframeStride != 0) {
		return dec.fail("airframe friction table stride");
	}
	Dictionary lake;
	if (!dec.dict(prepared, "lake", lake, false) || !decode_lake(dec, lake, out.lake)) {
		return false;
	}
	if (prepared.has("lake_bounds_ne_m")) {
		std::vector<double> bounds;
		if (!dec.vec(prepared, "lake_bounds_ne_m", bounds, true)) {
			return false;
		}
		out.has_bounds = bounds.size() == 4;
		for (size_t i = 0; i < 4 && out.has_bounds; ++i) {
			out.bounds[i] = bounds[i];
		}
	}
	return true;
}

// NK-15c: the RC circuit under the wheels and the hull (nk_rc_track_binding.hpp); an empty dictionary is none.
bool decode_rc_track(Decoder &dec, const Dictionary &track, nk::RcTrackRef &out) {
	nk::RcTrackDecoder decoder;
	return decoder.decode(track, out) || dec.fail(decoder.error);
}

bool layout_int(Decoder &dec, const Dictionary &layout, const char *key, int &out) {
	if (!layout.has(key) || layout[key].get_type() != Variant::INT) {
		return dec.fail(std::string("layout.") + key + " must be an int");
	}
	const int64_t value = layout[key];
	if (value < -1 || value > std::numeric_limits<int>::max()) return dec.fail(std::string("layout index out of range: ") + key);
	out = static_cast<int>(value);
	return true;
}

bool decode_stage(Decoder &dec, const Dictionary &config, nk::StageModel &m) {
	m = nk::StageModel();
	const bool electric_requested = config.has("electric");
	const bool liquid_requested = config.has("liquid_source");
	const bool glow_requested = config.has("glow_snapshot");
	const bool prescribed_requested = config.has("prescribed");
	if (int(electric_requested) + int(liquid_requested) + int(glow_requested) + int(prescribed_requested) > 1) return dec.fail("multiple stage source families");
	// Session capabilities whose laws are not ported: the caller keeps the GDScript stage (D6).
	for (const char *flag : {"retractable", "glow", "coupled", "turbine", "liquid", "finite_fuel", "flaps",
				"spatial_weather", "turbulence", "vertical_atmosphere", "weather_pending_reset", "not_calm",
				"slipstream", "rotor_dynamics"}) {
		if (!config.has(flag) || config[flag].get_type() != Variant::BOOL) {
			return dec.fail(std::string("capability flag missing: ") + flag);
		}
		const bool weather_flag = std::string(flag) == "turbulence" || std::string(flag) == "vertical_atmosphere" ||
			std::string(flag) == "not_calm" || std::string(flag) == "spatial_weather";
		const bool electric_flag = electric_requested && (std::string(flag) == "coupled" || std::string(flag) == "rotor_dynamics");
		const bool liquid_flag = liquid_requested && (std::string(flag) == "coupled" || std::string(flag) == "rotor_dynamics" ||
			std::string(flag) == "liquid" || std::string(flag) == "finite_fuel" || std::string(flag) == "turbine");
		const bool glow_flag = glow_requested && (std::string(flag) == "coupled" || std::string(flag) == "rotor_dynamics" ||
			std::string(flag) == "glow" || std::string(flag) == "finite_fuel");
		const bool prescribed_flag = prescribed_requested && (std::string(flag) == "coupled" ||
			std::string(flag) == "rotor_dynamics" || std::string(flag) == "turbine");
		if (static_cast<bool>(config[flag]) && !glow_flag && !liquid_flag && !prescribed_flag && !(weather_flag && config.has("weather")) && !electric_flag &&
				std::string(flag) != "slipstream" && std::string(flag) != "flaps" && std::string(flag) != "retractable") {
			return dec.fail(std::string("unsupported session capability: ") + flag);
		}
	}
	Dictionary model, gear, lake, hull, layout, propulsion;
	if (!dec.dict(config, "model", model, true) || !dec.dict(config, "gear", gear, true) ||
			!dec.dict(config, "lake", lake, true) || !dec.dict(config, "hull", hull, true) ||
			!dec.dict(config, "layout", layout, true) || !dec.dict(model, "propulsion", propulsion, true)) {
		return false;
	}
	// SG-01. The normalized selector is explicit. A stopped powered installation
	// still decodes its propeller, including any locked-rotor drag.
	const auto matches = [](const Dictionary &d, const char *key, const char *value) {
		return d.has(key) && d[key].get_type() == Variant::STRING && String(d[key]) == value;
	};
	m.propulsion_absent = matches(propulsion, "kind", "absent");
	Dictionary caps;
	if (!dec.dict(model, "capabilities", caps, false)) return false;
	if (m.propulsion_absent != matches(caps, "propulsion_layout", "none") ||
			m.propulsion_absent != matches(caps, "energy", "receiver_ideal")) {
		return dec.fail("propulsion selector and supply capabilities differ");
	}
	if (m.propulsion_absent && (propulsion.size() != 1 || electric_requested || liquid_requested || glow_requested ||
			prescribed_requested || !gear.is_empty() || !lake.is_empty() || hull.is_empty() || !config.has("weather") ||
			bool(config["retractable"]) || bool(config["slipstream"]) || bool(config["flaps"]) ||
			!matches(caps, "gear", "locked_up") || !matches(caps, "landing_support", "authored_hull_v1") ||
			!matches(caps, "flaps", "not_simulated") || !matches(caps, "controls", "conventional"))) {
		return dec.fail("unsupported unpowered installation");
	}
	Dictionary prop_geometry = propulsion.duplicate();
	prop_geometry.erase("slipstream");
	if (electric_requested) {
		if (!propulsion.has("kind") || String(propulsion["kind"]) != "electric_prop" ||
				!static_cast<bool>(config["coupled"]) || !static_cast<bool>(config["rotor_dynamics"]) || !config.has("weather")) {
			return dec.fail("electric stage requires a coupled electric model and prepared weather");
		}
		for (const char *key : {"kind", "motor", "battery", "esc"}) prop_geometry.erase(key);
		Dictionary snapshot;
		if (!dec.dict(config, "electric", snapshot, true) || !nk::stage_snapshot_electric(model, snapshot, dec.error)) return false;
		for (const char *part : {"motor", "battery", "esc"}) {
			Dictionary supplied, actual;
			if (!dec.dict(snapshot, part, supplied, true) || !dec.dict(propulsion, part, actual, true)) return false;
			const Array keys = supplied.keys();
			for (int64_t i = 0; i < keys.size(); ++i) {
				if (!actual.has(keys[i]) || supplied[keys[i]] != actual[keys[i]]) return dec.fail("electric snapshot differs from the committed model");
			}
		}
		nk::ElectricBinding electric_candidate;
		const Dictionary prepared = electric_candidate.prepare_electric(snapshot);
		if (!static_cast<bool>(prepared["ok"])) return dec.fail("invalid prepared electric source");
		m.electric = true;
		m.electric_source = electric_candidate.model();
		std::vector<nk::R> inertia, inverse;
		if (!dec.vec(config, "inertia", inertia, true, 6) || !dec.vec(config, "inverse", inverse, true, 6)) return false;
		for (int i = 0; i < 6; ++i) {
			if (!nk::is_finite(inertia[i]) || !nk::is_finite(inverse[i])) return dec.fail("nonfinite fixed electric inertia");
			m.inertia[i] = inertia[i]; m.inverse[i] = inverse[i];
		}
		if (!model.has("inertia") || !nk::stage_snapshot_exact(config["inertia"], model["inertia"])) return dec.fail("electric inertia differs from the committed model");
		const auto expected_inverse = nk::liquid_inertia_inverse(m.inertia);
		for (int i = 0; i < 6; ++i) {
			if (nk::bits(m.inverse[i].v) != nk::bits(expected_inverse[i].v)) return dec.fail("electric inverse inertia differs from the reference tensor");
		}
	}
	if (glow_requested) {
		Dictionary snapshot;
		if (!static_cast<bool>(config["glow"]) || !static_cast<bool>(config["coupled"]) ||
				!static_cast<bool>(config["finite_fuel"]) || !config.has("weather") ||
				!dec.dict(config, "glow_snapshot", snapshot, true) || !dec.number(config, "gravity", m.gravity, true) ||
				!nk::is_finite(m.gravity)) return dec.fail("invalid glow stage prerequisites");
		if (!nk::stage_snapshot_glow(model, snapshot, dec.error)) return false;
		nk::GlowBinding candidate;
		const Dictionary prepared = candidate.prepare_glow(snapshot);
		if (!static_cast<bool>(prepared["ok"]) || !candidate.stage_model().ready) return dec.fail("invalid prepared glow lifecycle");
		m.glow = candidate.stage_model();
		Dictionary selected;
		for (const char *key : {"diameter", "offset", "ct", "cp", "rotor_inertia", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force", "stopped_drag"}) {
			if (propulsion.has(key)) selected[key] = propulsion[key];
		}
		prop_geometry = selected;
	}
	if (liquid_requested) {
		Dictionary snapshot;
		if (!static_cast<bool>(config["liquid"]) || !static_cast<bool>(config["finite_fuel"]) ||
				!config.has("weather") || !dec.dict(config, "liquid_source", snapshot, true) ||
				!dec.number(config, "gravity", m.gravity, true) || !nk::is_finite(m.gravity)) return dec.fail("invalid liquid stage prerequisites");
		if (!nk::stage_snapshot_liquid(model, snapshot, dec.error)) return false;
		nk::LiquidBinding candidate;
		const Dictionary prepared = candidate.prepare_liquid(snapshot);
		if (!static_cast<bool>(prepared["ok"])) return dec.fail("invalid prepared liquid source");
		m.liquid = candidate.stage_model();
		if (static_cast<bool>(config["turbine"]) == m.liquid.gas) return dec.fail("liquid source family mismatch");
		if (m.liquid.gas) {
			Dictionary selected;
			for (const char *key : {"diameter", "offset", "ct", "cp", "rotor_inertia", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force", "stopped_drag"}) {
				if (propulsion.has(key)) selected[key] = propulsion[key];
			}
			prop_geometry = selected;
		} else {
			for (int i = 0; i < 3; ++i) m.prop.offset[i] = m.liquid.turbine.intake_offset[i];
		}
	}
	if (prescribed_requested) {
		Dictionary snapshot;
		if (!config.has("weather") || static_cast<bool>(config["liquid"]) || static_cast<bool>(config["glow"]) ||
				static_cast<bool>(config["finite_fuel"]) || !dec.dict(config, "prescribed", snapshot, true)) return dec.fail("invalid prescribed stage prerequisites");
		nk::PrescribedBinding candidate;
		const Dictionary prepared = candidate.prepare_prescribed(snapshot, model);
		if (!static_cast<bool>(prepared["ok"])) return dec.fail(String(prepared["error"]).utf8().get_data());
		m.prescribed = candidate.model();
		if (static_cast<bool>(config["turbine"]) != m.prescribed.is_turbine() ||
				static_cast<bool>(config["coupled"]) != m.prescribed.coupled() ||
				static_cast<bool>(config["rotor_dynamics"]) != (m.prescribed.gas() || m.prescribed.continuous_turbine())) return dec.fail("prescribed source capability mismatch");
		if (m.prescribed.gas()) {
			Dictionary selected;
			for (const char *key : {"diameter", "offset", "ct", "cp", "rotor_inertia", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force", "stopped_drag"}) {
				if (propulsion.has(key)) selected[key] = propulsion[key];
			}
			prop_geometry = selected;
		} else {
			for (int i = 0; i < 3; ++i) m.prop.offset[i] = m.prescribed.turbine.intake_offset[i];
		}
		if (m.prescribed.coupled()) {
			std::vector<nk::R> inertia, inverse;
			if (!dec.vec(config, "inertia", inertia, true, 6) || !dec.vec(config, "inverse", inverse, true, 6)) return false;
			for (int i = 0; i < 6; ++i) {
				if (!nk::is_finite(inertia[i]) || !nk::is_finite(inverse[i])) return dec.fail("nonfinite prescribed inertia");
				m.inertia[i] = inertia[i]; m.inverse[i] = inverse[i];
			}
			if (!model.has("inertia") || !nk::stage_snapshot_exact(config["inertia"], model["inertia"])) return dec.fail("prescribed inertia differs from committed model");
			const auto expected_inverse = nk::liquid_inertia_inverse(m.inertia);
			for (int i = 0; i < 6; ++i) if (nk::bits(m.inverse[i].v) != nk::bits(expected_inverse[i].v)) return dec.fail("prescribed inverse inertia differs from reference");
		}
	}
	const bool needs_prop = !m.propulsion_absent && (!m.liquid.ready || m.liquid.gas) && !m.prescribed.is_turbine();
	if (!decode_aero(dec, model, m.aero) || (needs_prop && !decode_prop(dec, prop_geometry, m.prop)) ||
			!decode_gear(dec, static_cast<bool>(config["retractable"]) ? fixed_gear_source(gear) : gear, m.ground.gear)) {
		return false;
	}
	if (m.aero.flaps.enabled != static_cast<bool>(config["flaps"])) return dec.fail("flap capability and model differ");
	Dictionary slipstream;
	if (!dec.dict(propulsion, "slipstream", slipstream, false)) return false;
	nk::WakeBinding wake_candidate;
	const Dictionary wake_result = wake_candidate.prepare_wake(slipstream, m.aero, m.prop);
	if (!static_cast<bool>(wake_result["ok"]) || (!slipstream.is_empty()) != static_cast<bool>(config["slipstream"])) {
		return dec.fail("invalid wake model or capability flag");
	}
	m.wake = wake_candidate.model();
	// FWU-22: the hub H-force law needs a rotor with shaft dynamics (electric motor, glow installation or gas shaft)
	// and the quasi-static wake; the transported wash target samples the datum, not the hub (AircraftData refuses both).
	if (m.prop.hover_h_force > 0.0 && !(m.electric || m.glow.ready || (m.liquid.ready && m.liquid.gas) || m.prescribed.gas())) {
		return dec.fail("hover H-force requires a rotor with shaft dynamics");
	}
	if (m.prop.hover_h_force > 0.0 && m.wake.transport) return dec.fail("hover H-force requires the quasi-static wake");
	if (!config.has("surfaces") || config["surfaces"].get_type() != Variant::PACKED_FLOAT64_ARRAY ||
			!config.has("lake_valid") || config["lake_valid"].get_type() != Variant::BOOL ||
			!config.has("soft_hull") || config["soft_hull"].get_type() != Variant::BOOL) {
		return dec.fail("surfaces, lake_valid and soft_hull are required");
	}
	const PackedFloat64Array surfaces = config["surfaces"];
	if (!surfaces.is_empty()) m.ground.surfaces.values.assign(surfaces.ptr(), surfaces.ptr() + surfaces.size());
	m.ground.surfaces.valid = nk::surface_table_is_valid(m.ground.surfaces.values);
	m.ground.lake_valid = static_cast<bool>(config["lake_valid"]);
	if (!m.ground.lake_valid) m.ground.lake.present = !lake.is_empty();
	if (m.ground.lake_valid && !decode_lake(dec, lake, m.ground.lake)) {
		return false;
	}
	Dictionary rc_track;
	if (!dec.dict(config, "rc_track", rc_track, false) || !decode_rc_track(dec, rc_track, m.ground.track)) return false;
	if (m.ground.track && (!dec.number(config, "rc_relief_min_m", m.rc_relief_min, true) ||
			!nk::is_finite(m.rc_relief_min) || m.rc_relief_min.v < 0.0)) {
		return dec.fail("rc_relief_min_m");
	}
	if (static_cast<bool>(config["retractable"])) {
		if (!model.has("landing_gear") || !nk::stage_snapshot_exact(gear, model["landing_gear"])) return dec.fail("retractable snapshot differs from committed model");
		nk::GearBinding retraction;
		const Dictionary result = retraction.prepare_retractable(gear, m.ground);
		if (!static_cast<bool>(result["ok"])) return dec.fail("invalid retractable gear");
		m.retraction = retraction.model();
	}
	m.soft_hull = static_cast<bool>(config["soft_hull"]);
	if (m.propulsion_absent && (!m.soft_hull || m.ground.track)) return dec.fail("unpowered stage requires soft hull and plain terrain");
	if (m.soft_hull && !decode_hull(dec, hull, m.hull, m.liquid.ready || m.glow.ready)) {
		return false;
	}
	if (!dec.number(config, "density", m.density, true) ||
			!dec.number(config, "ground_effect_reach", m.ground_effect_reach, true)) {
		return false;
	}
	nk::StageLayout &L = m.layout;
	if (!layout_int(dec, layout, "aux_size", L.aux_size) || !layout_int(dec, layout, "rpm", L.rpm) ||
			!layout_int(dec, layout, "servo", L.servo) || !layout_int(dec, layout, "anchors", L.anchors) ||
			!layout_int(dec, layout, "anchor_count", L.anchor_count) || !layout_int(dec, layout, "downwash", L.downwash) ||
			!layout_int(dec, layout, "wheel_count", L.wheel_count) || !layout_int(dec, layout, "rotor_index", L.rotor_index) ||
			!layout_int(dec, layout, "wheel_index", L.wheel_index) || !layout_int(dec, layout, "brake_input", L.brake_input) ||
			!layout_int(dec, layout, "input_count", L.input_count)) {
		return false;
	}
	if (m.retraction.enabled && (!layout_int(dec, layout, "gear_aux", L.gear_aux) ||
			L.gear_aux < 0 || int64_t(L.gear_aux) + 1 >= L.aux_size)) return dec.fail("invalid retractable actuator layout");
	const int wash_count = m.wake.transport ? static_cast<int>(m.wake.pieces.size()) : 0;
	L.battery_size = m.electric_source.kind == nk::ElectricBatteryKind::PackEcm ? 9 + 2 * m.electric_source.pack.branches :
		(m.electric_source.kind == nk::ElectricBatteryKind::OcvResistance ? 3 : 0);
	const int source_count = m.electric ? 1 + L.battery_size : (m.liquid.ready ? 1 : (m.glow.ready ? 19 :
		(m.prescribed.coupled() || m.prescribed.continuous_turbine() ? 1 : 0)));
	if (m.glow.ready && m.wake.transport) return dec.fail("glow stage does not transport continuous wake pieces");
	if (L.rotor_index != wash_count || L.wheel_index != wash_count + source_count) {
		return dec.fail("continuous wash layout differs from prepared wake pieces");
	}
	const int64_t ground_value_count = int64_t(L.wheel_index) + L.wheel_count;
	const int64_t continuous_count = ground_value_count + (m.liquid.ready ? 2 : 0);
	if (m.liquid.ready && (!layout_int(dec, layout, "liquid_index", L.liquid_index) ||
			int64_t(L.liquid_index) != ground_value_count)) {
		return dec.fail("invalid liquid inventory layout");
	}
	if (m.ground.gear.contacts.size() > static_cast<size_t>(std::numeric_limits<int>::max())) {
		return dec.fail("gear contact count exceeds index range");
	}
	const int gear_count = static_cast<int>(m.ground.gear.contacts.size());
	if (L.wheel_count < 0 || L.anchor_count < 0 ||
			(L.wheel_count != 0 && L.wheel_count != gear_count) ||
			(L.anchor_count != 0 && L.anchor_count != gear_count) ||
			int64_t(L.anchor_count) * 3 > std::numeric_limits<int>::max() ||
			int64_t(L.anchors) + int64_t(L.anchor_count) * 3 > L.aux_size || int64_t(L.servo) + 2 >= L.aux_size ||
			L.rpm < 0 || L.rpm >= L.aux_size || L.downwash >= L.aux_size || L.servo < 0 || L.anchors < 0 ||
			ground_value_count < 0 || continuous_count > std::numeric_limits<int>::max()) {
		return dec.fail("unsupported or inconsistent layout");
	}
	if (config.has("weather")) {
		Dictionary snapshot;
		if (!dec.dict(config, "weather", snapshot, true) || !dec.number(config, "dt", m.dt, true) ||
				!nk::is_finite(m.dt) || m.dt <= 0.0 || !layout_int(dec, layout, "turbulence", L.turbulence)) {
			return dec.fail("weather needs a finite positive tick dt and turbulence layout");
		}
		if ((m.glow.ready || (m.electric && m.electric_source.kind == nk::ElectricBatteryKind::PackEcm)) && !snapshot.has("temperature_k")) {
			return dec.fail("pack stage requires the actual prepared atmosphere temperature");
		}
		nk::WeatherBinding candidate;
		const Dictionary prepared = candidate.prepare_weather(snapshot);
		if (!static_cast<bool>(prepared["ok"]) || candidate.is_spatial() != static_cast<bool>(config["spatial_weather"])) {
			return dec.fail("joint weather stage needs a matching valid snapshot");
		}
		m.weather = candidate.uniform_model();
		m.spatial_weather = candidate.is_spatial();
		m.spatial = candidate.spatial_model();
		if (m.spatial_weather) m.spatial_identity = std::make_shared<const nk::SpatialWeather>(m.spatial);
		if (m.weather.has_turbulence != static_cast<bool>(config["turbulence"]) ||
				m.weather.vertical_atmosphere != static_cast<bool>(config["vertical_atmosphere"]) ||
				(!m.spatial_weather && m.weather.calm == static_cast<bool>(config["not_calm"])) ||
				(m.weather.has_turbulence && (L.turbulence < 4 || int64_t(L.turbulence) + 7 != L.aux_size)) ||
				(!m.weather.has_turbulence && L.turbulence != -1)) {
			return dec.fail("weather snapshot and session capabilities/layout differ");
		}
		if (m.spatial_weather && m.aero.ys.size() != 6) return dec.fail("spatial stage requires six wing stations");
		m.has_weather = true;
	}
	if (m.propulsion_absent) {
		const int lag = L.downwash == -1 ? 0 : 1;
		if (continuous_count != 0 || L.input_count != 4 || L.rpm != 0 || L.servo != 1 || L.brake_input != -1 ||
				L.anchor_count != 0 || L.anchors != 4 || (lag && L.downwash != 4) ||
				(m.weather.has_turbulence && L.turbulence != 4 + lag) ||
				L.aux_size != 4 + lag + (m.weather.has_turbulence ? 7 : 0)) {
			return dec.fail("invalid unpowered body-only layout");
		}
	}
	return true;
}

bool read_deflections(const PackedFloat64Array &d, nk::Deflections &out) {
	if (d.size() != 4 && d.size() != 5) {
		return false;
	}
	out.elevator = d[0];
	out.aileron_right = d[1];
	out.aileron_left = d[2];
	out.rudder = d[3];
	out.flap = d.size() == 5 ? d[4] : 0.0;
	return true;
}

// NK-5g: GDScript exp/log/sin/cos are these engine utility functions; calling them keeps the pre-step's results
// the engine's own, bit for bit, whatever libm this library links.
double engine_exp(double x) { return godot::UtilityFunctions::exp(x); }
double engine_log(double x) { return godot::UtilityFunctions::log(x); }
double engine_sin(double x) { return godot::UtilityFunctions::sin(x); }
double engine_cos(double x) { return godot::UtilityFunctions::cos(x); }

bool config_bool(Decoder &dec, const Dictionary &d, const char *key, bool &out) {
	if (!d.has(key) || d[key].get_type() != Variant::BOOL) return dec.fail(std::string(key) + " must be a bool");
	out = static_cast<bool>(d[key]);
	return true;
}

bool config_int(Decoder &dec, const Dictionary &d, const char *key, int64_t &out) {
	if (!d.has(key) || d[key].get_type() != Variant::INT) return dec.fail(std::string(key) + " must be an int");
	out = static_cast<int64_t>(d[key]);
	return true;
}

// NK-5g: StageConfig.pre_step_config_for(session), checked against the prepared stage it extends.
bool decode_pre_step(Decoder &dec, const Dictionary &config, const nk::StageModel &m, nk::PreStepModel &p) {
	p = nk::PreStepModel();
	int64_t flap_aux = -1, flap_input = -1, input_count = 0, turbulence_index = -1, turbulence_seed = 0;
	if (!dec.only(config, "pre_step", {"servo_rate", "rpm_passthrough", "rpm_turbine", "rpm_shaft", "idle_rpm",
				"max_rpm", "rpm_lag", "flaps", "flap_extension_time", "flap_retraction_time", "flap_elevator_mix",
				"flap_aux", "flap_input", "retractable", "input_count", "lake_present", "downwash_length",
				"turbulence", "turbulence_index", "turbulence_sigma", "turbulence_tau", "turbulence_seed",
				"weight_on_wheels_threshold", "turbulence_uniform_denominator", "turbulence_max_uniform"}) ||
			!dec.number(config, "servo_rate", p.servo_rate, true) ||
			!config_bool(dec, config, "rpm_passthrough", p.rpm_passthrough) ||
			!config_bool(dec, config, "rpm_turbine", p.rpm_turbine) || !config_bool(dec, config, "rpm_shaft", p.rpm_shaft) ||
			!config_bool(dec, config, "flaps", p.flaps) || !config_bool(dec, config, "retractable", p.retractable) ||
			!config_bool(dec, config, "lake_present", p.lake_present) || !config_bool(dec, config, "turbulence", p.turbulence) ||
			!config_int(dec, config, "flap_aux", flap_aux) || !config_int(dec, config, "flap_input", flap_input) ||
			!config_int(dec, config, "input_count", input_count) ||
			!config_int(dec, config, "turbulence_index", turbulence_index) ||
			!config_int(dec, config, "turbulence_seed", turbulence_seed) ||
			!dec.number(config, "downwash_length", p.downwash_length, true) ||
			!dec.number(config, "weight_on_wheels_threshold", p.weight_on_wheels_threshold, true)) {
		return false;
	}
	// Propulsion.rpm_step reads prop.idle_rpm, max_rpm and lag; only that branch needs them.
	if (m.propulsion_absent && (p.rpm_passthrough || p.rpm_turbine || p.rpm_shaft ||
			config.has("idle_rpm") || config.has("max_rpm") || config.has("rpm_lag"))) {
		return dec.fail("unpowered pre-step has a propulsion law");
	}
	p.rpm_lag_ready = config.has("idle_rpm") && config.has("max_rpm") && config.has("rpm_lag");
	if (p.rpm_lag_ready && (!dec.number(config, "idle_rpm", p.idle_rpm, true) ||
			!dec.number(config, "max_rpm", p.max_rpm, true) || !dec.number(config, "rpm_lag", p.rpm_lag, true))) {
		return false;
	}
	if (p.flaps && (!dec.number(config, "flap_extension_time", p.flap_extension_time, true) ||
			!dec.number(config, "flap_retraction_time", p.flap_retraction_time, true) ||
			!dec.number(config, "flap_elevator_mix", p.flap_elevator_mix, true))) {
		return false;
	}
	const nk::StageLayout &L = m.layout;
	if (input_count != L.input_count || p.retractable != m.retraction.enabled || (p.retractable && L.gear_aux < 0) ||
			p.flaps != m.aero.flaps.enabled || flap_aux < -1 || flap_aux >= L.aux_size || flap_input < -1 ||
			flap_input >= input_count || (p.flaps && (flap_aux < 0 || flap_input < 0))) {
		return dec.fail("pre-step layout differs from the prepared stage");
	}
	p.flap_aux = static_cast<int>(flap_aux);
	p.flap_input = static_cast<int>(flap_input);
	p.input_count = static_cast<int>(input_count);
	if (p.turbulence) {
		std::vector<nk::R> sigma;
		if (turbulence_index != L.turbulence || turbulence_index < 0 || turbulence_index + 7 != L.aux_size ||
				!dec.vec(config, "turbulence_sigma", sigma, true, 3) || !dec.number(config, "turbulence_tau", p.turbulence_tau, true) ||
				!dec.number(config, "turbulence_uniform_denominator", p.turbulence_uniform_denominator, true) ||
				!dec.number(config, "turbulence_max_uniform", p.turbulence_max_uniform, true)) {
			return dec.fail("pre-step turbulence differs from the prepared weather layout");
		}
		for (int i = 0; i < 3; ++i) {
			if (!nk::is_finite(sigma[i]) || sigma[i].v < 0.0) return dec.fail("turbulence sigma must be finite and nonnegative");
			p.turbulence_sigma[i] = sigma[i];
		}
		// WindTurbulence.step's own refusals: a positive finite tau and a seed in [0, 4294967295].
		if (!nk::is_finite(p.turbulence_tau) || p.turbulence_tau.v <= 0.0 || turbulence_seed < 0 ||
				turbulence_seed > 4294967295LL) {
			return dec.fail("turbulence tau or seed is out of range");
		}
		p.turbulence_index = static_cast<int>(turbulence_index);
		p.turbulence_seed = turbulence_seed;
	}
	p.ready = true;
	return true;
}

} // namespace

class OpenRCNativeKernel : public godot::RefCounted {
	GDCLASS(OpenRCNativeKernel, godot::RefCounted)

	nk::GroundContext ground_;
	bool ground_ready_ = false;
	nk::AeroModel aero_;
	bool aero_ready_ = false;
	nk::PropModel prop_;
	bool prop_ready_ = false;
	nk::WeatherBinding weather_;
	nk::ElectricBinding electric_;
	nk::WakeBinding wake_;
	nk::GlowBinding glow_;
	nk::HelicopterBinding helicopter_;
	nk::LiquidBinding liquid_;
	nk::GearBinding gear_;
	nk::LiveHullBinding live_hull_;
	nk::WeatherGuard weather_guard_;
	nk::ConfigurationGuard configuration_guard_;
	bool guards_shared_ = false; // NK-11 D1: nk::GuardPair::shared, recomputed after each guard preparation
	std::unique_ptr<nk::sound::Core> sound_core_; // NK-7b: this instance's soundscape core, made on first bind
	std::unique_ptr<nk::sound::GroundCore> ground_core_; // NK-7d: this instance's ground audio core, made on first slot
	std::unique_ptr<nk::sound::MechanicalCore> mechanical_core_; // NK-7e: this instance's mechanical audio core
	std::unique_ptr<nk::sound::RowKeys> row_keys_; // NK-7f: made on the first rows
	std::unique_ptr<nk::voice::RenderKeys> voice_keys_; // NK-7l: made when a glow voice binds
	nk::voice::Bound voice_bound_; // NK-7l: that voice's literals
	std::vector<nk::WheelFrame> audio_frames_; // NK-7k: the contacts' frames of the last band rows or approach speeds
	std::unique_ptr<nk::render::ShadowParts> shadow_parts_; // NK-8a: one projected shadow's parts
	// NK-7g: flight audio's glow key names, made on the first call (never function-local statics).
	struct GlowAudioKeys {
		godot::StringName ok{"ok"}, family{"family"}, rpm{"rpm"}, running{"running"}, firing_fraction{"firing_fraction"},
			blade_count{"blade_count"}, phase_revolutions{"phase_revolutions"}, opportunity_count{"opportunity_count"},
			fire_count{"fire_count"}, firing_accumulator{"firing_accumulator"}, fuel_kg{"fuel_kg"},
			source_vibration{"source_vibration"}, errors{"errors"}, cycle_revolutions{"cycle_revolutions"},
			firing_order{"firing_order"}, phase_rad{"phase_rad"}, omega_rad_s{"omega_rad_s"}, alpha_rad_s2{"alpha_rad_s2"},
			constant_speed_assumption{"constant_speed_assumption"}, source_force_n{"source_force_n"},
			order_1x_force_cosine_n{"order_1x_force_cosine_n"}, order_1x_force_sine_n{"order_1x_force_sine_n"},
			order_2x_force_cosine_n{"order_2x_force_cosine_n"}, order_2x_force_sine_n{"order_2x_force_sine_n"},
			order_1x_force_peak_n{"order_1x_force_peak_n"}, order_2x_force_peak_n{"order_2x_force_peak_n"},
			opportunity_frequency_hz{"opportunity_frequency_hz"},
			mean_successful_fire_rate_hz{"mean_successful_fire_rate_hz"};
		godot::String max_rpm_text{"max_rpm"}, load_text{"load"}, throttle_text{"throttle"}, sample_tick_text{"sample_tick"};
	};
	std::unique_ptr<GlowAudioKeys> glow_audio_keys_;
	std::unique_ptr<nk::stats::SpeedWindow> stats_speed_; // NK-9a: one statistics detector's speed window
	std::unique_ptr<nk::stats::FixedWingSample> stats_sample_; // NK-9b: one statistics adapter's sample
	// NK-6u: the installed session's substep plan (nk_substeps.hpp) and the names its tick checks read.
	struct SubstepNames {
		godot::StringName joint{"_substeps_joint"}, plain{"_substeps"}, rc_track{"_rc_track"}, electric{"_electric_step"},
			step_policy{"step_policy"}, substeps_joint{"substeps_joint"}, substeps{"substeps"};
	};
	nk::SubstepPlan substep_plan_;
	uint64_t substep_session_id_ = 0;
	std::unique_ptr<SubstepNames> substep_names_;
	int64_t substep_answers_ = 0, substep_refined_ = 0;
	// NK-11b: the installed session whose own rotor_momentum the tick answers (prepare_rotor_momentum), the aux slot
	// it reads and its law (the prescribed turbine's or the propeller's); answers and callback calls from the tick.
	uint64_t rotor_session_id_ = 0;
	int64_t rotor_rpm_index_ = -1;
	bool rotor_turbine_ = false;
	int64_t rotor_answers_ = 0, rotor_calls_ = 0;
	// NK-11a: the installed session's electric step plan bound at installation (prepare_electric_plan): battery dynamic,
	// combined rotor index and pack supervision. The tick counts the contact pieces from the NK-6u substep plan.
	uint64_t electric_session_id_ = 0;
	int64_t electric_binding_[3] = {0, 0, 0};
	int64_t electric_answers_ = 0, electric_calls_ = 0, electric_pieces_ = 0;
	// NK-11a: the installed session's glow plan bound at installation (prepare_glow_plan): its GlowFlight script, the
	// recording events' definitions and reserve, the installation identity, and the prepared evaluator with its finish
	// terms (none: finish runs). The tick fetches the session's plan only when an event fires, for its transitions.
	uint64_t glow_bound_session_id_ = 0, glow_bound_script_id_ = 0, glow_bound_evaluator_id_ = 0;
	std::vector<nk::ResourceEvent> glow_bound_events_;
	nk::ResourceGlowLayout glow_bound_layout_;
	Variant glow_bound_identity_;
	bool glow_bound_terms_ready_ = false;
	std::array<double, nk::kGfTermCount> glow_bound_terms_{};
	int64_t glow_plan_ticks_ = 0, glow_plan_answers_ = 0, glow_plan_calls_ = 0, glow_plan_fetches_ = 0;
	int64_t glow_steady_flagged_ = 0, glow_steady_read_ = 0;
	static constexpr int64_t kGlowSteadyBits = 32 | 64, kGlowBitsPresent = 128;
	nk::MacosDomainGuard macos_domain_guard_;
	nk::MacosStartGuard macos_start_guard_;
	bool heli_stage_ready_ = false;
	nk::LakeTerrain no_lake_; // Environment.terrain (the ground-effect height) samples without the lake
	nk::StageModel stage_;
	std::vector<nk::R> wing_wake_ge_; // NK-5a scratch: no allocation per tick
	nk::ContactReach contact_reach_; // NK-5d: proxy bounds of the session's collision world
	std::vector<nk::R> compressions_scratch_; // NK-5e: endpoint compressions without a per-tick allocation
	std::vector<nk::R> facts_aux_;            // NK-5i: the endpoint aux for its air sample
	std::vector<nk::R> facts_scratch_;        // NK-5i: the endpoint facts answer
	nk::PreStepModel pre_model_; // NK-5g: the prepared stage's pre-step (FlightSession._pre_step)
	nk::PreStepScratch pre_scratch_;
	std::vector<double> pre_out_;
	int64_t pre_rng_state_ = 0;
	int64_t pre_step_calls_ = 0, pre_step_answers_ = 0;
	// NK-11 step 5: the fixed-wing tick context's base, bound at installation (prepare_flight_tick), and the tick
	// whose context set_flight_tick installed (-1: none, or one the family setters installed).
	struct FlightTickBase {
		bool ready = false;
		int family = 0; // 0 wheel, 1 electric, 2 liquid, 3 glow, 4 prescribed
		bool turbine = false, capture_base = false;
		int64_t rotor_index = -1;
		double stopped_rpm = 0.0;
	};
	FlightTickBase flight_tick_;
	int64_t tick_tag_ = -1;
	int64_t flight_tick_answers_ = 0, flight_tick_refusals_ = 0, flight_tick_stale_ = 0;
	// NK-11 step 6: the installed session's clear-contact plan (prepare_clear_plan), this tick's session bits from
	// set_flight_tick, and the count of each answer and refusal reason (clear_marker_stats).
	enum ClearReason : int {
		kClearAnswer, kClearQuiet, kClearUnbound, kClearStale, kClearDisabled, kClearForeign, kClearGear, kClearNoMass,
		kClearStore, kClearScenery, kClearLake, kClearWorldInvalid, kClearLakeInputs, kClearSceneryState, kClearTerminal,
		kClearCircuit,
		kClearReasonCount
	};
	static constexpr const char *kClearReasonNames[kClearReasonCount] = {"answers", "quiet", "unbound", "stale",
		"disabled", "foreign_callback", "gear", "no_mass_family", "store", "scenery_reach", "lake_reach", "world_invalid",
		"lake_inputs", "scenery_state", "terminal", "rc_track"};
	struct ClearPlan {
		bool ready = false;
		uint64_t session_id = 0;
		int64_t mass_mode = 0, store_index = 0, gear_aux = -1;
		bool lake = false, lake_valid = false, hull = false, retractable = false;
		double hull_reach = 0.0, lake_threshold = 0.0, reach = 0.0, reach_up = 0.0;
		PackedFloat64Array crash_hull, lake_bank;
		godot::StringName mass{"_resolve_mass_contact_step"}, plain{"_resolve_collision_step"},
			marker{"_native_clear_marker"};
	};
	std::unique_ptr<ClearPlan> clear_plan_;
	int64_t clear_flags_ = 0;
	std::array<int64_t, kClearReasonCount> clear_counts_{};
	int64_t clear_reference_calls_ = 0;
	bool stage_ready_ = false;
	nk::TickContext tick_;
	// The binding converts Godot arrays once per call, into storage sized at
	// preparation. The same non-reentrant session owner uses both entry points.
	mutable std::vector<nk::R> continuous_scratch_;
	int64_t stage_calls_ = 0;
	bool stage_timing_ = false;
	double stage_ns_ = 0.0;
	int64_t context_calls_ = 0;
	// NK-6a: the tick integrator's counters and scratch (one non-reentrant tick owner).
	int64_t tick_calls_ = 0, tick_answers_ = 0, tick_faults_ = 0;
	int64_t glow_firing_calls_ = 0, glow_firing_answers_ = 0; // NK-6b
	// NK-6e: the glow installation's bounds for GlowFlight.valid and mass_context.
	struct GlowValidity {
		bool ready = false;
		nk::R max_rpm = 0.0, total_capacity = 0.0, capacity = 0.0, line_capacity = 0.0, unusable = 0.0, cycle = 0.0;
		bool has_line = false, family_ok = false;
	};
	GlowValidity glow_validity_;
	int64_t glow_mass_calls_ = 0;
	std::vector<nk::R> terminal_amounts_;
	std::vector<nk::R> wheel_rows_;
	std::vector<nk::R> wheel_rows_loads_;
	std::vector<nk::R> wheel_rows_rates_;
	int64_t wheel_rows_answers_ = 0;
	bool hull_guard_ready_ = false;
	double hull_guard_crash_depth_ = 0.0;
	std::vector<nk::R> glow_finish_out_;
	int64_t glow_finish_answers_ = 0;
	// NK-11g: settled ticks with the engine off offered to the steady finish, and those it answered.
	int64_t glow_engine_off_ticks_ = 0, glow_engine_off_answers_ = 0;
	bool prop_strike_ready_ = false;
	nk::R prop_hub_[3] = {0.0, 0.0, 0.0};
	nk::R prop_axis_[3] = {0.0, 0.0, 0.0};
	double prop_radius_ = 0.0;
	bool liquid_terminal_ready_ = false;
	bool glow_terminal_ready_ = false;
	double glow_terminal_crash_depth_ = 0.0;
	std::vector<double> glow_terminal_stores_;
	double liquid_terminal_crash_depth_ = 0.0;
	int64_t terminal_calls_ = 0;
	int64_t terminal_quiet_ = 0;
	int64_t hull_rows_calls_ = 0;
	int64_t hull_rows_answers_ = 0;
	nk::HullDiagnostics hull_diagnostics_;
	std::vector<nk::R> hull_rows_scratch_;
	nk::R tick_mass_ = 0.0, tick_gravity_ = 0.0;
	nk::R tick_inertia_[6] = {}, tick_inertia_inv_[6] = {};
	nk::StageResult tick_stage_result_;
	// NK-13: each caller of nk::stage_evaluate writes into its own result, kept with its storage between calls:
	// integrate_tick's joint stage (tick_current_, read until its result is built) and RK stages
	// (tick_stage_result_), the bound stage/body_loads (stage_result_) and glow_firing_at (glow_firing_result_, which
	// runs inside integrate_tick while tick_current_ is live). stage_scratch_ is reused by every evaluation and holds
	// nothing between them. All are released when a new stage is prepared.
	nk::StageResult tick_current_, stage_result_, glow_firing_result_;
	nk::StageScratch stage_scratch_;
	bool posed_ground_seeded_ = false; // tick_.posed_ground holds the prepared surfaces and lake (set_tick_context)
	nk::TickRk4Scratch tick_rk4_;
	std::vector<nk::R> tick_combined_, tick_first_, tick_next_, tick_event_times_;
	bool rejection_diagnostics_enabled_ = false;
	bool rejection_valid_ = false;
	bool diagnostic_context_ready_ = false;
	nk::GlowStageRejection rejection_;
	// These two COW references pin the exact tick handoff without copying its
	// arrays on every diagnostic tick; detached copies are made only on refusal.
	PackedFloat64Array diagnostic_context_inputs_, diagnostic_context_deflections_;
	PackedFloat64Array rejection_body_, rejection_continuous_, rejection_aux_, rejection_inputs_, rejection_deflections_;
	double rejection_stage_time_ = 0.0, rejection_tick_time_ = 0.0, rejection_brake_ = 0.0, rejection_throttle_ = 0.0;
	bool rejection_engine_running_ = false, rejection_injected_cut_ = false;
	int64_t rejection_stage_call_ = 0, rejection_context_call_ = 0;

	void clear_stage_rejection() {
		if (rejection_valid_) {
			rejection_body_ = PackedFloat64Array();
			rejection_continuous_ = PackedFloat64Array();
			rejection_aux_ = PackedFloat64Array();
			rejection_inputs_ = PackedFloat64Array();
			rejection_deflections_ = PackedFloat64Array();
		}
		rejection_valid_ = false;
		rejection_.code = nk::GlowRejectionCode::None;
	}

	void clear_diagnostic_context() {
		diagnostic_context_ready_ = false;
		diagnostic_context_inputs_ = PackedFloat64Array();
		diagnostic_context_deflections_ = PackedFloat64Array();
	}

	bool rejection_trial_is_valid(const PackedFloat64Array &body, const PackedFloat64Array &continuous, double t) const {
		if (!diagnostic_context_ready_ || !stage_ready_ || !stage_.glow.ready || !tick_.ready || !tick_.power_ready ||
				rejection_.code != nk::GlowRejectionCode::StoppedReverseDrive ||
				(rejection_.origin != nk::GlowRejectionOrigin::Direct && rejection_.origin != nk::GlowRejectionOrigin::FeedEndpoint) ||
				!std::isfinite(rejection_.rpm) || rejection_.rpm != 0.0 ||
				!std::isfinite(rejection_.demand_nm) || !std::isfinite(rejection_.friction_nm) || rejection_.friction_nm < 0.0 ||
				!(rejection_.demand_nm < -rejection_.friction_nm) || !std::isfinite(rejection_.prop_load_torque_nm) ||
				!std::isfinite(rejection_.axial_acceleration_rad_s2) || !std::isfinite(rejection_.rotor_inertia_kg_m2) ||
				rejection_.rotor_inertia_kg_m2 <= 0.0 ||
				(rejection_.origin == nk::GlowRejectionOrigin::FeedEndpoint &&
						(!std::isfinite(rejection_.feed_factor) || (rejection_.feed_factor != 0.0 && rejection_.feed_factor != 2.0))) ||
				body.size() != kStateSize || continuous.size() > kMaxDiagnosticContinuousSize ||
				continuous.size() != stage_.layout.wheel_index + stage_.layout.wheel_count ||
				stage_.layout.rotor_index < 0 || stage_.layout.rotor_index >= continuous.size() ||
				continuous[stage_.layout.rotor_index] != 0.0 || !std::isfinite(t) || t < 0.0 ||
				static_cast<int64_t>(tick_.aux.size()) != stage_.layout.aux_size ||
				tick_.aux.size() > static_cast<size_t>(kMaxDiagnosticAuxSize) || diagnostic_context_inputs_.size() != stage_.layout.input_count ||
				diagnostic_context_inputs_.size() > kMaxDiagnosticInputSize ||
				(diagnostic_context_deflections_.size() != 4 && diagnostic_context_deflections_.size() != 5) ||
				!nk::is_finite(tick_.time_now) || tick_.time_now.v < 0.0 || !nk::is_finite(tick_.brake) ||
				!nk::is_finite(tick_.throttle) || tick_.throttle.v < 0.0 || tick_.throttle.v > 1.0) return false;
		for (int64_t i = 0; i < body.size(); ++i) if (!std::isfinite(body[i])) return false;
		for (int64_t i = 0; i < continuous.size(); ++i) if (!std::isfinite(continuous[i])) return false;
		for (nk::R value : tick_.aux) if (!nk::is_finite(value)) return false;
		for (int64_t i = 0; i < diagnostic_context_inputs_.size(); ++i) if (!std::isfinite(diagnostic_context_inputs_[i])) return false;
		for (int64_t i = 0; i < diagnostic_context_deflections_.size(); ++i) if (!std::isfinite(diagnostic_context_deflections_[i])) return false;
		const double qnorm = body[6] * body[6] + body[7] * body[7] + body[8] * body[8] + body[9] * body[9];
		return std::isfinite(qnorm) && qnorm > nk::kGd1eMinus24;
	}

	void capture_stage_rejection(const PackedFloat64Array &body, const PackedFloat64Array &continuous, double t) {
		rejection_body_ = body.duplicate();
		rejection_continuous_ = continuous.duplicate();
		rejection_aux_ = pack(tick_.aux);
		rejection_inputs_ = diagnostic_context_inputs_.duplicate();
		rejection_deflections_ = diagnostic_context_deflections_.duplicate();
		rejection_stage_time_ = t;
		rejection_tick_time_ = tick_.time_now.v;
		rejection_brake_ = tick_.brake.v;
		rejection_throttle_ = tick_.throttle.v;
		rejection_engine_running_ = tick_.power_enabled;
		rejection_injected_cut_ = tick_.injected_cut;
		rejection_stage_call_ = stage_calls_;
		rejection_context_call_ = context_calls_;
		rejection_valid_ = true;
	}

protected:
	// NK-10: a timed method binds through nk_timed (nk_method_timing.hpp); every other method binds directly.
#define NK_TIMED(id, method) nk_timed_bind<nk::Timed::id, &OpenRCNativeKernel::method>(&OpenRCNativeKernel::method)
	static void _bind_methods() {
		using godot::D_METHOD;
		godot::ClassDB::bind_method(D_METHOD("wreck_cluster_labels", "boxes"), NK_TIMED(kWreckClusterLabels, wreck_cluster_labels));
		godot::ClassDB::bind_method(D_METHOD("prepare_configuration_guard", "session", "identity"), &OpenRCNativeKernel::prepare_configuration_guard);
		godot::ClassDB::bind_method(D_METHOD("configuration_guard_matches", "session"), NK_TIMED(kConfigurationGuardMatches, configuration_guard_matches));
		godot::ClassDB::bind_method(D_METHOD("configuration_guard_profile", "session", "iterations"), &OpenRCNativeKernel::configuration_guard_profile);
		godot::ClassDB::bind_method(D_METHOD("configuration_guard_plan_ready"), &OpenRCNativeKernel::configuration_guard_plan_ready);
		godot::ClassDB::bind_method(D_METHOD("weather_guard_plan_ready"), &OpenRCNativeKernel::weather_guard_plan_ready);
		godot::ClassDB::bind_method(D_METHOD("weather_guard_profile", "session", "iterations"), &OpenRCNativeKernel::weather_guard_profile);
		godot::ClassDB::bind_method(D_METHOD("set_weather_frozen_roots", "enabled"), &OpenRCNativeKernel::set_weather_frozen_roots);
		godot::ClassDB::bind_method(D_METHOD("weather_frozen_stats"), &OpenRCNativeKernel::weather_frozen_stats);
		godot::ClassDB::bind_method(D_METHOD("guards_match", "session"), NK_TIMED(kGuardsMatch, guards_match));
		godot::ClassDB::bind_method(D_METHOD("guards_match_leaf_refs", "session"), NK_TIMED(kGuardsMatchLeafRefs, guards_match_leaf_refs));
		godot::ClassDB::bind_method(D_METHOD("guards_shared"), &OpenRCNativeKernel::guards_shared);
		godot::ClassDB::bind_method(D_METHOD("prepare_macos_domain_guard", "world", "field"), &OpenRCNativeKernel::prepare_macos_domain_guard);
		godot::ClassDB::bind_method(D_METHOD("macos_domain_guard_matches", "world", "field"), NK_TIMED(kMacosDomainGuardMatches, macos_domain_guard_matches));
		godot::ClassDB::bind_method(D_METHOD("macos_domain_guard_matches_held", "world", "field"), NK_TIMED(kMacosDomainGuardMatchesHeld, macos_domain_guard_matches_held));
		godot::ClassDB::bind_method(D_METHOD("prepare_macos_start_guard", "start"), &OpenRCNativeKernel::prepare_macos_start_guard);
		godot::ClassDB::bind_method(D_METHOD("macos_start_guard_matches", "start"), NK_TIMED(kMacosStartGuardMatches, macos_start_guard_matches));
		godot::ClassDB::bind_method(D_METHOD("prepare_heli_stage", "snapshot", "weather"), &OpenRCNativeKernel::prepare_heli_stage);
		godot::ClassDB::bind_method(D_METHOD("set_heli_tick_context", "tick"), NK_TIMED(kSetHeliTickContext, set_heli_tick_context));
		godot::ClassDB::bind_method(D_METHOD("heli_last_failure"), &OpenRCNativeKernel::heli_last_failure);
		godot::ClassDB::bind_method(D_METHOD("set_glow_context", "throttle", "engine_running", "injected_cut"), NK_TIMED(kSetGlowContext, set_glow_context));
		godot::ClassDB::bind_method(D_METHOD("set_stage_rejection_diagnostics", "enabled"), &OpenRCNativeKernel::set_stage_rejection_diagnostics);
		godot::ClassDB::bind_method(D_METHOD("stage_rejection_diagnostic"), &OpenRCNativeKernel::stage_rejection_diagnostic);
		godot::ClassDB::bind_method(D_METHOD("set_preview_context", "body", "continuous", "capture"), NK_TIMED(kSetPreviewContext, set_preview_context));
		godot::ClassDB::bind_method(D_METHOD("prepare_flight_tick", "plan"), &OpenRCNativeKernel::prepare_flight_tick);
		godot::ClassDB::bind_method(D_METHOD("set_flight_tick", "tag", "aux", "inputs", "deflections", "body", "continuous",
			"time_now", "throttle", "flags"), NK_TIMED(kSetFlightTick, set_flight_tick));
		godot::ClassDB::bind_method(D_METHOD("flight_tick_stats"), &OpenRCNativeKernel::flight_tick_stats);
		godot::ClassDB::bind_method(D_METHOD("prepare_clear_plan", "session", "plan"), &OpenRCNativeKernel::prepare_clear_plan);
		godot::ClassDB::bind_method(D_METHOD("clear_marker_probe", "model", "previous", "candidate", "values", "next_values",
			"aux", "tick"), &OpenRCNativeKernel::clear_marker_probe);
		godot::ClassDB::bind_method(D_METHOD("clear_marker_stats"), &OpenRCNativeKernel::clear_marker_stats);
		godot::ClassDB::bind_method(D_METHOD("prepare_weather_guard", "session", "identity"), &OpenRCNativeKernel::prepare_weather_guard);
		godot::ClassDB::bind_method(D_METHOD("weather_guard_matches", "session"), NK_TIMED(kWeatherGuardMatches, weather_guard_matches));
		godot::ClassDB::bind_method(D_METHOD("prepare_liquid", "snapshot"), &OpenRCNativeKernel::prepare_liquid);
		godot::ClassDB::bind_method(D_METHOD("liquid_mass_component", "usable"), &OpenRCNativeKernel::liquid_mass_component);
		godot::ClassDB::bind_method(D_METHOD("liquid_gas_laws_component", "rpm", "throttle", "axial", "rho", "charge", "shaft_power", "running"), &OpenRCNativeKernel::liquid_gas_laws_component);
		godot::ClassDB::bind_method(D_METHOD("liquid_gas_component", "body", "external", "prop_air", "datum_air", "explicit_air", "stage", "running", "gravity"), &OpenRCNativeKernel::liquid_gas_component);
		godot::ClassDB::bind_method(D_METHOD("liquid_turbine_component", "body", "datum_air", "explicit_air", "stage", "running"), &OpenRCNativeKernel::liquid_turbine_component);
		godot::ClassDB::bind_method(D_METHOD("prepare_retractable", "source"), &OpenRCNativeKernel::prepare_retractable);
		godot::ClassDB::bind_method(D_METHOD("gear_component", "part", "body", "air", "extension", "density", "ambient_delta", "target", "dt"), &OpenRCNativeKernel::gear_component);
		godot::ClassDB::bind_method(D_METHOD("gear_wheels_component", "body", "extension", "steer", "anchors", "speeds", "brake"), &OpenRCNativeKernel::gear_wheels_component);
		godot::ClassDB::bind_method(D_METHOD("prepare_live_hull", "source"), &OpenRCNativeKernel::prepare_live_hull);
		godot::ClassDB::bind_method(D_METHOD("live_hull_component", "body", "properties"), &OpenRCNativeKernel::live_hull_component);

		godot::ClassDB::bind_method(D_METHOD("backend_identity"), &OpenRCNativeKernel::backend_identity);
		godot::ClassDB::bind_method(D_METHOD("prepare_ground", "gear", "surfaces", "lake", "lake_valid"),
			&OpenRCNativeKernel::prepare_ground);
		godot::ClassDB::bind_method(D_METHOD("terrain_sample", "north", "east", "with_lake"), &OpenRCNativeKernel::terrain_sample);
		godot::ClassDB::bind_method(D_METHOD("stage_terrain_sample", "north", "east", "surfaces"),
			NK_TIMED(kStageTerrainSample, stage_terrain_sample));
		godot::ClassDB::bind_method(D_METHOD("surface_table_is_valid", "surfaces"), &OpenRCNativeKernel::surface_table_is_valid);
		godot::ClassDB::bind_method(D_METHOD("wheels_evaluate", "s", "steer", "anchors", "speeds", "brake"),
			&OpenRCNativeKernel::wheels_evaluate);
		godot::ClassDB::bind_method(D_METHOD("wheels_compressions", "s"), &OpenRCNativeKernel::wheels_compressions);
		godot::ClassDB::bind_method(D_METHOD("prepare_rc_track", "track"), &OpenRCNativeKernel::prepare_rc_track);
		godot::ClassDB::bind_method(D_METHOD("rc_track_bounds"), &OpenRCNativeKernel::rc_track_bounds);
		godot::ClassDB::bind_method(D_METHOD("rc_track_sample", "north", "east"), &OpenRCNativeKernel::rc_track_sample);
		godot::ClassDB::bind_method(D_METHOD("rc_track_upper_bound", "north", "east", "reach"),
			&OpenRCNativeKernel::rc_track_upper_bound);
		godot::ClassDB::bind_method(D_METHOD("rc_track_crossing", "previous", "candidate", "hull", "minimum_relief", "budget",
				"prove"), &OpenRCNativeKernel::rc_track_crossing);
		godot::ClassDB::bind_method(D_METHOD("stage_rc_track_hit", "previous", "candidate", "hull"),
			NK_TIMED(kStageRcTrackHit, stage_rc_track_hit));
		godot::ClassDB::bind_method(D_METHOD("prepare_aero", "model"), &OpenRCNativeKernel::prepare_aero);
		godot::ClassDB::bind_method(D_METHOD("prepare_propeller", "model"), &OpenRCNativeKernel::prepare_propeller);
		godot::ClassDB::bind_method(D_METHOD("prepare_weather", "config"), &OpenRCNativeKernel::prepare_weather);
		godot::ClassDB::bind_method(D_METHOD("weather_component", "position", "time", "aux", "turbulence_index", "dt"),
			&OpenRCNativeKernel::weather_component);
		godot::ClassDB::bind_method(D_METHOD("air_component", "down"), &OpenRCNativeKernel::air_component);
		godot::ClassDB::bind_method(D_METHOD("temperature_component", "down"), &OpenRCNativeKernel::temperature_component);
		godot::ClassDB::bind_method(D_METHOD("prepare_electric", "snapshot"), &OpenRCNativeKernel::prepare_electric);
		godot::ClassDB::bind_method(D_METHOD("electric_component", "rpm", "duty", "block", "enabled", "ambient_k", "cooling_mps"),
			&OpenRCNativeKernel::electric_component);
		godot::ClassDB::bind_method(D_METHOD("electric_coupling_component", "body", "stage", "block", "inertia", "inverse", "external", "enabled"),
			&OpenRCNativeKernel::electric_coupling_component);
		godot::ClassDB::bind_method(D_METHOD("prepare_wake", "slipstream"), &OpenRCNativeKernel::prepare_wake);
		godot::ClassDB::bind_method(D_METHOD("wake_component", "part", "body", "wind", "rho", "deflections", "rpm",
			"thrust_torque", "downwash", "lagged", "source_delta"), &OpenRCNativeKernel::wake_component);
		godot::ClassDB::bind_method(D_METHOD("spatial_aero_component", "body", "wind", "rho", "controls", "deltas",
			"downwash", "ground_up", "continuation"), &OpenRCNativeKernel::spatial_aero_component);
		godot::ClassDB::bind_method(D_METHOD("spatial_flow_component", "body", "time", "rho", "aux", "turbulence_index", "dt"),
			&OpenRCNativeKernel::spatial_flow_component);
		godot::ClassDB::bind_method(D_METHOD("spatial_wake_component", "body", "time", "rho", "controls", "rpm", "tq", "downwash",
			"lagged", "aux", "turbulence_index", "dt"), &OpenRCNativeKernel::spatial_wake_component);
		godot::ClassDB::bind_method(D_METHOD("prepare_glow", "snapshot"), &OpenRCNativeKernel::prepare_glow);
		godot::ClassDB::bind_method(D_METHOD("glow_source_component", "rpm", "admission", "mixture", "dry_density", "running", "firing"),
			&OpenRCNativeKernel::glow_source_component);
		godot::ClassDB::bind_method(D_METHOD("glow_blade_component", "rpm", "axial_speed", "density"), &OpenRCNativeKernel::glow_blade_component);
		godot::ClassDB::bind_method(D_METHOD("glow_mass_component", "amounts"), &OpenRCNativeKernel::glow_mass_component);
		godot::ClassDB::bind_method(D_METHOD("glow_body_component", "body", "amounts", "force", "moment", "gravity", "rotor"),
			&OpenRCNativeKernel::glow_body_component);
		godot::ClassDB::bind_method(D_METHOD("glow_feed_component", "remaining", "capacity", "unusable", "admission", "rpm",
			"force", "mass", "arm", "alpha", "omega"), &OpenRCNativeKernel::glow_feed_component);
		godot::ClassDB::bind_method(D_METHOD("prepare_helicopter", "snapshot"), &OpenRCNativeKernel::prepare_helicopter);
		godot::ClassDB::bind_method(D_METHOD("heli_component", "body", "continuous", "time", "tick", "wind"),
			&OpenRCNativeKernel::heli_component);
		godot::ClassDB::bind_method(D_METHOD("propeller_component", "s", "air", "rho", "rpm", "local_hub", "explicit_air"),
			&OpenRCNativeKernel::propeller_component);
		godot::ClassDB::bind_method(D_METHOD("aero_component", "which", "s", "wind", "rho", "d", "downwash_cl", "ground_up"),
			&OpenRCNativeKernel::aero_component);
		godot::ClassDB::bind_method(D_METHOD("aero_loads", "s", "wind", "rho", "d", "downwash_cl", "ground_up"),
			&OpenRCNativeKernel::aero_loads);
		godot::ClassDB::bind_method(D_METHOD("stage_wing_wake", "s", "air", "d", "ground_up"),
			NK_TIMED(kStageWingWake, stage_wing_wake));
		godot::ClassDB::bind_method(D_METHOD("prepare_reach_world", "proxies"), &OpenRCNativeKernel::prepare_reach_world);
		godot::ClassDB::bind_method(D_METHOD("clear_reach_world"), &OpenRCNativeKernel::clear_reach_world);
		godot::ClassDB::bind_method(D_METHOD("stage_compressions", "s", "aux"), NK_TIMED(kStageCompressions, stage_compressions));
		godot::ClassDB::bind_method(D_METHOD("stage_wheel_rows", "s", "aux", "steer", "anchors", "speeds", "brake"),
			NK_TIMED(kStageWheelRows, stage_wheel_rows));
		godot::ClassDB::bind_method(D_METHOD("stage_wheel_audio_rows", "s", "aux", "steer", "anchors", "speeds", "brake",
			"arms", "ids", "reference_load", "time_s", "surfaces", "support"), NK_TIMED(kStageWheelAudioRows, stage_wheel_audio_rows));
		godot::ClassDB::bind_method(D_METHOD("stage_wheel_approach_speeds", "s", "aux", "steer", "arms"),
			NK_TIMED(kStageWheelApproachSpeeds, stage_wheel_approach_speeds));
		godot::ClassDB::bind_method(D_METHOD("wheel_rows_answers"), &OpenRCNativeKernel::wheel_rows_answers);
		godot::ClassDB::bind_method(D_METHOD("state_valid", "s"), NK_TIMED(kStateValid, state_valid));
		godot::ClassDB::bind_method(D_METHOD("sound_doppler", "source", "listener", "source_velocity", "listener_velocity",
			"sound_speed"), &OpenRCNativeKernel::sound_doppler);
		godot::ClassDB::bind_method(D_METHOD("sound_targets", "values", "exhaust", "listener", "source"),
			&OpenRCNativeKernel::sound_targets);
		godot::ClassDB::bind_method(D_METHOD("sound_humidity", "relative_humidity_pct", "temperature_k", "pressure_pa"),
			&OpenRCNativeKernel::sound_humidity);
		godot::ClassDB::bind_method(D_METHOD("sound_absorption_cutoff", "path_m", "temperature_k", "pressure_pa", "humidity_pct"),
			&OpenRCNativeKernel::sound_absorption_cutoff);
		godot::ClassDB::bind_method(D_METHOD("sound_screening", "source", "listener", "boxes"), &OpenRCNativeKernel::sound_screening);
		godot::ClassDB::bind_method(D_METHOD("sound_activity", "sun_elevation", "wind_speed", "temperature_c"),
			&OpenRCNativeKernel::sound_activity);
		godot::ClassDB::bind_method(D_METHOD("sound_distance_gain", "distance_m"), &OpenRCNativeKernel::sound_distance_gain);
		godot::ClassDB::bind_method(D_METHOD("sound_core_bind", "voices", "glow_player", "absorption_filter", "screen_filter",
			"trees", "canopies", "kind", "state"), &OpenRCNativeKernel::sound_core_bind);
		godot::ClassDB::bind_method(D_METHOD("sound_core_bind_bank", "players", "layers", "family", "profile_max_rpm", "trim_db",
			"state"), &OpenRCNativeKernel::sound_core_bind_bank);
		godot::ClassDB::bind_method(D_METHOD("sound_core_frame", "snapshot", "delta", "flags"),
			NK_TIMED(kSoundCoreFrame, sound_core_frame));
		godot::ClassDB::bind_method(D_METHOD("sound_core_events", "species_levels"), NK_TIMED(kSoundCoreEvents, sound_core_events));
		godot::ClassDB::bind_method(D_METHOD("sound_core_heard", "snapshot"), NK_TIMED(kSoundCoreHeard, sound_core_heard));
		godot::ClassDB::bind_method(D_METHOD("sound_core_reset", "absorption"), &OpenRCNativeKernel::sound_core_reset);
		godot::ClassDB::bind_method(D_METHOD("sound_core_state"), &OpenRCNativeKernel::sound_core_state);
		godot::ClassDB::bind_method(D_METHOD("sound_core_history_size"), &OpenRCNativeKernel::sound_core_history_size);
		godot::ClassDB::bind_method(D_METHOD("ground_core_open"), &OpenRCNativeKernel::ground_core_open);
		godot::ClassDB::bind_method(D_METHOD("ground_core_bind_slot", "id", "roll", "impact", "roll_offset", "stream_lengths"),
			&OpenRCNativeKernel::ground_core_bind_slot);
		godot::ClassDB::bind_method(D_METHOD("ground_core_observe", "snapshot"), NK_TIMED(kGroundCoreObserve, ground_core_observe));
		godot::ClassDB::bind_method(D_METHOD("ground_core_touchdown_possible"), NK_TIMED(kGroundCoreTouchdownPossible, ground_core_touchdown_possible));
		godot::ClassDB::bind_method(D_METHOD("ground_core_touchdown_possible_at", "identities", "compressions"),
			NK_TIMED(kGroundCoreTouchdownPossibleAt, ground_core_touchdown_possible_at));
		godot::ClassDB::bind_method(D_METHOD("ground_core_note_skipped_tick", "tick", "identities", "approaches"),
			NK_TIMED(kGroundCoreNoteSkippedTick, ground_core_note_skipped_tick));
		godot::ClassDB::bind_method(D_METHOD("ground_core_pending_slots", "tick", "paused"),
			NK_TIMED(kGroundCorePendingSlots, ground_core_pending_slots));
		godot::ClassDB::bind_method(D_METHOD("ground_core_frame", "tick", "paused", "engine_power", "delta", "listener",
			"tick_rate_hz", "seed"), NK_TIMED(kGroundCoreFrame, ground_core_frame));
		godot::ClassDB::bind_method(D_METHOD("ground_core_stop"), &OpenRCNativeKernel::ground_core_stop);
		godot::ClassDB::bind_method(D_METHOD("ground_core_reset"), &OpenRCNativeKernel::ground_core_reset);
		godot::ClassDB::bind_method(D_METHOD("ground_core_release_buses"), &OpenRCNativeKernel::ground_core_release_buses);
		godot::ClassDB::bind_method(D_METHOD("ground_core_accepted_tick"), &OpenRCNativeKernel::ground_core_accepted_tick);
		godot::ClassDB::bind_method(D_METHOD("ground_core_diagnostics"), &OpenRCNativeKernel::ground_core_diagnostics);
		godot::ClassDB::bind_method(D_METHOD("ground_core_state"), &OpenRCNativeKernel::ground_core_state);
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_bind", "event_players", "servo_loop", "servo_loop_length",
			"gear_loop", "gear_loop_length", "takes", "servo_level", "profile_pitch", "counters"),
			&OpenRCNativeKernel::mechanical_core_bind);
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_bind_motion_player", "key", "player"),
			&OpenRCNativeKernel::mechanical_core_bind_motion_player);
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_observe", "snapshot"), NK_TIMED(kMechanicalCoreObserve, mechanical_core_observe));
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_prepare", "snapshot", "delta"),
			NK_TIMED(kMechanicalCorePrepare, mechanical_core_prepare));
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_failed"), NK_TIMED(kMechanicalCoreFailed, mechanical_core_failed));
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_finish"), NK_TIMED(kMechanicalCoreFinish, mechanical_core_finish));
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_reset"), &OpenRCNativeKernel::mechanical_core_reset);
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_diagnostics"), &OpenRCNativeKernel::mechanical_core_diagnostics);
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_state"), &OpenRCNativeKernel::mechanical_core_state);
		godot::ClassDB::bind_method(D_METHOD("mechanical_core_accepted_events"),
			&OpenRCNativeKernel::mechanical_core_accepted_events);
		godot::ClassDB::bind_method(D_METHOD("audio_unloaded_rows", "state", "arms", "ids", "reference_load"),
			NK_TIMED(kAudioUnloadedRows, audio_unloaded_rows));
		godot::ClassDB::bind_method(D_METHOD("audio_source_kinematics", "state", "offset", "axis"),
			NK_TIMED(kAudioSourceKinematics, audio_source_kinematics));
		godot::ClassDB::bind_method(D_METHOD("shadow_parts_bind", "ids", "rests", "bound"), &OpenRCNativeKernel::shadow_parts_bind);
		godot::ClassDB::bind_method(D_METHOD("shadow_part_poses", "source_id"), NK_TIMED(kShadowPartPoses, shadow_part_poses));
		godot::ClassDB::bind_method(D_METHOD("glow_vibration", "geometry", "crank_phase", "omega", "alpha", "firing"),
			NK_TIMED(kGlowVibration, glow_vibration));
		godot::ClassDB::bind_method(D_METHOD("retarded_emission", "times", "positions", "listener", "now", "sound_speed",
			"min_index"), NK_TIMED(kRetardedEmission, retarded_emission));
		godot::ClassDB::bind_method(D_METHOD("stage_glow_blade_torques", "rpm", "axial_speed", "density"),
			NK_TIMED(kStageGlowBladeTorques, stage_glow_blade_torques));
		godot::ClassDB::bind_method(D_METHOD("scenery_state_valid", "s"), NK_TIMED(kSceneryStateValid, scenery_state_valid));
		godot::ClassDB::bind_method(D_METHOD("arrays_finite", "inputs", "input_size", "aux", "aux_size", "continuous",
			"continuous_size"), NK_TIMED(kArraysFinite, arrays_finite));
		godot::ClassDB::bind_method(D_METHOD("inertia_cached", "inertia", "cache", "inverse"),
			NK_TIMED(kInertiaCached, inertia_cached));
		godot::ClassDB::bind_method(D_METHOD("glow_steady_finish_component", "start", "end", "dt", "terms", "firing"),
			&OpenRCNativeKernel::glow_steady_finish_component);
		godot::ClassDB::bind_method(D_METHOD("glow_steady_finish_off_component", "start", "end", "dt", "terms", "firing"),
			&OpenRCNativeKernel::glow_steady_finish_off_component);
		godot::ClassDB::bind_method(D_METHOD("glow_finish_answers"), &OpenRCNativeKernel::glow_finish_answers);
		godot::ClassDB::bind_method(D_METHOD("glow_voice_block", "parameters", "harmonics", "state", "frames"),
			&OpenRCNativeKernel::glow_voice_block);
		godot::ClassDB::bind_method(D_METHOD("glow_voice_bind", "constants", "harmonics_2t", "harmonics_4t"),
			&OpenRCNativeKernel::glow_voice_bind);
		godot::ClassDB::bind_method(D_METHOD("glow_voice_render", "snapshot", "frames", "state", "last_family"),
			&OpenRCNativeKernel::glow_voice_render);
		godot::ClassDB::bind_method(D_METHOD("prepare_hull_guard", "crash_depth"), &OpenRCNativeKernel::prepare_hull_guard);
		godot::ClassDB::bind_method(D_METHOD("stage_hull_guard", "previous", "s"), NK_TIMED(kStageHullGuard, stage_hull_guard));
		godot::ClassDB::bind_method(D_METHOD("prepare_prop_strike", "hub", "axis", "radius"),
			&OpenRCNativeKernel::prepare_prop_strike);
		godot::ClassDB::bind_method(D_METHOD("stage_prop_strike_clear", "s"), NK_TIMED(kStagePropStrikeClear, stage_prop_strike_clear));
		godot::ClassDB::bind_method(D_METHOD("stage_guard_collapsed", "s", "aux"),
			NK_TIMED(kStageGuardCollapsed, stage_guard_collapsed));
		godot::ClassDB::bind_method(D_METHOD("stage_endpoint_torques", "s", "aux", "time_s", "rpm"),
			NK_TIMED(kStageEndpointTorques, stage_endpoint_torques));
		godot::ClassDB::bind_method(D_METHOD("stage_endpoint_wash", "s", "aux", "time_s", "rpm"),
			NK_TIMED(kStageEndpointWash, stage_endpoint_wash));
		godot::ClassDB::bind_method(D_METHOD("stage_endpoint_air", "s", "aux", "time_s"),
			NK_TIMED(kStageEndpointAir, stage_endpoint_air));
		godot::ClassDB::bind_method(D_METHOD("stage_endpoint_facts", "s", "aux", "time_s"),
			NK_TIMED(kStageEndpointFacts, stage_endpoint_facts));
		godot::ClassDB::bind_method(D_METHOD("prepare_pre_step", "config"), &OpenRCNativeKernel::prepare_pre_step);
		godot::ClassDB::bind_method(D_METHOD("pre_step", "aux", "inputs", "dt", "state", "continuous", "time_now",
			"engine_running", "flap_mix_simulator", "deflections", "rng_state"), NK_TIMED(kPreStep, pre_step));
		godot::ClassDB::bind_method(D_METHOD("pre_step_rng_state"), NK_TIMED(kPreStepRngState, pre_step_rng_state));
		godot::ClassDB::bind_method(D_METHOD("pre_step_stats"), &OpenRCNativeKernel::pre_step_stats);
		godot::ClassDB::bind_method(D_METHOD("pre_step_rng_probe", "state", "count"), &OpenRCNativeKernel::pre_step_rng_probe);
		godot::ClassDB::bind_method(D_METHOD("contact_reach", "previous", "candidate", "hull", "extra_reach", "lake_threshold", "lake_bank"),
			NK_TIMED(kContactReach, contact_reach));
		godot::ClassDB::bind_method(D_METHOD("set_contact_reach_tight", "tight"), &OpenRCNativeKernel::set_contact_reach_tight);
		godot::ClassDB::bind_method(D_METHOD("contact_reach_stats"), &OpenRCNativeKernel::contact_reach_stats);
		godot::ClassDB::bind_method(D_METHOD("reset_contact_reach_stats"), &OpenRCNativeKernel::reset_contact_reach_stats);
		godot::ClassDB::bind_method(D_METHOD("math_probe", "fn", "a", "b", "c"), &OpenRCNativeKernel::math_probe);
		godot::ClassDB::bind_method(D_METHOD("float64_transport", "scalar", "values"), &OpenRCNativeKernel::float64_transport);
		godot::ClassDB::bind_method(D_METHOD("math_control_state"), &OpenRCNativeKernel::math_control_state);
		godot::ClassDB::bind_method(D_METHOD("literal_table"), &OpenRCNativeKernel::literal_table);
		godot::ClassDB::bind_method(D_METHOD("bench_wheels", "s", "steer", "anchors", "speeds", "brake", "iterations"),
			&OpenRCNativeKernel::bench_wheels);
		godot::ClassDB::bind_method(D_METHOD("prepare_stage", "config"), &OpenRCNativeKernel::prepare_stage);
		godot::ClassDB::bind_method(D_METHOD("set_carried_load", "values"), &OpenRCNativeKernel::set_carried_load);
		godot::ClassDB::bind_method(D_METHOD("set_tick_context", "aux", "inputs", "deflections", "time_now"),
			NK_TIMED(kSetTickContext, set_tick_context));
		godot::ClassDB::bind_method(D_METHOD("set_power_context", "throttle", "enabled"), NK_TIMED(kSetPowerContext, set_power_context));
		godot::ClassDB::bind_method(D_METHOD("stage", "body", "continuous", "t"), NK_TIMED(kStage, stage));
		godot::ClassDB::bind_method(D_METHOD("integrate_tick", "model", "state", "continuous", "aux", "t", "dt", "tick",
			"mass", "gravity", "inertia", "inertia_inv"), NK_TIMED(kIntegrateTick, integrate_tick));
		godot::ClassDB::bind_method(D_METHOD("tick_stats"), &OpenRCNativeKernel::tick_stats);
		godot::ClassDB::bind_method(D_METHOD("prepare_substeps", "session", "plan"), &OpenRCNativeKernel::prepare_substeps);
		godot::ClassDB::bind_method(D_METHOD("prepare_rotor_momentum", "session", "plan"),
			&OpenRCNativeKernel::prepare_rotor_momentum);
		godot::ClassDB::bind_method(D_METHOD("prepare_electric_plan", "session", "binding"),
			&OpenRCNativeKernel::prepare_electric_plan);
		godot::ClassDB::bind_method(D_METHOD("prepare_glow_plan", "session", "binding"),
			&OpenRCNativeKernel::prepare_glow_plan);
		godot::ClassDB::bind_method(D_METHOD("stats_speed_bind", "thresholds"), &OpenRCNativeKernel::stats_speed_bind);
		godot::ClassDB::bind_method(D_METHOD("stats_sample_bind", "plan"), &OpenRCNativeKernel::stats_sample_bind);
		godot::ClassDB::bind_method(D_METHOD("stats_sample_build", "state", "facts", "deployed", "tick", "dt", "fault_empty",
			"crashed", "contacts", "observation"), NK_TIMED(kStatsSampleBuild, stats_sample_build));
		godot::ClassDB::bind_method(D_METHOD("stats_speed_clear"), NK_TIMED(kStatsSpeedClear, stats_speed_clear));
		godot::ClassDB::bind_method(D_METHOD("stats_speed_clear_counts"), &OpenRCNativeKernel::stats_speed_clear_counts);
		godot::ClassDB::bind_method(D_METHOD("stats_speed_collect", "sample", "dt", "tick", "clock_s", "incident",
			"ground_contact", "flight"), NK_TIMED(kStatsSpeedCollect, stats_speed_collect));
		godot::ClassDB::bind_method(D_METHOD("stats_speed_snapshot"), &OpenRCNativeKernel::stats_speed_snapshot);
		godot::ClassDB::bind_method(D_METHOD("stats_speed_restore", "window", "window_s", "pending", "previous", "counts"),
			&OpenRCNativeKernel::stats_speed_restore);
		godot::ClassDB::bind_method(D_METHOD("stage_contact_clear", "previous", "candidate", "hull", "extra_reach",
			"lake_threshold", "lake_bank", "previous_values", "candidate_values", "mode", "store_index", "hull_reach"),
			NK_TIMED(kStageContactClear, stage_contact_clear));
		godot::ClassDB::bind_method(D_METHOD("stage_substep_probe", "model", "state", "continuous", "aux", "t", "dt"),
			&OpenRCNativeKernel::stage_substep_probe);
		godot::ClassDB::bind_method(D_METHOD("stage_glow_audio_keys", "body", "values", "time_s", "geometry", "family",
			"geometry_family", "frame"), NK_TIMED(kStageGlowAudioKeys, stage_glow_audio_keys));
		godot::ClassDB::bind_method(D_METHOD("stage_glow_firing", "body", "values", "time_s"),
			NK_TIMED(kStageGlowFiring, stage_glow_firing));
		godot::ClassDB::bind_method(D_METHOD("prepare_glow_validity", "bounds"), &OpenRCNativeKernel::prepare_glow_validity);
		godot::ClassDB::bind_method(D_METHOD("stage_glow_mass_check", "values", "with_mass"),
			NK_TIMED(kStageGlowMassCheck, stage_glow_mass_check));
		godot::ClassDB::bind_method(D_METHOD("stage_hull_scrape_rows", "s", "properties"),
			NK_TIMED(kStageHullScrapeRows, stage_hull_scrape_rows));
		godot::ClassDB::bind_method(D_METHOD("prepare_liquid_terminal", "crash_depth", "sample_static_ok"),
			&OpenRCNativeKernel::prepare_liquid_terminal);
		godot::ClassDB::bind_method(D_METHOD("stage_liquid_store_valid", "values", "index"),
			NK_TIMED(kStageLiquidStoreValid, stage_liquid_store_valid));
		godot::ClassDB::bind_method(D_METHOD("stage_liquid_terminal_quiet", "previous", "s", "usable_before"),
			NK_TIMED(kStageLiquidTerminalQuiet, stage_liquid_terminal_quiet));
		godot::ClassDB::bind_method(D_METHOD("prepare_glow_terminal", "crash_depth", "stores", "sample_static_ok"),
			&OpenRCNativeKernel::prepare_glow_terminal);
		godot::ClassDB::bind_method(D_METHOD("stage_glow_terminal_quiet", "previous", "s", "total", "line"),
			NK_TIMED(kStageGlowTerminalQuiet, stage_glow_terminal_quiet));
		godot::ClassDB::bind_method(D_METHOD("body_loads", "body", "time"), NK_TIMED(kBodyLoads, body_loads));
		godot::ClassDB::bind_method(D_METHOD("body_rotor", "aux"), NK_TIMED(kBodyRotor, body_rotor));
		godot::ClassDB::bind_method(D_METHOD("stage_stats"), &OpenRCNativeKernel::stage_stats);
		godot::ClassDB::bind_method(D_METHOD("reset_stage_stats", "timing"), &OpenRCNativeKernel::reset_stage_stats);
		godot::ClassDB::bind_method(D_METHOD("method_stats"), &OpenRCNativeKernel::method_stats);
		godot::ClassDB::bind_method(D_METHOD("reset_method_stats", "enabled"), &OpenRCNativeKernel::reset_method_stats);
#ifdef NK_ALLOC_PROBE
		godot::ClassDB::bind_method(D_METHOD("alloc_probe_reset", "enabled"), &OpenRCNativeKernel::alloc_probe_reset);
		godot::ClassDB::bind_method(D_METHOD("alloc_probe_stats"), &OpenRCNativeKernel::alloc_probe_stats);
#endif
		godot::ClassDB::bind_method(D_METHOD("prop_component", "s", "wind", "rho", "rpm"), &OpenRCNativeKernel::prop_component);
		godot::ClassDB::bind_method(D_METHOD("hull_component", "s"), &OpenRCNativeKernel::hull_component);
		godot::ClassDB::bind_method(D_METHOD("ground_component", "s", "values"), &OpenRCNativeKernel::ground_component);
		godot::ClassDB::bind_method(D_METHOD("legacy_ground_component", "body", "steer", "anchors"), &OpenRCNativeKernel::legacy_ground_component);
		godot::ClassDB::bind_method(D_METHOD("ground_up_component", "s"), &OpenRCNativeKernel::ground_up_component);
		godot::ClassDB::bind_method(D_METHOD("bench_aero", "s", "wind", "rho", "d", "downwash_cl", "ground_up", "iterations"),
			&OpenRCNativeKernel::bench_aero);
	}

public:
	// Connected components of caller-grown render AABBs. Null members have no
	// box, while any unsupported member refuses the entire query.
	godot::PackedInt32Array wreck_cluster_labels(const Array &boxes) const {
		const int64_t count = boxes.size();
		if (count > std::numeric_limits<int32_t>::max()) return {};
		std::vector<godot::AABB> bounds(static_cast<size_t>(count));
		std::vector<int32_t> parent(static_cast<size_t>(count), -1);
		for (int64_t i = 0; i < count; ++i) {
			const Variant value = boxes[i];
			if (value.get_type() == Variant::NIL) continue;
			if (value.get_type() != Variant::AABB) return {};
			bounds[static_cast<size_t>(i)] = static_cast<godot::AABB>(value);
			parent[static_cast<size_t>(i)] = static_cast<int32_t>(i);
		}
		const auto find_root = [&parent](int32_t index) {
			int32_t root = index;
			while (parent[root] != root) root = parent[root];
			while (parent[index] != index) {
				const int32_t next = parent[index];
				parent[index] = root;
				index = next;
			}
			return root;
		};
		for (int64_t i = 0; i < count; ++i) {
			if (parent[static_cast<size_t>(i)] < 0) continue;
			for (int64_t j = i + 1; j < count; ++j) {
				if (parent[static_cast<size_t>(j)] < 0 || !bounds[static_cast<size_t>(i)].intersects(bounds[static_cast<size_t>(j)])) continue;
				const int32_t left = find_root(static_cast<int32_t>(i));
				const int32_t right = find_root(static_cast<int32_t>(j));
				if (left != right) parent[std::max(left, right)] = std::min(left, right);
			}
		}
		godot::PackedInt32Array result;
		if (result.resize(count) != 0) return {};
		int32_t *labels = result.ptrw();
		for (int64_t i = 0; i < count; ++i) {
			labels[i] = parent[static_cast<size_t>(i)] < 0 ? -1 : find_root(static_cast<int32_t>(i));
		}
		return result;
	}

	// Diagnostics are explicitly armed before a tick handoff. They do not
	// alter the stage result, evaluator counters or source/solver policy.
	void set_stage_rejection_diagnostics(bool enabled) {
		clear_stage_rejection();
		clear_diagnostic_context();
		rejection_diagnostics_enabled_ = enabled;
	}

	Dictionary stage_rejection_diagnostic() const {
		Dictionary out;
		if (!rejection_diagnostics_enabled_ || !rejection_valid_ ||
				rejection_.code != nk::GlowRejectionCode::StoppedReverseDrive) return out;
		out["code"] = "glow_stopped_reverse_drive";
		out["origin"] = rejection_.origin == nk::GlowRejectionOrigin::FeedEndpoint ? "feed_endpoint" : "direct";
		out["body"] = rejection_body_.duplicate();
		out["continuous"] = rejection_continuous_.duplicate();
		out["stage_time"] = rejection_stage_time_;
		out["aux"] = rejection_aux_.duplicate();
		out["inputs"] = rejection_inputs_.duplicate();
		out["deflections"] = rejection_deflections_.duplicate();
		out["tick_time"] = rejection_tick_time_;
		out["brake"] = rejection_brake_;
		out["throttle"] = rejection_throttle_;
		out["engine_running"] = rejection_engine_running_;
		out["injected_cut"] = rejection_injected_cut_;
		out["stage_call"] = rejection_stage_call_;
		out["context_call"] = rejection_context_call_;
		out["rpm"] = rejection_.rpm;
		out["demand_nm"] = rejection_.demand_nm;
		out["friction_nm"] = rejection_.friction_nm;
		out["prop_load_torque_nm"] = rejection_.prop_load_torque_nm;
		out["axial_acceleration_rad_s2"] = rejection_.axial_acceleration_rad_s2;
		out["rotor_inertia_kg_m2"] = rejection_.rotor_inertia_kg_m2;
		if (rejection_.origin == nk::GlowRejectionOrigin::FeedEndpoint) out["feed_factor"] = rejection_.feed_factor;
		return out;
	}

	Dictionary backend_identity() const {
		Dictionary out;
		out["backend"] = kBackend;
		out["backend_version"] = kBackendVersion;
		out["abi_version"] = kAbi;
		out["abi"] = kAbi;
		out["aero_law"] = kAeroLaw;
		out["rolling_law"] = kRollingLaw;
		out["state_size"] = kStateSize;
		return out;
	}

	Dictionary prepare_ground(const Dictionary &gear, const PackedFloat64Array &surfaces, const Dictionary &lake,
			bool lake_valid) {
		Decoder dec;
		nk::GroundContext candidate;
		Dictionary out;
		if (!surfaces.is_empty()) candidate.surfaces.values.assign(surfaces.ptr(), surfaces.ptr() + surfaces.size());
		candidate.surfaces.valid = nk::surface_table_is_valid(candidate.surfaces.values);
		candidate.lake_valid = lake_valid;
		if (!lake_valid) candidate.lake.present = !lake.is_empty();
		const bool ok = decode_gear(dec, fixed_gear_source(gear), candidate.gear) && (!lake_valid || decode_lake(dec, lake, candidate.lake));
		gear_ = nk::GearBinding();
		ground_ready_ = ok;
		if (ok) {
			ground_ = candidate;
		}
		out["ok"] = ok;
		out["error"] = String(dec.error.c_str());
		out["surfaces_valid"] = candidate.surfaces.valid;
		out["contacts"] = static_cast<int64_t>(candidate.gear.contacts.size());
		return out;
	}

	// NK-15c/15e component entry points for the oracle: the circuit on the ground prepare_ground decoded.
	Dictionary prepare_rc_track(const Dictionary &track) {
		Decoder dec;
		nk::RcTrackRef candidate;
		const bool ok = ground_ready_ && decode_rc_track(dec, track, candidate);
		if (ok) ground_.track = candidate;
		Dictionary out;
		out["ok"] = ok;
		out["error"] = ground_ready_ ? String(dec.error.c_str()) : String("ground not prepared");
		return out;
	}

	// [max height, north min, north max, east min, east max, mu factor, rolling factor].
	PackedFloat64Array rc_track_bounds() const {
		if (!ground_ready_ || !ground_.track) return PackedFloat64Array();
		const nk::RcTrack &t = *ground_.track;
		const nk::R out[7] = {t.max_height, t.bounds[0], t.bounds[1], t.bounds[2], t.bounds[3], t.mu_factor, t.rolling_factor};
		return pack(out, 7);
	}

	// AirfieldTrack.composed over the prepared field and lake.
	PackedFloat64Array rc_track_sample(double north, double east) const {
		if (!ground_ready_ || !ground_.track) return PackedFloat64Array();
		const nk::GroundSample s = nk::ground_sample(north, east, ground_.surfaces, ground_.lake, ground_.track);
		const nk::R out[4] = {s.terrain[0], s.terrain[1], s.terrain[2], s.coverage};
		return pack(out, 4);
	}

	double rc_track_upper_bound(double north, double east, double reach) const {
		if (!ground_ready_ || !ground_.track) return nk::kNan;
		return nk::course::height_upper_bound(ground_.track->geometry, nk::R(north), nk::R(east), nk::R(reach)).v;
	}

	// RcTrackCrossing.first: [ok (1/0), fraction, hull point index, uncertainty]; [0] where it refuses, [] for a state size.
	PackedFloat64Array rc_track_crossing(const PackedFloat64Array &previous, const PackedFloat64Array &candidate,
			const PackedFloat64Array &hull, double minimum_relief, int64_t budget, bool prove) const {
		if (!ground_ready_ || !ground_.track || !read_state(previous) || !read_state(candidate)) return PackedFloat64Array();
		return pack_crossing(nk::rc_track_first(previous.ptr(), candidate.ptr(), hull.ptr(), hull.size(),
			crossing_ground(ground_), minimum_relief, budget, prove));
	}

	static nk::CrossingGround crossing_ground(const nk::GroundContext &ground) {
		return {&ground.surfaces, &ground.lake, ground.track.get(), nk::crossing_terrain_gradient(ground.surfaces.values)};
	}

	static PackedFloat64Array pack_crossing(const nk::CrossingResult &result) {
		if (!result.ok) return PackedFloat64Array({0.0});
		return PackedFloat64Array({1.0, result.fraction.v, static_cast<double>(result.index), result.uncertainty.v});
	}

	// NK-15e: FlightSession._rc_track_hit's gates and sweep on the installed stage's ground, in pack_crossing's shape
	// (index -1: no contact). Empty: the reference answers (no circuit, or a state or hull the reference must judge).
	PackedFloat64Array stage_rc_track_hit(const PackedFloat64Array &previous, const PackedFloat64Array &candidate,
			const PackedFloat64Array &hull) const {
		nk::CrossingResult result;
		if (!rc_track_sweep(previous, candidate, hull, result)) return PackedFloat64Array();
		return pack_crossing(result);
	}

	bool rc_track_sweep(const PackedFloat64Array &previous, const PackedFloat64Array &candidate,
			const PackedFloat64Array &hull, nk::CrossingResult &result) const {
		const nk::GroundContext &ground = stage_.ground;
		if (!stage_ready_ || heli_stage_ready_ || !ground.track || !ground.surfaces.valid || !ground.lake_valid ||
				!read_state(previous) || !read_state(candidate) || hull.is_empty() || hull.size() % 3 != 0) {
			return false;
		}
		const nk::CrossingGround sweep = crossing_ground(ground);
		if (nk::rc_track_out_of_reach(previous.ptr(), candidate.ptr(), hull.ptr(), hull.size(), sweep)) {
			result = {true, nk::kInf, -1, 0.0};
		} else {
			result = nk::rc_track_first(previous.ptr(), candidate.ptr(), hull.ptr(), hull.size(), sweep,
				stage_.rc_relief_min, nk::kCrossingMaxIntervals, true);
		}
		return true;
	}

	// The installed ground carries the session's circuit: the configuration guard proves its content each tick, so a
	// per-tick reader only checks that both have one or neither does.
	bool rc_track_matches(const Variant &track) const {
		return track.get_type() == Variant::DICTIONARY && Dictionary(track).is_empty() == !stage_.ground.track;
	}

	bool surface_table_is_valid(const PackedFloat64Array &surfaces) const {
		std::vector<double> values;
		if (!surfaces.is_empty()) values.assign(surfaces.ptr(), surfaces.ptr() + surfaces.size());
		return nk::surface_table_is_valid(values);
	}

	// NK-8b: GroundTerrain.sample(north, east, surfaces) without a lake, for render callers, from the installed
	// fixed-wing stage's prepared ground when `surfaces` holds that table's exact bytes; empty otherwise (the caller
	// samples in GDScript). An empty table is GDScript's flat fixture and stays there. The caller adds the RC circuit.
	PackedFloat64Array stage_terrain_sample(double north, double east, const PackedFloat64Array &surfaces) const {
		if (!stage_ready_ || heli_stage_ready_) return PackedFloat64Array();
		const nk::SurfaceTable &table = stage_.ground.surfaces;
		if (!table.valid || surfaces.is_empty() || static_cast<size_t>(surfaces.size()) != table.values.size() ||
				std::memcmp(surfaces.ptr(), table.values.data(), sizeof(double) * table.values.size()) != 0) {
			return PackedFloat64Array();
		}
		const nk::Vec3 out = nk::terrain_sample_validated(north, east, table, no_lake_);
		return pack(out.data(), 3);
	}

	PackedFloat64Array terrain_sample(double north, double east, bool with_lake) const {
		if (!ground_ready_) {
			return PackedFloat64Array();
		}
		const nk::Vec3 out = nk::terrain_sample_validated(north, east, ground_.surfaces, with_lake ? ground_.lake : no_lake_);
		return pack(out.data(), 3);
	}

	Dictionary wheels_evaluate(const PackedFloat64Array &s, double steer, const PackedFloat64Array &anchors,
			const PackedFloat64Array &speeds, double brake) const {
		Dictionary out;
		if (!ground_ready_ || !read_state(s)) {
			out["ok"] = false;
			out["error"] = ground_ready_ ? "state size" : "ground not prepared";
			return out;
		}
		nk::R state[kStateSize];
		load(s, state);
		std::vector<nk::R> loads, rates;
		nk::wheels_evaluate(state, ground_, steer, anchors.ptr(), static_cast<int>(anchors.size()), speeds.ptr(),
			static_cast<int>(speeds.size()), brake, loads, rates);
		out["ok"] = true;
		out["loads"] = pack(loads);
		out["derivative"] = pack(rates);
		return out;
	}

	PackedFloat64Array legacy_ground_component(const PackedFloat64Array &body, double steer, const PackedFloat64Array &anchors) const {
		if (!ground_ready_ || !read_state(body)) return PackedFloat64Array();
		nk::R state[kStateSize];
		load(body, state);
		std::vector<nk::R> values;
		nk::legacy_ground_loads(state, ground_, steer, anchors.ptr(), static_cast<int>(anchors.size()), values);
		return pack(values);
	}

	PackedFloat64Array wheels_compressions(const PackedFloat64Array &s) const {
		if (!ground_ready_ || !read_state(s)) {
			return PackedFloat64Array();
		}
		nk::R state[kStateSize];
		load(s, state);
		std::vector<nk::R> out;
		nk::wheels_compressions(state, ground_, out);
		return pack(out);
	}

	Dictionary prepare_aero(const Dictionary &model) {
		wake_ = nk::WakeBinding();
		Decoder dec;
		nk::AeroModel candidate;
		const bool ok = decode_aero(dec, model, candidate);
		aero_ready_ = ok;
		if (ok) {
			aero_ = candidate;
		}
		Dictionary out;
		out["ok"] = ok;
		out["error"] = String(dec.error.c_str());
		out["law"] = kAeroLaw;
		return out;
	}

	Dictionary prepare_propeller(const Dictionary &model) {
		wake_ = nk::WakeBinding();
		Decoder dec;
		nk::PropModel candidate;
		prop_ready_ = decode_prop(dec, model, candidate);
		if (prop_ready_) {
			prop_ = std::move(candidate);
		}
		Dictionary out;
		out["ok"] = prop_ready_;
		out["error"] = String(dec.error.c_str());
		return out;
	}

	Dictionary prepare_weather(const Dictionary &config) { return weather_.prepare_weather(config); }
	PackedFloat64Array weather_component(const PackedFloat64Array &position, double time, const PackedFloat64Array &aux,
			int64_t turbulence_index, double dt) const {
		return weather_.weather_component(position, time, aux, turbulence_index, dt);
	}
	PackedFloat64Array air_component(double down) const { return weather_.air_component(down); }
	double temperature_component(double down) const { return weather_.temperature_component(down); }
	Dictionary prepare_electric(const Dictionary &snapshot) { return electric_.prepare_electric(snapshot); }
	Dictionary electric_component(double rpm, double duty, const PackedFloat64Array &block, bool enabled,
			double ambient_k, double cooling_mps) const {
		return electric_.electric_component(rpm, duty, block, enabled, ambient_k, cooling_mps);
	}
	Dictionary electric_coupling_component(const PackedFloat64Array &body, const PackedFloat64Array &stage,
			const PackedFloat64Array &block, const PackedFloat64Array &inertia, const PackedFloat64Array &inverse,
			const PackedFloat64Array &external, bool enabled) const {
		if (!prop_ready_) { Dictionary out; out["ok"] = false; return out; }
		return electric_.electric_coupling_component(prop_, body, stage, block, inertia, inverse, external, enabled);
	}
	Dictionary prepare_wake(const Dictionary &slipstream) {
		if (!aero_ready_ || !prop_ready_) {
			wake_ = nk::WakeBinding();
			Dictionary out;
			out["ok"] = false;
			out["error"] = "prepare aerodynamic and propeller models before the wake";
			return out;
		}
		return wake_.prepare_wake(slipstream, aero_, prop_);
	}
	PackedFloat64Array wake_component(int64_t part, const PackedFloat64Array &body, const PackedFloat64Array &wind,
			double rho, const PackedFloat64Array &deflections, double rpm, const PackedFloat64Array &thrust_torque,
			double downwash, const PackedFloat64Array &lagged, const PackedFloat64Array &source_delta) const {
		return wake_.wake_component(part, body, wind, rho, deflections, rpm, thrust_torque, downwash, lagged, source_delta);
	}
	Dictionary spatial_aero_component(const PackedFloat64Array &body, const PackedFloat64Array &wind, double rho,
			const PackedFloat64Array &controls, const PackedFloat64Array &deltas, double downwash, double ground_up, bool continuation) const {
		if (!aero_ready_) return nk::spatial_binding_failure("aero not prepared");
		return nk::spatial_aero_component(aero_, body, wind, rho, controls, deltas, downwash, ground_up, continuation);
	}
	Dictionary spatial_flow_component(const PackedFloat64Array &body, double time, double rho, const PackedFloat64Array &aux,
			int64_t turbulence_index, double dt) const {
		if (!aero_ready_ || !prop_ready_ || !weather_.ready()) return nk::spatial_binding_failure("spatial models not prepared");
		return nk::spatial_flow_component(aero_, prop_.offset, weather_, body, time, rho, aux, turbulence_index, dt);
	}
	Dictionary spatial_wake_component(const PackedFloat64Array &body, double time, double rho, const PackedFloat64Array &controls,
			double rpm, const PackedFloat64Array &tq, double downwash, const PackedFloat64Array &lagged, const PackedFloat64Array &aux,
			int64_t turbulence_index, double dt) const {
		if (!aero_ready_ || !prop_ready_ || !wake_.ready() || !weather_.ready()) return nk::spatial_binding_failure("spatial models not prepared");
		return nk::spatial_wake_component(aero_, prop_, wake_.model(), weather_, body, time, rho, controls, rpm, tq, downwash, lagged,
			aux, turbulence_index, dt);
	}
	Dictionary prepare_glow(const Dictionary &snapshot) { return glow_.prepare_glow(snapshot); }
	Dictionary glow_source_component(double rpm, double admission, double mixture, double dry_density, bool running, double firing) const {
		return glow_.glow_source_component(rpm, admission, mixture, dry_density, running, firing);
	}
	Dictionary glow_blade_component(double rpm, double axial_speed, double density) const {
		return glow_.glow_blade_component(rpm, axial_speed, density);
	}
	Dictionary glow_mass_component(const PackedFloat64Array &amounts) const { return glow_.glow_mass_component(amounts); }
	Dictionary glow_body_component(const PackedFloat64Array &body, const PackedFloat64Array &amounts, const PackedFloat64Array &force,
			const PackedFloat64Array &moment, double gravity, const PackedFloat64Array &rotor) const {
		return glow_.glow_body_component(body, amounts, force, moment, gravity, rotor);
	}
	Dictionary glow_feed_component(double remaining, double capacity, double unusable, double admission, double rpm,
			const PackedFloat64Array &force, double mass, const PackedFloat64Array &arm, const PackedFloat64Array &alpha,
			const PackedFloat64Array &omega) const {
		return glow_.glow_feed_component(remaining, capacity, unusable, admission, rpm, force, mass, arm, alpha, omega);
	}

	Dictionary prepare_configuration_guard(godot::Object *session, godot::Object *identity) {
		const Dictionary result = configuration_guard_.prepare_configuration_guard(session, identity);
		guards_shared_ = nk::GuardPair::shared(weather_guard_, configuration_guard_);
		return result;
	}
	bool configuration_guard_matches(godot::Object *session) const { return configuration_guard_.configuration_guard_matches(session); }
	// NK-11 D1: weather_guard_matches(session) && configuration_guard_matches(session) in one call (nk_guard_pair.hpp).
	bool guards_match(godot::Object *session) const {
		return nk::GuardPair::matches(guards_shared_, weather_guard_, configuration_guard_, session);
	}
	bool guards_shared() const { return guards_shared_; }
	// NK-11: guards_match with the configuration guard's held packed leaves compared without their parent lookup; the
	// same answer (nk_configuration_guard.hpp Watch::held).
	bool guards_match_leaf_refs(godot::Object *session) const {
		return nk::GuardPair::matches(guards_shared_, weather_guard_, configuration_guard_, session, true);
	}
	Dictionary configuration_guard_profile(godot::Object *session, int64_t iterations) const { return configuration_guard_.profile(session, iterations); }
	bool configuration_guard_plan_ready() const { return configuration_guard_.plan_ready(); }
	Dictionary prepare_macos_domain_guard(const Dictionary &world, const Dictionary &field) { return macos_domain_guard_.prepare(world, field); }
	bool macos_domain_guard_matches(const Dictionary &world, const Dictionary &field) const { return macos_domain_guard_.matches(world, field); }
	// NK-M1a: the same answer, each packed leaf read in place from its held array (nk_macos_domain_guard.hpp Watch::held).
	bool macos_domain_guard_matches_held(const Dictionary &world, const Dictionary &field) const {
		return macos_domain_guard_.matches(world, field, true);
	}
	// NK-M1b: the Mac start guard's bounded compare (nk_macos_start_guard.hpp). True only where the byte comparison of
	// native_macos_domain.gd accepts; the caller runs that comparison on false.
	Dictionary prepare_macos_start_guard(const Variant &start) { return macos_start_guard_.prepare(start); }
	bool macos_start_guard_matches(const Variant &start) const { return macos_start_guard_.matches(start); }
	Dictionary prepare_heli_stage(const Dictionary &snapshot, const Dictionary &weather) {
		if (rejection_diagnostics_enabled_) {
			clear_stage_rejection();
			clear_diagnostic_context();
		}
		heli_stage_ready_ = false;
		stage_ready_ = false;
		tick_.ready = false;
		const Dictionary result = helicopter_.prepare_heli_stage(snapshot, weather, decode_helicopter_lake);
		heli_stage_ready_ = helicopter_.stage_ready();
		return result;
	}
	bool set_heli_tick_context(const Dictionary &tick) {
		if (rejection_diagnostics_enabled_) {
			clear_stage_rejection();
			clear_diagnostic_context();
		}
		++context_calls_;
		return heli_stage_ready_ && helicopter_.set_heli_tick_context(tick);
	}
	String heli_last_failure() const { return helicopter_.heli_last_failure(); }
	Dictionary prepare_weather_guard(godot::Object *session, godot::Object *identity) {
		const Dictionary result = weather_guard_.prepare_weather_guard(session, identity);
		guards_shared_ = nk::GuardPair::shared(weather_guard_, configuration_guard_);
		return result;
	}
	bool weather_guard_matches(godot::Object *session) const { return weather_guard_.weather_guard_matches(session); }
	bool weather_guard_plan_ready() const { return weather_guard_.plan_ready(); }
	Dictionary weather_guard_profile(godot::Object *session, int64_t iterations) const { return weather_guard_.profile(session, iterations); }
	// NK-11i: NativeStage.native_weather_frozen_enabled (preparation and every change): the weather plan proves frozen
	// roots by identity, or keeps their snapshots. Not per tick, so not timed.
	void set_weather_frozen_roots(bool enabled) { weather_guard_.set_frozen_rule(enabled); }
	Dictionary weather_frozen_stats() const { return weather_guard_.frozen_stats(); }
	Dictionary prepare_liquid(const Dictionary &snapshot) { return liquid_.prepare_liquid(snapshot); }
	Dictionary liquid_mass_component(double usable) const { return liquid_.liquid_mass_component(usable); }
	Dictionary liquid_gas_laws_component(double rpm, double throttle, double axial, double rho, double charge, double shaft_power, bool running) const {
		if (!prop_ready_) return nk::spatial_binding_failure("propeller not prepared");
		return liquid_.liquid_gas_laws_component(prop_, rpm, throttle, axial, rho, charge, shaft_power, running);
	}
	Dictionary liquid_gas_component(const PackedFloat64Array &body, const PackedFloat64Array &external,
			const PackedFloat64Array &prop_air, const PackedFloat64Array &datum_air, bool explicit_air,
			const PackedFloat64Array &stage, bool running, double gravity) const {
		if (!prop_ready_) return nk::spatial_binding_failure("propeller not prepared");
		return liquid_.liquid_gas_component(prop_, body, external, prop_air, datum_air, explicit_air, stage, running, gravity);
	}
	Dictionary liquid_turbine_component(const PackedFloat64Array &body, const PackedFloat64Array &datum_air,
			const PackedFloat64Array &explicit_air, const PackedFloat64Array &stage, bool running) const {
		return liquid_.liquid_turbine_component(body, datum_air, explicit_air, stage, running);
	}
	Dictionary prepare_retractable(const Dictionary &source) {
		if (!ground_ready_) {
			gear_ = nk::GearBinding();
			return nk::spatial_binding_failure("ground not prepared");
		}
		return gear_.prepare_retractable(source, ground_);
	}
	PackedFloat64Array gear_component(int64_t part, const PackedFloat64Array &body, const PackedFloat64Array &air,
			double extension, double density, const PackedFloat64Array &ambient_delta, double target, double dt) const {
		return gear_.gear_component(part, body, air, extension, density, ambient_delta, target, dt);
	}
	Dictionary gear_wheels_component(const PackedFloat64Array &body, double extension, double steer,
			const PackedFloat64Array &anchors, const PackedFloat64Array &speeds, double brake) const {
		return gear_.gear_wheels_component(body, extension, steer, anchors, speeds, brake);
	}
	Dictionary prepare_live_hull(const Dictionary &source) {
		Decoder dec;
		nk::HullPrepared prepared;
		live_hull_ = nk::LiveHullBinding();
		if (!decode_hull(dec, source, prepared, true)) return nk::spatial_binding_failure(dec.error.c_str());
		return live_hull_.prepare_live_hull(source, prepared);
	}
	Dictionary live_hull_component(const PackedFloat64Array &body, const Dictionary &properties) const {
		return live_hull_.live_hull_component(body, properties);
	}

	Dictionary prepare_helicopter(const Dictionary &snapshot) { return helicopter_.prepare_helicopter(snapshot, decode_helicopter_lake); }
	Dictionary heli_component(const PackedFloat64Array &body, const PackedFloat64Array &continuous, double time,
			const Dictionary &tick, const PackedFloat64Array &wind) const {
		return helicopter_.heli_component(body, continuous, time, tick, wind);
	}

	Dictionary propeller_component(const PackedFloat64Array &s, const PackedFloat64Array &air, double rho,
			double rpm, bool local_hub, const PackedFloat64Array &explicit_air) const {
		Dictionary out;
		out["ok"] = false;
		if (!prop_ready_ || !read_state(s) || air.size() != 3 || (explicit_air.size() != 0 && explicit_air.size() != 3)) {
			return out;
		}
		nk::R state[kStateSize], datum[3], local[3];
		load(s, state);
		load(air, datum);
		if (!explicit_air.is_empty()) {
			load(explicit_air, local);
		}
		const auto flow = nk::prop_stage_air_velocity(state, datum, prop_, local_hub, explicit_air.is_empty() ? nullptr : local);
		if (!flow.ok) {
			return out;
		}
		const auto tq = nk::prop_thrust_torque(flow.velocity.data(), rpm, prop_, rho);
		const auto loads = nk::prop_loads(flow.velocity.data(), rpm, prop_, rho);
		const auto rotor = nk::prop_rotor_momentum(prop_, rpm);
		const auto normal = nk::prop_normal_force(flow.velocity.data(), rpm, prop_, rho);
		const auto pfactor = nk::prop_pfactor_moment(flow.velocity.data(), rpm, prop_, rho);
		out["ok"] = true;
		out["velocity"] = pack(flow.velocity.data(), 3);
		out["thrust_torque"] = pack(tq.data(), 3);
		out["loads"] = pack(loads.data(), 6);
		auto stopped_loads = loads;
		if (prop_.stopped_drag > 0.0) nk::prop_add_stopped_drag(stopped_loads.data(), flow.velocity.data(), rpm, prop_, rho);
		out["stopped_loads"] = pack(stopped_loads.data(), 6);
		out["rotor_momentum"] = pack(rotor.data(), 3);
		out["normal_force"] = pack(normal.data(), 3);
		out["pfactor_moment"] = pack(pfactor.data(), 3);
		return out;
	}

	// which: 0 loads, 1 air [u, v, w, V, alpha, beta, qbar], 2 ground-effect factors, 3 local_flow_weight,
	// 4 _global_loads, 5 _local_loads, 6 wing wake velocity (dimensional, with the stage's factors).
	PackedFloat64Array aero_component(int which, const PackedFloat64Array &s, const PackedFloat64Array &wind, double rho,
			const PackedFloat64Array &d, double downwash_cl, double ground_up) const {
		nk::Deflections deflections;
		if (!aero_ready_ || !read_state(s) || wind.size() != 3 || !read_deflections(d, deflections)) {
			return PackedFloat64Array();
		}
		nk::R state[kStateSize];
		nk::R wind_ned[3];
		load(s, state);
		load(wind, wind_ned);
		const nk::R *sp = state;
		const nk::Air air = nk::air_compute(sp, wind_ned, rho);
		std::vector<nk::R> ge;
		switch (which) {
			case 0: {
				const nk::Loads loads = nk::aero_loads(sp, air, deflections, aero_, rho, downwash_cl, ground_up);
				return pack(loads.data(), 6);
			}
			case 1: {
				const nk::R values[7] = {air.v[0], air.v[1], air.v[2], air.V, air.alpha, air.beta, air.qbar};
				return pack(values, 7);
			}
			case 2:
				nk::ge_factors(sp, aero_, ground_up, ge);
				return pack(ge);
			case 3: {
				nk::ge_factors(sp, aero_, ground_up, ge);
				const nk::R w = nk::local_flow_weight(sp, air, deflections, aero_, downwash_cl, ge);
				return pack(&w, 1);
			}
			case 4: {
				nk::ge_factors(sp, aero_, ground_up, ge);
				const nk::Loads loads = nk::global_loads(sp, air, deflections, aero_, rho, downwash_cl, ge);
				return pack(loads.data(), 6);
			}
			case 5: {
				nk::ge_factors(sp, aero_, ground_up, ge);
				const nk::Loads loads = nk::local_loads(sp, air, deflections, aero_, rho, downwash_cl, ge);
				return pack(loads.data(), 6);
			}
			case 6: {
				nk::ge_factors(sp, aero_, ground_up, ge);
				const nk::R w = nk::wing_lift_coefficient_with(sp, air, deflections, aero_, ge, true);
				return pack(&w, 1);
			}
			default:
				return PackedFloat64Array();
		}
	}

	PackedFloat64Array aero_loads(const PackedFloat64Array &s, const PackedFloat64Array &wind, double rho,
			const PackedFloat64Array &d, double downwash_cl, double ground_up) const {
		return aero_component(0, s, wind, rho, d, downwash_cl, ground_up);
	}

	// NK-5a: aero.gd wing_wake_velocity for flight_session.gd _pre_step's downwash lag, with the prepared stage's
	// AeroModel (decode_aero, as the component oracle's), the caller's own air_data(s) values [v_air x, y, z, V, alpha,
	// beta, qbar] (datum or spatial; the reference reads only v_air) and _deflections(aux). Same arithmetic as
	// aero_component case 6. NaN when the stage or an input is unusable: the caller then evaluates the reference.
	// NK-5d: copy the bounds of the session's collision-world proxies (six numbers each) for contact_reach.
	// Anything other than numeric bounds refuses and clears, so contact_reach then proves nothing for scenery.
	bool prepare_reach_world(const godot::Array &proxies) {
		static const godot::StringName keys[6] = {"bounds_north_min", "bounds_north_max", "bounds_east_min",
			"bounds_east_max", "bounds_down_min", "bounds_down_max"};
		contact_reach_.clear();
		const int64_t count = proxies.size();
		if (count <= 0 || count > nk::ContactReach::kMaxProxies) return false;
		std::vector<double> bounds;
		bounds.reserve(static_cast<size_t>(count) * 6);
		for (int64_t i = 0; i < count; ++i) {
			const godot::Variant item = proxies[i];
			if (item.get_type() != godot::Variant::DICTIONARY) return false;
			const godot::Dictionary proxy = item;
			for (const godot::StringName &key : keys) {
				const godot::Variant value = proxy.get(key, godot::Variant());
				if (value.get_type() != godot::Variant::FLOAT && value.get_type() != godot::Variant::INT) return false;
				bounds.push_back(static_cast<double>(value));
			}
		}
		return contact_reach_.prepare(bounds);
	}

	void clear_reach_world() { contact_reach_.clear(); }

	// NK-11d: FlightSession.native_tight_reach_enabled (installation and every change); false gives both reach bits the
	// NK-5d box, for A/B on one binary. Not per tick, so not timed.
	void set_contact_reach_tight(bool tight) { contact_reach_.set_tight(tight); }

	// NK-11d: the reach proofs' answers and refusals per bit since the last reset, contact_reach's and
	// stage_contact_clear's queries alike (nk::ContactReach::Count).
	Dictionary contact_reach_stats() const {
		static const char *names[nk::ContactReach::kCountSize] = {"calls", "refused", "scenery_clear", "scenery_reached",
			"scenery_unprepared", "lake_clear_height", "lake_clear_bank", "lake_reached", "lake_absent"};
		Dictionary out;
		out["tight"] = contact_reach_.tight();
		for (int i = 0; i < nk::ContactReach::kCountSize; ++i) out[names[i]] = contact_reach_.count(i);
		return out;
	}
	void reset_contact_reach_stats() { contact_reach_.reset_counts(); }

	// NK-5d: bit 1 = no collision proxy can be reached this tick, bit 2 = the lake cannot be reached. 0 = no proof.
	int64_t contact_reach(const PackedFloat64Array &previous, const PackedFloat64Array &candidate,
			const PackedFloat64Array &hull, double extra_reach, double lake_threshold, const PackedFloat64Array &lake_bank) const {
		if (previous.size() != kStateSize || candidate.size() != kStateSize || hull.is_empty()) return 0;
		if (!lake_bank.is_empty() && lake_bank.size() != 4) return 0;
		return contact_reach_.reach_clear(previous.ptr(), candidate.ptr(), hull.ptr(), hull.size(), extra_reach, lake_threshold,
			lake_bank.is_empty() ? nullptr : lake_bank.ptr());
	}

	// NK-5g: prepare FlightSession._pre_step over the prepared stage (StageConfig.pre_step_config_for). A refusal
	// leaves the pre-step unprepared and the session evaluates the reference.
	Dictionary prepare_pre_step(const Dictionary &config) {
		Decoder dec;
		nk::PreStepModel candidate;
		const bool ok = stage_ready_ && decode_pre_step(dec, config, stage_, candidate);
		pre_model_ = ok ? candidate : nk::PreStepModel();
		if (ok) {
			pre_scratch_.aux.reserve(static_cast<size_t>(stage_.layout.aux_size));
			pre_scratch_.anchors.reserve(static_cast<size_t>(stage_.layout.anchor_count) * 3);
			pre_scratch_.compressions.reserve(stage_.ground.gear.contacts.size());
			pre_out_.reserve(static_cast<size_t>(stage_.layout.aux_size));
		}
		Dictionary out;
		out["ok"] = ok;
		out["error"] = stage_ready_ ? String(dec.error.c_str()) : String("no prepared stage");
		return out;
	}

	// NK-5g: FlightSession._pre_step(aux, inputs, dt) from the committed sim.state, sim.continuous and sim.time(),
	// engine_running, the manual flap mix owner, _deflections(aux) (empty without a downwash lag) and sim.modes[1].
	// Empty refuses: the session evaluates the reference. After an answer, pre_step_rng_state() is sim.modes[1].
	PackedFloat64Array pre_step(const PackedFloat64Array &aux, const PackedFloat64Array &inputs, double dt,
			const PackedFloat64Array &state, const PackedFloat64Array &continuous, double time_now, bool engine_running,
			bool flap_mix_simulator, const PackedFloat64Array &deflections, int64_t rng_state) {
		++pre_step_calls_;
		if (!stage_ready_ || !pre_model_.ready || !read_state(state)) return PackedFloat64Array();
		nk::PreStepInput in;
		in.aux = aux.ptr();
		in.aux_size = static_cast<int>(aux.size());
		in.inputs = inputs.ptr();
		in.input_size = static_cast<int>(inputs.size());
		in.dt = dt;
		in.state = state.ptr();
		in.state_size = static_cast<int>(state.size());
		in.continuous = continuous.ptr();
		in.continuous_size = static_cast<int>(continuous.size());
		in.time_now = time_now;
		in.engine_running = engine_running;
		in.flap_mix_simulator = flap_mix_simulator;
		in.rng_state = rng_state;
		if (!deflections.is_empty()) {
			if (!read_deflections(deflections, in.deflections)) return PackedFloat64Array();
			in.has_deflections = true;
		}
		static const nk::PreStepEngine engine{engine_exp, engine_log, engine_sin, engine_cos};
		int64_t next_state = rng_state;
		if (!nk::pre_step(stage_, pre_model_, in, engine, pre_scratch_, pre_out_, next_state)) return PackedFloat64Array();
		pre_rng_state_ = next_state;
		++pre_step_answers_;
		PackedFloat64Array out;
		out.resize(static_cast<int64_t>(pre_out_.size()));
		double *dst = out.ptrw();
		for (size_t i = 0; i < pre_out_.size(); ++i) dst[i] = pre_out_[i];
		return out;
	}

	int64_t pre_step_rng_state() const { return pre_rng_state_; }

	Dictionary pre_step_stats() const {
		Dictionary out;
		out["ready"] = pre_model_.ready;
		out["calls"] = pre_step_calls_;
		out["answers"] = pre_step_answers_;
		return out;
	}

	// NK-5g test probe: `count` WindTurbulence randi() draws from a RandomNumberGenerator restored to the raw `state`
	// (any seed: the seed only fixes the default stream), then the raw state read back.
	godot::PackedInt64Array pre_step_rng_probe(int64_t state, int64_t count) const {
		godot::PackedInt64Array out;
		if (count < 0 || count > 1000000) return out;
		nk::PreStepPcg32 rng(state);
		for (int64_t i = 0; i < count; ++i) out.push_back(rng.randi());
		out.push_back(rng.raw_state());
		return out;
	}

	// NK-5e: flight_session.gd gear_compressions(s) at the accepted endpoint, for its contact observer: the stage's
	// ground (posed by this tick's context when retractable) through nk::wheels_compressions, as the component
	// oracle's. Empty when the stage, tick context, state (Simulation.state_is_valid), endpoint gear aux or ground
	// (empty or invalid table, invalid lake) cannot reproduce the reference's terrain branch: the caller then
	// evaluates the reference.
	// The ground context of the accepted endpoint s with its aux (NK-5e): a finite state with a usable quaternion, the
	// tick context's retraction pose when both gear values carry its bits, and a non-empty valid table and lake.
	// nullptr refuses.
	const nk::GroundContext *endpoint_ground(const PackedFloat64Array &s, const PackedFloat64Array &aux) const {
		if (!stage_ready_ || !tick_.ready || !read_state(s) || stage_.layout.wheel_count <= 0) return nullptr;
		const double *body = s.ptr();
		for (int i = 0; i < kStateSize; ++i) {
			if (!std::isfinite(body[i])) return nullptr;
		}
		const double norm_sq = body[6] * body[6] + body[7] * body[7] + body[8] * body[8] + body[9] * body[9];
		if (!std::isfinite(norm_sq) || !(norm_sq > nk::kGd1eMinus24)) return nullptr; // GDScript 1e-24
		const nk::GroundContext *ground = &stage_.ground;
		if (stage_.retraction.enabled) {
			// The endpoint pose is the tick context's only when both gear values carry the same bits it validated.
			const int64_t index = stage_.layout.gear_aux;
			if (aux.size() != static_cast<int64_t>(tick_.aux.size()) || index < 0 || index + 1 >= aux.size()) {
				return nullptr;
			}
			for (int64_t i = index; i <= index + 1; ++i) {
				const double expected = tick_.aux[static_cast<size_t>(i)].v;
				if (std::memcmp(&aux.ptr()[i], &expected, sizeof(double)) != 0) return nullptr;
			}
			ground = &tick_.posed_ground;
		}
		// An empty table (valid here) may send the reference to its flat-ground formula, whose -0.0 can differ.
		if (ground->gear.empty || ground->surfaces.values.empty() || !ground->surfaces.valid || !ground->lake_valid) {
			return nullptr;
		}
		return ground;
	}

	PackedFloat64Array stage_compressions(const PackedFloat64Array &s, const PackedFloat64Array &aux) {
		if (!endpoint_compressions(s, aux)) return PackedFloat64Array();
		return pack(compressions_scratch_);
	}

	// stage_compressions' values in compressions_scratch_ (NK-13: read in place by stage_guard_collapsed); false
	// where stage_compressions returns [].
	bool endpoint_compressions(const PackedFloat64Array &s, const PackedFloat64Array &aux) {
		const nk::GroundContext *ground = endpoint_ground(s, aux);
		if (ground == nullptr) return false;
		nk::R state[kStateSize];
		load(s, state);
		return nk::wheels_compressions(state, *ground, compressions_scratch_);
	}

	// NK-6m: the glow voice's per-sample loop (nk_glow_voice.hpp), audio only. parameters in GlowVoiceParameter order,
	// harmonics as the angles then the weights, state in GlowVoiceState order. Returns [PCM, state + scheduled_any (1/0)],
	// or [] for malformed input.
	Array glow_voice_block(const PackedFloat64Array &parameters, const PackedFloat64Array &harmonics,
			const PackedFloat64Array &state, int64_t frames) const {
		Array out;
		if (parameters.size() != nk::kGvParameterCount || harmonics.size() % 2 != 0 || harmonics.size() > 64 ||
				state.size() != nk::kGvStateCount || frames < 0 || frames > (int64_t(1) << 20)) return out;
		godot::PackedVector2Array pcm;
		pcm.resize(frames);
		double next[nk::kGvStateCount];
		for (int i = 0; i < nk::kGvStateCount; ++i) next[i] = state[i];
		const int64_t count = harmonics.size() / 2;
		const bool any = nk::glow_voice_block(parameters.ptr(), harmonics.ptr(), harmonics.ptr() + count, count, next, frames,
			frames > 0 ? reinterpret_cast<float *>(pcm.ptrw()) : nullptr);
		PackedFloat64Array next_state;
		next_state.resize(nk::kGvStateCount + 1);
		for (int i = 0; i < nk::kGvStateCount; ++i) next_state[i] = next[i];
		next_state[nk::kGvStateCount] = any ? 1.0 : 0.0;
		out.append(pcm);
		out.append(next_state);
		return out;
	}

	// NK-7l: GlowVoice's literals as GDScript parsed them (nk_glow_voice_render.hpp VoiceConstant order) and its two
	// harmonic weight tables, bound once per voice before glow_voice_render.
	bool glow_voice_bind(const PackedFloat64Array &constants, const PackedFloat64Array &harmonics_2t,
			const PackedFloat64Array &harmonics_4t) {
		voice_bound_.ready = false;
		if (constants.size() != nk::voice::kVcConstantCount || harmonics_2t.is_empty() || harmonics_2t.size() > 64 ||
				harmonics_4t.is_empty() || harmonics_4t.size() > 64) {
			return false;
		}
		voice_bound_.c.assign(constants.ptr(), constants.ptr() + constants.size());
		voice_bound_.harmonics_2t.assign(harmonics_2t.ptr(), harmonics_2t.ptr() + harmonics_2t.size());
		voice_bound_.harmonics_4t.assign(harmonics_4t.ptr(), harmonics_4t.ptr() + harmonics_4t.size());
		if (!voice_keys_) voice_keys_ = std::make_unique<nk::voice::RenderKeys>();
		voice_bound_.ready = true;
		return true;
	}

	// NK-7l: GlowVoice.render_telemetry for `snapshot` and `frames` from the voice's state (VoiceState order) and last
	// family: [PCM, next state, last family], or [] to render in GDScript. Audio only.
	// NK-10: not timed. It runs on the audio worker (as do glow_voice_bind and glow_voice_block); method_timer_ is not
	// thread-safe.
	Array glow_voice_render(const Dictionary &snapshot, int64_t frames, const PackedFloat64Array &state,
			const String &last_family) const {
		Array out;
		if (!voice_bound_.ready || !voice_keys_ || state.size() != nk::voice::kVsCount) return out;
		godot::PackedVector2Array pcm;
		double next[nk::voice::kVsCount];
		String family = last_family;
		if (!nk::voice::render(*voice_keys_, voice_bound_, snapshot, frames, state.ptr(), family, pcm, next)) return out;
		PackedFloat64Array next_state;
		next_state.resize(nk::voice::kVsCount);
		for (int i = 0; i < nk::voice::kVsCount; ++i) next_state[i] = next[i];
		out.append(pcm);
		out.append(next_state);
		out.append(family);
		return out;
	}

	// NK-6k: FlightSession._prop_disc (HullContact.prop_disc of the model's propulsion): hub and unit axis in body FRD
	// and radius. Each installation prepares its own.
	bool prepare_prop_strike(const PackedFloat64Array &hub, const PackedFloat64Array &axis, double radius) {
		prop_strike_ready_ = stage_ready_ && !heli_stage_ready_ && hub.size() == 3 && axis.size() == 3 &&
			std::isfinite(radius) && radius > 0.0;
		for (int i = 0; prop_strike_ready_ && i < 3; ++i) {
			if (!std::isfinite(hub[i]) || !std::isfinite(axis[i])) prop_strike_ready_ = false;
			prop_hub_[i] = hub[i];
			prop_axis_[i] = axis[i];
		}
		prop_radius_ = radius;
		return prop_strike_ready_;
	}

	// NK-6k: 1 when HullContact.prop_disc_depth(s, disc, the stage's lake, any finite time).depth <= 0, so
	// FlightSession._check_prop_strike finds no strike: the analytic point and
	// the padded disc footprint are both on dry ground. The reference then
	// keeps its flat-datum depth, computed here in its order.
	// -1 for the reference otherwise, strikes included.
	int64_t stage_prop_strike_clear(const PackedFloat64Array &s) {
		if (!prop_strike_ready_ || heli_stage_ready_ || !stage_ready_ || !read_state(s) || !stage_.ground.lake_valid) return -1;
		const double *v = s.ptr();
		for (int i = 0; i < 10; ++i) {
			if (!std::isfinite(v[i])) return -1;
		}
		const nk::R q[4] = {v[6], v[7], v[8], v[9]};
		const nk::R w = q[0], x = q[1], y = q[2], z = q[3];
		// hull_contact.gd _down_row, then prop_disc_depth's lowest rim point.
		const nk::R down[3] = {2.0 * (x * z - w * y), 2.0 * (y * z + w * x), 1.0 - 2.0 * (x * x + y * y)};
		const nk::R *a = prop_axis_;
		const nk::R along = down[0] * a[0] + down[1] * a[1] + down[2] * a[2];
		const nk::R p[3] = {down[0] - along * a[0], down[1] - along * a[1], down[2] - along * a[2]};
		const nk::R p_len = nk::sqrt_(p[0] * p[0] + p[1] * p[1] + p[2] * p[2]);
		nk::R lowest[3] = {prop_hub_[0], prop_hub_[1], prop_hub_[2]};
		if (p_len.v > 1.0e-9) {
			const nk::R k = nk::R(prop_radius_) / p_len;
			for (int i = 0; i < 3; ++i) lowest[i] = lowest[i] + p[i] * k;
		}
		const nk::R depth = nk::R(v[2]) + down[0] * lowest[0] + down[1] * lowest[1] + down[2] * lowest[2];
		if (!(depth.v <= 0.0)) return -1;
		const nk::LakeTerrain &lake = stage_.ground.lake;
		if (!lake.present) return 1;
		const std::array<nk::R, 3> point = nk::q_rotate3(q, lowest);
		const nk::R north = nk::R(v[0]) + point[0];
		const nk::R east = nk::R(v[1]) + point[1];
		if (!nk::lake_footprint_clear(lake, north, east, nk::kLakeSampleEpsilon)) {
			return -1;
		}
		const std::array<nk::R, 3> hub = nk::q_rotate3(q, prop_hub_);
		const nk::R hub_north = nk::R(v[0]) + hub[0];
		const nk::R hub_east = nk::R(v[1]) + hub[1];
		const nk::R qq = w * w + x * x + y * y + z * z;
		const nk::R pad = nk::R(prop_radius_) * (1.0 + 4.0 * qq) + 0.001;
		return nk::lake_footprint_clear(lake, hub_north, hub_east, pad) ? 1 : -1;
	}

	// NK-6j: FlightSession.gear_collapsed(s) for the pre-tick guard, from the endpoint compressions of the tick context
	// the guarded pre-step installed (stage_compressions refuses whatever it cannot answer exactly): 1 collapsed, 0 not,
	// -1 for the reference.
	int64_t stage_guard_collapsed(const PackedFloat64Array &s, const PackedFloat64Array &aux) {
		// stage_compressions' values, read in place instead of through a packed copy (NK-13).
		if (!endpoint_compressions(s, aux) || compressions_scratch_.empty()) return -1;
		const std::vector<nk::R> &compressions = compressions_scratch_;
		const nk::GroundContext &ground = stage_.retraction.enabled ? tick_.posed_ground : stage_.ground;
		if (ground.gear.contacts.size() != compressions.size()) return -1;
		for (size_t i = 0; i < compressions.size(); ++i) {
			const double limit = ground.gear.contacts[i].max_compression.v;
			if (std::isnan(limit)) return -1;
			if (compressions[i].v > limit) return 1;
		}
		return 0;
	}

	// NK-6o: Wheels.evaluate(s, posed gear, steer, surfaces, anchors, speeds, brake, diagnostics, lake)'s diagnostics and
	// frames for GroundAudioModel.snapshot_contacts, at the endpoint whose ground endpoint_ground accepts: [1, n, n rows
	// of nk::kWheelRowSize], [0] where every wheel is beyond the terrain's height bound (no diagnostics), or [] for the
	// reference (another wheel count, a nonfinite input, the reference's failure shape).
	PackedFloat64Array stage_wheel_rows(const PackedFloat64Array &s, const PackedFloat64Array &aux, double steer,
			const PackedFloat64Array &anchors, const PackedFloat64Array &speeds, double brake) {
		const nk::GroundContext *ground = endpoint_ground(s, aux);
		if (ground == nullptr || speeds.size() != static_cast<int64_t>(ground->gear.contacts.size()) ||
				!std::isfinite(steer) || !std::isfinite(brake)) return PackedFloat64Array();
		for (int64_t i = 0; i < anchors.size(); ++i) {
			if (!std::isfinite(anchors[i])) return PackedFloat64Array();
		}
		for (int64_t i = 0; i < speeds.size(); ++i) {
			if (!std::isfinite(speeds[i])) return PackedFloat64Array();
		}
		nk::R state[kStateSize];
		load(s, state);
		if (!nk::wheels_evaluate(state, *ground, steer, anchors.ptr(), static_cast<int>(anchors.size()), speeds.ptr(),
				static_cast<int>(speeds.size()), brake, wheel_rows_loads_, wheel_rows_rates_, &wheel_rows_)) {
			return PackedFloat64Array();
		}
		++wheel_rows_answers_;
		if (wheel_rows_.empty()) return PackedFloat64Array({0.0});
		const int64_t count = static_cast<int64_t>(wheel_rows_.size()) / nk::kWheelRowSize;
		if (count != speeds.size()) return PackedFloat64Array();
		PackedFloat64Array out;
		out.resize(2 + static_cast<int64_t>(wheel_rows_.size()));
		double *o = out.ptrw();
		o[0] = 1.0;
		o[1] = static_cast<double>(count);
		for (size_t i = 0; i < wheel_rows_.size(); ++i) o[2 + i] = wheel_rows_[i].v;
		return out;
	}

	// NK-7j: stage_wheel_rows for the published endpoint and, from those rows, GroundAudioModel.snapshot_contacts' rows
	// in one call. Empty: evaluate everything; [wheel rows]: the audio rows are refused, so the caller builds them from
	// the wheel rows; [wheel rows, row dictionaries...]: answered. The loaded rows come from the wheel rows
	// (nk_audio_rows.hpp loaded_rows); NK-7k: where the rows are [0] (beyond the terrain's reach), from each contact's
	// frame (band_rows). surfaces: the environment's table; support: its prepared ground support
	// (Environment._ground_support), which Environment.sample_support uses while its surfaces equal that table. Both must
	// carry the stage's bits, and the support must be a successful legacy-law preparation; arms and ids: every contact's.
	godot::Array stage_wheel_audio_rows(const PackedFloat64Array &s, const PackedFloat64Array &aux, double steer,
			const PackedFloat64Array &anchors, const PackedFloat64Array &speeds, double brake, const PackedFloat64Array &arms,
			const PackedStringArray &ids, double reference_load, double time_s, const PackedFloat64Array &surfaces,
			const Dictionary &support) {
		godot::Array out;
		const PackedFloat64Array rows = stage_wheel_rows(s, aux, steer, anchors, speeds, brake);
		if (rows.is_empty()) return out;
		out.push_back(rows);
		const bool beyond = rows.size() == 1 && rows[0] == 0.0;
		const nk::GroundContext *ground = rows.size() > 2 || beyond ? endpoint_ground(s, aux) : nullptr;
		if (ground == nullptr) return out;
		const nk::SurfaceTable &table = ground->surfaces;
		const auto same_table = [&table](const PackedFloat64Array &values) {
			return static_cast<size_t>(values.size()) == table.values.size() &&
				std::memcmp(values.ptr(), table.values.data(), sizeof(double) * table.values.size()) == 0;
		};
		const Variant ok = support.get("ok", Variant());
		const Variant format = support.get("format", Variant());
		const Variant law = support.get("geometry_law", Variant());
		const Variant prepared = support.get("surfaces", Variant());
		const Variant regions = support.get("regions", Variant());
		// NK-15: with the RC circuit sample_support refuses before it reads its table, so nothing here is compared.
		const bool refused = static_cast<bool>(ground->track);
		if (!refused && (!same_table(surfaces) || ok.get_type() != Variant::BOOL || !static_cast<bool>(ok) ||
				format.get_type() != Variant::STRING || godot::String(format) != godot::String("openrc-ground-support v1") ||
				law.get_type() != Variant::STRING || godot::String(law) != godot::String("legacy-field-relief-v1") ||
				prepared.get_type() != Variant::PACKED_FLOAT64_ARRAY || !same_table(prepared) ||
				regions.get_type() != Variant::ARRAY)) {
			return out;
		}
		const godot::Array region_rows = refused ? godot::Array() : godot::Array(regions);
		if (!row_keys_) row_keys_ = std::make_unique<nk::sound::RowKeys>();
		godot::Array audio;
		int64_t count = 0;
		if (beyond) {
			// The reference's Ground.loads per contact answers no loads beyond the same bound that answered [0]: the
			// lake route checks reach + the table's height bound, the plain route reach alone.
			const nk::R down = s[2];
			const nk::R reach = ground->gear.reach;
			// NK-15: with the RC circuit every contact takes the sampled route, whose bound adds the course's.
			if (!(-down > reach + nk::max_height_validated(table) + nk::rc_track_max_height(ground->track)) ||
					!(-down > reach)) return out;
			if (!endpoint_frames(s, steer, arms, *ground, audio_frames_)) return out;
			count = static_cast<int64_t>(audio_frames_.size());
			audio = nk::sound::band_rows(*row_keys_, s, audio_frames_, arms, ids, reference_load, time_s, table,
				ground->lake, region_rows, refused);
		} else {
			count = static_cast<int64_t>(rows[1]);
			if (rows.size() != 2 + count * nk::kWheelRowSize) return out;
			audio = nk::sound::loaded_rows(*row_keys_, s, rows.ptr() + 2, count, arms, ids, reference_load, time_s, table,
				ground->lake, region_rows, refused);
		}
		if (audio.size() != count) return out;
		out.append_array(audio);
		return out;
	}

	// NK-7k: Wheels.frame for every contact of the endpoint's ground at `s` (the stage's wheel_frame, as
	// GroundAudioModel._contact_kinematics evaluates it), when `arms` carries every contact position's bits in order.
	bool endpoint_frames(const PackedFloat64Array &s, double steer, const PackedFloat64Array &arms,
			const nk::GroundContext &ground, std::vector<nk::WheelFrame> &frames) const {
		frames.clear();
		const std::vector<nk::WheelContact> &contacts = ground.gear.contacts;
		if (!std::isfinite(steer) || contacts.empty() || arms.size() != static_cast<int64_t>(contacts.size()) * 3) {
			return false;
		}
		for (size_t i = 0; i < contacts.size(); ++i) {
			for (int j = 0; j < 3; ++j) {
				const double expected = contacts[i].position[j].v;
				if (std::memcmp(&arms.ptr()[i * 3 + static_cast<size_t>(j)], &expected, sizeof(double)) != 0) return false;
			}
		}
		nk::R state[kStateSize];
		load(s, state);
		const nk::Rotation a = nk::wheel_rotation(state);
		for (const nk::WheelContact &c : contacts) frames.push_back(nk::wheel_frame(state, c, steer, ground, a));
		return true;
	}

	// NK-7k: GroundAudioModel.approach_speeds' values for the published endpoint (nk_audio_rows.hpp approach_speeds),
	// one per contact in order; empty to evaluate them in GDScript. arms: every contact's position.
	PackedFloat64Array stage_wheel_approach_speeds(const PackedFloat64Array &s, const PackedFloat64Array &aux, double steer,
			const PackedFloat64Array &arms) {
		const nk::GroundContext *ground = endpoint_ground(s, aux);
		if (ground == nullptr || !endpoint_frames(s, steer, arms, *ground, audio_frames_)) return PackedFloat64Array();
		return nk::sound::approach_speeds(s, audio_frames_, arms);
	}

	int64_t wheel_rows_answers() const { return wheel_rows_answers_; }

	// F5b: glow/propeller.gd's torque at (rpm, axial speed) and at (rpm, 0) from the prepared glow stage's blade model,
	// for flight audio's shaft load (Propulsion.thrust_torque()[1] and prop_torque()); NaN where the evaluator refuses
	// the query, empty without a glow stage. A pure function of the prepared installation and its arguments.
	PackedFloat64Array stage_glow_blade_torques(double rpm, double axial_speed, double density) const {
		if (heli_stage_ready_ || !stage_ready_ || !stage_.glow.ready) return PackedFloat64Array();
		const nk::GlowBladePoint moving = nk::glow_blade_evaluate(stage_.glow.blade, rpm, axial_speed, density);
		const nk::GlowBladePoint still = nk::glow_blade_evaluate(stage_.glow.blade, rpm, 0.0, density);
		PackedFloat64Array out;
		out.resize(2);
		out[0] = moving.ok ? moving.torque_nm.v : nk::kNan;
		out[1] = still.ok ? still.torque_nm.v : nk::kNan;
		return out;
	}

	// NK-7a: the soundscape model's pure functions (nk_soundscape.hpp), for flight audio and their parity tests.
	double sound_doppler(const godot::Vector3 &source, const godot::Vector3 &listener, const godot::Vector3 &source_velocity,
			const godot::Vector3 &listener_velocity, double sound_speed) const {
		return nk::sound::doppler(source, listener, source_velocity, listener_velocity, sound_speed).v;
	}

	// values: [rpm, max_rpm, load, throttle, airspeed, wind_speed, running (1/0), blades, sun_elevation, kind
	// (TargetKind), jet_velocity, jet_velocity_max] -> [motor_gain, prop_gain, motor_pitch, prop_pitch, air_gain, wind_low,
	// wind_high, foliage, bird_activity, exhaust_angle_deg]; empty for a malformed request.
	PackedFloat64Array sound_targets(const PackedFloat64Array &values, const godot::Vector3 &exhaust,
			const godot::Vector3 &listener, const godot::Vector3 &source) const {
		PackedFloat64Array out;
		if (values.size() != 12) return out;
		const double *v = values.ptr();
		const nk::sound::Targets t = nk::sound::targets(v[0], v[1], v[2], v[3], v[4], v[5], v[6] != 0.0, v[7], v[8],
			static_cast<int>(v[9]), v[1], v[10], v[11], exhaust, listener, source);
		out.resize(10);
		out[0] = t.motor_gain.v; out[1] = t.prop_gain.v; out[2] = t.motor_pitch.v; out[3] = t.prop_pitch.v;
		out[4] = t.air_gain.v; out[5] = t.wind_low.v; out[6] = t.wind_high.v; out[7] = t.foliage.v;
		out[8] = t.bird_activity.v; out[9] = t.exhaust_angle_deg.v;
		return out;
	}

	double sound_humidity(double relative_humidity_pct, double temperature_k, double pressure_pa) const {
		return nk::sound::humidity_molar_pct(relative_humidity_pct, temperature_k, pressure_pa).v;
	}

	double sound_absorption_cutoff(double path_m, double temperature_k, double pressure_pa, double humidity_pct) const {
		return nk::sound::absorption_cutoff_hz(path_m, temperature_k, pressure_pa, humidity_pct).v;
	}

	double sound_screening(const godot::Vector3 &source, const godot::Vector3 &listener, const godot::PackedFloat32Array &boxes) const {
		return nk::sound::screening(source, listener, boxes.ptr(), boxes.size() / 6).v;
	}

	PackedFloat64Array sound_activity(double sun_elevation, double wind_speed, double temperature_c) const {
		nk::R values[5];
		nk::sound::wildlife_activity(sun_elevation, wind_speed, temperature_c, values);
		PackedFloat64Array out;
		out.resize(5);
		for (int i = 0; i < 5; ++i) out[i] = values[i].v;
		return out;
	}

	double sound_distance_gain(double distance_m) const { return nk::sound::distance_gain(distance_m).v; }

	// NK-7b: audio/soundscape.gd update_sound (nk_soundscape_core.hpp). bind takes the soundscape's fourteen voices, its
	// glow player (or null), both bus filters, trees, canopy boxes [px, py, pz, sx, sy, sz], the targets kind and the
	// mix state (sound_core_state's layout); false leaves the core unbound. frame and events return empty when they
	// refuse; nothing changes then.
	bool sound_core_bind(const godot::Array &voices, const godot::Variant &glow_player, const godot::Variant &absorption_filter,
			const godot::Variant &screen_filter, const godot::PackedVector3Array &trees, const godot::PackedFloat32Array &canopies,
			int64_t kind, const PackedFloat64Array &state) {
		if (!sound_core_) sound_core_ = std::make_unique<nk::sound::Core>();
		return sound_core_->bind(voices, glow_player, absorption_filter, screen_filter, trees, canopies, kind, state);
	}

	// NK-7c: the recorded powertrain bank (nk_soundscape_core.hpp Core::bind_bank), after sound_core_bind.
	bool sound_core_bind_bank(const godot::Array &players, const PackedFloat64Array &layers, int64_t family,
			double profile_max_rpm, double trim_db, const PackedFloat64Array &state) {
		return sound_core_ && sound_core_->bind_bank(players, layers, family, profile_max_rpm, trim_db, state);
	}

	PackedFloat64Array sound_core_frame(const godot::Dictionary &snapshot, double delta, int64_t flags) {
		return sound_core_ ? sound_core_->frame(snapshot, delta, flags) : PackedFloat64Array();
	}

	PackedFloat64Array sound_core_events(const PackedFloat64Array &species_levels) {
		return sound_core_ ? sound_core_->events(species_levels) : PackedFloat64Array();
	}

	godot::Dictionary sound_core_heard(const godot::Dictionary &snapshot) const {
		return sound_core_ ? sound_core_->heard(snapshot) : snapshot;
	}

	void sound_core_reset(bool absorption) {
		if (sound_core_) sound_core_->reset(absorption);
	}

	PackedFloat64Array sound_core_state() const {
		return sound_core_ ? sound_core_->state() : PackedFloat64Array();
	}

	int64_t sound_core_history_size() const { return sound_core_ ? sound_core_->history_size() : 0; }

	// NK-7d: audio/ground_audio.gd in accepted-tick mode (nk_ground_audio_core.hpp). open makes a fresh core and
	// answers whether the engine binds it needs exist; slots then bind in _slot_for's order.
	bool ground_core_open() {
		ground_core_ = std::make_unique<nk::sound::GroundCore>();
		return nk::sound::engine_binds().ok;
	}
	bool ground_core_bind_slot(const godot::String &id, const godot::Array &roll, const godot::Variant &impact, double roll_offset,
			const PackedFloat64Array &stream_lengths) {
		return ground_core_ && ground_core_->bind_slot(id, roll, impact, roll_offset, stream_lengths);
	}
	bool ground_core_observe(const godot::Dictionary &snapshot) { return ground_core_ && ground_core_->observe(snapshot); }
	bool ground_core_touchdown_possible() const { return !ground_core_ || ground_core_->touchdown_possible(); }
	bool ground_core_touchdown_possible_at(const PackedStringArray &identities, const PackedFloat64Array &compressions) const {
		return !ground_core_ || ground_core_->touchdown_possible_at(identities, compressions);
	}
	void ground_core_note_skipped_tick(int64_t tick, const PackedStringArray &identities, const PackedFloat64Array &approaches) {
		if (ground_core_) ground_core_->note_skipped_tick(tick, identities, approaches);
	}
	godot::Array ground_core_pending_slots(int64_t tick, bool paused) const {
		return ground_core_ ? ground_core_->pending_slots(tick, paused) : godot::Array();
	}
	PackedFloat64Array ground_core_frame(int64_t tick, bool paused, double engine_power, double delta,
			const godot::Vector3 &listener, double tick_rate_hz, bool seed) {
		return ground_core_ ? ground_core_->frame(tick, paused, engine_power, delta, listener, tick_rate_hz, seed)
			: PackedFloat64Array();
	}
	void ground_core_stop() { if (ground_core_) ground_core_->stop(); }
	void ground_core_reset() { if (ground_core_) ground_core_->reset(); }
	void ground_core_release_buses() { if (ground_core_) ground_core_->release_buses(); }
	int64_t ground_core_accepted_tick() const { return ground_core_ ? ground_core_->accepted_tick() : -1; }
	godot::Dictionary ground_core_diagnostics() const { return ground_core_ ? ground_core_->diagnostics() : godot::Dictionary(); }
	godot::Array ground_core_state() const { return ground_core_ ? ground_core_->state() : godot::Array(); }

	// NK-7e: audio/mechanical_audio.gd in accepted-tick mode (nk_mechanical_audio_core.hpp). bind makes a fresh core.
	bool mechanical_core_bind(const godot::Array &event_players, const godot::Variant &servo_loop, double servo_loop_length,
			const godot::Variant &gear_loop, double gear_loop_length, const godot::Array &takes, double servo_level,
			double profile_pitch, const godot::PackedInt64Array &counters) {
		mechanical_core_ = std::make_unique<nk::sound::MechanicalCore>();
		return mechanical_core_->bind(event_players, servo_loop, servo_loop_length, gear_loop, gear_loop_length, takes,
			servo_level, profile_pitch, counters);
	}
	bool mechanical_core_bind_motion_player(const godot::String &key, const godot::Variant &player) {
		return mechanical_core_ && mechanical_core_->bind_motion_player(key, player);
	}
	bool mechanical_core_observe(const godot::Dictionary &snapshot) {
		return mechanical_core_ && mechanical_core_->observe(snapshot);
	}
	godot::Array mechanical_core_prepare(const godot::Dictionary &snapshot, double delta) {
		return mechanical_core_ ? mechanical_core_->prepare(snapshot, delta) : godot::Array();
	}
	bool mechanical_core_failed() const { return !mechanical_core_ || mechanical_core_->failed(); }
	bool mechanical_core_finish() { return mechanical_core_ && mechanical_core_->finish(); }
	void mechanical_core_reset() { if (mechanical_core_) mechanical_core_->reset(); }
	godot::Dictionary mechanical_core_diagnostics() const {
		return mechanical_core_ ? mechanical_core_->diagnostics() : godot::Dictionary();
	}
	godot::Array mechanical_core_state() const { return mechanical_core_ ? mechanical_core_->state() : godot::Array(); }
	// NK-7f: ground_audio_model.gd _unloaded_rows and flight_audio.gd snapshot's source kinematics (nk_audio_rows.hpp).
	godot::Array audio_unloaded_rows(const PackedFloat64Array &state, const PackedFloat64Array &arms, const PackedStringArray &ids,
			double reference_load) {
		if (!row_keys_) row_keys_ = std::make_unique<nk::sound::RowKeys>();
		return nk::sound::unloaded_rows(*row_keys_, state, arms, ids, reference_load);
	}
	PackedFloat64Array audio_source_kinematics(const PackedFloat64Array &state, const PackedFloat64Array &offset,
			const PackedFloat64Array &axis) const {
		return nk::sound::source_kinematics(state, offset, axis);
	}

	// NK-8a: render/projected_shadow.gd's per-part pose and visibility walks (nk_shadow_parts.hpp).
	bool shadow_parts_bind(const godot::PackedInt64Array &ids, const godot::Array &rests, const godot::PackedByteArray &bound) {
		if (!shadow_parts_) shadow_parts_ = std::make_unique<nk::render::ShadowParts>();
		return shadow_parts_->bind(ids, rests, bound);
	}
	godot::Array shadow_part_poses(int64_t source_id) const {
		return shadow_parts_ ? shadow_parts_->poses(source_id) : godot::Array();
	}

	godot::Array mechanical_core_accepted_events() const {
		return mechanical_core_ ? mechanical_core_->accepted_events() : godot::Array();
	}

	// NK-6s: physics/glow/vibration.gd evaluate's numbers for a validated geometry [crank radius, rod, reciprocating
	// mass, cosine 1x, cosine 2x, cycle revolutions]: [ok (1/0), phase, source force, 1x cosine, 1x sine, 2x cosine,
	// 2x sine, 1x peak, 2x peak, opportunity Hz, mean fire rate Hz], in its operation order. 0 wherever evaluate fails
	// (the caller then runs it for the exact failure). Presentation only (flight audio's glow voice).
	PackedFloat64Array glow_vibration(const PackedFloat64Array &geometry, double crank_phase, double omega, double alpha,
			double firing) const {
		PackedFloat64Array out;
		out.resize(11);
		out.fill(0.0);
		if (geometry.size() != 6) return out;
		if (!std::isfinite(crank_phase) || !std::isfinite(omega) || !std::isfinite(alpha) || !std::isfinite(firing)) return out;
		if (omega < 0.0 || firing < 0.0 || firing > 1.0) return out;
		const nk::R tau = 6.28318530717958647692;
		const nk::R phase = nk::gv_fposmod(nk::R(crank_phase), tau);
		if (!nk::is_finite(phase)) return out;
		const nk::R radius = geometry[0], rod = geometry[1], mass = geometry[2];
		const nk::R c1 = geometry[3], c2 = geometry[4];
		const int64_t cycle = static_cast<int64_t>(geometry[5]);
		const nk::R w = omega, a = alpha;
		const nk::R sine = nk::sin_(phase);
		const nk::R cosine = nk::cos_(phase);
		const nk::R root_argument = rod * rod - radius * radius * sine * sine;
		if (!nk::is_finite(root_argument) || !(root_argument.v > 0.0)) return out;
		const nk::R r = nk::sqrt_(root_argument);
		const nk::R position_derivative = radius * sine + radius * radius * sine * cosine / r;
		const nk::R position_second_derivative = radius * cosine + radius * radius * ((cosine * cosine - sine * sine) / r +
			radius * radius * sine * sine * cosine * cosine / (r * r * r));
		const nk::R piston_acceleration = position_second_derivative * w * w + position_derivative * a;
		const nk::R source_force = -mass * piston_acceleration;
		const nk::R c1_cos = mass * c1 * w * w;
		const nk::R c1_sin = mass * c1 * a;
		const nk::R c2_cos = mass * nk::R(4.0) * c2 * w * w;
		const nk::R c2_sin = mass * nk::R(2.0) * c2 * a;
		const nk::R order_1x = nk::sqrt_(c1_cos * c1_cos + c1_sin * c1_sin);
		const nk::R order_2x = nk::sqrt_(c2_cos * c2_cos + c2_sin * c2_sin);
		const nk::R opportunity = w / tau / nk::R(static_cast<double>(cycle));
		const nk::R mean = opportunity * nk::R(firing);
		const nk::R values[9] = {source_force, order_1x, order_2x, c1_cos, c1_sin, c2_cos, c2_sin, opportunity, mean};
		for (const nk::R &value : values) {
			if (!nk::is_finite(value)) return out;
		}
		out[0] = 1.0; out[1] = phase.v; out[2] = source_force.v; out[3] = c1_cos.v; out[4] = c1_sin.v; out[5] = c2_cos.v;
		out[6] = c2_sin.v; out[7] = order_1x.v; out[8] = order_2x.v; out[9] = opportunity.v; out[10] = mean.v;
		return out;
	}

	// NK-6r: audio/soundscape_model.gd retarded_emission, exact (nk_soundscape.hpp): [index, alpha, delay, truncated
	// (1/0)]. Presentation only.
	PackedFloat64Array retarded_emission(const PackedFloat64Array &times, const godot::PackedVector3Array &positions,
			const godot::Vector3 &listener, double now, double sound_speed, int64_t min_index) const {
		const int64_t count = std::min(times.size(), positions.size());
		const nk::sound::Emission e = nk::sound::retarded_emission(times.ptr(), positions.ptr(), count, listener, now,
			sound_speed, min_index);
		PackedFloat64Array out;
		out.resize(4);
		out[0] = double(e.index); out[1] = e.alpha; out[2] = e.delay; out[3] = e.truncated ? 1.0 : 0.0;
		return out;
	}

	// NK-6q: Simulation.step's own checks and the session's state checks, exact; the reference runs them in GDScript.
	// Pure functions of their arguments: no prepared stage is needed.
	// simulation.gd state_is_valid: 13 finite values and a quaternion norm above MIN_QUATERNION_NORM_SQ.
	bool state_valid(const PackedFloat64Array &s) const {
		if (s.size() != nk::kTickBody) return false;
		const double *v = s.ptr();
		nk::R body[nk::kTickBody];
		for (int i = 0; i < nk::kTickBody; ++i) body[i] = v[i];
		return nk::tick_body_valid(body);
	}

	// scenery_collision.gd _state_is_valid: 13 finite values and |_dot4(q, q) - 1| <= 1.0e-9.
	bool scenery_state_valid(const PackedFloat64Array &s) const {
		if (s.size() != nk::kTickBody) return false;
		const double *v = s.ptr();
		for (int i = 0; i < nk::kTickBody; ++i) {
			if (!std::isfinite(v[i])) return false;
		}
		const int a = nk::kTickAtt;
		nk::R q_norm = 0.0; // _dot4: out := 0.0, then out += a[axis] * b[axis]
		for (int axis = 0; axis < 4; ++axis) q_norm = q_norm + nk::R(v[a + axis]) * nk::R(v[a + axis]);
		return nk::is_finite(q_norm) && std::fabs((q_norm - nk::R(1.0)).v) <= 1.0e-9;
	}

	// simulation.gd _array_is_finite(candidate, expected_size) for inputs, aux and continuous.
	static bool finite_sized(const PackedFloat64Array &values, int64_t expected_size) {
		if (expected_size >= 0 && values.size() != expected_size) return false;
		const double *v = values.ptr();
		for (int64_t i = 0; i < values.size(); ++i) {
			if (!std::isfinite(v[i])) return false;
		}
		return true;
	}

	bool arrays_finite(const PackedFloat64Array &inputs, int64_t input_size, const PackedFloat64Array &aux, int64_t aux_size,
			const PackedFloat64Array &continuous, int64_t continuous_size) const {
		return finite_sized(inputs, input_size) && finite_sized(aux, aux_size) && finite_sized(continuous, continuous_size);
	}

	// simulation.gd _refresh_inertia_inverse's cache test: _same_array(inertia, cache) (`!=` per entry, so a NaN never
	// matches) and _array_is_finite(inverse, 6).
	bool inertia_cached(const PackedFloat64Array &inertia, const PackedFloat64Array &cache, const PackedFloat64Array &inverse) const {
		if (inertia.size() != cache.size()) return false;
		const double *a = inertia.ptr();
		const double *b = cache.ptr();
		for (int64_t i = 0; i < inertia.size(); ++i) {
			if (a[i] != b[i]) return false;
		}
		return finite_sized(inverse, 6);
	}

	// NK-5i: the statistics sampler's evaluations of the accepted endpoint (statistics/fixed_wing_adapter.gd sample)
	// in one answer: [V, terrain height, slope north, slope east, collapsed (1/0), c_0 .. c_{n-1}], as
	// FlightSession.air_data(s, t).V (pre_step_air with the endpoint aux), Environment.ground(north, east) without an
	// RC track (the stage's surface table and lake), gear_compressions(s) (stage_compressions) and Ground.collapsed's
	// comparison of each compression with its posed contact's max_compression give them. Empty refuses, the caller
	// then evaluates the reference: every stage_compressions refusal, an aux of another layout or a nonfinite time,
	// a refused air sample or a contact without a numeric travel limit.
	// NK-7i: FlightSession.wind_at(time_s) at the state's position and air_data(s, time_s)'s v_air and V for the
	// published endpoint (flight audio's per-frame reads): [wind north, east, down, v_air x, y, z, V] from the prepared
	// stage, as pre_step_air evaluates them (NK-5g, NK-5i). Spatial weather and every refusal answer empty (GDScript).
	// NK-7m: GlowAudioState.shaft_torques for the published endpoint (flight audio's shaft load): [torque at (rpm, axial
	// speed), torque at (rpm, 0)] with the endpoint's v_air and density as pre_step_air evaluates them. A glow stage
	// answers from its blade model at Propulsion.axis' axial speed; otherwise the Ct/Cp propeller answers
	// Propulsion.thrust_torque()[1] and prop_torque(rpm, 0). Empty: spatial weather, no propeller tables, any refusal.
	PackedFloat64Array stage_endpoint_torques(const PackedFloat64Array &s, const PackedFloat64Array &aux, double time_s,
			double rpm) {
		if (heli_stage_ready_ || !stage_ready_ || !tick_.ready || !read_state(s) || !std::isfinite(time_s) ||
				stage_.spatial_weather || aux.size() != static_cast<int64_t>(stage_.layout.aux_size)) {
			return PackedFloat64Array();
		}
		const bool glow = stage_.glow.ready;
		if (!glow && (stage_.prop.ct.empty() || stage_.prop.cp.empty())) return PackedFloat64Array();
		facts_aux_.resize(static_cast<size_t>(aux.size()));
		for (int64_t i = 0; i < aux.size(); ++i) facts_aux_[static_cast<size_t>(i)] = aux[i];
		nk::R state[kStateSize];
		load(s, state);
		nk::Air air;
		if (!nk::pre_step_air(state, nk::R(time_s), facts_aux_, stage_, air)) return PackedFloat64Array();
		const nk::WeatherAir atmosphere = nk::weather_air(stage_.weather, state[2]);
		const nk::R rho = stage_.has_weather ? atmosphere.density : stage_.density;
		const nk::R speed = rpm;
		PackedFloat64Array out;
		out.resize(2);
		if (glow) {
			const nk::R *axis = stage_.prop.axis;
			const nk::R axial = air.v[0] * axis[0] + air.v[1] * axis[1] + air.v[2] * axis[2];
			const nk::GlowBladePoint moving = nk::glow_blade_evaluate(stage_.glow.blade, speed, axial, rho);
			const nk::GlowBladePoint still = nk::glow_blade_evaluate(stage_.glow.blade, speed, 0.0, rho);
			out[0] = moving.ok ? moving.torque_nm.v : nk::kNan;
			out[1] = still.ok ? still.torque_nm.v : nk::kNan;
		} else {
			out[0] = nk::prop_thrust_torque(air.v, speed, stage_.prop, rho)[1].v;
			out[1] = nk::prop_torque(speed, 0.0, stage_.prop, rho).v;
		}
		return out;
	}

	// NK-8c: the exhaust smoke's propeller wash at the published endpoint (main.gd _profile_smoke_wash, per accepted
	// tick): [Slipstream.wake(v_air, thrust, torque, prop, rho).w] with the endpoint's v_air and density as
	// pre_step_air evaluates them (stage_endpoint_torques) and Propulsion.thrust_torque's thrust and torque: a glow
	// stage's blade model at Propulsion.axis' axial speed, otherwise the Ct/Cp propeller. The caller clamps it and turns
	// it into render axes. Empty: spatial weather, no slipstream, no propeller tables, any refusal.
	PackedFloat64Array stage_endpoint_wash(const PackedFloat64Array &s, const PackedFloat64Array &aux, double time_s,
			double rpm) {
		if (heli_stage_ready_ || !stage_ready_ || !tick_.ready || !read_state(s) || !std::isfinite(time_s) ||
				stage_.spatial_weather || !stage_.wake.enabled ||
				aux.size() != static_cast<int64_t>(stage_.layout.aux_size)) {
			return PackedFloat64Array();
		}
		const bool glow = stage_.glow.ready;
		if (!glow && (stage_.prop.ct.empty() || stage_.prop.cp.empty())) return PackedFloat64Array();
		facts_aux_.resize(static_cast<size_t>(aux.size()));
		for (int64_t i = 0; i < aux.size(); ++i) facts_aux_[static_cast<size_t>(i)] = aux[i];
		nk::R state[kStateSize];
		load(s, state);
		nk::Air air;
		if (!nk::pre_step_air(state, nk::R(time_s), facts_aux_, stage_, air)) return PackedFloat64Array();
		const nk::WeatherAir atmosphere = nk::weather_air(stage_.weather, state[2]);
		const nk::R rho = stage_.has_weather ? atmosphere.density : stage_.density;
		const nk::R speed = rpm;
		nk::R thrust = 0.0;
		nk::R torque = 0.0;
		if (glow) {
			const auto axis = nk::wake_axis(stage_.prop);
			const nk::R axial = air.v[0] * axis[0] + air.v[1] * axis[1] + air.v[2] * axis[2];
			const nk::GlowBladePoint point = nk::glow_blade_evaluate(stage_.glow.blade, speed, axial, rho);
			thrust = point.ok ? point.thrust_n : nk::R(nk::kNan);
			torque = point.ok ? point.torque_nm : nk::R(nk::kNan);
		} else {
			const auto loads = nk::prop_thrust_torque(air.v, speed, stage_.prop, rho);
			thrust = loads[0];
			torque = loads[1];
		}
		const nk::WakeState flow = nk::wake_state(air.v, thrust, torque, stage_.prop, stage_.wake, rho);
		PackedFloat64Array out;
		out.resize(1);
		out[0] = flow.w.v;
		return out;
	}

	PackedFloat64Array stage_endpoint_air(const PackedFloat64Array &s, const PackedFloat64Array &aux, double time_s) {
		if (heli_stage_ready_ || !stage_ready_ || !tick_.ready || !read_state(s) || !std::isfinite(time_s) ||
				stage_.spatial_weather || aux.size() != static_cast<int64_t>(stage_.layout.aux_size)) {
			return PackedFloat64Array();
		}
		facts_aux_.resize(static_cast<size_t>(aux.size()));
		for (int64_t i = 0; i < aux.size(); ++i) facts_aux_[static_cast<size_t>(i)] = aux[i];
		nk::R state[kStateSize];
		load(s, state);
		const nk::R at = time_s;
		std::array<nk::R, 3> wind{0.0, 0.0, 0.0};
		if (stage_.has_weather) {
			wind = nk::weather_wind(stage_.weather, state, at, facts_aux_, stage_.layout.turbulence, stage_.dt);
		} else if (!nk::is_finite(state[0]) || !nk::is_finite(state[1]) || !nk::is_finite(state[2]) || at.v < 0.0) {
			wind = {nk::kNan, nk::kNan, nk::kNan};
		}
		nk::Air air;
		if (!nk::pre_step_air(state, at, facts_aux_, stage_, air)) return PackedFloat64Array();
		const nk::R out[7] = {wind[0], wind[1], wind[2], air.v[0], air.v[1], air.v[2], air.V};
		return pack(out, 7);
	}

	PackedFloat64Array stage_endpoint_facts(const PackedFloat64Array &s, const PackedFloat64Array &aux, double time_s) {
		const PackedFloat64Array compressions = stage_compressions(s, aux);
		if (compressions.is_empty() || !std::isfinite(time_s) || aux.size() != static_cast<int64_t>(stage_.layout.aux_size)) {
			return PackedFloat64Array();
		}
		const nk::GroundContext &ground = stage_.retraction.enabled ? tick_.posed_ground : stage_.ground;
		if (static_cast<int64_t>(ground.gear.contacts.size()) != compressions.size()) return PackedFloat64Array();
		facts_aux_.resize(static_cast<size_t>(aux.size()));
		for (int64_t i = 0; i < aux.size(); ++i) {
			facts_aux_[static_cast<size_t>(i)] = aux[i];
		}
		nk::R state[kStateSize];
		load(s, state);
		nk::Air air;
		if (!nk::pre_step_air(state, nk::R(time_s), facts_aux_, stage_, air)) return PackedFloat64Array();
		const nk::Vec3 terrain = nk::ground_sample(state[0], state[1], ground.surfaces, ground.lake, ground.track).terrain;
		bool collapsed = false;
		for (int64_t i = 0; i < compressions.size(); ++i) {
			const double limit = ground.gear.contacts[static_cast<size_t>(i)].max_compression.v;
			if (std::isnan(limit)) return PackedFloat64Array();
			if (compressions[i] > limit) collapsed = true;
		}
		facts_scratch_.resize(5 + static_cast<size_t>(compressions.size()));
		facts_scratch_[0] = air.V;
		facts_scratch_[1] = terrain[0];
		facts_scratch_[2] = terrain[1];
		facts_scratch_[3] = terrain[2];
		facts_scratch_[4] = collapsed ? 1.0 : 0.0;
		for (int64_t i = 0; i < compressions.size(); ++i) {
			facts_scratch_[5 + static_cast<size_t>(i)] = compressions[i];
		}
		return pack(facts_scratch_);
	}

	double stage_wing_wake(const PackedFloat64Array &s, const PackedFloat64Array &air, const PackedFloat64Array &d,
			double ground_up) {
		nk::Deflections deflections;
		if (!stage_ready_ || !read_state(s) || air.size() != 7 || !read_deflections(d, deflections)) {
			return std::numeric_limits<double>::quiet_NaN();
		}
		nk::R state[kStateSize];
		nk::R values[7];
		load(s, state);
		load(air, values);
		nk::Air a;
		a.v[0] = values[0];
		a.v[1] = values[1];
		a.v[2] = values[2];
		a.V = values[3];
		a.alpha = values[4];
		a.beta = values[5];
		a.qbar = values[6];
		nk::ge_factors(state, stage_.aero, ground_up, wing_wake_ge_);
		return nk::wing_lift_coefficient_with(state, a, deflections, stage_.aero, wing_wake_ge_, true).v;
	}

	// Diagnostic boundary witnesses only: no arithmetic, global FP changes, or retained caller storage.
	Dictionary float64_transport(double scalar, const PackedFloat64Array &values) const {
		Dictionary out;
		out["scalar"] = scalar;
		out["values"] = values.duplicate();
		return out;
	}

	Dictionary math_control_state() const {
		Dictionary out;
#if defined(NK_MATH_APPLE_ARM64)
		std::uint64_t fpcr = 0;
		__asm__ __volatile__("mrs %0, fpcr" : "=r"(fpcr) : : "memory");
		out["available"] = true;
		out["fpcr"] = static_cast<std::int64_t>(fpcr);
#else
		out["available"] = false;
#endif
		return out;
	}

	// Element-wise shim probe for the oracle's semantic checks (NaN signs, signed zeros, clamps, wrapf seams).
	PackedFloat64Array math_probe(int fn, const PackedFloat64Array &a, const PackedFloat64Array &b,
			const PackedFloat64Array &c) const {
		const int64_t n = a.size();
		PackedFloat64Array out;
		out.resize(n);
		double *dst = out.ptrw();
		for (int64_t i = 0; i < n; ++i) {
			const nk::R x = a[i];
			const nk::R y = i < b.size() ? b[i] : 0.0;
			const nk::R z = i < c.size() ? c[i] : 0.0;
			nk::R r = nk::kNan;
			switch (fn) {
				case 0: r = nk::wrapf(x, y, z); break;
				case 1: r = nk::clampf(x, y, z); break;
				case 2: r = nk::maxf(x, y); break;
				case 3: r = nk::minf(x, y); break;
				case 4: r = nk::absf(x); break;
				case 5: r = nk::lerpf(x, y, z); break;
				case 6: r = nk::pow_(x, y); break;
				case 7: r = nk::atan2_(x, y); break;
				case 8: r = nk::sin_(x); break;
				case 9: r = nk::cos_(x); break;
				case 10: r = nk::sqrt_(x); break;
				case 11: r = nk::aero_smoothstep(x); break;
				case 12: r = nk::lake_smoothstep(x); break;
				case 13: r = nk::pow_(x, 2.0); break; // literal exponent through the shim (folding hazard)
				default: break;
			}
			dst[i] = r.v;
		}
		return out;
	}

	// Float literals as spelled in the mirrored GDScript, with the value this binary compiled for each.
	// The oracle compiles the same spellings in GDScript and compares bits (engine literal parser identity).
	Dictionary literal_table() const {
		Dictionary out;
		const struct {
			const char *spelling;
			double value;
		} table[] = {
			{"6.2831853071795864769", nk::kTau}, {"0.45", nk::kWaves[0][0]}, {"1.2", nk::kWaves[0][1]},
			{"0.8", nk::kWaves[0][2]}, {"0.6", nk::kWaves[0][3]}, {"0.17", nk::kWaves[0][4]},
			{"0.35", nk::kWaves[1][0]}, {"0.73", nk::kWaves[1][1]}, {"-0.35", nk::kWaves[1][2]},
			{"0.9367496998", nk::kWaves[1][3]}, {"2.11", nk::kWaves[1][4]}, {"0.20", nk::kWaves[2][0]},
			{"0.41", nk::kWaves[2][1]}, {"-0.8", nk::kWaves[2][3]}, {"4.73", nk::kWaves[2][4]},
			{"2.5", nk::kRollingRunway}, {"7.5", nk::kRollingRough}, {"0.001", nk::kReliefRunway},
			{"0.004", 0.004}, {"0.007", nk::kReliefRough}, {"0.025", nk::kLakeSampleEpsilon},
			{"0.00000001", nk::kLakeEdgeEpsilon}, {"0.0381", nk::kReferenceRadius}, {"0.02", nk::kStickSpeed},
			{"0.00003", 0.00003}, {"0.03", 0.03}, {"1e-6", 1e-6}, {"0.01", 0.01}, {"0.1", 0.1}, {"0.25", 0.25},
			{"1e-5", 1e-5}, {"PI", nk::kPi},
			{"TAU", nk::kTauConstant}, {"-0.1", nk::kCtFloor}, {"60.0", nk::kHullOmega}, {"0.004", nk::kHullDampingOnset},
			{"0.4", nk::kHullFrictionMu}, {"120.0", nk::kHullFrictionRateMax}, {"0.001", 0.001}, {"4.0", 4.0},
			{"2.0", nk::kGroundEffectFade},
			{"180.0", 180.0}, {"1e-11", 1e-11}, {"0.5", 0.5}, {"10.0", 10.0},
			{"100.0", 100.0}, {"3600.0", 3600.0},
			{"101325.0", nk::kWeatherSeaPressure}, {"288.15", nk::kWeatherSeaTemperature},
			{"1.225", nk::kWeatherSeaDensity}, {"9.80665", nk::kWeatherGravity},
			{"0.0065", nk::kWeatherLapse}, {"287.05287", nk::kWeatherDryGas},
			{"6356766.0", nk::kWeatherEarthRadius}, {"6.283185307179586476925286766559", nk::kSpatialWeatherTau},
			{"3.1415926535897932384626433832795", nk::kSpatialThermalPi},
			// Additional spellings used by the broader prepared component laws.
			{"0.0", 0.0}, {"0.00001", 0.00001}, {"0.005", 0.005}, {"0.03794", 0.03794},
			{"0.05", 0.05}, {"0.08", 0.08}, {"0.15", 0.15}, {"0.2", 0.2},
			{"0.236926885056189", 0.236926885056189}, {"0.2369268850561891", 0.2369268850561891}, {"0.3", 0.3}, {"0.478628670499366", 0.478628670499366},
			{"0.4786286704993665", 0.4786286704993665}, {"0.525", 0.525}, {"0.5282817877171742", 0.5282817877171742}, {"0.538469310105683", 0.538469310105683},
			{"0.5384693101056831", 0.5384693101056831}, {"0.5688888888888889", 0.5688888888888889}, {"0.568888888888889", 0.568888888888889}, {"0.6847314563772704", 0.6847314563772704},
			{"0.7", 0.7}, {"0.7071", 0.7071}, {"0.75", 0.75}, {"0.849", 0.849},
			{"0.85", 0.85}, {"0.906179845938664", 0.906179845938664}, {"0.9061798459386640", 0.9061798459386640}, {"0.95", 0.95},
			{"0.975", 0.975}, {"0.9926", 0.9926}, {"1.0", 1.0}, {"1.0e-10", 1.0e-10},
			{"1.0e-12", 1.0e-12}, {"1.0e-14", 1.0e-14}, {"1.0e-24", 1.0e-24}, {"1.0e-8", 1.0e-8},
			{"1.0e12", 1.0e12}, {"1.0e6", 1.0e6}, {"1.25", 1.25}, {"1.4", 1.4},
			{"1.5", 1.5}, {"1000.0", 1000.0}, {"10000.0", 10000.0}, {"11000.0", 11000.0},
			{"12.0", 12.0}, {"1200.0", 1200.0}, {"125000000.0", 125000000.0}, {"15.0", 15.0},
			{"1500.0", 1500.0}, {"16.0", 16.0}, {"1e-10", 1e-10}, {"1e-12", 1e-12},
			{"1e-13", 1e-13}, {"1e-15", 1e-15}, {"1e-24", nk::kGd1eMinus24}, {"1e-8", 1e-8},
			{"1e6", 1e6}, {"2.1", 2.1}, {"20.0", 20.0}, {"200.0", 200.0},
			{"270.0", 270.0}, {"287.05", 287.05}, {"3.0", 3.0}, {"3.1415926535897932384626433833", 3.1415926535897932384626433833},
			{"30.0", 30.0}, {"360.0", 360.0}, {"3600000.0", 3600000.0}, {"4000.0", 4000.0},
			{"5.0", 5.0}, {"50.0", 50.0}, {"500.0", 500.0}, {"6.0", 6.0},
			{"6.2831853071795864769252867666", 6.2831853071795864769252867666}, {"64.0", 64.0}, {"7.0", 7.0}, {"720.0", 720.0},
			{"8.0", 8.0}, {"80.0", 80.0}, {"86400.0", 86400.0}, {"90.0", 90.0},
			{"100000.0", 100000.0},
			{"1e-30", nk::kGd1eMinus30}, {"1.0e-30", 1.0e-30},
			// NK-6q: scenery_collision.gd _state_is_valid.
			{"1.0e-9", 1.0e-9},
			// NK-15: physics/ground_vehicle/airfield_track.gd and physics/rc_track_crossing.gd.
			{"5.960464477539063e-8", nk::kCrossingFractionTolerance}, {"9.094947017729282e-13", nk::kCrossingLeafWidth},
			{"1.0e-12", nk::kCrossingRounding}, {"1.0e-6", nk::kCrossingPoseResolution},
			{"0.85", 0.85}, {"3.5", 3.5}, {"1e-12", 1e-12}, {"12.0", 12.0}, {"6.0", 6.0}, {"4.0", 4.0},
			// NK-7a: audio/soundscape_model.gd, wildlife.gd and powertrain_audio.gd (nk_soundscape.hpp).
			{"300.0", 300.0}, {"380.0", 380.0}, {"0.65", 0.65}, {"293.15", 293.15}, {"273.16", 273.16},
			{"101325.0", 101325.0}, {"16000.0", 16000.0}, {"6.8346", 6.8346}, {"1.261", 1.261}, {"4.6151", 4.6151},
			{"100.0", 100.0}, {"180.0", 180.0}, {"330.0", 330.0}, {"120000.0", 120000.0}, {"24.0", 24.0},
			{"4.04e4", 4.04e4}, {"0.02", 0.02}, {"0.391", 0.391}, {"9.0", 9.0}, {"280.0", 280.0}, {"4.170", 4.170},
			{"8.686", 8.686}, {"1.84e-11", 1.84e-11}, {"2.5", 2.5}, {"0.01275", 0.01275}, {"2239.1", 2239.1},
			{"0.1068", 0.1068}, {"3352.0", 3352.0}, {"1e-300", 1e-300}, {"1e-12", 1e-12}, {"0.16", 0.16},
			{"0.38", 0.38}, {"0.35", 0.35}, {"0.07", 0.07}, {"0.32", 0.32}, {"0.55", 0.55}, {"0.45", 0.45},
			{"6000.0", 6000.0}, {"0.12", 0.12}, {"3.5", 3.5}, {"0.18", 0.18}, {"55.0", 55.0}, {"0.20", 0.20},
			{"18.0", 18.0}, {"1.1", 1.1}, {"0.10", 0.10}, {"1.7", 1.7}, {"0.008", 0.008}, {"0.23", 0.23},
			{"14.0", 14.0}, {"45.0", 45.0}, {"1200.0", 1200.0}, {"35.0", 35.0}, {"12000.0", 12000.0}, {"1.4", 1.4},
			{"0.4", 0.4}, {"82320.0", 82320.0}, {"1.40", 1.40}, {"0.98", 0.98}, {"2.28", 2.28}, {"1.2", 1.2},
			{"0.46", 0.46}, {"1e-6", 1e-6}, {"4.0", 4.0}, {"60.0", 60.0}, {"120.0", 120.0}, {"10.0", 10.0},
			{"2.0", 2.0}, {"0.6", 0.6}, {"22.0", 22.0}, {"25.0", 25.0}, {"1500.0", 1500.0}, {"0.0", 0.0},
			// NK-7b: audio/soundscape.gd update_sound (nk_soundscape_core.hpp); -12.0 there is 0.5 * SCREEN_SHELF_DB.
			{"-24.0", -24.0}, {"-7.0", -7.0}, {"0.0001", 0.0001}, {"0.04", 0.04}, {"0.09", 0.09}, {"0.11", 0.11},
			{"0.21", 0.21}, {"0.22", 0.22}, {"0.26", 0.26}, {"0.30", 0.30}, {"0.31", 0.31}, {"0.78", 0.78},
			{"150.0", 150.0}, {"2.2", 2.2}, {"273.15", 273.15}, {"343.0", 343.0}, {"5.5", 5.5}, {"6500.0", 6500.0},
			// NK-7c: audio/powertrain_audio.gd update_sound and band_weights.
			{"0.055", 0.055}, {"1.3", 1.3}, {"450.0", 450.0}, {"18000.0", 18000.0}, {"0.24", 0.24}, {"0.76", 0.76},
			{"0.28", 0.28}, {"0.42", 0.42}, {"1.25", 1.25}, {"0.40", 0.40}, {"0.015", 0.015}, {"0.985", 0.985},
			{"2.6", 2.6}, {"0.7", 0.7}, {"0.035", 0.035}, {"0.00001", 0.00001}, {"0.173", 0.173}, {"2.5", 2.5},
			// NK-7d: audio/ground_audio.gd and ground_audio_motion.gd.
			{"0.035", 0.035}, {"0.018", 0.018}, {"0.14", 0.14}, {"0.65", 0.65}, {"0.42", 0.42}, {"0.9", 0.9},
			{"0.94", 0.94}, {"1.12", 1.12}, {"1.18", 1.18}, {"0.85", 0.85}, {"0.025", 0.025}, {"1.35", 1.35},
			{"0.86", 0.86}, {"0.34", 0.34}, {"0.18", 0.18}, {"0.0001", 0.0001}, {"1e-6", 1e-6},
			{"10000.0", 10000.0},
			// NK-7e: audio/mechanical_audio.gd and mechanical_motion.gd.
			{"60.0", 60.0}, {"39.0", 39.0}, {"0.085", 0.085}, {"0.16", 0.16}, {"0.48", 0.48}, {"0.78", 0.78},
			{"0.82", 0.82}, {"0.36", 0.36}, {"0.75", 0.75}, {"0.25", 0.25}, {"0.98", 0.98}, {"0.04", 0.04},
			{"997.0", 997.0}, {"1000.0", 1000.0}, {"0.999", 0.999}, {"0.000001", 0.000001}, {"240.0", 240.0},
			{"0.0002", 0.0002}, {"0.08", 0.08}, {"0.55", 0.55}, {"1.5", 1.5}, {"0.7", 0.7},
			// NK-6a: simulation.gd EVENT_TIME_SLACK_S and event_step.gd VALUE_TOL.
			{"1e-9", nk::kTickEventTimeSlack}, {"1e-7", nk::kEventValueTol},
			// NK-6c: electric_contact_step.gd FLOAT64_EPSILON.
			{"2.220446049250313e-16", nk::kFloat64Epsilon},
			// NK-6e: glow/flight.gd valid()'s mixture bound.
			{"2.8", 2.8},
			{"9223372036854775808.0", 9223372036854775808.0},
		};
		for (const auto &entry : table) {
			out[entry.spelling] = entry.value;
		}
		return out;
	}

	double bench_wheels(const PackedFloat64Array &s, double steer, const PackedFloat64Array &anchors,
			const PackedFloat64Array &speeds, double brake, int iterations) const {
		if (!ground_ready_ || !read_state(s) || iterations < 1) {
			return nk::kNan;
		}
		std::vector<nk::R> loads, rates;
		double sink = 0.0;
		const auto start = std::chrono::steady_clock::now();
		for (int i = 0; i < iterations; ++i) {
			nk::R state[kStateSize];
			load(s, state);
			nk::wheels_evaluate(state, ground_, steer, anchors.ptr(), static_cast<int>(anchors.size()), speeds.ptr(),
				static_cast<int>(speeds.size()), brake, loads, rates);
			sink += loads.empty() ? 0.0 : loads[0].v;
		}
		const auto end = std::chrono::steady_clock::now();
		volatile double keep = sink;
		(void)keep;
		return std::chrono::duration<double, std::nano>(end - start).count() / iterations;
	}

	Dictionary prepare_stage(const Dictionary &config) {
		if (rejection_diagnostics_enabled_) {
			clear_stage_rejection();
			clear_diagnostic_context();
		}
		heli_stage_ready_ = false;
		liquid_terminal_ready_ = false; // NK-6h: each installation prepares its own terminal bounds
		prop_strike_ready_ = false; // NK-6k: and its own propeller disc
		hull_guard_ready_ = false; // NK-6l: and its own guard crash depth
		glow_terminal_ready_ = false;
		pre_model_ = nk::PreStepModel(); // a new stage needs its own pre-step preparation
		Decoder dec;
		nk::StageModel candidate;
		const bool ok = decode_stage(dec, config, candidate);
		stage_ready_ = ok;
		tick_ = nk::TickContext();
		posed_ground_seeded_ = false;
		tick_current_ = nk::StageResult();
		tick_stage_result_ = nk::StageResult();
		stage_result_ = nk::StageResult();
		glow_firing_result_ = nk::StageResult();
		stage_scratch_ = nk::StageScratch();
		if (ok) {
			stage_ = std::move(candidate);
			const nk::StageLayout &layout = stage_.layout;
			continuous_scratch_.resize(static_cast<size_t>(layout.wheel_index) + layout.wheel_count + (stage_.liquid.ready ? 2 : 0));
			tick_.ground_anchors.resize(static_cast<size_t>(layout.anchor_count) * 3);
			tick_.wheel_speeds.resize(static_cast<size_t>(layout.wheel_count));
			tick_.preview_values.reserve(continuous_scratch_.size());
		} else {
			continuous_scratch_.clear();
		}
		Dictionary out;
		out["ok"] = ok;
		out["error"] = String(dec.error.c_str());
		out["law"] = "flight_session._wheel_evaluate/legacy-prop/soft-hull/gp02-wheels";
		return out;
	}

	// FlightSession.set_carried_load: [force NED, arm body], or empty for none. prepare_stage clears it.
	bool set_carried_load(const PackedFloat64Array &values) {
		if (!stage_ready_ || (!values.is_empty() && values.size() != 6)) return false;
		for (int64_t i = 0; i < values.size(); ++i) {
			if (!std::isfinite(values[i])) return false;
		}
		tick_.carried = !values.is_empty();
		for (int i = 0; tick_.carried && i < 3; ++i) {
			tick_.carried_force[i] = values[i];
			tick_.carried_arm[i] = values[3 + i];
		}
		return true;
	}

	// Once per tick, from the wrapped pre_tick: the aux the kernel installs, the inputs, the session's own
	// _deflections(aux) [elevator, aileron_right, aileron_left, rudder] and sim.time().
	bool set_tick_context(const PackedFloat64Array &aux, const PackedFloat64Array &inputs,
			const PackedFloat64Array &deflections, double time_now) {
		if (rejection_diagnostics_enabled_) {
			clear_stage_rejection();
			clear_diagnostic_context();
		}
		++context_calls_;
		tick_tag_ = -1;
		tick_.ready = false;
		tick_.power_ready = false;
		tick_.capture_preview = false;
		if (!stage_ready_ || aux.size() != stage_.layout.aux_size || !read_deflections(deflections, tick_.deflections)) {
			return false;
		}
		if (stage_.propulsion_absent && (inputs.size() != stage_.layout.input_count ||
				inputs[3] != 0.0 || aux[stage_.layout.rpm] != 0.0)) return false;
		tick_.aux.assign(aux.ptr(), aux.ptr() + aux.size());
		const int brake = stage_.layout.brake_input;
		tick_.brake = brake >= 0 && brake < inputs.size() ? inputs[brake] : 0.0;
		if (stage_.retraction.enabled) {
			const int index = stage_.layout.gear_aux;
			if (inputs.size() != stage_.layout.input_count || !nk::retractable_valid_fraction(tick_.aux[index]) ||
					(tick_.aux[index + 1] != 0.0 && tick_.aux[index + 1] != 1.0)) return false;
			// NK-13: the posed context differs from the prepared ground only in its gear, so the surface table and lake
			// are copied once per prepared stage and the gear on every tick, as before (a refused pose leaves the
			// prepared gear, as the whole copy did).
			if (!posed_ground_seeded_) {
				tick_.posed_ground = stage_.ground;
				posed_ground_seeded_ = true;
			}
			if (!nk::retractable_pose(stage_.ground.gear, stage_.retraction, tick_.aux[index], tick_.posed_ground.gear)) {
				tick_.posed_ground.gear = stage_.ground.gear;
				return false;
			}
		}
		tick_.time_now = time_now;
		tick_.ready = true;
		if (rejection_diagnostics_enabled_) {
			diagnostic_context_inputs_ = inputs;
			diagnostic_context_deflections_ = deflections;
			diagnostic_context_ready_ = true;
		}
		return true;
	}
	bool set_preview_context(const PackedFloat64Array &body, const PackedFloat64Array &continuous, bool capture) {
		if (rejection_diagnostics_enabled_) clear_stage_rejection();
		tick_.capture_preview = false;
		if (!stage_ready_ || !tick_.ready) return false;
		if (!capture) {
			tick_.preview_values.clear();
			return true; // initial setup can have no committed body yet
		}
		if (!read_state(body) || continuous.size() != static_cast<int64_t>(continuous_scratch_.size())) return false;
		for (int i = 0; i < kStateSize; ++i) tick_.preview_body[i] = body[i];
		if (continuous.is_empty()) tick_.preview_values.clear();
		else tick_.preview_values.assign(continuous.ptr(), continuous.ptr() + continuous.size());
		tick_.capture_preview = capture;
		return true;
	}
	bool set_glow_context(double throttle, bool engine_running, bool injected_cut) {
		if (rejection_diagnostics_enabled_) clear_stage_rejection();
		tick_.power_ready = false;
		if (!stage_ready_ || !tick_.ready || !stage_.glow.ready) return false;
		tick_.throttle = throttle;
		tick_.power_enabled = engine_running;
		tick_.injected_cut = injected_cut;
		tick_.power_ready = true;
		return true;
	}
	bool set_power_context(double throttle, bool enabled) {
		if (rejection_diagnostics_enabled_) clear_stage_rejection();
		tick_.power_ready = false;
		if (!stage_ready_ || !tick_.ready || (!stage_.electric && !stage_.liquid.ready && !stage_.prescribed.ready())) return false;
		tick_.throttle = throttle;
		tick_.power_enabled = enabled;
		tick_.power_ready = true;
		return true;
	}

	// NK-11 step 5: FlightSession.native_flight_tick_plan for the installed fixed-wing stage; {} (or any malformed
	// field) clears it. The configuration guard covers every input of the plan.
	bool prepare_flight_tick(const Dictionary &plan) {
		flight_tick_ = FlightTickBase();
		tick_tag_ = -1;
		if (plan.is_empty() || plan.size() != 5) return false;
		const Variant family = plan.get("family", Variant()), turbine = plan.get("turbine", Variant()),
			capture = plan.get("capture_base", Variant()), rotor = plan.get("rotor_index", Variant()),
			stopped = plan.get("stopped_rpm", Variant());
		if (family.get_type() != Variant::INT || int64_t(family) < 0 || int64_t(family) > 4 ||
				turbine.get_type() != Variant::BOOL || capture.get_type() != Variant::BOOL ||
				rotor.get_type() != Variant::INT || stopped.get_type() != Variant::FLOAT || !std::isfinite(double(stopped))) {
			return false;
		}
		flight_tick_.family = static_cast<int>(int64_t(family));
		flight_tick_.turbine = bool(turbine);
		flight_tick_.capture_base = bool(capture);
		flight_tick_.rotor_index = int64_t(rotor);
		flight_tick_.stopped_rpm = double(stopped);
		flight_tick_.ready = true;
		return true;
	}

	// NK-11 step 5: the whole fixed-wing tick context in one call from FlightSession._kernel_pre_step, as the family
	// adapters' setters install it (native/*_stage_adapter.gd set_context): `aux`, `body` and `continuous` are the
	// arrays integrate_tick then receives (sim.aux after the pre-step, sim.state, sim.continuous), `time_now` is
	// sim.time() and `tag` is sim.tick + 1. Flags: 1 engine_running, 2 failure_power_cut_active(). The preview capture
	// is _should_capture_substep_context's: with these arrays its time and identity checks hold, the configuration
	// decides its base and the per-tick rest is the power state and the rotor rpm. false leaves the context to the
	// family setters (the caller's fallback), which install it again from the start.
	bool set_flight_tick(int64_t tag, const PackedFloat64Array &aux, const PackedFloat64Array &inputs,
			const PackedFloat64Array &deflections, const PackedFloat64Array &body, const PackedFloat64Array &continuous,
			double time_now, double throttle, int64_t flags) {
		if (!flight_tick_.ready || tag < 1 || !set_tick_context(aux, inputs, deflections, time_now)) {
			++flight_tick_refusals_;
			return false;
		}
		const bool running = (flags & 1) != 0, cut = (flags & 2) != 0;
		const bool enabled = running && !cut; // FlightSession.propulsion_power_enabled()
		bool accepted = true;
		switch (flight_tick_.family) {
			case 1: accepted = set_power_context(throttle, enabled); break;
			case 3: accepted = set_glow_context(throttle, running, cut); break;
			case 2:
			case 4: {
				const bool prescribed = flight_tick_.family == 4;
				accepted = set_power_context(throttle, prescribed && flight_tick_.turbine ? running : enabled);
				const int64_t r = flight_tick_.rotor_index;
				const bool capture = accepted && body.size() == kStateSize && flight_tick_.capture_base &&
					(!prescribed || !enabled) && r >= 0 && r < continuous.size() && std::isfinite(continuous[r]) &&
					continuous[r] > flight_tick_.stopped_rpm;
				accepted = accepted && set_preview_context(body, continuous, capture);
				break;
			}
			default: break;
		}
		if (!accepted) {
			tick_.ready = false;
			++flight_tick_refusals_;
			return false;
		}
		tick_tag_ = tag;
		clear_flags_ = flags;
		++flight_tick_answers_;
		return true;
	}

	Dictionary flight_tick_stats() const {
		Dictionary out;
		out["bound"] = flight_tick_.ready;
		out["answers"] = flight_tick_answers_;
		out["refusals"] = flight_tick_refusals_;
		out["stale"] = flight_tick_stale_;
		return out;
	}

	// NK-11 step 6: the installed session's clear-contact plan (FlightSession.native_clear_plan): what the configuration
	// fixes of _clear_contact_step's arguments. The configuration guard covers the aircraft (crash hull, gear, propeller),
	// the hull contact, the lake and the installed post-tick callbacks; the session checks its propeller disc and lake
	// bank bounds per tick (NativeStage.clear_world_bits). {} or any malformed field clears it.
	bool prepare_clear_plan(godot::Object *session, const Dictionary &plan) {
		if (!clear_plan_) clear_plan_ = std::make_unique<ClearPlan>();
		ClearPlan &p = *clear_plan_;
		p.ready = false;
		p.session_id = 0;
		clear_flags_ = 0;
		if (session == nullptr || plan.size() != 13) return false;
		auto boolean = [&](const char *key, bool &out) {
			const Variant v = plan.get(key, Variant());
			if (v.get_type() != Variant::BOOL) return false;
			out = bool(v);
			return true;
		};
		auto integer = [&](const char *key, int64_t &out) {
			const Variant v = plan.get(key, Variant());
			if (v.get_type() != Variant::INT) return false;
			out = int64_t(v);
			return true;
		};
		auto number = [&](const char *key, double &out, bool finite) {
			const Variant v = plan.get(key, Variant());
			if (v.get_type() != Variant::FLOAT || (finite && !std::isfinite(double(v)))) return false;
			out = double(v);
			return true;
		};
		auto packed = [&](const char *key, PackedFloat64Array &out) {
			const Variant v = plan.get(key, Variant());
			if (v.get_type() != Variant::PACKED_FLOAT64_ARRAY) return false;
			out = PackedFloat64Array(v).duplicate();
			return true;
		};
		if (!integer("mass_mode", p.mass_mode) || (p.mass_mode != 0 && p.mass_mode != 2 && p.mass_mode != 4) ||
				!integer("store_index", p.store_index) || !boolean("lake", p.lake) || !boolean("lake_valid", p.lake_valid) ||
				!number("lake_threshold", p.lake_threshold, false) || !packed("lake_bank", p.lake_bank) ||
				!boolean("hull", p.hull) || !number("hull_reach", p.hull_reach, false) || !packed("crash_hull", p.crash_hull) ||
				!boolean("retractable", p.retractable) || !integer("gear_aux_index", p.gear_aux) ||
				!number("reach", p.reach, true) || !number("reach_up", p.reach_up, true) || (p.retractable && p.gear_aux < 0)) {
			return false;
		}
		p.session_id = session->get_instance_id();
		p.ready = true;
		return true;
	}

	// NK-11 step 6: _clear_contact_step's proof for this tick's post-tick filter, from the plan and this tick's session
	// bits (set_flight_tick flags 4 enabled, 8 a collision world, 16 a valid world): 1 or 2 (clear, quiet hull terminal)
	// with `mode` the reference's mode bits, or -reason (ClearReason) when the reference callback must run.
	int64_t clear_marker_eval(const godot::Callable &plain, const godot::Callable &joint, const PackedFloat64Array &previous,
			const PackedFloat64Array &candidate, const PackedFloat64Array &values, const PackedFloat64Array &next_values,
			const PackedFloat64Array &aux, int64_t tick, int64_t &mode, godot::Object *&session) {
		mode = 0;
		session = nullptr;
		if (!clear_plan_ || !clear_plan_->ready) return -kClearUnbound;
		const ClearPlan &p = *clear_plan_;
		if (tick_tag_ != tick + 1) return -kClearStale;
		if ((clear_flags_ & 4) == 0) return -kClearDisabled;
		session = godot::ObjectDB::get_instance(p.session_id);
		if (session == nullptr) return -kClearUnbound;
		const bool sampled = joint.is_valid();
		if (sampled ? joint != godot::Callable(session, p.mass) : plain != godot::Callable(session, p.plain)) {
			return -kClearForeign;
		}
		// _contact_probe_reach: the posed gear of this tick's aux (current_landing_gear reads sim.aux, the pre-step's).
		double reach = p.reach;
		if (p.retractable) {
			const int64_t g = p.gear_aux;
			if (g + 1 >= aux.size() || (aux[g + 1] != 0.0 && aux[g + 1] != 1.0) || (aux[g] != 1.0 && aux[g] != 0.0)) {
				return -kClearGear;
			}
			if (aux[g] == 0.0) reach = p.reach_up;
		}
		mode = sampled ? 1 : 0;
		if ((clear_flags_ & 8) != 0) mode |= 8;
		if (p.lake) mode |= 16;
		if (sampled) {
			mode |= p.mass_mode;
			if ((clear_flags_ & 16) != 0) mode |= 32;
			if (p.lake && p.lake_valid) mode |= 64;
			if (p.hull) mode |= 128;
		}
		return contact_clear_reason(previous, candidate, p.crash_hull, reach, p.lake_threshold, p.lake_bank, values,
			next_values, mode, p.store_index, sampled && p.hull ? p.hull_reach : nk::kNan);
	}

	// The tick's marker: the answer (1, 2) after leaving it to the session (_native_clear_marker = 4 * tick + marker,
	// applied by _on_sim_stepped or _on_sim_faulted), or 0 when the reference callback runs.
	int64_t tick_clear_marker(const godot::Callable &plain, const godot::Callable &joint, const PackedFloat64Array &previous,
			const PackedFloat64Array &candidate, const PackedFloat64Array &values, const PackedFloat64Array &aux,
			int64_t tick, int size) {
		const PackedFloat64Array empty;
		const bool sampled = joint.is_valid();
		const PackedFloat64Array next_values = sampled ? tick_slice(tick_next_, kStateSize, size) : empty;
		int64_t mode = 0;
		godot::Object *session = nullptr;
		const int64_t answer = clear_marker_eval(plain, joint, previous, candidate, sampled ? values : empty, next_values,
			aux, tick, mode, session);
		if (answer <= 0) {
			++clear_counts_[static_cast<size_t>(-answer)];
			return 0;
		}
		++clear_counts_[answer == 2 ? kClearQuiet : kClearAnswer];
		session->set(clear_plan_->marker, (tick + 1) * 4 + answer);
		return answer;
	}

	// NK-11 step 6 test probe: [mode, answer or -reason] of this tick's proof for the given endpoints, without a marker.
	godot::PackedInt64Array clear_marker_probe(godot::Object *model, const PackedFloat64Array &previous,
			const PackedFloat64Array &candidate, const PackedFloat64Array &values, const PackedFloat64Array &next_values,
			const PackedFloat64Array &aux, int64_t tick) {
		godot::PackedInt64Array out;
		if (model == nullptr) return out;
		static const godot::StringName k_post_tick("post_tick"), k_post_tick_joint("post_tick_joint");
		int64_t mode = 0;
		godot::Object *session = nullptr;
		const int64_t answer = clear_marker_eval(model->get(k_post_tick), model->get(k_post_tick_joint), previous, candidate,
			values, next_values, aux, tick, mode, session);
		out.push_back(mode);
		out.push_back(answer);
		return out;
	}

	Dictionary clear_marker_stats() const {
		Dictionary out;
		out["bound"] = clear_plan_ && clear_plan_->ready;
		for (size_t i = 0; i < kClearReasonCount; ++i) out[kClearReasonNames[i]] = clear_counts_[i];
		out["reference_calls"] = clear_reference_calls_;
		return out;
	}

	PackedFloat64Array body_loads(const PackedFloat64Array &body, double t) {
		if (rejection_diagnostics_enabled_) clear_stage_rejection();
		++stage_calls_;
		const auto start = stage_timing_ ? std::chrono::steady_clock::now() : std::chrono::steady_clock::time_point();
		PackedFloat64Array out;
		if (stage_ready_ && tick_.ready && read_state(body) && stage_.layout.wheel_index == 0 && stage_.layout.wheel_count == 0) {
			nk::R state[kStateSize], empty[1];
			load(body, state);
			nk::stage_evaluate(state, empty, 0, t, stage_, tick_, stage_result_, stage_scratch_);
			if (stage_result_.shaped) out = pack(stage_result_.loads.data(), 6);
		}
		if (stage_timing_) stage_ns_ += std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - start).count();
		return out;
	}

	PackedFloat64Array body_rotor(const PackedFloat64Array &aux) const {
		if (!stage_ready_ || stage_.layout.rpm < 0 || stage_.layout.rpm >= aux.size()) return PackedFloat64Array();
		if (stage_.propulsion_absent) {
			const nk::R zero[3] = {};
			return pack(zero, 3);
		}
		const nk::R rpm = aux[stage_.layout.rpm];
		const auto rotor = stage_.prescribed.is_turbine() ? nk::liquid_turbine_rotor_momentum(rpm, stage_.prescribed.turbine) :
			nk::prop_rotor_momentum(stage_.prop, rpm);
		return pack(rotor.data(), 3);
	}

	Dictionary stage(const PackedFloat64Array &body, const PackedFloat64Array &continuous, double t) {
		if (rejection_diagnostics_enabled_) clear_stage_rejection();
		++stage_calls_;
		const auto start = stage_timing_ ? std::chrono::steady_clock::now() : std::chrono::steady_clock::time_point();
		Dictionary out;
		if (heli_stage_ready_) out = helicopter_.heli_stage(body, continuous, t);
		else if (stage_ready_ && read_state(body) && continuous.size() == static_cast<int64_t>(continuous_scratch_.size())) {
			nk::R state[kStateSize];
			load(body, state);
			for (int64_t i = 0; i < continuous.size(); ++i) {
				continuous_scratch_[static_cast<size_t>(i)] = continuous[i];
			}
			nk::stage_evaluate(state, continuous_scratch_.data(), static_cast<int>(continuous.size()), t,
				stage_, tick_, stage_result_, stage_scratch_, rejection_diagnostics_enabled_ ? &rejection_ : nullptr);
			if (stage_result_.shaped) {
				out = stage_dictionary(stage_result_, body);
			} else if (rejection_diagnostics_enabled_ && rejection_.code == nk::GlowRejectionCode::StoppedReverseDrive &&
					rejection_trial_is_valid(body, continuous, t)) {
				capture_stage_rejection(body, continuous, t);
			}
		}
		if (stage_timing_) {
			stage_ns_ += std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - start).count();
		}
		return out;
	}

	// The joint-stage dictionary of a shaped result, as `stage` returns it (NK-6a builds it only where a callback reads it).
	Dictionary stage_dictionary(const nk::StageResult &result, const PackedFloat64Array &body) const {
		Dictionary out;
		{
			{
				// GDScript's {loads = ...} literal keys are StringNames; keep the reference's exact dictionary bytes.
				static const godot::StringName kLoads("loads"), kDerivative("derivative"), kRotor("rotor_momentum");
				// NK-5c: build every result key once, not on each RK stage.
				static const godot::StringName k_body_derivative("body_derivative");
				static const godot::StringName k_v_air("v_air");
				static const godot::StringName k_V("V");
				static const godot::StringName k_alpha("alpha");
				static const godot::StringName k_beta("beta");
				static const godot::StringName k_qbar("qbar");
				static const godot::StringName k_spatial_air_law("spatial_air_law");
				static const godot::StringName k_spatial_aero_law("spatial_aero_law");
				static const godot::StringName k_spatial_state("spatial_state");
				static const godot::StringName k_spatial_time_s("spatial_time_s");
				static const godot::StringName k_spatial_rho("spatial_rho");
				static const godot::StringName k_aero_station_delta_body("aero_station_delta_body");
				static const godot::StringName k_spatial_sampler("spatial_sampler");
				static const godot::StringName k_ambient_delta_body_at("ambient_delta_body_at");
				static const godot::StringName k_propulsion_air_body("propulsion_air_body");
				static const godot::StringName k_wake_source_delta_body("wake_source_delta_body");
				static const godot::StringName k_air("air");
				static const godot::StringName k_pre_reaction_loads("pre_reaction_loads");
				static const godot::StringName k_wheel_derivative("wheel_derivative");
				static const godot::StringName k_source_off_rpm_rate("source_off_rpm_rate");
				static const godot::StringName k_stage_context("stage_context");
				out[kLoads] = pack(result.loads.data(), 6);
				out[kDerivative] = pack(result.derivative);
				out[kRotor] = pack(result.rotor.data(), 3);
				if (result.has_body_derivative) out[k_body_derivative] = pack(result.body_derivative.data(), 13);
				if (result.has_preview) {
					Dictionary air;
					const nk::Air &a = result.preview_air;
					air[k_v_air] = pack(a.v, 3);
					air[k_V] = a.V.v;
					air[k_alpha] = a.alpha.v;
					air[k_beta] = a.beta.v;
					air[k_qbar] = a.qbar.v;
					if (result.preview_spatial) {
						godot::Ref<OpenRCNativePointSampler> sampler;
						sampler.instantiate();
						sampler->prepare(stage_.spatial_identity, result.preview_point);
						air[k_spatial_air_law] = "m5-w05c-r2-point-air-v1";
						air[k_spatial_aero_law] = "matched-unwashed-full-angle-section-delta-v1";
						air[k_spatial_state] = body;
						air[k_spatial_time_s] = result.preview_time.v;
						air[k_spatial_rho] = result.preview_rho.v;
						air[k_aero_station_delta_body] = pack(result.preview_flow.aero_deltas.data(), 24);
						air[k_spatial_sampler] = sampler;
						air[k_ambient_delta_body_at] = godot::Callable(sampler.ptr(), "delta_at");
						air[k_propulsion_air_body] = pack(result.preview_flow.propulsion_air.data(), 3);
						air[k_wake_source_delta_body] = pack(result.preview_flow.wake_source_delta.data(), 3);
					}
					Dictionary context;
					context[k_air] = air;
					context[k_pre_reaction_loads] = pack(result.pre_reaction.data(), 6);
					context[k_wheel_derivative] = pack(result.preview_wheel_rates);
					// NK-5b: same key, order and value as LiquidFlight.evaluate; only a finite rate is published.
					if (result.has_preview_source_off) {
						context[k_source_off_rpm_rate] = result.preview_source_off_rpm_rate.v;
					}
					out[k_stage_context] = context;
				}
			}
		}
		return out;
	}

	// NK-6a: one counted fixed-wing stage evaluation from left-first scalars, with `stage`'s counters, timing and
	// rejection diagnostics. The caller has checked that the stage is prepared for this continuous size.
	void tick_stage(const nk::R *s, int size, double t, nk::StageResult &result) {
		NK_ALLOC_STAGE_SCOPE;
		if (rejection_diagnostics_enabled_) clear_stage_rejection();
		++stage_calls_;
		const auto start = stage_timing_ ? std::chrono::steady_clock::now() : std::chrono::steady_clock::time_point();
		nk::stage_evaluate(s, s + kStateSize, size - kStateSize, t, stage_, tick_, result, stage_scratch_,
			rejection_diagnostics_enabled_ ? &rejection_ : nullptr);
		if (!result.shaped && rejection_diagnostics_enabled_ && rejection_.code == nk::GlowRejectionCode::StoppedReverseDrive) {
			const PackedFloat64Array body = pack(s, kStateSize);
			const PackedFloat64Array values = pack(s + kStateSize, size - kStateSize);
			if (rejection_trial_is_valid(body, values, t)) capture_stage_rejection(body, values, t);
		}
		if (stage_timing_) {
			stage_ns_ += std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - start).count();
		}
	}

	// Simulation `_joint_stage_is_valid` for the dictionary `stage` would build from this result.
	static bool tick_joint_valid(const nk::StageResult &r, int extra) {
		if (!r.shaped) return false;
		if (r.has_body_derivative && !nk::tick_finite(r.body_derivative.data(), kStateSize)) return false;
		return nk::tick_finite(r.loads.data(), 6) && static_cast<int>(r.derivative.size()) == extra &&
			nk::tick_finite(r.derivative.data(), extra) && nk::tick_finite(r.rotor.data(), 3);
	}

	// Simulation `derive` for a valid joint stage: its body derivative or rigid_body.gd's with the stage's rotor
	// momentum, then its continuous derivative.
	bool tick_derive(const nk::R *s, const nk::StageResult &joint, nk::R *out, const char *&error) const {
		if (joint.has_body_derivative) {
			for (int i = 0; i < kStateSize; ++i) out[i] = joint.body_derivative[static_cast<size_t>(i)];
		} else {
			nk::tick_rb_derivative(s, tick_mass_, tick_inertia_, tick_inertia_inv_, joint.loads.data(), tick_gravity_,
				joint.rotor.data(), out);
		}
		if (!nk::tick_finite(out, kStateSize)) {
			error = "RK stage derivative is nonfinite or malformed";
			return false;
		}
		for (size_t i = 0; i < joint.derivative.size(); ++i) out[kStateSize + i] = joint.derivative[i];
		return true;
	}

	static PackedFloat64Array tick_slice(const std::vector<nk::R> &values, int from, int to) {
		return pack(values.data() + from, to - from);
	}

	static bool tick_packed_finite(const Variant &value, int64_t expected) {
		if (value.get_type() != Variant::PACKED_FLOAT64_ARRAY) return false;
		const PackedFloat64Array values = value;
		if (expected >= 0 && values.size() != expected) return false;
		const double *data = values.ptr();
		for (int64_t i = 0; i < values.size(); ++i) {
			if (!std::isfinite(data[i])) return false;
		}
		return true;
	}

	static bool tick_state_valid(const Variant &value) {
		if (!tick_packed_finite(value, kStateSize)) return false;
		const PackedFloat64Array values = value;
		nk::R s[kStateSize];
		load(values, s);
		return nk::tick_body_valid(s);
	}

	// NK-6d: the glow plan's recording events, checked as ResourceStep.advance checks its definitions; only the stock
	// surfaces (rotor stop, main tank unusable, feed line empty) are admitted, so a pickup event keeps the reference.
	static bool decode_glow_plan(const Dictionary &plan, std::vector<nk::ResourceEvent> &events,
			std::vector<godot::Callable> &transitions, nk::ResourceGlowLayout &layout) {
		static const godot::StringName k_events("events"), k_transitions("transitions"), k_unusable("unusable_fuel_kg"),
			k_id("id"), k_type("type"), k_surface("surface"), k_transition("transition"), k_sense("sense"),
			k_unit("surface_unit"), k_enabled("enabled"), k_priority("priority"), k_tolerance("surface_tolerance");
		const Variant events_value = plan.get(k_events, Variant());
		const Variant unusable = plan.get(k_unusable, Variant());
		if (events_value.get_type() != Variant::ARRAY || plan.get(k_transitions, Variant()).get_type() != Variant::ARRAY ||
				unusable.get_type() != Variant::FLOAT || !std::isfinite(double(unusable))) return false;
		layout.unusable_fuel_kg = double(unusable);
		const Array list = events_value;
		if (list.is_empty()) return false;
		for (int64_t i = 0; i < list.size(); ++i) {
			if (list[i].get_type() != Variant::DICTIONARY) return false;
			const Dictionary event = list[i];
			const Variant id = event.get(k_id, Variant());
			const Variant type = event.get(k_type, Variant());
			const Variant unit = event.get(k_unit, Variant());
			const Variant sense = event.get(k_sense, Variant());
			const Variant surface = event.get(k_surface, Variant());
			const Variant transition = event.get(k_transition, Variant());
			if (id.get_type() != Variant::STRING || String(id).strip_edges().is_empty() || type.get_type() != Variant::STRING ||
					String(type).strip_edges().is_empty() || unit.get_type() != Variant::STRING ||
					String(unit).strip_edges().is_empty() || surface.get_type() != Variant::CALLABLE ||
					transition.get_type() != Variant::CALLABLE || !godot::Callable(surface).is_valid() ||
					!godot::Callable(transition).is_valid()) return false;
			nk::ResourceEvent decoded;
			const String sense_name = sense.get_type() == Variant::STRING ? String(sense) : String();
			if (sense_name == String("falling")) decoded.sense = nk::ResourceSense::Falling;
			else if (sense_name == String("rising")) decoded.sense = nk::ResourceSense::Rising;
			else if (sense_name == String("either")) decoded.sense = nk::ResourceSense::Either;
			else return false;
			decoded.has_enabled = event.has(k_enabled);
			if (decoded.has_enabled && (event.get(k_enabled, Variant()).get_type() != Variant::CALLABLE ||
					!godot::Callable(event.get(k_enabled, Variant())).is_valid())) return false;
			const Variant priority = event.get(k_priority, int64_t(100));
			if (priority.get_type() != Variant::INT) return false;
			decoded.priority = static_cast<int>(int64_t(priority));
			if (event.has(k_tolerance)) {
				const Variant tolerance = event.get(k_tolerance, Variant());
				if ((tolerance.get_type() != Variant::FLOAT && tolerance.get_type() != Variant::INT) ||
						!std::isfinite(double(tolerance)) || double(tolerance) <= 0.0) return false;
				decoded.tolerance = double(tolerance);
			}
			const godot::CharString id_utf8 = String(id).utf8();
			decoded.id = std::string(id_utf8.get_data());
			for (const nk::ResourceEvent &other : events) if (other.id == decoded.id) return false;
			if (decoded.id == "rotor_stop" && !decoded.has_enabled) decoded.surface = nk::ResourceSurface::RotorStop;
			else if (decoded.id == "main_tank_unusable" && decoded.has_enabled) decoded.surface = nk::ResourceSurface::MainTankUnusable;
			else if (decoded.id == "feed_line_empty" && decoded.has_enabled) decoded.surface = nk::ResourceSurface::FeedLineEmpty;
			else return false; // a pickup or other event: its surface stays with the reference
			decoded.type = std::string(String(type).utf8().get_data());
			decoded.unit = std::string(String(unit).utf8().get_data());
			decoded.index = static_cast<int>(i);
			events.push_back(decoded);
			transitions.push_back(godot::Callable(transition));
		}
		return true;
	}

	// Simulation._unpack_policy_result for a policy's Dictionary: {} with `events` and `next` filled, or {fault}.
	Dictionary unpack_policy_result(const Dictionary &result, double t, double dt, Array &events, std::vector<nk::R> &next) {
		static const godot::StringName k_failure("failure"), k_state("state"), k_receipt("integration_receipt"),
			k_events("events"), k_type("type"), k_time("time_s");
		if (result.has(k_failure)) {
			const Variant failure = result.get(k_failure, Variant());
			if (result.size() == 1 && failure.get_type() == Variant::STRING && !String(failure).is_empty() &&
					String(failure).length() <= 256) return tick_fault(String("step rejected: ") + String(failure));
			return tick_fault("step rejected: malformed step-policy failure receipt");
		}
		if (result.get(k_state, Variant()).get_type() != Variant::PACKED_FLOAT64_ARRAY) {
			return tick_fault("step rejected: step policy returned no state");
		}
		if (result.has(k_receipt)) {
			return tick_fault("step rejected: integration receipt requires an opt-in endpoint owner and bounded finite payload");
		}
		// A missing `events` key reads as an empty Array, as the reference's get(..., []) does; NK-13 builds that Array
		// only then (a present null still faults).
		Variant raw = result.get(k_events, Variant());
		if (raw.get_type() == Variant::NIL && !result.has(k_events)) raw = Array();
		if (raw.get_type() != Variant::ARRAY) return tick_fault("step rejected: step policy returned malformed events");
		const nk::R earliest = nk::R(t) - nk::R(nk::kTickEventTimeSlack);
		const nk::R latest = nk::R(t) + nk::R(dt) + nk::R(nk::kTickEventTimeSlack);
		const Array items = raw;
		for (int64_t i = 0; i < items.size(); ++i) {
			const Variant item = items[i];
			if (item.get_type() != Variant::DICTIONARY) return tick_fault("step rejected: step policy returned malformed events");
			const Dictionary event = item;
			const Variant type = event.get(k_type, Variant());
			const Variant time = event.get(k_time, Variant());
			if (type.get_type() != Variant::STRING || String(type).is_empty() ||
					(time.get_type() != Variant::FLOAT && time.get_type() != Variant::INT) || !std::isfinite(double(time)) ||
					double(time) < earliest.v || double(time) > latest.v) {
				return tick_fault("step rejected: step policy returned malformed events");
			}
			events.append(event.duplicate(true));
		}
		const PackedFloat64Array state = result.get(k_state, Variant());
		next.resize(static_cast<size_t>(state.size()));
		for (int64_t i = 0; i < state.size(); ++i) next[static_cast<size_t>(i)] = state[i];
		return Dictionary();
	}

	// NK-6v: FlightSession._clear_contact_step's proof that a tick's contact step touches nothing, composed from the
	// checks the reference makes on its clear path: 1, or 2 when the hull terminal was answered quiet (as
	// _native_terminal_quiet answers it), when every one holds; 0 runs the reference step. mode bits: 1 a mass sampler
	// (post_tick_joint), 2 liquid stores at store_index, 4 glow stores (store_index = their expected size), 8 a scenery
	// world, 16 a lake, 32 the sampled scenery sweep's world is valid, 64 the sampled lake sweep's own inputs are valid,
	// 128 the hull terminal check applies at hull_reach.
	int64_t stage_contact_clear(const PackedFloat64Array &previous, const PackedFloat64Array &candidate,
			const PackedFloat64Array &hull, double extra_reach, double lake_threshold, const PackedFloat64Array &lake_bank,
			const PackedFloat64Array &previous_values, const PackedFloat64Array &candidate_values, int64_t mode,
			int64_t store_index, double hull_reach) {
		const int64_t answer = contact_clear_reason(previous, candidate, hull, extra_reach, lake_threshold, lake_bank,
			previous_values, candidate_values, mode, store_index, hull_reach);
		return answer > 0 ? answer : 0;
	}

	// stage_contact_clear's proof: 1 or 2, or -ClearReason naming the first check that failed (NK-11 step 6).
	int64_t contact_clear_reason(const PackedFloat64Array &previous, const PackedFloat64Array &candidate,
			const PackedFloat64Array &hull, double extra_reach, double lake_threshold, const PackedFloat64Array &lake_bank,
			const PackedFloat64Array &previous_values, const PackedFloat64Array &candidate_values, int64_t mode,
			int64_t store_index, double hull_reach) {
		const bool sampled = (mode & 1) != 0, liquid = (mode & 2) != 0, glow = (mode & 4) != 0;
		const bool world = (mode & 8) != 0, lake = (mode & 16) != 0;
		if (sampled) {
			// _contact_mass_sampler: both stores valid (NK-6t, NK-6e), or the reference builds or refuses the sampler.
			if (liquid) {
				if (stage_liquid_store_valid(previous_values, store_index) != 1 ||
						stage_liquid_store_valid(candidate_values, store_index) != 1) return -kClearStore;
			} else if (glow) {
				if (previous_values.size() != store_index || candidate_values.size() != previous_values.size() ||
						stage_glow_mass_check(previous_values, true) != 1 || stage_glow_mass_check(candidate_values, true) != 1) {
					return -kClearStore;
				}
			} else {
				return -kClearNoMass;
			}
		}
		if (world || lake) {
			// NK-5d proofs; a sampled sweep also refuses its own invalid inputs before trusting them.
			const int64_t reach = contact_reach(previous, candidate, hull, extra_reach, lake_threshold, lake_bank);
			if (world && (reach & 1) == 0) return -kClearScenery;
			if (lake && (reach & 2) == 0) return -kClearLake;
			if (sampled) {
				if (world && (mode & 32) == 0) return -kClearWorldInvalid;
				if (lake && (mode & 64) == 0) return -kClearLakeInputs;
				if (!scenery_state_valid(previous) || !scenery_state_valid(candidate)) return -kClearSceneryState;
			}
		}
		if (stage_.ground.track) {
			// NK-15e: _rc_track_hit finds nothing. A contact, a refused sweep or an unanswered one runs the reference step.
			nk::CrossingResult crossing;
			if (!rc_track_sweep(previous, candidate, hull, crossing) || !crossing.ok || crossing.index >= 0) return -kClearCircuit;
		}
		if (sampled && (mode & 128) != 0 && state_valid(candidate) && -candidate[2] <= hull_reach) {
			// The soft hull terminal at the contact sample's fraction 0 (NK-6h, NK-6i).
			int64_t quiet = 0;
			if (liquid && store_index >= 0 && store_index < previous_values.size()) {
				quiet = stage_liquid_terminal_quiet(previous, candidate, previous_values[store_index]);
			} else if (glow && previous_values.size() > 17) {
				quiet = stage_glow_terminal_quiet(previous, candidate, previous_values[1], previous_values[17]);
			}
			return quiet == 1 ? 2 : -kClearTerminal;
		}
		return 1;
	}

	// NK-9b: app/statistics/fixed_wing_adapter.gd sample(true) (nk_stats_sample.hpp); one adapter per kernel instance.
	bool stats_sample_bind(const Dictionary &plan) {
		if (!stats_sample_) stats_sample_ = std::make_unique<nk::stats::FixedWingSample>();
		return stats_sample_->bind(plan);
	}
	Dictionary stats_sample_build(const PackedFloat64Array &state, const PackedFloat64Array &facts, bool deployed, int64_t tick,
			double dt, bool fault_empty, bool crashed, const Dictionary &contacts, const Dictionary &observation) {
		return stats_sample_ ? stats_sample_->build(state, facts, deployed, tick, dt, fault_empty, crashed, contacts, observation)
			: Dictionary();
	}

	// NK-9a: app/statistics/detector.gd's speed window (nk_stats_speed.hpp); one detector per kernel instance.
	bool stats_speed_bind(const PackedFloat64Array &thresholds) {
		if (!stats_speed_) stats_speed_ = std::make_unique<nk::stats::SpeedWindow>();
		return stats_speed_->bind(thresholds);
	}
	void stats_speed_clear() {
		if (stats_speed_) stats_speed_->clear();
	}
	void stats_speed_clear_counts() {
		if (stats_speed_) stats_speed_->clear_counts();
	}
	void stats_speed_collect(const Dictionary &sample, double dt, int64_t tick, double clock_s, bool incident,
			bool ground_contact, const Dictionary &flight) {
		if (stats_speed_ && stats_speed_->ready()) stats_speed_->collect(sample, dt, tick, clock_s, incident, ground_contact, flight);
	}
	Array stats_speed_snapshot() const { return stats_speed_ ? stats_speed_->snapshot() : Array(); }
	bool stats_speed_restore(const Array &window, double window_s, const Array &pending, const Dictionary &previous,
			const Dictionary &counts) {
		return stats_speed_ && stats_speed_->ready() && stats_speed_->restore(window, window_s, pending, previous, counts);
	}

	// NK-6u: FlightSession.native_substep_plan for `session`; an empty plan (or any malformed field) clears it.
	bool prepare_substeps(godot::Object *session, const Dictionary &plan) {
		substep_plan_ = nk::SubstepPlan();
		substep_session_id_ = 0;
		if (session == nullptr || plan.is_empty()) return false;
		nk::SubstepPlan p;
		auto boolean = [&](const char *key, bool &out) {
			const Variant v = plan.get(key, Variant());
			if (v.get_type() != Variant::BOOL) return false;
			out = bool(v);
			return true;
		};
		auto integer = [&](const char *key, int64_t &out) {
			const Variant v = plan.get(key, Variant());
			if (v.get_type() != Variant::INT) return false;
			out = int64_t(v);
			return true;
		};
		auto number = [&](const char *key, double &out) {
			const Variant v = plan.get(key, Variant());
			if (v.get_type() != Variant::FLOAT || !std::isfinite(double(v))) return false;
			out = double(v);
			return true;
		};
		int64_t gear_mode = 0;
		if (plan.size() != 13 || !boolean("battery_dynamic", p.battery_dynamic) || !integer("gear_mode", gear_mode) ||
				gear_mode < 0 || gear_mode > 2 || !integer("gear_count", p.gear_count) || !number("reach", p.reach) ||
				!number("terrain", p.terrain) || !integer("gear_aux_index", p.gear_aux_index) ||
				!integer("gear_aux_size", p.gear_aux_size) || p.gear_aux_size < 2 || !boolean("shaft_base", p.shaft_base) ||
				!boolean("liquid", p.liquid) || !integer("rotor_index", p.rotor_index) || p.rotor_index < 0 ||
				!number("stopped_rpm", p.stopped_rpm) || !integer("max_substeps", p.max_substeps) ||
				p.max_substeps < 1 || p.max_substeps > nk::kTickMaxSubsteps || !number("margin", p.margin)) {
			return false;
		}
		p.gear_mode = static_cast<int>(gear_mode);
		p.ready = true;
		if (!substep_names_) substep_names_ = std::make_unique<SubstepNames>();
		substep_plan_ = p;
		substep_session_id_ = session->get_instance_id();
		return true;
	}

	// NK-6u: the session's own substep count for this tick from its plan, or -1 when its callback must decide: another
	// owner's callback, an RC circuit the stage does not hold, or a tick the plan does not cover (nk_substeps.hpp).
	int64_t tick_substeps(const godot::Callable &policy, const godot::Callable &joint, const godot::Callable &plain,
			const nk::StageResult &current, const nk::R *combined, int size, const PackedFloat64Array &aux, double dt) const {
		if (!substep_plan_.ready || !substep_names_) return -1;
		godot::Object *session = godot::ObjectDB::get_instance(substep_session_id_);
		if (session == nullptr) return -1;
		const SubstepNames &n = *substep_names_;
		const bool use_joint = joint.is_valid();
		if (use_joint ? joint != godot::Callable(session, n.joint) : plain != godot::Callable(session, n.plain)) return -1;
		const nk::OutsideMark outside = nk::outside_begin(method_timer_);
		const Variant track = session->get(n.rc_track);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		if (!rc_track_matches(track)) return -1;
		const bool electric = policy.is_valid() && policy == godot::Callable(session, n.electric);
		nk::SubstepPreview preview;
		if (use_joint && current.has_preview) {
			bool valid = true;
			for (int i = 0; i < 3; ++i) valid = valid && nk::is_finite(current.preview_air.v[i]);
			for (const nk::R &value : current.pre_reaction) valid = valid && nk::is_finite(value);
			for (const nk::R &value : current.preview_wheel_rates) valid = valid && nk::is_finite(value);
			preview.valid = valid;
			preview.has_rate = valid && current.has_preview_source_off && nk::is_finite(current.preview_source_off_rpm_rate);
			preview.rate = current.preview_source_off_rpm_rate;
		}
		return nk::substep_count(substep_plan_, combined, size, aux.ptr(), aux.size(), nk::R(dt), electric, preview);
	}

	// NK-6u test probe: [the kernel's count (-1: the callback decides), the stage dictionary the joint callback would
	// receive] for one stage evaluation of (state, continuous) at t under the installed tick context; [] when unready.
	Array stage_substep_probe(godot::Object *model, const PackedFloat64Array &state, const PackedFloat64Array &continuous,
			const PackedFloat64Array &aux, double t, double dt) {
		Array out;
		if (model == nullptr || !substep_names_ || heli_stage_ready_ || !stage_ready_ || !tick_.ready ||
				state.size() != kStateSize || continuous.is_empty() ||
				continuous.size() != static_cast<int64_t>(continuous_scratch_.size())) {
			return out;
		}
		const int size = kStateSize + static_cast<int>(continuous.size());
		std::vector<nk::R> combined(static_cast<size_t>(size));
		for (int i = 0; i < kStateSize; ++i) combined[static_cast<size_t>(i)] = state[i];
		for (int64_t i = 0; i < continuous.size(); ++i) combined[static_cast<size_t>(kStateSize + i)] = continuous[i];
		nk::StageResult current;
		tick_stage(combined.data(), size, t, current);
		const SubstepNames &n = *substep_names_;
		out.push_back(tick_substeps(model->get(n.step_policy), model->get(n.substeps_joint), model->get(n.substeps), current,
			combined.data(), size, aux, dt));
		out.push_back(stage_dictionary(current, state));
		return out;
	}

	// NK-11b: FlightSession.native_rotor_momentum_plan for `session`: {rpm_index, turbine, inertia, sense, axis}, the
	// aux slot and the constants Dynamics.rotor_momentum reads. Binds only where the prepared stage decodes that law
	// with the same bits: the prescribed turbine, or the propeller of any other fixed-wing stage except the liquid
	// turbine (which decodes neither). An empty plan, a mismatch or another stage clears the binding.
	bool prepare_rotor_momentum(godot::Object *session, const Dictionary &plan) {
		rotor_session_id_ = 0;
		rotor_rpm_index_ = -1;
		rotor_turbine_ = false;
		if (session == nullptr || plan.size() != 5 || heli_stage_ready_ || !stage_ready_ || stage_.propulsion_absent ||
				(stage_.liquid.ready && !stage_.liquid.gas)) return false;
		const Variant index = plan.get("rpm_index", Variant());
		const Variant turbine = plan.get("turbine", Variant());
		const Variant inertia = plan.get("inertia", Variant());
		const Variant sense = plan.get("sense", Variant());
		const Variant axis_value = plan.get("axis", Variant());
		if (index.get_type() != Variant::INT || int64_t(index) < 0 || int64_t(index) != stage_.layout.rpm ||
				turbine.get_type() != Variant::BOOL || bool(turbine) != stage_.prescribed.is_turbine() ||
				inertia.get_type() != Variant::FLOAT || sense.get_type() != Variant::FLOAT ||
				axis_value.get_type() != Variant::PACKED_FLOAT64_ARRAY) return false;
		const PackedFloat64Array axis = axis_value;
		const bool same = bool(turbine) ?
			nk::bits(double(inertia)) == nk::bits(stage_.prescribed.turbine.rotor_inertia.v) &&
				nk::bits(double(sense)) == nk::bits(stage_.prescribed.turbine.rotor_sense.v) && axis.size() == 3 &&
				nk::bits(axis[0]) == nk::bits(stage_.prescribed.turbine.axis[0].v) &&
				nk::bits(axis[1]) == nk::bits(stage_.prescribed.turbine.axis[1].v) &&
				nk::bits(axis[2]) == nk::bits(stage_.prescribed.turbine.axis[2].v) :
			nk::bits(double(inertia)) == nk::bits(stage_.prop.rotor_inertia.v) &&
				(stage_.prop.has_axis ? axis.size() == 3 && nk::bits(axis[0]) == nk::bits(stage_.prop.axis[0].v) &&
					nk::bits(axis[1]) == nk::bits(stage_.prop.axis[1].v) && nk::bits(axis[2]) == nk::bits(stage_.prop.axis[2].v) :
					axis.is_empty());
		if (!same) return false;
		rotor_rpm_index_ = int64_t(index);
		rotor_turbine_ = bool(turbine);
		rotor_session_id_ = session->get_instance_id();
		return true;
	}

	// NK-11b: Simulation's check of the tick's rotor momentum when `callback` is the bound session's own
	// rotor_momentum: Dynamics.rotor_momentum(model, aux[AUX_RPM]) in its operation order, checked for finiteness and
	// discarded as the reference does. 1: finite; 0: nonfinite (the tick faults as the callback's would); -1: the
	// callback must answer (another owner's callback, no binding, a re-prepared stage or a short aux).
	int tick_rotor_momentum(const godot::Callable &callback, const PackedFloat64Array &aux) {
		static const godot::StringName k_rotor_momentum("rotor_momentum");
		if (rotor_session_id_ == 0 || rotor_rpm_index_ != stage_.layout.rpm || rotor_rpm_index_ >= aux.size() ||
				rotor_turbine_ != stage_.prescribed.is_turbine() || (stage_.liquid.ready && !stage_.liquid.gas)) return -1;
		godot::Object *session = godot::ObjectDB::get_instance(rotor_session_id_);
		if (session == nullptr || callback != godot::Callable(session, k_rotor_momentum)) return -1;
		const nk::R rpm = aux[rotor_rpm_index_];
		const std::array<nk::R, 3> h = rotor_turbine_ ? nk::liquid_turbine_rotor_momentum(rpm, stage_.prescribed.turbine) :
			nk::prop_rotor_momentum(stage_.prop, rpm);
		++rotor_answers_;
		return nk::is_finite(h[0]) && nk::is_finite(h[1]) && nk::is_finite(h[2]) ? 1 : 0;
	}

	// NK-11a: FlightSession.native_electric_plan_binding for `session`: [battery dynamic (1/0), combined rotor index,
	// pack supervision (1/0)], the entries of native_electric_step_plan that only the guarded configuration decides.
	// An empty or malformed binding, or a helicopter stage, clears it.
	bool prepare_electric_plan(godot::Object *session, const godot::PackedInt64Array &binding) {
		electric_session_id_ = 0;
		if (session == nullptr || binding.size() != 3 || heli_stage_ready_ || !stage_ready_) return false;
		for (int i = 0; i < 3; ++i) electric_binding_[i] = binding[i];
		electric_session_id_ = session->get_instance_id();
		return true;
	}

	// NK-11a: native_electric_step_plan(combined, dt) for the bound session's own _electric_step: the binding plus the
	// contact pieces, counted from the NK-6u plan, the tick's body and its aux. false leaves the plan to the session:
	// another owner, native_electric_step_enabled cleared, no substep plan for the session, or an RC circuit the
	// stage does not hold.
	bool tick_electric_plan(godot::Object *owner, const PackedFloat64Array &state, const PackedFloat64Array &aux,
			double dt, int64_t (&out)[4]) {
		static const godot::StringName k_enabled("native_electric_step_enabled");
		if (electric_session_id_ == 0 || owner == nullptr || owner->get_instance_id() != electric_session_id_) return false;
		nk::OutsideMark outside = nk::outside_begin(method_timer_);
		const Variant enabled = owner->get(k_enabled);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		if (enabled.get_type() != Variant::BOOL || !bool(enabled)) return false;
		int64_t count = 1;
		if (electric_binding_[0] != 0) {
			if (!substep_plan_.ready || !substep_names_ || substep_session_id_ != electric_session_id_) return false;
			if (substep_plan_.gear_mode != 0) {
				outside = nk::outside_begin(method_timer_);
				const Variant track = owner->get(substep_names_->rc_track);
				nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
				if (!rc_track_matches(track)) return false;
				nk::R body[kStateSize];
				load(state, body);
				count = nk::substep_gear_count(substep_plan_, body, aux.ptr(), aux.size(), nk::R(dt));
			}
		}
		out[0] = electric_binding_[0] != 0 ? 1 : 0;
		out[1] = count;
		out[2] = electric_binding_[1];
		out[3] = electric_binding_[0] != 0 && electric_binding_[2] != 0 ? 1 : 0;
		++electric_answers_;
		if (count > 1) ++electric_pieces_;
		return true;
	}

	// NK-11a: FlightSession.native_glow_plan_binding for `session`: {events, transitions, unusable_fuel_kg} as
	// native_glow_step_plan gives them (the events' transitions close over the binding's own ledger and are never
	// called), the GlowFlight `script` whose step is the session's policy, the installation `identity`, and the
	// prepared `evaluator` with its finish `terms` (empty: finish runs). Anything malformed clears the binding.
	bool prepare_glow_plan(godot::Object *session, const Dictionary &binding) {
		glow_bound_session_id_ = glow_bound_script_id_ = glow_bound_evaluator_id_ = 0;
		glow_bound_events_.clear();
		glow_bound_identity_ = Variant();
		glow_bound_terms_ready_ = false;
		if (session == nullptr || binding.size() != 7 || heli_stage_ready_ || !stage_ready_ || !stage_.glow.ready) return false;
		const Variant script = binding.get("script", Variant());
		const Variant identity = binding.get("identity", Variant());
		const Variant evaluator = binding.get("evaluator", Variant());
		const Variant terms_value = binding.get("terms", Variant());
		if (script.get_type() != Variant::OBJECT || static_cast<godot::Object *>(script) == nullptr ||
				identity.get_type() != Variant::DICTIONARY || terms_value.get_type() != Variant::PACKED_FLOAT64_ARRAY ||
				(evaluator.get_type() != Variant::OBJECT && evaluator.get_type() != Variant::NIL)) return false;
		const PackedFloat64Array terms = terms_value;
		godot::Object *prepared = evaluator.get_type() == Variant::OBJECT ? static_cast<godot::Object *>(evaluator) : nullptr;
		if (!terms.is_empty() && (terms.size() != nk::kGfTermCount || prepared == nullptr)) return false;
		std::vector<godot::Callable> unused;
		if (!decode_glow_plan(binding, glow_bound_events_, unused, glow_bound_layout_)) {
			glow_bound_events_.clear();
			return false;
		}
		if (!terms.is_empty()) {
			for (int i = 0; i < nk::kGfTermCount; ++i) glow_bound_terms_[static_cast<size_t>(i)] = terms[i];
			glow_bound_evaluator_id_ = prepared->get_instance_id();
			glow_bound_terms_ready_ = true;
		}
		glow_bound_identity_ = Dictionary(identity).duplicate(true);
		glow_bound_script_id_ = static_cast<godot::Object *>(script)->get_instance_id();
		glow_bound_session_id_ = session->get_instance_id();
		return true;
	}

	// NK-11a: whether the tick's GlowFlight.step policy is the bound session's own and native_glow_step_enabled holds.
	bool tick_glow_bound(godot::Object *owner, godot::Object *script) {
		static const godot::StringName k_enabled("native_glow_step_enabled");
		if (glow_bound_session_id_ == 0 || owner->get_instance_id() != glow_bound_session_id_ ||
				script->get_instance_id() != glow_bound_script_id_) return false;
		const nk::OutsideMark outside = nk::outside_begin(method_timer_);
		const Variant enabled = owner->get(k_enabled);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		return enabled.get_type() == Variant::BOOL && bool(enabled);
	}

	// NK-11a: FlightSession._native_glow_finish_terms for the bound session, read from it after the integration: its
	// per-tick conditions (the steady hooks, the engine running or NK-11g's engine-off switch, no failures, no RC-track
	// overlay, no pending weather reset, the guarded context of this endpoint), the installation identity of the
	// prepared evaluator, and that evaluator being the bound one; `engine_running` is set to this tick's engine state.
	// true: the bound terms answer; false: finish runs.
	bool tick_glow_steady(godot::Object *owner, int64_t tick, bool &engine_running) {
		if (!glow_bound_terms_ready_) return false;
		// This tick's set_flight_tick flags when the session computed them (FlightSession._native_glow_bits): bit 5 the
		// per-tick conditions, bit 6 the bound evaluator with the installation identity, bit 0 engine_running; the tag
		// is the endpoint's.
		if (tick_tag_ == tick + 1 && (clear_flags_ & kGlowBitsPresent) != 0) {
			++glow_steady_flagged_;
			engine_running = (clear_flags_ & 1) != 0;
			return (clear_flags_ & kGlowSteadyBits) == kGlowSteadyBits;
		}
		++glow_steady_read_;
		static const godot::StringName k_finish("native_glow_finish_enabled"), k_firing("native_glow_firing_enabled"),
			k_running("engine_running"), k_engine_off("native_glow_engine_off_enabled"), k_failures("_failures"),
			k_track("_rc_track"), k_reset("_weather_pending_reset"),
			k_endpoint("_native_endpoint_tick"), k_sim("sim"), k_tick("tick"), k_identity("_glow_prepared_identity"),
			k_evaluator("_glow_prepared_evaluator");
		auto flag = [](const Variant &value, bool expected) {
			return value.get_type() == Variant::BOOL && bool(value) == expected;
		};
		const nk::OutsideMark outside = nk::outside_begin(method_timer_);
		const Variant running = owner->get(k_running);
		engine_running = flag(running, true);
		// NK-11g: with the engine off only where the session offers the engine-off answer.
		bool ok = flag(owner->get(k_finish), true) && flag(owner->get(k_firing), true) && running.get_type() == Variant::BOOL &&
			(engine_running || flag(owner->get(k_engine_off), true)) && flag(owner->get(k_reset), false);
		if (ok) {
			// `_failures != null`: an Object-typed member holding null.
			const Variant failures = owner->get(k_failures);
			ok = failures.get_type() == Variant::NIL ||
				(failures.get_type() == Variant::OBJECT && static_cast<godot::Object *>(failures) == nullptr);
		}
		if (ok) {
			const Variant track = owner->get(k_track);
			ok = rc_track_matches(track);
		}
		if (ok) {
			const Variant endpoint = owner->get(k_endpoint);
			const Variant sim = owner->get(k_sim);
			godot::Object *simulation = sim.get_type() == Variant::OBJECT ? static_cast<godot::Object *>(sim) : nullptr;
			const Variant tick = simulation != nullptr ? simulation->get(k_tick) : Variant();
			ok = endpoint.get_type() == Variant::INT && tick.get_type() == Variant::INT &&
				int64_t(endpoint) == int64_t(tick) + 1;
		}
		if (ok) ok = owner->get_meta(k_identity, Dictionary()) == glow_bound_identity_;
		if (ok) {
			const Variant evaluator = owner->get_meta(k_evaluator, Variant());
			ok = evaluator.get_type() == Variant::OBJECT && static_cast<godot::Object *>(evaluator) != nullptr &&
				static_cast<godot::Object *>(evaluator)->get_instance_id() == glow_bound_evaluator_id_;
		}
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		return ok;
	}

	// NK-11a: the session's plan for this tick's transitions and their ledger, fetched when the first event fires. false
	// when the plan is refused or its events differ from the bound ones (`refused` then sends the tick to the reference).
	bool tick_glow_fetch(godot::Object *owner, Dictionary &plan, std::vector<godot::Callable> &transitions, bool &refused) {
		static const godot::StringName k_glow_plan("native_glow_step_plan");
		++glow_plan_calls_;
		++glow_plan_fetches_;
		const nk::OutsideMark outside = nk::outside_begin(method_timer_);
		const Variant fetched = owner->call(k_glow_plan);
		nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
		std::vector<nk::ResourceEvent> events;
		std::vector<godot::Callable> callables;
		nk::ResourceGlowLayout layout;
		bool same = fetched.get_type() == Variant::DICTIONARY && !Dictionary(fetched).is_empty() &&
			decode_glow_plan(fetched, events, callables, layout) && events.size() == glow_bound_events_.size() &&
			nk::bits(layout.unusable_fuel_kg.v) == nk::bits(glow_bound_layout_.unusable_fuel_kg.v);
		for (size_t i = 0; same && i < events.size(); ++i) {
			const nk::ResourceEvent &a = events[i], &b = glow_bound_events_[i];
			same = a.surface == b.surface && a.sense == b.sense && a.priority == b.priority &&
				nk::bits(a.tolerance.v) == nk::bits(b.tolerance.v) && a.has_enabled == b.has_enabled && a.index == b.index &&
				a.id == b.id && a.type == b.type && a.unit == b.unit;
		}
		if (!same) {
			refused = true;
			return false;
		}
		plan = fetched;
		transitions = std::move(callables);
		return true;
	}

	Dictionary tick_fault(const String &reason) {
		++tick_faults_;
		Dictionary out;
		out["fault"] = reason;
		return out;
	}

	// NK-6a: Simulation.step's legacy joint tick from the tick's first stage to its accepted endpoint, after the
	// reference pre_tick installed `aux` (simulation.gd). The model's callbacks (rotor momentum, substeps, event
	// transition, post-step filter, auxiliary projection) are called where and with what the reference calls them.
	// {} refuses before any evaluation, leaving the tick to the reference; {fault} carries the reference's refusal;
	// otherwise {state, continuous, aux, loads, events} is the endpoint the reference would commit.
	Dictionary integrate_tick(godot::Object *model, const PackedFloat64Array &state, const PackedFloat64Array &continuous,
			const PackedFloat64Array &aux, double t, double dt, int64_t tick, double mass, double gravity,
			const PackedFloat64Array &inertia, const PackedFloat64Array &inertia_inv) {
		static const godot::StringName k_rotor_momentum("rotor_momentum"), k_substeps_joint("substeps_joint"),
			k_substeps("substeps"), k_events("events"), k_post_tick("post_tick"), k_post_tick_joint("post_tick_joint"),
			k_block_aux("block_aux"), k_transition("transition"), k_index("index"), k_type("type"), k_fault("fault"),
			k_state("state"), k_continuous("continuous"), k_aux("aux"), k_loads("loads"), k_events_out("events");
		if (model == nullptr || heli_stage_ready_ || !stage_ready_ || !tick_.ready || state.size() != kStateSize ||
				continuous.is_empty() || continuous.size() != static_cast<int64_t>(continuous_scratch_.size()) ||
				inertia.size() != 6 || inertia_inv.size() != 6) {
			return Dictionary();
		}
		// NK-11 step 5: a context set_flight_tick installed for another tick or time is stale: refuse it.
		if (tick_tag_ >= 0 && (tick_tag_ != tick + 1 || tick_.time_now.v != t)) {
			++flight_tick_stale_;
			return Dictionary();
		}
		// NK-6c: a model stepped by the session's finite-pack policy (_electric_step) first gives the policy's plan:
		// [dynamic, contact pieces, combined rotor index, pack supervision], computed as the policy computes it (pure).
		static const godot::StringName k_step_policy("step_policy"), k_electric_step("_electric_step"),
			k_electric_plan("native_electric_step_plan"), k_supervise_pack("_supervise_pack"),
			k_project_stop("_project_electric_stop");
		nk::OutsideMark outside = nk::outside_begin(method_timer_);
		const godot::Callable policy = model->get(k_step_policy);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		godot::Object *policy_owner = nullptr;
		int64_t plan[4] = {0, 1, 0, 0};
		// NK-6d: GlowFlight.step (a static policy bound to its session) gives its recording resource events.
		static const godot::StringName k_glow_step("step"), k_glow_plan("native_glow_step_plan"), k_glow_finish("finish");
		godot::Object *glow_owner = nullptr;
		godot::Object *glow_script = nullptr;
		Dictionary glow_plan;
		std::vector<nk::ResourceEvent> glow_events;
		std::vector<godot::Callable> glow_transitions;
		nk::ResourceGlowLayout glow_layout;
		bool glow_bound = false, glow_refused = false;
		if (policy.is_valid() && policy.get_method() == k_glow_step) {
			const Array bound = policy.get_bound_arguments();
			if (bound.size() != 1 || bound[0].get_type() != Variant::OBJECT) return Dictionary();
			glow_owner = bound[0];
			glow_script = policy.get_object();
			if (glow_owner == nullptr || glow_script == nullptr || !glow_owner->has_method(k_glow_plan)) return Dictionary();
			// NK-11a: the bound plan of the session's own policy; otherwise the session's plan for this tick.
			++glow_plan_ticks_;
			glow_bound = tick_glow_bound(glow_owner, glow_script);
			if (glow_bound) {
				++glow_plan_answers_;
			} else {
				++glow_plan_calls_;
				outside = nk::outside_begin(method_timer_);
				glow_plan = glow_owner->call(k_glow_plan);
				nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
				if (glow_plan.is_empty() || !decode_glow_plan(glow_plan, glow_events, glow_transitions, glow_layout)) {
					return Dictionary();
				}
			}
		} else if (policy.is_valid()) {
			policy_owner = policy.get_object();
			if (policy_owner == nullptr || policy.get_method() != k_electric_step || !policy_owner->has_method(k_electric_plan)) {
				return Dictionary();
			}
			// NK-11a: the bound plan of the session's own policy; otherwise the session computes it.
			if (!tick_electric_plan(policy_owner, state, aux, dt, plan)) {
				++electric_calls_;
				PackedFloat64Array planned_state = state.duplicate();
				planned_state.append_array(continuous);
				outside = nk::outside_begin(method_timer_);
				const Variant planned = policy_owner->call(k_electric_plan, planned_state, dt);
				nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
				if (planned.get_type() != Variant::PACKED_INT64_ARRAY) return Dictionary();
				const godot::PackedInt64Array called = planned;
				if (called.size() != 4) return Dictionary();
				for (int i = 0; i < 4; ++i) plan[i] = called[i];
			}
			if (plan[2] < kStateSize || plan[2] + 1 >= kStateSize + continuous.size()) return Dictionary();
		}
		const bool step_policy = policy_owner != nullptr || glow_script != nullptr;
		NK_ALLOC_PHASE(kIntegrate);
		++tick_calls_;
		const int extra = static_cast<int>(continuous.size());
		const int size = kStateSize + extra;
		tick_combined_.resize(static_cast<size_t>(size));
		for (int i = 0; i < kStateSize; ++i) tick_combined_[static_cast<size_t>(i)] = state[i];
		for (int i = 0; i < extra; ++i) tick_combined_[static_cast<size_t>(kStateSize + i)] = continuous[i];
		tick_mass_ = mass;
		tick_gravity_ = gravity;
		for (int i = 0; i < 6; ++i) {
			tick_inertia_[i] = inertia[i];
			tick_inertia_inv_[i] = inertia_inv[i];
		}
		tick_rk4_.size(size);
		const nk::R *combined = tick_combined_.data();

		// The tick's own joint stage (H2: stage 1 reuses it), kept until the result's loads.
		nk::StageResult &current = tick_current_;
		tick_stage(combined, size, t, current);
		if (!tick_joint_valid(current, extra)) return tick_fault("step rejected: joint stage evaluation is nonfinite or malformed");
		outside = nk::outside_begin(method_timer_);
		const godot::Callable rotor_callback = model->get(k_rotor_momentum);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		// NK-11b: the session's own rotor momentum natively; -1 leaves it to the callback.
		const int rotor_native = tick_rotor_momentum(rotor_callback, aux);
		if (rotor_native == 0) return tick_fault("step rejected: rotor momentum is nonfinite or malformed");
		if (rotor_native < 0) {
			++rotor_calls_;
			outside = nk::outside_begin(method_timer_);
			const Variant rotor = rotor_callback.call(aux);
			nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
			if (!tick_packed_finite(rotor, -1) || (PackedFloat64Array(rotor).size() != 0 && PackedFloat64Array(rotor).size() != 3)) {
				return tick_fault("step rejected: rotor momentum is nonfinite or malformed");
			}
		}
		const char *stage_error = nullptr;
		tick_first_.resize(static_cast<size_t>(size));
		tick_derive(combined, current, tick_first_.data(), stage_error);

		// Substeps: the joint callback reads the tick's stage dictionary.
		Variant declared = int64_t(1);
		outside = nk::outside_begin(method_timer_);
		const godot::Callable substeps_joint = model->get(k_substeps_joint);
		const godot::Callable substeps = model->get(k_substeps);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		// NK-6u: the session's own count from its plan, exactly; -1 leaves it to the callback below.
		const int64_t planned_pieces = substeps_joint.is_valid() || substeps.is_valid()
			? tick_substeps(policy, substeps_joint, substeps, current, combined, size, aux, dt) : -1;
		if (planned_pieces >= 0) {
			declared = planned_pieces;
			++substep_answers_;
			if (planned_pieces > 1) ++substep_refined_;
		} else if (substeps_joint.is_valid()) {
			const PackedFloat64Array body = tick_slice(tick_combined_, 0, kStateSize);
			outside = nk::outside_begin(method_timer_);
			declared = substeps_joint.call(body, tick_slice(tick_combined_, kStateSize, size), t, stage_dictionary(current, body));
			nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
		} else if (substeps.is_valid()) {
			outside = nk::outside_begin(method_timer_);
			declared = substeps.call(tick_slice(tick_combined_, 0, kStateSize), tick_slice(tick_combined_, kStateSize, size), t);
			nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
		}
		if (declared.get_type() != Variant::INT || int64_t(declared) < 1 || int64_t(declared) > nk::kTickMaxSubsteps) {
			return tick_fault("step rejected: substep count is not an integer within 1..16");
		}
		const int pieces = static_cast<int>(int64_t(declared));
		if (step_policy && pieces > 1) {
			return tick_fault(String("step rejected: the step policy owns the tick and cannot honour ") +
				String::num_int64(pieces) + String(" contact substeps"));
		}
		if (stage_error != nullptr) return tick_fault(String("step rejected: ") + stage_error);

		// The RK stage derivative `f`.
		auto f = [&](const nk::R *s, nk::R stage_t, nk::R *out) -> bool {
			if (!nk::tick_finite(s, size) || !nk::tick_body_valid(s)) {
				stage_error = "RK stage state is nonfinite, malformed, or has a degenerate quaternion";
				return false;
			}
			tick_stage(s, size, stage_t.v, tick_stage_result_);
			if (!tick_joint_valid(tick_stage_result_, extra)) {
				stage_error = "RK joint stage evaluation is nonfinite or malformed";
				return false;
			}
			return tick_derive(s, tick_stage_result_, out, stage_error);
		};
		tick_next_.resize(static_cast<size_t>(size));
		tick_event_times_.clear();
		nk::TickStatus status = nk::TickStatus::Ok;
		bool located = true;
		String event_type;
		outside = nk::outside_begin(method_timer_);
		const Array events = model->get(k_events);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		bool policy_ok = true;
		std::vector<nk::TickPolicyEvent> policy_events;
		Variant glow_result;
		if (glow_script != nullptr) {
			// GlowFlight.step: ResourceStep.advance over the recording events, then GlowFlight.finish.
			std::vector<Variant> glow_details;
			auto transition = [&](const nk::ResourceEvent &event, const std::vector<nk::R> &in, nk::R at,
					std::vector<nk::R> &out, int &details) -> bool {
				if (glow_bound && glow_transitions.empty() &&
						!tick_glow_fetch(glow_owner, glow_plan, glow_transitions, glow_refused)) return false;
				const nk::OutsideMark mark = nk::outside_begin(method_timer_);
				const Variant transitioned = glow_transitions[static_cast<size_t>(event.index)].call(pack(in), at.v);
				nk::outside_end(method_timer_, mark, nk::Outside::kCallback);
				if (transitioned.get_type() != Variant::DICTIONARY) return false;
				const Dictionary result = transitioned;
				static const godot::StringName k_ok("ok"), k_state_key("state"), k_event_key("event");
				if (!bool(result.get(k_ok, false)) || result.get(k_state_key, Variant()).get_type() != Variant::PACKED_FLOAT64_ARRAY) {
					return false;
				}
				const PackedFloat64Array values = result.get(k_state_key, Variant());
				out.resize(static_cast<size_t>(values.size()));
				for (int64_t i = 0; i < values.size(); ++i) out[static_cast<size_t>(i)] = values[i];
				details = static_cast<int>(glow_details.size());
				glow_details.push_back(result.get(k_event_key, Dictionary()));
				return true;
			};
			std::vector<nk::ResourceReport> reports;
			bool glow_ok = false;
			status = nk::resource_advance(combined, size, t, dt, f, tick_first_.data(), glow_bound ? glow_bound_events_ : glow_events,
				glow_bound ? glow_bound_layout_ : glow_layout, transition, glow_ok, tick_next_, reports, tick_rk4_);
			// NK-11a: a fetched plan whose events differ from the bound ones: the reference takes the whole tick.
			if (glow_refused) return Dictionary();
			policy_ok = false;
			static const godot::StringName k_steady_key("steady"), k_plan_transitions_key("transitions");
			const bool settled = status == nk::TickStatus::Ok && glow_ok && stage_error == nullptr && reports.empty();
			const Variant steady = glow_bound ? Variant() : glow_plan.get(k_steady_key, Variant());
			// NK-11g: the plan's steady_engine_running (absent: running, as before the engine-off answer).
			static const godot::StringName k_steady_running_key("steady_engine_running");
			bool engine_running = true;
			const bool bound_steady = glow_bound && settled && tick_glow_steady(glow_owner, tick, engine_running);
			if (!glow_bound) {
				const Variant running = glow_plan.get(k_steady_running_key, Variant());
				engine_running = running.get_type() != Variant::BOOL || bool(running);
			}
			if (bound_steady || (settled &&
					steady.get_type() == Variant::PACKED_FLOAT64_ARRAY && PackedFloat64Array(steady).size() == nk::kGfTermCount &&
					glow_plan.get(k_plan_transitions_key, Variant()).get_type() == Variant::ARRAY &&
					Array(glow_plan.get(k_plan_transitions_key, Variant())).is_empty())) {
				// NK-6n: a steady tick's finish without its GDScript call; any refusal leaves it to finish below.
				const PackedFloat64Array terms = bound_steady ? PackedFloat64Array() : PackedFloat64Array(steady);
				const double firing = glow_firing_at(tick_next_.data(), tick_next_.data() + kStateSize,
					static_cast<int64_t>(tick_next_.size()) - kStateSize, (nk::R(t) + nk::R(dt)).v);
				if (!engine_running) ++glow_engine_off_ticks_;
				if (std::isfinite(firing) && nk::glow_steady_finish(tick_combined_, tick_next_, kStateSize, dt,
						bound_steady ? glow_bound_terms_.data() : terms.ptr(), firing, glow_finish_out_, engine_running)) {
					static const godot::StringName k_steady_state("state"), k_steady_events("events");
					Dictionary finished;
					finished[k_steady_state] = pack(glow_finish_out_.data(), static_cast<int>(glow_finish_out_.size()));
					finished[k_steady_events] = Array();
					glow_result = finished;
					policy_ok = true;
					++glow_finish_answers_;
					if (!engine_running) ++glow_engine_off_answers_;
				}
			}
			if (!policy_ok && status == nk::TickStatus::Ok && glow_ok && stage_error == nullptr) {
				static const godot::StringName k_ok("ok"), k_state_key("state"), k_events_key("events"),
					k_type_key("type"), k_time_key("time_s"), k_id_key("id"), k_residual_key("surface_residual"),
					k_unit_key("surface_unit"), k_error_key("time_error_bound_s"), k_transitions_key("transitions");
				Array reported;
				for (const nk::ResourceReport &report : reports) {
					Dictionary entry;
					entry[k_type_key] = String::utf8(report.event->type.c_str());
					entry[k_time_key] = report.time_s.v;
					entry[k_id_key] = String::utf8(report.event->id.c_str());
					entry[k_residual_key] = report.residual.v;
					entry[k_unit_key] = String::utf8(report.event->unit.c_str());
					entry[k_error_key] = report.time_error.v;
					const Variant details = report.details >= 0 ? glow_details[static_cast<size_t>(report.details)] : Variant();
					if (details.get_type() == Variant::DICTIONARY) entry.merge(Dictionary(details), true);
					reported.append(entry);
				}
				Dictionary bounded;
				bounded[k_ok] = true;
				bounded[k_state_key] = pack(tick_next_);
				bounded[k_events_key] = reported;
				// A bound tick without a fetched plan has an empty ledger: finish's Array[Dictionary].
				const Variant ledger = glow_bound && glow_plan.is_empty() ? Variant(godot::TypedArray<Dictionary>()) :
					glow_plan.get(k_transitions_key, Variant());
				outside = nk::outside_begin(method_timer_);
				glow_result = glow_script->call(k_glow_finish, pack(tick_combined_), t, dt, glow_owner, bounded, ledger);
				nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
				policy_ok = true;
			}
		} else if (policy_owner != nullptr) {
			// FlightSession._electric_step: battery step (one piece) or contact pieces, then pack supervision; a fixed
			// source keeps the rotor-stop event step. Any failure makes the policy return [NAN].
			const bool dynamic = plan[0] != 0;
			const int64_t count = plan[1];
			const int rotor = static_cast<int>(plan[2]);
			const bool supervised = plan[3] != 0;
			const godot::Callable project_stop(policy_owner, k_project_stop);
			auto project = [&](const nk::R *in, int count_in, int at, std::vector<nk::R> &out) -> bool {
				const nk::OutsideMark mark = nk::outside_begin(method_timer_);
				const Variant projected = project_stop.call(pack(in, count_in), at);
				nk::outside_end(method_timer_, mark, nk::Outside::kCallback);
				if (projected.get_type() != Variant::PACKED_FLOAT64_ARRAY) return false;
				const PackedFloat64Array values = projected;
				out.resize(static_cast<size_t>(values.size()));
				for (int64_t i = 0; i < values.size(); ++i) out[static_cast<size_t>(i)] = values[i];
				return true;
			};
			policy_ok = false;
			if (dynamic) {
				if (count >= 1 && count <= nk::kTickMaxSubsteps) {
					status = count == 1 ?
						nk::tick_battery_advance(combined, size, t, dt, f, tick_first_.data(), rotor, rotor + 1, project,
							policy_ok, tick_next_, policy_events, tick_rk4_) :
						nk::tick_contact_advance(combined, size, t, dt, f, tick_first_.data(), rotor, rotor + 1, project,
							static_cast<int>(count), policy_ok, tick_next_, policy_events, tick_rk4_);
					if (status == nk::TickStatus::Ok && policy_ok && supervised) {
						outside = nk::outside_begin(method_timer_);
						const PackedFloat64Array supervised_state = policy_owner->call(k_supervise_pack, pack(tick_next_), dt);
						nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
						tick_next_.resize(static_cast<size_t>(supervised_state.size()));
						for (int64_t i = 0; i < supervised_state.size(); ++i) tick_next_[static_cast<size_t>(i)] = supervised_state[i];
					}
				}
			} else {
				status = nk::tick_event_advance(combined, size, t, dt, f, tick_first_.data(), rotor, project,
					project_stop.is_valid(), policy_ok, tick_next_, tick_event_times_, tick_rk4_);
				for (const nk::R at : tick_event_times_) {
					nk::TickPolicyEvent rotor_event;
					rotor_event.time_s = at;
					policy_events.push_back(rotor_event);
				}
			}
		} else if (!events.is_empty()) {
			const Dictionary event = events[0];
			const godot::Callable transition = event.get(k_transition, Variant());
			const int index = static_cast<int>(int64_t(event.get(k_index, Variant())));
			event_type = String(event.get(k_type, Variant()));
			auto project = [&](const nk::R *in, int count, int at, std::vector<nk::R> &out) -> bool {
				const nk::OutsideMark mark = nk::outside_begin(method_timer_);
				const Variant projected = transition.call(pack(in, count), at);
				nk::outside_end(method_timer_, mark, nk::Outside::kCallback);
				if (projected.get_type() != Variant::PACKED_FLOAT64_ARRAY) return false;
				const PackedFloat64Array values = projected;
				out.resize(static_cast<size_t>(values.size()));
				for (int64_t i = 0; i < values.size(); ++i) out[static_cast<size_t>(i)] = values[i];
				return true;
			};
			status = nk::tick_locate_substeps(combined, size, t, dt, f, tick_first_.data(), index, project,
				transition.is_valid(), pieces, located, tick_next_, tick_event_times_, tick_rk4_);
		} else if (pieces == 1) {
			status = nk::tick_rk4_step_at(combined, size, t, dt, f, tick_first_.data(), tick_next_.data(), tick_rk4_);
		} else {
			status = nk::tick_rk4_substeps(combined, size, t, dt, f, tick_first_.data(), pieces, tick_next_, tick_rk4_);
		}
		if (status == nk::TickStatus::Abort || stage_error != nullptr) {
			return tick_fault(String("step rejected: ") + (stage_error != nullptr ? stage_error : ""));
		}
		if (!located) return tick_fault("step rejected: the event locator could not bound the tick");
		NK_ALLOC_PHASE(kFinish);
		Array tick_events;
		if (glow_script != nullptr) {
			if (!policy_ok) {
				tick_next_.assign(1, nk::R(nk::kNan)); // ResourceStep failed: the policy returned [NAN]
			} else if (glow_result.get_type() == Variant::DICTIONARY) {
				const Dictionary unpacked_fault = unpack_policy_result(glow_result, t, dt, tick_events, tick_next_);
				if (!unpacked_fault.is_empty()) return unpacked_fault;
			} else if (glow_result.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
				const PackedFloat64Array values = glow_result;
				tick_next_.resize(static_cast<size_t>(values.size()));
				for (int64_t i = 0; i < values.size(); ++i) tick_next_[static_cast<size_t>(i)] = values[i];
			} else {
				return tick_fault(glow_result.get_type() == Variant::NIL ?
					"step rejected: the event locator could not bound the tick" :
					"step rejected: step policy returned a malformed result");
			}
		} else if (policy_owner != nullptr && !policy_ok) {
			// The policy returned [NAN]: Simulation finds no events and refuses the integrated state.
			tick_next_.assign(1, nk::R(nk::kNan));
		} else if (policy_owner != nullptr) {
			const nk::R earliest = nk::R(t) - nk::R(nk::kTickEventTimeSlack);
			const nk::R latest = nk::R(t) + nk::R(dt) + nk::R(nk::kTickEventTimeSlack);
			for (const nk::TickPolicyEvent &policy_event : policy_events) {
				if (!nk::is_finite(policy_event.time_s) || policy_event.time_s.v < earliest.v || policy_event.time_s.v > latest.v) {
					return tick_fault("step rejected: step policy returned malformed events");
				}
				Dictionary event;
				event[String("type")] = String(policy_event.battery ? "battery_exhausted" : "rotor_stop");
				event[String("time_s")] = policy_event.time_s.v;
				if (policy_event.battery) {
					event[String("charge_residual_c")] = policy_event.residual_c.v;
					event[String("time_error_bound_s")] = policy_event.time_error_s.v;
				}
				tick_events.append(event);
			}
		} else if (!events.is_empty()) {
			const nk::R earliest = nk::R(t) - nk::R(nk::kTickEventTimeSlack);
			const nk::R latest = nk::R(t) + nk::R(dt) + nk::R(nk::kTickEventTimeSlack);
			for (const nk::R time_s : tick_event_times_) {
				if (event_type.is_empty() || !nk::is_finite(time_s) || time_s.v < earliest.v || time_s.v > latest.v) {
					return tick_fault("step rejected: step policy returned malformed events");
				}
				Dictionary event;
				event[String("type")] = event_type;
				event[String("time_s")] = time_s.v;
				tick_events.append(event);
			}
		}
		if (static_cast<int>(tick_next_.size()) != size || !nk::tick_finite(tick_next_.data(), size) ||
				!nk::tick_body_valid(tick_next_.data())) {
			return tick_fault("step rejected: integrated state is nonfinite, malformed, or has a degenerate quaternion");
		}

		// The post-step body filter owns only the rigid body.
		PackedFloat64Array accepted_body = tick_slice(tick_next_, 0, kStateSize);
		outside = nk::outside_begin(method_timer_);
		const godot::Callable post_tick = model->get(k_post_tick);
		const godot::Callable post_tick_joint = model->get(k_post_tick_joint);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		// NK-11 step 6: a contact step the kernel proves clear leaves its marker instead of calling the session's own
		// callback; every other tick calls the callback as the reference does.
		if ((post_tick.is_valid() || post_tick_joint.is_valid()) &&
				tick_clear_marker(post_tick, post_tick_joint, state, accepted_body, continuous, aux, tick, size) == 0) {
			++clear_reference_calls_;
			Array arguments;
			arguments.append(state.duplicate());
			arguments.append(accepted_body.duplicate());
			arguments.append(tick + 1);
			if (post_tick_joint.is_valid()) {
				arguments.append(continuous.duplicate());
				arguments.append(tick_slice(tick_next_, kStateSize, size));
			}
			outside = nk::outside_begin(method_timer_);
			const Variant filtered = (post_tick_joint.is_valid() ? post_tick_joint : post_tick).callv(arguments);
			nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
			if (!tick_state_valid(filtered)) {
				return tick_fault("step rejected: post-step contact filter returned a malformed body state");
			}
			accepted_body = PackedFloat64Array(filtered).duplicate();
		}
		const PackedFloat64Array accepted_continuous = tick_slice(tick_next_, kStateSize, size);
		PackedFloat64Array accepted_aux = aux;
		outside = nk::outside_begin(method_timer_);
		const godot::Callable block_aux = model->get(k_block_aux);
		nk::outside_end(method_timer_, outside, nk::Outside::kEngine);
		if (block_aux.is_valid()) {
			outside = nk::outside_begin(method_timer_);
			const Variant projected = block_aux.call(accepted_continuous, accepted_aux.duplicate());
			nk::outside_end(method_timer_, outside, nk::Outside::kCallback);
			if (!tick_packed_finite(projected, aux.size())) {
				return tick_fault("step rejected: continuous auxiliary projection is nonfinite or malformed");
			}
			accepted_aux = projected;
		}
		++tick_answers_;
		Dictionary out;
		out[k_state] = accepted_body;
		out[k_continuous] = accepted_continuous;
		out[k_aux] = accepted_aux;
		out[k_loads] = pack(current.loads.data(), 6);
		out[k_events_out] = tick_events;
		return out;
	}

	// NK-6b: GlowFlight.point(owner, body, values, time_s).firing_fraction from the prepared glow stage and the tick
	// context of the guarded pre-step: the same point evaluation the stage composes. NaN refuses (no glow stage or
	// context, another layout, a refused stage); the caller then evaluates point(). Not counted as an RK stage.
	double stage_glow_firing(const PackedFloat64Array &body, const PackedFloat64Array &values, double time_s) {
		if (!read_state(body)) {
			++glow_firing_calls_;
			return nk::kNan;
		}
		nk::R state[kStateSize];
		load(body, state);
		std::vector<nk::R> values_in(static_cast<size_t>(values.size()));
		for (int64_t i = 0; i < values.size(); ++i) values_in[static_cast<size_t>(i)] = values[i];
		return glow_firing_at(state, values_in.data(), values.size(), time_s);
	}

	// NK-7g: FlightAudio.snapshot's whole glow key set (GlowAudioState.build, then the snapshot's own keys), in the
	// GDScript's key order and value types: GlowFlight.unpack's checks, the native firing fraction (NK-6b), the vibration
	// numbers (NK-6s) and their read-only dictionary. geometry: glow_vibration's six inputs; frame: [unusable fuel,
	// blade count, max rpm, load, throttle, tick, source running (1/0)]. Empty wherever the GDScript would refuse or
	// fall back, so the caller assembles the keys itself.
	Dictionary stage_glow_audio_keys(const PackedFloat64Array &body, const PackedFloat64Array &values, double time_s,
			const PackedFloat64Array &geometry, const Variant &family, const Variant &geometry_family,
			const PackedFloat64Array &frame) {
		Dictionary out;
		if (frame.size() != 7 || geometry.size() != 6) return out;
		const double firing = stage_glow_firing(body, values, time_s);
		if (!std::isfinite(firing)) return out;
		// GlowFlight.unpack: SIZE values, all finite, a 0/1 latch and a stop reason index.
		const int64_t n = values.size();
		if (n < 19) return out;
		const double *v = values.ptr();
		for (int64_t i = 0; i < n; ++i) {
			if (!std::isfinite(v[i])) return out;
		}
		if (!(v[7] == 0.0 || v[7] == 1.0) || v[8] != std::floor(v[8]) || v[8] < 0.0 || v[8] >= 7.0) return out;
		if (!(v[1] > 0.0)) return out;
		const double counter_limit = static_cast<double>(std::numeric_limits<int32_t>::max());
		if (std::fabs(v[9]) >= counter_limit || std::fabs(v[10]) >= counter_limit || std::fabs(frame[1]) >= counter_limit ||
				std::fabs(frame[5]) >= counter_limit) {
			return out;
		}
		const bool running = v[7] == 1.0 && v[1] > frame[0];
		const nk::R tau = 6.2831853071795864769252867666;
		const double crank_phase = (nk::R(v[6]) * tau).v;
		const double omega = ((nk::R(v[0]) * tau) / nk::R(60.0)).v;
		const PackedFloat64Array r = glow_vibration(geometry, crank_phase, omega, 0.0, running ? firing : 0.0);
		if (r.size() != 11 || r[0] != 1.0) return out;
		if (!glow_audio_keys_) glow_audio_keys_ = std::make_unique<GlowAudioKeys>();
		const GlowAudioKeys &k = *glow_audio_keys_;
		const int64_t cycle = static_cast<int64_t>(geometry[5]);
		Dictionary vibration;
		vibration[k.ok] = true;
		vibration[k.errors] = godot::PackedStringArray();
		vibration[k.family] = geometry_family;
		vibration[k.cycle_revolutions] = cycle;
		vibration[k.firing_order] = 1.0 / static_cast<double>(cycle);
		vibration[k.phase_rad] = r[1];
		vibration[k.omega_rad_s] = omega;
		vibration[k.alpha_rad_s2] = 0.0;
		vibration[k.constant_speed_assumption] = true;
		vibration[k.source_force_n] = r[2];
		vibration[k.order_1x_force_cosine_n] = r[3];
		vibration[k.order_1x_force_sine_n] = r[4];
		vibration[k.order_2x_force_cosine_n] = r[5];
		vibration[k.order_2x_force_sine_n] = r[6];
		vibration[k.order_1x_force_peak_n] = r[7];
		vibration[k.order_2x_force_peak_n] = r[8];
		vibration[k.opportunity_frequency_hz] = r[9];
		vibration[k.mean_successful_fire_rate_hz] = r[10];
		vibration.make_read_only();
		out[k.ok] = true;
		out[k.family] = godot::String(family);
		out[k.rpm] = v[0];
		out[k.running] = frame[6] != 0.0 && running;
		out[k.firing_fraction] = firing;
		out[k.blade_count] = static_cast<int64_t>(frame[1]);
		out[k.phase_revolutions] = v[6];
		out[k.opportunity_count] = static_cast<int64_t>(v[9]);
		out[k.fire_count] = static_cast<int64_t>(v[10]);
		out[k.firing_accumulator] = v[11];
		out[k.fuel_kg] = v[1];
		out[k.source_vibration] = vibration;
		// The snapshot adds these with `glow_state["key"] = ...`: String keys, unlike build()'s literal StringName keys.
		out[k.max_rpm_text] = frame[2];
		out[k.load_text] = frame[3];
		out[k.throttle_text] = frame[4];
		out[k.sample_tick_text] = static_cast<int64_t>(frame[5]);
		return out;
	}

	// stage_glow_firing on raw arrays (NK-6n reads the bounded end state in place).
	double glow_firing_at(const nk::R *body, const nk::R *values, int64_t count, double time_s) {
		NK_ALLOC_STAGE_SCOPE;
		++glow_firing_calls_;
		if (heli_stage_ready_ || !stage_ready_ || !stage_.glow.ready || !tick_.ready ||
				count != static_cast<int64_t>(continuous_scratch_.size()) || !std::isfinite(time_s)) {
			return nk::kNan;
		}
		nk::R state[kStateSize];
		for (int i = 0; i < kStateSize; ++i) state[i] = body[i];
		std::vector<nk::R> &scratch = continuous_scratch_;
		for (int64_t i = 0; i < count; ++i) scratch[static_cast<size_t>(i)] = values[i];
		nk::StageResult &result = glow_firing_result_;
		nk::stage_evaluate(state, scratch.data(), static_cast<int>(count), time_s, stage_, tick_, result, stage_scratch_, nullptr);
		if (!result.shaped || !nk::is_finite(result.glow_firing_fraction)) return nk::kNan;
		++glow_firing_answers_;
		return result.glow_firing_fraction.v;
	}

	// NK-6n: GlowFlight.finish's steady-tick answer (nk_glow_finish.hpp) for given states, terms and endpoint firing
	// fraction; empty where finish must run. For equivalence tests; the tick calls the same function.
	PackedFloat64Array glow_steady_finish_component(const PackedFloat64Array &start, const PackedFloat64Array &end,
			double dt, const PackedFloat64Array &terms, double firing) const {
		return glow_steady_finish_pair(start, end, dt, terms, firing, true);
	}

	// NK-11g: the same answer for a tick with the engine off (engine_running false).
	PackedFloat64Array glow_steady_finish_off_component(const PackedFloat64Array &start, const PackedFloat64Array &end,
			double dt, const PackedFloat64Array &terms, double firing) const {
		return glow_steady_finish_pair(start, end, dt, terms, firing, false);
	}

	PackedFloat64Array glow_steady_finish_pair(const PackedFloat64Array &start, const PackedFloat64Array &end,
			double dt, const PackedFloat64Array &terms, double firing, bool engine_running) const {
		if (terms.size() != nk::kGfTermCount || start.size() != end.size()) return PackedFloat64Array();
		std::vector<nk::R> a(static_cast<size_t>(start.size())), b(static_cast<size_t>(end.size())), out;
		for (int64_t i = 0; i < start.size(); ++i) a[static_cast<size_t>(i)] = start[i];
		for (int64_t i = 0; i < end.size(); ++i) b[static_cast<size_t>(i)] = end[i];
		if (!nk::glow_steady_finish(a, b, kStateSize, dt, terms.ptr(), firing, out, engine_running)) {
			return PackedFloat64Array();
		}
		return pack(out.data(), static_cast<int>(out.size()));
	}

	int64_t glow_finish_answers() const { return glow_finish_answers_; }

	// NK-6e: GlowFlight.valid(values, install) and GlowFlight.mass_context(owner, values).ok for the prepared glow stage.
	// The installation's own bounds arrive once from the session (prepare_glow_validity); the configuration guard keeps
	// them. -1 refuses (not prepared); otherwise 1 valid or 0 invalid, as the reference decides.
	bool prepare_glow_validity(const Dictionary &bounds) {
		glow_validity_ = GlowValidity();
		const char *names[] = {"max_rpm", "total_capacity_kg", "capacity_fuel_kg", "line_capacity_kg", "unusable_fuel_kg",
				"cycle_revolutions"};
		double read[6];
		for (int i = 0; i < 6; ++i) {
			const Variant value = bounds.get(String(names[i]), Variant());
			if ((value.get_type() != Variant::FLOAT && value.get_type() != Variant::INT) || !std::isfinite(double(value))) return false;
			read[i] = double(value);
		}
		const Variant has_line = bounds.get("has_line", Variant());
		const Variant family_ok = bounds.get("family_ok", Variant());
		if (has_line.get_type() != Variant::BOOL || family_ok.get_type() != Variant::BOOL) return false;
		glow_validity_.max_rpm = read[0];
		glow_validity_.total_capacity = read[1];
		glow_validity_.capacity = read[2];
		glow_validity_.line_capacity = read[3];
		glow_validity_.unusable = read[4];
		glow_validity_.cycle = read[5];
		glow_validity_.has_line = bool(has_line);
		glow_validity_.family_ok = bool(family_ok);
		glow_validity_.ready = true;
		return true;
	}

	// GlowFlight.valid: unpack's checks, Life._state_error(state, true), then valid's own bounds, in their order.
	static bool glow_values_valid(const double *v, int64_t n, const GlowValidity &g) {
		if (n < 19) return false;
		for (int64_t i = 0; i < n; ++i) {
			if (!std::isfinite(v[i])) return false;
		}
		if (!(v[7] == 0.0 || v[7] == 1.0) || v[8] != std::floor(v[8]) || v[8] < 0.0 || v[8] >= 7.0) return false;
		if (!g.family_ok) return false;
		const int64_t opportunities = static_cast<int64_t>(v[9]);
		const int64_t fires = static_cast<int64_t>(v[10]);
		if (opportunities < 0 || fires < 0 || fires > opportunities) return false;
		if (v[11] < 0.0 || v[11] >= 1.0) return false;
		if (v[2] <= 0.0 || v[6] < 0.0) return false;
		if (v[1] < 0.0 || v[5] < 0.0 || v[3] < 0.0 || v[3] > 1.0 || v[4] < 0.0 || v[4] > 1.0) return false;
		if (v[0] < 0.0 || v[0] > g.max_rpm.v || v[1] > g.total_capacity.v || v[12] < 0.0 || v[12] > 2.8) return false;
		const nk::R line = v[17];
		const nk::R main = nk::R(v[1]) - line;
		const nk::R line_capacity = g.has_line ? g.line_capacity : nk::R(0.0);
		if (!nk::is_finite(line) || line.v < 0.0 || line.v > line_capacity.v || main.v < 0.0 || main.v > g.capacity.v ||
				v[18] != std::floor(v[18]) || v[18] < 0.0 || v[18] > 2.0) return false;
		const nk::R residue = g.has_line ?
			nk::R(4.0) * nk::R(nk::kFloat64Epsilon) * nk::maxf(nk::absf(nk::R(v[1])), nk::absf(line)) : nk::R(0.0);
		if (main.v < g.unusable.v && (g.unusable - main).v > residue.v) return false;
		if (!g.has_line && (line.v != 0.0 || v[18] == 2.0)) return false;
		if (v[18] == 2.0 && line.v <= 0.0) return false;
		const int64_t mode = static_cast<int64_t>(v[18]);
		if (mode == 1 && main.v <= g.unusable.v) return false;
		if (mode == 0 && v[7] == 1.0) return false;
		if (v[6] < 0.0 || v[6] >= g.cycle.v || v[9] != std::floor(v[9]) || v[10] != std::floor(v[10])) return false;
		return true;
	}

	int64_t stage_glow_mass_check(const PackedFloat64Array &values, bool with_mass) {
		++glow_mass_calls_;
		if (heli_stage_ready_ || !stage_ready_ || !stage_.glow.ready || !glow_validity_.ready) return -1;
		const double *v = values.ptr();
		const int64_t n = values.size();
		if (n < 19) return 0;
		if (!with_mass) return glow_values_valid(v, n, glow_validity_) ? 1 : 0;
		// GlowFlight.mass_context: valid, the store bounds, then properties(total, line).ok.
		const nk::R total = v[1];
		const nk::R line = v[17];
		const nk::R main = total - line;
		const nk::R line_capacity = glow_validity_.has_line ? glow_validity_.line_capacity : nk::R(0.0);
		if (!glow_values_valid(v, n, glow_validity_) || !nk::is_finite(total) || !nk::is_finite(line) || total.v < 0.0 ||
				line.v < 0.0 || line.v > line_capacity.v || main.v < 0.0 || main.v > glow_validity_.capacity.v ||
				total.v > glow_validity_.total_capacity.v || (!glow_validity_.has_line && line.v != 0.0)) return 0;
		return nk::glow_raw_mass(stage_.glow, total, line).ok ? 1 : 0;
	}

	Dictionary tick_stats() const {
		Dictionary out;
		out["calls"] = tick_calls_;
		out["glow_mass_calls"] = glow_mass_calls_;
		out["terminal_calls"] = terminal_calls_;
		out["terminal_quiet"] = terminal_quiet_;
		out["hull_rows_calls"] = hull_rows_calls_;
		out["hull_rows_answers"] = hull_rows_answers_;
		out["answers"] = tick_answers_;
		out["faults"] = tick_faults_;
		out["glow_firing_calls"] = glow_firing_calls_;
		out["glow_firing_answers"] = glow_firing_answers_;
		out["substep_answers"] = substep_answers_;
		out["substep_refined"] = substep_refined_;
		out["rotor_answers"] = rotor_answers_;
		out["rotor_calls"] = rotor_calls_;
		out["electric_plan_answers"] = electric_answers_;
		out["electric_plan_calls"] = electric_calls_;
		out["electric_plan_pieces"] = electric_pieces_;
		out["glow_plan_ticks"] = glow_plan_ticks_;
		out["glow_plan_answers"] = glow_plan_answers_;
		out["glow_plan_calls"] = glow_plan_calls_;
		out["glow_plan_fetches"] = glow_plan_fetches_;
		out["glow_steady_flagged"] = glow_steady_flagged_;
		out["glow_steady_read"] = glow_steady_read_;
		out["glow_engine_off_ticks"] = glow_engine_off_ticks_;
		out["glow_engine_off_answers"] = glow_engine_off_answers_;
		return out;
	}

	Dictionary stage_stats() const {
		Dictionary out;
		out["stage_calls"] = stage_calls_;
		out["context_calls"] = context_calls_;
		out["stage_ns"] = stage_ns_;
		out["timing"] = stage_timing_;
		return out;
	}

	void reset_stage_stats(bool timing) {
		if (rejection_diagnostics_enabled_) clear_stage_rejection();
		stage_calls_ = 0;
		context_calls_ = 0;
		stage_ns_ = 0.0;
		stage_timing_ = timing;
	}

	// NK-10: the cost ledger's per-method rows (nk_method_timing.hpp), columnar, in nk::kTimedNames order.
	Dictionary method_stats() const {
		PackedStringArray names;
		godot::PackedInt64Array calls, total_ns, max_ns, callback_ns, engine_ns, nested_ns;
		for (std::size_t i = 0; i < nk::kTimedCount; ++i) {
			const nk::MethodRow &row = method_timer_.rows[i];
			names.push_back(String(nk::kTimedNames[i]));
			calls.push_back(static_cast<int64_t>(row.calls));
			total_ns.push_back(static_cast<int64_t>(method_timer_.ns(row.total)));
			max_ns.push_back(static_cast<int64_t>(method_timer_.ns(row.max)));
			callback_ns.push_back(static_cast<int64_t>(method_timer_.ns(row.callback)));
			engine_ns.push_back(static_cast<int64_t>(method_timer_.ns(row.engine)));
			nested_ns.push_back(static_cast<int64_t>(method_timer_.ns(row.nested)));
		}
		Dictionary out;
		out["enabled"] = method_timer_.enabled;
		out["names"] = names;
		out["calls"] = calls;
		out["total_ns"] = total_ns;
		out["max_ns"] = max_ns;
		out["callback_ns"] = callback_ns;
		out["engine_ns"] = engine_ns;
		out["nested_ns"] = nested_ns;
		out["overflow"] = static_cast<int64_t>(method_timer_.overflow);
		return out;
	}

	// NK-10: clears every row; `enabled` switches timing on or off. Results are identical either way.
	void reset_method_stats(bool enabled) {
		method_timer_.reset(enabled);
	}

#ifdef NK_ALLOC_PROBE
	// NK-13 diagnostic build only (nk_alloc_probe.hpp): clears the process-wide allocation counts; `enabled` counts the
	// timed methods called on this thread from now on.
	void alloc_probe_reset(bool enabled) {
		static_assert(nk::kTimedCount <= static_cast<std::size_t>(nk::alloc_probe::kMaxRows), "one probe row per timed method");
		nk::alloc_probe::reset(enabled, static_cast<int>(nk::Timed::kIntegrateTick));
	}

	// {format, enabled, engine_slots, godot_cpp_hooked, overflow, unbalanced, methods: {name: {calls, cpp, godot_cpp,
	// engine, outside_cpp, outside_godot_cpp, outside_engine}} for each called method, phases: {phase: {cpp, godot_cpp,
	// engine}} of integrate_tick's own allocations}. Building the report is not counted (no timed method is open).
	Dictionary alloc_probe_stats() const {
		namespace ap = nk::alloc_probe;
		const ap::State &s = ap::g_state;
		Dictionary methods;
		for (std::size_t i = 0; i < nk::kTimedCount; ++i) {
			const ap::Row &row = s.rows[i];
			if (row.calls == 0) continue;
			Dictionary entry;
			entry["calls"] = static_cast<int64_t>(row.calls);
			for (int k = 0; k < ap::kSourceCount; ++k) {
				entry[String(ap::kSourceNames[k])] = static_cast<int64_t>(row.self[k]);
				entry[String("outside_") + String(ap::kSourceNames[k])] = static_cast<int64_t>(row.outside[k]);
			}
			methods[String(nk::kTimedNames[i])] = entry;
		}
		Dictionary phases;
		for (int p = 0; p < ap::kPhaseCount; ++p) {
			Dictionary entry;
			for (int k = 0; k < ap::kSourceCount; ++k) entry[String(ap::kSourceNames[k])] = static_cast<int64_t>(s.phases[p][k]);
			phases[String(ap::kPhaseNames[p])] = entry;
		}
		Dictionary out;
		out["format"] = "openrc-nk13-alloc-probe v1";
		out["enabled"] = s.enabled;
		out["engine_slots"] = s.engine_slots;
		out["godot_cpp_hooked"] = s.godot_cpp_hooked;
		out["overflow"] = s.overflow;
		out["unbalanced"] = s.unbalanced;
		out["methods"] = methods;
		out["phases"] = phases;
		return out;
	}
#endif

	// NK-10: the binding of a timed method (NK_TIMED). Off: one predictable branch, then the unchanged method through
	// the out-of-line nk_call, so neither the binding nor the timing path inlines the method's body. On: the cold path
	// opens the method's scope. Direct C++ calls of the method bypass this and are not timed.
	template <auto Method, typename R, typename... A>
	[[gnu::noinline]] R nk_call(A... args) {
		return (this->*Method)(args...);
	}
	template <auto Method, typename R, typename... A>
	[[gnu::noinline]] R nk_call_const(A... args) const {
		return (this->*Method)(args...);
	}
	template <nk::Timed Id, auto Method, typename R, typename... A>
	R nk_timed(A... args) {
#ifdef NK_ALLOC_PROBE
		const nk::alloc_probe::Scope probe(static_cast<int>(Id));
#endif
		if (__builtin_expect(method_timer_.enabled, false)) return nk_timed_on<Id, Method, R, A...>(args...);
		return nk_call<Method, R, A...>(args...);
	}
	template <nk::Timed Id, auto Method, typename R, typename... A>
	[[gnu::noinline, gnu::cold]] R nk_timed_on(A... args) {
		const nk::MethodScope scope(method_timer_, Id);
		return nk_call<Method, R, A...>(args...);
	}
	template <nk::Timed Id, auto Method, typename R, typename... A>
	R nk_timed_const(A... args) const {
#ifdef NK_ALLOC_PROBE
		const nk::alloc_probe::Scope probe(static_cast<int>(Id));
#endif
		if (__builtin_expect(method_timer_.enabled, false)) return nk_timed_const_on<Id, Method, R, A...>(args...);
		return nk_call_const<Method, R, A...>(args...);
	}
	template <nk::Timed Id, auto Method, typename R, typename... A>
	[[gnu::noinline, gnu::cold]] R nk_timed_const_on(A... args) const {
		const nk::MethodScope scope(method_timer_, Id);
		return nk_call_const<Method, R, A...>(args...);
	}
	template <typename R, typename... A>
	using NkMethod = R (OpenRCNativeKernel::*)(A...);
	template <typename R, typename... A>
	using NkConstMethod = R (OpenRCNativeKernel::*)(A...) const;
	template <nk::Timed Id, auto Method, typename R, typename... A>
	static constexpr NkMethod<R, A...> nk_timed_bind(NkMethod<R, A...>) {
		return &OpenRCNativeKernel::nk_timed<Id, Method, R, A...>;
	}
	template <nk::Timed Id, auto Method, typename R, typename... A>
	static constexpr NkConstMethod<R, A...> nk_timed_bind(NkConstMethod<R, A...>) {
		return &OpenRCNativeKernel::nk_timed_const<Id, Method, R, A...>;
	}

	// Dynamics.loads_from_air's propeller part: Propulsion.stage_air_velocity (gasoline) then Propulsion.loads.
	PackedFloat64Array prop_component(const PackedFloat64Array &s, const PackedFloat64Array &wind, double rho, double rpm) const {
		if (!stage_ready_ || stage_.propulsion_absent || !read_state(s) || wind.size() != 3) {
			return PackedFloat64Array();
		}
		nk::R state[kStateSize];
		nk::R wind_ned[3];
		load(s, state);
		load(wind, wind_ned);
		const nk::Air air = nk::air_compute(state, wind_ned, rho);
		if (!nk::is_finite(air.v[0]) || !nk::is_finite(air.v[1]) || !nk::is_finite(air.v[2])) {
			const nk::R invalid[6] = {nk::kNan, nk::kNan, nk::kNan, nk::kNan, nk::kNan, nk::kNan};
			return pack(invalid, 6);
		}
		const auto flow = nk::prop_stage_air_velocity(state, air.v, stage_.prop, false);
		if (!flow.ok) return PackedFloat64Array();
		const std::array<nk::R, 6> loads = nk::prop_loads(flow.velocity.data(), rpm, stage_.prop, rho);
		return pack(loads.data(), 6);
	}

	PackedFloat64Array hull_component(const PackedFloat64Array &s) const {
		if (!stage_ready_ || !read_state(s)) {
			return PackedFloat64Array();
		}
		nk::R state[kStateSize];
		load(s, state);
		std::array<nk::R, 6> loads;
		if (!nk::hull_loads(state, stage_.hull, loads)) {
			return PackedFloat64Array();
		}
		return pack(loads.data(), 6);
	}

	// NK-6h/6i: the geometry half of a quiet HullContact.terminal_at_properties: both states pass its input and
	// attitude checks, and every hull point is out of reach, above ground or already touching before the tick, with
	// none lake-covered or past the crash depth. The caller has checked the properties.
	int64_t terminal_geometry_quiet(const PackedFloat64Array &previous, const PackedFloat64Array &s, double crash_depth) {
		// terminal_at_properties' input checks.
		nk::R before[kStateSize];
		nk::R now[kStateSize];
		load(previous, before);
		load(s, now);
		for (int i = 0; i < kStateSize; ++i) if (!nk::is_finite(before[i]) || !nk::is_finite(now[i])) return 0;
		const nk::R q_norm = before[6] * before[6] + before[7] * before[7] + before[8] * before[8] + before[9] * before[9];
		if (!nk::is_finite(q_norm) || nk::absf(q_norm - 1.0).v > 1.0e-9) return 0;
		const nk::HullPrepared &hull = stage_.hull;
		if ((-now[2]).v > hull.reach.v) {
			++terminal_quiet_;
			return 1;
		}
		const nk::R dn[3] = {2.0 * (now[7] * now[9] - now[6] * now[8]), 2.0 * (now[8] * now[9] + now[6] * now[7]),
			1.0 - 2.0 * (now[7] * now[7] + now[8] * now[8])};
		const nk::R db[3] = {2.0 * (before[7] * before[9] - before[6] * before[8]), 2.0 * (before[8] * before[9] + before[6] * before[7]),
			1.0 - 2.0 * (before[7] * before[7] + before[8] * before[8])};
		const bool lake_sampled = hull.lake.present && !nk::hull_clear_of_lake(now, hull);
		const int count = static_cast<int>(hull.points.size() / 3);
		for (int i = 0; i < count; ++i) {
			const nk::R *r = &hull.points[static_cast<size_t>(i) * 3];
			const nk::R depth = now[2] + dn[0] * r[0] + dn[1] * r[1] + dn[2] * r[2];
			if (lake_sampled) {
				const std::array<nk::R, 3> rotated = nk::q_rotate3(now + 6, r);
				const std::array<nk::R, 3> point = {now[0] + rotated[0], now[1] + rotated[1], now[2] + rotated[2]};
				if (depth.v <= 0.0 && point[2].v <= 0.0) continue;
				if (nk::hull_lake_sample(hull, point).covered) return 0; // the lake's own terminal candidate
			}
			if (depth.v <= 0.0) continue;
			if (depth.v > crash_depth) return 0;
			const nk::R depth_before = before[2] + db[0] * r[0] + db[1] * r[1] + db[2] * r[2];
			if (depth_before.v > 0.0) continue;
			return 0; // a new penetration: the reference grades its impact energy
		}
		++terminal_quiet_;
		return 1;
	}

	// NK-6l: the crash depth of the session's hull (HullContact.crash_depth of FlightSession._hull_contact) for the
	// pre-tick guard's hull checks. Each installation prepares its own.
	bool prepare_hull_guard(double crash_depth) {
		hull_guard_ready_ = stage_ready_ && !heli_stage_ready_ && stage_.hull.present && std::isfinite(crash_depth);
		hull_guard_crash_depth_ = crash_depth;
		return hull_guard_ready_;
	}

	// NK-6l: the pre-tick guard's hull checks on the stage's hull. Bit 1: HullContact.terminal(previous, s, hull) must
	// return no event (terminal_geometry_quiet: no point newly penetrates, lies deeper than the crash depth or meets
	// the lake). Bit 2: HullContact.contacts(previous, s, hull) must return no contact (above the reach, or the lake
	// out of reach and every point at or above the datum). 0: the reference answers both.
	int64_t stage_hull_guard(const PackedFloat64Array &previous, const PackedFloat64Array &s) {
		if (!hull_guard_ready_ || heli_stage_ready_ || !stage_ready_ || !stage_.hull.present || !read_state(previous) ||
				!read_state(s)) return 0;
		int64_t bits = terminal_geometry_quiet(previous, s, hull_guard_crash_depth_) == 1 ? 1 : 0;
		nk::R now[kStateSize];
		load(s, now);
		for (int i = 0; i < 10; ++i) {
			if (!nk::is_finite(now[i])) return bits;
		}
		const nk::HullPrepared &hull = stage_.hull;
		if ((-now[2]).v > hull.reach.v) return bits | 2;
		const bool lake_sampled = hull.lake.present && !nk::hull_clear_of_lake(now, hull);
		const nk::R dn[3] = {2.0 * (now[7] * now[9] - now[6] * now[8]), 2.0 * (now[8] * now[9] + now[6] * now[7]),
			1.0 - 2.0 * (now[7] * now[7] + now[8] * now[8])};
		const int count = static_cast<int>(hull.points.size() / 3);
		for (int i = 0; i < count; ++i) {
			const nk::R *r = &hull.points[static_cast<size_t>(i) * 3];
			const nk::R depth = now[2] + dn[0] * r[0] + dn[1] * r[1] + dn[2] * r[2];
			if (!(depth.v <= 0.0)) return bits;
			// HullContact.contacts uses a separately rounded rotation at lake
			// points. Both heights must clear the datum to prove no contact.
			if (lake_sampled && !((now[2] + nk::q_rotate3(now + 6, r)[2]).v <= 0.0)) return bits;
		}
		return bits | 2;
	}

	// NK-6h: the session's hull crash depth (HullContact.crash_depth of its live geometry) and whether its fuel
	// sample (FuelSample.build) accepts every in-range liquid amount, from the installation. The configuration guard
	// refuses a tick after a later change.
	bool prepare_liquid_terminal(double crash_depth, bool sample_static_ok) {
		liquid_terminal_ready_ = stage_ready_ && !heli_stage_ready_ && stage_.liquid.ready && stage_.hull.present &&
			stage_.hull.stiffness.empty() && std::isfinite(crash_depth) && sample_static_ok;
		liquid_terminal_crash_depth_ = crash_depth;
		return liquid_terminal_ready_;
	}

	// NK-6t: LiquidFlight.valid(owner, values) (not a trial) from the prepared liquid stage: 1 or 0 as the reference
	// decides, -1 to use the reference. index is the session's liquid store index (_liquid_index()).
	int64_t stage_liquid_store_valid(const PackedFloat64Array &values, int64_t index) const {
		if (heli_stage_ready_ || !stage_ready_ || !stage_.liquid.ready) return -1;
		if (index < 0 || values.size() != index + 2) return 0;
		const double *v = values.ptr();
		for (int64_t i = 0; i < values.size(); ++i) {
			if (!std::isfinite(v[i])) return 0;
		}
		const double usable = v[index];
		const double latch = v[index + 1];
		const nk::R limit = stage_.liquid.capacity_kg - stage_.liquid.unusable_kg;
		return ((latch == 0.0 || latch == 1.0) && usable >= 0.0 && usable <= limit.v && (usable != 0.0 || latch == 0.0)) ? 1 : 0;
	}

	// NK-6h: 1 when HullContact.terminal_at_properties(previous, s, live hull, the liquid contact sample at fraction 0)
	// must answer {ok, no event}: the sample's properties are valid (the stage's own live mass for that store), the
	// inputs pass its checks, and no hull point newly penetrates, lies deeper than the crash depth or meets the lake.
	// 0 where the reference must evaluate. usable_before is the start store's usable fuel coordinate.
	int64_t stage_liquid_terminal_quiet(const PackedFloat64Array &previous, const PackedFloat64Array &s, double usable_before) {
		++terminal_calls_;
		if (!liquid_terminal_ready_ || heli_stage_ready_ || !stage_ready_ || !stage_.liquid.ready || !stage_.hull.present ||
				!stage_.hull.stiffness.empty() || !read_state(previous) || !read_state(s)) return 0;
		const nk::LiquidStageModel &liquid = stage_.liquid;
		const nk::R usable = usable_before;
		if (!nk::is_finite(usable) || usable.v < 0.0 || usable.v > (liquid.capacity_kg - liquid.unusable_kg).v) return 0;
		// LiquidFlight.contact_sampler at fraction 0: Liquid.properties of the clamped onboard store, as the stage does.
		const nk::R onboard = nk::liquid_trial_onboard_mass(usable, liquid.unusable_kg, liquid.capacity_kg);
		const nk::R inventory_usable = nk::liquid_inventory_usable_mass(onboard, liquid.unusable_kg, liquid.capacity_kg);
		const size_t resource_count = liquid.mass.resources.size();
		if (resource_count == 0 || static_cast<size_t>(liquid.bound_index) >= resource_count) return 0;
		terminal_amounts_.resize(resource_count);
		for (size_t i = 0; i < resource_count; ++i) terminal_amounts_[i] = liquid.mass.resources[i].reference_kg;
		terminal_amounts_[static_cast<size_t>(liquid.bound_index)] = inventory_usable;
		const nk::LiquidMassProperties p = nk::liquid_mass_evaluate(liquid.mass, terminal_amounts_.data(), static_cast<int>(resource_count));
		if (!p.ok || nk::live_hull_properties_error(p)[0] != '\0') return 0;
		return terminal_geometry_quiet(previous, s, liquid_terminal_crash_depth_);
	}

	// NK-6i: the glow counterpart of prepare_liquid_terminal. stores: [capacity_kg, unusable_kg] of the contact sample's
	// tanks in its order (the main tank, then the feed line when installed); sample_static_ok: FuelSample.build accepts
	// those tanks at both ends of each store's range.
	bool prepare_glow_terminal(double crash_depth, const PackedFloat64Array &stores, bool sample_static_ok) {
		glow_terminal_ready_ = stage_ready_ && !heli_stage_ready_ && stage_.glow.ready && stage_.hull.present &&
			stage_.hull.stiffness.empty() && std::isfinite(crash_depth) && sample_static_ok &&
			(stores.size() == 2 || stores.size() == 4);
		glow_terminal_crash_depth_ = crash_depth;
		glow_terminal_stores_.clear();
		for (int64_t i = 0; glow_terminal_ready_ && i < stores.size(); ++i) {
			if (!std::isfinite(stores[i])) glow_terminal_ready_ = false;
			glow_terminal_stores_.push_back(stores[i]);
		}
		return glow_terminal_ready_;
	}

	// NK-6i: 1 when HullContact.terminal_at_properties for the glow contact sample at fraction 0 must answer
	// {ok, no event}: GlowFlight.properties(total, line) from the prepared glow mass is valid, FuelSample.build accepts
	// the main (total - line) and line amounts, and the geometry is quiet. 0 where the reference must evaluate.
	int64_t stage_glow_terminal_quiet(const PackedFloat64Array &previous, const PackedFloat64Array &s, double total,
			double line) {
		++terminal_calls_;
		if (!glow_terminal_ready_ || heli_stage_ready_ || !stage_ready_ || !stage_.glow.ready || !stage_.hull.present ||
				!stage_.hull.stiffness.empty() || !read_state(previous) || !read_state(s)) return 0;
		const nk::R total_r = total;
		const nk::R line_r = line;
		if (!nk::is_finite(total_r) || !nk::is_finite(line_r)) return 0;
		// FuelSample.build's amount checks for {main: total - line, line: line}.
		const nk::R amounts[2] = {total_r - line_r, line_r};
		const int stores = static_cast<int>(glow_terminal_stores_.size() / 2);
		if (stores == 1 && line_r.v != 0.0) return 0; // no feed line store: the sample records the main tank only
		for (int k = 0; k < stores; ++k) {
			const double capacity = glow_terminal_stores_[static_cast<size_t>(2 * k)];
			const double unusable = glow_terminal_stores_[static_cast<size_t>(2 * k + 1)];
			const double amount = amounts[k].v;
			const double tolerance = capacity * 1.0e-9;
			if (!std::isfinite(amount) || amount < 0.0 || capacity - amount < -tolerance || amount - unusable < -tolerance) {
				return 0;
			}
		}
		const nk::LiquidMassProperties p = nk::glow_raw_mass(stage_.glow, total_r, line_r);
		if (!p.ok || nk::live_hull_properties_error(p)[0] != '\0') return 0;
		return terminal_geometry_quiet(previous, s, glow_terminal_crash_depth_);
	}

	// NK-6f: the GP-19 endpoint diagnostics of HullContact.loads (properties empty: the prepared hull) or
	// loads_at_properties (properties = [ok, mass, cg x3, inertia x6, inverse x6]: the geometry-only live hull) for the
	// session's hull-scrape observation. Returns [1, n, then n x (index, f_up, f_n, f_e, vn, ve)], the reference's own
	// values, or [0] where the reference must answer: a lake-covered sample (its structured diagnostics are
	// unavailable), a refused live sample, or a hull of the other kind.
	PackedFloat64Array stage_hull_scrape_rows(const PackedFloat64Array &s, const PackedFloat64Array &properties) {
		++hull_rows_calls_;
		PackedFloat64Array refuse;
		refuse.push_back(0.0);
		if (heli_stage_ready_ || !stage_ready_ || !read_state(s) || !stage_.hull.present) return refuse;
		const bool live = !properties.is_empty();
		if (live != stage_.hull.stiffness.empty() || (live && properties.size() != 17)) return refuse;
		nk::R state[kStateSize];
		load(s, state);
		hull_diagnostics_.rows.clear();
		hull_diagnostics_.covered = false;
		if (live) {
			const double *v = properties.ptr();
			nk::LiquidMassProperties p;
			p.ok = v[0] != 0.0;
			p.mass_kg = v[1];
			for (int i = 0; i < 3; ++i) p.cg[static_cast<size_t>(i)] = v[2 + i];
			for (int i = 0; i < 6; ++i) {
				p.inertia[static_cast<size_t>(i)] = v[5 + i];
				p.inverse[static_cast<size_t>(i)] = v[11 + i];
			}
			if (!nk::hull_loads_at_properties(state, stage_.hull, p, &hull_diagnostics_, &stage_scratch_.hull).ok) return refuse;
		} else {
			std::array<nk::R, 6> loads;
			nk::hull_loads(state, stage_.hull, loads, &hull_diagnostics_, &stage_scratch_.hull);
		}
		if (hull_diagnostics_.covered) return refuse;
		hull_rows_scratch_.clear();
		hull_rows_scratch_.push_back(1.0);
		hull_rows_scratch_.push_back(static_cast<double>(hull_diagnostics_.rows.size()));
		for (const nk::HullRow &row : hull_diagnostics_.rows) {
			hull_rows_scratch_.push_back(static_cast<double>(row.index));
			hull_rows_scratch_.push_back(row.f_up);
			hull_rows_scratch_.push_back(row.f_n);
			hull_rows_scratch_.push_back(row.f_e);
			hull_rows_scratch_.push_back(row.vn);
			hull_rows_scratch_.push_back(row.ve);
		}
		++hull_rows_answers_;
		return pack(hull_rows_scratch_);
	}

	// FlightSession._ground_evaluation with the current tick context's aux.
	Dictionary ground_component(const PackedFloat64Array &s, const PackedFloat64Array &values) const {
		Dictionary out;
		if (!stage_ready_ || !tick_.ready || !read_state(s) ||
				values.size() != int64_t(stage_.layout.wheel_index) + stage_.layout.wheel_count) {
			out["ok"] = false;
			return out;
		}
		nk::R state[kStateSize];
		load(s, state);
		for (int64_t i = 0; i < values.size(); ++i) {
			continuous_scratch_[static_cast<size_t>(i)] = values[i];
		}
		std::array<nk::R, 6> loads{};
		bool has_loads = false;
		std::vector<nk::R> rates;
		nk::StageScratch scratch; // a component call, not the tick: its own storage
		const bool ok = nk::stage_ground(state, stage_, tick_, continuous_scratch_.data(), static_cast<int>(values.size()), loads, has_loads, rates,
			scratch);
		out["ok"] = ok;
		if (ok) {
			out["loads"] = has_loads ? pack(loads.data(), 6) : PackedFloat64Array();
			out["derivative"] = pack(rates);
		}
		return out;
	}

	double ground_up_component(const PackedFloat64Array &s) const {
		if (!stage_ready_ || !read_state(s)) {
			return nk::kNan;
		}
		nk::R state[kStateSize];
		load(s, state);
		return nk::stage_ground_up(state, stage_).v;
	}

	double bench_aero(const PackedFloat64Array &s, const PackedFloat64Array &wind, double rho, const PackedFloat64Array &d,
			double downwash_cl, double ground_up, int iterations) const {
		nk::Deflections deflections;
		if (!aero_ready_ || !read_state(s) || wind.size() != 3 || !read_deflections(d, deflections) || iterations < 1) {
			return nk::kNan;
		}
		double sink = 0.0;
		const auto start = std::chrono::steady_clock::now();
		for (int i = 0; i < iterations; ++i) {
			nk::R state[kStateSize];
			nk::R wind_ned[3];
			load(s, state);
			load(wind, wind_ned);
			const nk::Air air = nk::air_compute(state, wind_ned, rho);
			const nk::Loads loads = nk::aero_loads(state, air, deflections, aero_, rho, downwash_cl, ground_up);
			sink += loads[0].v;
		}
		const auto end = std::chrono::steady_clock::now();
		volatile double keep = sink;
		(void)keep;
		return std::chrono::duration<double, std::nano>(end - start).count() / iterations;
	}

private:
	// NK-10: per-method timing (nk_method_timing.hpp). Declared last so that no existing member moves; some timed
	// methods are const. Main thread only.
	mutable nk::MethodTimer method_timer_;
};

void register_openrc_native_ambient();
void register_openrc_native_fireflies();
void register_openrc_native_toy_drop();
void register_openrc_native_firework_motion();

void initialize_openrc_native_kernel(godot::ModuleInitializationLevel level) {
	if (level == godot::MODULE_INITIALIZATION_LEVEL_SCENE) {
		register_openrc_native_ambient();
		register_openrc_native_fireflies();
		register_openrc_native_toy_drop();
		register_openrc_native_firework_motion();
		godot::ClassDB::register_class<OpenRCNativePointSampler>();
		godot::ClassDB::register_class<OpenRCNativeKernel>();
	}
}

void uninitialize_openrc_native_kernel(godot::ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT openrc_native_kernel_library_init(
		GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
		GDExtensionInitialization *initialization) {
	godot::GDExtensionBinding::InitObject init_object(get_proc_address, library, initialization);
	init_object.register_initializer(initialize_openrc_native_kernel);
	init_object.register_terminator(uninitialize_openrc_native_kernel);
	init_object.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_object.init();
}
