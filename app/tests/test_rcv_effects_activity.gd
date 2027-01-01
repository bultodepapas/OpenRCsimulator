extends SceneTree

const Activity = preload("res://vehicles/ground/ground_scene.gd")
const NEUTRAL := {"throttle":0.0,"steering":0.0,"brake":0.0,"reverse":false,"armed":true}
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + description)

func make_activity(effects: bool):
	var scene = Activity.new()
	scene.enable_audio = false
	scene.enable_course_visual = false
	scene.enable_vehicle_effects = effects
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	return scene

func _run() -> void:
	TranslationServer.set_locale("es")
	Activity.FieldDetail.vehicle_dirt = "medium"
	check(Activity.dirt_tier(3, "gl_compatibility", "integrated") == 1
		and Activity.dirt_tier(3, "gl_compatibility", "desktop") == 2
		and Activity.dirt_tier(3, "forward_plus", "desktop") == 3
		and Activity.dirt_tier(0, "mobile", "software") == 0, "renderer protection respects Off and capable devices")
	var scene = make_activity(true)
	var reference = make_activity(false)
	check(scene.startup_error.is_empty() and reference.startup_error.is_empty(), "both production-airfield activities start")
	check(scene.dashboard.headlights_button != null and reference.dashboard.headlights_button == null,
		"garage only offers a light switch when the lighting controller is installed")
	check(scene.session.spawn_id == "start", "default spawn stays on aircraft runway")
	scene.handle_action("sound")
	scene._process(0.0)
	check(scene.enable_audio and scene._wet_effects.audio_enabled, "sound toggle enables the water voice as well as engine audio")
	# An already playing splash must stop, including when muting from the garage.
	scene._wet_effects._audio_player.stream = scene._wet_effects.SPLASH_ONE
	scene._wet_effects._audio_player.play()
	scene.handle_action("sound")
	scene._process(0.0)
	check(not scene.enable_audio and not scene._wet_effects.audio_enabled
		and not scene._wet_effects._audio_player.playing and scene._wet_effects._audio_player.stream == null,
		"muting from the garage stops an active splash and disables new water sound")
	# Home selects time in legacy mode through Conditions and World, with an empty activity snapshot.
	var conditions := preload("res://render/world/conditions.gd").resolve(PackedStringArray(["--time_of_day=night"]))
	var sky := preload("res://render/world/sky_state.gd").state(
		preload("res://render/world/ephemeris.gd").sky(conditions.when))
	var previous_sky := Activity.Atmosphere.state
	Activity.Atmosphere.state = sky
	scene._process(0.0)
	check(scene._lighting.is_empty() and scene._effects._night_weight == 1.0,
		"legacy Home night reaches vehicle lighting and effects")
	var fill: OmniLight3D = scene._effects._night_fill
	var wheel: MeshInstance3D = scene.visual.nodes.FL_WheelMesh
	const AmbientLayers = preload("res://scenery/ambient/layers.gd")
	check(fill.visible and not fill.shadow_enabled and fill.distance_fade_enabled
		and (wheel.layers & fill.light_cull_mask) != 0 and (fill.light_cull_mask & (1 | AmbientLayers.PRIMARY)) == 0,
		"night fill reaches the car without a shadow pass or lighting the default layer")
	var full_energy := fill.light_energy
	var policy := preload("res://render/lighting/scene_light_policy.gd")
	var saved_level: int = policy.level
	policy.level = 1
	scene._process(0.0)
	check(not fill.visible, "essential scene lights withdraw the night fill")
	policy.level = saved_level
	scene._lighting = {"solar": {"elevation_deg": 55.0}}
	scene._process(0.0)
	check(scene._effects._night_weight == 0.0 and not fill.visible, "explicit noon wins over the Home night sky")
	scene._lighting = {"solar": {"elevation_deg": -0.5}}
	scene._process(0.0)
	check(is_equal_approx(scene._effects._night_weight, 0.5) and fill.visible
		and is_equal_approx(fill.light_energy, full_energy * 0.5), "twilight reaches the continuous night blend")
	scene._lighting = {}
	Activity.Atmosphere.state = previous_sky
	var ready: bool = scene.session.reset("track_rollers") and reference.session.reset("track_rollers")
	scene._after_reset()
	reference._after_reset()
	scene.handle_action("resume")
	reference.handle_action("resume")
	ready = ready and not scene.session.paused and not reference.session.paused
	check(ready, "ordinary circuit spawn resumes")
	var sample := NEUTRAL.duplicate()
	sample.throttle = 0.30
	var equal := true
	var peak_dust := 0
	for i in 360:
		equal = equal and scene.session.tick_once(sample) and reference.session.tick_once(sample)
		if i % 4 == 0:
			scene._last_controls = sample
			scene._process(1.0 / 60.0)
			peak_dust = maxi(peak_dust, scene._effects.diagnostic_snapshot().dust_active_wheels)
		equal = equal and scene.session.state_snapshot().to_byte_array() == reference.session.state_snapshot().to_byte_array()
		equal = equal and scene.session.damage_snapshot().to_byte_array() == reference.session.damage_snapshot().to_byte_array()
	check(equal and scene.session.tick == 360 and reference.session.tick == 360,
		"render effects preserve every physical and damage state byte over 360 ticks")
	var before: PackedFloat64Array = scene._dirt.transport.stocks.duplicate()
	check(peak_dust > 0 and before[Activity.SurfaceInteraction.Transport.FINE_DUST] > 0.0 and scene._dirt._bound, "accepted dirt drive emits dust and collects grime")
	scene.open_garage()
	var state_before: PackedByteArray = scene.session.state_snapshot().to_byte_array()
	for i in 10: scene._process(0.1)
	var paused: Dictionary = scene._effects.diagnostic_snapshot()
	check(paused.dust_active_wheels == 0 and scene._dirt.transport.stocks == before, "garage freezes dust and grime")
	check(scene.session.state_snapshot().to_byte_array() == state_before, "paused render never advances physics")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_L
	key.pressed = true
	scene._focused = true
	scene._unhandled_input(key)
	scene._process(0.0)
	check(not scene._effects.headlights_enabled and scene.dashboard.headlights_button.text.contains("apagados"), "L toggles lights and Spanish garage label")
	scene.handle_action("lights")
	check(scene._effects.headlights_enabled, "garage action restores headlights")
	scene._last_controls = {"brake":1.0,"reverse":true,"throttle":0.0}
	scene._process(0.0)
	var lamps: Dictionary = scene._effects.diagnostic_snapshot()
	check(lamps.brake_lights and lamps.reverse_lights, "accepted controls reach brake and reverse lamps")
	# Explicit render/checkpoint fixture; impact generation is covered by test_rcv_damage_session.
	var damage: PackedFloat64Array = scene.session.damage_snapshot()
	damage[0] = 0.65
	damage[9] = 0.4
	check(scene.session._damage.restore_snapshot(damage), "bounded damaged fixture is accepted")
	scene.session._last_telemetry.damage = scene.session.damage_visual_state()
	var checkpoint: Dictionary = scene.session.checkpoint()
	scene.visual.nodes.Body.visible = false
	scene._process(0.0)
	check(scene.dashboard.condition_status.visible and scene.dashboard.condition_status.text.contains("60%"), "damaged HUD shows reduced drive authority")
	check(not scene.visual.nodes.Body.visible, "deformation preserves hidden-body lab inspection")
	scene.handle_action("recover")
	scene._process(0.0)
	check(scene.session.damage_visual_state().stage == "intact" and not scene.dashboard.condition_status.visible
		and scene._dirt.transport.stocks == before and not scene.session.run_valid,
		"R repairs and marks the run assisted without washing the vehicle")
	for tier in ["low", "high"]:
		Activity.FieldDetail.vehicle_dirt = tier
		scene._process(0.0)
		check(scene._dirt.transport.stocks == before, "detail preserves deposits")
	scene.handle_action("clean")
	check(not scene._dirt._bound and scene._dirt.transport.stocks.count(0.0) == before.size(), "clean removes deposits")
	Activity.FieldDetail.vehicle_dirt = "off"
	scene._process(0.0)
	check(scene._dirt == null and scene._effects._emitters.is_empty() and scene._wet_effects._water_multimesh == null
		and scene._effects.headlights_enabled, "Off releases dirt resources and leaves lamps operational")
	check(scene.session.restore_checkpoint(checkpoint), "damaged checkpoint restores")
	scene._after_reset()
	scene._process(0.0)
	check(scene.session.damage_visual_state().body_damage == 0.65 and scene.dashboard.condition_status.visible,
		"restore preserves damage through visual reset")
	scene.handle_action("reset")
	scene._process(0.0)
	check(scene.session.damage_visual_state().stage == "intact" and scene.session.run_valid,
		"new run clears damage and assistance")
	check(scene.dashboard.dirt_hint.text.contains(" → "), "garage shows where to enable dirt")
	Activity.FieldDetail.vehicle_dirt = "medium"
	scene._process(0.0)
	var nominal: float = scene._dirt._load
	scene._experiment({"gravity_scale": 0.5, "grip_scale": 1.0, "spring_scale": 1.0,
		"damper_scale": 1.0, "ballast_kg": 0.0, "ballast_height_m": 0.12})
	check(is_equal_approx(scene._dirt._load, 0.5 * nominal)
		and scene._dirt.gravity == scene._model.gravity_m_per_s2
		and scene._dirt.transport._gravity == scene._dirt.gravity,
		"experiment refreshes the observer's mass normalization and local gravity")
	Activity.FieldDetail.vehicle_dirt = "off"
	scene.free()
	reference.free()
	await process_frame
	print("RCV effects activity: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
