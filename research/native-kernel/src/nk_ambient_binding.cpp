// SC-SKY-01. A read-only presentation consumer in the verified package. Each
// instance belongs to one accepted flight generation. No kernel callbacks.
#include "ambient_balloon_transfer.hpp"
#include "ambient_habitat.hpp"
#include "ambient_passes.hpp"
#include "mountain_shower.hpp"
#include "nk_weather_binding.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector2i.hpp>

namespace {
using namespace godot;
namespace habitat = openrc::ambient_habitat;
using Buffer = PackedFloat64Array;
using Ticket = PackedInt64Array;
enum Feature { witness = 1, balloon = 2, passes = 4, insects = 8, spray = 16, rainbow = 32 };
constexpr int transfer_study = 64; // Dedicated fixed-camera fixture, excluded from configure().
constexpr int habitat_bits = insects | spray | rainbow;
constexpr int schema = 1;
constexpr double dt = 1.0 / 240.0;

template <class T> Buffer pack(const T &values) {
	Buffer out;
	out.resize(values.size());
	std::copy(values.begin(), values.end(), out.ptrw());
	return out;
}

class OpenRCNativeAmbient : public RefCounted {
	GDCLASS(OpenRCNativeAmbient, RefCounted)
	nk::WeatherBinding weather_;
	ambient_balloon::Director balloon_;
	ambient_balloon::TransferDirector transfer_;
	ambient_balloon::TransferClearance corridor_;
	ambient_passes::State passes_;
	habitat::State habitat_;
	std::array<habitat::Point, 5> anchors_{};
	const std::vector<nk::R> empty_aux_;
	int64_t session_ = 0, generation_ = 0, origin_ = 0, last_ = 0, serial_ = 0;
	int64_t field_ = 0, requested_ = 0;
	int features_ = 0, fixture_ = 0, tier_ = 1;
	uint32_t seed_ = 0;
	bool ready_ = false;

	ambient_balloon::AirSample air(double n, double e, double d, int64_t tick) const {
		const nk::R ned[3] = {n, e, d};
		const auto wind = weather_.wind(ned, double(tick) * dt, empty_aux_, -1, dt);
		const auto at = weather_.air(d);
		return {wind[0].v, wind[1].v, wind[2].v, at.density.v, at.temperature_k.v};
	}

	// pilot_north: NED eye (0,0,-1.7), target (300,0,-8). The signed
	// clearance applies only to this lens, complete hull and internal raster.
	static bool reference_view(const Buffer &v) {
		if (v.size() != 43)
			return false;
		for (double value : v)
			if (!std::isfinite(value))
				return false;
		const double length = std::hypot(300., 6.3);
		const double up = 6.3 / length, north = 300. / length;
		const std::array<double, 12> axes{0, 1.7, 0, 0, up, -north, 1, 0, 0, 0, north, up};
		for (unsigned i = 0; i < axes.size(); ++i)
			if (std::abs(v[1 + i] - axes[i]) > 1e-5)
				return false;
		return v[13] > 0 && v[13] < 400 && v[14] > 600 && std::abs(v[15] - 50.) < 1e-6 &&
			   std::abs(v[16] - 16. / 9.) < 1e-6 && v[17] == 1080 && v[18] >= 2 && v[18] <= 8;
	}

