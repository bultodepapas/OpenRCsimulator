// NK-15c: decodes the accepted course (AirfieldTrack's dictionary, already admitted by AirfieldTrack.valid) into the
// prepared RcTrack. The key lists are closed: a key this port does not know may carry a shape the kernel would silently
// ignore, so it refuses the native stage by name before the flight. Values may change freely.
#pragma once

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <cmath>
#include <initializer_list>
#include <memory>
#include <string>

#include "nk_rc_track.hpp"

namespace nk {

class RcTrackDecoder {
	using Variant = godot::Variant;
	using Dictionary = godot::Dictionary;
	using Array = godot::Array;
	using String = godot::String;

	bool fail(const std::string &message) {
		if (error.empty()) error = "RC circuit: " + message;
		return false;
	}

	bool only(const Dictionary &d, const char *where, std::initializer_list<const char *> allowed) {
		const Array keys = d.keys();
		for (int64_t i = 0; i < keys.size(); ++i) {
			const String key = keys[i];
			bool known = false;
			for (const char *name : allowed) known = known || key == String(name);
			if (!known) return fail(std::string("unsupported key ") + where + "." + key.utf8().get_data());
		}
		return true;
	}

	// A finite INT or FLOAT within [low, high].
	bool number(const Dictionary &d, const char *key, R &out, double low, double high) {
		const Variant value = d.get(key, Variant());
		if (value.get_type() != Variant::FLOAT && value.get_type() != Variant::INT) {
			return fail(std::string("missing or non-numeric ") + key);
		}
		out = static_cast<double>(value);
		if (!is_finite(out) || out.v < low || out.v > high) return fail(std::string("out of range ") + key);
		return true;
	}

	bool positive(const Dictionary &d, const char *key, R &out, double high = kInf) {
		return number(d, key, out, 0.0, high) && (out.v > 0.0 || fail(std::string("out of range ") + key));
	}

	bool array(const Dictionary &d, const char *key, int64_t limit, Array &out) {
		const Variant value = d.get(key, Variant());
		if (value.get_type() != Variant::ARRAY) return fail(std::string("missing list ") + key);
		out = value;
		return out.size() <= limit || fail(std::string("too many ") + key);
	}

	bool row(const Array &rows, int64_t index, const char *where, Dictionary &out) {
		if (rows[index].get_type() != Variant::DICTIONARY) return fail(std::string("malformed ") + where);
		out = rows[index];
		return true;
	}

	bool earthworks(const Dictionary &d, course::TrackT<R> &t) {
		if (!d.has("berm_back_m") && !d.has("mounds") && !d.has("relief_margin_m") && !d.has("mound_cap_m")) return true;
		if (!t.figure_eight) return fail("earthworks need the figure-eight layout");
		Array mounds;
		if (!number(d, "berm_back_m", t.berm_back, t.shoulder.v, 6.0) ||
				!number(d, "relief_margin_m", t.relief_margin, t.berm_back.v, 8.0) ||
				!number(d, "mound_cap_m", t.mound_cap, 0.0, 3.0) ||
				!array(d, "mounds", static_cast<int64_t>(course::kMaximumMounds), mounds)) return false;
		for (int64_t i = 0; i < mounds.size(); ++i) {
			Dictionary item;
			course::MoundT<R> &mound = t.mounds[t.mound_count];
			if (!row(mounds, i, "mound", item) || !only(item, "mounds", {"id", "north_m", "east_m", "height_m", "along_m",
					"across_m", "dir_north", "dir_east"}) || !number(item, "north_m", mound.north, -kInf, kInf) ||
					!number(item, "east_m", mound.east, -kInf, kInf) || !positive(item, "height_m", mound.height, 2.0) ||
					!number(item, "across_m", mound.across, 0.5, 8.0) ||
					!number(item, "along_m", mound.along, mound.across.v, 8.0) ||
					!number(item, "dir_north", mound.axis_north, -1.1, 1.1) ||
					!number(item, "dir_east", mound.axis_east, -1.1, 1.1)) return false;
			++t.mound_count;
		}
		t.sculpted = true;
		return true;
	}

public:
	std::string error;

