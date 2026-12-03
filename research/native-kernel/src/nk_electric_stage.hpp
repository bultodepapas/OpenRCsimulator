// Godot-independent prepared electric source for repeated flight stages.
// Numeric model fields are detached during preparation; endpoint events and
// the ESC supervisor remain owned by the session.
#pragma once

#include <array>
#include <utility>
#include <vector>

#include "nk_battery.hpp"
#include "nk_pack_ecm.hpp"

namespace nk {

enum class ElectricBatteryKind { FixedVoltage, OcvResistance, PackEcm };

struct ElectricStagePoint {
	bool ok = false;
	// Torque, motor current, pack/bus current, bus voltage.
	std::array<R, 4> values{};
	std::vector<R> rates;
};

struct ElectricPreparedSource {
	bool ready = false;
	ElectricBatteryKind kind = ElectricBatteryKind::FixedVoltage;
	ElectricMotorModel motor;
	R fixed_voltage = 0.0;
	OcvBatteryModel ocv;
	PackEcmModel pack;

	// block contains only the battery sub-block. The session owns and validates
	// the complete layout, tick-held throttle, and discrete source state.
	ElectricStagePoint evaluate(R rpm, R duty, const R *block, int size, bool enabled,
			R ambient_k, R cooling_mps) const {
		ElectricStagePoint out;
		PackEcmPoint pack_point;
		evaluate(rpm, duty, block, size, enabled, ambient_k, cooling_mps, out, pack_point);
		return out;
	}

	// NK-13: the same point written into `out`, with `pack_point` as the pack's working storage; both are the
	// caller's kept storage. `out` is reset first as a fresh point.
	void evaluate(R rpm, R duty, const R *block, int size, bool enabled, R ambient_k, R cooling_mps,
			ElectricStagePoint &out, PackEcmPoint &pack_point) const {
		out.ok = false;
		out.values = {};
		out.rates.clear();
		if (!ready) return;
		if (kind == ElectricBatteryKind::FixedVoltage) {
			if (size != 0) return;
			const ElectricMotorPoint point = electric_motor_evaluate(rpm, duty, fixed_voltage, motor, enabled);
			if (!point.ok) return;
			out.values = {point.shaft_torque_nm, point.motor_current_a, point.battery_current_a, fixed_voltage};
		} else if (kind == ElectricBatteryKind::OcvResistance) {
			const OcvBatteryPoint point = ocv_battery_stage(rpm, duty, block, size, ocv, motor, enabled);
			if (!point.ok) return;
			out.values = {point.motor.shaft_torque_nm, point.motor_current_a, point.pack_current_a, point.bus_voltage_v};
			out.rates.assign(point.rates.begin(), point.rates.end());
		} else if (kind == ElectricBatteryKind::PackEcm) {
			pack_ecm_stage(rpm, duty, block, size, pack, motor, enabled, ambient_k, cooling_mps, pack_point);
			if (!pack_point.ok) return;
			out.values = {pack_point.motor.shaft_torque_nm, pack_point.motor_current_a, pack_point.pack_current_a,
				pack_point.bus_voltage_v};
			out.rates.assign(pack_point.rates.begin(), pack_point.rates.end());
		} else {
			return;
		}
		out.ok = true;
	}
};

} // namespace nk
