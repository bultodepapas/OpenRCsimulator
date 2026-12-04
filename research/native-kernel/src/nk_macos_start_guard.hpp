// NK-M1b: the Mac domain's start guard as a bounded native compare (docs/plans/native-kernel-roadmap.md, NK-M1
// candidate 1). app/sim/native_macos_domain.gd encodes the session's flat `start` with var_to_bytes on every tick and
// compares the bytes with the encoding taken at preparation. This guard keeps a typed snapshot of the same start
// instead and compares the live dictionary with it in iteration order, without encoding or allocating.
//
// It accepts only what the byte comparison accepts. The snapshot passed the same bounds as _start_bytes (the caller
// also checks that its encoding equals the reference guard's). An accepted live start has the same untyped
// dictionary size, the same keys in the same order with the same type (String or StringName) and characters, and
// values of the same type with the same value: bool and int equal, float the same 64 bits (so -0.0 and each NaN
// payload are distinct), String or StringName the same characters, the 13-value state the same bytes. var_to_bytes
// of such a dictionary is the same byte string, and _start_bytes' bounds hold because they held for the snapshot.
// Anything else (a nested or oversized value, another type, a typed dictionary) refuses at the first difference,
// after at most as many entries as the snapshot holds; the caller then runs the byte comparison, so the guard's
// answer is the reference's on every input.
#pragma once

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/variant_internal.hpp>

#include <array>
#include <cstdint>
#include <cstring>
#include <vector>

namespace nk {

class MacosStartGuard {
	using Variant = godot::Variant;
	using Dictionary = godot::Dictionary;
	using VI = godot::VariantInternal;

	// The bounds of native_macos_domain.gd _start_bytes (MAX_START_FIELDS, MAX_START_BYTES and its literals).
	static constexpr int64_t kMaxFields = 64;
	static constexpr int64_t kMaxKeyLength = 128;
	static constexpr int64_t kMaxTextLength = 1024;
	static constexpr int64_t kMaxBytes = 8 * 1024;
	static constexpr int64_t kStateSize = 13;

	struct Entry {
		Variant key; // String or StringName; an immutable copy
		Variant::Type type = Variant::NIL;
		Variant text; // a String or StringName value; an immutable copy
		int64_t integer = 0; // a bool (0 or 1) or int value
		uint64_t bits = 0; // a float value's bits
		std::array<double, kStateSize> state{}; // the state's values, copied
	};

	bool ready_ = false;
	std::vector<Entry> entries_;

	static bool text_type(Variant::Type type) { return type == Variant::STRING || type == Variant::STRING_NAME; }

	static int64_t text_length(const Variant &value) {
		return value.get_type() == Variant::STRING ? VI::get_string(&value)->length()
				: godot::String(*VI::get_string_name(&value)).length();
	}

	// Same type and characters. String == String compares lengths first, so the work is bounded by the snapshot.
	static bool same_text(const Variant &live, const Variant &kept) {
		const Variant::Type type = live.get_type();
		if (type != kept.get_type()) return false;
		if (type == Variant::STRING) return *VI::get_string(&live) == *VI::get_string(&kept);
		if (type == Variant::STRING_NAME) return *VI::get_string_name(&live) == *VI::get_string_name(&kept);
		return false;
	}

	static bool same_value(const Variant &live, const Entry &entry) {
		if (live.get_type() != entry.type) return false;
		switch (entry.type) {
			case Variant::BOOL: return static_cast<int64_t>(*VI::get_bool(&live)) == entry.integer;
			case Variant::INT: return *VI::get_int(&live) == entry.integer;
			case Variant::FLOAT: {
				uint64_t bits = 0;
				std::memcpy(&bits, VI::get_float(&live), sizeof(bits));
				return bits == entry.bits;
			}
			case Variant::STRING:
			case Variant::STRING_NAME: return same_text(live, entry.text);
			case Variant::PACKED_FLOAT64_ARRAY: {
				const godot::PackedFloat64Array &state = *VI::get_float64_array(&live);
				return state.size() == kStateSize && std::memcmp(state.ptr(), entry.state.data(), sizeof(entry.state)) == 0;
			}
			default: return false;
		}
	}

