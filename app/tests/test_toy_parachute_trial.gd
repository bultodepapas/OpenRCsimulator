## TPD-02/03. Drive a retractable airplane and a scaled airplane from Home through the Workshop trial and back.
extends SceneTree

const App := preload("res://app_root.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Prefs := preload("res://app_state/preferences.gd")
const Trial := preload("res://workshop/trial.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Frames := preload("res://render/frames.gd")
const CORSAIR := "f4u-corsair-250"
const PREF_PATH := "user://test_toy_parachute_trial.cfg"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _freeze() -> void:
	var payload := {base_id = Catalog.DEFAULT_ID, base_bytes = FileAccess.get_file_as_bytes(Catalog.entry(Catalog.DEFAULT_ID).data),
		recipe = {scale = 1.25}}
	var plain := Trial.freeze(payload)
	var selection := {count = 4, batch = true}
	payload.toy_parachutes = selection
	var equipped := Trial.freeze(payload)
	selection.count = 1
	_check("trial freezes a detached load", equipped.get("toy_parachutes") == {count = 4, batch = true},
		str(equipped.get("errors")))
	_check("load has no effect on aircraft identity", plain.ok and equipped.ok and plain.identity == equipped.identity \
		and plain.presentation_identity == equipped.presentation_identity and not plain.has("toy_parachutes"))
	for invalid in [null, {}, {count = 0, batch = false}, {count = 5, batch = true}, {count = 2.5, batch = false},
			{count = 2, batch = 1}, {count = 2, batch = true, hatch = true}]:
		payload.toy_parachutes = invalid
		_check("malformed load refused", not Trial.freeze(payload).ok, str(invalid))
	payload.toy_parachutes = selection
	payload.recipe.scale = 0.5
	_check("undersized configuration cannot bypass the UI", not Trial.freeze(payload).ok)


func _run() -> void:
	_freeze()
	root.size = Vector2i(1920, 1080)
	var ui := UiDriver.new(self)
	var prefs := Prefs.DEFAULTS.duplicate(true)
	prefs.first_flight_hint_seen = true
	prefs.check_updates = false
	_check("isolated preferences", Prefs.save_to(PREF_PATH, prefs) == OK)
	var app := App.new()
	app.user_args = PackedStringArray()
	app.preferences_path = PREF_PATH
	app.home_flight_prefetch_mode = "off"
	app.window_focus_probe = func() -> bool: return true
	root.add_child(app)
	await ui.settle()
	app.open_workshop()
	await ui.settle()
	_check("Workshop opens", app.screens.is_top("workshop"))
	if app.screens.is_top("workshop"):
		var editor: Node = app.screens.top()
		await _fly(app, editor, ui, CORSAIR, 1.0, 1.4)
		await _fly(app, editor, ui, Catalog.DEFAULT_ID, 1.25, 1.25)
	await ui.close_app(app)
	for suffix: String in ["", ".display", ".controllers", ".legacy_rc"]:
		var path := ProjectSettings.globalize_path(PREF_PATH + suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("Toy parachute trial: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _fly(app: Node, editor: Node, ui: UiDriver, id: String, scale: float, pod_scale: float) -> void:
	editor.set_aircraft(id, true)
	if scale != 1.0:
		editor.set_recipe({scale = scale})
	editor.find_child("ToyParachutesEnabled", true, false).button_pressed = true
	editor.find_child("ToyParachuteBatch", true, false).button_pressed = true
	editor.find_child("ToyParachuteHatch", true, false).button_pressed = true
	var preview: Node3D = editor._preview._airplane_root.get_node_or_null("ToyPod")
	_check("fitted preview", preview != null)
	var fly := editor.find_child("TestFly", true, false) as Button
	fly.grab_focus()
	await ui.tap(KEY_ENTER)
	var flight: Node = app.flight
	_check("Test fly launches equipped " + id, flight != null and flight._toy_drop != null \
		and flight.aircraft_id == id and flight.session.gear_is_retractable() == (id == CORSAIR) \
		and flight.session.stage_backend_identity().backend == "gdscript_reference",
		str(editor._status_label.text))
	if flight != null and flight._toy_drop != null:
		flight.session.sim.process_mode = Node.PROCESS_MODE_DISABLED
		var pod: Node3D = flight._airplane.root.get_node("ToyPod")
		_check("same seat and size as editor", preview != null and pod.transform.is_equal_approx(preview.transform) \
			and is_equal_approx(pod.global_basis.x.length(), pod_scale) and flight.workshop_trial.scale == scale)
		_check("preview-only hatch does not carry over", flight._toy_drop.model.snapshot().door == 0.0 \
			and flight._toy_drop.model.remaining == 3)
		await ui.tap(KEY_I)
		_drop_sequence(flight, pod)
		app.open_pause()
		app.end_flight()
		await ui.settle()
		_check("same editor retains its load", app.flight == null and app.screens.top() == editor \
			and editor._parachutes.trial_config() == {count = 3, batch = true})


func _drop_sequence(flight: Node, pod: Node3D) -> void:
	var sim: Node = flight.session.sim
	var drop: RefCounted = flight._toy_drop
	var start: int = sim.tick
	for step: int in range(1, 355):
		sim.step()
		if not sim.fault_reason.is_empty() or sim.tick != start + step:
			_check("paired flight tick", false, sim.fault_reason)
			return
		if step in [49, 109, 169]:
			var i := int((step - 49) / 60.0)
			drop.present(1.0, 0.0, 1.0, true)
			flight._present_aircraft_root(flight._pose_of(sim.state), false)
			var pack: Node3D = pod.get_node("Pack%d" % i)
			var roll_outlet := pod.to_global(Vector3(0, -0.035, pack.position.z)) - pod.global_basis.y.normalized() * 0.035
			var shot: Dictionary = drop.model.snapshot().slots[i]
			_check("toy %d leaves directly below its own roll" % i, shot.phase == "packed" and not pack.visible \
				and Frames.ned_to_render(Array(shot.position)).distance_to(roll_outlet) < 0.0001)
	var snapshot: Dictionary = drop.model.snapshot()
	_check("one I press opens all three in sequence and closes the bay", not snapshot.busy and snapshot.door == 0.0 \
		and snapshot.remaining == 0 and snapshot.slots.all(func(s: Dictionary) -> bool: return s.phase == "open"))