	Array transfer_frame(const Ticket &ticket, const Buffer &v) {
		auto proof = corridor_;
		proof.fixed_reference = uint64_t(ticket[6]) == proof.view && reference_view(v);
		proof.far_slots = int(v[18]);
		// A paused cut can withdraw a reservation without a motion sample.
		transfer_.accept(last_, proof, [this](double n, double e, double d, int64_t at) { return air(n, e, d, at); });
		corridor_.fixed_reference = proof.fixed_reference;
		corridor_.far_slots = proof.far_slots;
		const auto slots = transfer_.present(v[0], v[19], v[21] != 0.0);
		Ticket identities;
		Buffer values;
		identities.resize(6); // pass ID, skin, submitted LOD for each physical slot
		values.resize(16);	  // XYZ, two swing angles, glow, flame, coverage
		int draws = 0;
		for (int i = 0; i < 2; ++i) {
			const auto &slot = slots[i];
			const auto &p = slot.pose;
			const double depth = (-p.down - v[2]) * v[5] - p.north * v[6];
			const double slope = std::tan(25. * ambient_passes::pi / 180.) * (16. / 9.);
			// Support of the conservative upright hull against either side plane,
			// including its 0.5 m horizontal margin and 14.2 m vertical reach.
			const double side = depth * slope + 8.65 * std::hypot(1., slope * v[6]) + 14.2 * std::abs(slope * v[5]);
			const bool draw = proof.fixed_reference && slot.id && p.coverage > 0 && std::abs(p.east) <= side;
			identities.set(3 * i, static_cast<int64_t>(slot.id));
			identities.set(3 * i + 1, slot.skin);
			identities.set(3 * i + 2, draw ? 1 : 0);
			const std::array<double, 8> pose{
				p.east, -p.down, -p.north, p.swing_x, p.swing_z, p.glow, p.flame, p.coverage};
			std::copy(pose.begin(), pose.end(), values.ptrw() + 8 * i);
			draws += draw;
		}
		Array out;
		out.push_back(ticket);
		out.push_back(draws);
		out.push_back(identities);
		out.push_back(values);
		return out;
	}

  protected:
	static void _bind_methods() {
		ClassDB::bind_static_method("OpenRCNativeAmbient", D_METHOD("mountain_shower_strength", "seed", "seconds"),
									&habitat::mountain_shower_strength);
		ClassDB::bind_method(D_METHOD("configure", "identity", "weather", "anchors"), &OpenRCNativeAmbient::configure);
		ClassDB::bind_method(D_METHOD("configure_transfer", "identity", "weather", "view", "camera", "through_tick"),
							 &OpenRCNativeAmbient::configure_transfer);
		ClassDB::bind_method(D_METHOD("blackbird_tick_window"), &OpenRCNativeAmbient::blackbird_tick_window);
		ClassDB::bind_method(D_METHOD("blackbird_route"), &OpenRCNativeAmbient::blackbird_route);
		ClassDB::bind_method(D_METHOD("accept", "generation", "first", "last"), &OpenRCNativeAmbient::accept);
		ClassDB::bind_method(D_METHOD("evaluate", "ticket", "view"), &OpenRCNativeAmbient::evaluate);
	}

  public:
	Vector2i blackbird_tick_window() const {
		return {ambient_passes::pass_first_tick, ambient_passes::pass_end_tick};
	}

	PackedVector3Array blackbird_route() const {
		PackedVector3Array endpoints;
		if (ready_ && fixture_ == ambient_passes::blackbird) {
			const auto route = ambient_passes::blackbird_route(seed_);
			for (double t : {-ambient_passes::pass_half_time, ambient_passes::pass_half_time}) {
				const auto p = ambient_passes::pass_position(route, t);
				endpoints.push_back(Vector3(p[0], p[1], p[2]));
			}
		}
		return endpoints;
	}

	bool configure(const Ticket &id, const Dictionary &weather, const PackedVector3Array &anchors) {
		ready_ = false;
		// schema/session/generation/birth/feature mask/forced pass/seed/skin/detail/field
		if (id.size() != 10 || id[9] <= 0 || id[0] != schema || id[1] <= 0 || id[2] <= 0 || id[3] < 0 ||
			id[3] > (int64_t(1) << 48) || id[4] < 1 || id[4] > 63 || id[5] < 0 || id[5] > ambient_passes::saucer ||
			id[6] < 0 || id[6] > UINT32_MAX || id[7] < -1 || id[7] > 5 || id[8] < 1 || id[8] > 3)
			return false;
		if ((id[4] & witness) && id[4] != witness)
			return false;
		if (id[4] != witness) {
			weather_.prepare_weather(weather);
			if (!weather_.ready() || weather_.is_spatial() || bool(weather["has_turbulence"]))
				return false;
			const Buffer uniform = weather["uniform"];
			if (uniform[2] != 0.0 || uniform[3] != 0.0)
				return false;
		}
		if ((id[4] & habitat_bits) && anchors.size() != 5)
			return false;
		for (int i = 0; i < 5 && i < anchors.size(); ++i) {
			const Vector3 v = anchors[i];
			anchors_[i] = {v.x, v.y, v.z};
		}
		field_ = id[9];
		requested_ = id[4];
		session_ = id[1];
		generation_ = id[2];
		origin_ = last_ = id[3];
		features_ = int(id[4]);
		fixture_ = int(id[5]);
		seed_ = uint32_t(id[6]);
		tier_ = int(id[8]);
		serial_ = 0;
		passes_ = {};
		habitat_ = {};
		if (features_ & balloon) {
			// Uniform wind and the same 105 m altitude everywhere on the entry ellipse.
			const auto sample = air(520, 0, -105, origin_);
			if (!balloon_.bind(origin_, seed_, int(id[7]), sample))
				features_ &= ~balloon;
		}
		return ready_ = features_ != 0;
	}

