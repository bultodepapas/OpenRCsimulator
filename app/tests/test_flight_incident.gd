## Partial estimates in specialty flight menus use accepted evidence and stock identities.
extends SceneTree

const Incident := preload("res://economy/flight_incident.gd")
const Archive := preload("res://economy/report_archive.gd")
var failures := 0
var checks := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _verify(report: Dictionary, part: String, known: int, terminal := true, line_count := 1) -> void:
	var encoded := Archive.encode(report)
	_check(encoded.ok, "v2 " + part + " " + str(encoded.errors))
	if not encoded.ok: return
	var restored: Dictionary = Archive.decode(encoded.text).report
	_check(restored.terminal == terminal and restored.lines.size() == line_count and restored.lines[0].id == part
		and restored.lines[0].quantity == 1, "one package or inspection " + part)
	_check(not restored.complete and restored.total_minor == null and restored.known_subtotal_minor == known
		and not restored.costing_available, "partial estimate " + part)
	_check(not Incident.summary(restored).is_empty() and Incident.summary(restored).contains("USD") == (known > 0),
		"only known estimates show a price " + part)


func _initialize() -> void:
	var quad := FileAccess.get_sha256("res://data/multirotors/openrc-fpv5-x1.json")
	var blimp := FileAccess.get_sha256("res://data/airships/rc-blimp-5m.json")
	var impact := {reason = "Obstacle strike", tick = 75}
	var intact := PackedFloat64Array([1, 1, 1, 1])
	_check(Incident.quad(quad, 1, {}, intact).is_empty(), "clean pause or reset")
	_verify(Incident.quad(quad, 75, impact, intact), "airframe", 0)
	_verify(Incident.quad(quad, 75, {reason = "Propeller strike", tick = 75}, PackedFloat64Array()), "propellers", 0)
	_verify(Incident.quad(quad, 75, {}, PackedFloat64Array([1, 0.3, 1, 1])), "propellers", 0, false)
	for count in range(1, 5):
		var damaged := intact.duplicate()
		for rotor in count: damaged[rotor] = 0.0
		var report := Incident.quad(quad, 75, impact, damaged)
		_verify(report, "fpv_prop_set", 400, true, 2)
		_check(report.lines[1].id == "airframe" and report.lines[1].amount_minor == null, "frame inspection excluded from prop subtotal")
		_check(report == Incident.quad(quad, 75, impact, damaged), "repeat menu is idempotent")
		_verify(Incident.quad(quad, 75, {}, damaged), "fpv_prop_set", 400, false)
	for remaining: float in [0.0, 0.3]:
		var wet := Incident.quad(quad, 75, {reason = "Water contact", tick = 75}, PackedFloat64Array([remaining, 1, 1, 1]))
		_check(Archive.encode(wet).ok and wet.lines.size() == 2 and wet.lines[1].id == "water"
			and wet.contact_summary.water.recommendation == "inspect" and Incident.summary(wet).contains("\n")
			and wet.known_subtotal_minor == (400 if remaining == 0.0 else 0), "water inspection survives prop damage")
	_check(Incident.quad(quad, 76, impact, intact).is_empty(), "different tick cannot inherit crash")
	_check(Incident.quad(blimp, 75, impact, intact).is_empty(), "foreign quad price identity")
	for invalid in [PackedFloat64Array([0]), PackedFloat64Array([1,1,NAN,0]), PackedFloat64Array([0,1,2,0])]:
		_check(Incident.quad(quad, 75, impact, invalid).is_empty(), "reject malformed rotor health")
	var causes := {"Hard envelope impact (6.1 m/s)": "envelope", "Propeller strike": "propellers",
		"Water contact": "water", "Obstacle strike: tree": "airframe"}
	for reason: String in causes:
		_verify(Incident.airship(blimp, {reason = reason, tick = 24}), causes[reason], 0)
	_check(Incident.airship(quad, impact).is_empty() and Incident.airship(blimp, {}).is_empty(), "no foreign or empty estimate")
	print("Flight incident: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
