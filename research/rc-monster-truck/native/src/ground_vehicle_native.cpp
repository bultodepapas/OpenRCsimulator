// SPDX-License-Identifier: MIT
// Copyright (c) 2026 OpenRCsimulator contributors

#include "ground_vehicle_step.hpp"
#include "nitro_step.hpp"
#include "airfield_geometry.hpp"
#include "surface_transport.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/classes/os.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <algorithm>
#include <array>
#include <cstdint>
#include <limits>
#include <string>
#include <vector>

namespace {

using openrc::ground_vehicle::BodyState;
using openrc::ground_vehicle::Controls;
using openrc::ground_vehicle::NitroEngine;
using openrc::ground_vehicle::EvalResult;
using openrc::ground_vehicle::Model;
using openrc::ground_vehicle::Surface;
using openrc::ground_vehicle::Vec3;

constexpr const char *kBackendVersion = "openrc-ground-vehicle-native-evaluate-v3";
constexpr const char *kSolverVersion = "openrc-ground-vehicle-dynamics-rk4-v9";
constexpr int64_t kAbiVersion = 1;
constexpr int64_t kStateSize = 31;
constexpr int64_t kMaximumHullProbes = 64;
using AirfieldIds = std::array<godot::String, 2 * openrc::airfield_geometry::kMaximumFeaturesPerGroup>;

godot::Variant lookup(const godot::Dictionary &dictionary, const char *key) {
	return dictionary.get(godot::StringName(key), godot::Variant());
}

bool read_number(const godot::Dictionary &dictionary, const char *key, double &out) {
	const godot::Variant value = lookup(dictionary, key);
	if (value.get_type() != godot::Variant::FLOAT && value.get_type() != godot::Variant::INT) return false;
	out = static_cast<double>(value);
	return std::isfinite(out);
}

// RCV-52 grassed relief. All four keys arrive together; bounds and stacking
// limits belong to AirfieldTrack.valid, which admits every session track.
bool read_earthworks(const godot::Dictionary &dictionary, openrc::airfield_geometry::Track &track) {
	using namespace openrc::airfield_geometry;
	if (!dictionary.has("berm_back_m") && !dictionary.has("mounds") &&
			!dictionary.has("relief_margin_m") && !dictionary.has("mound_cap_m")) return true;
	double cap = 0.0;
	if (!track.figure_eight || !read_number(dictionary, "berm_back_m", track.berm_back) ||
			!read_number(dictionary, "relief_margin_m", track.relief_margin) ||
			!read_number(dictionary, "mound_cap_m", cap) ||
			track.berm_back < track.shoulder || track.berm_back > 6.0 ||
			track.relief_margin < track.berm_back || track.relief_margin > 8.0 || cap < 0.0 || cap > 3.0) return false;
	track.mound_cap = cap;
	const godot::Variant value = lookup(dictionary, "mounds");
	if (value.get_type() != godot::Variant::ARRAY) return false;
	const godot::Array mounds = static_cast<godot::Array>(value);
	if (mounds.size() > static_cast<int64_t>(kMaximumMounds)) return false;
	for (int64_t index = 0; index < mounds.size(); ++index) {
		const godot::Variant entry = mounds[index];
		if (entry.get_type() != godot::Variant::DICTIONARY) return false;
		const godot::Dictionary item = static_cast<godot::Dictionary>(entry);
		Mound &mound = track.mounds[track.mound_count];
		if (!read_number(item, "north_m", mound.north) || !read_number(item, "east_m", mound.east) ||
				!read_number(item, "height_m", mound.height) || !read_number(item, "along_m", mound.along) ||
				!read_number(item, "across_m", mound.across) || !read_number(item, "dir_north", mound.axis_north) ||
				!read_number(item, "dir_east", mound.axis_east) ||
				mound.height <= 0.0 || mound.height > 2.0 || mound.across < 0.5 ||
				mound.along < mound.across || mound.along > 8.0 ||
				std::fabs(mound.axis_north * mound.axis_north + mound.axis_east * mound.axis_east - 1.0) > 1.0e-9) return false;
		++track.mound_count;
	}
	track.sculpted = true;
	return true;
}

// Only decode geometry fields. Track metadata, walls and spawns are handled by
// their existing callers; an unsupported shape falls back to the reference.
bool read_airfield_track(const godot::Dictionary &dictionary, openrc::airfield_geometry::Track &track,
		AirfieldIds &ids) {
	using namespace openrc::airfield_geometry;
	if (dictionary.is_empty()) return true;
	track.present = true;
	if (!read_number(dictionary, "center_north_m", track.center_north) ||
			!read_number(dictionary, "center_east_m", track.center_east) ||
			!read_number(dictionary, "half_straight_m", track.length) ||
			!read_number(dictionary, "radius_m", track.radius) ||
			!read_number(dictionary, "lane_width_m", track.lane_width) ||
			!read_number(dictionary, "shoulder_m", track.shoulder) ||
			!read_number(dictionary, "pad_height_m", track.pad_height) ||
			!read_number(dictionary, "bank_height_m", track.bank_height) ||
			!read_number(dictionary, "technical_width_m", track.technical_width)) return false;
	for (double dimension : {track.length, track.radius, track.lane_width, track.shoulder, track.technical_width}) {
		if (dimension <= 0.0 || dimension > 100.0) return false;
	}
	if (dictionary.has("layout")) {
		const godot::Variant layout = lookup(dictionary, "layout");
		if (layout.get_type() != godot::Variant::STRING ||
				static_cast<godot::String>(layout) != "figure_eight_v1" || track.radius >= track.length) return false;
		// Match AirfieldTrack.valid: keep both arc shoulders clear of the crossing.
		const double margin = track.lane_width * 0.5 + track.shoulder;
		if (track.radius <= margin || track.radius * (track.radius + margin) > track.length * track.length) return false;
		track.figure_eight = true;
		track.sine = track.radius / track.length;
		track.cosine = std::sqrt(1.0 - track.sine * track.sine);
	}
	if (dictionary.has("east_lip_m") && (!track.figure_eight ||
			!read_number(dictionary, "east_lip_m", track.east_lip) ||
			track.east_lip < 0.0 || track.east_lip > 1.5)) return false;
	if (track.pad_height < 0.0 || track.pad_height > 0.2 ||
			track.bank_height < 0.0 || track.bank_height > 2.0) return false;
	const godot::Variant access_value = lookup(dictionary, "access");
	if (access_value.get_type() != godot::Variant::DICTIONARY) return false;
	const godot::Dictionary access = static_cast<godot::Dictionary>(access_value);
	if (!read_number(access, "north_min_m", track.access_north_min) ||
			!read_number(access, "north_max_m", track.access_north_max) ||
			!read_number(access, "east_m", track.access_east) ||
			!read_number(access, "width_m", track.access_width) ||
			track.access_north_min >= track.access_north_max || track.access_width <= 0.0) return false;
	for (const char *group_name : {"ramps", "rollers"}) {
		const godot::Variant group_value = lookup(dictionary, group_name);
		if (group_value.get_type() != godot::Variant::ARRAY) return false;
		const godot::Array group = static_cast<godot::Array>(group_value);
		if (group.size() > static_cast<int64_t>(kMaximumFeaturesPerGroup)) return false;
		for (int64_t index = 0; index < group.size(); ++index) {
			const godot::Variant value = group[index];
			if (value.get_type() != godot::Variant::DICTIONARY) return false;
			const godot::Dictionary item = static_cast<godot::Dictionary>(value);
			const godot::Variant id = lookup(item, "id");
			if (id.get_type() != godot::Variant::STRING) return false;
			ids[track.feature_count] = static_cast<godot::String>(id);
			if (ids[track.feature_count].is_empty()) return false;
			Feature &feature = track.features[track.feature_count];
			if (track.figure_eight && (!read_number(item, "diagonal", feature.diagonal) ||
					std::fabs(feature.diagonal) != 1.0)) return false;
			if (!read_number(item, "north_m", feature.north) ||
					!read_number(item, "east_m", feature.east) ||
					!read_number(item, "height_m", feature.height) ||
					!read_number(item, "approach_m", feature.approach) ||
					!read_number(item, "deck_m", feature.deck) ||
					!read_number(item, "descent_m", feature.descent) ||
					!read_number(item, "width_m", feature.width) ||
					feature.height < 0.0 || feature.height > 2.0 || feature.approach <= 0.0 ||
					feature.deck < 0.0 || feature.descent <= 0.0 || feature.width <= 0.0) return false;
			++track.feature_count;
		}
	}
	return read_earthworks(dictionary, track);
}

bool read_airfield_coordinates(const godot::Variant &north_value, const godot::Variant &east_value,
		double &north, double &east) {
	if ((north_value.get_type() != godot::Variant::FLOAT && north_value.get_type() != godot::Variant::INT) ||
			(east_value.get_type() != godot::Variant::FLOAT && east_value.get_type() != godot::Variant::INT)) return false;
	north = static_cast<double>(north_value);
	east = static_cast<double>(east_value);
	return std::isfinite(north) && std::isfinite(east);
}

bool read_airfield_geometry(const godot::Variant &surfaces_value, const godot::Variant &track_value,
		godot::PackedFloat64Array &surfaces, openrc::airfield_geometry::Track &track, AirfieldIds &ids) {
	using namespace openrc::airfield_geometry;
	if (surfaces_value.get_type() != godot::Variant::PACKED_FLOAT64_ARRAY ||
			track_value.get_type() != godot::Variant::DICTIONARY) return false;
	surfaces = static_cast<godot::PackedFloat64Array>(surfaces_value);
	if (!valid_surface_table(surfaces.ptr(), static_cast<std::size_t>(surfaces.size()))) return false;
	return read_airfield_track(static_cast<godot::Dictionary>(track_value), track, ids);
}

godot::String track_feature_id(const openrc::airfield_geometry::Overlay &overlay, const AirfieldIds &ids) {
	using openrc::airfield_geometry::FeatureId;
	godot::String feature_id;
	switch (overlay.feature) {
		case FeatureId::NONE: break;
		case FeatureId::DIRT_LOOP: feature_id = "dirt_loop"; break;
		case FeatureId::WALL_SLALOM: feature_id = "wall_slalom"; break;
		case FeatureId::ACCESS: feature_id = "access"; break;
		case FeatureId::BANKED_TURN: feature_id = "banked_turn"; break;
		case FeatureId::CUSTOM: feature_id = ids[overlay.custom_feature]; break;
	}
	return feature_id;
}

godot::Dictionary airfield_geometry_result(double north, double east, const double *values, std::size_t size,
		const openrc::airfield_geometry::Track &track, const AirfieldIds &ids) {
	using namespace openrc::airfield_geometry;
	// Use the same binary64 trigonometry as GroundTerrain. The Windows
	// editor and the MSVC-built extension can use different C runtimes.
	const auto base = sample_terrain(north, east, values, size,
			godot::UtilityFunctions::sin, godot::UtilityFunctions::cos);
	const Overlay overlay = sample_track(track, north, east);
	if (!std::isfinite(base[0]) || !std::isfinite(base[1]) || !std::isfinite(base[2]) ||
			!std::isfinite(overlay.height) || !std::isfinite(overlay.dn) || !std::isfinite(overlay.de) ||
			!std::isfinite(overlay.coverage)) return {};
	const auto feature_id = track_feature_id(overlay, ids);
	godot::Dictionary overlay_result;
	overlay_result["height_m"] = overlay.height;
	overlay_result["dn"] = overlay.dn;
	overlay_result["de"] = overlay.de;
	overlay_result["coverage"] = overlay.coverage;
	overlay_result["feature_id"] = feature_id;
	godot::Dictionary result;
	result["terrain"] = godot::PackedFloat64Array{base[0], base[1], base[2]};
	result["overlay"] = overlay_result;
	return result;
}

godot::Dictionary calculate_airfield_geometry(const godot::Variant &north_value, const godot::Variant &east_value,
		const godot::Variant &surfaces_value, const godot::Variant &track_value) {
	double north = 0.0;
	double east = 0.0;
	if (!read_airfield_coordinates(north_value, east_value, north, east)) return {};
	godot::PackedFloat64Array surfaces;
	openrc::airfield_geometry::Track track;
	AirfieldIds ids;
	if (!read_airfield_geometry(surfaces_value, track_value, surfaces, track, ids)) return {};
	return airfield_geometry_result(north, east, surfaces.ptr(), static_cast<std::size_t>(surfaces.size()), track, ids);
}

bool read_bool(const godot::Dictionary &dictionary, const char *key, bool &out) {
	const godot::Variant value = lookup(dictionary, key);
	if (value.get_type() != godot::Variant::BOOL) return false;
	out = static_cast<bool>(value);
	return true;
}

bool matches_text(const godot::Dictionary &dictionary, const char *key, const char *expected) {
	const godot::Variant value = lookup(dictionary, key);
	return value.get_type() == godot::Variant::STRING && static_cast<godot::String>(value) == expected;
}

bool matches_number(const godot::Dictionary &dictionary, const char *key, int64_t expected) {
	const godot::Variant value = lookup(dictionary, key);
	if (value.get_type() != godot::Variant::FLOAT && value.get_type() != godot::Variant::INT) return false;
	return static_cast<double>(value) == static_cast<double>(expected);
}

bool is_sha256(const godot::Variant &value) {
	if (value.get_type() != godot::Variant::STRING) return false;
	const godot::CharString text = static_cast<godot::String>(value).utf8();
	if (text.length() != 64) return false;
	for (int64_t i = 0; i < text.length(); ++i) {
		const char c = text[i];
		if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) return false;
	}
	return true;
}