	// Only the detached render fixture can guarantee its stationary camera,
	// certified stock corridor, static weather and two draws for this horizon.
	bool configure_transfer(const Ticket &id, const Dictionary &weather, const Buffer &v, int64_t camera,
							int64_t through_tick) {
		ready_ = false;
		if (id.size() != 10 || id[4] != transfer_study || id[5] != 0 || id[8] != 1 || camera <= 0 || through_tick < 0 ||
			through_tick > (int64_t(1) << 48) || !reference_view(v))
			return false;
		Ticket solo = id;
		solo.set(4, balloon);
		if (!configure(solo, weather, PackedVector3Array()))
			return false;
		corridor_ = {uint64_t(field_), uint64_t(generation_), uint64_t(camera), through_tick, int(v[18]), true};
		requested_ = features_ = transfer_study;
		return ready_ = transfer_.bind(origin_, seed_, int(id[7]), air(520, 245, -105, origin_), corridor_);
	}

	bool accept(int64_t generation, int64_t first, int64_t end) {
		if (!ready_ || generation != generation_)
			return false;
		if (first < origin_ || end < first || end > (int64_t(1) << 48))
			return ready_ = false;
		if (end <= last_)
			return true;
		if (first != last_ + 1 || end - first >= 12)
			return ready_ = false;
		if (features_ == transfer_study) {
			for (int64_t t = first; t <= end; ++t)
				transfer_.accept(t, corridor_,
								 [this](double n, double e, double d, int64_t at) { return air(n, e, d, at); });
		}
		if ((features_ & balloon) && balloon_.active()) {
			for (int64_t t = first; t <= end; ++t) {
				if (!balloon_.accept(t, [this](double n, double e, double d, int64_t at) { return air(n, e, d, at); }))
					break;
			}
		}
		last_ = end;
		return true;
	}

