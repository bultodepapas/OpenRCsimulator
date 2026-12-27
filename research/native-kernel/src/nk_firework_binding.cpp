// Analytic display trajectory. No Godot scene access and no writes to the aircraft.
// One sample supplies both the mesh position and the tangent used by contact probes.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <cmath>

namespace {
using namespace godot;

class OpenRCNativeFireworkMotion : public RefCounted {
	GDCLASS(OpenRCNativeFireworkMotion, RefCounted)
	Vector3 initial_, wind_, boost_, position_, velocity_;
	double drag_ = 1.0, burn_ = 0.0, last_ = -1.0;

	void sample(double t) {
		if (last_ == t) return;
		last_ = t;
		// Integrate linear drag in the launch air mass. Subtract the delayed
		// acceleration response after burnout to keep speed continuous.
		const double f = -std::expm1(-drag_ * t) / drag_;
		const double q = (t - f) / drag_;
		const double coast = t > burn_ ? t - burn_ : 0.0;
		const double fc = coast == 0.0 ? 0.0 : -std::expm1(-drag_ * coast) / drag_;
		const double qc = (coast - fc) / drag_;
		for (int i = 0; i < 3; ++i) {
			const double relative = double(initial_[i]) - wind_[i];
			const double gravity = i == 1 ? -9.81 : 0.0;
			position_[i] = real_t(wind_[i] * t + relative * f + gravity * q + boost_[i] * (q - qc));
			velocity_[i] = real_t(wind_[i] + relative * (1.0 - drag_ * f) + gravity * f + boost_[i] * (f - fc));
		}
	}

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("configure", "initial", "wind", "boost", "drag", "burn"), &OpenRCNativeFireworkMotion::configure);
		ClassDB::bind_method(D_METHOD("position_at", "t"), &OpenRCNativeFireworkMotion::position_at);
		ClassDB::bind_method(D_METHOD("velocity_at", "t"), &OpenRCNativeFireworkMotion::velocity_at);
	}

public:
	void configure(Vector3 initial, Vector3 wind, Vector3 boost, double drag, double burn) {
		initial_ = initial;
		wind_ = wind;
		boost_ = boost;
		drag_ = drag;
		burn_ = burn;
		last_ = -1.0;
	}
	Vector3 position_at(double t) { sample(t); return position_; }
	Vector3 velocity_at(double t) { sample(t); return velocity_; }
};
} // namespace

void register_openrc_native_firework_motion() { godot::ClassDB::register_class<OpenRCNativeFireworkMotion>(); }
