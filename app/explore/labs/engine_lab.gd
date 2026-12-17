## XPL-06 / XPL-07: the GP123 engine lab in Explore This Model (lab hook: explorer_screen.gd header).
## Teaches the two-stroke cycle, the CDI ignition, combustion, exhaust, fuel feed and the WJ-71 carburettor on the
## measured engine: the crank angle comes from the explorer's crank mechanism (turned the way the file's own action
## turns it), and every 3D effect and diagram is a pure function of that angle and the controls, so pausing, stepping,
## scrubbing and captures repeat. Geometry and timing are measured from the engine file
## (research/exploration/engine/engine_lab.py); pressures, flows, mixture, engine speed and CDI delay are an
## illustrative bench (engine_lab_model.gd); docs/research/exploration/engine-lab.md classifies each effect.
## Presentation and orchestration over measured data: GDScript by design; nothing here touches simulation state.
extends RefCounted

const Model := preload("res://explore/labs/engine_lab_model.gd")
const Effects := preload("res://explore/labs/engine_lab_effects.gd")
const Diagram := preload("res://explore/labs/engine_lab_diagram.gd")
const Widgets := preload("res://ui/widgets.gd")

const VIEWS := [["cylinder", "Cylinder"], ["ignition", "Ignition"], ["carburettor", "Carburettor"], ["exhaust", "Exhaust"]]
const SPEEDS := [[2.0, "1 turn in 30 s"], [6.0, "1 turn in 10 s"], [15.0, "1 turn in 4 s"], [60.0, "1 turn a second"]]
const STEP := 5.0 # degrees per step button
const NEAR_DISTANCE := 0.32 # m: closer than this every gas parcel is drawn
const VIEW_FLOWS := {
	"cylinder": {"intake": true, "transfer": true, "exhaust": true},
	"exhaust": {"exhaust": true},
	"carburettor": {"intake": true, "feed": true, "main": true, "idle": true, "impulse": true},
	"ignition": {},
}
# Preferred camera per view (yaw, pitch in degrees), used when the explorer offers view_from(); the explorer's
# camera: yaw 0 looks forward from behind the engine, negative pitch looks down.
const VIEW_CAMERA := {"cylinder": [0.0, -62.0], "ignition": [200.0, -40.0], "carburettor": [220.0, 5.0],
	"exhaust": [100.0, 10.0]}
const PHASE_PARTS := {
	"compression": {"piston_d": "mechanical", "piston_i": "mechanical", "valvula_laminas_petalo_n": "intake",
		"valvula_laminas_petalo_p": "intake"},
	"ignition": {"iman_encendido": "ignition", "sensor_encendido": "ignition", "encendido_modulo": "ignition",
		"cable_at_d": "ignition", "cable_at_i": "ignition", "capuchon_bujia_d": "ignition", "capuchon_bujia_i": "ignition"},
	"combustion": {"piston_d": "combustion", "piston_i": "combustion"},
	"power": {"piston_d": "combustion", "piston_i": "combustion", "biela_d": "mechanical", "biela_i": "mechanical",
		"ciguenal_alma": "mechanical", "ciguenal_muneq_a": "mechanical", "ciguenal_muneq_b": "mechanical"},
	"blowdown": {"junta_escape_d": "exhaust", "junta_escape_i": "exhaust", "silenciador_d": "exhaust", "silenciador_i": "exhaust"},
	"scavenging": {"piston_d": "intake", "piston_i": "intake", "junta_escape_d": "exhaust", "junta_escape_i": "exhaust"},
	"trapping": {"junta_escape_d": "exhaust", "junta_escape_i": "exhaust", "piston_d": "mechanical", "piston_i": "mechanical"},
}
const CARBURETTOR_PARTS := {"wj71_diafragma_de_bomba": "fuel", "wj71_diafragma_de_dosificacion": "fuel",
	"wj71_r6_aguja_de_entrada": "fuel", "wj71_r6_palanca_de_dosificacion": "fuel", "carburador_acelerador": "intake",
	"carburador_estrangulador": "intake"}

