# Battery box: a few shared packs, real-time charging, and starts that resume a partly used pack. Software
# verification only. Clocks are passed in, so nothing here waits.
extends SceneTree

const Box := preload("res://app_state/battery_box.gd")
const Main := preload("res://main.gd")
const Flight := preload("res://sim/flight_session.gd")
const Recorder := preload("res://sim/recorder.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Home := preload("res://ui/home.gd")
const Sensors := preload("res://render/overlays/battery_sensors.gd")
const BatteryPanel := preload("res://render/overlays/battery_panel.gd")

const TIMBER := "turbo-lumber-evolution"
const NOW := 1_800_000_000.0
const CHARGE_S := 45.0 * 60.0
const PATH := "user://test_battery_box.json"

var checks := 0
var failures := 0


func check(label: String, ok: bool, detail: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, " ", detail)


func _initialize() -> void:
	TranslationServer.set_locale("en")
	_packs_and_charger()
	_saved_file()
	_session_starts()
	_workshop_detach()
	_home_choice()
	_clean()
	print("Battery box: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _clean() -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with(PATH.get_file()):
			DirAccess.remove_absolute("user://" + name)


## A start that is accepted: choose a pack, then connect it.
func _begin(box: RefCounted, now: float) -> Dictionary:
	var pack: Dictionary = box.choose(now)
	if pack.ok:
		box.take(pack.index, now)
	return pack


func _packs_and_charger() -> void:
	var box := Box.new("", NOW)
	check("a new box has three full packs", box.ready_count(NOW) == 3 and box.minutes_to_next(NOW) == 0)
	var first: Dictionary = _begin(box, NOW)
	check("the first start takes a full pack", first.ok and first.index == 0 and first.charge == 1.0)
	box.record(0.6)
	check("a restart keeps the same pack and its charge", _begin(box, NOW).index == 0 and _begin(box, NOW).charge == 0.6)
	box.record(0.9)
	check("a rewound flight does not refill", _begin(box, NOW).charge == 0.6)
	box.record(NAN)
	check("an unreadable charge changes nothing", _begin(box, NOW).charge == 0.6)
	box.finish(NOW)
	check("the next flight finishes the started pack first", _begin(box, NOW).index == 0)
	box.record(0.1)
	check("an empty pack is swapped", _begin(box, NOW).index == 1)
	check("the empty pack charges", box.ready_count(NOW) == 2)
	box.record(0.0)
	_begin(box, NOW + 60.0)
	box.record(0.0)
	check("no pack left refuses the start", not _begin(box, NOW + 120.0).ok)
	check("the wait is the first pack's", box.minutes_to_next(NOW + 120.0) == 43, box.minutes_to_next(NOW + 120.0))
	check("a pack is ready after its charge time", not _begin(box, NOW + CHARGE_S - 1.0).ok and _begin(box, NOW + CHARGE_S).ok)
	var refused := Box.new("", NOW)
	_begin(refused, NOW)
	refused.record(0.2)
	check("choosing a spare connects nothing yet", refused.choose(NOW).index == 1 and refused.current == 0)
	refused.record(0.1)
	check("so a refused start drains no spare", refused.packs[0].charge == 0.1 and refused.packs[1].charge == 1.0, refused.packs)
	var back := Box.new("", NOW)
	back.packs = [{charge = 0.0, ready_at = NOW + CHARGE_S}] as Array[Dictionary]
	check("a clock set back waits at most one charge", back.minutes_to_next(NOW - 1.0e6) == 45)


func _saved_file() -> void:
	_clean()
	var box := Box.new(PATH, NOW)
	_begin(box, NOW)
	box.record(0.5)
	box.save()
	var again := Box.new(PATH, NOW)
	check("a partly used pack survives closing the game", _begin(again, NOW).charge == 0.5)
	again.record(0.05)
	again.save() # the game stops in flight, without finish()
	var killed := Box.new(PATH, NOW)
	check("a pack emptied before a kill goes on the charger", killed.ready_count(NOW) == 2 and killed.minutes_to_next(NOW) == 0)
	killed.save()
	check("its charger time is saved", Box.new(PATH, NOW + CHARGE_S).ready_count(NOW + CHARGE_S) == 3)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	var damaged := Box.new(PATH, NOW)
	check("a damaged file starts a full box and stays writable", damaged.ready_count(NOW) == 3 and damaged.save() == OK)
	file = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({format = Box.FORMAT, version = 2}))
	file.close()
	check("a newer file is never overwritten", Box.new(PATH, NOW).save() == ERR_FILE_NO_PERMISSION)


func _flight(source := Callable()) -> Node:
	var session: Node = Flight.new()
	session.setup(Catalog.data_for(TIMBER, "pack"), TIMBER)
	session.input_enabled = false
	session.battery_pack_source = source
	session.reset()
	return session


func _run(session: Node, ticks: int) -> bool:
	for _index: int in ticks:
		session.sim.step()
		if not session.sim.fault_reason.is_empty():
			print("fault: ", session.sim.fault_reason)
			return false
	return true


func _session_starts() -> void:
	var plain := _flight()
	var full := _flight(func() -> Dictionary: return {ok = true, charge = 1.0, number = 1, count = 3})
	check("a full box pack starts exactly like no box", plain.sim.continuous == full.sim.continuous and plain.sim.state == full.sim.state)
	check("and flies exactly alike", _run(plain, 240) and _run(full, 240) and plain.sim.state == full.sim.state
		and plain.sim.continuous == full.sim.continuous)
	check("no box fields without a box", not plain.electrical_state().has("box_pack"))
	plain.free()
	full.free()

	var answer := {ok = true, charge = 0.5, number = 2, count = 3}
	var half := _flight(func() -> Dictionary: return answer)
	check("a half pack is flyable", half.is_flyable(), half.start_error)
	check("and starts half charged", is_equal_approx(half.battery_charge_fraction(), 0.5), half.battery_charge_fraction())
	var point: Dictionary = half.electrical_state()
	check("average charge follows the weak cell", absf(float(point.soc) - 0.5) < 0.02, point.soc)
	check("the 4S pack is still counted as 4S", int(point.esc_detected_cells) == 4, point.esc_detected_cells)
	var reading: Dictionary = Sensors.new().update(0.0, point)
	check("the display continues from the used charge", absf(float(reading.remaining_pct) - 50.0) < 2.0, reading.remaining_pct)
	check("the display names the pack", BatteryPanel.title_for(reading).ends_with("pack 2/3"), BatteryPanel.title_for(reading))
	var recorder := Recorder.new(half.sim, half.electrical_state, half.mass_properties)
	recorder.start(half.trace_meta())
	check("it flies without a fault", _run(half, 480))
	check("the flight recorder accepts a flight that starts on a used pack", recorder.trace.row_count() == 481
		and recorder.trace.value(480, "remaining_charge_c") == half.electrical_state().remaining_charge_c, recorder.trace.row_count())
	check("flying uses charge", half.battery_charge_fraction() < 0.5)
	var used: float = half.battery_charge_fraction()
	answer.charge = used
	half.reset()
	check("a restart resumes the charge", half.start_error.is_empty() and is_equal_approx(half.battery_charge_fraction(), used))
	answer.charge = 0.25
	half.reset()
	check("the lowest usable pack still counts 4 cells", int(half.electrical_state().esc_detected_cells) == 4)
	var connected: Array[int] = []
	half.battery_pack_connected.connect(func(pack: Dictionary) -> void: connected.append(int(pack.number)))
	half.reset()
	check("an accepted start connects its pack once", connected == ([2] as Array[int]), connected)
	answer = {ok = true, charge = 1.0, number = 3, count = 3}
	half.battery_pack_source = func() -> Dictionary: return answer
	half.start_choice = "not a start"
	half.reset()
	check("a start refused after the choice connects nothing", connected.size() == 1 and not half.start_error.is_empty()
		and is_equal_approx(half.battery_charge_fraction(), 0.25), [connected, half.start_error])
	half.start_choice = Flight.START_AIRBORNE
	var before: PackedFloat64Array = half.sim.state.duplicate()
	answer = {ok = false, message = "all charging"}
	half.battery_pack_source = func() -> Dictionary: return answer
	half.reset()
	check("no pack refuses the restart", half.start_error == "all charging", half.start_error)
	check("and keeps the present flight", half.sim.state == before and is_equal_approx(half.battery_charge_fraction(), 0.25))
	half.free()


## A Workshop trial detaches the flight and may attach it again, so its pack stays connected until the trial commits.
func _workshop_detach() -> void:
	var box := Box.new("", NOW)
	_begin(box, NOW)
	var flight: Node = Main.new()
	flight.battery_box = box
	flight.set_tentative_detach(true)
	flight._exit_tree()
	flight.set_tentative_detach(false)
	check("a flight that may return keeps its pack", flight.battery_box == box and box.current == 0)
	flight.close_recorders()
	check("the pack comes out once the trial replaces the flight", flight.battery_box == null and box.current == -1)
	flight.free()


func _home_choice() -> void:
	check("the box is off by default", Preferences.DEFAULTS.battery_box == false)
	var home: Control = Home.new()
	home.set_aircraft(TIMBER)
	check("hidden without a box", not home.battery_box_button.visible)
	var box := Box.new("", NOW)
	home.set_battery_box(box, false)
	check("offered, off", home.battery_box_button.visible and home.battery_box_button.text == "Battery box: off (a full pack at every start)")
	check("off never blocks", home.battery_box_blocker().is_empty())
	home.battery_box_button.pressed.emit()
	check("pressing turns it on", home.uses_battery_box() and home.battery_box_button.text == "Battery box: 3 of 3 packs ready", home.battery_box_button.text)
	for pack: Dictionary in box.packs:
		pack.charge = 0.0
	home.set_battery_box(box, true)
	check("empty packs block Fly and show the wait", home.battery_box_blocker().contains("45 min")
		and home.battery_box_button.text == "Battery box: all packs charging, next in 45 min", home.battery_box_button.text)
	TranslationServer.set_locale("de")
	home.set_battery_box(box, true)
	check("the choice is translated", home.battery_box_button.text.begins_with("Akkukoffer: alle Akkus laden"), home.battery_box_button.text)
	TranslationServer.set_locale("en")
	home.set_battery_mode("ideal")
	check("the ideal battery does not use the box", not home.battery_box_button.visible and home.battery_box_blocker().is_empty())
	home.free()
