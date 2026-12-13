// SC-FIREFLY-RT. Read-only presentation helper: a sparse firefly population for one flight. It never reads or
// writes simulation state; the presenter passes the accepted tick, the eye and the weather it already shows.
#include "ambient_fireflies.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/vector3.hpp>

namespace {
using namespace godot;
namespace ff = openrc::ambient_fireflies;

class OpenRCNativeFireflies : public RefCounted {
	GDCLASS(OpenRCNativeFireflies, RefCounted)
	ff::Population population_;
	bool ready_ = false;

  protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("configure", "seed", "sites"), &OpenRCNativeFireflies::configure);
		ClassDB::bind_method(D_METHOD("evaluate", "tick", "fraction", "eye", "sun_elevation_deg", "wind", "rain_mm_h",
		                              "reduced_flashes"),
		                     &OpenRCNativeFireflies::evaluate);
		ClassDB::bind_static_method("OpenRCNativeFireflies", D_METHOD("layout"), &OpenRCNativeFireflies::layout);
	}

  public:
	// sites: 5 values per site (x, y, z, patrol radius m, kind 0 meadow / 1 edge / 2 canopy / 3 reeds).
	bool configure(int64_t seed, const PackedFloat64Array &sites) {
		ready_ = false;
		if (sites.size() % 5 != 0)
			return false;
		std::vector<ff::Site> parsed;
		parsed.reserve(std::size_t(sites.size() / 5));
		for (int64_t i = 0; i < sites.size(); i += 5) {
			const double kind = sites[i + 4];
			if (kind != std::floor(kind))
				return false;
			parsed.push_back({{sites[i], sites[i + 1], sites[i + 2]}, sites[i + 3], int(kind)});
		}
		ready_ = population_.configure(uint32_t(seed), parsed);
		return ready_;
	}

	// [count, activity, then count rows of x, y, z, strength, female, distance], nearest first.
	PackedFloat64Array evaluate(int64_t tick, double fraction, const Vector3 &eye, double sun_elevation_deg,
	                            const Vector3 &wind, double rain_mm_h, bool reduced_flashes) {
		PackedFloat64Array out;
		if (!ready_) {
			out.resize(ff::header);
			out.fill(0.0);
			return out;
		}
		ff::Input in;
		in.tick = tick;
		in.fraction = fraction;
		in.eye = {eye.x, eye.y, eye.z};
		in.sun_elevation_deg = sun_elevation_deg;
		in.wind = {wind.x, wind.y, wind.z};
		in.rain_mm_h = rain_mm_h;
		in.reduced_flashes = reduced_flashes;
		const ff::Frame frame = population_.evaluate(in);
		out.resize(ff::header + int64_t(frame.count) * ff::row);
		double *w = out.ptrw();
		w[0] = frame.count;
		w[1] = frame.activity;
		std::copy(frame.rows.begin(), frame.rows.begin() + std::ptrdiff_t(frame.count) * ff::row, w + ff::header);
		return out;
	}

	// [capacity, row size, header size, max sites, visible distance m]
	static PackedFloat64Array layout() {
		PackedFloat64Array out;
		out.push_back(ff::capacity);
		out.push_back(ff::row);
		out.push_back(ff::header);
		out.push_back(ff::max_sites);
		out.push_back(ff::visible_m);
		return out;
	}
};
} // namespace

void register_openrc_native_fireflies() { godot::ClassDB::register_class<OpenRCNativeFireflies>(); }
