// Small numeric controls for a stopped glow propeller: it holds still and never turns backwards.
// Built with the locked compiler and floating-point flags, without Godot.
#include <cmath>
#include <cstdio>
#include <limits>

#include "src/nk_glow_stage.hpp"

namespace {

int failures = 0;
int checks = 0;
const char *family_name = "";

void check(bool condition, const char *name) {
	++checks;
	if (!condition) {
		++failures;
		std::fprintf(stderr, "FAIL %s %s\n", family_name, name);
	}
}

struct Fixture {
	std::array<nk::R, 13> body{};
	std::array<nk::R, 6> external{};
	std::array<nk::R, 19> values{};
	nk::PropModel prop;
	nk::GlowLifecycleModel lifecycle;
	nk::GlowLifecycleState state;
	nk::GlowLifecyclePoint life;
	nk::GlowBladePoint blade;
	nk::LiquidMassProperties mass;

	explicit Fixture(nk::GlowFamily family) {
		body[6] = 1.0;
		values[12] = 1.0;
		prop.rotor_inertia = 0.125;
		lifecycle.throttle_capacity_m3_s = 1.0;
		auto &source = lifecycle.source;
		source.family = family;
		source.max_rpm = 100.0;
		source.displacement_m3 = 1.0e-6;
		source.oil_fraction = 0.0;
		source.stoich_air_fuel_ratio = 14.7;
		source.fuel_lhv_j_kg = 4.0e7;
		source.breathing = {0.0, 1.0, 100.0, 1.0};
		source.trapping_efficiency = {0.0, 1.0, 100.0, 1.0};
		source.pumping_pressure = {0.0, 0.0, 100.0, 0.0};
		source.mechanical_torque_nm = {0.0, 0.125, 100.0, 0.125};
		source.combustion_efficiency = {0.0, 1.0, 2.0, 1.0};
		source.indicated_efficiency = {0.0, 1.0, 100.0, 1.0};
		source.valve_torque_nm = {0.0, 0.0625, 100.0, 0.0625};
		state.air_fraction = 1.0;
		life.ok = true;
		life.source.shaft_torque_nm = 0.0;
		blade.ok = true;
		mass.ok = true;
		mass.mass_kg = 1.0;
		mass.inertia = {1.0, 1.0, 1.0, 0.0, 0.0, 0.0};
		mass.inverse = mass.inertia;
	}

