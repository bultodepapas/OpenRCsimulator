extends RefCounted
## Read accepted specialized-session receipts only. Visual breakup, skin choice,
## rotor speed and the number of times the menu opens cannot create costs.
const Preview := preload("res://economy/contact_preview.gd")
const PROFILE_PATH := "res://data/economy/specialty-aircraft.json"
const PROFILE_SHA256 := "252e53df96ff28ad9540efa292b4df830a4baddafe3ecc8f21694750664bf1ae"
const QUAD := "openrc-fpv5-x1"
const BLIMP := "rc-blimp-5m"
static var _profile := Preview.load_profile(PROFILE_PATH, PROFILE_SHA256)


static func quad(sha256: String, tick: int, crash: Dictionary, health: PackedFloat64Array) -> Dictionary:
	if tick < 0 or (not crash.is_empty() and (not _valid_contact(crash) or crash.tick != tick)):
		return {}
	if health.size() not in [0, 4]:
		return {}
	var measure := {}
	var broken := 0
	var chipped := 0
	for i in health.size():
		if not is_finite(health[i]) or health[i] < 0.0 or health[i] > 1.0: return {}
		measure["rotor_%d_loss" % i] = 1.0 - health[i]
		if health[i] == 0.0: broken += 1
		elif health[i] < 1.0: chipped += 1
	if broken + chipped == 0 and crash.is_empty(): return {}
	var component := "airframe"
	if broken + chipped > 0 or crash.get("reason") == "Propeller strike": component = "propellers"
	elif crash.get("reason") == "Water contact": component = "water"
	var report := _assess(QUAD, sha256, tick, component, str(crash.get("reason", "Propeller damage")),
		measure, not crash.is_empty(), broken > 0)
	# A terminal body strike or immersion can follow prop damage in the same flight.
	if not report.is_empty() and component == "propellers" and crash.get("reason") in ["Water contact", "Hard impact", "Obstacle strike"]:
		var area := "water" if crash.reason == "Water contact" else "airframe"
		report.lines.append(_inspection(area))
		var follow_up: Dictionary = report.contact_summary.propellers.duplicate(true)
		follow_up.recommendation = "inspect"
		follow_up.peaks = {}
		report.contact_summary[area] = follow_up
	return report


static func airship(sha256: String, crash: Dictionary) -> Dictionary:
	if not _valid_contact(crash): return {}
	var reason: String = crash.reason
	var component := "airframe"
	if reason.begins_with("Hard envelope impact ("): component = "envelope"
	elif reason == "Propeller strike": component = "propellers"
	elif reason == "Water contact": component = "water"
	return _assess(BLIMP, sha256, crash.tick, component, reason)


static func glider(aircraft: Dictionary, crash: Dictionary) -> Dictionary:
	var impact: RefCounted = crash.get("impact")
	if impact == null or impact.tick < 0: return {}
	var id: String = aircraft.model.id
	if id not in ["glider_trainer", "minuet_e"]: return {}
	var labels: PackedStringArray = aircraft.model.get("crash_hull_components", PackedStringArray())
	var component := "airframe"
	if impact.trigger == "gear_limit": component = "gear"
	elif impact.trigger == "water": component = "water"
	elif impact.point_index >= 0 and impact.point_index < labels.size(): component = labels[impact.point_index]
	return _assess(id, aircraft.get("input_identity", {}).get("sha256", ""), impact.tick, component, impact.trigger)


static func _valid_contact(crash: Dictionary) -> bool:
	return crash.get("tick") is int and crash.tick >= 0 and crash.get("reason") is String \
		and not crash.reason.is_empty() and crash.reason.length() <= 512


static func _inspection(component: String) -> Dictionary:
	return {id = component, quantity = 1, action = "inspection", amount_minor = null, baseline_unit_minor = null}


static func _assess(id: String, sha256: String, tick: int, component: String, reason: String,
		measure := {}, terminal := true, replace_props := false) -> Dictionary:
	if _profile.is_empty() or sha256 != _profile.models[id].source_sha256: return {}
	var line := _inspection(component)
	var assumptions := ["Contact identifies an inspection area. Damage extent and labor are unknown."]
	if replace_props:
		var pack: Dictionary = _profile.fpv_prop_set
		line = {id = "fpv_prop_set", quantity = 1, action = "replacement", price_basis = "game_allowance",
			amount_minor = int(pack.unit_minor), baseline_unit_minor = int(pack.unit_minor),
			source = pack.source.duplicate(), source_url = pack.source.url, observed_on = _profile.observed_on}
		assumptions.append(pack.source.scope)
	var evidence := {format = "openrc-flight-contact v1", event_id = "%s-%d" % [component, tick],
		source = id, tick = tick, component = component, measure = measure, reason = reason}
	return Preview.build(id, _profile.models[id].name, sha256, _profile, PROFILE_SHA256,
		component, line, evidence, reason, assumptions, terminal)


## Keep recovery controls in the vehicle's own menu. Never show a partial sum as a total.
static func summary(report: Dictionary) -> String:
	if report.is_empty(): return ""
	var labels := PackedStringArray()
	for line: Dictionary in report.lines:
		labels.append(_describe(line, report.currency))
	return "\n".join(labels)


static func _describe(line: Dictionary, currency: String) -> String:
	var pending := TranslationServer.translate("Inspection pending")
	if line.action == "replacement":
		var amount := "%s %.2f" % [currency, line.amount_minor / 100.0]
		return TranslationServer.translate("Prop set ≈ %s") % amount + " · " + pending
	var label: String
	match line.id:
		"water": return TranslationServer.translate("Water exposure requires inspection of electronics and powertrain.")
		"left_wing_tip": label = TranslationServer.translate("Left wingtip")
		"right_wing_tip": label = TranslationServer.translate("Right wingtip")
		"left_stab_tip", "right_stab_tip", "fin_top", "tail_end": label = TranslationServer.translate("Tail")
		"nose", "canopy", "belly": label = TranslationServer.translate("Fuselage")
		"gear": label = TranslationServer.translate("Landing gear")
		"propellers": label = TranslationServer.translate("Propeller assembly")
		"envelope": label = TranslationServer.translate("Envelope and seams")
		_: return TranslationServer.translate("Inspect the affected parts to determine repair costs.")
	return label + " · " + pending
