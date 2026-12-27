extends RefCounted
## CR-40. Project a single accepted rotorcraft terminal contact into the
## shared accident card. No wreck state, detached parts or frame timers.
const Incident := preload("res://economy/incident.gd")
const Detector := preload("res://physics/rotorcraft/impact_detector.gd")
const DEFAULT_ARCHIVE := "user://last_rotor_accident.json"
const PROFILE_PATH := "res://data/economy/xcell-research.json"
const PROFILE_SHA256 := "d0a5ad1452491902724506d2ddf6877adc192f45d8fb258cfeb822264b6aa700"
const SHAFT := {"main_rotor": "main_omega_rad_s", "tail_rotor": "tail_omega_rad_s"}
const ROTOR_ASSUMPTIONS := [
	"Blade prices are game estimates for a pair. Fit, hidden damage and labor are unverified.",
	"Inspect the rotor head, shafts, drive and controls.",
]

const Preview := preload("res://economy/contact_preview.gd")
static var _profile := Preview.load_profile(PROFILE_PATH, PROFILE_SHA256)


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func assess(aircraft_id: String, sha256: String, crash: Dictionary) -> Dictionary:
	if _profile.is_empty() or aircraft_id != _profile.aircraft_id or sha256 != _profile.source_sha256:
		return {}
	if not crash.get("tick") is int or crash.tick < 0 or not crash.get("component") is String:
		return {}
	var probe: String = crash.component
	var component := "landing_skids" if probe in ["skid_1", "skid_2", "skid_3", "skid_4"] else probe
	if not _profile.parts.has(component) or probe == "landing_skids":
		return {}
	var closing: Variant = crash.get("normal_speed_mps")
	var sliding: Variant = crash.get("tangent_speed_mps")
	if not _number(closing) or closing < 0.0 or not _number(sliding) or sliding < 0.0:
		return {}
	var peaks := {normal_speed_mps = closing, slide_speed_mps = sliding}
	var replace := false
	if SHAFT.has(component):
		var speed: Variant = crash.get(SHAFT[component])
		if not _number(speed):
			return {}
		var rpm := absf(float(speed)) * 60.0 / TAU
		if not is_finite(rpm) or rpm > 1.0e7:
			return {}
		peaks.rpm = rpm
		# A game allowance for a matched pair on a turning disc strike.
		# The threshold is the detector's disc regime, not a failure speed.
		replace = absf(float(speed)) >= Detector.FULL_DISC_SPEED_RAD_S
	var part: Dictionary = _profile.parts[component]
	var line := {id = part.id, quantity = 1, action = "replacement" if replace else "inspection",
		amount_minor = null, baseline_unit_minor = null}
	if part.unit_minor != null:
		line.baseline_unit_minor = int(part.unit_minor)
		if replace:
			line.amount_minor = line.baseline_unit_minor
		line.price_basis = "game_allowance"
		line.source = part.source.duplicate(true)
		line.source_url = part.source.url
		line.observed_on = _profile.observed_on
		line.availability = part.availability
	var event_id := "rotor-%d-%s" % [crash.tick, probe]
	var evidence := {format = "openrc-rotor-contact v1", event_id = event_id, tick = crash.tick,
		component = probe, measure = peaks.duplicate(), source = "rotorcraft",
		estimated_proxy = crash.get("estimated_proxy") == true,
		conservative_envelope = crash.get("conservative_envelope") == true}
	return Preview.build(aircraft_id, "X-Cell .60", sha256, _profile, PROFILE_SHA256, component, line, evidence,
		"turning rotor disc strike" if replace else "local contact requires inspection",
		ROTOR_ASSUMPTIONS if SHAFT.has(component) else [])


static func _is_rotor_report(report: Dictionary) -> bool:
	var identity: Variant = report.get("identity")
	return identity is Dictionary and identity.get("aircraft_id") == "xcell-60-research" \
		and report.get("valuation_kind") == "preview_game_parts_estimate" and report.get("complete") == false \
		and report.get("terminal") == true and not report.get("archive_legacy_unverified", false)


static func store(report: Dictionary, path := DEFAULT_ARCHIVE) -> Error:
	if not _is_rotor_report(report) or path == Incident.ARCHIVE_PATH:
		return ERR_INVALID_DATA
	return Incident.store_report(report, path)


static func load_last(path := DEFAULT_ARCHIVE) -> Dictionary:
	var reader := Incident.new()
	reader.archive_path = path
	var report := reader.load_archive()
	return report if _is_rotor_report(report) else {}