	nk::GlowCoupledStage run() const {
		return nk::glow_coupled_stage(body.data(), external.data(), values.data(), prop, lifecycle, state,
				life, blade, mass, 1.0, 9.80665);
	}
};

bool held(const nk::GlowCoupledStage &stage) {
	return stage.ok && stage.derivative[0].v == 0.0;
}

enum class FeedCase { Healthy, LowFails, HighFails, InvalidTarget, InteriorFails };

bool feed_solves(FeedCase which) {
	return nk::glow_feed_solve<int>([&](nk::R factor) {
		nk::GlowFeedProbe<int> probe;
		const bool low = factor.v == 0.0;
		const bool high = factor.v == 2.0;
		if ((which == FeedCase::LowFails && low) || (which == FeedCase::HighFails && high) ||
				(which == FeedCase::InteriorFails && !low && !high)) return probe;
		probe.ok = true;
		probe.target_factor = which == FeedCase::InvalidTarget && high ? 3.0 : 1.0;
		return probe;
	}, 1.0).ok;
}

void run_family(nk::GlowFamily family) {
	family_name = family == nk::GlowFamily::TwoStroke ? "glow_2t" : "glow_4t";
	const int before = failures;
	Fixture fixture(family);
	const double friction = family == nk::GlowFamily::TwoStroke ? 0.125 : 0.1875;
	const double valve = family == nk::GlowFamily::TwoStroke ? 0.0 : 0.0625;
	const double cycle = family == nk::GlowFamily::TwoStroke ? 1.0 : 2.0;
	const nk::R breathing = nk::glow_source_table_sample(fixture.lifecycle.source.breathing, 0.001);
	const nk::R admission = nk::glow_carb_admission(fixture.state.air_fraction, 0.001, breathing,
			fixture.lifecycle.source.displacement_m3, cycle, fixture.lifecycle.throttle_capacity_m3_s);
	const auto coast = nk::glow_source_evaluate(fixture.lifecycle.source, 0.001, admission, 1.0, 1.0, false, 1.0);
	check(coast.ok && coast.valve_torque_nm.v == valve && -coast.shaft_torque_nm.v == friction &&
			coast.cycle_frequency_hz.v == 0.001 / (60.0 * cycle),
			"fixture uses its family's cycle and exactly representable static friction");

	const double infinity = std::numeric_limits<double>::infinity();
	fixture.blade.torque_nm = friction;
	check(held(fixture.run()), "demand equals -friction: hold");
	fixture.blade.torque_nm = std::nextafter(friction, 0.0);
	check(held(fixture.run()), "adjacent demand above -friction: hold");
	fixture.blade.torque_nm = std::nextafter(friction, infinity);
	check(held(fixture.run()), "adjacent demand below -friction: hold, because the shaft has no reverse");
	fixture.blade.torque_nm = 100.0 * friction;
	const auto hard = fixture.run();
	check(held(hard), "demand far below -friction: hold");
	bool still = true;
	for (int i = 0; i < 3; ++i) still = still && hard.rotor[i].v == 0.0 && hard.loads[i + 3].v == 0.0;
	check(still, "a held propeller carries no spin and passes no torque to the airframe");
	fixture.blade.torque_nm = -friction;
	check(held(fixture.run()), "demand equals +friction: hold");
	fixture.blade.torque_nm = std::nextafter(-friction, -infinity);
	const auto forward = fixture.run();
	check(forward.ok && forward.derivative[0].v > 0.0, "adjacent demand above +friction: starts to turn forward");

	fixture.blade.torque_nm = 2.0 * friction;
	fixture.values[0] = -0.0;
	check(held(fixture.run()), "negative zero is a stopped propeller");
	fixture.values[0] = -0.001;
	const auto moving_left = fixture.run();
	check(moving_left.ok && moving_left.derivative[0].v < 0.0, "negative trial RPM is a moving left limit");
	fixture.values[0] = 0.0;

	Fixture invalid_source = fixture;
	if (family == nk::GlowFamily::TwoStroke) invalid_source.lifecycle.source.trapping_efficiency.clear();
	else invalid_source.lifecycle.source.valve_torque_nm.clear();
	check(!invalid_source.run().ok, "a missing family-specific source table is refused");
	fixture.external[0] = std::numeric_limits<double>::quiet_NaN();
	check(!fixture.run().ok, "nonfinite external loads are refused");
	fixture.external[0] = 0.0;
	fixture.prop.has_axis = true;
	fixture.prop.axis[0] = 2.0;
	fixture.prop.axis[1] = 0.0;
	fixture.prop.axis[2] = 0.0;
	check(!fixture.run().ok, "an invalid propeller axis is refused");
	fixture.prop.axis[0] = 1.0;
	fixture.prop.rotor_inertia = 1.0;
	check(!fixture.run().ok, "singular coupled inertia is refused");

	check(feed_solves(FeedCase::Healthy), "a healthy fuel-feed solve succeeds");
	for (FeedCase mode : {FeedCase::LowFails, FeedCase::HighFails, FeedCase::InvalidTarget, FeedCase::InteriorFails})
		check(!feed_solves(mode), "a failed fuel-feed probe refuses the stage");
	if (failures == before) std::printf("NK3_GLOW_REST_BOUNDARY family=%s verdict=pass\n", family_name);
}

} // namespace

int main() {
	run_family(nk::GlowFamily::TwoStroke);
	run_family(nk::GlowFamily::FourStroke);
	std::printf("NK3 glow rest boundaries: %d checks, %d failed\n", checks, failures);
	return failures == 0 ? 0 : 1;
}
