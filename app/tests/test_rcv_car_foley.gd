## Exercise the actual spatial voices with controlled detached contact observations.
extends SceneTree

const Foley := preload("res://audio/car_foley.gd")
const Materials := preload("res://audio/car_contact_material.gd")
const Electric := preload("res://audio/electric_car_voice.gd")
const Nitro := preload("res://audio/nitro_voice.gd")
const Body := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL " + label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for voice in [Electric.new(), Nitro.new()]:
		var foley := Foley.new()
		root.add_child(foley)
		foley.prepare(false)
		var road := {"surface_id": "rc_dirt", "forward_speed_m_per_s": 8.0, "speed_m_per_s": 8.0,
			"wheel_in_contact": PackedByteArray([1, 1, 1, 1]), "wheel_load_n": PackedFloat64Array([10, 10, 10, 10])}
		voice.capture_contact(road, 40.0)
		voice.observe(road, {}, false, true)
		foley.update_mix(voice, road, 0.25)
		_check(foley._loops.dirt.playing and not foley._loops.hard.playing, "loaded tires roll on dirt")
		var source := load(Foley.CLIP_DIR + "dirt.wav") as AudioStreamWAV
		_check(foley._loops.dirt.stream.loop_end == source.data.size() / 2
			and source.loop_mode == AudioStreamWAV.LOOP_DISABLED, "guarded loop preserves source")
		for i in 20:
			voice.capture_contact({"airborne": false}, 40.0)
		_check(not voice.takeoff, "supported on shell is not flight")
		for i in 11:
			voice.capture_contact({}, 40.0)
		_check(not voice.takeoff, "brief unload")
		voice.capture_contact({}, 40.0)
		voice.observe({}, {}, false, true)
		foley.update_mix(voice, {}, 0.3)
		_check(not foley._loops.dirt.playing and foley._cursor == 1, "extended flight cuts road and releases suspension")
		voice.capture_contact({"wheel_load_n": PackedFloat64Array([200.0])}, 40.0)
		voice.capture_contact(road, 40.0)
		voice.observe(road, {}, false, true)
		foley.update_mix(voice, road, 0.03)
		_check(foley._cursor == 3 and foley._hits[2].stream == foley._clips.stones, "landing survives until mix with dirt scatter")
		foley.wall_kind = "rail"
		var wall := {"wall_normal_load_n": 185.0, "wall_friction_power_w": -26.0}
		_check(voice.capture_contact(wall, 40.0), "resolve material on strike")
		voice.observe(wall, {}, false, true)
		foley.update_mix(voice, wall, 0.02)
		foley.position.x += 4.0
		_check(foley._cursor == 6 and foley._hits[1].stream == foley._clips.resonance
			and foley._hits[1].global_position.x == 0.0, "ring stays at rail")
		_check(not voice.capture_contact(wall, 40.0), "held wall skips lookup")
		foley.update_mix(voice, wall, 0.3)
		voice.render(4096)
		_check(foley._cursor == 6 and voice.last_skid_level > 0.0, "sliding on wall scrapes without retrigger")
		road.surface_id = "asphalt"
		road.wheel_slip_speed_m_per_s = PackedFloat64Array([5.0])
		voice.capture_contact(road, 40.0)
		voice.observe(road, {}, false, true)
		foley.update_mix(voice, road, 0.3)
		foley.update_mix(voice, road, 0.3)
		_check(foley._cursor == 7 and foley._hits[2].stream == foley._clips.rubber, "one chirp on dry skid")
		road.environment = {"wheel_submersion": PackedFloat64Array([0.45]), "wheel_mud": PackedFloat64Array([0.7])}
		road.wheel_load_n[0] = 0.0
		voice.observe(road, {}, false, true)
		_check(voice.mud_fraction == 0.0, "lifted wheel cannot supply mud")
		road.wheel_load_n[0] = 10.0
		voice.observe(road, {}, false, true)
		_check(is_equal_approx(voice.mud_fraction, 0.175), "mud follows loaded wheels")
		for i in 10:
			foley.update_mix(voice, road, 0.1)
		_check(foley._loops.spray.playing and foley._loops.mud.playing and foley._entry.pulses == 1,
			"one splash plus sustained mud and spray with visual effects disabled")
		var still := road.duplicate(true)
		still.speed_m_per_s = 0.0
		still.wheel_slip_speed_m_per_s[0] = 0.0
		foley.update_mix(voice, still, 0.5)
		foley.update_mix(voice, road, 0.1)
		_check(foley._entry.pulses == 1, "restarting in a puddle cannot retrigger entry")
		voice.observe({}, {}, false, true)
		foley.update_mix(voice, {}, 0.45)
		_check(not foley._loops.spray.playing and not foley._loops.mud.playing, "stop unused streams")
		voice.observe(road, {}, false, true)
		foley.update_mix(voice, road, 0.2)
		_check(foley._entry.stream == Foley.Splash.TWO, "new crossing alternates clip")
		road.environment.wheel_submersion[0] = 1.0
		_check(Foley.Splash.activity_for(road) == 0.0, "fully submerged tires produce no surface spray")
		foley.reset()
		_check(foley._entry.stream == null and not foley._hits[1].playing and not foley._loops.mud.playing, "reset")
		voice.observe(wall, {}, true, true)
		_check(not voice.capture_contact(wall, 40.0), "held wall stays quiet after resume")
		voice.capture_contact(road, 40.0)
		voice.capture_contact({"wheel_load_n": PackedFloat64Array([180])}, 40.0)
		voice.capture_contact(wall, 40.0)
		foley.wall_kind = "rail"
		foley.update_mix(voice, road, 0.01)
		_check(foley._cursor == 4 and foley._hits[3].stream == foley._clips.suspension, "wall and landing share four voices")
		for i in 13:
			voice.capture_contact({"airborne": true}, 40.0)
		voice.capture_contact({"airborne": false, "wheel_load_n": PackedFloat64Array([150])}, 40.0)
		foley.update_mix(voice, road, 0.06)
		_check(foley._cursor == 5 and foley._hits[0].stream == foley._clips.suspension, "short rebound gets a new touchdown")
		foley.free()
	_materials()
	await process_frame
	print("CAR_FOLEY_CHECKS=%d FAILURES=%d" % [checks, failures])
	quit(1 if failures else 0)