bool read_float64_array(const godot::Dictionary &dictionary, const char *key,
		godot::PackedFloat64Array &out, std::string &error) {
	const godot::Variant value = lookup(dictionary, key);
	if (value.get_type() != godot::Variant::PACKED_FLOAT64_ARRAY) {
		error = std::string("Model field must be PackedFloat64Array: ") + key;
		return false;
	}
	out = static_cast<godot::PackedFloat64Array>(value);
	for (int64_t i = 0; i < out.size(); ++i) {
		if (!std::isfinite(out[i])) {
			error = std::string("Model array contains a non-finite value: ") + key;
			return false;
		}
	}
	return true;
}

bool read_model(const godot::Dictionary &dictionary, Model &model, std::string &error) {
#define READ_MODEL_SCALAR(field) \
	if (!read_number(dictionary, #field, model.field)) { \
		error = std::string("Missing or invalid model scalar: ") + #field; return false; \
	}
	READ_MODEL_SCALAR(sprung_mass_kg)
	READ_MODEL_SCALAR(unsprung_mass_kg)
	if (dictionary.has("drag_area_m2")) {
		READ_MODEL_SCALAR(drag_area_m2)
	}
	READ_MODEL_SCALAR(wheel_spin_inertia_kg_m2)
	READ_MODEL_SCALAR(gravity_m_per_s2)
	READ_MODEL_SCALAR(arm_inner_offset_m)
	READ_MODEL_SCALAR(arm_length_m)
	READ_MODEL_SCALAR(cg_height_above_chassis_datum_m)
	READ_MODEL_SCALAR(wheel_center_rest_below_chassis_datum_m)
	READ_MODEL_SCALAR(tire_radius_m)
	READ_MODEL_SCALAR(suspension_stiffness_n_per_m)
	READ_MODEL_SCALAR(suspension_damping_n_s_per_m)
	if (dictionary.has("steering_split_at_lock_rad")) {
		READ_MODEL_SCALAR(steering_split_at_lock_rad)
	}
	if (dictionary.has("bumper_onset_m") || dictionary.has("bumper_linear_n_per_m") || dictionary.has("bumper_cubic_n_per_m3")) {
		READ_MODEL_SCALAR(bumper_onset_m)
		READ_MODEL_SCALAR(bumper_linear_n_per_m)
		READ_MODEL_SCALAR(bumper_cubic_n_per_m3)
	}
	READ_MODEL_SCALAR(tire_stiffness_n_per_m)
	READ_MODEL_SCALAR(tire_damping_n_s_per_m)
	READ_MODEL_SCALAR(tire_slip_relaxation_s)
	READ_MODEL_SCALAR(travel_droop_m)
	READ_MODEL_SCALAR(travel_bump_m)
	READ_MODEL_SCALAR(bump_stop_stiffness_n_per_m)
	READ_MODEL_SCALAR(bump_stop_damping_n_s_per_m)
	READ_MODEL_SCALAR(droop_stop_stiffness_n_per_m)
	READ_MODEL_SCALAR(droop_stop_damping_n_s_per_m)
	READ_MODEL_SCALAR(drive_torque_per_wheel_nm)
	READ_MODEL_SCALAR(brake_torque_per_wheel_nm)
	if (dictionary.has("brake_front_fraction")) {
		READ_MODEL_SCALAR(brake_front_fraction)
	}
	READ_MODEL_SCALAR(reverse_torque_fraction)
	READ_MODEL_SCALAR(drive_torque_fade_rad_s)
	if (dictionary.has("track_steer_fraction")) {
		READ_MODEL_SCALAR(track_steer_fraction)
		READ_MODEL_SCALAR(track_scrub_speed_m_per_s)
		READ_MODEL_SCALAR(track_speed_gain)
		READ_MODEL_SCALAR(track_drag_brake_fraction)
		if (model.track_steer_fraction <= 0.0) {
			error = "Invalid track steering fraction";
			return false;
		}
	}
	READ_MODEL_SCALAR(rolling_resistance_coefficient)
	READ_MODEL_SCALAR(tire_friction_scale)
	READ_MODEL_SCALAR(max_steer_angle_rad)
	READ_MODEL_SCALAR(steer_servo_natural_frequency_rad_s)
	READ_MODEL_SCALAR(steer_servo_damping_ratio)
	READ_MODEL_SCALAR(hull_contact_stiffness_n_per_m)
	READ_MODEL_SCALAR(hull_contact_damping_n_s_per_m)
	READ_MODEL_SCALAR(hull_contact_friction_scale)
#undef READ_MODEL_SCALAR

	godot::PackedFloat64Array packed;
	if (!read_float64_array(dictionary, "sprung_inertia_kg_m2", packed, error) || packed.size() != 6) {
		if (error.empty()) error = "sprung_inertia_kg_m2 must contain 6 values";
		return false;
	}
	for (int64_t i = 0; i < 6; ++i) model.sprung_inertia_kg_m2[static_cast<std::size_t>(i)] = packed[i];
	auto optional_rates = [&](const char *key, auto &rates) {
		if (!dictionary.has(key)) return true;
		if (!read_float64_array(dictionary, key, packed, error) || static_cast<std::size_t>(packed.size()) != rates.size()) {
			if (error.empty()) error = std::string("Wrong rate count: ") + key;
			return false;
		}
		for (std::size_t i = 0; i < rates.size(); ++i) {
			rates[i] = packed[static_cast<int64_t>(i)];
			if (rates[i] < 0.0) {
				error = std::string("Negative suspension coefficient: ") + key;
				return false;
			}
		}
		return true;
	};
	model.axle_damping_n_s_per_m.fill(model.suspension_damping_n_s_per_m);
	if (!optional_rates("axle_damping_n_s_per_m", model.axle_damping_n_s_per_m) ||
			!optional_rates("anti_roll_n_per_m", model.anti_roll_n_per_m)) return false;
	if (!read_float64_array(dictionary, "corner_x_m", packed, error) || packed.size() != 4) {
		if (error.empty()) error = "corner_x_m must contain 4 values";
		return false;
	}
	for (int64_t i = 0; i < 4; ++i) model.corner_x_m[static_cast<std::size_t>(i)] = packed[i];
	if (!read_float64_array(dictionary, "corner_y_m", packed, error) || packed.size() != 4) {
		if (error.empty()) error = "corner_y_m must contain 4 values";
		return false;
	}
	for (int64_t i = 0; i < 4; ++i) model.corner_y_m[static_cast<std::size_t>(i)] = packed[i];
	if (!read_float64_array(dictionary, "hull_probe_centers_frd_m", packed, error)) return false;
	if (packed.size() == 0 || packed.size() % 3 != 0 || packed.size() / 3 > kMaximumHullProbes) {
		error = "hull_probe_centers_frd_m must contain 1 to 64 triplets";
		return false;
	}
	model.hull_probe_centers_frd_m.reserve(static_cast<std::size_t>(packed.size() / 3));
	for (int64_t i = 0; i < packed.size(); i += 3) {
		model.hull_probe_centers_frd_m.push_back({packed[i], packed[i + 1], packed[i + 2]});
	}
	if (!read_float64_array(dictionary, "hull_probe_radii_m", packed, error)) return false;
	if (packed.size() != static_cast<int64_t>(model.hull_probe_centers_frd_m.size())) {
		error = "hull_probe_radii_m count must match the hull centers";
		return false;
	}
	model.hull_probe_radii_m.reserve(static_cast<std::size_t>(packed.size()));
	for (int64_t i = 0; i < packed.size(); ++i) model.hull_probe_radii_m.push_back(packed[i]);
	return openrc::ground_vehicle::valid_model(model, error);
}

bool read_controls(const godot::Dictionary &dictionary, Controls &controls,
		openrc::ground_vehicle::Vec14 &external_generalized_force,
		bool &has_external_generalized_force, std::string &error) {
	if (!read_number(dictionary, "throttle", controls.throttle) ||
			!read_number(dictionary, "steering", controls.steering) ||
			!read_number(dictionary, "brake", controls.brake) ||
			!read_bool(dictionary, "reverse", controls.reverse)) {
		error = "Controls must provide finite throttle, steering, brake, and bool reverse";
		return false;
	}
	has_external_generalized_force = dictionary.has("external_generalized_force");
	if (has_external_generalized_force) {
		const godot::Variant value = lookup(dictionary, "external_generalized_force");
		if (value.get_type() != godot::Variant::PACKED_FLOAT64_ARRAY) {
			error = "external_generalized_force must be a PackedFloat64Array";
			return false;
		}
		const godot::PackedFloat64Array packed = static_cast<godot::PackedFloat64Array>(value);
		if (packed.size() != static_cast<int64_t>(openrc::ground_vehicle::kGeneralizedSize)) {
			error = "external_generalized_force must contain exactly 14 float64 values";
			return false;
		}
		for (int64_t i = 0; i < packed.size(); ++i) {
			if (!std::isfinite(packed[i])) {
				error = "external_generalized_force contains a non-finite value";
				return false;
			}
			external_generalized_force[static_cast<std::size_t>(i)] = packed[i];
		}
	}
	return openrc::ground_vehicle::valid_controls(controls, error);
}

godot::Dictionary failure(const std::string &message) {
	godot::Dictionary result;
	result["ok"] = false;
	result["error"] = message.c_str();
	return result;
}

template <std::size_t N>
godot::PackedFloat64Array packed_array(const std::array<double, N> &source) {
	godot::PackedFloat64Array result;
	result.resize(static_cast<int64_t>(N));
	for (std::size_t i = 0; i < N; ++i) result[static_cast<int64_t>(i)] = source[i];
	return result;
}

godot::Dictionary to_dictionary(const EvalResult &value) {
	godot::Dictionary result;
	result["ok"] = value.ok;
	result["error"] = value.error.c_str();
	if (!value.ok) return result;
	result["generalized_acceleration"] = packed_array(value.generalized_acceleration);
	result["steering_acceleration_rad_per_s2"] = value.steering_acceleration_rad_per_s2;
	result["suspension_force_n"] = packed_array(value.suspension_force_n);
	result["wheel_load_n"] = packed_array(value.wheel_load_n);
	result["wheel_longitudinal_force_n"] = packed_array(value.wheel_longitudinal_force_n);
	result["wheel_lateral_force_n"] = packed_array(value.wheel_lateral_force_n);
	result["wheel_brake_torque_n_m"] = packed_array(value.wheel_brake_torque_n_m);
	result["wheel_slip_ratio"] = packed_array(value.wheel_slip_ratio);
	result["wheel_slip_angle_rad"] = packed_array(value.wheel_slip_angle_rad);
	result["wheel_slip_speed_m_per_s"] = packed_array(value.wheel_slip_speed_m_per_s);
	godot::PackedByteArray wheel_contact;
	wheel_contact.resize(4);
	for (int64_t i = 0; i < 4; ++i) wheel_contact.set(i, value.wheel_in_contact[static_cast<std::size_t>(i)] ? 1 : 0);
	result["wheel_in_contact"] = wheel_contact;
	godot::PackedByteArray hull_contact;
	hull_contact.resize(static_cast<int64_t>(value.hull_in_contact.size()));
	for (std::size_t i = 0; i < value.hull_in_contact.size(); ++i) hull_contact.set(static_cast<int64_t>(i), value.hull_in_contact[i] ? 1 : 0);
	result["hull_in_contact"] = hull_contact;
	result["airborne"] = value.airborne;
	result["friction_sweeps_used"] = static_cast<int64_t>(value.friction_sweeps_used);
	result["energy_j"] = value.energy_j;
	return result;
}

bool parse_state(const godot::PackedFloat64Array &packed, std::array<double, kStateSize> &state, std::string &error) {
	if (packed.size() != kStateSize) {
		error = "State must contain exactly 31 float64 values";
		return false;
	}
	for (int64_t i = 0; i < kStateSize; ++i) {
		state[static_cast<std::size_t>(i)] = packed[i];
		if (!std::isfinite(packed[i])) {
			error = "State contains a non-finite value";
			return false;
		}
	}
	if (!openrc::ground_vehicle::valid_attitude(state)) {
		error = "Invalid vehicle attitude";
		return false;
	}
	return true;
}

bool read_road_batch(const godot::Callable &road_batch, const std::vector<Vec3> &query_points,
		std::vector<Surface> &surfaces, std::string &error,
		const BodyState &state, BodyState *specialist_rate) {
	if (!road_batch.is_valid()) {
		error = "Road batch Callable is invalid";
		return false;
	}
	godot::PackedFloat64Array coords;
	coords.resize(static_cast<int64_t>(query_points.size() * 2));
	for (std::size_t i = 0; i < query_points.size(); ++i) {
		if (!std::isfinite(query_points[i][0]) || !std::isfinite(query_points[i][1])) {
			error = "Road query contains a non-finite coordinate";
			return false;
		}
		coords[static_cast<int64_t>(i * 2)] = query_points[i][0];
		coords[static_cast<int64_t>(i * 2 + 1)] = query_points[i][1];
	}
	godot::Array args;
	args.push_back(coords);
	if (specialist_rate) args.push_back(packed_array(state));
	const godot::Variant response_variant = road_batch.callv(args);
	if (response_variant.get_type() != godot::Variant::DICTIONARY) {
		error = "Road batch Callable must return a Dictionary";
		return false;
	}
	const godot::Dictionary response = static_cast<godot::Dictionary>(response_variant);
	const godot::Variant ok_variant = lookup(response, "ok");
	if (ok_variant.get_type() != godot::Variant::BOOL || !static_cast<bool>(ok_variant)) {
		const godot::Variant error_variant = lookup(response, "error");
		error = error_variant.get_type() == godot::Variant::STRING
			? static_cast<godot::String>(error_variant).utf8().get_data()
			: "Road batch Callable rejected the query";
		return false;
	}
	// Wet loads and wall contacts retain their existing composition. In this
	// case the adapter has already evaluated the stage through evaluate().
	if (specialist_rate && response.has("rate")) {
		godot::PackedFloat64Array rate;
		if (!read_float64_array(response, "rate", rate, error) || rate.size() != kStateSize) return false;
		std::copy_n(rate.ptr(), kStateSize, specialist_rate->begin());
		return true;
	}
	const godot::Variant samples_variant = lookup(response, "samples");
	if (samples_variant.get_type() != godot::Variant::PACKED_FLOAT64_ARRAY) {
		error = "Road batch samples must be PackedFloat64Array";
		return false;
	}
	const godot::PackedFloat64Array samples = static_cast<godot::PackedFloat64Array>(samples_variant);
	if (samples.size() != static_cast<int64_t>(query_points.size() * 6)) {
		error = "Road batch samples must contain six float64 values per query";
		return false;
	}
	surfaces.reserve(query_points.size());
	for (std::size_t i = 0; i < query_points.size(); ++i) {
		const int64_t offset = static_cast<int64_t>(i * 6);
		Surface sample;
		sample.height_m = samples[offset];
		sample.normal_ned = {samples[offset + 1], samples[offset + 2], samples[offset + 3]};
		sample.mu = samples[offset + 4];
		sample.rolling = samples[offset + 5];
		surfaces.push_back(sample);
	}
	return true;
}

bool evaluate_stage(const BodyState &state, const Model &model, const Controls &controls,
		const godot::Callable &road_batch, bool calculate_energy, bool adaptive_friction,
		const openrc::ground_vehicle::Vec14 *external, EvalResult &result, BodyState *rate = nullptr) {
	std::string &error = result.error;
	const double servo_target = controls.steering * model.max_steer_angle_rad;
	const double frequency = model.steer_servo_natural_frequency_rad_s;
	const double servo_acceleration = frequency * frequency * (servo_target - state[29])
			- 2.0 * model.steer_servo_damping_ratio * frequency * state[30];
	if (!std::isfinite(servo_acceleration)) {
		error = "Steering servo acceleration is non-finite";
		return false;
	}
	openrc::ground_vehicle::CornerGeometry geometry;
	if (!openrc::ground_vehicle::corner_geometry(state, model, state[29], state[30], servo_acceleration, geometry, error))
		return false;
	const auto points = openrc::ground_vehicle::query_positions(state, model, geometry);
	std::vector<Surface> surfaces;
	if (!read_road_batch(road_batch, points, surfaces, error, state, rate)) return false;
	if (rate && surfaces.empty()) return true; // Specialist supplied the derivative.
	if (!openrc::ground_vehicle::evaluate(state, model, controls, surfaces,
			calculate_energy, adaptive_friction, external, result)) return false;
	if (rate) {
		*rate = openrc::ground_vehicle::body_rate(state, result);
		return openrc::ground_vehicle::finite(*rate);
	}
	return true;
}

bool read_engine(const godot::Dictionary &powertrain, NitroEngine &engine) {
#define READ_ENGINE(field) if (!read_number(powertrain, #field, engine.field) || engine.field < 0.0) return false;
	READ_ENGINE(engine_idle_speed_rad_s)
	READ_ENGINE(engine_max_speed_rad_s)
	READ_ENGINE(engine_rotor_inertia_kg_m2)
	READ_ENGINE(engine_drag_torque_nm)
	READ_ENGINE(engine_viscous_drag_nm_s_per_rad)
	READ_ENGINE(idle_governor_gain_nm_s_per_rad)
	READ_ENGINE(idle_torque_nm)
	READ_ENGINE(clutch_engage_start_speed_rad_s)
	READ_ENGINE(clutch_engage_full_speed_rad_s)
	READ_ENGINE(clutch_capacity_nm)
	READ_ENGINE(clutch_slip_stiffness_nm_s_per_rad)
	READ_ENGINE(gear_ratio)
	READ_ENGINE(gear_efficiency)
	READ_ENGINE(fuel_specific_consumption_kg_per_j)
	READ_ENGINE(initial_fuel_mass_kg)
#undef READ_ENGINE
	if (!(engine.engine_idle_speed_rad_s > 0.0 && engine.engine_idle_speed_rad_s < engine.clutch_engage_start_speed_rad_s &&
			engine.clutch_engage_start_speed_rad_s < engine.clutch_engage_full_speed_rad_s &&
			engine.clutch_engage_full_speed_rad_s < engine.engine_max_speed_rad_s &&
			engine.engine_rotor_inertia_kg_m2 > 0.0 && engine.gear_ratio > 0.0 &&
			engine.gear_efficiency > 0.0 && engine.gear_efficiency <= 1.0 && engine.clutch_capacity_nm > 0.0 &&
			engine.clutch_slip_stiffness_nm_s_per_rad > 0.0 && engine.initial_fuel_mass_kg > 0.0 &&
			engine.fuel_specific_consumption_kg_per_j > 0.0)) return false;
	godot::PackedFloat64Array speeds, torques;
	std::string error;
	if (!read_float64_array(powertrain, "engine_torque_curve_speed_rad_s", speeds, error) ||
			!read_float64_array(powertrain, "engine_torque_curve_nm", torques, error) ||
			speeds.size() != static_cast<int64_t>(engine.speeds.size()) || speeds.size() != torques.size()) return false;
	for (int64_t i = 0; i < speeds.size(); ++i) {
		if ((i && speeds[i] <= speeds[i-1]) || torques[i] < 0.0) return false;
		engine.speeds[i] = speeds[i];
		engine.torques[i] = torques[i];
	}
	return engine.speeds.front() == 0.0 && engine.speeds.back() >= engine.engine_max_speed_rad_s;
}

constexpr double kLakeSampleEpsilon = 0.025;
constexpr double kLakeEdgeEpsilon = 0.00000001;
constexpr double kLakeContactEpsilon = 0.0000001;

struct LakeTerrainInput {
	godot::PackedFloat64Array shoreline;
	godot::PackedFloat64Array bank;
	struct BedPoint { double inset, depth; };
	std::array<BedPoint, 8> bed_profile{};
	std::size_t bed_count = 0;
	double water_level_down_m = 0.0;
	double bank_north_min = 0.0;
	double bank_north_max = 0.0;
	double bank_east_min = 0.0;
	double bank_east_max = 0.0;
};

struct LakeTerrainPoint {
	double shore_signed = 0.0;
	double bank_signed = 0.0;
	double blend = 0.0;
	double depth = 0.0;
	double ground_down = 0.0;
	bool inside_bank = false;
};

bool nonempty_string(const godot::Dictionary &dictionary, const char *key) {
	const godot::Variant value = lookup(dictionary, key);
	return value.get_type() == godot::Variant::STRING &&
		!static_cast<godot::String>(value).is_empty();
}

bool read_lake_terrain_input(const godot::Dictionary &lake, LakeTerrainInput &input) {
	if (!matches_text(lake, "format", "openrc-lake v1") ||
			!nonempty_string(lake, "id") || !nonempty_string(lake, "identity") ||
			!read_number(lake, "water_level_down_m", input.water_level_down_m) ||
			input.water_level_down_m < 0.05 || input.water_level_down_m > 2.0) {
		return false;
	}
	const godot::Variant shoreline_value = lookup(lake, "shoreline_ne_m");
	const godot::Variant bank_value = lookup(lake, "bank_ne_m");
	const godot::Variant profile_value = lookup(lake, "bed_profile");
	const godot::Variant bounds_value = lookup(lake, "wave_bounds");
	const godot::Variant waves_value = lookup(lake, "waves");
	if (shoreline_value.get_type() != godot::Variant::PACKED_FLOAT64_ARRAY ||
			bank_value.get_type() != godot::Variant::PACKED_FLOAT64_ARRAY ||
			profile_value.get_type() != godot::Variant::ARRAY ||
			bounds_value.get_type() != godot::Variant::DICTIONARY ||
			waves_value.get_type() != godot::Variant::ARRAY) {
		return false;
	}
	input.shoreline = static_cast<godot::PackedFloat64Array>(shoreline_value);
	input.bank = static_cast<godot::PackedFloat64Array>(bank_value);
	const godot::Array profile = static_cast<godot::Array>(profile_value);
	const int64_t max_polygon_values = 128;
	if (input.shoreline.size() < 16 || input.shoreline.size() > max_polygon_values ||
			input.shoreline.size() % 2 != 0 || input.bank.size() < 16 ||
			input.bank.size() > max_polygon_values || input.bank.size() % 2 != 0 ||
			profile.size() < 2 || profile.size() > static_cast<int64_t>(input.bed_profile.size())) {
		return false;
	}
	for (int64_t index = 0; index < input.shoreline.size(); ++index) {
		if (!std::isfinite(input.shoreline[index])) return false;
	}
	input.bank_north_min = std::numeric_limits<double>::infinity();
	input.bank_north_max = -std::numeric_limits<double>::infinity();
	input.bank_east_min = std::numeric_limits<double>::infinity();
	input.bank_east_max = -std::numeric_limits<double>::infinity();
	for (int64_t index = 0; index < input.bank.size(); index += 2) {
		const double north = input.bank[index];
		const double east = input.bank[index + 1];
		if (!std::isfinite(north) || !std::isfinite(east)) return false;
		input.bank_north_min = std::min(input.bank_north_min, north);
		input.bank_north_max = std::max(input.bank_north_max, north);
		input.bank_east_min = std::min(input.bank_east_min, east);
		input.bank_east_max = std::max(input.bank_east_max, east);
	}
	double previous_inset = 0.0;
	double previous_depth = 0.0;
	for (int64_t index = 0; index < profile.size(); ++index) {
		const godot::Variant row_value = profile[index];
		if (row_value.get_type() != godot::Variant::DICTIONARY) return false;
		const godot::Dictionary row = static_cast<godot::Dictionary>(row_value);
		double inset = 0.0;
		double depth = 0.0;
		if (!read_number(row, "inset_m", inset) || !read_number(row, "depth_m", depth)) return false;
		if (index == 0) {
			if (std::fabs(inset) > kLakeContactEpsilon || std::fabs(depth) > kLakeContactEpsilon) return false;
		} else if (inset <= previous_inset || depth <= previous_depth) {
			return false;
		}
		input.bed_profile[input.bed_count++] = {inset, depth};
		previous_inset = inset;
		previous_depth = depth;
	}
	const godot::Dictionary bounds = static_cast<godot::Dictionary>(bounds_value);
	double max_amplitude = 0.0;
	double min_wavelength = 0.0;
	double max_wavelength = 0.0;
	double min_period = 0.0;
	double max_period = 0.0;
	double shore_fade = 0.0;
	if (!read_number(bounds, "max_amplitude_m", max_amplitude) ||
			!read_number(bounds, "min_wavelength_m", min_wavelength) ||
			!read_number(bounds, "max_wavelength_m", max_wavelength) ||
			!read_number(bounds, "min_period_s", min_period) ||
			!read_number(bounds, "max_period_s", max_period) ||
			!read_number(bounds, "shore_fade_m", shore_fade) ||
			max_amplitude < 0.0 || min_wavelength <= 0.0 || max_wavelength < min_wavelength ||
			min_period <= 0.0 || max_period < min_period || shore_fade <= 0.0) {
		return false;
	}
	const godot::Array waves = static_cast<godot::Array>(waves_value);
	if (waves.size() > 2) return false;
	for (int64_t index = 0; index < waves.size(); ++index) {
		const godot::Variant wave_value = waves[index];
		if (wave_value.get_type() != godot::Variant::DICTIONARY) return false;
		const godot::Dictionary wave = static_cast<godot::Dictionary>(wave_value);
		for (const char *key : {"amplitude_m", "wavelength_m", "period_s", "heading_rad", "phase_rad"}) {
		double value = 0.0;
			if (!read_number(wave, key, value)) return false;
		}
	}
	return true;
}

double lake_distance_sq(double north, double east, double other_north, double other_east) {
	const double delta_north = north - other_north;
	const double delta_east = east - other_east;
	return delta_north * delta_north + delta_east * delta_east;
}

double lake_point_segment_distance_sq(double north, double east,
		double north_a, double east_a, double north_b, double east_b) {
	const double delta_north = north_b - north_a;
	const double delta_east = east_b - east_a;
	const double length_sq = delta_north * delta_north + delta_east * delta_east;
	if (length_sq <= 0.0) return lake_distance_sq(north, east, north_a, east_a);
	const double t = openrc::ground_vehicle::clampf(
		((north - north_a) * delta_north + (east - east_a) * delta_east) / length_sq, 0.0, 1.0);
	return lake_distance_sq(north, east,
		north_a + t * delta_north, east_a + t * delta_east);
}

double lake_polygon_state(const godot::PackedFloat64Array &polygon, double north, double east) {
	bool inside = false;
	bool on_boundary = false;
	double minimum_sq = std::numeric_limits<double>::infinity();
	const double *vertices = polygon.ptr();
	const int64_t count = polygon.size() / 2;
	for (int64_t index = 0; index < count; ++index) {
		const int64_t next = index + 1 == count ? 0 : index + 1;
		const double north_a = vertices[index * 2];
		const double east_a = vertices[index * 2 + 1];
		const double north_b = vertices[next * 2];
		const double east_b = vertices[next * 2 + 1];
		const double distance_sq = lake_point_segment_distance_sq(
			north, east, north_a, east_a, north_b, east_b);
		minimum_sq = std::min(minimum_sq, distance_sq);
		if (distance_sq <= kLakeEdgeEpsilon * kLakeEdgeEpsilon) on_boundary = true;
		if ((north_a > north) != (north_b > north)) {
			const double crossing_east = (east_b - east_a) * (north - north_a) / (north_b - north_a) + east_a;
			if (east < crossing_east) inside = !inside;
		}
	}
	const double distance = std::sqrt(minimum_sq);
	return on_boundary || inside ? distance : -distance;
}

double lake_smoothstep(double value) {
	const double t = openrc::ground_vehicle::clampf(value, 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

double lake_bed_depth(const LakeTerrainInput &lake, double inset) {
	for (std::size_t index = 1; index < lake.bed_count; ++index) {
		const auto &first = lake.bed_profile[index - 1];
		const auto &second = lake.bed_profile[index];
		if (inset <= second.inset) {
			const double t = openrc::ground_vehicle::clampf(
				(inset - first.inset) / (second.inset - first.inset), 0.0, 1.0);
			return first.depth + (second.depth - first.depth) * lake_smoothstep(t);
		}
	}
	return lake.bed_profile[lake.bed_count - 1].depth;
}

LakeTerrainPoint lake_terrain_point_state(const LakeTerrainInput &lake, double north, double east, bool center) {
	LakeTerrainPoint point;
	point.shore_signed = lake_polygon_state(lake.shoreline, north, east);
	const double shore_distance = std::fabs(point.shore_signed);
	const bool inside_shoreline = point.shore_signed >= 0.0;
	// A stencil neighbor contributes only blend and height. Inside the shoreline
	// those depend exclusively on shore distance. The center still gates the bank.
	if (center || !inside_shoreline) {
		point.bank_signed = lake_polygon_state(lake.bank, north, east);
		point.inside_bank = point.bank_signed >= 0.0;
	}
	point.blend = 1.0;
	if (!inside_shoreline) {
		if (!point.inside_bank) {
			point.blend = 0.0;
		} else {
			const double bank_distance = std::fabs(point.bank_signed);
			const double span = shore_distance + bank_distance;
			point.blend = span <= 0.0 ? 1.0 : lake_smoothstep(bank_distance / span);
		}
	}
	point.depth = inside_shoreline ? lake_bed_depth(lake, shore_distance) : 0.0;
	point.ground_down = inside_shoreline
		? lake.water_level_down_m + point.depth
		: lake.water_level_down_m * point.blend;
	return point;
}

bool outside_bank_stencil(const LakeTerrainInput &lake, double north, double east) {
	return north < lake.bank_north_min - kLakeSampleEpsilon ||
		north > lake.bank_north_max + kLakeSampleEpsilon ||
		east < lake.bank_east_min - kLakeSampleEpsilon ||
		east > lake.bank_east_max + kLakeSampleEpsilon;
}

// Both the mutable and prepared paths use the same lake-before-track composition.
bool apply_lake_terrain(const LakeTerrainInput &lake, double north, double east,
		std::array<double, 3> &base, double &shore_signed) {
	if (outside_bank_stencil(lake, north, east)) {
		shore_signed = lake_polygon_state(lake.shoreline, north, east);
		return std::isfinite(shore_signed);
	}
	const auto center = lake_terrain_point_state(lake, north, east, true);
	shore_signed = center.shore_signed;
	if (!std::isfinite(shore_signed)) return false;
	if (!center.inside_bank) return true;
	const LakeTerrainPoint north_plus = lake_terrain_point_state(lake, north + kLakeSampleEpsilon, east, false);
	const LakeTerrainPoint north_minus = lake_terrain_point_state(lake, north - kLakeSampleEpsilon, east, false);
	const LakeTerrainPoint east_plus = lake_terrain_point_state(lake, north, east + kLakeSampleEpsilon, false);
	const LakeTerrainPoint east_minus = lake_terrain_point_state(lake, north, east - kLakeSampleEpsilon, false);
	const double blend_north = (north_plus.blend - north_minus.blend) / (2.0 * kLakeSampleEpsilon);
	const double blend_east = (east_plus.blend - east_minus.blend) / (2.0 * kLakeSampleEpsilon);
	const double height_north = (north_plus.ground_down - north_minus.ground_down) / (2.0 * kLakeSampleEpsilon);
	const double height_east = (east_plus.ground_down - east_minus.ground_down) / (2.0 * kLakeSampleEpsilon);
	const double height_up = base[0] * (1.0 - center.blend) - center.ground_down;
	const double slope_north = base[1] * (1.0 - center.blend) - base[0] * blend_north - height_north;
	const double slope_east = base[2] * (1.0 - center.blend) - base[0] * blend_east - height_east;
	if (!std::isfinite(height_up) || !std::isfinite(slope_north) ||
			!std::isfinite(slope_east)) return false;
	base = {height_up, slope_north, slope_east};
	return true;
}

godot::PackedFloat64Array compose_lake_terrain(
		const godot::Dictionary &lake_dictionary, double north, double east,
		const godot::PackedFloat64Array &base) {
	if (!std::isfinite(north) || !std::isfinite(east) || base.size() != 3) return {};
	for (int64_t index = 0; index < base.size(); ++index) {
		if (!std::isfinite(base[index])) return {};
	}
	LakeTerrainInput lake;
	if (!read_lake_terrain_input(lake_dictionary, lake)) return {};
	std::array<double, 3> terrain{base[0], base[1], base[2]};
	double shore_signed;
	if (!apply_lake_terrain(lake, north, east, terrain, shore_signed)) return {};
	return {terrain[0], terrain[1], terrain[2], shore_signed};
}

} // namespace

// Each instance owns a detached, immutable geometry snapshot. The only bound
// operation is sampling; direct construction leaves the context unprepared.
class OpenRCAirfieldGeometry final : public godot::RefCounted {
	GDCLASS(OpenRCAirfieldGeometry, godot::RefCounted)

private:
	friend class OpenRCGroundVehicleNative;

	bool prepared_ = false;
	std::vector<double> surfaces_;
	openrc::airfield_geometry::Track track_;
	AirfieldIds ids_;
	LakeTerrainInput lake_;

	bool prepare(const godot::Variant &surfaces_value, const godot::Variant &track_value) {
		if (prepared_) return false;
		godot::PackedFloat64Array surfaces;
		openrc::airfield_geometry::Track track;
		AirfieldIds ids;
		if (!read_airfield_geometry(surfaces_value, track_value, surfaces, track, ids)) return false;
		std::vector<double> detached;
		if (!surfaces.is_empty()) {
			const double *values = surfaces.ptr();
			detached.assign(values, values + static_cast<std::size_t>(surfaces.size()));
		}
		track_ = track;
		ids_ = ids;
		surfaces_.swap(detached);
		prepared_ = true;
		return true;
	}

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("sample", "north", "east"), &OpenRCAirfieldGeometry::sample);
		godot::ClassDB::bind_method(godot::D_METHOD("sample_dry", "north", "east", "pavement_mu", "track_mu",
				"track_rolling"), &OpenRCAirfieldGeometry::sample_dry);
		godot::ClassDB::bind_method(godot::D_METHOD("sample_dry_batch", "coordinates", "pavement_mu", "track_mu",
				"track_rolling", "wet_bounds"), &OpenRCAirfieldGeometry::sample_dry_batch);
		godot::ClassDB::bind_method(godot::D_METHOD("sample_lake_batch", "coordinates", "pavement_mu", "track_mu",
				"track_rolling", "wet_bounds"), &OpenRCAirfieldGeometry::sample_lake_batch);
		godot::ClassDB::bind_method(godot::D_METHOD("sample_lake", "north", "east", "pavement_mu", "track_mu",
				"track_rolling"), &OpenRCAirfieldGeometry::sample_lake);
	}

public:
	godot::Array sample_dry(double north, double east, double pavement_mu, double track_mu, double track_rolling) const {
		return sample_surface(north, east, pavement_mu, track_mu, track_rolling, false);
	}

	godot::Array sample_lake(double north, double east, double pavement_mu, double track_mu, double track_rolling) const {
		if (lake_.bed_count == 0) return {};
		return sample_surface(north, east, pavement_mu, track_mu, track_rolling, true);
	}

	// An empty packed array requests the point route for a mixed batch.
	// A null Variant signals a fault and must reject the evaluation.
	godot::Variant sample_dry_batch(const godot::PackedFloat64Array &coordinates,
			double pavement_mu, double track_mu, double track_rolling, const godot::PackedFloat64Array &wet_bounds) const {
		return sample_batch(coordinates, pavement_mu, track_mu, track_rolling, wet_bounds, false);
	}

	// Six unblended contact channels plus shore distance. The course owns mud and water policy.
	godot::Variant sample_lake_batch(const godot::PackedFloat64Array &coordinates,
			double pavement_mu, double track_mu, double track_rolling, const godot::PackedFloat64Array &wet_bounds) const {
		if (!lake_.bed_count) return {};
		return sample_batch(coordinates, pavement_mu, track_mu, track_rolling, wet_bounds, true);
	}

private:
	godot::Variant sample_batch(const godot::PackedFloat64Array &coordinates,
			double pavement_mu, double track_mu, double track_rolling,
			const godot::PackedFloat64Array &wet_bounds, bool allow_lake) const {
		const int64_t stride = allow_lake ? 7 : 6;
		const int64_t size = coordinates.size();
		if (!prepared_ || surfaces_.empty() || size == 0 || size % 2 != 0 ||
				size > 2 * (4 + kMaximumHullProbes) || wet_bounds.size() != (lake_.bed_count ? 4 : 0)) return {};
		try {
			const double *xy = coordinates.ptr();
			const double *wet = wet_bounds.ptr();
			godot::PackedFloat64Array samples;
			if (samples.resize(size / 2 * stride) != godot::OK) return {};
			double *out = samples.ptrw();
			for (int64_t i = 0; i < size; i += 2) {
				const double n = xy[i], e = xy[i + 1];
				if (!std::isfinite(n) || !std::isfinite(e)) return {};
				const bool with_lake = lake_.bed_count && (!outside_bank_stencil(lake_, n, e) ||
						!(n < wet[0] || n > wet[1] || e < wet[2] || e > wet[3]));
				if (with_lake && !allow_lake) return godot::PackedFloat64Array();
				double *row = out + (i / 2) * stride;
				// Match the evaluation cache's first equal pair, including signed zero.
				int64_t first = 0;
				while (first < i && (xy[first] != n || xy[first + 1] != e)) first += 2;
				if (first < i) {
					std::copy_n(out + (first / 2) * stride, stride, row);
					continue;
				}
				SurfaceSample point;
				if (!compose_surface(n, e, pavement_mu, track_mu, track_rolling, with_lake, point)) return {};
				std::copy_n(point.contact.data(), 6, row);
				if (allow_lake) row[6] = point.shore_signed;
			}
			return samples;
		} catch (...) {
			return {};
		}
	}

	struct SurfaceSample {
		std::array<double, 6> contact;
		openrc::airfield_geometry::Overlay overlay;
		double row = 0.0;
		double shore_signed = 0.0;
	};

	bool compose_surface(double north, double east, double pavement_mu, double track_mu,
			double track_rolling, bool with_lake, SurfaceSample &out) const {
		using namespace openrc::airfield_geometry;
		auto terrain = sample_terrain(north, east, surfaces_.data(), surfaces_.size(),
				godot::UtilityFunctions::sin, godot::UtilityFunctions::cos);
		if (with_lake && !apply_lake_terrain(lake_, north, east, terrain, out.shore_signed)) return false;
		auto &overlay = out.overlay;
		overlay = sample_track(track_, north, east);
		const double height = terrain[0] + overlay.height;
		const double x = -(terrain[1] + overlay.dn), y = -(terrain[2] + overlay.de);
		const double length = std::sqrt(x*x + y*y + 1.0);
		// GroundContact.surface_at uses closed boundaries, first match and a final outside row.
		std::size_t i = 0;
		while (i + kSurfaceStride < surfaces_.size()) {
			if (north >= surfaces_[i] && north <= surfaces_[i+1] &&
					east >= surfaces_[i+2] && east <= surfaces_[i+3]) break;
			i += kSurfaceStride;
		}
		double mu = pavement_mu * surfaces_[i+4];
		double rolling = surfaces_[i+5];
		const double coverage = overlay.coverage;
		if (coverage > 0.0) {
			mu = godot::UtilityFunctions::lerpf(mu, track_mu, coverage);
			rolling = godot::UtilityFunctions::lerpf(rolling, track_rolling, coverage);
		}
		if (!std::isfinite(height) || !std::isfinite(length) || !(coverage >= 0.0 && coverage <= 1.0) ||
				!std::isfinite(mu) || mu <= 0.0 || !std::isfinite(rolling) || rolling < 0.0) return false;
		out.contact = {height, x / length, y / length, -1.0 / length, mu, rolling};
		out.row = static_cast<double>(i / kSurfaceStride);
		return true;
	}

	// AirfieldCourse owns wet metadata, mud blending and nearby wall observations.
	godot::Array sample_surface(double north, double east, double pavement_mu, double track_mu,
			double track_rolling, bool with_lake) const {
		if (!prepared_ || surfaces_.empty() || !std::isfinite(north) || !std::isfinite(east)) return {};
		try {
			SurfaceSample point;
			if (!compose_surface(north, east, pavement_mu, track_mu, track_rolling, with_lake, point)) return {};
			const auto &v = point.contact;
			godot::PackedFloat64Array channels{v[0], v[1], v[2], v[3], v[4], v[5], point.overlay.coverage, point.row};
			if (with_lake) channels.push_back(point.shore_signed);
			return godot::Array::make(channels, track_feature_id(point.overlay, ids_));
		} catch (...) {
			return {};
		}
	}

public:
	godot::Dictionary sample(const godot::Variant &north_value, const godot::Variant &east_value) const {
		try {
			double north = 0.0;
			double east = 0.0;
			if (!prepared_ || !read_airfield_coordinates(north_value, east_value, north, east)) return {};
			return airfield_geometry_result(north, east, surfaces_.data(), surfaces_.size(), track_, ids_);
		} catch (...) {
			return {};
		}
	}
};

