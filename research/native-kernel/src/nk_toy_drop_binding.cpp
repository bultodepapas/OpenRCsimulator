// TPD-11. Call boundary of toy_drop.hpp: the methods of app/accessories/parachute/toy_parachute.gd, except that
// configure() takes the weather as its snapshot inside the dictionary. It holds no Godot object and calls no script.
#include "nk_decoder.hpp"
#include "nk_rc_track_binding.hpp"
#include "nk_weather_binding.hpp"
#include "toy_drop.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

namespace {
using namespace godot;

class OpenRCNativeToyDrop : public RefCounted {
	GDCLASS(OpenRCNativeToyDrop, RefCounted)
	nk::toy::Drop drop_;

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("configure", "config"), &OpenRCNativeToyDrop::configure);
		ClassDB::bind_method(D_METHOD("press", "at"), &OpenRCNativeToyDrop::press);
		ClassDB::bind_method(D_METHOD("release", "at", "outlet", "clear"), &OpenRCNativeToyDrop::release);
		ClassDB::bind_method(D_METHOD("advance", "at", "turbulence"), &OpenRCNativeToyDrop::advance);
		ClassDB::bind_method(D_METHOD("set_gone", "indices"), &OpenRCNativeToyDrop::set_gone);
		ClassDB::bind_method(D_METHOD("carried_load", "at", "seat", "turbulence"), &OpenRCNativeToyDrop::carried_load);
		ClassDB::bind_method(D_METHOD("carried_mass"), &OpenRCNativeToyDrop::carried_mass);
		ClassDB::bind_method(D_METHOD("poses"), &OpenRCNativeToyDrop::poses);
		ClassDB::bind_method(D_METHOD("snapshot"), &OpenRCNativeToyDrop::snapshot);
		ClassDB::bind_method(D_METHOD("restore", "bytes"), &OpenRCNativeToyDrop::restore);
		ClassDB::bind_method(D_METHOD("current_tick"), &OpenRCNativeToyDrop::current_tick);
		ClassDB::bind_method(D_METHOD("remaining"), &OpenRCNativeToyDrop::remaining);
		ClassDB::bind_method(D_METHOD("busy"), &OpenRCNativeToyDrop::busy);
		ClassDB::bind_method(D_METHOD("next_due"), &OpenRCNativeToyDrop::next_due);
		ClassDB::bind_static_method("OpenRCNativeToyDrop", D_METHOD("backend"), &OpenRCNativeToyDrop::backend);
	}

public:
	// "" when ready, otherwise the reason and an unconfigured law.
	String configure(const Dictionary &config) {
		drop_ = nk::toy::Drop();
		nk::toy::Config out;
		nk::Decoder dec;
		if (!dec.only(config, "toys", {"start_tick", "diameters", "release_all", "carried", "pod_scale", "surfaces", "lake",
					"track", "solids", "weather"})) return dec.error.c_str();
		if (!dec.vec(config, "diameters", out.diameters, true)) return dec.error.c_str();
		const Variant start = config.get("start_tick", Variant());
		if (start.get_type() != Variant::INT) return "invalid start tick";
		out.start_tick = start;
		const Variant all = config.get("release_all", Variant()), carried = config.get("carried", Variant());
		if (all.get_type() != Variant::BOOL || carried.get_type() != Variant::BOOL) return "invalid release mode";
		out.release_all = all;
		out.carried = carried;
		const Variant scale = config.get("pod_scale", Variant());
		if (scale.get_type() != Variant::FLOAT) return "invalid pod scale";
		out.pod_scale = scale;
		Dictionary weather, lake, track;
		nk::WeatherBinding air;
		if (!dec.dict(config, "weather", weather, true) || !dec.vec(config, "surfaces", out.surfaces.values, true) ||
				!dec.vec(config, "solids", out.solids, true) || !dec.dict(config, "lake", lake, true) ||
				!dec.dict(config, "track", track, true) || !nk::decode_lake(dec, lake, out.lake)) return dec.error.c_str();
		const Dictionary prepared = air.prepare_weather(weather);
		if (!bool(prepared["ok"])) return prepared["error"];
		nk::RcTrackDecoder course;
		if (!course.decode(track, out.track)) return course.error.c_str();
		out.air.uniform = air.uniform_model();
		out.air.spatial = air.spatial_model();
		out.air.is_spatial = air.is_spatial();
		out.air.turbulent = out.air.uniform.has_turbulence;
		return drop_.configure(std::move(out));
	}

	bool press(int64_t at) { return drop_.press(at); }

	int64_t release(int64_t at, const PackedFloat64Array &outlet, bool clear) {
		return drop_.release(at, outlet.ptr(), outlet.size(), clear);
	}

	int64_t advance(int64_t at, const PackedFloat64Array &turbulence) {
		return drop_.advance(at, turbulence.ptr(), turbulence.size());
	}

	void set_gone(const PackedInt32Array &indices) { drop_.set_gone(indices.ptr(), indices.size()); }

	PackedFloat64Array carried_load(int64_t at, const PackedFloat64Array &seat, const PackedFloat64Array &turbulence) {
		nk::Vec3 force;
		PackedFloat64Array out;
		if (drop_.carried_load(at, seat.ptr(), seat.size(), turbulence.ptr(), turbulence.size(), force)) {
			out.resize(3);
			std::copy(force.begin(), force.end(), out.ptrw());
		}
		return out;
	}

	double carried_mass() const { return drop_.carried_mass(); }

	PackedFloat64Array poses() const {
		PackedFloat64Array out;
		out.resize(drop_.poses_size());
		drop_.poses(out.ptrw());
		return out;
	}

	PackedByteArray snapshot() const {
		PackedByteArray out;
		out.resize(drop_.snapshot_size());
		drop_.snapshot(out.ptrw());
		return out;
	}

	bool restore(const PackedByteArray &bytes) { return drop_.restore(bytes.ptr(), bytes.size()); }
	int64_t current_tick() const { return drop_.current_tick(); }
	int64_t remaining() const { return drop_.remaining(); }
	bool busy() const { return drop_.busy(); }
	int64_t next_due() const { return drop_.next_due(); }
	static String backend() { return "native"; }
};
} // namespace

void register_openrc_native_toy_drop() { godot::ClassDB::register_class<OpenRCNativeToyDrop>(); }
