# Optimization review row 6 (PERF-06, F48): lamps the lighting rig hides skip their per-frame uniform work. A lamp
# revealed by set_mode must match a rig that never hid it; gear-gated lamps keep updating while their gate is shut.
# Run: godot --headless --path . --script res://tests/test_lighting_hidden_lamps.gd
extends SceneTree

const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const AircraftLights := preload("res://render/world/aircraft_lights.gd")

const STRIPS := ["strip_left", "strip_right", "strip_top_left", "strip_top_right", "strip_belly"]
const KEYS := [&"local_clock", &"local_exposure", &"light_color", &"flash", &"radiance", &"effect_gain",
	&"pattern_phase", &"pattern_settings", &"pattern_extras", &"palette"]

## Refuses writes for one zone, standing in for an exhausted write budget.
class StarvedRig extends "res://render/lighting/aircraft_lighting_rig_3d.gd":
	var starved_zone := ""

	func _set_param(material: ShaderMaterial, binding: Dictionary, key: StringName, value: Variant, write_limit := MAX_FRAME_PARAMETER_WRITES) -> bool:
		if not starved_zone.is_empty() and str(binding.get("zone_id", "")) == starved_zone:
			return false
		return super(material, binding, key, value, write_limit)


var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_run.call_deferred()


## `rich` adds two sequence cues and a throttle reaction to every zone; `disabled_zone` turns one zone off.
func _make(stage: Node3D, script: Script = Rig, rich := false, disabled_zone := "") -> Node:
	var aircraft := Node3D.new()
	aircraft.set_meta("light_anchors", {
		"landing": {"position": Vector3(-0.08, -0.02, -0.2)}, "landing_right": {"position": Vector3(0.08, -0.02, -0.2)},
		"strobe_dorsal": {"position": Vector3(0, 0.07, 0)}, "strobe_ventral": {"position": Vector3(0, -0.07, 0)}})
	stage.add_child(aircraft)
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	aircraft.add_child(body)
	var kit := AircraftLights.attach(aircraft)
	var bindings: Dictionary = kit.get_meta("light_bindings", {})
	var orientation: Array = bindings.get("orientation", [])
	for name: String in STRIPS:
		if kit.get_node_or_null(name) == null:
			var line := PackedVector3Array([Vector3.ZERO, Vector3(0.2, 0.01, 0.1), Vector3(0.4, 0, 0)])
			var strip: MeshInstance3D = AircraftLights.strip(name, line)
			kit.add_child(strip)
			orientation.append(strip)
	bindings["orientation"] = orientation
	AircraftLights.bind_groups(kit, bindings, ["navigation", "strobe", "landing", "orientation"])
	var profile: Dictionary = Profile.preset("custom")
	var chase := {"id": "chase", "palette": ["#FF2010", "#20FF40", "#2040FF"], "period_ticks": 96, "phase_turns": 0.0,
		"floor": 0.2, "duty": 0.5, "reverse": false, "segments": 4}
	var zone_ids: Array = []
	var sequence := {"id": "sequence", "palette": ["#FFFFFF"], "period_ticks": 240, "phase_turns": 0.0, "floor": 1.0,
		"duty": 0.5, "reverse": false, "segments": 1}
	var zone_index := 0
	for zone: Dictionary in profile.get("zones", []):
		zone["enabled"] = str(zone.get("id", "")) != disabled_zone
		zone["brightness"] = 1.0
		zone["pattern"] = chase.duplicate(true)
		if rich:
			zone["reactive"] = {"source": "throttle", "gain": 0.5}
			if zone_index % 2 == 0 or zone.id == "landing_lamp": # alternate zones follow the sequence cues; the others keep the chase
				zone["pattern"] = sequence.duplicate(true)
				zone_ids.append(str(zone.get("id", "")))
		zone_index += 1
	if rich:
		var steady := {"id": "steady", "palette": ["#FF241C"], "period_ticks": 240, "phase_turns": 0.0, "floor": 1.0,
			"duty": 0.5, "reverse": false, "segments": 1}
		var wave := {"id": "wave", "palette": ["#224EFF", "#FFFFFF"], "period_ticks": 120, "phase_turns": 0.25, "floor": 0.3,
			"duty": 0.5, "reverse": true, "segments": 2}
		profile["sequence"] = [
			{"id": "cue_a", "duration_ticks": 150, "pattern": steady, "zone_ids": zone_ids, "effect_anchor_ids": []},
			{"id": "cue_b", "duration_ticks": 90, "pattern": wave, "zone_ids": zone_ids, "effect_anchor_ids": []},
		]
	var rig: Node = script.new()
	stage.add_child(rig)
	var configured: Dictionary = rig.configure(aircraft, profile)
	_check("fixture rig configures", bool(configured.get("ok", false)), str(configured))
	return rig


func _material_bindings(rig: Node) -> Array:
	return rig._materials.filter(func(binding: Dictionary) -> bool: return binding.get("material") is ShaderMaterial)