class OpenRCGroundVehicleNative final : public godot::RefCounted {
	GDCLASS(OpenRCGroundVehicleNative, godot::RefCounted)

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("abi_info"), &OpenRCGroundVehicleNative::abi_info);
		godot::ClassDB::bind_method(godot::D_METHOD("backend_identity"), &OpenRCGroundVehicleNative::backend_identity);
		godot::ClassDB::bind_method(godot::D_METHOD("echo_float64", "values"), &OpenRCGroundVehicleNative::echo_float64);
		godot::ClassDB::bind_method(godot::D_METHOD("surface_transport_v2", "stocks", "samples",
				"gravity", "has_shell", "belt"), &OpenRCGroundVehicleNative::surface_transport_v2);
		godot::ClassDB::bind_method(godot::D_METHOD("surface_transport_v1", "stocks", "samples"), &OpenRCGroundVehicleNative::surface_transport);
		godot::ClassDB::bind_method(godot::D_METHOD("sample_lake_terrain", "lake", "north", "east", "base"), &OpenRCGroundVehicleNative::sample_lake_terrain);
		godot::ClassDB::bind_method(godot::D_METHOD("sample_airfield_geometry", "north", "east", "surfaces", "track"), &OpenRCGroundVehicleNative::sample_airfield_geometry);
		godot::ClassDB::bind_method(godot::D_METHOD("prepare_airfield_geometry", "surfaces", "track"), &OpenRCGroundVehicleNative::prepare_airfield_geometry);
		// Older extensions silently decode the eight as an oval. Advertise the updated decoder explicitly.
		godot::ClassDB::bind_method(godot::D_METHOD("prepare_figure_eight_geometry", "surfaces", "track"), &OpenRCGroundVehicleNative::prepare_airfield_geometry);
		godot::ClassDB::bind_method(godot::D_METHOD("prepare_banked_eight_geometry", "surfaces", "track"), &OpenRCGroundVehicleNative::prepare_airfield_geometry);
		// RCV-52: this name marks an extension that also samples the earthworks.
		godot::ClassDB::bind_method(godot::D_METHOD("prepare_sculpted_eight_geometry", "surfaces", "track"), &OpenRCGroundVehicleNative::prepare_airfield_geometry);
		godot::ClassDB::bind_method(godot::D_METHOD("prepare_lake_geometry", "surfaces", "track", "lake"), &OpenRCGroundVehicleNative::prepare_lake_geometry);
		godot::ClassDB::bind_method(godot::D_METHOD("integrate_body", "state", "model", "controls", "road_stage",
				"dt", "substeps", "first"), &OpenRCGroundVehicleNative::integrate_body);
		godot::ClassDB::bind_method(godot::D_METHOD("nitro_midpoint", "powertrain", "speed", "fuel", "throttle",
				"reverse", "wheels", "dt", "wheel_inertia"), &OpenRCGroundVehicleNative::nitro_midpoint);
		godot::ClassDB::bind_method(godot::D_METHOD("evaluate", "state", "model", "controls", "road_batch", "calculate_energy", "adaptive_friction"), &OpenRCGroundVehicleNative::evaluate);
		// Capability marker for callers with an older extension installed.
		godot::ClassDB::bind_method(godot::D_METHOD("evaluate_tracks_v2", "state", "model", "controls", "road_batch", "calculate_energy", "adaptive_friction"), &OpenRCGroundVehicleNative::evaluate);
	}