var explorer: Object
var model: Model
var effects: Object
var op: Dictionary = {}
var state: Dictionary = {}
var theta := 0.0
var spark_active := false
var needle_high := 1.5 # turns open; GP manual p.7 starting point
var needle_low := 2.0
var air_cumulative := PackedFloat32Array()
var playing := false
var play_rpm := 6.0
var flows := true
var glow := true
var xray := true
var view := "cylinder"

var _panel: VBoxContainer
var _diagram: Control
var _text: RichTextLabel
var _play: Button
var _crank_slider: HSlider
var _crank_label: Label
var _sliders: Dictionary = {} # control id -> HSlider
var _view_buttons: Dictionary = {}
var _prev_value := NAN
var _spark_ticks := 0
var _op_inputs := []
var _signature := []
var _text_key := ""
var _spark_parts: Array = []
var _section_parts: Dictionary = {} # added part id -> kind (shown only in the section view or ghosted)
var _ghosted: Dictionary = {}
var _ghost: StandardMaterial3D
var _stage: Node3D


func attach(owner: Object, panel: VBoxContainer, stage: Node3D) -> void:
	explorer = owner
	_panel = panel
	var data: Dictionary = {}
	for spec: Dictionary in explorer.pack.get("labs", []):
		if spec.get("id", "") == "engine":
			data = spec.get("data", {})
	model = Model.new(data)
	if not model.ok:
		panel.add_child(Widgets.label("The engine lab needs the pack's measured data.", "SecondaryLabel", true))
		return
	for cylinder: Dictionary in model.data.cylinders:
		_spark_parts.append(str(cylinder.spark))
	_operate()
	_build_ui(panel)
	_stage = stage
	effects = Effects.new(self, stage)
	effects.set_operating(op)
	for entry: Dictionary in model.data.get("added", []):
		if entry.get("section_only", false):
			_section_parts[str(entry.id)] = str(entry.kind)
	_prev_value = float(explorer.mechanism_values.get("crank", 0.0))
	theta = model.theta_from_value(_prev_value)


func detach() -> void:
	if effects != null:
		effects.free_all()
	effects = null
	explorer = null
	_diagram = null


# --- Clock -----------------------------------------------------------------------------------------------------

## One 240 Hz tick: drive slow motion and catch fast sparks. The explorer's own run turns the crank the file's
## way (the crank mechanism's direction).
func tick() -> void:
	if explorer == null or model == null or not model.ok:
		return
	var value := float(explorer.mechanism_values.get("crank", 0.0))
	if explorer.running:
		if playing:
			play(false)
	elif playing:
		value = fposmod(value + float(model.direction) * 360.0 * play_rpm / 60.0 / float(explorer.TICK_HZ), 360.0)
		explorer.set_mechanism("crank", value)
	var before := model.theta_from_value(_prev_value) if not is_nan(_prev_value) else theta
	var after := model.theta_from_value(value)
	var step := Model.angle_delta(after, before)
	# At high crank speeds a short spark window can fall between frames: hold the spark for a few ticks.
	if step > 0.0 and step >= 4.0 and fposmod(float(op.fire) - before, 360.0) <= step:
		_spark_ticks = 6
	elif _spark_ticks > 0:
		_spark_ticks -= 1
	_prev_value = value


