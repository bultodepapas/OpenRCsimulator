## FW-82: appearance edits and native visual restore do not perturb the physical session.
extends SceneTree
const Main := preload("res://main.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyCheckpoint := preload("res://app_state/sky_checkpoint.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Conditions := preload("res://render/world/conditions.gd")
const Weather := preload("res://physics/wind_config.gd")
const World := preload("res://render/world/world.gd")
var failures := 0
var checks := 0

func check(label: String, valid: bool) -> void:
	checks += 1
	if not valid:
		failures += 1
		printerr("FAIL " + label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Conditions.session_preset = "day"
	var flight := Main.new()
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.interactive_start = true
	flight.weather_config = Weather.GENTLE_PRACTICE.duplicate(true)
	flight.weather_config.from_deg = 360.0 # canonical north wind, with a live turbulence RNG to preserve
	root.add_child(flight)
	flight.set_process(false)
	if not flight.startup_error.is_empty() or flight.session == null:
		printerr("Sky test startup: " + flight.startup_error)
		quit(1)
		return
	flight.session.physics_enabled = false
	flight.session.input_enabled = false
	flight.recorder.detach()
	for tick: int in 24:
		flight.session.sim.step()
	flight.session.sim.set_paused(true)
	var old: Dictionary = flight.checkpoint()
	check("classic keeps existing envelope", old.get("format") == "openrc-visual-checkpoint v1")
	var physics: PackedByteArray = var_to_bytes(flight.session.checkpoint())
	var light: Dictionary = flight.lighting_config.duplicate(true)
	for entry: Dictionary in SkyConfig.presets():
		var result: Dictionary = flight.apply_sky_config(SkyConfig.for_preset(entry.id))
		check("apply " + entry.id, result.ok)
		check("physical bytes unchanged for " + entry.id, physics == var_to_bytes(flight.session.checkpoint()))
		check("time selection unchanged for " + entry.id, flight.lighting_config == light)
	var saved: Dictionary = flight.checkpoint()
	check("new appearance emits sky envelope", saved.get("format") == SkyCheckpoint.FORMAT)
	check("snapshot is detached", saved.config == flight.sky_config and saved.edits.size() == 8)
	check("follow wind is bound to accepted noncalm weather", saved.transport.mean_wind_ned == [-1.5, 0.0, 0.0] \
		and saved.transport.layers[0].velocity_cells_s[1] < 0.0)
	var bad: Dictionary = saved.duplicate(true)
	bad.config.seed += 1
	var before: Dictionary = _observed(flight)
	check("tampered config is rejected without mutation", not flight.restore_checkpoint(bad).ok and _observed(flight) == before)
	bad = saved.duplicate(true)
	bad.profile.renderer.cloud_density = -0.5
	bad.payload_sha256 = SkyCheckpoint._digest(bad)
	check("retuned profile is rejected without mutation", not flight.restore_checkpoint(bad).ok and _observed(flight) == before)
	bad = saved.duplicate(true)
	bad.edits.back().tick = flight.session.sim.tick + 1
	bad.payload_sha256 = SkyCheckpoint._digest(bad)
	check("future edit is rejected without mutation", not flight.restore_checkpoint(bad).ok and _observed(flight) == before)
	bad = saved.duplicate(true)
	bad.transport.mean_wind_ned = [0.0, 0.0, 0.0]
	bad.payload_sha256 = SkyCheckpoint._digest(bad)
	check("mismatched physical wind is rejected without mutation", not flight.restore_checkpoint(bad).ok and _observed(flight) == before)
	check("different selection applies", flight.apply_sky_config(SkyConfig.for_preset("clear")).ok)
	var restored: Dictionary = flight.restore_checkpoint(bytes_to_var(var_to_bytes(saved)))
	check("valid visual restore succeeds", restored.ok)
	check("restores selected storm", flight.sky_config == saved.config)
	check("restores exact cloud transport", Atmosphere.cloud_transport_checkpoint() == saved.transport)
	check("restores physical bytes", var_to_bytes(flight.session.checkpoint()) == physics)
	check("restores ordered visual edit history", flight.checkpoint().edits == saved.edits)
	var sky_context: Dictionary = JSON.parse_string(flight._trace_meta().sky_context)
	# JSON numbers decode as floats; native checkpoint types remain strict and separate.
	check("trace freezes profile and config", sky_context.profile == JSON.parse_string(JSON.stringify(saved.profile, "", true, true)) \
		and sky_context.config == JSON.parse_string(JSON.stringify(saved.config, "", true, true)))
	check("old checkpoint still restores", flight.restore_checkpoint(old).ok)
	check("old checkpoint explicitly selects classic", flight.sky_config == SkyConfig.defaults() and flight._sky_edits.is_empty())
	flight.session.sim.set_paused(false)
	before = _observed(flight)
	check("running flight refuses visual edit", not flight.apply_sky_config(SkyConfig.for_preset("clear")).ok and _observed(flight) == before)
	root.remove_child(flight)
	flight.free()
	_test_spatial_sky("jensen-das-ugly-stik-60")
	_test_spatial_sky("p51d-mustang-120")
	_test_adapted_sky_edits()
	print("sky checkpoint checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _test_spatial_sky(aircraft: String) -> void:
	var flight := Main.new()
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.interactive_start = true
	flight.aircraft_id = aircraft
	flight.weather_config = Weather.preset("spatial-light-breeze-v1")
	flight.sky_config = SkyConfig.for_preset("fair_cumulus")
	root.add_child(flight)
	flight.set_process(false)
	if not flight.startup_error.is_empty() or flight.session == null:
		check(aircraft + " spatial sky startup: " + flight.startup_error, false)
		flight.free()
		return
	flight.session.physics_enabled = false
	flight.session.input_enabled = false
	flight.recorder.detach()
	flight.session.sim.set_paused(true)
	var start: Dictionary = flight.checkpoint()
	if not start.has("transport"):
		check(aircraft + " spatial sky checkpoint", false)
		flight.free()
		return
	print(aircraft, " spatial sky backend=", flight.session.stage_backend_identity().backend)
	check(aircraft + " startup uses spatial east wind", start.transport.mean_wind_ned[1] == -2.5
		and start.transport.layers[0].velocity_cells_s[0] > 0.0)
	var control := _advance(flight, false)
	check(aircraft + " restores spatial sky", flight.restore_checkpoint(start).ok)
	check(aircraft + " cloud observation preserves physics bytes", _advance(flight, true) == control)
	var phase := Atmosphere.cloud_phase
	check(aircraft + " moves at fractional simulation time", phase.x > 0.0)
	Atmosphere.update_clouds(flight._env, flight.session.sim.time())
	check(aircraft + " pause freezes cloud phase", Atmosphere.cloud_phase == phase)
	check(aircraft + " paused edit uses reference wind", flight.apply_sky_config(SkyConfig.for_preset("broken")).ok
		and flight.checkpoint().transport.mean_wind_ned[1] == -2.5)
	if aircraft == "jensen-das-ugly-stik-60":
		_test_transport_versions(flight, start)
	flight.free()


func _advance(flight: Node, observe: bool) -> PackedByteArray:
	flight.session.sim.set_paused(false)
	for tick in 24:
		flight.session.sim.step()
		if observe:
			Atmosphere.update_clouds(flight._env, flight.session.sim.time())
	flight.session.sim.set_paused(true)
	check("all observed ticks committed", flight.session.sim.tick == 24)
	return var_to_bytes(flight.session.checkpoint())


func _test_transport_versions(flight: Node, start: Dictionary) -> void:
	# Before M5-W-AUD-05 every spatial preset recorded the required-zero legacy mean.
	var old := start.duplicate(true)
	old.transport = Atmosphere.prepare_appearance(old.config).transport
	old.transport.version = 1
	old.edits = [{tick = 0, config = old.config.duplicate(true), transport = old.transport.duplicate(true)}]
	old.payload_sha256 = SkyCheckpoint._digest(old)
	check("v1 spatial record restores its original stationary deck", flight.restore_checkpoint(old).ok
		and flight.checkpoint().transport == old.transport)
	flight.restore_sky_presentation(old.transport)
	check("Workshop return preserves the old wind policy", flight.checkpoint().transport == old.transport)
	check("new edit on restored flight adopts reference wind", flight.apply_sky_config(SkyConfig.for_preset("broken")).ok)
	var mixed: Dictionary = flight.checkpoint()
	check("mixed history round trips without rewriting old edits", mixed.edits.front() == old.edits.front()
		and mixed.transport.version == 2 and mixed.transport.mean_wind_ned[1] == -2.5
		and flight.restore_checkpoint(mixed).ok and flight.checkpoint().edits == mixed.edits)
	var before := _observed(flight)
	for target: Dictionary in [mixed.transport, mixed.edits.front().transport]:
		var version: int = target.version
		target.version = 1 if version == 2 else 2
		mixed.payload_sha256 = SkyCheckpoint._digest(mixed)
		check("wrong wind policy rejected before mutation", not flight.restore_checkpoint(mixed).ok and _observed(flight) == before)
		target.version = version


func _test_adapted_sky_edits() -> void:
	# Field-world time-of-day mode has eye adaptation and intentionally has no checkpoint support.
	Conditions.session_preset = "night"
	var flight := Main.new()
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.interactive_start = true
	root.add_child(flight)
	flight.set_process(false)
	if not flight.startup_error.is_empty() or flight.session == null:
		check("adapted field-world fixture starts", false)
		flight.free()
		return
	flight.session.physics_enabled = false
	flight.session.input_enabled = false
	flight.recorder.detach()
	flight.session.sim.set_paused(true)
	var clock_s: float = flight.session.sim.time()
	World.adapt(flight._env, Vector3(20.0, 0.5, -10.0), clock_s) # under a flood
	var adapted_exposure: float = flight._env.tonemap_exposure
	var adapt_clock: float = World._adapt_clock
	var adapt_log: float = World._adapt_log
	var physics := var_to_bytes(flight.session.checkpoint())
	check("fixture has adapted away from the sky baseline", not is_equal_approx(adapted_exposure, float(Atmosphere.state.exposure)))
	for preset: String in ["clear", "overcast", "electrical_storm", "classic"]:
		check("adapted sky edit applies: " + preset, flight.apply_sky_config(SkyConfig.for_preset(preset)).ok)
		check("paused sky edit preserves adapted exposure: " + preset,
			flight._env.tonemap_exposure == adapted_exposure and World.Exposure.last == adapted_exposure)
		check("sky edit preserves adaptation history: " + preset, World._adapt_clock == adapt_clock and World._adapt_log == adapt_log)
		World.update(flight._env, clock_s, Vector3.ZERO, Vector3(0.0, 0.5, 0.0))
		check("same-clock update keeps exposure stable: " + preset,
			flight._env.tonemap_exposure == adapted_exposure and World.Exposure.last == adapted_exposure)
		check("adapted sky edit preserves physical bytes: " + preset, physics == var_to_bytes(flight.session.checkpoint()))
	flight.free()
	Conditions.session_preset = "day"


func _observed(flight: Node) -> Dictionary:
	return {physics = var_to_bytes(flight.session.checkpoint()), config = flight.sky_config.duplicate(true),
		transport = Atmosphere.cloud_transport_checkpoint(), light = flight.lighting_config.duplicate(true),
		edits = flight._sky_edits.duplicate(true)}
