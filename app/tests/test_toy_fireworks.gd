## Home fit, folding panels and display toys on each flying vehicle route.
extends SceneTree

const CollisionWorld := preload("res://scenery/collision_world.gd")
const Home := preload("res://ui/home.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Main := preload("res://main.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Scale := preload("res://ui/ui_scale.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Kit := preload("res://render/toy_fireworks.gd")
const Choice := preload("res://app_state/firework_choice.gd")
const Lake := preload("res://physics/lake_surface.gd")
const Profile := preload("res://input/controller_profile.gd")
const F4U := "f4u-corsair-250"
const STIK := "jensen-das-ugly-stik-60"
var failures := 0
var saved := {}
var skins := {}


class Preview extends Node3D:
	var airplane := {aircraft_id = F4U, root = Node3D.new()}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: Variant = "") -> void:
	if not ok:
		printerr("FAIL ", label, " ", detail)
		failures += 1


func _frames() -> void:
	for i in 6:
		await process_frame


func _run() -> void:
	await _home()
	await _flight()
	await _helicopter()
	_blimp()
	print("Toy fireworks: %d failed" % failures)
	quit(int(failures > 0))


func _home() -> void:
	root.size = Vector2i(1920, 1080)
	Scale.apply(root)
	var home := Home.new()
	var scene := Preview.new()
	root.add_child(scene)
	scene.add_child(scene.airplane.root)
	home.set_aircraft(F4U)
	var card := home.fireworks
	card.scene_source = func() -> Node3D: return scene
	card.saved_choice = func(id: String) -> String: return saved.get(id, "")
	card.choice_changed.connect(func(id: String, choice: String) -> void: saved[id] = choice)
	card.saved_skin = func(id: String) -> String: return skins.get(id, "")
	card.skin_changed.connect(func(id: String, skin: String) -> void: skins[id] = skin)
	root.add_child(home)
	home.enable_inspection(func(_event: InputEvent) -> void: pass, func() -> void: pass)
	home.reset_view.show()
	await _frames()
	_check(card.is_visible_in_tree() and card.launch_choice() == "" and card._preview == null, "clean Corsair")
	card.row.pressed.emit()
	await _frames()
	_check(card.is_open() and card.buttons.both.has_focus() and card.launch_choice() == "both", "default load")
	var ui := Driver.new(self)
	_check(card.launch_skin() == Choice.DEFAULT_SKIN, "existing loads keep the original finish")
	var stock := Kit.Models.instantiate()
	for skin: String in Choice.SKINS:
		_check(card.launch_skin() == skin and card.launch_choice() == "both", "paint preserves load", skin)
		for kind: String in ["Bomb", "Rocket"]:
			var toy: MeshInstance3D = card._preview.get_node(kind + "Shoe/" + kind)
			_check(toy.mesh.resource_path.contains("/%s.glb" % skin)
				and toy.mesh.get_aabb().is_equal_approx(stock.get_node(kind).mesh.get_aabb())
				and toy.get_parent().mesh == stock.get_node(kind + "Shoe").mesh,
				"preview uses selected mesh and stock fit", [skin, kind, toy.mesh.resource_path])
		card.next_skin.pressed.emit()
	stock.free()
	_check(card.launch_skin() == Choice.DEFAULT_SKIN, "cycle returns to the original")
	for key: String in ["both", "bombs", "rockets"]:
		var expected: int = {"both": 6, "bombs": 2, "rockets": 4}[key]
		_check(await ui.down_to(card.buttons[key].name, 2), "keyboard reaches " + key)
		await ui.tap(KEY_ENTER)
		_check(card.launch_choice() == key and card.buttons[key].button_pressed
			and card.buttons[key].button_group.get_pressed_button() == card.buttons[key], "visible selected load", key)
		_check(card._preview.get_child_count() == expected, "correct number of preview mounts")
		_check(card._actions.toy_bomb.is_visible_in_tree() == (expected != 4)
			and card._actions.toy_rocket.is_visible_in_tree() == (expected != 2),
			"hint only lists fitted toys", card._hint.text)
	await ui.tap(KEY_DOWN)
	_check(card.previous_skin.has_focus() or card.next_skin.has_focus(), "keyboard reaches the paint arrows", ui.focus_name())
	if card.next_skin.has_focus():
		await ui.tap(KEY_LEFT)
	await ui.tap(KEY_ENTER)
	_check(card.launch_skin() == Choice.SKINS.keys().back() and saved[F4U] == "rockets"
		and card._preview.get_child_count() == 4, "previous wraps without changing rockets")
	card.close_options()
	card.row.pressed.emit()
	_check(card.buttons.rockets.has_focus(), "reopening focuses the saved choice")
	card.buttons.both.pressed.emit()
	var profile := Profile.defaults("gamepad", "mode2")
	profile.actions.toy_bomb = {type = "button", button = JOY_BUTTON_A}
	profile.presentation.glyph_family = "xbox"
	card.set_controller(profile, {})
	_check(card._actions.toy_bomb.text.ends_with("  ·  A") and card._hint.text.contains("> 1 m"),
		"Home shows mapped control and height rule", card._hint.text)
	card.set_controller({kind = "radio", aux = {
		toy_bomb = {type = "switch", buttons = [10, 11], label = "SA"},
		toy_rocket = {type = "axis", axis = 7, channel = 8}}}, {})
	_check(card._actions.toy_bomb.text.ends_with("SA") and card._actions.toy_rocket.text.ends_with("CH8"),
		"radio controls use short switch and channel names")
	card.set_controller({}, {})
	_check(card._actions.toy_bomb.text == card.tr("Drop toy bomb"), "stale binding removed")
	Policy.reduced_flashes = true
	card.refresh_hint()
	var icon := card.buttons.both.get_node("ToyIcon")
	var last_burst: Tween = icon._burst
	card.buttons.both.pressed.emit()
	_check(icon._burst == last_burst and card._hint.text.contains(card.tr("Sound only")),
		"reduced flashes suppress the menu burst and show sound only")
	Policy.reduced_flashes = false
	card.refresh_hint()
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1600, 850), Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = size
		Scale.apply(root)
		await _frames()
		if size == Vector2i(1280, 720):
			card.close_options()
			home.smoke.row.grab_focus()
			_check(card.in_place and await Driver.new(self).down_to("AddFireworks", 2), "Down reaches fireworks at 720p")
		for opened: Control in [home.smoke, home.parachutes, card]:
			opened.row.pressed.emit()
			await _frames()
			if card.in_place:
				_check(home.get_global_rect().encloses(card.get_global_rect()) and card.global_position.y >= home.smoke.get_global_rect().end.y
					and not card.get_global_rect().intersects(home.reset_view.get_global_rect()),
					"all extras fit with " + str(opened.name), [size, card.get_global_rect()])
			else:
				_check(opened._dialog.visible and opened._dialog.size.y <= size.y, "compact dialog fits")
				opened.close_options()
				await _frames()
	_check(not home.smoke.launch_choice().is_empty() and not home.parachutes.launch_load().is_empty(), "other choices retained")
	root.size = Vector2i(1920, 1080)
	Scale.apply(root)
	await _frames()
	for id in Catalog.ids():
		if not Catalog.is_player_selectable(id) or Catalog.is_rotorcraft(id):
			continue
		home.set_aircraft(id)
		_check(home.aircraft_id == id and card.offered(), "airplane offers fireworks", id)
	home.set_aircraft(STIK)
	await _frames()
	_check(card.is_visible_in_tree() and card.launch_choice().is_empty() and card._preview == null
		and card.launch_skin() == Choice.DEFAULT_SKIN, "Stik starts clean")
	card.row.pressed.emit()
	card.buttons.bombs.pressed.emit()
	_check(card.launch_choice() == "bombs" and card._preview == null, "preview waits for the right airplane")
	scene.airplane.aircraft_id = STIK
	home.set_preview_state("ready")
	await _frames()
	var carrier := card._preview
	_check(is_instance_valid(carrier) and carrier.get_child_count() == 2 and scene.airplane.root.get_child_count() == 0,
		"Stik mounts stay outside the cached model")
	scene.airplane.root.position = Vector3(2, 1, 0)
	home.set_preview_state("ready")
	await _frames()
	_check(is_instance_valid(carrier) and card._preview == carrier and carrier.transform == scene.airplane.root.transform,
		"reused rack follows the new parking pose")
	for id: String in ["xcell-60-research", "rc-blimp-5m"]:
		scene.airplane.aircraft_id = id
		if id == "xcell-60-research":
			home.set_aircraft(id)
		else:
			home.set_activity(id)
		await _frames()
		_check(card.is_visible_in_tree() and card.launch_choice().is_empty() and card._preview == null,
			"starts without a rack", id)
		card.row.pressed.emit()
		_check(card.launch_choice() == "both" and card._preview.get_child_count() == 7
			and card._preview.has_node("FireworkRack"), "six shoes and rack", id)
		var choice := "rockets" if id == "rc-blimp-5m" else "bombs"
		card.buttons[choice].pressed.emit()
		_check(card.launch_choice() == choice, "selects directly without cycling", id)
		card.close_options()
	for activity: Dictionary in Roster.ACTIVITIES:
		home.set_activity(activity.id)
		if activity.id == "rc-blimp-5m":
			_check(card.offered() and card.launch_choice() == "rockets", "blimp remembers rockets")
		else:
			_check(not card.offered() and card.launch_choice().is_empty(), "no fireworks on other activities", activity.id)
	scene.airplane.aircraft_id = F4U
	home.set_aircraft(F4U)
	await _frames()
	_check(card.launch_choice() == "both" and card._preview.get_child_count() == 6
		and card.launch_skin() == skins[F4U], "returns with the Corsair load and paint")
	var path := "user://test_fireworks_%d.cfg" % Time.get_ticks_usec()
	var prefs := Preferences.DEFAULTS.duplicate(true)
	prefs.fireworks = {F4U: saved[F4U], STIK: saved[STIK], "invalid": "both", "xcell-60-research": saved["xcell-60-research"],
		"rc-blimp-5m": saved["rc-blimp-5m"], "mega-stick": 12}
	prefs.firework_skins = {F4U: skins[F4U], STIK: "unknown", "invalid": "cat", "mega-stick": 12}
	_check(Preferences.save_to(path, prefs) == OK and Preferences.load_from(path).fireworks == {
		F4U: "both", STIK: "bombs", "xcell-60-research": "bombs", "rc-blimp-5m": "rockets"},
		"only valid vehicle choices persist")
	_check(Preferences.load_from(path).firework_skins == {F4U: skins[F4U]}, "only valid toy paints persist")
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with(path.get_file()):
			DirAccess.remove_absolute("user://" + file)
	card.remove()
	_check(card._preview == null and saved[F4U].is_empty() and saved[STIK] == "bombs", "remove only affects the selected airplane")
	card.row.pressed.emit()
	_check(card.launch_skin() == skins[F4U] and card._preview.get_child_count() == 6, "refitting keeps the paint")
	home.free()
	scene.free()