## Once per frame, after the explorer has placed the parts.
func flush() -> void:
	if explorer == null or model == null or not model.ok or explorer.parts.is_empty():
		return
	var throttle := float(explorer.mechanism_values.get("throttle", 0.0))
	var choke := float(explorer.mechanism_values.get("choke", 0.0))
	if _op_inputs != [throttle, choke, needle_high, needle_low]:
		_operate()
		effects.set_operating(op)
	theta = model.theta_from_value(float(explorer.mechanism_values.get("crank", 0.0)))
	var since_fire := fposmod(theta - float(op.fire), 360.0)
	spark_active = since_fire < Model.SPARK_SHOW or _spark_ticks > 0
	var shown: bool = float(explorer.amount) < 0.002
	_show_parts(shown)
	var density := _density()
	var signature := [theta, op.get("fire"), _op_inputs, shown, flows, glow, xray, view, spark_active, explorer.section, density]
	if signature == _signature:
		return
	_signature = signature
	state = {"theta": theta, "phase": model.phase(theta, op), "cdi": model.cdi(theta, op),
		"piston_mm": model.travel(theta) * 1000.0, "p_cyl": Model.sample(op.p_cyl, theta),
		"p_cc": Model.sample(op.p_cc, theta), "exhaust": model.exhaust_open(theta), "transfer": model.transfer_open(theta),
		"reed": model.reed_open(theta, float(op.throttle)), "spark": spark_active}
	effects.size_scale = 0.5 if view == "carburettor" else 1.0
	effects.show_columns = view == "cylinder"
	effects.update(theta, op, shown, VIEW_FLOWS.get(view, {}) if flows else {}, flows and view == "cylinder", density)
	effects.glow(_glow_ids() if glow and shown else {}, theta, op)
	_update_text()
	_sync_controls(throttle, choke)
	if _diagram != null and is_instance_valid(_diagram):
		_diagram.queue_redraw()
	explorer.set_lab_status("%d° after TDC · %s" % [int(round(theta)), tr(str(state.phase.title))])


## Every frame, after the explorer's view pass: the file's spark meshes follow the lab's ignition timing, and the
## added interior parts (section_only) show in the section view, or ghosted through the muffler shell in the exhaust
## view, and stay hidden otherwise. Cutaway and isolation still apply.
func _show_parts(shown: bool) -> void:
	for id: String in _spark_parts:
		var node: Node3D = explorer.parts.get(id)
		if node != null:
			node.visible = spark_active and shown
	var focus := ""
	if explorer.isolate and not str(explorer.selected).is_empty():
		focus = str(explorer.by_id[explorer.selected].assembly)
	for id: String in _section_parts:
		var node: Node3D = explorer.parts.get(id)
		if node == null:
			continue
		var part: Dictionary = explorer.by_id[id]
		var ghosted: bool = not explorer.section and view == "exhaust" and str(_section_parts[id]).begins_with("muffler")
		var allowed: bool = not (explorer.cutaway and float(part.seat[0]) < -0.02) and (focus.is_empty() or part.assembly == focus)
		node.visible = allowed and (explorer.section or ghosted)
		if ghosted != _ghosted.has(id):
			for mesh: MeshInstance3D in explorer.meshes.get(id, []):
				mesh.material_override = _ghost_material() if ghosted else null
			if ghosted:
				_ghosted[id] = true
			else:
				_ghosted.erase(id)


func _ghost_material() -> StandardMaterial3D:
	if _ghost == null:
		_ghost = StandardMaterial3D.new()
		_ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost.albedo_color = Color(0.7, 0.9, 1.0, 0.5)
		_ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost.no_depth_test = true
		_ghost.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ghost.render_priority = 1
	return _ghost


## The share of gas parcels drawn: all of them up close, fewer as the camera backs off (steps of 0.1).
func _density() -> float:
	if _stage == null or not is_instance_valid(_stage):
		return 1.0
	var camera := _stage.get_viewport().get_camera_3d() if _stage.is_inside_tree() else null
	if camera == null:
		return 1.0
	var distance := camera.global_position.distance_to(_stage.global_position)
	return clampf(round(10.0 * NEAR_DISTANCE / maxf(distance, 0.01)) / 10.0, 0.2, 1.0)


