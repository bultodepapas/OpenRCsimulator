## Exercise the live helicopter session, card, restart and independent rotor archive.
extends SceneTree

const Flight := preload("res://helicopter_main.gd")
const M := preload("res://physics/math3d.gd")
const Archive := preload("res://economy/rotor_incident.gd")
const Report := preload("res://ui/accident_report.gd")
var _path := "user://heli-accident-test-%d.json" % Time.get_ticks_usec()
var _checks := 0
var _failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	TranslationServer.set_locale("en")
	root.size = Vector2i(1920, 1080)
	_flight(false, true)
	_flight(true, true)
	DirAccess.remove_absolute(_path)
	_flight(true, false)
	_inspection()
	print("Helicopter accident report: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _flight(effects: bool, reports: bool) -> void:
	var flight := Flight.new()
	flight.accident_archive_path = _path
	flight.set_user_args(PackedStringArray(["--start=airborne", "--soundscape=off", "--physics-backend=gdscript_reference",
		"--crash-effects=" + ("on" if effects else "off"), "--accident-report=" + ("on" if reports else "off")]))
	root.add_child(flight)
	var session: Node = flight.session
	if session == null or not session.is_flyable():
		_check("flight starts: " + flight.startup_error, false)
		flight.free()
		return
	var card := flight._accident_report
	_check("effects and report admission are independent", (flight._crash_presentation != null) == effects and (card != null) == reports)
	if reports and effects:
		_check("new session reopens the previous helicopter report only on request", card != null and card._archived
			and not flight.accident_menu_active() and flight.controller_action("reopen") and flight.accident_menu_active())
		flight.controller_action("back")
	# A tilted, turning main rotor contacts the ground with the skids clear.
	var ground: float = session.environment.ground(session.sim.state[0], session.sim.state[1])[0]
	session.sim.state[2] = -ground - 0.19
	var tilted := M.q_from_euler(0.0, 0.0, 0.65)
	for i in 4:
		session.sim.state[6 + i] = tilted[i]
	session.sim.set_paused(false)
	session.sim.step()
	_check("production session accepts a terminal main rotor strike", session.crash.get("component") == "main_rotor" and session.sim.paused)
	var accepted: Dictionary = session.crash.duplicate(true)
	flight._process(0.01)
	if card != null:
		_check("card leaves the accepted impact unchanged during the reveal delay", session.crash == accepted and not flight.accident_menu_active())
		session.hold("test")
		flight._process(0.01)
		card._process(1.0)
		_check("a modal hold suspends the pending card", not card._content_visible)
		session.release("test")
		flight._process(0.01)
		card._process(1.0)
		card._process(1.0)
		_check("a blade pair is a partial estimate with no unverified planning actions", flight.accident_menu_active()
			and card._status_label.text == "KNOWN SUBTOTAL · INCOMPLETE" and flight.controller_action("details")
			and not card._cost_actions.visible and _details(card).contains("Main rotor blade pair") and _details(card).contains("rpm"))
		_check("inspection returns the controls to the pilot", flight.controller_action("inspect") and not flight.accident_menu_active())
		session.hold("test")
		flight._process(0.01)
		session.release("test")
		flight._process(0.01)
		_check("leaving pause preserves camera control during inspection", card._surface.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		_check("restart goes through the flight owner", flight.controller_action("reopen") and flight.controller_action("restart")
			and session.is_flyable() and not flight.accident_menu_active())
		_check("restart retains the isolated archive", card._archived and not Archive.load_last(_path).is_empty())
	flight.free()
	if not reports:
		_check("disabled reports leave no file", not FileAccess.file_exists(_path))


func _inspection() -> void:
	var card := Report.new()
	root.add_child(card)
	card.show_assessment({ok = true, complete = false, identity = {aircraft_id = "xcell-60-research"},
		valuation_kind = "preview_game_parts_estimate", outcome = "inspection", known_subtotal_minor = 0,
		lines = [{id = "landing_skids", action = "inspection", amount_minor = null, baseline_unit_minor = 2400,
			source_url = "https://parts.example/struts", source = {second_url = "https://parts.example/skids"},
			availability = "in_stock"}]})
	card.controller_action("details")
	var details := _details(card)
	_check("an inspection-only reference is excluded from the subtotal", card._amount_label.text == "Inspection pending"
		and details.contains("Landing skids") and details.contains("Reference only if replaced · US$24.00")
		and details.contains("No confirmed charges yet.") and not details.contains("US$0.00"))
	_check("skid set shows both sources and readable snapshot availability", details.contains("https://parts.example/struts")
		and details.contains("https://parts.example/skids") and details.contains("Availability when observed: Available"))
	card.free()


func _details(card: Report) -> String:
	var rows := PackedStringArray()
	for item in card._details_content.find_children("*", "Label", true, false):
		rows.append(item.text)
	for item in card._details_content.find_children("*", "RichTextLabel", true, false):
		rows.append(item.text)
	return " ".join(rows)
