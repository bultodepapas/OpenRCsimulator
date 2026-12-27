## Cross-check every displayed axis against the live command path, including the jet's pad gains.
extends SceneTree

const Rates := preload("res://input/airplane_rates.gd")
const Editor := preload("res://ui/controls/airplane_rates.gd")
const Session := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Profile := preload("res://input/controller_profile.gd")
var checks := 0
var failed := 0


func check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", context)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := "user://test-airplane-rates-%d.cfg" % Time.get_ticks_usec()
	for id: String in Catalog.airplane_flyable_ids():
		var flight := Session.new()
		flight.physics_enabled = false
		flight.input_enabled = false
		flight.setup(Catalog.entry(id).data, id)
		flight.rate_tuning.path = path
		flight.rate_tuning.load_aircraft(id)
		check(flight.rate_profile_available() and flight.rate_tuning.overrides.is_empty(), id + " isolated defaults")
		flight.trims = {roll = 0.0, pitch = 0.0, yaw = 0.0}
		for kind: String in Rates.KINDS:
			flight.radio.disconnect_device()
			if kind != "keyboard":
				var p := Profile.defaults(kind, "mode2" if kind == "gamepad" else "radio_custom")
				if kind == "radio":
					p.rates_owner = "simulator"
				if kind == "gamepad":
					for axis: String in Rates.AXES:
						p[axis].deadzone = 0.0
				flight.radio.connect_device(5, {name = kind, known = true}, p)
				flight.radio.armed = true
			check(Rates.input_kind(flight.radio) == kind, id + " " + kind)
			var rows := Rates.defaults(flight.aircraft.model.controls, flight.radio)
			check(rows.normal.has("yaw") == (flight.throws_deg().rudder > 0), id + " installed axes")
			print("AUDIT ", JSON.stringify([id, Catalog.entry(id).name, kind, rows]))
			for level: String in Rates.LEVELS:
				flight.select_rate_profile(level)
				for raw: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
					_sample(flight, raw)
					var actual := flight.flown_commands()
					for axis: String in Rates.AXES:
						if rows[level].has(axis):
							var expo: float = rows[level][axis + "_expo"]
							var target: float = rows[level][axis] * raw * (1.0 - expo + expo * raw * raw)
							check(is_equal_approx(actual[axis], target), str([id, kind, level, axis, actual[axis], target]))
			if id == "big-gasser-123":
				_edit(flight, kind)
		flight.free()
	DirAccess.remove_absolute(path)
	print("Airplane rates: %d planes, %d checks, %d failed" % [Catalog.airplane_flyable_ids().size(), checks, failed])
	quit(int(failed > 0))


func _sample(flight: Node, value: float) -> void:
	flight.commands = {roll = value, pitch = value, yaw = value, throttle = 0.63}
	if flight.radio.is_gamepad():
		for axis: String in Rates.AXES:
			flight.radio.on_motion(5, flight.radio.profile[axis].axis, value)
		flight.commands = flight._controller_sticks()


func _edit(flight: Node, kind: String) -> void:
	var editor := Editor.new(flight)
	root.add_child(editor)
	editor.fields.pitch_slider.value = 70
	editor.fields.pitch_expo.value = 40
	editor.select_level("normal")
	editor.fields.pitch_expo.value = 27
	check(editor.draft.normal.pitch == editor.base.normal.pitch, "expo preserves exact travel")
	editor.fields.roll.value = 20
	editor._action("Reset")
	check(editor.level == "normal" and flight.rate_profile == "full", "preview does not switch flight")
	editor._action("Save")
	editor.free()
	editor = Editor.new(flight)
	root.add_child(editor)
	editor.fields.pitch.value = 45
	editor._action("Cancel")
	editor.free()
	check(flight.rate_tuning.overrides[kind].full.pitch == 0.7, "cancel discards travel draft")
	flight.rate_tuning.load_aircraft("big-gasser-123")
	check(flight.rate_tuning.overrides[kind].keys() == ["full"], kind + " reset and reload")
	_sample(flight, 0.5)
	check(is_equal_approx(flight.flown_commands().pitch, 0.245), kind + " one expo stage and saved travel")
	check(not Rates.valid({full = {pitch = 0.5}}) and not Rates.valid({full = {pitch = NAN, pitch_expo = 0.0}}), "reject incomplete and invalid tuning")