public:
	godot::PackedFloat64Array surface_transport_v2(godot::PackedFloat64Array stocks,
			const godot::PackedFloat64Array &samples, double gravity, bool has_shell, bool belt) const {
		namespace fx = openrc::surface;
		if (stocks.size() != fx::wheels * fx::stride || samples.size() != fx::wheels * fx::inputs) return {};
		if (!fx::advance_all(stocks.ptrw(), samples.ptr(), gravity, has_shell, belt)) return {};
		return stocks;
	}

	godot::PackedFloat64Array surface_transport(godot::PackedFloat64Array stocks,
			const godot::PackedFloat64Array &samples) const {
		namespace fx = openrc::surface;
		if (stocks.size() != fx::wheels * fx::stride || samples.size() != fx::wheels * fx::inputs) return {};
		auto *output = stocks.ptrw();
		for (int i = 0; i < fx::wheels; ++i) {
			if (!fx::advance(output + i * fx::stride, samples.ptr() + i * fx::inputs)) return {};
		}
		return stocks;
	}

	godot::Dictionary abi_info() const {
		godot::Dictionary result;
		result["float_bytes"] = static_cast<int64_t>(sizeof(double));
		result["ieee754"] = std::numeric_limits<double>::is_iec559;
		result["solver"] = kBackendVersion;
		result["abi_version"] = kAbiVersion;
		result["solver_version"] = kSolverVersion;
		return result;
	}

	godot::Dictionary backend_identity() const {
		godot::Dictionary result;
		result["backend"] = "native";
		result["backend_version"] = kBackendVersion;
		result["abi_version"] = kAbiVersion;
		result["solver_version"] = kSolverVersion;
		result["source_sha256"] = "";
		result["toolchain_sha256"] = "";
		result["binary_sha256"] = "";
		const godot::String os_name = godot::OS::get_singleton()->get_name();
		const char *receipt_path = os_name == "macOS" ? "res://native/ground_vehicle/macos/build-receipt.json"
				: "res://native/ground_vehicle/build-receipt.json";
		godot::Ref<godot::FileAccess> receipt_file = godot::FileAccess::open(receipt_path, godot::FileAccess::READ);
		if (receipt_file.is_null() || !receipt_file->is_open()) return result;
		const godot::Variant parsed = godot::JSON::parse_string(receipt_file->get_as_text());
		if (parsed.get_type() != godot::Variant::DICTIONARY) return result;
		const godot::Dictionary receipt = static_cast<godot::Dictionary>(parsed);
		if (!matches_text(receipt, "backend", "native") || !matches_text(receipt, "backend_version", kBackendVersion) ||
				!matches_number(receipt, "abi_version", kAbiVersion) || !matches_text(receipt, "solver_version", kSolverVersion)) return result;
		const char *platform_key = os_name == "Windows" ? "windows" : (os_name == "Linux" ? "linux" : (os_name == "macOS" ? "macos" : ""));
		if (platform_key[0] == '\0') return result;
		const godot::Variant platforms_variant = lookup(receipt, "platforms");
		if (platforms_variant.get_type() != godot::Variant::DICTIONARY) return result;
		const godot::Variant platform_variant = lookup(static_cast<godot::Dictionary>(platforms_variant), platform_key);
		if (platform_variant.get_type() != godot::Variant::DICTIONARY) return result;
		const godot::Dictionary platform = static_cast<godot::Dictionary>(platform_variant);
		if (!matches_text(platform, "backend", "native") ||
				!matches_text(platform, "backend_version", kBackendVersion) ||
				!matches_number(platform, "abi_version", kAbiVersion) ||
				!matches_text(platform, "solver_version", kSolverVersion)) return result;
		for (const char *key : {"source_sha256", "toolchain_sha256", "binary_sha256"}) {
			const godot::Variant value = lookup(platform, key);
			if (is_sha256(value)) result[key] = value;
		}
		return result;
	}

	godot::PackedFloat64Array echo_float64(const godot::PackedFloat64Array &values) const {
		return values;
	}

	godot::PackedFloat64Array sample_lake_terrain(const godot::Dictionary &lake,
			double north, double east, const godot::PackedFloat64Array &base) const {
		return compose_lake_terrain(lake, north, east, base);
	}

	godot::Dictionary sample_airfield_geometry(const godot::Variant &north, const godot::Variant &east,
			const godot::Variant &surfaces, const godot::Variant &track) const {
		try {
			return calculate_airfield_geometry(north, east, surfaces, track);
		} catch (...) {
			return {};
		}
	}

	godot::Ref<OpenRCAirfieldGeometry> prepare_airfield_geometry(
			const godot::Variant &surfaces, const godot::Variant &track) const {
		try {
			godot::Ref<OpenRCAirfieldGeometry> context;
			context.instantiate();
			if (context.is_null() || !context->prepare(surfaces, track)) return {};
			return context;
		} catch (...) {
			return {};
		}
	}

	godot::Ref<OpenRCAirfieldGeometry> prepare_lake_geometry(
			const godot::Variant &surfaces, const godot::Variant &track, const godot::Dictionary &lake) const {
		try {
			auto context = prepare_airfield_geometry(surfaces, track);
			if (context.is_null() || !read_lake_terrain_input(lake, context->lake_)) return {};
			return context;
		} catch (...) {
			return {};
		}
	}

	godot::PackedFloat64Array nitro_midpoint(const godot::Dictionary &powertrain, double speed, double fuel,
			double throttle, bool reverse, double wheels, double dt, double wheel_inertia) const {
		try {
			NitroEngine engine;
			if (!read_engine(powertrain, engine) || !std::isfinite(wheels) || !std::isfinite(wheel_inertia) ||
					!(wheel_inertia > 0.0 && dt > 0.0 && dt <= 1.0 / 30.0 && throttle >= 0.0 && throttle <= 1.0 &&
					speed >= 0.0 && speed <= engine.engine_max_speed_rad_s && fuel >= 0.0 &&
					fuel <= engine.initial_fuel_mass_kg)) return {};
			const auto result = engine.midpoint(speed, fuel, throttle, reverse, wheels, dt, wheel_inertia);
			if (!openrc::ground_vehicle::finite(result)) return {};
			return packed_array(result);
		} catch (...) {
			return {};
		}
	}

	godot::PackedFloat64Array integrate_body(const godot::PackedFloat64Array &packed,
			const godot::Dictionary &model_data, const godot::Dictionary &control_data,
			const godot::Callable &road_stage, double dt, int64_t substeps,
			const godot::PackedFloat64Array &first) const {
		try {
			BodyState state, k1;
			Model model;
			Controls controls;
			openrc::ground_vehicle::Vec14 external{};
			bool has_external = false;
			std::string error;
			if (!road_stage.is_valid() || !parse_state(packed, state, error) ||
					!read_model(model_data, model, error) ||
					!read_controls(control_data, controls, external, has_external, error)) return {};
			if (!first.is_empty()) {
				if (first.size() != kStateSize) return {};
				std::copy_n(first.ptr(), kStateSize, k1.begin());
				if (!openrc::ground_vehicle::finite(k1)) return {};
			}
			auto derivative = [&](const BodyState &point, BodyState &rate) {
				EvalResult result;
				return evaluate_stage(point, model, controls, road_stage, false, true,
						has_external ? &external : nullptr, result, &rate);
			};
			if (!openrc::ground_vehicle::integrate_body(state, dt, substeps,
					first.is_empty() ? nullptr : &k1, derivative)) return {};
			return packed_array(state);
		} catch (...) {
			return {};
		}
	}

	godot::Dictionary evaluate(const godot::Variant &state_value,
			const godot::Variant &model_value, const godot::Variant &controls_value,
			const godot::Variant &road_value, const godot::Variant &energy_value,
			const godot::Variant &adaptive_value) const {
	try {
		if (state_value.get_type() != godot::Variant::PACKED_FLOAT64_ARRAY) {
			return failure("State must be a PackedFloat64Array");
		}
		if (model_value.get_type() != godot::Variant::DICTIONARY || controls_value.get_type() != godot::Variant::DICTIONARY) {
			return failure("Model and controls must be Dictionaries");
		}
		if (road_value.get_type() != godot::Variant::CALLABLE) return failure("Road batch must be a Callable");
		if (energy_value.get_type() != godot::Variant::BOOL || adaptive_value.get_type() != godot::Variant::BOOL) {
			return failure("Evaluation flags must be bool values");
		}
		const godot::PackedFloat64Array packed_state = static_cast<godot::PackedFloat64Array>(state_value);
		const godot::Dictionary model_dictionary = static_cast<godot::Dictionary>(model_value);
		const godot::Dictionary controls_dictionary = static_cast<godot::Dictionary>(controls_value);
		const godot::Callable road_batch = static_cast<godot::Callable>(road_value);
		const bool calculate_energy = static_cast<bool>(energy_value);
		const bool adaptive_friction = static_cast<bool>(adaptive_value);
		Model model;
		Controls controls;
		openrc::ground_vehicle::Vec14 external_generalized_force{};
		bool has_external_generalized_force = false;
		std::array<double, openrc::ground_vehicle::kStateSize> state{};
		std::string error;
		if (!read_model(model_dictionary, model, error)) return failure(error);
		if (!read_controls(controls_dictionary, controls, external_generalized_force,
				has_external_generalized_force, error)) return failure(error);
		if (!parse_state(packed_state, state, error)) return failure(error);

		EvalResult result;
		if (!evaluate_stage(state, model, controls, road_batch, calculate_energy, adaptive_friction,
				has_external_generalized_force ? &external_generalized_force : nullptr, result))
			return failure(result.error);
		return to_dictionary(result);
	} catch (const std::exception &exception) {
		return failure(std::string("Native evaluation failed safely: ") + exception.what());
	} catch (...) {
		return failure("Native evaluation failed safely with an unknown error");
	}
	}
};

void initialize_openrc_ground_vehicle(godot::ModuleInitializationLevel level) {
	if (level == godot::MODULE_INITIALIZATION_LEVEL_SCENE) {
		godot::ClassDB::register_class<OpenRCAirfieldGeometry>();
		godot::ClassDB::register_class<OpenRCGroundVehicleNative>();
	}
}

void uninitialize_openrc_ground_vehicle(godot::ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT openrc_ground_vehicle_library_init(
		GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
		GDExtensionInitialization *initialization) {
	godot::GDExtensionBinding::InitObject init_object(get_proc_address, library, initialization);
	init_object.register_initializer(initialize_openrc_ground_vehicle);
	init_object.register_terminator(uninitialize_openrc_ground_vehicle);
	init_object.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_object.init();
}
