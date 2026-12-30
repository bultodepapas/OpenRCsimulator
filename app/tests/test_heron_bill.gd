extends SceneTree
## Repair bills of the Heron 110: prices, floats, water landings through the real activity, restart and the off switch.
const Scene := preload("res://vehicles/floatplane/heron.tscn")
const Activity := preload("res://vehicles/floatplane/heron.gd")
const Session := preload("res://sim/floatplane_session.gd")
const Catalog := preload("res://economy/catalog.gd")
const Routes := preload("res://economy/routes.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const Damage := preload("res://economy/damage_assessment.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")
const ARCHIVE := "user://test_heron_bill.json"
const LANDING_S := 6.0

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, ": ", str(detail))


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_routes()
	for variant: String in ["g30", "n120", "e6s"]:
		_prices("heron-110-" + variant)
		await _water("heron-110-" + variant)
	_clear_archive()
	print("Heron bill: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _clear_archive() -> void:
	if FileAccess.file_exists(ARCHIVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVE))


func _routes() -> void:
	var found := {}
	for file: String in DirAccess.get_files_at("res://data/floatplanes"):
		if file.ends_with(".json"):
			var path := "res://data/floatplanes/" + file
			found[JSON.parse_string(FileAccess.get_file_as_string(path)).id] = path
	check("every floatplane file has a cost route", found == Routes.FLOATPLANES, found)


func _prices(id: String) -> void:
	var loaded := Catalog.load_for(id)
	check(id + " costs load", loaded.get("ok", false), loaded.get("errors"))
	var parts := {}
	for part: Dictionary in loaded.dossier.components:
		parts[part.id] = part
		check(id + " prices " + part.id, part.unit_minor > 0)
	check(id + " has two floats", parts.has("float_left") and parts.has("float_right"))
	for zone: Dictionary in loaded.damage_profile.zones:
		for part: String in zone.response.service_minor_by_component:
			check(id + " service is cheaper than a new " + part, zone.response.service_minor_by_component[part] <= parts[part].unit_minor)


func _open(id: String, enabled := true) -> Activity:
	var scene := Scene.instantiate() as Activity
	scene.enable_world = false
	scene.vehicle_id = id
	scene.accident_reports_enabled = enabled
	scene.accident_archive_path = ARCHIVE
	root.add_child(scene)
	scene.controller_service.select_devices(-1, -1)
	scene.session.input_enabled = false
	scene.session.set_physics_process(false)
	return scene


## Drop the airplane from 25 cm above its floating height, flying level at 12 m/s with the throttle closed.
func _land(scene: Activity, sink: float, bank_deg := 0.0, nose_deg := 0.0) -> void:
	var session := scene.session
	var pose := session._water_pose
	var attitude := M.q_from_euler(PI * 0.5, deg_to_rad(nose_deg), deg_to_rad(bank_deg))
	var height := 0.25 + absf(sin(deg_to_rad(bank_deg))) * session.floats.half_track + absf(sin(deg_to_rad(nose_deg))) * 1.3
	session.sim.reset(RB.make_state(M.v3(pose[0], pose[1], pose[2] - height),
		M.q_rotate(M.q_conj(attitude), M.v3(0, 12, sink)), attitude, M.v3(0, 0, 0)))
	session.sim.inputs[3] = 0.0
	session.sim.set_paused(false)
	for tick: int in int(LANDING_S / session.sim.dt()):
		session._physics_process(session.sim.dt())
		if not session.crash.is_empty():
			break
		session.sim.step()
	if scene._bill != null:
		scene._bill.incident.evaluate_pending()


func _bill_text(scene: Activity) -> Dictionary:
	var out := {}
	for line: Dictionary in scene._bill.incident.report.get("lines", []):
		if line.get("action") != "game_labor":
			out[str(line.get("component_id", line.get("id")))] = line.get("amount_minor")
	return out


func _water(id: String) -> void:
	_clear_archive()
	var scene := _open(id)
	check(id + " activity starts", scene.startup_error.is_empty() and scene._bill != null, scene.startup_error)
	check(id + " floats are mapped", scene._bill.incident._profile_error.is_empty()
		and Damage.validate(scene._bill.incident._damage_profile, scene._bill.incident.dossier, str(scene.session.aircraft.input_identity.sha256)).ok)
	for sink: float in [0.3, 1.0, 2.0]:
		scene._restart()
		_land(scene, sink)
		check("%s water landing at %.1f m/s is free" % [id, sink], scene.session.crash.is_empty() and not scene._bill.incident.has_damage(), _bill_text(scene))
	scene._restart()
	_land(scene, 5.0)
	var hard := _bill_text(scene)
	print(id, " hard landing ", hard, " total ", scene._bill.incident.report.get("known_subtotal_minor"), " unresolved ", scene._bill.incident.report.get("unresolved"))
	check(id + " hard float landing costs one float", not scene.session.crash.is_empty() and hard.size() == 1 and hard.values()[0] == 10000 and hard.keys()[0] in ["float_left", "float_right"], hard)
	check(id + " hard float landing is not water exposure", not scene._bill.incident.report.confirmed_facts.has("water_exposure"))
	for i in 90:
		await process_frame
	var card: Node = scene._bill.card
	check(id + " card is open", card._terminal and card._surface.visible, card._report.keys())
	check(id + " card leaves the key line free", card._report_panel.get_global_rect().end.y <= 1000.0, card._report_panel.get_global_rect())
	check(id + " leaving is named", card._options_button.text == "Return to Home")
	var lines_before: int = scene._bill.incident.report.lines.size()
	scene._process(0.016)
	check(id + " bill is charged once", scene._bill.incident.report.lines.size() == lines_before)
	card.restart_requested.emit()
	check(id + " restart clears the ledger", scene.session.crash.is_empty() and not scene._bill.incident.has_damage() and scene._bill.incident.report.is_empty())
	check(id + " last bill stays readable", card._archived)
	_land(scene, 5.0, 12.0)
	var right := _bill_text(scene)
	scene._restart()
	_land(scene, 5.0, -12.0)
	var left := _bill_text(scene)
	print(id, " banked ", right, left)
	check(id + " a banked landing bills the low float", right.keys() == ["float_right"] and left.keys() == ["float_left"], [right, left])
	scene._restart()
	_land(scene, 5.0, 0.0, -35.0)
	print(id, " nose first ", _bill_text(scene), scene._bill.incident.report.get("unresolved"))
	check(id + " a nose dive is reported", scene._bill.incident.has_damage())
	scene.free()
	var off := _open(id, false)
	check(id + " switch off", off._bill == null and not off.session.cost_observations_enabled)
	off._restart()
	off.free()
