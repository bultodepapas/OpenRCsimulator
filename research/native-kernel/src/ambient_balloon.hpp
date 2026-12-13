// SC-BAL. Detached scenery state, sampled in NED metres on the accepted 240 Hz clock.
#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>

namespace ambient_balloon {

struct AirSample {
	double wind_n, wind_e, wind_down, density, temperature_k;
};

struct Pose {
	double north = 0, east = 0, down = 0, swing_x = 0, swing_z = 0;
	double glow = 0, flame = 0, coverage = 0;
};

class Director {
	struct Motion {
		double n = 520, e = 0, h = 105;
		double vn = 0, ve = 0, up = 0, temperature = 0;
		double swing_x = 0, swing_z = 0, rate_x = 0, rate_z = 0;
	};
	static constexpr double volume = 2200.0, mass = 300.0, cp = 1005.0;
	static constexpr double heat_w = 2e6, loss_w_k = 7000.0;
	static constexpr double diameter = 16.3, gravity = 9.80665, dt = 0.05;
	static constexpr int64_t pulse_ticks = 960, rest_ticks = 960;
	Motion previous_{}, current_{};
	AirSample air_{};
	int64_t origin_ = 0, last_ = 0, endpoint_ = 0, ignition_ = -10000;
	int64_t exit_tick_ = 0;
	int skin_ = 0, lod_ = 0;
	bool active_ = false;

	static double equilibrium(const AirSample &air) {
		return air.temperature_k / (1.0 - mass / (air.density * volume));
	}

	static bool eligible(const AirSample &air) {
		if (!(air.density >= 0.5 && air.density <= 1.6 && air.temperature_k >= 220 && air.temperature_k <= 330 &&
		      std::abs(air.wind_n) < 1e-8 && std::abs(air.wind_down) < 1e-8))
			return false;
		const double e = air.wind_e;
		if (!(std::abs(e) < 1e-8 || std::abs(e + 1.5) < 1e-8 || std::abs(e - 3.0) < 1e-8))
			return false;
		const double temp = equilibrium(air);
		return temp < 390 && (temp - air.temperature_k) * loss_w_k < heat_w * 0.5;
	}

	static double smooth(double fraction) {
		const double t = std::clamp(fraction, 0.0, 1.0);
		return t * t * (3.0 - 2.0 * t);
	}

	void command(int64_t elapsed) {
		const double target =
		    equilibrium(air_) + std::clamp(0.10 * (105.0 - current_.h) - 3.0 * current_.up, -3.0, 3.0);
		const double capacity = cp * air_.density * volume * air_.temperature_k / current_.temperature;
		if (elapsed - ignition_ >= pulse_ticks + rest_ticks &&
		    current_.temperature <= target - 2.0 * heat_w / capacity)
			ignition_ = elapsed;
	}

	double heated(double interval, bool firing) const {
		const double limit = air_.temperature_k + (firing ? heat_w / loss_w_k : 0.0);
		const double rate = loss_w_k * limit / (cp * air_.density * volume * air_.temperature_k);
		return limit / (1.0 + (limit / current_.temperature - 1.0) * std::exp(-rate * interval));
	}

	static void swing(double accel, double &angle, double &rate) {
		constexpr double length = 3.5, omega2 = gravity / length;
		rate += dt * (-accel / length - 1.10 * std::sqrt(omega2) * rate - omega2 * angle);
		angle += rate * dt;
	}

	void integrate(int64_t start) {
		const bool firing = start - ignition_ < pulse_ticks;
		const double displaced = air_.density * volume;
		const double hot = displaced * air_.temperature_k / heated(dt * 0.5, firing);
		const double inertia = mass + hot + 0.50 * displaced;
		const double k = 0.5 * air_.density * 0.5 * (3.141592653589793 * diameter * diameter / 4.0) / inertia;
		const double half_kick = 0.5 * dt * gravity * (displaced - hot - mass) / inertia;
		const double dn = current_.vn - air_.wind_n, de = current_.ve - air_.wind_e;
		const double attenuation = 1.0 / (1.0 + k * std::hypot(dn, de) * dt);
		const double vn = air_.wind_n + dn * attenuation, ve = air_.wind_e + de * attenuation;
		const double slip = current_.up + half_kick + air_.wind_down;
		const double up = -air_.wind_down + slip / (1.0 + k * std::abs(slip) * dt) + half_kick;
		current_.n += 0.5 * dt * (current_.vn + vn);
		current_.e += 0.5 * dt * (current_.ve + ve);
		current_.h += 0.5 * dt * (current_.up + up);
		swing((vn - current_.vn) / dt, current_.swing_x, current_.rate_x);
		swing((ve - current_.ve) / dt, current_.swing_z, current_.rate_z);
		current_.vn = vn;
		current_.ve = ve;
		current_.up = up;
		current_.temperature = heated(dt, firing);
	}

  public:
	bool active() const { return active_; }
	int skin() const { return skin_; }

	// The field owner establishes the stock Club layout and that the wind is uniform,
	// gust-free and steady over the entire pass before sampling at the birth position.
	static double start_east(double wind_e) { return wind_e > 1e-8 ? -245.0 : 245.0; }

