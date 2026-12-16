# HELI-15c. Synthetic receiver to controller to articulated horn travel.
extends SceneTree

const Data := preload("res://physics/rotorcraft_data.gd")
const Monitor := preload("res://input/hx700_radio_monitor.gd")
const HX := "res://data/aircraft/hx700_electric_3d_experimental.json"
const PROFILE := {format = Monitor.FORMAT, input = "linear_unmixed_simulator_curves_and_rates",
	channel_order = ["roll", "pitch", "drive", "yaw", "arm", "collective", "bank", "hold"],
	rate_scales = [0.5, 0.75, 1.0]}
const OFF := [0, 0, -1, 0, -1, 0, -1, 1]
const ARM := [0, 0, -1, 0, 1, 0, -1, 1]
const RELEASE := [0, 0, -1, 0, 1, 0, -1, -1]
const ACTIVE := [0.5, -0.5, 0.6, 0.04, 1, -0.5, -1, -1]
var raw: Dictionary
var monitor := Monitor.new()
var zero := PackedFloat64Array([0, 0, 0])
var generation := 0
var tick := 0
var checks := 0
var failures := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	raw = Data.load_file(HX).raw
	_mapping()
	_switches()
	_recovery()
	_memory()
	_refusals()
	print("HELI-15c radio monitor: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func start(profile: Dictionary = PROFILE) -> void:
	generation += 1
	tick = 0
	check("start receiver", monitor.begin(raw, profile, generation).ok)


func send(values: Array) -> Dictionary:
	var result := monitor.sample(generation, tick, PackedFloat64Array(values), tick, zero, 0.0)
	tick += 1
	check("accepted tick %d" % tick, result.ok and result.tick == tick and not result.has("frame")
		and not result.radio.motor_enabled)
	return result


func _mapping() -> void:
	var profile := PROFILE.duplicate(true)
	profile.channel_order.reverse()
	start(profile)
	profile.rate_scales[0] = 0.1
	profile.channel_order.clear()
	var channels := ACTIVE.duplicate()
	channels.reverse()
	var first := send(channels)
	check("post-deadzone rates and FRD signs", first.desired_rad_s == PackedFloat64Array([1.5, -1.5, 0.08]))
	check("drive independent of negative collective", first.radio.drive_requested == 0.8
		and is_equal_approx(first.command_rad[0], -0.12) and first.radio.drive_preview == 0.0)
	check("high startup inhibited", not first.radio.armed and first.radio.held)
	start()
	var reference := send(ACTIVE)
	check("permutation preserves full mechanism", var_to_bytes(first.pose) == var_to_bytes(reference.pose))
	var mixed := ACTIVE.duplicate()
	mixed[3] = 0.025
	for pair: Array in [[-0.5, 0], [-0.4, 1], [-0.5, 1], [0.6, 2], [0.5, 2], [0.4, 1], [-0.6, 0]]:
		mixed[6] = pair[0]
		var sample := send(mixed)
		check("bank hysteresis", sample.radio.bank == pair[1] and not sample.radio.armed)
		check("preserve pitch and yaw deadzone", sample.command_rad[0] == reference.command_rad[0]
			and sample.desired_rad_s[2] == 0.0 and sample.desired_rad_s[0] == [1.5, 2.25, 3.0][pair[1]])


func engage() -> void:
	start()
	check("baseline", not send(OFF).radio.armed)
	check("fresh arm in hold", send(ARM).radio.armed)
	check("fresh hold release", not send(RELEASE).radio.held)


func _switches() -> void:
	engage()
	var sample := send(ACTIVE)
	check("independent preview", sample.radio.drive_preview == 0.8)
	sample.actual_rad[0] = NAN
	sample.held_rad[0] = NAN
	var held := ACTIVE.duplicate()
	held[4] = 0.6
	held[7] = -0.6
	held[6] = 1
	var repeat := send(held)
	check("maintained endpoints and detached telemetry", repeat.radio.armed and not repeat.radio.held
		and repeat.radio.drive_preview == 0.8 and is_finite(repeat.actual_rad[0]))
	held[7] = 1
	check("hold has priority", send(held).radio.drive_preview == 0.0)
	check("refuse unsafe release", send(ACTIVE).radio.held)
	check("centering cannot release", send(RELEASE).radio.held)
	check("return to hold", send(ARM).radio.held)
	check("fresh release", not send(RELEASE).radio.held)
	var disarm := ACTIVE.duplicate()
	disarm[4] = -1
	check("disarm dominates full input", send(disarm).radio.drive_preview == 0.0)
	check("simultaneous arm and release refused", not send(ACTIVE).radio.armed)
	for pair: Array in [[0, 0.051], [1, -0.051], [2, -0.999], [3, 0.051], [5, -0.08], [7, -1]]:
		send(OFF)
		var bad := ARM.duplicate()
		bad[pair[0]] = pair[1]
		check("refuse unsafe arm", not send(bad).radio.armed)
		check("consumed edge", not send(ARM).radio.armed)


func _recovery() -> void:
	for fault: String in ["loss", "generation", "receiver", "gyro", "phase", "switch", "missing", "invalid"]:
		engage()
		send(ACTIVE)
		var channels := PackedFloat64Array(ACTIVE)
		match fault:
			"loss": monitor.stop()
			"switch": channels[7] = 0.0
			"missing": channels.resize(6)
			"invalid": channels[2] = NAN
		var result := monitor.sample(generation + int(fault == "generation"), tick - int(fault == "receiver"),
			channels, tick + int(fault == "gyro"), zero, NAN if fault == "phase" else 0.0)
		check(fault, not result.ok and result.radio.held and not result.radio.armed
			and result.radio.drive_preview == 0.0 and not result.radio.motor_enabled)
		check("no stale retry", not monitor.sample(generation, tick, PackedFloat64Array(ACTIVE), tick, zero, 0.0).ok)
		check("no generation reuse", not monitor.begin(raw, PROFILE, generation).ok)
		start()
		check("reconnect high inhibited", not send(ACTIVE).radio.armed)
		check("returning hold insufficient", not send(ARM).radio.armed)
		send(OFF)
		check("fresh pickup after loss", send(ARM).radio.armed)


func _memory() -> void:
	start()
	var turn := OFF.duplicate()
	turn[3] = 0.4
	var unpowered := send(turn)
	check("disarmed proportional feedback only", unpowered.yaw_integral == 0.0 and not unpowered.radio.yaw_i_enabled)
	var trim: float = send(OFF).command_rad[3]
	send(ARM)
	check("no stored tail bias", send(RELEASE).command_rad[3] == trim)
	turn[4] = 1
	turn[7] = -1
	check("no winding at idle", send(turn).yaw_integral == 0.0)
	turn[2] = 1
	var active := send(turn)
	check("preview integrates", active.radio.yaw_i_enabled and is_equal_approx(active.yaw_integral, 0.8 / 240.0))
	var held := send(ARM)
	check("hold clears current and future correction", held.command_rad[3] == trim and held.yaw_integral == 0.0)
	check("neutral restart", send(RELEASE).command_rad[3] == trim)


func _refusals() -> void:
	for change: Dictionary in [{format = "v2"}, {input = "ccpm"}, {input = "external_rates"}, {expo = 0.1}, {rate_scales = [0, 1, 1]},
			{rate_scales = [true, 1, 1]}, {rate_scales = [1, NAN, 1]}, {rate_scales = [1, 1, 1.01]},
			{channel_order = ["roll", "pitch"]}, {channel_order = null}, {format = []},
			{channel_order = ["roll", "pitch", "drive", "yaw", "arm", "collective", "bank", "arm"]}]:
		generation += 1
		check("invalid profile", not monitor.begin(raw, PROFILE.merged(change, true), generation).ok)
	for pair: Array in [[0, INF], [5, -1.01], [4, 0.7], [6, -0.5], [7, -0.7]]:
		start()
		var bad := PackedFloat64Array(OFF)
		bad[pair[0]] = pair[1]
		check("invalid channel", not monitor.sample(generation, 0, bad, 0, zero, 0.0).ok)
	var start_frame := Monitor.FBL.begin(raw, 0, 0.0, 1,
		PackedFloat64Array(Monitor.RATES), PackedFloat64Array(Monitor.LAGS))
	for scale: float in [0.0, -0.5, INF, NAN, 1.01]:
		check("invalid FBL rate fraction", not Monitor.FBL.step(start_frame.frame, 0, 0,
			PackedFloat64Array([0, 0, 0, 0]), 0, zero, 0.0, scale).ok)
	engage()
	generation += 1
	check("refuse conflicting replacement", not monitor.begin(raw, PROFILE.merged({input = "ccpm"}, true), generation).ok)
	check("failed change terminates prior run",
		not monitor.sample(generation - 1, tick, PackedFloat64Array(ACTIVE), tick, zero, 0.0).ok)