func _operate() -> void:
	var throttle := float(explorer.mechanism_values.get("throttle", 0.0))
	var choke := float(explorer.mechanism_values.get("choke", 0.0))
	op = model.operate(throttle, choke, needle_high, needle_low)
	_op_inputs = [throttle, choke, needle_high, needle_low]
	air_cumulative = Model.cumulative(op.reed_flow)


func _glow_ids() -> Dictionary:
	var ids: Dictionary = {}
	if view == "carburettor":
		ids = CARBURETTOR_PARTS.duplicate()
		if float(op.main_share) > 0.05:
			ids["wj71_r7_inserto_del_surtidor_principal"] = "fuel"
			ids["wj71_r7_punta_de_aguja_h"] = "fuel"
		if float(op.main_share) < 0.95:
			ids["wj71_r7_punta_de_aguja_l"] = "fuel"
		if float(state.reed) > 0.02:
			ids["valvula_laminas_petalo_n"] = "intake"
			ids["valvula_laminas_petalo_p"] = "intake"
		return ids
	if view == "ignition":
		var cdi := str(state.cdi.id)
		if cdi in ["approach", "delay", "firing"]:
			ids["iman_encendido"] = "ignition"
			ids["sensor_encendido"] = "ignition"
		if cdi in ["delay", "firing", "charging"]:
			ids["encendido_modulo"] = "ignition"
		if cdi == "firing":
			for id: String in ["cable_at_d", "cable_at_i", "capuchon_bujia_d", "capuchon_bujia_i"]:
				ids[id] = "ignition"
		return ids
	ids = PHASE_PARTS.get(str(state.phase.id), {}).duplicate()
	if view == "exhaust":
		ids["junta_escape_d"] = "exhaust"
		ids["junta_escape_i"] = "exhaust"
	return ids


# --- Controls --------------------------------------------------------------------------------------------------

## Crank angle after TDC, in degrees: sets the explorer's crank mechanism (pauses play).
func set_theta(degrees: float) -> void:
	if explorer == null:
		return
	explorer.set_mechanism("crank", model.value_from_theta(fposmod(degrees, 360.0)))
	_prev_value = float(explorer.mechanism_values.crank)


func step_degrees(degrees: float) -> void:
	_pause()
	set_theta(model.theta_from_value(float(explorer.mechanism_values.crank)) + degrees)


func play(on: bool) -> void:
	if on:
		_stop_explorer_run()
	playing = on
	if _play != null and is_instance_valid(_play):
		_play.text = tr("Pause") if on else tr("Play")


func _pause() -> void:
	play(false)
	_stop_explorer_run()


func _stop_explorer_run() -> void:
	if explorer.running:
		explorer.set_running(false)


func set_view(name: String) -> void:
	view = name
	for id: String in _view_buttons:
		(_view_buttons[id] as Button).set_pressed_no_signal(id == name)
	if _diagram != null:
		_diagram.mode = {"ignition": "ignition", "carburettor": "carburettor"}.get(name, "cycle")
	var camera: Array = VIEW_CAMERA.get(name, [])
	if explorer.has_method("view_from") and not camera.is_empty():
		explorer.view_from(camera[0], camera[1])
	match name:
		"cylinder":
			_set_section(true)
			_focus("carter_delantero")
		"ignition":
			_set_section(false)
			_focus("cortafuegos")
		"carburettor":
			_set_section(true)
			_focus("carburador_cuerpo")
		"exhaust":
			_set_section(false)
			_focus(str(model.data.cylinders[-1].muffler))
	_signature = []


func _focus(id: String) -> void:
	if explorer.by_id.has(id):
		explorer.focus_part(id)
		explorer.select_part("") # frame it without the selection highlight


func _set_section(on: bool) -> void:
	if explorer.section != on:
		explorer.set_section(on)


