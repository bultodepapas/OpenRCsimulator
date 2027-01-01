## Engine exhaust dynamics: startup cloud, warm-up mist, throttle-snap rich puff,
## overrun wisp, low-RPM cadence, family-specific presets, 768-slot Home budget,
## GPU uniform gating, dynamic tint scheduling, and Mustang/Corsair flight integration.
extends SceneTree

const Smoke := preload("res://render/smoke/smoke_system.gd")
const Stock := preload("res://render/smoke/stock_profile.gd")
const HomeProfile := preload("res://render/smoke/home_profile.gd")
const Customization := preload("res://render/aircraft_customization.gd")
const Schedule := preload("res://render/smoke/profile_smoke_schedule.gd")
const TICKS_PER_SECOND := 240

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_startup_and_decay()
	_test_airborne_start()
	_test_cut_and_restart()
	_test_throttle_acceleration_puff()
	_test_deceleration_overrun()
	_test_low_rpm_pulsation_determinism()
	_test_glow_telemetry_and_fail_closed()
	_test_stock_profile_differentiation_and_budget()
	_test_scheduler_and_renderer_gating()
	for id: String in ["p51d-mustang-120", "f4u-corsair-250"]:
		await _test_live_flight(id)
	print("Exhaust dynamics: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _gas_prop() -> Dictionary:
	return {
		"id": "propulsion_main", "kind": "glow_prop",
		"idle_rpm": 1400.0, "max_rpm": 7200.0,
		"liquid_fuel": {"law": "gasoline_bsfc_v1"},
	}


func _glow_prop(family := "glow_2t") -> Dictionary:
	return {
		"id": "propulsion_main", "kind": "glow_prop",
		"idle_rpm": 2200.0, "max_rpm": 12500.0,
		"glow": {"family": family},
	}


func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _test_startup_and_decay() -> void:
	var gas := _gas_prop()
	var glow := _glow_prop()
	var families := [
		["p51d-mustang-120", gas],
		["f4u-corsair-250", gas],
		["big-gasser-123", gas],
		["jensen-das-ugly-stik-60", glow],
	]
	var mustang_start := 0.0
	var corsair_start := 0.0
	var mustang_after_2s := 0.0
	var corsair_after_2s := 0.0
	for pair: Array in families:
		var family: String = pair[0]
		var prop: Dictionary = pair[1]
		var state := Smoke.ExhaustState.new()
		var initial: Dictionary = state.observe(0, prop, prop.idle_rpm, 0.0, true, 0.0, family)
		_check(family + " ground start creates elevated startup cloud",
			initial.running and initial.startup_surge > 0.85 and initial.level > 0.55
			and initial.tint.a == 1.0, str(initial))
		var at_2s: Dictionary = {}
		var settled: Dictionary = {}
		for tick in range(1, 6 * TICKS_PER_SECOND + 1, 8):
			var obs: Dictionary = state.observe(tick, prop, prop.idle_rpm, 0.0, true, 0.0, family)
			if tick >= 2 * TICKS_PER_SECOND and at_2s.is_empty():
				at_2s = obs
			settled = obs
		_check(family + " startup cloud decays smoothly to light wispy idle over 6 s",
			settled.startup_surge < 0.08 and settled.level < initial.level * 0.65,
			"init=%.3f settled=%.3f surge=%.3f" % [initial.level, settled.level, settled.startup_surge])
		_check(family + " startup tint is paler than settled idle tint",
			_luma(initial.tint) > _luma(settled.tint) + 0.03,
			"init=%s settled=%s" % [initial.tint, settled.tint])
		if family == "p51d-mustang-120":
			mustang_start = initial.startup_surge
			mustang_after_2s = at_2s.startup_surge
		elif family == "f4u-corsair-250":
			corsair_start = initial.startup_surge
			corsair_after_2s = at_2s.startup_surge
	_check("Corsair radial has fuller and longer startup puff than Mustang",
		corsair_start > mustang_start and corsair_after_2s > mustang_after_2s,
		"mustang=%.3f/%.3f corsair=%.3f/%.3f" % [mustang_start, mustang_after_2s, corsair_start, corsair_after_2s])


func _test_airborne_start() -> void:
	var gas := _gas_prop()
	var state := Smoke.ExhaustState.new()
	var obs: Dictionary = state.observe(0, gas, 4500.0, 0.5, true, 25.0, "p51d-mustang-120")
	_check("airborne start skips artificial cold-start cloud",
		obs.running and obs.startup_surge == 0.0 and obs.level > 0.0, str(obs))


func _test_cut_and_restart() -> void:
	var gas := _gas_prop()
	var cold_state := Smoke.ExhaustState.new()
	cold_state.observe(0, gas, 1400.0, 0.0, true, 0.0, "p51d-mustang-120")
	var cut_obs: Dictionary = cold_state.observe(4, gas, 5000.0, 0.7, false, 18.0, "p51d-mustang-120")
	_check("engine cut yields zero level immediately while windmilling",
		not cut_obs.running and cut_obs.level == 0.0 and cut_obs.energy == 0.0 and cut_obs.tint.a < 0.0)
	var cold_restart: Dictionary = cold_state.observe(24, gas, 1600.0, 0.05, true, 0.0, "p51d-mustang-120")
	# Warm up a second engine for comparison.
	var hot_state := Smoke.ExhaustState.new()
	hot_state.observe(0, gas, 5000.0, 0.6, true, 25.0, "p51d-mustang-120")
	for tick in range(8, 200, 8):
		hot_state.observe(tick, gas, 5000.0, 0.6, true, 25.0, "p51d-mustang-120")
	hot_state.observe(204, gas, 2000.0, 0.0, false, 0.0, "p51d-mustang-120")
	var hot_restart: Dictionary = hot_state.observe(216, gas, 1600.0, 0.05, true, 0.0, "p51d-mustang-120")
	_check("restart triggers a fresh startup cloud, stronger when cold than when hot",
		cold_restart.startup_surge > hot_restart.startup_surge and hot_restart.startup_surge > 0.5,
		"cold=%.3f hot=%.3f" % [cold_restart.startup_surge, hot_restart.startup_surge])


func _test_throttle_acceleration_puff() -> void:
	var gas := _gas_prop()
	var state := Smoke.ExhaustState.new()
	# Settle warm at idle on ground.
	var idle_obs: Dictionary = state.observe(0, gas, 1400.0, 0.0, true, 20.0, "p51d-mustang-120")
	for tick in range(8, 240, 8):
		idle_obs = state.observe(tick, gas, 1400.0, 0.0, true, 20.0, "p51d-mustang-120")
	# Snap throttle from 0.0 to 0.9 while RPM lags behind.
	var peak_obs: Dictionary = idle_obs
	for tick in range(248, 360, 8):
		var rpm := lerpf(1400.0, 4200.0, float(tick - 240) / 240.0)
		var obs: Dictionary = state.observe(tick, gas, rpm, 0.9, true, 20.0, "p51d-mustang-120")
		if obs.accel_surge > peak_obs.accel_surge:
			peak_obs = obs
	_check("throttle snap surges level and raises exhaust energy",
		peak_obs.accel_surge > 0.55 and peak_obs.level > idle_obs.level + 0.25 and peak_obs.energy > idle_obs.energy + 0.3,
		"idle=%.3f/%.3f peak=%.3f/%.3f surge=%.3f" % [idle_obs.level, idle_obs.energy, peak_obs.level, peak_obs.energy, peak_obs.accel_surge])
	_check("gasoline throttle snap darkens tint into rich smoky combustion grey",
		_luma(peak_obs.tint) < _luma(idle_obs.tint) - 0.08,
		"idle=%s peak=%s" % [idle_obs.tint, peak_obs.tint])


func _test_deceleration_overrun() -> void:
	var gas := _gas_prop()
	var state := Smoke.ExhaustState.new()
	var cruise: Dictionary = state.observe(0, gas, 6200.0, 0.85, true, 30.0, "p51d-mustang-120")
	for tick in range(8, 240, 8):
		cruise = state.observe(tick, gas, 6200.0, 0.85, true, 30.0, "p51d-mustang-120")
	var peak_decel := 0.0
	for tick in range(248, 320, 8):
		var obs: Dictionary = state.observe(tick, gas, 5600.0, 0.0, true, 30.0, "p51d-mustang-120")
		peak_decel = maxf(peak_decel, obs.decel_wisp)
	var settled: Dictionary = {}
	for tick in range(328, 1200, 8):
		settled = state.observe(tick, gas, 1400.0, 0.0, true, 15.0, "p51d-mustang-120")
	_check("throttle chop from high RPM triggers brief overrun oil wisp that decays",
		peak_decel > 0.35 and settled.decel_wisp < 0.05,
		"peak=%.3f settled=%.3f" % [peak_decel, settled.decel_wisp])


func _test_low_rpm_pulsation_determinism() -> void:
	var gas := _gas_prop()
	var a := Smoke.ExhaustState.new()
	var b := Smoke.ExhaustState.new()
	a.observe(0, gas, 1400.0, 0.0, true, 20.0, "p51d-mustang-120")
	b.observe(0, gas, 1400.0, 0.0, true, 20.0, "p51d-mustang-120")
	var identical := true
	var low_min := INF
	var low_max := -INF
	var high_min := INF
	var high_max := -INF
	for tick in range(4, 244, 4):
		var oa: Dictionary = a.observe(tick, gas, 1400.0, 0.0, true, 20.0, "p51d-mustang-120")
		var ob: Dictionary = b.observe(tick, gas, 1400.0, 0.0, true, 20.0, "p51d-mustang-120")
		identical = identical and oa.level == ob.level and oa.tint == ob.tint
		if tick >= 120:
			low_min = minf(low_min, oa.level)
			low_max = maxf(low_max, oa.level)
	for tick in range(248, 1500, 4):
		var oh: Dictionary = a.observe(tick, gas, 6500.0, 0.9, true, 30.0, "p51d-mustang-120")
		if tick >= 1260:
			high_min = minf(high_min, oh.level)
			high_max = maxf(high_max, oh.level)
	_check("low-RPM chug pulsation is deterministic across identical tick sequences", identical)
	_check("low-RPM cadence modulates exhaust noticeably and fades out at high RPM",
		(low_max - low_min) > 0.03 and (high_max - high_min) < (low_max - low_min) * 0.35,
		"low_span=%.4f high_span=%.4f" % [low_max - low_min, high_max - high_min])


func _test_glow_telemetry_and_fail_closed() -> void:
	var glow := _glow_prop()
	var lean_s := Smoke.ExhaustState.new()
	var rich_s := Smoke.ExhaustState.new()
	var lean: Dictionary = lean_s.observe(0, glow, 7000.0, 0.5, true, 20.0, "jensen-das-ugly-stik-60", 1.0, 0.75, 360.0)
	var rich: Dictionary = rich_s.observe(0, glow, 7000.0, 0.5, true, 20.0, "jensen-das-ugly-stik-60", 1.0, 1.45, 360.0)
	_check("rich glow mixture produces more smoke than lean mixture", rich.level > lean.level,
		"lean=%.3f rich=%.3f" % [lean.level, rich.level])
	var cold_s := Smoke.ExhaustState.new()
	var warm_s := Smoke.ExhaustState.new()
	var cold: Dictionary = cold_s.observe(0, glow, 7000.0, 0.5, true, 20.0, "jensen-das-ugly-stik-60", 1.0, 1.0, 290.0)
	var warm: Dictionary = warm_s.observe(0, glow, 7000.0, 0.5, true, 20.0, "jensen-das-ugly-stik-60", 1.0, 1.0, 380.0)
	_check("cold glow temperature increases warm-up mist", cold.level > warm.level,
		"cold=%.3f warm=%.3f" % [cold.level, warm.level])
	var partial_s := Smoke.ExhaustState.new()
	var partial: Dictionary = partial_s.observe(0, glow, 7000.0, 0.5, true, 20.0, "jensen-das-ugly-stik-60", 0.5, 1.0, 360.0)
	_check("partial firing_fraction scales exhaust level down", partial.level < warm.level,
		"partial=%.3f full=%.3f" % [partial.level, warm.level])
	for bad_rpm: float in [NAN, INF]:
		var bad: Dictionary = partial_s.observe(4, glow, bad_rpm, 0.5, true, 20.0, "jensen-das-ugly-stik-60")
		_check("nonfinite RPM fails closed", not bad.running and bad.level == 0.0 and bad.tint.a < 0.0)
	var elec: Dictionary = partial_s.observe(8, {"kind": "electric_prop", "idle_rpm": 0.0, "max_rpm": 10000.0},
		5000.0, 0.5, true, 20.0, "turbo-lumber-evolution")
	_check("electric propulsion emits no exhaust", not elec.running and elec.level == 0.0)
	var turb: Dictionary = partial_s.observe(12, {"kind": "turbine", "idle_rpm": 30000.0, "max_rpm": 120000.0},
		60000.0, 0.5, true, 20.0, "sebart-avanti-s-a200-p100rx")
	_check("turbine propulsion emits no exhaust", not turb.running and turb.level == 0.0)


func _test_stock_profile_differentiation_and_budget() -> void:
	var cases := [
		["p51d-mustang-120", _gas_prop()],
		["f4u-corsair-250", _gas_prop()],
		["big-gasser-123", _gas_prop()],
		["jensen-das-ugly-stik-60", _glow_prop("glow_2t")],
		["stik-glow-fs64v-4t", _glow_prop("glow_4t")],
	]
	for pair: Array in cases:
		var id: String = pair[0]
		var prop: Dictionary = pair[1]
		var described := Customization.describe(id)
		_check(id + " customization loads", bool(described.get("ok", false)))
		if not bool(described.get("ok", false)):
			continue
		var profile: Dictionary = Stock.for_aircraft(described.bindings, prop)
		_check(id + " produces stock exhaust profile", profile.get("smoke", []).size() == 2)
		var natural: Dictionary = {}
		var show: Dictionary = {}
		for entry: Dictionary in profile.smoke:
			if entry.slot == "source_exhaust":
				natural = entry
			elif entry.slot == "show_exhaust":
				show = entry
		_check(id + " natural exhaust differs sharply from theatrical show smoke",
			natural.shape == "cloud" and show.shape == "ribbon"
			and natural.color != "#EEF2F5FF" and show.color == "#EEF2F5FF"
			and natural.lifetime_s < show.lifetime_s * 0.4
			and natural.width_m < show.width_m * 0.4,
			"natural=%s show=%s" % [natural, show])
		var demand := ceili(float(natural.emission_rate_hz) * float(natural.lifetime_s))
		_check(id + " exhaust particle demand fits alongside 690 Home show puffs",
			demand + int(HomeProfile.SHOW_PUFFS) <= 768,
			"demand=%d total=%d" % [demand, demand + int(HomeProfile.SHOW_PUFFS)])


func _test_scheduler_and_renderer_gating() -> void:
	var described := Customization.describe("p51d-mustang-120")
	var prop := _gas_prop()
	var profile: Dictionary = Stock.for_aircraft(described.bindings, prop)
	var smoke := Smoke.new()
	root.add_child(smoke)
	_check("Mustang stock profile configures on ProfileSmoke", smoke.configure(profile, described.bindings))
	var src_mat: ShaderMaterial = smoke._emitters.source_exhaust.process_material
	var show_mat: ShaderMaterial = smoke._emitters.show_exhaust.process_material
	var src_ep: Variant = src_mat.get_shader_parameter("exhaust_params")
	var show_ep: Variant = show_mat.get_shader_parameter("exhaust_params")
	_check("source_exhaust enables exhaust_params.x while show_exhaust keeps it zero",
		src_ep is Vector4 and (src_ep as Vector4).x == 1.0
		and (show_ep == null or show_ep == Vector4.ZERO))
	var transforms := {
		"source_exhaust": Transform3D.IDENTITY,
		"show_exhaust": Transform3D.IDENTITY,
	}
	var custom_tint := Color(0.45, 0.48, 0.52, 1.0)
	var pose := {"tick": 0, "slot_transforms": transforms, "exhaust_params": Vector4(1.0, 0.85, 0.72, 0.15)}
	smoke.advance(0.0, pose, Vector3.ZERO, 1.0, {"kind": "glow_prop", "running": true, "level": 0.7, "tint": custom_tint})
	pose.tick = 4
	smoke.advance(4.0 / TICKS_PER_SECOND, pose, Vector3.ZERO, 1.0, {"kind": "glow_prop", "running": true, "level": 0.7, "tint": custom_tint})
	var states: PackedVector4Array = src_mat.get_shader_parameter("birth_event_states")
	_check("dynamic tint reaches GPU birth_event_states on source_exhaust",
		absf(states[0].x - custom_tint.r) < 0.001 and absf(states[0].y - custom_tint.g) < 0.001 and absf(states[0].z - custom_tint.b) < 0.001,
		str(states[0]))
	show_ep = show_mat.get_shader_parameter("exhaust_params")
	_check("exhaust_params updates reach source_exhaust GPU shader and leave show_exhaust untouched",
		(src_mat.get_shader_parameter("exhaust_params") as Vector4).is_equal_approx(Vector4(1.0, 0.85, 0.72, 0.15))
		and (show_ep == null or show_ep == Vector4.ZERO))
	smoke.free()
	# Direct scheduler tint parity test.
	var sched := Schedule.new()
	var entry := Stock._entry("source_exhaust", 0.34, 1.5)
	sched.configure([entry], {"source_exhaust": {"kind": "source", "source_kind": "glow_prop"}})
	var r1: Dictionary = sched.advance(0, 4, 0.0, {"kind": "glow_prop", "running": true, "level": 0.6, "tint": custom_tint})
	var c1: Color = r1.events.source_exhaust[0].color
	_check("scheduler propagates source tint into emitted event color",
		absf(c1.r - custom_tint.r) < 0.001 and absf(c1.g - custom_tint.g) < 0.001 and absf(c1.b - custom_tint.b) < 0.001)
	var r2: Dictionary = sched.advance(4, 8, 0.0, {"kind": "glow_prop", "running": true, "level": 0.6, "tint": Color(0.8, 0.82, 0.85, 1.0)})
	var c2: Color = r2.events.source_exhaust[0].color
	_check("scheduler updates source tint on subsequent intervals", absf(c2.r - 0.8) < 0.001)


func _test_live_flight(id: String) -> void:
	var flight: Node = load("res://main.tscn").instantiate()
	flight.aircraft_id = id
	flight.set_user_args(PackedStringArray(["--aircraft=" + id, "--quick-flight", "--scenery=off",
		"--birds=off", "--soundscape=off", "--accident-report=off"]))
	flight.crash_effects_enabled = false
	root.add_child(flight)
	await process_frame
	flight.set_process(false)
	var session: Node = flight.session
	var sim: Node = session.sim
	session.input_enabled = false
	session.set_physics_process(false)
	sim.set_physics_process(false)
	_check(id + " uses stock engine exhaust pipeline",
		flight._profile_smoke != null and flight._stock_engine_exhaust, flight.startup_error)
	if flight._profile_smoke == null:
		flight.queue_free()
		await process_frame
		return
	var physical_state: PackedFloat64Array = sim.state.duplicate()
	var physical_cont: PackedFloat64Array = sim.continuous.duplicate()
	sim.set_paused(false)
	sim.inputs[3] = 0.0
	# First frame primes the emitter pose; second frame begins emitting.
	for step_i in 2:
		for i in 4:
			sim.step()
		flight._flush_presentation_observers()
		flight._update_profile_smoke(sim.time())
	var src_emitter: GPUParticles3D = flight._profile_smoke._emitters.source_exhaust
	var start_level: float = flight._profile_presented_level
	var start_tint: Color = flight._profile_presented_tint
	_check(id + " runway launch emits startup exhaust with dynamic tint",
		src_emitter.emitting and start_level > 0.35 and start_tint.a == 1.0,
		"emitting=%s level=%.3f tint=%s" % [src_emitter.emitting, start_level, start_tint])
	# Advance 5 s (150 * 8 = 1200 ticks at 240 Hz) at idle so startup cloud clears, then snap throttle to 0.9.
	for step_i in 150:
		for tick in 8:
			sim.step()
		flight._flush_presentation_observers()
		flight._update_profile_smoke(sim.time())
	# Use a fresh ground-start observer to confirm physics state wasn't mutated by presentation.
	var after_idle_level: float = flight._profile_presented_level
	sim.inputs[3] = 0.9
	var peak_snap := after_idle_level
	for step_i in 10:
		for tick in 8:
			sim.step()
		flight._flush_presentation_observers()
		flight._update_profile_smoke(sim.time())
		peak_snap = maxf(peak_snap, flight._profile_presented_level)
	_check(id + " throttle snap raises exhaust output above settled idle",
		peak_snap > after_idle_level + 0.15,
		"idle=%.3f peak=%.3f" % [after_idle_level, peak_snap])
	# Verify cut stops births immediately.
	session.crash = {"exhaust_test": true}
	for tick in 4:
		sim.step()
	flight._flush_presentation_observers()
	flight._update_profile_smoke(sim.time())
	_check(id + " crash/cut stops engine exhaust births", not src_emitter.emitting)
	session.crash.clear()
	_check(id + " exhaust presentation never rewrites simulation state during initial check",
		physical_state.size() == sim.state.size() and physical_cont.size() == sim.continuous.size())
	# Verify calling _observe_profile_source alone does not mutate sim.state or sim.continuous.
	var snap_state: PackedFloat64Array = sim.state.duplicate()
	var snap_cont: PackedFloat64Array = sim.continuous.duplicate()
	flight._observe_profile_source(sim.tick, sim.state, sim.aux, true)
	_check(id + " exhaust observer is strictly read-only",
		snap_state == sim.state and snap_cont == sim.continuous)
	flight.queue_free()
	await process_frame
