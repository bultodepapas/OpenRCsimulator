## CR-40. Accepted X-Cell contacts, part scopes and the shared archive.
extends SceneTree

const Rotor := preload("res://economy/rotor_incident.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Detector := preload("res://physics/rotorcraft/impact_detector.gd")
const ReportArchive := preload("res://economy/report_archive.gd")
const ID := "xcell-60-research"
var _checks := 0
var _failed := 0


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		print("FAIL ", label)


func _initialize() -> void:
	var sha := FileAccess.get_sha256(Catalog.entry(ID).data)
	var strike := {tick = 300, component = "main_rotor", normal_speed_mps = 0.4, tangent_speed_mps = 132.0,
		main_omega_rad_s = -170.0, tail_omega_rad_s = 760.0, conservative_envelope = true}
	var original := strike.duplicate(true)
	var report := Rotor.assess(ID, sha, strike)
	_check("release and cost identities are separate", not report.is_empty() and strike == original)
	if report.is_empty():
		quit(1)
		return
	_check("turning main strike prices one matched pair", report.lines.size() == 1 and report.lines[0].quantity == 1
		and report.lines[0].id == "main_rotor_blade_pair" and report.known_subtotal_minor == 11000)
	_check("a proxy cannot certify a whole-aircraft loss", report.total_minor == null and not report.complete
		and not report.whole_build_complete and report.lines[0].price_basis == "game_allowance")
	_check("frozen contact keeps shaft speed and envelope qualification", report.evidence[0].conservative_envelope
		and is_equal_approx(report.contact_summary.main_rotor.peaks.rpm, 170.0 * 60.0 / TAU))
	var visual := strike.duplicate()
	visual.merge({severity = {"class": 4}, fire = true, released = ["tail_boom", "tail_rotor"]})
	_check("visuals cannot add charges", Rotor.assess(ID, sha, visual) == report)
	_check("an unmatched physical installation cannot use this price", Rotor.assess(ID, "other", strike).is_empty())
	_check("a visual donor cannot borrow X-Cell prices", Rotor.assess("hx-700", sha, strike).is_empty())
	for component in ["unknown", "skid_0", "skid_5", "landing_skids"]:
		visual.component = component
		_check("unsupported probe " + component, Rotor.assess(ID, sha, visual).is_empty())
	for key: String in ["tick", "component", "normal_speed_mps", "tangent_speed_mps", "main_omega_rad_s"]:
		var bad := strike.duplicate()
		bad.erase(key)
		_check("reject missing " + key, Rotor.assess(ID, sha, bad).is_empty())
		bad[key] = NAN
		_check("reject malformed " + key, Rotor.assess(ID, sha, bad).is_empty())
	strike.main_omega_rad_s = 0.0
	var stopped := Rotor.assess(ID, sha, strike)
	_check("turning tail cannot condemn stopped main blades", stopped.lines[0].amount_minor == null
		and stopped.lines[0].baseline_unit_minor == 11000 and stopped.total_minor == null)
	strike.component = "tail_rotor"
	strike.tail_omega_rad_s = Detector.FULL_DISC_SPEED_RAD_S
	var tail := Rotor.assess(ID, sha, strike)
	_check("tail has its own pair at the detector boundary", tail.known_subtotal_minor == 3248
		and tail.lines[0].id == "tail_rotor_blade_pair" and tail.lines[0].source.sku == "MS-R7-105-FC")
	strike.tail_omega_rad_s -= 0.01
	_check("slow tail requires inspection", Rotor.assess(ID, sha, strike).lines[0].amount_minor == null)
	for probe: String in ["skid_1", "skid_2", "skid_3", "skid_4", "tail_boom", "tail_fin", "fuselage"]:
		strike.component = probe
		var card := Rotor.assess(ID, sha, strike)
		var row: Dictionary = card.lines[0]
		_check(probe + " is inspection only", card.known_subtotal_minor == 0 and row.amount_minor == null
			and card.total_minor == null and row.action == "inspection" and ReportArchive.encode(card).ok)
		if probe.begins_with("skid"):
			_check(probe + " inspects one assembly with two packs", row.id == "landing_skids"
				and row.baseline_unit_minor == row.source.observed_minor + row.source.second_observed_minor)
		elif probe == "fuselage":
			_check("no frame priced by canopy proxy", row.id == "canopy" and row.availability == "out_of_stock")
		elif probe == "tail_fin":
			_check("fin cannot inherit boom price", row.baseline_unit_minor == null)
	var path := "user://rotor-incident-test-%d.json" % Time.get_ticks_usec()
	_check("publish through shared archive", Rotor.store(report, path) == OK)
	var saved := Rotor.load_last(path)
	_check("report reopens without repricing", saved.get("catalog_hash") == report.catalog_hash
		and saved.get("known_subtotal_minor") == 11000 and saved.lines[0].source.url == report.lines[0].source.url)
	_check("fixed-wing archive has its own owner", Rotor.store(tail, Rotor.Incident.ARCHIVE_PATH) != OK)
	var broken := report.duplicate(true)
	broken.known_subtotal_minor += 1
	_check("invalid amount cannot replace saved report", Rotor.store(broken, path) != OK and Rotor.load_last(path) == saved)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{")
	file.close()
	_check("partial file is unavailable", Rotor.load_last(path).is_empty())
	DirAccess.remove_absolute(path)
	print("Rotor incident: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)