	Array evaluate(const Ticket &ticket, const Buffer &v) {
		// Ticket = schema, session, transition, field, settings, accepted tick,
		// primary camera, serial, appearance. Both payloads are returned atomically.
		if (!ready_ || ticket.size() != 9 || ticket[0] != schema || ticket[1] != session_ || ticket[2] != generation_ ||
			ticket[3] != field_ || ticket[4] != requested_ || ticket[6] <= 0 || ticket[8] <= 0 || ticket[5] != last_ ||
			ticket[7] <= serial_ || (v.size() != 43 && !(fixture_ == ambient_passes::blackbird && v.size() == 49)))
			return {};
		for (const auto &value : v)
			if (!std::isfinite(value))
				return {};
		if (v[0] < 0 || v[0] > 1 || v[13] <= 0 || v[14] <= v[13] || v[15] <= 0 || v[15] >= 179 || v[16] <= 0 ||
			v[17] < 1 || v[17] > 32768 || v[18] < 0 || v[18] > 8)
			return {};
		serial_ = ticket[7];
		if (features_ == transfer_study)
			return transfer_frame(ticket, v);
		int spare = int(v[18]);
		int draws = 0;
		Buffer ball, traffic, local;
		const auto vec = [&](int i) -> ambient_passes::Vec { return {v[i], v[i + 1], v[i + 2]}; };
		const auto point = [&](int i) -> habitat::Point { return {v[i], v[i + 1], v[i + 2]}; };
		if (features_ & witness)
			draws = spare > 0;
		if ((features_ & balloon) && balloon_.active()) {
			const auto p = balloon_.present(v[0], v[19], v[21] != 0.0);
			const double x = p.east - v[1], y = -p.down - v[2], z = -p.north - v[3];
			const double depth = x * v[4] + y * v[5] + z * v[6];
			const double half = std::tan(v[15] * ambient_passes::pi / 360.0);
			int lod = 0;
			if (depth + 12 >= v[13] && depth - 12 <= v[14] && p.coverage > 0 &&
				std::abs(x * v[7] + y * v[8] + z * v[9]) <= depth * half * v[16] + 20 &&
				std::abs(x * v[10] + y * v[11] + z * v[12]) <= depth * half + 20)
				lod = balloon_.select_lod(16.3 * v[17] / (2 * half * std::max(1., depth)), tier_);
			if (!spare)
				lod = 0;
			if (lod) {
				ball = pack(std::array<double, 10>{p.east, -p.down, -p.north, p.swing_x, p.swing_z, p.glow,
												   p.flame, p.coverage, double(balloon_.skin()),
												   double(lod)});
				++draws; // Every shipped LOD has one indexed surface.
			}
		}
		if (features_ & passes) {
			ambient_passes::Input in;
			in.tick = last_ - origin_;
			in.fraction = v[0];
			in.seed = seed_;
			in.fixture = static_cast<ambient_passes::Fixture>(fixture_);
			in.traffic = in.meteors = true;
			in.eye = vec(1);
			in.forward = vec(4);
			in.right = vec(7);
			in.up = vec(10);
			in.near_m = v[13];
			in.far_m = v[14];
			in.vfov_deg = v[15];
			in.aspect = v[16];
			in.pixel_height = int(v[17]);
			in.grants = spare - draws;
			in.sun_deg = v[19];
			in.clear = v[20] != 0;
			in.reduced_flashes = v[21] != 0;
			in.history = v[22] != 0;
			in.moon = v[42];
			in.wind_e = v[39];
			in.wind_n = v[40];
			if (fixture_ == ambient_passes::blackbird && v.size() == 49) {
				in.listener = vec(43);
				in.sound_speed = v[46];
				in.witness = v[47] == 1.;
				in.sound_allowed = v[48] == 1.;
			}
			const auto f = ambient_passes::sample(passes_, in);
			draws += (f[0] > 0) + (f[1] > 0) + (f[2] > 0);
			traffic = pack(f);
		}
		if (features_ & habitat_bits) {
			habitat::Input in;
			in.tick = uint64_t(last_ - origin_);
			in.fraction = v[0];
			in.seed = seed_;
			in.cut = !v[22];
			in.anchors = anchors_;
			in.eye = point(1);
			in.toward_sun = point(23);
			in.direct_rgb = point(26);
			in.storm_center = point(29);
			in.storm_radii = point(32);
			in.solar_elevation_deg = v[19];
			in.rain_mm_h = v[35];
			in.spray_incident = v[36];
			in.storm_incident = v[37];
			in.storm_wetness = v[38];
			in.reduced_flashes = v[21] != 0;
			const auto sample = air(0, 0, 0, last_);
			in.wind = {sample.wind_e, -sample.wind_down, -sample.wind_n};
			in.spray = features_ & spray;
			in.rainbow = features_ & rainbow;
			in.fireflies = features_ & insects;
			auto frame = habitat::sample(habitat_, in);
			int available = spare - draws;
			// Resolve actual positive requests: an empty water source cannot deny
			// the habitat batch. Priority is local spray, storm, then insects.
			for (int lane : {2, 1, 0}) {
				if (frame.packet[lane] <= 0)
					continue;
				if (available)
					--available;
				else
					frame.packet[lane] = 0;
			}
			local = pack(frame.packet);
			draws += (local[0] > 0) + (local[1] > 0) + (local[2] > 0);
		}
		if (draws > spare)
			return {};
		Array out;
		out.push_back(ticket);
		out.push_back(draws);
		out.push_back(ball);
		out.push_back(traffic);
		out.push_back(local);
		return out;
	}
};
} // namespace

void register_openrc_native_ambient() { godot::ClassDB::register_class<OpenRCNativeAmbient>(); }