func _build_ui(panel: VBoxContainer) -> void:
	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 6)
	panel.add_child(views)
	var group := ButtonGroup.new()
	for spec: Array in VIEWS:
		var button := Widgets.button(spec[1], "", "EngineLabView_" + spec[0])
		button.add_theme_font_size_override("font_size", 16)
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: String = spec[0]
		button.pressed.connect(func() -> void: set_view(id))
		views.add_child(button)
		_view_buttons[id] = button
	(_view_buttons["cylinder"] as Button).set_pressed_no_signal(true)
	_diagram = Diagram.new()
	_diagram.name = "EngineLabDiagram"
	_diagram.lab = self
	_diagram.custom_minimum_size = Vector2(0, 336)
	_diagram.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_diagram)
	_text = RichTextLabel.new()
	_text.name = "EngineLabText"
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.add_theme_font_size_override("normal_font_size", 15)
	_text.add_theme_font_size_override("bold_font_size", 16)
	panel.add_child(_text)
	var transport := HBoxContainer.new()
	transport.add_theme_constant_override("separation", 6)
	panel.add_child(transport)
	var back := Widgets.button("−5°", "", "EngineLabStepBack")
	back.pressed.connect(func() -> void: step_degrees(-STEP))
	transport.add_child(back)
	_play = Widgets.button("Play", "", "EngineLabPlay")
	_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play.pressed.connect(func() -> void: play(not playing))
	transport.add_child(_play)
	var forward := Widgets.button("+5°", "", "EngineLabStepForward")
	forward.pressed.connect(func() -> void: step_degrees(STEP))
	transport.add_child(forward)
	var speed := OptionButton.new()
	speed.name = "EngineLabSpeed"
	for spec: Array in SPEEDS:
		speed.add_item(tr(spec[1]))
	speed.select(1)
	speed.item_selected.connect(func(index: int) -> void: play_rpm = SPEEDS[index][0])
	transport.add_child(speed)
	Widgets.fit_option_popup(speed)
	var crank_row := HBoxContainer.new()
	panel.add_child(crank_row)
	_crank_label = Widgets.label("Crank", "", false)
	_crank_label.custom_minimum_size.x = 120
	crank_row.add_child(_crank_label)
	_crank_slider = HSlider.new()
	_crank_slider.name = "EngineLabCrank"
	_crank_slider.min_value = 0.0
	_crank_slider.max_value = 359.0
	_crank_slider.step = 1.0
	_crank_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crank_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_crank_slider.accessibility_name = tr("Crank angle after top dead centre")
	_crank_slider.value_changed.connect(func(value: float) -> void:
		_pause()
		set_theta(value))
	crank_row.add_child(_crank_slider)
	for spec: Array in [["throttle", "Throttle", 0.0, 1.0, 0.01], ["choke", "Choke", 0.0, 1.0, 0.01],
			["needle_high", "H needle (turns)", 0.5, 3.0, 0.25], ["needle_low", "L needle (turns)", 0.5, 3.0, 0.25]]:
		var row := HBoxContainer.new()
		panel.add_child(row)
		var label := Widgets.label(spec[1], "", false)
		label.custom_minimum_size.x = 170
		row.add_child(label)
		var slider := HSlider.new()
		slider.name = "EngineLab_" + spec[0]
		slider.min_value = spec[2]
		slider.max_value = spec[3]
		slider.step = spec[4]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.accessibility_name = tr(spec[1])
		var id: String = spec[0]
		slider.value = needle_high if id == "needle_high" else (needle_low if id == "needle_low" else 0.0)
		slider.value_changed.connect(func(value: float) -> void: _on_control(id, value))
		row.add_child(slider)
		_sliders[id] = slider
	for spec: Array in [["Show gas and fuel flow", "EngineLabFlows", "flows"], ["Glow the parts at work", "EngineLabGlow", "glow"],
			["See flows through the walls", "EngineLabXray", "xray"]]:
		var check := CheckButton.new()
		check.text = tr(spec[0])
		check.name = spec[1]
		check.button_pressed = true
		var property: String = spec[2]
		check.toggled.connect(func(on: bool) -> void:
			set(property, on)
			if property == "xray" and effects != null:
				effects.set_xray(on)
			_signature = [])
		panel.add_child(check)
	panel.add_child(Widgets.label("Measured from the model: crank radius %.1f mm, rod %.1f mm, turning direction, ports, chamber, venturi, magnet trigger. Illustrative: pressures, gas and fuel flow, mixture, engine speed, CDI delay; the motion is slowed down." % [model.radius * 1000.0, model.rod * 1000.0],
		"SecondaryLabel", true))