	// An empty dictionary is no course (`out` null). false refuses with `error`.
	bool decode(const Dictionary &d, RcTrackRef &out) {
		out.reset();
		if (d.is_empty()) return true;
		auto prepared = std::make_shared<RcTrack>();
		course::TrackT<R> &t = prepared->geometry;
		if (!only(d, "circuit", {"format", "id", "club_boundary", "source", "center_north_m", "center_east_m",
				"half_straight_m", "radius_m", "lane_width_m", "shoulder_m", "pad_height_m", "bank_height_m", "mu", "rolling",
				"access", "technical_width_m", "ramps", "rollers", "walls", "spawns", "layout", "east_lip_m", "infield_line",
				"bridge", "earthworks_source", "berm_back_m", "relief_margin_m", "mound_cap_m", "mounds"})) return false;
		const Variant format = d.get("format", Variant());
		if (format.get_type() != Variant::STRING || String(format) != String("openrc-airfield-track v1")) {
			return fail("unknown format");
		}
		R mu = 0.0, rolling = 0.0;
		if (!number(d, "center_north_m", t.center_north, -kInf, kInf) || !number(d, "center_east_m", t.center_east, -kInf, kInf) ||
				!positive(d, "half_straight_m", t.length, 100.0) || !positive(d, "radius_m", t.radius, 100.0) ||
				!positive(d, "lane_width_m", t.lane_width, 100.0) || !positive(d, "shoulder_m", t.shoulder, 100.0) ||
				!positive(d, "technical_width_m", t.technical_width, 100.0) ||
				!number(d, "pad_height_m", t.pad_height, 0.0, 0.2) || !number(d, "bank_height_m", t.bank_height, 0.0, 2.0) ||
				!positive(d, "mu", mu, 2.0) || !number(d, "rolling", rolling, 0.0, 20.0)) return false;
		t.present = true;
		if (d.has("layout")) {
			const Variant layout = d["layout"];
			if (layout.get_type() != Variant::STRING || String(layout) != String("figure_eight_v1")) return fail("unknown layout");
			if (t.radius.v >= t.length.v) return fail("figure-eight radius");
			t.figure_eight = true;
			t.sine = t.radius / t.length;
			t.cosine = sqrt_(1.0 - t.sine * t.sine);
		}
		if (d.has("east_lip_m") && (!t.figure_eight ? !fail("east lip needs the figure-eight layout") :
				!number(d, "east_lip_m", t.east_lip, 0.0, 1.5))) return false;
		const Variant access_value = d.get("access", Variant());
		if (access_value.get_type() != Variant::DICTIONARY) return fail("missing access");
		const Dictionary access = access_value;
		if (!only(access, "access", {"north_min_m", "north_max_m", "east_m", "width_m"}) ||
				!number(access, "north_min_m", t.access_north_min, -kInf, kInf) ||
				!number(access, "north_max_m", t.access_north_max, -kInf, kInf) ||
				!number(access, "east_m", t.access_east, -kInf, kInf) || !positive(access, "width_m", t.access_width)) return false;
		if (t.access_north_min.v >= t.access_north_max.v) return fail("access range");
		for (const char *group : {"ramps", "rollers"}) {
			Array rows;
			if (!array(d, group, static_cast<int64_t>(course::kMaximumFeaturesPerGroup), rows)) return false;
			for (int64_t i = 0; i < rows.size(); ++i) {
				Dictionary item;
				course::FeatureT<R> &f = t.features[t.feature_count];
				if (!row(rows, i, group, item) || !only(item, group, {"id", "north_m", "east_m", "height_m", "approach_m",
						"deck_m", "descent_m", "width_m", "diagonal"}) || !number(item, "north_m", f.north, -kInf, kInf) ||
						!number(item, "east_m", f.east, -kInf, kInf) || !number(item, "height_m", f.height, 0.0, 2.0) ||
						!positive(item, "approach_m", f.approach) || !number(item, "deck_m", f.deck, 0.0, kInf) ||
						!positive(item, "descent_m", f.descent) || !positive(item, "width_m", f.width)) return false;
				if (t.figure_eight && (!number(item, "diagonal", f.diagonal, -1.0, 1.0) || absf(f.diagonal).v != 1.0)) {
					return fail("feature diagonal");
				}
				++t.feature_count;
			}
		}
		if (!earthworks(d, t)) return false;
		prepared->max_height = course::max_height(t);
		prepared->bounds = course::bounds_ne(t);
		prepared->mu_factor = mu / 0.85; // DRY_PAVEMENT_MU
		prepared->rolling_factor = rolling;
		out = std::move(prepared);
		return true;
	}
};

} // namespace nk