	static Dictionary refuse(const char *reason) {
		Dictionary result;
		result["ok"] = false;
		result["reason"] = reason;
		return result;
	}

public:
	// Once, outside the tick: snapshot `start` under _start_bytes' bounds. Refuses (and disarms) anything else.
	Dictionary prepare(const Variant &start) {
		ready_ = false;
		entries_.clear();
		if (start.get_type() != Variant::DICTIONARY) return refuse("start is not a dictionary");
		const Dictionary dict = start;
		if (dict.is_typed()) return refuse("start is a typed dictionary");
		const int64_t size = dict.size();
		if (size < 1 || size > kMaxFields) return refuse("start is empty or has too many fields");
		int64_t estimated = 128 + size * 48;
		bool has_state = false;
		std::vector<Entry> entries;
		entries.reserve(static_cast<std::size_t>(size));
		const godot::Array keys = dict.keys(); // preparation only
		if (keys.size() != size) return refuse("start keys changed while prepared");
		for (int64_t i = 0; i < size; ++i) {
			Entry entry;
			entry.key = keys[i];
			if (!text_type(entry.key.get_type())) return refuse("start key is not a String or StringName");
			const int64_t key_length = text_length(entry.key);
			if (key_length > kMaxKeyLength) return refuse("start key is too long");
			estimated += key_length * 4;
			const Variant &value = dict[entry.key];
			entry.type = value.get_type();
			switch (entry.type) {
				case Variant::BOOL: entry.integer = static_cast<int64_t>(static_cast<bool>(value)); break;
				case Variant::INT: entry.integer = static_cast<int64_t>(value); break;
				case Variant::FLOAT: {
					const double number = value;
					std::memcpy(&entry.bits, &number, sizeof(entry.bits));
					break;
				}
				case Variant::STRING:
				case Variant::STRING_NAME: {
					const int64_t length = text_length(value);
					if (length > kMaxTextLength) return refuse("start text is too long");
					estimated += length * 4;
					entry.text = value;
					break;
				}
				case Variant::PACKED_FLOAT64_ARRAY: {
					const godot::PackedFloat64Array state = value;
					if (godot::String(entry.key) != "state" || state.size() != kStateSize) {
						return refuse("only the 13-value state may be a packed array");
					}
					std::memcpy(entry.state.data(), state.ptr(), sizeof(entry.state));
					estimated += kStateSize * 8;
					has_state = true;
					break;
				}
				default: return refuse("start value is nested or of an unsupported type");
			}
			if (estimated > kMaxBytes) return refuse("start exceeds the encoded size bound");
			entries.push_back(entry);
		}
		if (!has_state) return refuse("start has no 13-value state");
		const godot::PackedByteArray encoded = godot::UtilityFunctions::var_to_bytes(start);
		if (encoded.is_empty() || encoded.size() > kMaxBytes) return refuse("start encoding exceeds the size bound");
		entries_ = std::move(entries);
		ready_ = true;
		Dictionary result;
		result["ok"] = true;
		result["reason"] = "";
		result["fields"] = static_cast<int64_t>(entries_.size());
		result["encoded_bytes"] = static_cast<int64_t>(encoded.size());
		return result;
	}

	// Per tick: true only when `start` equals the snapshot as described above. No allocation, no encoding.
	bool matches(const Variant &start) const {
		if (!ready_ || start.get_type() != Variant::DICTIONARY) return false;
		const Dictionary &dict = *VI::get_dictionary(&start);
		const std::size_t count = entries_.size();
		if (dict.size() != static_cast<int64_t>(count) || dict.is_typed()) return false;
		Variant iterator;
		bool valid = false;
		if (!start.iter_init(iterator, valid) || !valid) return false;
		for (std::size_t i = 0; i < count; ++i) {
			if (i > 0 && (!start.iter_next(iterator, valid) || !valid)) return false;
			const Variant key = start.iter_get(iterator, valid);
			if (!valid) return false;
			const Entry &entry = entries_[i];
			if (!same_text(key, entry.key) || !same_value(dict[key], entry)) return false;
		}
		return true;
	}

	bool ready() const { return ready_; }
};

} // namespace nk