func _on_control(id: String, value: float) -> void:
	match id:
		"throttle", "choke":
			explorer.set_mechanism(id, value)
		"needle_high":
			needle_high = value
		"needle_low":
			needle_low = value


func _sync_controls(throttle: float, choke: float) -> void:
	if _crank_slider != null and is_instance_valid(_crank_slider):
		_crank_slider.set_value_no_signal(round(theta))
		var label := tr("Crank %d°") % int(round(theta))
		if _crank_label.text != label:
			_crank_label.text = label
	for pair: Array in [["throttle", throttle], ["choke", choke]]:
		var slider: HSlider = _sliders.get(pair[0])
		if slider != null and not is_equal_approx(slider.value, pair[1]):
			slider.set_value_no_signal(pair[1])


# --- Explanations ----------------------------------------------------------------------------------------------

func _update_text() -> void:
	if _text == null or not is_instance_valid(_text):
		return
	var key := "%s|%s|%s|%s|%d" % [view, state.phase.id, state.cdi.id, op.circuit, int(op.choke > 0.5)]
	if view == "carburettor":
		key += "|%d|%d" % [int(round(float(op.nozzle_dp) * 20.0)), int(round(float(op.afr) * 2.0))]
	if key == _text_key:
		return
	_text_key = key
	var title := ""
	var body := ""
	match view:
		"ignition":
			title = str(state.cdi.title)
			body = _ignition_text(str(state.cdi.id))
		"carburettor":
			title = "Carburettor: " + {"idle": "idle circuit", "idle_main": "idle and main circuits", "main": "main circuit"}.get(str(op.circuit), "")
			body = _carburettor_text()
		"exhaust":
			title = "Exhaust · " + str(state.phase.title)
			body = "Each cylinder exhausts through its gasket into its own muffler under the engine; the can's chambers slow and cool the pulses before they leave through the outlet tube. " + _phase_text(str(state.phase.id))
		_:
			title = str(state.phase.title)
			body = _phase_text(str(state.phase.id)) + " [color=#9aa3ad]Both cylinders do this at the same moment: the crankpins are 180° apart, so the opposed pistons move out and in together and fire together.[/color]"
	_text.text = "[b]%s[/b]\n%s" % [tr(title), tr(body)]


