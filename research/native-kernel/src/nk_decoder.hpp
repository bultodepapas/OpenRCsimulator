// Strict dictionary reading shared by the kernel's bindings, and the lake every ground law reads.
#pragma once

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <initializer_list>
#include <string>
#include <vector>

#include "nk_terrain.hpp"

namespace nk {

using godot::Array;
using godot::Dictionary;
using godot::PackedFloat64Array;
using godot::String;
using godot::Variant;

struct Decoder {
	std::string error;

	bool fail(const std::string &message) {
		if (error.empty()) {
			error = message;
		}
		return false;
	}

	bool number(const Dictionary &d, const char *key, nk::R &out, bool required, double fallback = 0.0) {
		if (!d.has(key)) {
			if (required) {
				return fail(std::string("missing ") + key);
			}
			out = fallback;
			return true;
		}
		const Variant value = d[key];
		if (value.get_type() == Variant::FLOAT) {
			out = static_cast<double>(value);
			return true;
		}
		if (value.get_type() == Variant::INT) {
			out = static_cast<double>(static_cast<int64_t>(value));
			return true;
		}
		return fail(std::string("non-numeric ") + key);
	}

	template <typename T>
	bool vec(const Dictionary &d, const char *key, std::vector<T> &out, bool required, int size = -1) {
		out.clear();
		if (!d.has(key)) {
			return required ? fail(std::string("missing ") + key) : true;
		}
		const Variant value = d[key];
		if (value.get_type() != Variant::PACKED_FLOAT64_ARRAY) {
			return fail(std::string("expected PackedFloat64Array ") + key);
		}
		const PackedFloat64Array packed = value;
		if (size >= 0 && packed.size() != size) {
			return fail(std::string("unexpected size ") + key);
		}
		if (!packed.is_empty()) out.assign(packed.ptr(), packed.ptr() + packed.size());
		return true;
	}

	bool dict(const Dictionary &d, const char *key, Dictionary &out, bool required) {
		if (!d.has(key)) {
			out = Dictionary();
			return required ? fail(std::string("missing ") + key) : true;
		}
		const Variant value = d[key];
		if (value.get_type() != Variant::DICTIONARY) {
			return fail(std::string("expected Dictionary ") + key);
		}
		out = value;
		return true;
	}

	// D6: a key the port does not know may carry a law the native code would silently ignore.
	bool only(const Dictionary &d, const char *where, std::initializer_list<const char *> allowed) {
		const Array keys = d.keys();
		for (int64_t i = 0; i < keys.size(); ++i) {
			const String key = keys[i];
			bool known = false;
			for (const char *name : allowed) {
				if (key == String(name)) {
					known = true;
					break;
				}
			}
			if (!known) {
				return fail(std::string("unsupported key ") + where + "." + key.utf8().get_data());
			}
		}
		return true;
	}
};

// lake_surface.gd: a validated definition from LakeLoader. An empty dictionary is no lake.
inline bool decode_lake(Decoder &dec, const Dictionary &lake, nk::LakeTerrain &out) {
	out = nk::LakeTerrain();
	if (lake.is_empty()) {
		return true;
	}
	out.present = true;
	if (!dec.vec(lake, "shoreline_ne_m", out.shoreline, true) || !dec.vec(lake, "bank_ne_m", out.bank, true) ||
			!dec.number(lake, "water_level_down_m", out.water_level_down, true)) {
		return false;
	}
	if (out.shoreline.size() < 6 || out.shoreline.size() % 2 != 0 || out.bank.size() < 6 || out.bank.size() % 2 != 0) {
		return dec.fail("lake polygons");
	}
	if (!lake.has("bed_profile") || lake["bed_profile"].get_type() != Variant::ARRAY) {
		return dec.fail("lake bed_profile");
	}
	const Array profile = lake["bed_profile"];
	if (profile.is_empty()) {
		return dec.fail("empty lake bed_profile");
	}
	for (int64_t i = 0; i < profile.size(); ++i) {
		if (profile[i].get_type() != Variant::DICTIONARY) {
			return dec.fail("lake bed_profile row");
		}
		const Dictionary row = profile[i];
		nk::R inset = 0.0, depth = 0.0;
		if (!dec.number(row, "inset_m", inset, true) || !dec.number(row, "depth_m", depth, true)) {
			return false;
		}
		out.profile_inset.push_back(inset);
		out.profile_depth.push_back(depth);
	}
	// lake_surface.gd _polygon_aabb of the bank.
	double north_min = nk::kInf, north_max = -nk::kInf, east_min = nk::kInf, east_max = -nk::kInf;
	for (size_t index = 0; index < out.bank.size(); index += 2) {
		north_min = nk::minf(north_min, out.bank[index]).v;
		north_max = nk::maxf(north_max, out.bank[index]).v;
		east_min = nk::minf(east_min, out.bank[index + 1]).v;
		east_max = nk::maxf(east_max, out.bank[index + 1]).v;
	}
	out.bank_aabb[0] = north_min;
	out.bank_aabb[1] = north_max;
	out.bank_aabb[2] = east_min;
	out.bank_aabb[3] = east_max;
	return true;
}

} // namespace nk