	bool bind(int64_t tick, uint64_t seed, int skin_override, const AirSample &air,
			bool westward_successor = false) {
		*this = Director{};
		if (tick < 0 || !eligible(air) || skin_override < -1 || skin_override > 5)
			return false;
		origin_ = last_ = tick;
		if (westward_successor && std::abs(air.wind_e + 1.5) > 1e-8) return false;
		current_.e = westward_successor ? 495.0 : start_east(air.wind_e);
		current_.vn = air.wind_n;
		current_.ve = air.wind_e;
		current_.temperature = equilibrium(air);
		previous_ = current_;
		air_ = air;
		skin_ = skin_override < 0 ? int(seed % 6) : skin_override;
		exit_tick_ = std::abs(air.wind_e) < 1e-8 ? 0 : (air.wind_e > 0 ? 59200 : 118400);
		if (westward_successor) exit_tick_ = 158400; // +495 to -495 m at 1.5 m/s.
		active_ = true;
		command(0);
		return true;
	}

	template <typename Sampler> bool accept(int64_t tick, Sampler &&sample) {
		if (!active_ || tick == last_)
			return active_;
		if (tick <= last_ || tick - last_ != 1)
			return active_ = false;
		last_ = tick;
		const int64_t elapsed = tick - origin_;
		if (exit_tick_ && elapsed >= exit_tick_ + 12)
			return active_ = false;
		if (elapsed % 12)
			return true;
		previous_ = current_;
		integrate(elapsed - 12);
		endpoint_ = elapsed;
		// Expanded route hull (including suspension) stays within [510,530] north,
		// +/-506 east and [74,125] up. Reject a changed route, atmosphere or window.
		if (!(std::abs(current_.n - 520.0) <= 0.5 && std::abs(current_.e) <= 495.2 && current_.h >= 90.0 &&
		      current_.h <= 115.0))
			return active_ = false;
		const AirSample next = sample(current_.n, current_.e, -current_.h, tick);
		if (!eligible(next) || std::abs(next.wind_e - air_.wind_e) > 1e-8)
			return active_ = false;
		air_ = next;
		if (elapsed % 24 == 0)
			command(elapsed);
		return true;
	}

	// A presentation sample neither advances a tick nor requests weather. Subtract
	// integer origins first so long sessions retain sub-tick precision.
	Pose present(double fraction, double sun_elevation = -4.0, bool reduced_flashes = false) const {
		Pose pose;
		if (!active_ || !(fraction >= 0 && fraction <= 1) || !std::isfinite(sun_elevation))
			return pose;
		const double cursor = double(last_ - origin_) + fraction - 12.0;
		const double weight = std::clamp((cursor - double(endpoint_ - 12)) / 12.0, 0.0, 1.0);
		const auto mix = [weight](double a, double b) { return a + (b - a) * weight; };
		pose.north = mix(previous_.n, current_.n);
		pose.east = mix(previous_.e, current_.e);
		pose.down = -mix(previous_.h, current_.h);
		constexpr double limit = 0.05235987755982989;
		pose.swing_x = limit * std::tanh(mix(previous_.swing_x, current_.swing_x) / limit);
		pose.swing_z = limit * std::tanh(mix(previous_.swing_z, current_.swing_z) / limit);
		const double age = cursor - double(ignition_);
		// Visibility follows the Club's twilight transition. Only the heat
		// controller opens the burner; sun and flash settings affect display.
		const double night = smooth((3.0 - sun_elevation) / 7.0);
		const double contrast = 0.10 + 0.90 * night;
		const double rise = reduced_flashes ? 144.0 : 12.0;
		pose.glow = contrast * (reduced_flashes ? 0.32 : 1.0) *
					smooth(age / rise) * (1.0 - smooth((age - pulse_ticks) / 72.0));
		if (!reduced_flashes && age > 0 && age < pulse_ticks) {
			// Subtle change in jet length, locked to this burner and accepted time.
			const double seconds = age / 240.0;
			pose.flame = smooth(age / 12.0) * (0.94 + 0.04 * std::sin(13.0 * seconds) +
											  0.02 * std::sin(29.0 * seconds));
		}
		pose.coverage = exit_tick_ ? 1.0 - smooth((std::abs(pose.east) - 447.0) / 48.0) : 1.0;
		return pose;
	}

	// Called once per primary render frame. A camera change cannot reroute motion.
	int select_lod(double diameter_px, int tier_cap) {
		if (!active_ || !std::isfinite(diameter_px) || diameter_px < 0)
			return lod_ = 0;
		constexpr double cuts[] = {5.0, 64.0, 192.0};
		const int cap = std::clamp(tier_cap, 0, 3);
		lod_ = std::min(lod_, cap);
		while (lod_ > 0 && diameter_px < cuts[lod_ - 1] * 0.85)
			--lod_;
		while (lod_ < cap && diameter_px >= cuts[lod_] * (lod_ == 0 ? 1.0 : 1.15))
			++lod_;
		return lod_;
	}
};

} // namespace ambient_balloon