func _phase_text(id: String) -> String:
	var values := {"eo": int(round(model.eo)), "ec": int(round(model.ec)), "to": int(round(model.to)), "tc": int(round(model.tc)),
		"cr": "%.1f" % model.trapped_ratio, "adv": int(round(op.advance)), "trig": int(round(360.0 - model.trigger)),
		"peak": int(round(op.peak_pressure)), "p_eo": "%.1f" % Model.sample(op.p_cyl, model.eo),
		"p_cc": "%.2f" % (Model.sample(op.p_cc, model.to) - 1.0)}
	var text: String = {
		"compression": "All ports are shut from {ec}° until the spark. The pistons rise and squeeze the trapped charge about {cr}:1 (measured from the chamber and the exhaust closing), heating it. Below them the crankcase grows, its pressure falls under the carburettor's and the reed petals open: fresh mixture flows in.",
		"ignition": "The spark jumps both plug gaps {adv}° before top dead centre. It fires early because the flame needs time to spread: the pressure should peak just after TDC, when the crank can use it.",
		"combustion": "The flame front spreads from the plug through the compressed charge. Pressure peaks 10–20° after TDC (about {peak} bar at this throttle, illustrative) and drives both pistons toward the crank.",
		"power": "The hot gas expands and pushes the pistons toward the crank, turning it. Under them the crankcase charge is squeezed; the reed is shut, so it cannot escape back into the carburettor.",
		"blowdown": "At {eo}° after TDC the crown uncovers the exhaust port (measured). The burnt gas, still at about {p_eo} bar, rushes into the muffler before the transfers open, so the cylinder pressure falls below the crankcase's.",
		"scavenging": "At {to}° the transfer ports open (measured). The crankcase charge, about {p_cc} bar above ambient, flows up the ducts, loops up the wall opposite the exhaust, across the head and down, pushing the last burnt gas out. After bottom dead centre the pistons return and the reed opens again.",
		"trapping": "The transfers close at {tc}° but the exhaust stays open until {ec}°: some fresh charge follows the burnt gas out. A tuned pipe would push it back; these mufflers do not.",
	}.get(id, "")
	return text.format(values)


func _ignition_text(id: String) -> String:
	var rpm := float(op.rpm)
	var values := {"adv": int(round(op.advance)), "trig": int(round(360.0 - model.trigger)), "rpm": int(rpm),
		"ms": "%.0f" % (60000.0 / maxf(rpm, 1.0))}
	var text: String = {
		"ready": "The CDI's capacitor is charged to a few hundred volts from the 6–12 V ignition battery and waits for the sensor. The magnet sits in the flywheel hub on the crank.",
		"approach": "The flywheel magnet nears the Hall sensor. The sensor switches as the magnet's field passes it: {trig}° before TDC on this engine (measured from the magnet and sensor positions).",
		"delay": "Triggered. Below about 4000 rpm the CDI waits before firing, so starting and idling use less advance: {adv}° before TDC now (typical RC CDI curve, illustrative: 10° below 2000 rpm, 28–30° above 4000).",
		"firing": "Fire: a switch dumps the capacitor into the ignition coil. The coil steps the pulse up to 10–25 kV, which jumps the gaps of both plugs at once through the two high-tension leads.",
		"charging": "Recharging for the next turn. The real spark lasts well under a millisecond; at {rpm} rpm a whole turn takes {ms} ms, so the lab shows it slowed down.",
	}.get(id, "")
	return text.format(values)


func _carburettor_text() -> String:
	var parts := PackedStringArray()
	parts.append("Air enters at the bottom, passes the choke, speeds up through the %.1f mm venturi (measured) and passes the throttle to the reed valve. Faster air has lower pressure: %.2f kPa of suction at the main nozzle now." % [model.venturi * 1000.0, float(op.nozzle_dp)])
	match str(op.circuit):
		"idle":
			parts.append("At idle the venturi air is too slow to lift fuel through the main nozzle's check valve. The strong suction behind the nearly closed plate draws fuel from the idle ports instead; the L needle sets how much.")
		"idle_main":
			parts.append("Opening the plate uncovers the progression ports and speeds the venturi air; the main nozzle starts to flow and takes over.")
		_:
			parts.append("Wide open, the venturi does the work: fuel rises through the main jet past its check valve, metered by the H needle.")
	if float(op.choke) > 0.5:
		parts.append("The choke is closed: it starves the venturi of air and the suction behind it pulls much more fuel, a very rich mixture for a cold start.")
	parts.append("Crankcase pulses flex the pump diaphragm: flap valves draw fuel from the tank on suction and push it to the metering side on pressure. The metering diaphragm has air below it; as the engine draws fuel it rises, tips its lever and opens the inlet needle, so the jets see a steady supply in any attitude. Needles: clockwise leans (GP manual: L 2, H 1½ turns to start). Mixture %.1f:1 (illustrative)." % float(op.afr))
	return " ".join(parts)
