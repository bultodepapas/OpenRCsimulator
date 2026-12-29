## LGT-01 · The lighting reference set: the same views and grey cards at every hour, with numbers beside the images.
## One command, one fresh directory. Rendered runs only; nothing here steps the simulation.
##
##   godot --path app --rendering-method gl_compatibility --script res://tests/capture_lighting.gd -- \
##       --out=/abs/new-dir [--times=day,night] [--subjects=field,review,air,surfaces,smoke,lamps,crash,mt8-bisonte] [--size=1920x1080] [--sun=2] [--stored=0] [--shade=0] [--air=0] [--eyes=0] [--views=shelter,gate] [--tone=agx:1.45] [--site=green_paradise]
##
## `review` shows what a daylight change can spoil: a banked wing from four sides of the sun, contact under people,
## cars, parked aircraft and a helicopter, the lake, and the field from above and from far away.
## `air` looks into the distance: ridges, toward and away from the sun, and from above (LGT-32, LGT-33).
## `surfaces` shows wheels on the ground, wings and leaves against the sun, and shining paint (LGT-42, LGT-46).
## A time can also be a clock on 15 June with a sky card, such as `21:55/broken` (sunset is at 21:42),
## or on another day of 2026, such as `09-26@19:20/classic`. LGT-34.
## `--views=` limits the `lamps`, `review`, `air` and `surfaces` subjects to the named pictures.
## `--tone=aces`, `agx` or `agx:<contrast>` holds one tone curve at every hour (LGT-25).
## `--sun=2` is the control: it doubles the direct light, and the card readings must report it.
## `--stored=0` turns off the factor that Forward+ and Mobile store night light with (render/world/stored_light.gd).
## Apart from bands in very dark areas, both images must match. A difference means a light source missed the factor.
## `--air=0` gives haze one grey amount for all colours, and no mist (render/world/air.gd, natural light only).
## `--shadows=native`, `projected`, `shadowcore` or `off` replaces the Automatic shadows (render/shadow_settings.gd).
## `--through=0` keeps the sun out of thin parts such as covered wings (render/world/thin_covers.gd).
## `--dusk=0` leaves out the light of the last sun on ridges, high clouds and the air opposite it (render/world/twilight.gd).
## `--shade=0` leaves cloud shade off trees, buildings and vehicles (render/world/cloud_shade.gd, natural light only).
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Flight := preload("res://main.gd")
const Conditions := preload("res://render/world/conditions.gd")
const World := preload("res://render/world/world.gd")
const Frames := preload("res://render/frames.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
const CrashEffects := preload("res://render/crash/effects.gd")
const RunwayLamps := preload("res://render/landscape_upgrade/runway_lamps.gd")
const CourseVisual := preload("res://vehicles/multirotor/race_course_visual.gd")
const Track := preload("res://sim/race/track.gd")
const Helicopter := preload("res://aircraft/hx700_model.gd")
const HelicopterLights := preload("res://render/rotor/heli_night_lights.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const ContactPatch := preload("res://render/contact_patch.gd")
const LakeReflection := preload("res://render/lake/lake_reflection.gd")
const ParkedAircraft := preload("res://scenery/parked_aircraft.gd")
const ProfileSmoke := preload("res://render/smoke/profile_smoke.gd")
const GROUND_SCENE := "res://vehicles/ground/ground_scene.gd"
const TRUCKS := preload("res://vehicles/ground/vehicle_catalog.gd").IDS

## Label -> [time preset ("" = the fixed Day), sky card, clock time on 15 June where no preset has that hour].
const TIMES := {
	dawn = ["dawn", "classic"],
	sunrise = ["sunrise", "classic"],
	day = ["", "classic"],
	golden_hour = ["golden_hour", "classic"],
	sunset = ["sunset", "classic"],
	blue_hour = ["blue_hour", "classic"],
	late_twilight = ["night_dark", "classic", "22:45"], # sun at -10 degrees
	night = ["night", "classic"],
	night_dark = ["night_dark", "classic"],
	cumulus = ["", "fair_cumulus"],
	cumulus_golden = ["golden_hour", "fair_cumulus"],
	overcast_noon = ["noon", "overcast"],
	overcast_golden = ["golden_hour", "overcast"],
	overcast_sunset = ["sunset", "overcast"],
	overcast_blue = ["blue_hour", "overcast"],
	broken_noon = ["noon", "broken"],
	prestorm_noon = ["noon", "prestorm"],
	storm_noon = ["noon", "electrical_storm"],
	storm_sunset = ["sunset", "electrical_storm"],
	storm_night = ["night", "electrical_storm"],
}
## Lambert cards in linear light. Black and white bracket the grey, so clipping and a wrong scale both show.
const CARDS := {grey = 0.18, white = 0.90, black = 0.03}
const CARD_M := 0.30
## Open turf beside the pilot station, clear of masts, people and the runway edge (render space).
const CARD_AT := Vector3(6.0, 1.2, 6.0)
const NEAR_WHITE := 250
const NEAR_BLACK := 3

var _out := ""
var _tone := PackedStringArray() # "aces", "agx" or "agx:<contrast>"
var _size := Vector2i(1920, 1080)
var _sun_scale := 1.0
var _views: Array = [] # empty = all
var _site := ""
var _aircraft := ""
var _errors: Array[String] = []
var _report := {}


func _initialize() -> void:
	_run.call_deferred()


## A scene's preset, its card, and its own clock time where no preset has that hour. Empty for an unknown one.
static func _scene(time: String) -> Array:
	var clock := time.split("/")
	if clock.size() == 2 and clock[0].contains(":") and SkyConfig.presets().any(func(card: Dictionary) -> bool: return card.id == clock[1]):
		var moment := clock[0].split("@")
		return ["night_dark", clock[1], moment[-1], "2026-" + (moment[0] if moment.size() == 2 else "06-15")]
	return TIMES.get(time, [])


static func _file_name(time: String) -> String:
	return time.replace(":", "").replace("/", "-").replace("@", "-")


static func _select(time: String) -> void:
	var scene: Array = _scene(time) if not time.is_empty() else ["", ""]
	Conditions.session_preset = scene[0]
	OS.unset_environment("OPENRC_TIME")
	OS.unset_environment("OPENRC_DATE")
	if scene.size() > 2:
		OS.set_environment("OPENRC_DATE", scene[3] if scene.size() > 3 else "2026-06-15")
		OS.set_environment("OPENRC_TIME", scene[2])


func _run() -> void:
	var times: Array = TIMES.keys()
	var subjects: Array = ["field"]
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"out": _out = kv[1]
			"times": times = Array(kv[1].split(","))
			"subjects": subjects = Array(kv[1].split(","))
			"views": _views = Array(kv[1].split(","))
			"site": _site = kv[1]
			"aircraft": _aircraft = kv[1]
			"sun": _sun_scale = float(kv[1])
			"tone": _tone = kv[1].split(":")
			"stored": World.StoredLight.enabled = kv[1] != "0"
			"shade": World.CloudShade.Shaders.enabled = kv[1] != "0"
			"air": World.CloudShade.Air.enabled = kv[1] != "0"
			"eyes": World.NightEyes.strength = float(kv[1])
			"shadows": ShadowSettings.apply({shadow_technique = kv[1]})
			"through": World.CloudShade.ThinCovers.enabled = kv[1] != "0"
			"dusk": Atmosphere.Twilight.enabled = kv[1] != "0"
			"size":
				var wh := kv[1].split("x")
				_size = Vector2i(int(wh[0]), int(wh[1])) if wh.size() == 2 else Vector2i.ZERO
	for time: String in times:
		if _scene(time).is_empty():
			_errors.append("unknown time " + time)
	for subject: String in subjects:
		if subject not in ["field", "review", "air", "surfaces", "smoke", "lamps", "crash"] and subject not in TRUCKS:
			_errors.append("unknown subject " + subject)
	if DisplayServer.get_name() == "headless" or _size.x < 320 or _size.y < 180 or _sun_scale <= 0.0 \
			or not _out.is_absolute_path() or DirAccess.dir_exists_absolute(_out) or not _errors.is_empty() \
			or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("Needs a display, known --times and --subjects, and a fresh absolute --out directory. ", _errors)
		quit(2)
		return
	root.size = _size
	root.msaa_3d = Viewport.MSAA_4X
	root.scaling_3d_scale = 1.0
	for time: String in times:
		_report[time] = {}
		for subject: String in subjects:
			if subject in ["field", "review", "air", "surfaces", "smoke", "lamps", "crash"]:
				await _field(time, subject)
			else:
				await _truck(time, subject)
	_select("")
	var file := FileAccess.open(_out.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify({format = "openrc-lighting-reference v1", size = [_size.x, _size.y],
		renderer = RenderingServer.get_current_rendering_method(), device = RenderingServer.get_video_adapter_name(),
		engine = Engine.get_version_info().string, sun_scale = _sun_scale, stored = World.StoredLight.supported(), times = _report, errors = _errors}, "  ", true, true))
	file.close()
	print("Lighting reference: ", times.size(), " times, ", subjects, ", errors=", _errors)
	quit(0 if _errors.is_empty() else 1)


func _field(time: String, subject: String) -> void:
	_select(time)
	var flight := Flight.new()
	flight.interactive_start = true
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.start_choice = Flight.FlightSession.START_RUNWAY
	flight.sky_config = SkyConfig.for_preset(_scene(time)[1])
	if not _site.is_empty():
		flight.landscape_id = _site
	if not _aircraft.is_empty():
		flight.aircraft_id = _aircraft
	root.add_child(flight)
	if not flight.startup_error.is_empty() or flight.session == null:
		_errors.append("%s flight: %s" % [time, flight.startup_error])
		flight.free()
		return
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	_keep_running(flight)
	flight.recorder.detach()
	flight.set_overlays_visible(false)
	for layer: Node in flight.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	flight.session.sim.set_paused(true)
	var pose := flight._pose_of(flight.session.sim.state)
	flight._render_pose(pose, flight.session.surfaces(), 0.0)
	flight._sun.light_energy *= _sun_scale
	if not _tone.is_empty(): # LGT-25: one tone curve at every hour, for comparison
		flight._env.tonemap_mode = Environment.TONE_MAPPER_AGX if _tone[0] == "agx" else Environment.TONE_MAPPER_ACES
		if _tone.size() > 1:
			flight._env.tonemap_agx_contrast = float(_tone[1])
	var out := {}
	var at: Vector3 = pose.pos
	if subject != "field":
		match subject:
			"crash": _report[time][subject] = await _crash(time, flight, at)
			"review": _report[time][subject] = await _review(time, flight, pose)
			"air": _report[time][subject] = await _air(time, flight)
			"surfaces": _report[time][subject] = await _surfaces(time, flight, pose)
			"smoke": _report[time][subject] = await _smoke(time, flight)
			_: _report[time][subject] = await _lamps(time, flight)
		flight.free()
		await process_frame
		return
	out.pilot = await _shot(time + "-pilot", flight._camera, flight._env, at)
	_aim(flight._camera, at + Vector3(1.4, 0.62, 2.5), at, 40.0)
	out.chase = await _shot(time + "-chase", flight._camera, flight._env, at)
	# Straight north, well above the ridge: only sky, so its colour count exposes bands.
	_aim(flight._camera, CARD_AT, CARD_AT + Vector3(0, 0.9, -1), 60.0)
	out.sky = await _shot(time + "-sky", flight._camera, flight._env, at)
	out.cards = await _cards(flight, time)
	_report[time].field = out
	flight.free()
	await process_frame


## LGT-26: the places where a change of daylight can hide the aircraft or lift things off the ground.
func _review(time: String, flight: Flight, parked: Dictionary) -> Dictionary:
	var out := {}
	# A wing banked 30 degrees toward the camera, 14 m away and 9 m up, from four sides of the light.
	var toward := flight._sun.global_transform.basis.z
	var azimuth := atan2(toward.x, -toward.z)
	var wing := {wing_against_sun = 0.0, wing_sun_right = -90.0, wing_with_sun = 180.0, wing_sun_left = 90.0}
	for label: String in wing:
		if not _wanted(label):
			continue
		var heading: float = azimuth + deg_to_rad(wing[label])
		var ahead := Vector3(sin(heading), 0.0, -cos(heading)) # the way the camera looks
		var pose := parked.duplicate()
		pose.pos = Vector3(0.0, 9.0, -20.0)
		# It flies across the view with its upper side to the camera.
		var across := ahead.cross(Vector3.UP)
		pose.basis = Basis(Vector3.UP, atan2(-across.x, -across.z)) * Basis(Vector3.FORWARD, deg_to_rad(30.0))
		flight._render_pose(pose, flight.session.surfaces(), 0.0)
		_aim(flight._camera, pose.pos - ahead * 14.0 + Vector3(0, -1.0, 0), pose.pos, 12.0)
		out[label] = await _shot("%s-%s" % [time, label], flight._camera, flight._env, pose.pos)
	flight._render_pose(parked, flight.session.surfaces(), 0.0)
	# `far` looks at the club from beyond the sun's shadow maps, where only painted shadows are left.
	var views: Array = [["above", Vector3(40, 27, 9), Vector3(3, 0, -16), 48.0], ["far", Vector3(-60, 110, -390), Vector3(0, 0, 25), 16.0], ["valley", Vector3(-20, 9, 60), Vector3(60, 0, -120), 60.0]]
	var population := flight.find_child("Population", true, false)
	var seen := {}
	for batch: Node in population.get_children() if population != null else []:
		var kind := str(batch.get_meta("source_asset", ""))
		kind = "person" if kind in ContactPatch.Population.HUMAN_POSES else "car"
		for placement: Dictionary in batch.get_meta("placements", []):
			if not seen.has(kind):
				seen[kind] = true
				var place: Transform3D = placement.transform
				var reach: float = 2.6 if kind == "person" else 5.5
				views.append([kind, place.origin + Vector3(0.75, 0.55, 0.85) * reach, place.origin + Vector3(0, 0.6, 0), 40.0])
	var aircraft := flight.find_child("ParkedAircraft", true, false)
	for batch: Node in aircraft.get_children() if aircraft != null else []:
		var placements: Array = batch.get_meta("placements", [])
		if not placements.is_empty():
			var at: Vector3 = ParkedAircraft.transform_for(placements[0]).origin
			views.append(["parked_aircraft", at + Vector3(1.9, 1.1, 2.4), at, 40.0])
			break
	var lake := flight.find_child("Lake", true, false) as Node3D
	if lake != null:
		var water := _water_of(lake)
		views.append(["lake", water + Vector3(30, 9, 42), water, 55.0])
	var helicopter := Helicopter.build()
	flight.add_child(helicopter.root)
	helicopter.root.position = Vector3(9.0, 0.02, 7.0)
	ContactPatch.follow(flight, helicopter.root, func(_x: float, _z: float) -> float: return 0.0)
	views.append(["helicopter", Vector3(7.4, 0.8, 9.2), Vector3(9.0, 0.12, 7.0), 40.0])
	_keep_running(flight)
	for view: Array in views:
		if not _wanted(view[0]):
			continue
		_aim(flight._camera, view[1], view[2], view[3])
		for i in LakeReflection.capture_warmup(flight._field_node, flight._camera): # the water is black until its mirror is full
			await process_frame
		out[view[0]] = await _shot("%s-%s" % [time, view[0]], flight._camera, flight._env, view[2])
	return out


## LGT-32: what lies far away, from the pilot's eye and from 60 m up.
func _air(time: String, flight: Flight) -> Dictionary:
	var out := {}
	var eye := Vector3(0.0, 1.7, 0.0)
	var toward: Vector3 = Atmosphere.state.get("sun_dir", flight._sun.global_transform.basis.z)
	var sunward := Vector3(toward.x, 0.0, toward.z).normalized()
	for view: Array in [["pilot_view", eye, Vector3(0.0, 0.06, -1.0), 60.0], ["ridges", eye, Vector3(0.0, 0.05, -1.0), 16.0],
			["sunward", eye, sunward + Vector3(0.0, 0.05, 0.0), 45.0], ["from_sun", eye, -sunward + Vector3(0.0, 0.05, 0.0), 45.0],
			["aloft", Vector3(0.0, 60.0, 60.0), Vector3(0.0, -0.08, -1.0), 60.0]]:
		if _wanted(view[0]):
			_aim(flight._camera, view[1], (view[1] as Vector3) + view[2], view[3])
			out[view[0]] = await _shot("%s-%s" % [_file_name(time), view[0]], flight._camera, flight._env, Vector3(0.0, 1.0, -20.0))
	return out


## LGT-42, LGT-46: close enough to judge a wheel on the ground, and the sun behind thin things.
func _surfaces(time: String, flight: Flight, parked: Dictionary) -> Dictionary:
	var out := {}
	var name := _file_name(time)
	var toward: Vector3 = flight._sun.global_transform.basis.z
	var sunward := Vector3(toward.x, 0.0, toward.z).normalized()
	var at: Vector3 = parked.pos
	var ground := Vector3(at.x, flight._ground_height(at.x, at.z), at.z)
	var across := sunward.cross(Vector3.UP)
	# [label, eye, target, field of view]. The low views stand beside the sun, so shadows fall across the picture.
	var views: Array = [["wheels", ground + across * 1.5 + Vector3(0.0, 0.28, 0.0) - sunward * 0.35, ground + Vector3(0.0, 0.1, 0.0), 38.0],
		["wheels_high", ground + across * 2.4 + Vector3(0.0, 1.5, 0.0), ground + Vector3(0.0, 0.1, 0.0), 34.0]]
	for species: String in ["maple_tree", "landscapelab_quercus", "landscapelab_fagus", "landscapelab_pine"]:
		var best := Transform3D()
		for node: Node in flight.find_children(species + "_Part_*", "MultiMeshInstance3D", true, false):
			var trees: MultiMesh = (node as MultiMeshInstance3D).multimesh
			for i in trees.instance_count:
				var place: Transform3D = (node as Node3D).global_transform * trees.get_instance_transform(i)
				if best == Transform3D() or place.origin.distance_to(at) < best.origin.distance_to(at):
					best = place
		if best != Transform3D():
			var crown := best.origin + Vector3(0.0, 5.5, 0.0)
			views.append([species.trim_prefix("landscapelab_"), crown - sunward * 17.0 + Vector3(0.0, -3.5, 0.0), crown, 42.0])
	for view: Array in views:
		if _wanted(view[0]):
			_aim(flight._camera, view[1], view[2], view[3])
			out[view[0]] = await _shot("%s-%s" % [name, view[0]], flight._camera, flight._env, view[2])
	# In flight: [label, position from the camera, bank]. The sun stands behind the wing, or above it.
	for pass_by: Array in [["wing_backlit", sunward * 9.0 + Vector3(0.0, 1.2 + 9.0 * toward.y, 0.0), 62.0], ["wing_overhead", sunward * 6.0 + Vector3(0.0, 8.0, 0.0), 0.0],
			["wing_far", sunward * 40.0 + Vector3(0.0, 6.0 + 40.0 * toward.y, 0.0), 50.0]]:
		if not _wanted(pass_by[0]):
			continue
		var eye := Vector3(0.0, 1.7, -12.0)
		var pose := parked.duplicate()
		pose.pos = eye + (pass_by[1] as Vector3)
		# Flying across the view, with its underside to the camera and its top to the sun.
		pose.basis = Basis(Vector3.UP, atan2(-across.x, -across.z)) * Basis(Vector3.FORWARD, deg_to_rad(-float(pass_by[2])))
		flight._render_pose(pose, flight.session.surfaces(), 0.4)
		_aim(flight._camera, eye, pose.pos, 14.0 if pass_by[0] != "wing_far" else 4.0)
		out[pass_by[0]] = await _shot("%s-%s" % [name, pass_by[0]], flight._camera, flight._env, pose.pos)
	flight._render_pose(parked, flight.session.surfaces(), 0.0)
	return out


## LGT-37: a line of show smoke that is a few seconds old, 30 m away in front of the sun and opposite it.
func _smoke(time: String, flight: Flight) -> Dictionary:
	var out := {}
	var eye := Vector3(0.0, 1.7, 0.0)
	var toward: Vector3 = Atmosphere.state.get("sun_dir", flight._sun.global_transform.basis.z)
	var sunward := Vector3(toward.x, 0.0, toward.z).normalized()
	var entry := {"slot": "show", "enabled": true, "color": "#FFFFFFFF", "amount": 1.0, "width_m": 0.8, "lifetime_s": 6.0, "shape": "ribbon", "mode": "hold",
		"burst_s": 0.0, "pulse_period_s": 0.0, "pulse_duty": 0.0, "palette": [], "step_s": 0.0, "density": 2.0, "emission_rate_hz": 120.0,
		"palette_mode": "step", "jet_speed_mps": 0.0, "dispersion_m2_s": 0.05, "turbulence_mps": 0.5, "velocity_inheritance": 0.0}
	for view: Array in [["smoke_against_sun", sunward], ["smoke_with_sun", -sunward]]:
		if not _wanted(view[0]):
			continue
		var smoke := ProfileSmoke.new()
		flight.add_child(smoke)
		smoke.process_mode = Node.PROCESS_MODE_ALWAYS
		if not smoke.configure({"version": 2, "visual_seed": 6712, "schedule_policy": "ticks-240-v1", "smoke": [entry]},
				{"smoke_slots": [{"id": "show", "kind": "show", "position_m": [0, 0, 0], "direction": [0, 0, -1]}]}):
			_errors.append("smoke does not start: " + smoke._fault)
			smoke.free()
			continue
		var ahead: Vector3 = view[1]
		var across := ahead.cross(Vector3.UP)
		_aim(flight._camera, eye, eye + ahead * 30.0 + Vector3(0.0, 4.5, 0.0), 45.0)
		var pose := {tick = 0, slot_transforms = {}}
		for frame in 110: # a climbing pass at 15 m/s
			var s := frame / 30.0
			pose.slot_transforms.show = Transform3D(Basis(), ahead * 30.0 + across * (15.0 * s - 24.0) + Vector3(0.0, 3.0 + 0.7 * s * s, 0.0))
			smoke.advance(0.0 if frame == 0 else 1.0 / 30.0, pose, Vector3(0.6, 0.0, 0.0), 1.0, {})
			pose.tick += 8
			await RenderingServer.frame_post_draw
		smoke.pause()
		var label := "%s-%s" % [_file_name(time), view[0]]
		out[view[0]] = await _shot(label, flight._camera, flight._env, eye + ahead * 30.0)
		smoke.free()
	return out


func _wanted(label: String) -> bool:
	return _views.is_empty() or label in _views


static func _water_of(lake: Node3D) -> Vector3:
	var best := AABB()
	for node: Node in lake.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var box := mesh.global_transform * mesh.get_aabb()
		if box.size.x * box.size.z > best.size.x * best.size.z:
			best = box
	return best.get_center()


## LGT-11: every kind of installed lamp, seen close enough to judge its pool. The campfire, a race course and a parked
## helicopter join the same flight, so one start covers them all.
func _lamps(time: String, flight: Flight) -> Dictionary:
	flight.set_night_options("club", true, "auto")
	var clock_s := 0.08 # inside the REIL strobe
	var course := CourseVisual.new()
	var track := Track.load_file("res://data/race/tracks/openrc-practice-oval-1.json")
	var prepared := Track.prepare(track.track, flight.field, _level_ground) if track.ok else {ok = false}
	if not prepared.ok:
		_errors.append("%s race course: %s %s" % [time, track.get("errors", []), prepared.get("errors", [])])
	else:
		course.build(flight, prepared.course)
		course.set_next(0)
	var helicopter := Helicopter.build()
	flight.add_child(helicopter.root)
	helicopter.root.position = Vector3(9.0, 0.02, 7.0)
	var kit := HelicopterLights.attach(helicopter)
	var out := {}
	for view: Array in _lamp_views(flight, course, helicopter.root):
		if not _views.is_empty() and view[0] not in _views:
			continue
		var at: Vector3 = view[2]
		_aim(flight._camera, view[1], at, 50.0)
		_settle(flight._camera, flight._env, at)
		var exposure := flight._env.tonemap_exposure
		if not Atmosphere.state.is_empty():
			World.update(flight._env, clock_s, Vector3.ZERO, at, flight._camera)
		for node: Node in flight.find_children("*", "", true, false):
			if node.has_method("beacon_pulse"):
				node.set_clock(0.45) # the flagpole beacon at full output
			elif node.get_script() == RunwayLamps:
				node.present(flight._camera, clock_s)
		kit.update_visual(float(Atmosphere.state.get("sun_elevation_deg", 45.0)), exposure, {}, 0.0, 0.0, true)
		if prepared.ok:
			course.set_exposure(exposure)
			course.update(0.0, {phase = "COUNTDOWN", countdown_s_left = 1.0}, clock_s)
		out[view[0]] = await _shot("%s-lamps-%s" % [_file_name(time), view[0]], flight._camera, flight._env, at)
	return out


static func _level_ground(_north: float, _east: float) -> PackedFloat64Array:
	return PackedFloat64Array([0.0, 0.0, 0.0])


## [label, eye, target] per lamp. Positions come from the lamps themselves, so a moved fixture stays in view.
func _lamp_views(flight: Flight, course: CourseVisual, helicopter: Node3D) -> Array:
	var views: Array = []
	for row: Array in [["shelter", "WorkLight", Vector3(5.5, -1.0, 5.5), Vector3(0, -2.2, 0)],
			["flag", "FlagBeacon", Vector3(2.2, -0.6, 3.0), Vector3(0, -0.3, 0)],
			["pilot", "PilotStationLamp", Vector3(3.0, 1.1, 3.4), Vector3(0, -0.4, 0)],
			["veranda", "VerandaPool_West", Vector3(-1.5, 0.3, -7.0), Vector3(1.8, -0.9, 0)],
			["club", "PilotStationLamp", Vector3(9.0, 1.6, -4.0), Vector3(-2.0, 0.6, 14.0)],
			["campfire", "WarmFireLight", Vector3(3.0, 1.0, 3.2), Vector3(0, -0.2, 0)],
			["threshold", "runway_threshold_*", Vector3(-3.2, 1.0, 3.0), Vector3(1.0, 0, 0)],
			["edge", "runway_edge_*", Vector3(2.2, 0.8, 2.2), Vector3(0, -0.1, 0)],
			["windsock", "windsock_flood", Vector3(4.5, 1.2, 5.0), Vector3(-1.2, 2.2, 0)]]:
		var found := flight.find_children(row[1], "Light3D", true, false)
		if found.is_empty():
			_errors.append("no lamp called " + str(row[1]))
			continue
		var at: Vector3 = (found[0] as Node3D).global_position
		views.append([row[0], at + (row[2] as Vector3), at + (row[3] as Vector3)])
	if flight.find_child("RaceVenue", true, false) != null:
		views.append(["race_ground", Vector3(38.0, 2.4, -26.0), Vector3(58.0, 2.2, -50.0)])
	views.append(["aircraft", flight._airplane.root.global_position + Vector3(1.6, 0.9, -2.4), flight._airplane.root.global_position + Vector3(0, 0.2, 0)])
	var ground := helicopter.global_position
	views.append(["helicopter", ground + Vector3(-1.3, 0.75, -1.9), ground + Vector3(0, 0.05, -0.35)])
	if not course.gate_frames.is_empty():
		var gate: Dictionary = course.gate_frames[0]
		var centre: Vector3 = gate.centre
		views.append(["gate", centre - (gate.normal as Vector3) * 6.0 + Vector3(0, 0.8, 0), centre])
	return views


## The stock fuel-fire presentation on a parked aircraft: first the ignition flash, then the steady fire and smoke.
## The particles are advanced by preprocessing, so the picture does not depend on the frame rate.
func _crash(time: String, flight: Flight, at: Vector3) -> Dictionary:
	var fx := CrashEffects.new()
	flight.add_child(fx)
	fx.process_mode = Node.PROCESS_MODE_ALWAYS
	fx.prepare()
	var report := {"class": 4, "severity": 1.0, "component_group": "fuselage", "tank_ruptured": true, "surface": "grass"}
	fx.start(Vector3(at.x, 0.0, at.z) + Vector3(0.5, 0, 0), Vector3(6, -6, 0), report, 1.28, true, Vector3.ZERO)
	fx.apply_energy(CrashEffects.energy_outcome({kerosene = 1.28}, report, true, true))
	_aim(flight._camera, at + Vector3(1.9, 1.1, 3.4), at + Vector3(0, 0.35, 0), 48.0)
	_settle(flight._camera, flight._env, at)
	var out := {}
	for moment: Array in [["flash", 0.06, 0.12], ["fire", 1.6, 1.6]]:
		fx.update(float(moment[1]), false)
		for emitter: CPUParticles3D in fx.emitters:
			if emitter.emitting:
				emitter.speed_scale = 1.0 # preprocessing scales with it, so freeze only after that frame
				emitter.preprocess = float(moment[2])
				emitter.restart()
		await process_frame
		await process_frame
		for emitter: CPUParticles3D in fx.emitters:
			emitter.speed_scale = 0.0
		out[moment[0]] = await _shot("%s-crash-%s" % [time, moment[0]], flight._camera, flight._env, at)
		out[moment[0]].light_energy = fx.light.light_energy
	return out


## The lamps of the field and the race ground follow the hour in their own _process, and soft contacts the vehicle.
## Frozen with the session, the lamps would keep a night limit and the contacts would stay hidden.
func _keep_running(session: Node) -> void:
	for kind: String in ["AirfieldLighting", "RaceVenue", "ContactPatch*"]:
		for node: Node in session.find_children(kind, "", true, false):
			node.process_mode = Node.PROCESS_MODE_ALWAYS


func _truck(time: String, id: String) -> void:
	_select(time)
	var scene: Node = load(GROUND_SCENE).new()
	scene.enable_audio = false
	scene.vehicle_id = id
	scene.checkpoint_path = "user://lighting-reference/%s.json" % id
	scene.sky_config = SkyConfig.for_preset(_scene(time)[1])
	root.add_child(scene)
	if not scene.startup_error.is_empty() or scene.camera == null or scene._environment == null:
		_errors.append("%s %s: %s" % [time, id, scene.startup_error])
		scene.free()
		return
	scene._process(0.0)
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	_keep_running(scene)
	for layer: Node in scene.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var vehicle: Node3D = scene.visual.root
	var frame := vehicle.global_transform
	var centre := frame.origin + Vector3(0, 0.12, 0)
	var fx: Node = scene._effects
	var out := {}
	fx.headlights_enabled = true
	fx.auxiliary_enabled = true
	fx.neon_enabled = true
	_aim(scene.camera, centre + frame.basis * Vector3(-0.85, 0.42, -1.25), centre + frame.basis * Vector3(0, 0, -0.15), 48.0)
	_settle(scene.camera, scene._environment, centre)
	fx.refresh_lights({})
	out.front = await _shot("%s-%s-front" % [time, id], scene.camera, scene._environment, centre, vehicle)
	_aim(scene.camera, centre + frame.basis * Vector3(0.85, 0.42, 1.25), centre, 48.0)
	_settle(scene.camera, scene._environment, centre)
	fx.refresh_lights({"brake": 1.0})
	out.rear = await _shot("%s-%s-rear" % [time, id], scene.camera, scene._environment, centre, vehicle)
	fx.headlights_enabled = false
	fx.auxiliary_enabled = false
	fx.neon_enabled = false
	fx.refresh_lights({})
	out.unlit = await _shot("%s-%s-unlit" % [time, id], scene.camera, scene._environment, centre, vehicle)
	_report[time][id] = out
	scene.free()
	await process_frame


static func _aim(camera: Camera3D, eye: Vector3, target: Vector3, fov: float) -> void:
	camera.fov = fov
	camera.look_at_from_position(eye, target, Vector3.UP)


## Snap the exposure to its settled value for this view. Lamps that follow exposure must be updated after it.
static func _settle(camera: Camera3D, env: Environment, target: Vector3) -> void:
	if not Atmosphere.state.is_empty():
		World._adapt_clock = -1.0
		World.adapt(env, target, 0.0, camera)
		World.NightEyes.follow(env)


## Settle the exposure on `target`, draw, save the display image and measure it.
func _shot(label: String, camera: Camera3D, env: Environment, target: Vector3, subject: Node3D = null) -> Dictionary:
	_settle(camera, env, target)
	var image := ViewportColor.display_image(await _frame(), root.use_hdr_2d)
	image.convert(Image.FORMAT_RGB8)
	if image.get_size() != _size or image.save_png(_out.path_join(label + ".png")) != OK:
		_errors.append("invalid capture " + label)
		return {}
	var result := _measure(image, Rect2i(Vector2i.ZERO, _size))
	result.exposure = env.tonemap_exposure
	if subject != null:
		result.subject = _measure(image, _screen_box(camera, subject))
	return result


func _frame() -> Image:
	for i in 6:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## Shares of near-white and near-black pixels, the mean level, and how many different colours the area holds.
static func _measure(image: Image, area: Rect2i) -> Dictionary:
	area = area.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var data := image.get_data()
	var width := image.get_width()
	var white := 0
	var black := 0
	var total := 0
	var colours := {}
	for y in range(area.position.y, area.end.y):
		var at := (y * width + area.position.x) * 3
		for x in area.size.x:
			var r := data[at]
			var g := data[at + 1]
			var b := data[at + 2]
			at += 3
			if r >= NEAR_WHITE and g >= NEAR_WHITE and b >= NEAR_WHITE:
				white += 1
			elif r <= NEAR_BLACK and g <= NEAR_BLACK and b <= NEAR_BLACK:
				black += 1
			total += r + g + b
			colours[(r << 16) | (g << 8) | b] = true
	var pixels := maxi(area.get_area(), 1)
	return {near_white_pct = 100.0 * white / pixels, near_black_pct = 100.0 * black / pixels,
		mean = total / (3.0 * pixels), colours = colours.size()}


static func _screen_box(camera: Camera3D, subject: Node3D) -> Rect2i:
	var box := Rect2()
	var first := true
	for node: Node in subject.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var bounds := mesh.get_aabb()
		for i in 8:
			var point := mesh.global_transform * bounds.get_endpoint(i)
			if camera.is_position_behind(point):
				continue
			var at := camera.unproject_position(point)
			box = Rect2(at, Vector2.ZERO) if first else box.expand(at)
			first = false
	return Rect2i(box)


## Card luminance in scene units (1.0 = a perfect white surface under 100,000 lx), read before the tone curve.
## `up` faces the sky, `down` faces the ground, `sun` and `shade` stand upright toward and away from the light.
## Each reading holds the fill (sky and ambient) and the sun or moon apart. Compatibility needs that: it adds a
## shadowed sun after encoding to sRGB, so its total is brighter than the sum of the two.
func _cards(flight: Flight, time: String) -> Dictionary:
	var holder := Node3D.new()
	flight.add_child(holder)
	var camera := Camera3D.new()
	camera.near = 0.05
	camera.far = 4000.0
	camera.fov = 30.0
	holder.add_child(camera)
	var previous := flight._camera
	var env := flight._env
	_settle(previous, env, CARD_AT)
	camera.make_current()
	var exposure := env.tonemap_exposure
	var tone := env.tonemap_mode
	var hdr := root.use_hdr_2d
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	root.use_hdr_2d = true
	var sun := flight._sun
	var toward := sun.global_transform.basis.z
	var level := Vector3(toward.x, 0, toward.z).normalized()
	var facing := {up = Vector3.UP, down = Vector3.DOWN, sun = level, shade = -level}
	var encoded := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var compensation := Atmosphere.shadow_blend()
	var out := {exposure = exposure, light_up = maxf(toward.y, 0.0), encoded = encoded}
	for id: String in facing:
		for tone_id: String in (CARDS if id == "up" else {grey = CARDS.grey}):
			var card := _card(float(CARDS[tone_id]))
			holder.add_child(card)
			var normal: Vector3 = facing[id]
			var up := Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP
			# A quad faces +Z and looking_at aims -Z, so aim it away from the reader.
			card.global_transform = Transform3D(Basis.looking_at(-normal, up), CARD_AT)
			camera.look_at_from_position(CARD_AT + normal * 0.35, CARD_AT, up)
			var total := _patch(await _frame())
			var shown := sun.visible
			sun.visible = false
			var fill := _patch(await _frame())
			sun.visible = shown
			var light := total - fill
			if encoded:
				light = _decode(light) / compensation
				fill = _decode(fill)
			out[id if tone_id == "grey" else id + "_" + tone_id] = {fill = _list(fill / exposure), light = _list(light / exposure)}
			card.free()
	root.use_hdr_2d = hdr
	env.tonemap_mode = tone
	previous.make_current()
	holder.free()
	return out


static func _card(reflectance: float) -> MeshInstance3D:
	var card := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * CARD_M
	card.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(reflectance, reflectance, reflectance).linear_to_srgb()
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.metallic_specular = 0.0
	card.material_override = material
	return card


## Mean of the image centre, as stored.
static func _patch(image: Image) -> Vector3:
	var sum := Vector3.ZERO
	var centre := image.get_size() / 2
	for y in range(-20, 20, 2):
		for x in range(-20, 20, 2):
			var pixel := image.get_pixelv(centre + Vector2i(x, y))
			sum += Vector3(pixel.r, pixel.g, pixel.b)
	return sum / 400.0


## The inverse of Compatibility's own sRGB fit, which has no linear toe.
static func _decode(value: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for i in 3:
		out[i] = pow((value[i] + 0.055) / 1.055, 2.4) if value[i] > 0.0 else 0.0
	return out


static func _list(value: Vector3) -> Array:
	return [value.x, value.y, value.z]