func _press(flight: Node, key: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	flight._unhandled_input(event)


func _contacts(flight: Node) -> void:
	var field := Node3D.new()
	root.add_child(field)
	var kit := Kit.new()
	kit._toys = Kit.mount(F4U, "bombs", field, field)
	var start := kit._toys[0].global_position
	var ridge := func(x: float, _z: float, _time: float) -> float:
		return start.y + 0.1 if absf(x - start.x - 1.0) < 0.25 else start.y - 1.5
	for steps: int in [1, 2, 3, 6, 12]:
		kit.release(field, false, 0.0, Vector3(40, 0, 0))
		for i in steps:
			kit.present((i + 1) * 0.05 / steps, ridge)
		var toy := kit._active[0]
		_check(not toy.body.visible and absf(toy.impact_position.x - start.x - 0.75) < 0.001,
			"first edge of narrow ridge at %d Hz" % (steps * 20), toy.burst_s)
		kit.reset()
	# Scenery-free flights have no lake. Use the authored field in a separate session.
	var probe := Main.new()
	probe.session = preload("res://sim/flight_session.gd").new()
	var env: RefCounted = probe.session.environment
	env.surfaces = flight.session.environment.surfaces
	kit.environment = env
	env.lake = preload("res://data/lake_loader.gd").load_from().lake
	env.terrain_overlay = preload("res://physics/ground_vehicle/airfield_track.gd").load_default().track
	for site: Vector3 in [Vector3(125, 7, -110), Vector3(172, 7, -110), Vector3(-4.8, 7, -36), Vector3(0, 7, 0)]:
		field.position = site - start
		kit.release(field, false, 3.0, Vector3.ZERO)
		kit.present(4.5, kit.ground, {}, false, env.ground_max_height())
		var drop := kit._active[0]
		var surface: float = env.ground(-site.z, site.x)[0]
		if site.x == 125:
			surface = -Lake.water_height_down(env.lake, -site.z, site.x, 3.0 + drop.burst_s)
		_check(not drop.body.visible and absf(drop.body.global_position.y + drop.hit_offset.y - surface - drop.hit_radius) < 0.001,
			"wave, bank, circuit and runway contact", [drop.body.global_position, surface])
		kit.reset()
	probe.session.free()
	probe.free()
	field.free()


func _radio(flight: Node) -> void:
	var profile := Profile.defaults("radio", "radio_custom")
	profile.aux = {
		"toy_bomb": {type = "axis", axis = 5, off = -1.0, on = 1.0, invert = false},
		"toy_rocket": {type = "axis", axis = 6, off = -1.0, on = 1.0, invert = false},
	}
	var radio: RefCounted = flight.session.radio
	radio.connect_device(7, {id = 7, name = "Test radio"}, profile)
	var kit: RefCounted = flight._fireworks
	for axis in [5, 6]:
		radio.on_motion(7, axis, 1.0)
	flight._poll_toy_switch()
	_check(kit._active.is_empty() and flight._aux_waiting_for_off().get("toy_bomb", false),
		"bound switches need fresh OFF")
	for axis in [5, 6]:
		radio.on_motion(7, axis, -1.0)
		flight._poll_toy_switch()
		radio.on_motion(7, axis, 1.0)
		flight._poll_toy_switch()
		flight._poll_toy_switch()
	_check(kit._active.size() == 2 and not kit._active[0].rocket and kit._active[1].rocket,
		"each armed switch releases one toy")
	radio.disconnect_device()


func _flight() -> void:
	var flight := Main.new()
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.external_controller_selection = true
	flight.firework_choice = "both"
	flight.firework_skin = "cat"
	flight.smoke_choice = preload("res://app_state/smoke_choice.gd").default_choice(F4U)
	flight.set_user_args(PackedStringArray(["--aircraft=" + F4U, "--start=airborne", "--toy-parachutes",
		"--accident-report=off", "--crash-effects=off"]))
	root.add_child(flight)
	while not flight.startup_complete and flight.startup_error.is_empty():
		await process_frame
	var kit := flight._fireworks
	_check(kit != null and flight._toy_drop != null and flight._profile_smoke != null, "Corsair prepared with all three extras", flight.startup_error)
	if kit != null:
		_contacts(flight)
		var sim: Node = flight.session.sim
		flight._render_pose(flight._current_pose(), flight.session.surfaces(), 0.0)
		var toy: Node3D = kit._toys[0]
		var start := toy.global_position
		flight._wing_fold = 1.0
		flight._render_pose(flight._current_pose(), flight.session.surfaces(), 0.0)
		_press(flight, KEY_X)
		_check(toy.global_position.distance_to(start) > 0.2 and kit._active.is_empty(), "fold carries and locks toys")
		flight._wing_fold = 0.0
		flight._render_pose(flight._current_pose(), flight.session.surfaces(), 0.0)
		_check(toy.global_position.is_equal_approx(start), "unfold returns toy")
		flight.session.hold("menu")
		_press(flight, KEY_X)
		flight.session.release("menu")
		flight.session.resume()
		_press(flight, KEY_M, true)
		_check(kit._active.is_empty(), "held and echoed keys ignored")
		var state: PackedFloat64Array = sim.state.duplicate()
		_press(flight, KEY_X)
		_press(flight, KEY_M)
		_check(kit._active.size() == 2 and not toy.visible and not kit._toys[2].visible, "independent releases", kit._active.size())
		var floor_y := func(_x: float, _z: float, _time: float) -> float: return -1000.0
		if kit._active.size() == 2:
			var drop: Node3D = kit._active[0]
			var jet: Node3D = kit._active[1]
			_check(drop.body.mesh == toy.mesh and jet.body.mesh == kit._toys[2].mesh
				and drop.body.mesh.resource_path.contains("/cat.glb") and jet.body.mesh.resource_path.contains("/cat.glb"),
				"both airborne toys retain their paint")
			kit.present(sim.time() + 0.5, floor_y)
			var bomb: Vector3 = drop.body.position
			var rocket: Vector3 = jet.body.position
			_check(bomb.distance_to(rocket) > 5.0 and bomb.distance_to(rocket) < 7.5 and bomb.y < 0, "different paths")
			_check(drop.trail.multimesh == jet.trail.multimesh and jet.trail.multimesh.instance_count <= 108,
				"shared smoke and flame buffer")
			_check(drop.audio != null and drop.audio.stream.resource_path.ends_with("whistle.wav")
				and jet.audio.stream.resource_path.ends_with("whoosh.wav") and jet.audio.bus == kit.soundscape.output_bus(),
				"positional launch cues on flight bus")
			# Let the pending 3D voices start while the flight controller stays disabled.
			drop.audio.process_mode = Node.PROCESS_MODE_ALWAYS
			jet.audio.process_mode = Node.PROCESS_MODE_ALWAYS
			await physics_frame
			await physics_frame
			_check(drop.audio.playing and jet.audio.playing, "launch sounds start")
			kit.present(sim.time() + 0.5, floor_y, {}, true)
			_check(drop.body.position == bomb and drop.audio.stream_paused, "pause holds display and sound")
			kit.present(sim.time() + 1.1, floor_y)
			_check(jet.body.visible and jet.confetti == null and not drop.audio.stream_paused, "no timed airburst")
			var post: Vector3 = jet.global_position + jet.path(1.43)
			var proxies: Array[Dictionary] = []
			CollisionWorld._add_box_at_down(proxies, "post", "building", "post", "solid",
				-post.z, post.x, -post.y, 0.1, 3.0, 0.1, 0.0)
			kit.present(sim.time() + 1.7, floor_y, {proxies = proxies, bins = CollisionWorld._build_bins(proxies)})
			_check(not jet.body.visible and jet.contact_proxy.get("id") == "post" and jet.confetti.global_position.distance_to(post) < 0.25 and drop.body.visible,
				"rocket hits thin obstacle between frames")
			_check(jet.audio.stream.resource_path.ends_with("pop.wav") and jet.trail == null, "coasting pop after burnout")
			kit.present(sim.time() + 2.5, floor_y)
			_check(jet.trail == null and drop.body.visible, "exhaust clears while bomb keeps falling")
			var surface: float = drop.global_position.y + drop.path(2.7).y
			kit.present(sim.time() + 3.0, func(_x: float, _z: float, _time: float) -> float: return surface)
			_check(not drop.body.visible and is_equal_approx(drop.confetti.global_position.y, surface)
				and absf(drop.burst_s - 2.7) < 0.01 and drop.audio.stream.resource_path.ends_with("pop.wav"),
				"bomb bursts at surface with sound")
			_check(drop.confetti.multimesh == jet.confetti.multimesh and jet.confetti.multimesh.instance_count <= 256,
				"shared confetti buffer")
			kit.present(sim.time() + 6.0, floor_y)
			_check(kit._active.is_empty() and sim.state == state, "display expires without writing flight state")
		for i in 5:
			_press(flight, KEY_M)
		_check(kit._active.size() == 3 and kit._toys[1].visible, "finite rocket supply")
		_press(flight, KEY_X)
		_check(kit._active.size() == 4, "both racks depleted")
		flight.session.reset()
		_check(kit._active.is_empty() and kit._toys.all(func(item: Node3D) -> bool: return item.visible), "restart reloads")
		var quality := Policy.quality
		Policy.quality = "high"
		for i in 2:
			_press(flight, KEY_X)
		for i in 4:
			_press(flight, KEY_M)
		kit.present(sim.time() + 0.1, floor_y)
		_check(kit._active.size() == 6 and kit._active.all(func(item: Node3D) -> bool:
			return item.trail.multimesh == kit._active[0].trail.multimesh and item.trail.multimesh.instance_count == 108),
			"all six toys share one high quality trail buffer")
		_check(kit._active.all(func(item: Node3D) -> bool:
			return is_equal_approx(item.audio.max_db, -3.0 + linear_to_db(1.0 / sqrt(6.0)))),
			"salvo shares launch headroom")
		var trail: Node = kit._active[0].trail
		Policy.quality = "standard"
		kit.present(sim.time() + 0.2, floor_y)
		_check(kit._active[0].trail == trail and trail.multimesh.instance_count == 60
			and trail.material_override.get_shader_parameter("puff_count") == 48, "live trail switches density")
		Policy.quality = "high"
		var near_ground := func(_x: float, _z: float, _time: float) -> float: return start.y - 1.0
		kit.present(sim.time() + 1.0, near_ground)
		_check(kit._active.all(func(item: Node3D) -> bool:
			return (item.confetti != null and item.confetti.multimesh == kit._active[0].confetti.multimesh
				and item.confetti.multimesh.instance_count == 256)), "six simultaneous confetti bursts")
		var voice: Node = kit._active[0].audio
		var paper: Node = kit._active[0].confetti
		var impact: float = kit._active[0].burst_s
		Policy.quality = "standard"
		kit.present(sim.time() + 1.1, near_ground)
		_check(kit._active[0].confetti == paper and paper.multimesh.instance_count == 128
			and kit._active[0].burst_s == impact and kit._active[0].audio == voice, "density preserves age and voice")
		for i in 6:
			_check(kit._active[i].confetti.material_override.get_shader_parameter("slot") == i, "distinct burst streams")
		Policy.show_vfx = false
		kit.present(sim.time() + 1.2, near_ground)
		_check(not is_instance_valid(paper), "turning off effects removes the active burst")
		Policy.show_vfx = true
		Policy.quality = "high"
		kit.present(sim.time() + 1.3, near_ground)
		_check(kit._active[0].confetti.multimesh.instance_count == 256 and kit._active[0].audio == voice
			and kit._active[0].burst_s == impact, "restoring visuals keeps the original burst clock")
		flight.session.reset()
		_check(kit._active.is_empty() and not is_instance_valid(voice), "restart clears particles and sounds")
		Policy.quality = quality
		_radio(flight)
		if kit._active.size() == 2:
			kit.present(sim.time() + 0.1, floor_y)
			var airborne: Node = kit._active[0]
			var second: Node = kit._active[1]
			var obstacle := func(x: float, z: float, _time: float) -> float:
				return start.y if Vector2(x, z).distance_to(Vector2(second.global_position.x, second.global_position.z)
					+ Vector2(second.path(0.2).x, second.path(0.2).z)) < 0.3 else -1000.0
			kit.present(sim.time() + 0.21, obstacle)
			_check(airborne.body.visible and second.confetti != null, "crash fixture includes a burst and a falling toy")
			paper = second.confetti
			voice = airborne.audio
			trail = airborne.trail
			flight.session.crash = {reason = "fixture"}
			flight._present_fireworks(true)
			_press(flight, KEY_X)
			_check(kit._active.is_empty() and not is_instance_valid(airborne) and not is_instance_valid(voice)
				and not is_instance_valid(paper) and not is_instance_valid(trail) and not toy.visible and kit._toys[1].visible,
				"crash retires detached displays without rearming")
			flight.session.crash = {}
		flight.session.reset()
		Policy.reduced_flashes = true
		_press(flight, KEY_X)
		kit.present(sim.time() + 0.1, floor_y)
		_check(kit._active.size() == 1 and kit._active[0].trail == null, "reduced flashes")
		kit.present(sim.time() + 1.0, near_ground)
		_check(kit._active[0].confetti == null and kit._active[0].audio.stream.resource_path.ends_with("pop.wav"),
			"reduced flashes keeps sound only")
		Policy.reduced_flashes = false
		flight.session.start_choice = flight.session.START_RUNWAY
		flight.session.reset()
		_press(flight, KEY_M)
		_check(kit._active.is_empty(), "no launch on the runway")
	if flight.recorder != null:
		flight.recorder.detach()
	flight.free()
	await process_frame


func _helicopter() -> void:
	var flight := preload("res://helicopter_main.gd").new()
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.external_controller_selection = true
	flight.firework_choice = "rockets"
	flight.firework_skin = "field"
	flight.set_user_args(PackedStringArray(["--start=airborne", "--soundscape=off"]))
	root.add_child(flight)
	while not flight.startup_complete:
		await process_frame
	var kit := flight._fireworks
	_check(kit != null and kit._toys.size() == 4, "helicopter carries rockets alone")
	if kit != null:
		flight.session.sim.set_paused(true)
		_press(flight, KEY_M)
		_check(kit._active.is_empty(), "paused hover ignores rockets")
		flight.session.resume()
		_press(flight, KEY_X)
		_press(flight, KEY_M)
		_check(kit._active.size() == 1 and kit._active[0].rocket
			and kit._active[0].body.mesh.resource_path.contains("/field.glb"), "only the fitted painted rocket fires")
		flight.session.set_start_choice("ground")
		flight.session.reset()
		_press(flight, KEY_M)
		_check(kit._active.is_empty() and kit._toys[0].visible, "reset refills, pad launch blocked")
	flight.free()


func _blimp() -> void:
	var scene := preload("res://vehicles/airship/airship_scene.gd").new()
	scene.enable_audio = false
	scene.enable_world = false
	scene.firework_choice = "both"
	scene.firework_skin = "fallout"
	root.add_child(scene)
	var kit := scene._fireworks
	_check(kit != null and kit._toys.size() == 6, "blimp carries six toys")
	if kit != null:
		_press(scene, KEY_X)
		_check(kit._active.is_empty(), "paused blimp ignores release")
		scene.handle_action("resume")
		_press(scene, KEY_X)
		_press(scene, KEY_M)
		scene._open_menu("Pause")
		var from: Vector3 = kit._toys[2].global_position
		scene._swap_skin("historico")
		_check(kit._toys[2].mesh.resource_path.contains("/fallout.glb"), "blimp paint leaves toy paint alone")
		_check(kit._toys[2].global_position.is_equal_approx(from) and kit._active.size() == 2
			and not kit._toys[0].visible and not kit._toys[2].visible, "blimp paint preserves spent slots and active toys")
		scene.start_index = 1
		scene._restart()
		scene._process(0.0)
		scene.handle_action("resume")
		_press(scene, KEY_M)
		_check(kit._active.is_empty() and kit._toys[2].visible and not scene.session.paused,
			"blimp reset refills, wheel launch blocked")
	scene.free()
