extends SceneTree
## Repair bills of cars, tracked vehicles and boats: prices, the card, repairs, replays and the off switch.
const HealthIncident := preload("res://economy/health_incident.gd")
const Reports := preload("res://economy/report_archive.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const Bill := preload("res://ui/vehicle_bill.gd")
const Boat := preload("res://vehicles/boat/boat_scene.gd")
const Ground := preload("res://vehicles/ground/ground_scene.gd")
const Impact := Boat.Impact

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_prices()
	await _boat()
	_ground()
	print("vehicle bills: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, ": ", str(detail))


func _prices() -> void:
	for row: Dictionary in Roster.ACTIVITIES:
		if row.family not in [Roster.GROUND, Roster.BOAT]:
			continue
		var id: String = row.id
		var width: int = HealthIncident.channels(id).size()
		check(id + " has priced parts", not HealthIncident.parts(id).is_empty())
		var damage := PackedFloat64Array()
		damage.resize(width)
		check(id + " intact is free", HealthIncident.report(id, row.name, damage, 1, 1).is_empty())
		damage.fill(0.03)
		check(id + " light scuffs are free", HealthIncident.report(id, row.name, damage, 1, 1).is_empty())
		var last := 0
		for level: float in [0.2, 0.4, 0.75, 1.0]:
			damage.fill(level)
			var report := HealthIncident.report(id, row.name, damage, 1, 1)
			var total: int = report.get("total_minor", 0)
			check("%s costs more at %s damage" % [id, level], total > last, [last, total])
			check("%s report at %s is valid" % [id, level], Reports.validate_report(report, true).ok, Reports.validate_report(report, true))
			last = total
		print("%s destroyed: %d cents" % [id, last])
		for channel: int in width:
			damage.fill(0.0)
			damage[channel] = 1.0
			check("%s %s damage has a price" % [id, HealthIncident.channels(id)[channel]],
				not HealthIncident.report(id, row.name, damage, 1, 1).is_empty())
		damage[0] = NAN
		check(id + " refuses invalid damage", HealthIncident.report(id, row.name, damage, 1, 1).is_empty())
	var corner := PackedFloat64Array([0, 0, 0, 0, 0, 1, 1, 0.3, 0, 0])
	var made := HealthIncident.report("mt8-bisonte", "Bisonte MT8", corner, 1, 1)
	# Two arms, one arm service, two shocks and two wheels.
	check("two broken corners bill two of each part", made.total_minor == 2 * 700 + 400 + 2 * 1500 + 2 * 2500 and made.lines.size() == 4, made.lines)


func _boat() -> void:
	var scene := Boat.new()
	scene.enable_world = false
	scene.enable_effects = false
	scene.enable_audio = false
	root.add_child(scene)
	var session := scene.session
	check("boat scene starts with an empty bill", scene.startup_error.is_empty() and scene._bill != null and scene._bill.report.is_empty(), scene.startup_error)
	if scene._bill == null:
		scene.free()
		return
	var card: CanvasLayer = scene._bill.card
	session.arm(0.0, 0.0)
	for tick: int in 240 * 60:
		scene._advance(1.0, 0.0)
		if tick % 4 == 0:
			scene._process(1.0 / 60.0)
		if session.ended():
			break
	scene._process(1.0 / 60.0)
	var hit: PackedFloat64Array = session.sim.aux.slice(Impact.HULL, Impact.SCUFF_X)
	var first: Dictionary = scene._bill.report.duplicate(true)
	print("boat ran ashore: damage %s, %s cents" % [hit, first.get("total_minor")])
	check("running ashore ends the run and costs money", session.ended() and first.get("total_minor", 0) > 0, [session.sim.modes[0], hit])
	for frame: int in 4:
		await process_frame # The card measures its wrapped text over the next frames.
	check("the settled card shows above the boat's own panel", card._report_panel.visible and card._settled_report
		and card._report_panel.position.y + card._report_panel.size.y <= root.get_visible_rect().size.y - Boat.INCIDENT_CARD_HEIGHT, [card._report_panel.get_rect(), card._surface.size, root.get_visible_rect()])
	check("replay starts", session.replay_run())
	scene._sync_lake()
	for tick: int in 240 * 60:
		scene._advance(0.0, 0.0)
		if tick % 40 == 0:
			scene._process(1.0 / 60.0)
		if session.ended():
			break
	scene._process(1.0 / 60.0)
	check("a replay changes nothing on the bill", scene._bill.report == first and scene._bill._incident == 1)
	session.launch(false, false)
	scene._process(1.0 / 60.0)
	check("retrieving keeps the same damage and the same bill", scene._bill.report.get("total_minor") == first.total_minor and scene._bill._incident == 1)
	check("retrieving folds the card", not card._report_panel.visible)
	session.launch(false, true)
	scene._process(1.0 / 60.0)
	check("a repair clears the bill and keeps the old one behind a button", scene._bill.report.is_empty() and card._archived
		and card._restore_button.visible and card._report.total_minor == first.total_minor)
	scene.free()
	var quiet := Boat.new()
	quiet.enable_world = false
	quiet.enable_effects = false
	quiet.enable_audio = false
	quiet.accident_reports_enabled = false
	root.add_child(quiet)
	check("the off switch removes the bill from boats", quiet._bill == null)
	quiet.free()


func _ground() -> void:
	for id: String in ["mt8-bisonte", "neve-360"]:
		var scene := Ground.new()
		scene.vehicle_id = id
		scene.use_practice_fixture = true
		scene.enable_audio = false
		scene.enable_vehicle_effects = false
		root.add_child(scene)
		check(id + " scene starts with an empty bill", scene.startup_error.is_empty() and scene._bill != null and scene._bill.report.is_empty(), scene.startup_error)
		if scene._bill == null:
			scene.free()
			continue
		var card: CanvasLayer = scene._bill.card
		check(id + " garage hides the card", card._suspended)
		scene.dashboard.set_menu(false)
		var damaged: PackedFloat64Array = scene.session.damage_snapshot()
		damaged[0] = 0.7
		damaged[5] = 0.8
		scene.session._damage.restore_snapshot(damaged)
		scene._process(1.0 / 60.0)
		var bill: Dictionary = scene._bill.report
		check(id + " damage raises a bill and a notice", bill.get("total_minor", 0) > 0 and card._toast_panel.visible and not card._suspended, bill)
		scene._process(1.0 / 60.0)
		check(id + " the same damage is billed once", scene._bill.report == bill and scene._bill._incident == 1)
		scene._bill.observe(damaged.slice(0, 10), 1, 100.0, 0.0, 0.0)
		scene._bill.observe(damaged.slice(0, 10), 2, 102.1, 0.0, 0.0)
		check(id + " the full card opens after two seconds at rest", card._report_panel.visible and card._settled_report)
		scene._bill.observe(damaged.slice(0, 10), 3, 102.2, 3.0, 0.0)
		check(id + " driving on folds the card", not card._report_panel.visible)
		scene.handle_action("recover")
		scene._process(1.0 / 60.0)
		check(id + " recovery repairs and archives the bill", scene._bill.report.is_empty() and card._archived and card._report.total_minor == bill.total_minor)
		scene.free()
	var quiet := Ground.new()
	quiet.use_practice_fixture = true
	quiet.enable_audio = false
	quiet.enable_vehicle_effects = false
	quiet.accident_reports_enabled = false
	root.add_child(quiet)
	check("the off switch removes the bill from cars", quiet._bill == null)
	quiet.free()
	check("a vehicle without prices gets no bill", Bill.create(root, "rc-blimp-5m", "Blimp") == null)
