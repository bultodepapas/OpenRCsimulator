## TPD-03. Exercise each admitted stock airframe with its own gear, powertrain and weather state.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Trial := preload("res://workshop/trial.gd")
const Session := preload("res://accessories/parachute/toy_parachute_session.gd")
const Drop := preload("res://accessories/parachute/toy_parachute_flight.gd")
const Field := preload("res://data/field_loader.gd")
const Weather := preload("res://physics/wind_config.gd")

var _failures := 0
var _tested := 0
var _selectable := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	var field := Field.load_from()
	_check("Club field", field.ok)
	if field.ok:
		for id: String in Catalog.ids():
			if Drop.Mount.resolve(id).is_empty():
				continue
			if Catalog.is_player_selectable(id):
				# Workshop uses the ordinary ideal source even when stock defaults to a finite pack.
				var loadout := {count = 4, batch = true}
				var trial := Trial.freeze({base_id = id, base_bytes = FileAccess.get_file_as_bytes(Catalog.data_for(id)),
					recipe = {}, toy_parachutes = loadout})
				_check(id + " equipped Workshop trial", trial.ok and trial.toy_parachutes == loadout, str(trial.get("errors")))
				_selectable += 1
			_test_airplane(id, field.field)
	_check("seven selectable aircraft exercised", _selectable == 7)
	_check("all ten catalog installations exercised", _tested == 10)
	print("Toy parachute fleet: %d installations, %d failed" % [_tested, _failures])
	quit(1 if _failures else 0)


func _test_airplane(id: String, field: Dictionary) -> void:
	var session := Session.new()
	session.process_mode = Node.PROCESS_MODE_DISABLED
	session.external_controller_selection = true
	session.input_enabled = false
	_check(id + " weather", session.setup_weather(Weather.GENTLE_PRACTICE))
	session.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	_check(id + " field", session.set_field(field))
	session.start_choice = Session.START_AIRBORNE
	root.add_child(session)
	session.reset()
	var drop := Drop.new()
	var ready: bool = session.is_flyable() and not session.sim.paused \
		and drop.install(session, PackedFloat64Array([0.35, 0.55]), true, "off")
	_check(id + " installation", ready, session.start_error)
	if ready:
		_test_release(id, session, drop)
	session.free()


func _test_release(id: String, session: Session, drop: Drop) -> void:
	_tested += 1
	var sim: Node = session.sim
	drop.request()
	for tick: int in range(1, 111):
		sim.step()
		if sim.tick != tick or drop.model.tick != tick or not sim.fault_reason.is_empty():
			_check(id + " paired tick %d" % tick, false, sim.fault_reason)
			return
	var shots: Array = drop.model.checkpoint().slots
	_check(id + " departures", shots.size() == 2 and shots[0].separated == 49 and shots[1].separated == 109)
	_check(id + " one inflating and one packed", drop.model.snapshot().slots[0].phase == "inflating" \
		and drop.model.snapshot().slots[1].phase == "packed")
	var bad: Dictionary = session.checkpoint()
	if not bad.has("toy_drop"):
		_check(id + " paired checkpoint", false)
		return
	bad.toy_drop.recipe = "stik-sliding-pod-1"
	_check(id + " refuses retired centre exit", not session.restore_checkpoint(bad) and sim.tick == 110)
	print("Checked ", id)