func _materials() -> void:
	var model: Dictionary = Data.load_default().model
	var state := PackedFloat64Array()
	state.resize(Body.STATE_SIZE)
	state[Body.ATT] = 1.0
	var point: PackedFloat64Array = Body._corner_geometry(state, model, 0.0, 0.0, 0.0, Body.CornerDetail.HUBS).hub_position_body[0]
	var box := {"north_min_m": point[0] - 0.02, "north_max_m": point[0] + 0.02,
		"east_min_m": point[1] - 0.02, "east_max_m": point[1] + 0.02, "top_up_m": 1.0, "bottom_up_m": -1.0}
	var other := box.duplicate()
	other.merge({"id": "scenery:post", "north_min_m": -0.9, "north_max_m": -0.8}, true)
	var course := {"track": {"walls": [other, box]}}
	var hit := {"wheel_wall_load_n": PackedFloat64Array([15.0, 0, 0, 0])}
	for profile in ["wood_mark", "wire", "metal", "masonry", "none"]:
		var materials := Materials.index([{"id": "test", "damage_profile": profile}, {"id": "post", "damage_profile": "wood"}])
		box.id = "scenery:test#4"
		var expected := {"wood_mark": "wood", "wire": "wire", "metal": "rail", "masonry": "stones", "none": "shell"}
		_check(Materials.resolve(state, hit, model, course, materials) == expected[profile], "loaded wheel %s" % profile)
		_check(Materials.resolve(state, {}, model, course, materials) == "shell", "proximity alone stays neutral")
	box.id = "slalom_1"
	_check(Materials.resolve(state, hit, model, course, {}) == "stones", "bare circuit wall id")

	# Resolve a real solver observation against the installed scenery bins.
	var trunk := {"id": "tree:1:trunk", "damage_profile": "wood_mark", "shape": "capsule",
		"north": point[0] + model.tire_radius_m + 0.035, "east": point[1], "down": -0.25,
		"radius": 0.045, "half_length": 0.25}
	var scenery := Materials.Scenery.build({"proxies": [trunk]}, [])
	var road := func(_north: float, _east: float) -> Dictionary:
		return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]),
			"mu": 0.85, "rolling": 1.0, "walls": scenery.walls}
	state[2] = -0.12
	var observed := Body.telemetry(state, model, road)
	_check(observed.ok and observed.wall_normal_load_n > 0.0 and Materials.resolve(state, observed, model,
		{"scenery_walls": scenery.walls, "scenery_bins": scenery.bins}, Materials.index([trunk])) == "wood",
		"solver contact resolves a trunk through the scenery index")
