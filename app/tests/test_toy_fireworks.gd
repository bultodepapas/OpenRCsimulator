## Home fit, folding panels and independent display toys in a live Corsair flight.
extends SceneTree

const Home := preload("res://ui/home.gd")
const Main := preload("res://main.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Scale := preload("res://ui/ui_scale.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const F4U := "f4u-corsair-250"
const STIK := "jensen-das-ugly-stik-60"
var failures := 0
var saved := {}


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
	root.add_child(home)
	await _frames()
	_check(card.is_visible_in_tree() and card.launch_choice() == "" and card._preview == null, "clean Corsair")
	card.row.pressed.emit()
	await _frames()
	_check(card.is_open() and card.load_button.has_focus() and card.launch_choice() == "both", "default load")
	for expected: int in [6, 2, 4]:
		_check(card._preview.get_child_count() == expected, "correct number of preview mounts")
		card.load_button.pressed.emit()
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		Scale.apply(root)
		await _frames()
		for opened: Control in [home.smoke, home.parachutes, card]:
			opened.row.pressed.emit()
			await _frames()
			if card.in_place:
				_check(home.get_global_rect().encloses(card.get_global_rect()) and card.global_position.y >= home.smoke.get_global_rect().end.y,
					"all extras fit with " + str(opened.name), [size, card.get_global_rect()])
			else:
				_check(opened._dialog.visible and opened._dialog.size.y <= size.y, "compact dialog fits")
				opened.close_options()
				await _frames()
	_check(not home.smoke.launch_choice().is_empty() and not home.parachutes.launch_load().is_empty(), "other choices retained")
	home.set_aircraft(STIK)
	await _frames()
	_check(not card.visible and card.launch_choice().is_empty() and card._preview == null, "unsupported airplane")
	home.set_aircraft(F4U)
	await _frames()
	_check(card.launch_choice() == "both", "returns with toys")
	var path := "user://test_fireworks_%d.cfg" % Time.get_ticks_usec()
	var prefs := Preferences.DEFAULTS.duplicate(true)
	prefs.fireworks = {F4U: saved[F4U], STIK: "both", "invalid": 12}
	_check(Preferences.save_to(path, prefs) == OK and Preferences.load_from(path).fireworks == {F4U: "both"}, "only valid choices persist")
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with(path.get_file()):
			DirAccess.remove_absolute("user://" + file)
	card.remove()
	_check(card._preview == null and saved[F4U].is_empty(), "remove takes everything off")
	home.free()
	scene.free()


func _press(flight: Node, key: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	flight._unhandled_input(event)


func _flight() -> void:
	var flight := Main.new()
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.external_controller_selection = true
	flight.firework_choice = "both"
	flight.smoke_choice = preload("res://app_state/smoke_choice.gd").default_choice(F4U)
	flight.set_user_args(PackedStringArray(["--aircraft=" + F4U, "--start=airborne", "--soundscape=off", "--toy-parachutes",
		"--accident-report=off", "--crash-effects=off"]))
	root.add_child(flight)
	while not flight.startup_complete and flight.startup_error.is_empty():
		await process_frame
	var kit := flight._fireworks
	_check(kit != null and flight._toy_drop != null and flight._profile_smoke != null, "Corsair prepared with all three extras", flight.startup_error)
	if kit != null:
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
		var floor_y := func(_x: float, _z: float) -> float: return -1000.0
		if kit._active.size() == 2:
			kit.present(sim.time() + 0.5, floor_y, Basis.IDENTITY, 1.0)
			var bomb: Vector3 = kit._active[0].body.position
			var rocket: Vector3 = kit._active[1].body.position
			_check(bomb.distance_to(rocket) > 8.0 and bomb.y < 0, "different paths")
			kit.present(sim.time() + 0.5, floor_y, Basis.IDENTITY, 1.0)
			_check(kit._active[0].body.position == bomb, "same clock holds display still")
			kit.present(sim.time() + 1.1, floor_y, Basis.IDENTITY, 1.0)
			_check(not kit._active[1].body.visible and kit._active[1].glitter.visible, "rocket bursts")
			kit.present(sim.time() + 1.2, func(_x: float, _z: float) -> float: return 50.0, Basis.IDENTITY, 1.0)
			_check(not kit._active[0].body.visible and is_equal_approx(kit._active[0].body.global_position.y, 50.2),
				"bomb bursts at terrain before the time limit")
			kit.present(sim.time() + 3.6, floor_y, Basis.IDENTITY, 1.0)
			_check(kit._active.is_empty() and sim.state == state, "display expires without writing flight state")
		for i in 5:
			_press(flight, KEY_M)
		_check(kit._active.size() == 3 and kit._toys[1].visible, "finite rocket supply")
		flight.session.reset()
		_check(kit._active.is_empty() and kit._toys.all(func(item: Node3D) -> bool: return item.visible), "restart reloads")
		Policy.reduced_flashes = true
		_press(flight, KEY_X)
		kit.present(sim.time() + 0.1, floor_y, Basis.IDENTITY, 1.0)
		_check(kit._active.size() == 1 and kit._active[0].glitter == null, "reduced flashes")
		Policy.reduced_flashes = false
		flight.session.start_choice = flight.session.START_RUNWAY
		flight.session.reset()
		_press(flight, KEY_M)
		_check(kit._active.is_empty(), "no launch on the runway")
	if flight.recorder != null:
		flight.recorder.detach()
	flight.free()
	await process_frame