func _uniforms(binding: Dictionary) -> Array:
	var values: Array = []
	for key: StringName in KEYS:
		values.append((binding.material as ShaderMaterial).get_shader_parameter(key))
	return values


## Shader values of every lamp and strip, in binding order.
func _state(rig: Node) -> Array:
	var rows: Array = []
	for binding: Dictionary in _material_bindings(rig):
		rows.append([str(binding.get("zone_id")), (binding.node as Node3D).visible, _uniforms(binding)])
	return rows


func _advance(rig: Node, start_s: float, frames: int, exposure: float) -> float:
	var seconds := start_s
	for frame in frames:
		seconds = start_s + float(frame) / 60.0
		rig.advance(seconds, {"exposure": exposure + 0.01 * float(frame), "throttle": 0.2 + 0.013 * float(frame)})
	return seconds


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	await process_frame
	_test_hidden_lamps_skip_writes(stage)
	_test_reveal_matches_a_rig_that_never_hid(stage, "nav")
	_test_reveal_matches_a_rig_that_never_hid(stage, "off")
	_test_reactive_sequence_reveal(stage, "nav")
	_test_reactive_sequence_reveal(stage, "off")
	_test_zone_disabled_lamp_keeps_updating(stage)
	_test_reveal_after_reset_waits_for_advance(stage)
	_test_gear_gated_lamp_keeps_updating(stage)
	_test_incomplete_reveal_stays_hidden(stage)
	print("Lighting hidden lamps: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_hidden_lamps_skip_writes(stage: Node3D) -> void:
	var rig := _make(stage)
	rig.set_mode("nav")
	_advance(rig, 2.0, 10, 1.5)
	var hidden: Array = _material_bindings(rig).filter(func(binding: Dictionary) -> bool: return not (binding.node as Node3D).visible)
	var shown: Array = _material_bindings(rig).filter(func(binding: Dictionary) -> bool: return (binding.node as Node3D).visible)
	var before: Array = hidden.map(_uniforms)
	var last := _advance(rig, 3.0, 30, 2.5)
	_check("NAV hides lamps and keeps others shown", hidden.size() > 0 and shown.size() > 0,
		"hidden=%d shown=%d" % [hidden.size(), shown.size()])
	_check("hidden lamps receive no uniform writes", hidden.map(_uniforms) == before)
	_check("hidden lamps are marked stale", hidden.all(func(binding: Dictionary) -> bool: return bool(binding.get("stale", false))))
	_check("shown lamps keep the latest exposure", shown.all(func(binding: Dictionary) -> bool:
		return is_equal_approx(float((binding.material as ShaderMaterial).get_shader_parameter(&"local_exposure")), 2.5 + 0.29)))
	rig.set_mode("off")
	_advance(rig, last + 0.5, 5, 3.0)
	_check("OFF writes no per-frame lamp uniforms", int(rig.budget_info().frame_parameter_writes) == 0,
		str(rig.budget_info().frame_parameter_writes))


func _test_reveal_matches_a_rig_that_never_hid(stage: Node3D, hidden_mode: String) -> void:
	var revealed := _make(stage)
	var reference := _make(stage)
	revealed.set_mode(hidden_mode)
	reference.set_mode("all")
	_advance(revealed, 5.0, 60, 2.0)
	_advance(reference, 5.0, 60, 2.0)
	revealed.set_mode("all") # no advance between the reveal and the next draw
	_check("a lamp revealed from %s matches a rig that never hid it" % hidden_mode,
		_state(revealed) == _state(reference))
	_check("the %s reveal leaves no stale lamp" % hidden_mode, not _material_bindings(revealed).any(
		func(binding: Dictionary) -> bool: return bool(binding.get("stale", false))))
	var info: Dictionary = revealed.budget_info()
	_check("the %s reveal keeps mode and reveal writes within their budgets" % hidden_mode,
		int(info.mode_parameter_writes) <= int(info.mode_parameter_limit) and int(info.reveal_parameter_writes) > 0
		and int(info.reveal_parameter_writes) <= int(info.reveal_parameter_limit), str(info))


func _test_gear_gated_lamp_keeps_updating(stage: Node3D) -> void:
	var rig := _make(stage)
	rig.set_mode("all")
	_advance(rig, 1.0, 5, 1.0)
	var gated: Dictionary = {}
	for binding: Dictionary in _material_bindings(rig):
		if str(binding.get("kind", "")) == "steady":
			gated = binding
			break
	_check("fixture has a steady lamp to gate", not gated.is_empty())
	if gated.is_empty():
		return
	(gated.node as Node3D).set_meta("gate_open", false)
	var last := _advance(rig, 7.0, 10, 4.0)
	_check("a gate-closed lamp is hidden", not (gated.node as Node3D).visible)
	_check("a gate-closed lamp keeps its clock current", is_equal_approx(
		float((gated.material as ShaderMaterial).get_shader_parameter(&"local_clock")), last))
	_check("a gate-closed lamp is not stale", not bool(gated.get("stale", false)))


func _test_incomplete_reveal_stays_hidden(stage: Node3D) -> void:
	var rig := _make(stage, StarvedRig)
	rig.set_mode("off")
	_advance(rig, 2.0, 20, 1.0)
	var target: Dictionary = _material_bindings(rig).filter(
		func(binding: Dictionary) -> bool: return str(binding.get("kind", "")) == "steady")[0]
	rig.starved_zone = str(target.get("zone_id", ""))
	rig.set_mode("all")
	_check("a lamp whose reveal cannot complete stays hidden and stale",
		not (target.node as Node3D).visible and bool(target.get("stale", false)))
	rig.starved_zone = ""
	var last := _advance(rig, 3.0, 1, 2.0)
	_check("the next advance shows and completes it", (target.node as Node3D).visible and not bool(target.get("stale", false))
		and is_equal_approx(float((target.material as ShaderMaterial).get_shader_parameter(&"local_clock")), last))


func _test_reactive_sequence_reveal(stage: Node3D, hidden_mode: String) -> void:
	var revealed := _make(stage, Rig, true)
	var reference := _make(stage, Rig, true)
	revealed.set_mode(hidden_mode)
	reference.set_mode("all")
	_advance(revealed, 9.25, 90, 3.0)
	_advance(reference, 9.25, 90, 3.0)
	for id in ["landing_light", "landing_light_right"]:
		var beam := revealed.kit.get_node(id) as SpotLight3D
		_check("%s is dark in %s" % [id, hidden_mode], not beam.visible and beam.light_energy == 0.0)
	revealed.set_mode("all")
	for id in ["landing_light", "landing_light_right"]:
		var beam := revealed.kit.get_node(id) as SpotLight3D
		var expected := reference.kit.get_node(id) as SpotLight3D
		_check("%s resumes the live cue and throttle immediately from %s" % [id, hidden_mode],
			beam.visible and beam.light_color == expected.light_color and beam.light_energy == expected.light_energy)
	_check("reactive lamps and strips match uninterrupted playback after %s" % hidden_mode,
		_state(revealed) == _state(reference))
	revealed.set_mode("all", 0.5)
	for suffix in ["", "_right"]:
		var beam := revealed.kit.get_node("landing_light" + suffix) as SpotLight3D
		var lens := revealed.kit.get_node("landing_lamp" + suffix) as MeshInstance3D
		var material := lens.get_active_material(0) as ShaderMaterial
		var expected := reference.kit.get_node("landing_light" + suffix) as SpotLight3D
		_check("changing ALL gain scales the live lens and beam together " + suffix,
			beam.light_color == material.get_shader_parameter("light_color")
			and is_equal_approx(beam.light_energy, expected.light_energy * 0.5)
			and is_equal_approx(beam.light_energy, AircraftLights.LANDING_ENERGY * 0.5 * float(material.get_shader_parameter("effect_gain"))))


func _test_zone_disabled_lamp_keeps_updating(stage: Node3D) -> void:
	var rig := _make(stage, Rig, false, "nav_left")
	rig.set_mode("all")
	var last := _advance(rig, 4.0, 12, 1.0)
	var disabled: Array = _material_bindings(rig).filter(
		func(binding: Dictionary) -> bool: return str(binding.get("zone_id", "")) == "nav_left")
	_check("fixture disables the nav_left zone", not disabled.is_empty()
		and disabled.all(func(binding: Dictionary) -> bool: return not (binding.node as Node3D).visible))
	# A disabled zone can be shown outside this rig (AircraftLights.update_dynamic regates by kit mode).
	_check("a zone-disabled lamp keeps updating and is never stale",
		disabled.all(func(binding: Dictionary) -> bool: return _current(binding, 1.0 + 0.11)))


func _test_reveal_after_reset_waits_for_advance(stage: Node3D) -> void:
	var rig := _make(stage)
	rig.set_mode("nav")
	_advance(rig, 6.0, 20, 1.0)
	var hidden: Array = _material_bindings(rig).filter(func(binding: Dictionary) -> bool: return not (binding.node as Node3D).visible)
	rig.reset()
	rig.set_mode("all")
	_check("after reset a stale lamp is not revealed before an advance", hidden.size() > 0
		and hidden.all(func(binding: Dictionary) -> bool: return _held_back(binding)))
	var last := _advance(rig, 0.5, 1, 2.0)
	_check("the next advance reveals and completes it",
		hidden.all(func(binding: Dictionary) -> bool: return (binding.node as Node3D).visible and _current(binding, 2.0)))




func _current(binding: Dictionary, exposure: float) -> bool:
	return not bool(binding.get("stale", false)) \
		and is_equal_approx(float((binding.material as ShaderMaterial).get_shader_parameter(&"local_exposure")), exposure)


func _held_back(binding: Dictionary) -> bool:
	return not (binding.node as Node3D).visible and bool(binding.get("stale", false))

