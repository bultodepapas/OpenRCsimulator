# O2 is a presentation of the sampled flight controls. The selected face is independent of the input device.
extends "res://render/overlays/overlay_frame.gd"

signal screen_updated()

const Faces := preload("res://render/overlays/transmitter_faces.gd")
const Units := preload("res://render/overlays/units.gd")
const FlightData := preload("res://render/overlays/flight_data.gd")
const JETI_SIZE: Vector2 = Faces.MODELS.jeti_ds24_ii.size
const RADIOLINK_SIZE: Vector2 = Faces.MODELS.radiolink_t16d.size
const FLAP_GAUGE_SIZE := Vector2(180, 34)

var gimbals: Control
var footer: Label
var flap_gauge: Control
var mode := 2
var radio_model := "jeti_ds24_ii"
var active_texture: Texture2D
var _face: Dictionary = Faces.MODELS.jeti_ds24_ii
var _shell: Control
var _lcd: Control
var _lamps: Control
var _caps: Array[Node2D] = []
var _cap_texture: Texture2D
var _layout := [Vector2.ZERO, Vector2.ZERO]
var _trims := [Vector2.ZERO, Vector2.ZERO]
var _axes := Vector4.ZERO
var _trim_axes := Vector4.ZERO
var _has_controls := false
var _test_lamps := false

var _page := "controls"
var _system := "si"
var _height := NAN
var _vertical := NAN
var _seconds := NAN
var _volts := NAN
var _used := NAN
var _fuel_ml := NAN
var _flap_detent := -1
var _flap_angle := NAN
var _flap_target := NAN
var _tag := ""
var _lines := PackedStringArray()
var _summary := ""


func _init() -> void:
	super("transmitter", tr("Transmitter"))
	_shell = _canvas(body, "Face", _draw_shell)
	_shell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	gimbals = _canvas(_shell, "Gimbals", _draw_gimbals)
	for side in 2:
		var cap := Node2D.new()
		cap.name = "LeftCap" if side == 0 else "RightCap"
		cap.draw.connect(_draw_cap.bind(cap))
		gimbals.add_child(cap)
		cap.hide()
		_caps.append(cap)
	_lcd = _canvas(_shell, "LCD", _draw_display)
	_lamps = _canvas(_shell, "Lamps", _draw_lamps)
	flap_gauge = _canvas(body, "FlapGauge", _draw_flap_gauge)
	flap_gauge.custom_minimum_size = FLAP_GAUGE_SIZE
	flap_gauge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	flap_gauge.hide()
	footer = text_label("", LABEL_SIZE, UiTheme.TEXT_2)
	body.add_child(footer)
	_configure_geometry()
	_format_display()


func _canvas(parent: Control, node_name: String, paint: Callable) -> Control:
	var canvas := Control.new()
	canvas.name = node_name
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(paint)
	parent.add_child(canvas)
	return canvas


## The manager passes a ready asset, or null for the resource-free fallback at startup.
func apply_face(value: String, texture: Texture2D) -> void:
	if not Faces.MODELS.has(value) or (value == radio_model and active_texture == texture):
		return
	radio_model = value
	active_texture = texture
	_face = Faces.MODELS[value]
	_cap_texture = Faces.stick_cap(value) if texture != null else null
	_configure_geometry()
	_format_display()


## Standalone widget/fixture entry point. Flight uses the manager's asynchronous loader.
func set_radio_model(value: String) -> void:
	var path := Faces.texture_path(value)
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var texture := load(path) as Texture2D
	if texture != null:
		apply_face(value, texture)


func _configure_geometry() -> void:
	_shell.custom_minimum_size = _face.size
	gimbals.custom_minimum_size = _face.size
	_lcd.position = _face.glass.position
	_lcd.size = _face.glass.size
	_lcd.clip_contents = true
	_lamps.size = _face.size
	_set_title()
	_shell.queue_redraw()
	gimbals.queue_redraw()
	_lamps.queue_redraw()
	_lcd.queue_redraw()
	_position_caps()
	for cap in _caps:
		cap.queue_redraw()


func _set_title() -> void:
	var caption := Faces.title(radio_model) if active_texture != null else tr("Transmitter")
	title_label.text = "%s · M%d" % [caption.to_upper(), mode]


## x/y are left/right horizontal axes, z/w are throttle and elevator in screen coordinates.
static func _stick_axes(sticks: Dictionary) -> Vector4:
	return Vector4(clampf(float(sticks.yaw), -1.0, 1.0), clampf(float(sticks.roll), -1.0, 1.0),
		1.0 - 2.0 * clampf(float(sticks.throttle), 0.0, 1.0), clampf(float(sticks.pitch), -1.0, 1.0))


static func _trim_values(trims: Dictionary) -> Vector4:
	return Vector4(clampf(float(trims.get("yaw", 0.0)), -1.0, 1.0), clampf(float(trims.get("roll", 0.0)), -1.0, 1.0),
		0.0, clampf(float(trims.get("pitch", 0.0)), -1.0, 1.0))


static func _place_axes(axes: Vector4, stick_mode: int, pair: Array) -> void:
	pair[0] = Vector2(axes.x, axes.w if stick_mode == 1 else axes.z)
	pair[1] = Vector2(axes.y, axes.z if stick_mode == 1 else axes.w)


## Detached [left, right] pairs. The frame path below reuses the widget's own pair storage.
static func stick_layout(stick_mode: int, sticks: Dictionary) -> Array:
	var pair := [Vector2.ZERO, Vector2.ZERO]
	_place_axes(_stick_axes(sticks), stick_mode, pair)
	return pair


static func trim_layout(stick_mode: int, trims: Dictionary) -> Array:
	var pair := [Vector2.ZERO, Vector2.ZERO]
	_place_axes(_trim_values(trims), stick_mode, pair)
	return pair


## Sticks move every changed frame. The LCD samples them in set_screen_sample(), or immediately in the motion test.
func refresh(sticks: Dictionary, trims: Dictionary, stick_mode: int, immediate_screen := false) -> void:
	var axes := _stick_axes(sticks)
	var trim_axes := _trim_values(trims)
	if _has_controls and stick_mode == mode and axes == _axes and trim_axes == _trim_axes:
		return
	var first := not _has_controls
	_has_controls = true
	if stick_mode != mode:
		mode = stick_mode
		_set_title()
	_axes = axes
	_trim_axes = trim_axes
	_place_axes(axes, mode, _layout)
	_place_axes(trim_axes, mode, _trims)
	_position_caps()
	gimbals.queue_redraw()
	if _page == "controls" and (first or immediate_screen):
		_format_display()


func clear_controls(stick_mode: int) -> void:
	if stick_mode != mode:
		mode = stick_mode
		_set_title()
	if not _has_controls:
		return
	_has_controls = false
	for cap in _caps:
		cap.hide()
	gimbals.queue_redraw()
	_format_display()


func _position_caps() -> void:
	for side in 2:
		var centre: Vector2 = _face.pivots[side]
		var offset: Vector2 = _layout[side] * _face.travel
		_caps[side].position = centre + offset.limit_length(_face.radius - _face.cap_size * 0.5)
		_caps[side].visible = _has_controls


func set_test_lamps(on: bool) -> void:
	if _test_lamps != on:
		_test_lamps = on
		_lamps.queue_redraw()


## Only detached scalar fields are retained. Shared battery histories belong to the battery instruments.
func set_screen_sample(page: String, telemetry: Dictionary, system: String, reading: Dictionary,
		mass: Dictionary, equipment: Dictionary) -> void:
	_page = page
	_system = system
	_height = _number(telemetry, "height_agl")
	_vertical = _number(telemetry, "vertical_speed")
	_seconds = _number(telemetry, "time_s")
	var pack_valid := not telemetry.is_empty() and bool(reading.get("valid", false))
	_volts = _number(reading, "pack_voltage_v") if pack_valid else NAN
	_used = _number(reading, "used_mah") if pack_valid else NAN
	var fuel_valid := not telemetry.is_empty() and bool(mass.get("ok", false)) and bool(mass.get("finite_fuel", false))
	_fuel_ml = _number(mass, "volume_ml") if fuel_valid else NAN
	var detent := _requested_detent(equipment) if not telemetry.is_empty() else -1
	if detent != _flap_detent:
		_flap_detent = detent
		_lcd.queue_redraw()
	_sample_flap_gauge(equipment.get("flaps", {}) if not telemetry.is_empty() else {})
	_format_display()


## The surface the aircraft carries, not the switch: small flaps are a few pixels tall at flying distance. Aircraft
## without flaps show no gauge.
func _sample_flap_gauge(flaps: Dictionary) -> void:
	var angle := _number(flaps, "angle_deg") if flaps.get("available", false) else NAN
	var target := _number(flaps, "target_deg")
	flap_gauge.visible = is_finite(angle)
	if not flap_gauge.visible or (angle == _flap_angle and target == _flap_target):
		return
	_flap_angle = angle
	_flap_target = target
	flap_gauge.queue_redraw()


static func _number(source: Dictionary, key: String) -> float:
	var value: Variant = source.get(key)
	return float(value) if value is float or value is int else NAN


## A linear AUX position between detents cannot identify a three-position switch state.
static func _requested_detent(equipment: Dictionary) -> int:
	var flaps: Dictionary = equipment.get("flaps", {})
	var detents: Array = equipment.get("flap_detents", [])
	if not flaps.get("available", false) or detents.size() != 3 or equipment.get("waiting", {}).get("flaps", false):
		return -1
	var requested := _number(flaps, "requested")
	for index in detents.size():
		if is_equal_approx(requested, float(detents[index])):
			return index
	return -1


func screen_summary() -> String:
	return _summary


func _format_display() -> void:
	var lines := PackedStringArray()
	var summary := PackedStringArray()
	var tag: String
	var mono: bool = _face.style == "mono"
	match _page:
		"flight":
			var height := Units.format(Units.length(_height, _system))
			var climb := Units.format(Units.vertical(_vertical, _system), true)
			tag = "AGL"
			lines.append(height)
			summary.append(_field(tr("Height") + " AGL", height, is_finite(_height)))
			if _face.style == "timer":
				var time := FlightData.clock(_seconds) if is_finite(_seconds) and _seconds >= 0.0 else "–"
				lines.append(time)
				summary.append(_field(tr("Elapsed sim time"), time, time != "–"))
			elif not mono:
				lines.append(climb)
				summary.append(_field(tr("Vertical speed"), climb, is_finite(_vertical)))
		"power":
			if is_finite(_volts) and _volts >= 0.0:
				tag = "PACK"
				lines.append("%.2f V" % _volts)
				summary.append(_field(tr("Aircraft pack voltage"), lines[0], true))
				if not mono and is_finite(_used) and _used >= 0.0:
					lines.append("%d mAh" % roundi(_used))
					summary.append(_field(tr("Used"), lines[1], true))
			elif is_finite(_fuel_ml) and _fuel_ml >= 0.0:
				tag = "FUEL"
				lines.append("%d mL" % roundi(_fuel_ml))
				summary.append(_field(tr("Fuel"), lines[0], true))
			else:
				tag = "PACK"
				lines.append("–")
				summary.append(tr("Unavailable"))
		_:
			tag = "THR"
			if _has_controls:
				var throttle: Vector2 = _layout[1 if mode == 1 else 0]
				var elevator: Vector2 = _layout[0 if mode == 1 else 1]
				var aileron: Vector2 = _layout[1]
				lines.append("%d%%" % roundi(50.0 * (1.0 - throttle.y)))
				summary.append(_field(tr("Throttle"), lines[0], true))
				if not mono:
					var roll := "%+d%%" % roundi(aileron.x * 100.0)
					var pitch := "%+d%%" % roundi(elevator.y * 100.0)
					lines.append("A %s   E %s" % [roll, pitch])
					summary.append(_field(tr("Aileron"), roll, true))
					summary.append(_field(tr("Elevator"), pitch, true))
			else:
				lines.append("–")
				summary.append(tr("Unavailable"))
	if _flap_detent >= 0:
		summary.append("SIM %s %d/3" % [tr("Flaps request"), _flap_detent + 1])
	var description := " · ".join(summary)
	if _tag != tag or _lines != lines:
		_lines = lines
		_tag = tag
		_lcd.queue_redraw()
	if _summary != description:
		_summary = description
		screen_updated.emit()


static func _field(label: String, value: String, valid: bool) -> String:
	return label + " " + (value if valid else TranslationServer.translate("Unavailable"))


func _draw_shell() -> void:
	if active_texture != null:
		_shell.draw_texture_rect(active_texture, Rect2(Vector2.ZERO, _face.size), false)
		return
	_shell.draw_rect(Rect2(Vector2.ZERO, _face.size), Color("18232f"))
	for centre: Vector2 in _face.pivots:
		_shell.draw_circle(centre, _face.radius, Color("080e15"))
		_shell.draw_arc(centre, _face.radius, 0.0, TAU, 40, Color("687880"), 1.0, true)


func _draw_gimbals() -> void:
	if not _has_controls:
		return
	var accent: Color = _face.accent
	var travel: Vector2 = _face.travel
	for side in 2:
		var centre: Vector2 = _face.pivots[side]
		var tip := _caps[side].position
		var shadow := Vector2(1, 1.5)
		gimbals.draw_line(centre + shadow, tip + shadow, Color("121416"), 4.0, true)
		gimbals.draw_line(centre, tip, Color("9da9af"), 3.0, true)
		var trim: Vector2 = _trims[side]
		var radius: float = _face.radius
		if trim.x != 0.0:
			var x_mark := centre + Vector2(trim.x * travel.x, radius + 2.0)
			gimbals.draw_line(x_mark, x_mark + Vector2(0, 4), accent, 2.0)
		if trim.y != 0.0:
			var edge := 1.0 if side == 1 else -1.0
			var y_mark := centre + Vector2(edge * (radius + 3.0), trim.y * travel.y)
			gimbals.draw_line(y_mark, y_mark - Vector2(edge * 4, 0), accent, 2.0)


func _draw_cap(canvas: Node2D) -> void:
	var extent := Vector2.ONE * float(_face.cap_size)
	if _cap_texture != null:
		var rim := extent.x * 0.48
		canvas.draw_circle(Vector2(0.6, 0.8), rim + 0.4, Color("101417c0"), true, -1.0, true)
		canvas.draw_texture_rect(_cap_texture, Rect2(-extent * 0.5, extent), false)
		canvas.draw_arc(Vector2.ZERO, rim, PI, TAU * 0.82, 10, Color("e2e6e3bd"), 0.8, true)
	else:
		canvas.draw_circle(Vector2.ZERO, extent.x * 0.5, Color("b6c1c4"), true, -1.0, true)
		canvas.draw_circle(Vector2.ZERO, extent.x * 0.3, _face.accent, true, -1.0, true)


## A wing section seen from the left tip, nose to the left: the flap hinges down by its real angle and a thin line
## marks where the switch is sending it.
func _draw_flap_gauge() -> void:
	if not is_finite(_flap_angle):
		return
	var hinge := Vector2(52, 9)
	var wing := PackedVector2Array([Vector2(4, 10), Vector2(9, 5), Vector2(20, 3), Vector2(36, 4), hinge + Vector2(0, -3),
		hinge + Vector2(0, 3), Vector2(20, 13), Vector2(8, 13)])
	flap_gauge.draw_colored_polygon(wing, UiTheme.TEXT_2)
	var chord := 30.0
	if is_finite(_flap_target) and absf(_flap_target - _flap_angle) > 0.5:
		flap_gauge.draw_line(hinge, hinge + Vector2.from_angle(deg_to_rad(_flap_target)) * chord, UiTheme.TEXT_2, 1.0, true)
	flap_gauge.draw_set_transform(hinge, deg_to_rad(_flap_angle))
	flap_gauge.draw_colored_polygon(PackedVector2Array([Vector2(1, -3), Vector2(chord, -0.5), Vector2(chord, 0.5), Vector2(1, 3)]),
		_face.accent if _flap_angle > 0.5 else UiTheme.TEXT)
	flap_gauge.draw_set_transform(Vector2.ZERO)
	var font := ThemeDB.fallback_font
	var left := 92.0
	var width := FLAP_GAUGE_SIZE.x - left
	flap_gauge.draw_string(font, Vector2(left, 13), tr("Flaps"), HORIZONTAL_ALIGNMENT_LEFT, width, 12, UiTheme.TEXT_2)
	flap_gauge.draw_string(font, Vector2(left, 31), "%d°" % roundi(_flap_angle), HORIZONTAL_ALIGNMENT_LEFT, width, 17, UiTheme.TEXT)


func _draw_lamps() -> void:
	if not _test_lamps:
		return
	for index in _face.lamps.size():
		var lamp: Rect2 = _face.lamps[index]
		var tint: Color = _face.lamp_colors[index]
		_lamps.draw_set_transform(lamp.get_center(), 0.0, lamp.size * 0.5)
		if _face.style == "mono":
			_lamps.draw_circle(Vector2.ZERO, 1.0, Color(tint, 0.25), true, -1.0, true)
			_lamps.draw_circle(Vector2.ZERO, 0.65, Color(tint, 0.45), true, -1.0, true)
		elif radio_model == "jeti_ds24_ii":
			_lamps.draw_arc(Vector2.ZERO, 1.0, 0, TAU, 40, tint, 0.22, true)
		else:
			_lamps.draw_circle(Vector2.ZERO, 1.0, tint, true, -1.0, true)


func _draw_display() -> void:
	var mono: bool = _face.style == "mono"
	var bounds := Rect2(Vector2.ZERO, _lcd.size)
	var ink := Color("102d39") if mono else Color("f1f7f8")
	var band := 8.0 if mono else 10.0
	_lcd.draw_rect(bounds, Color("aed8d9") if mono else Color("0e1f2f"))
	_lcd.draw_rect(Rect2(Vector2.ZERO, Vector2(bounds.size.x, band)), Color("c5e5df") if mono else Color("214358"))
	var header_width := bounds.size.x - (13.0 if _flap_detent >= 0 else 4.0)
	_fit_text("SIM " + _tag, Vector2(2, band - 1.0), header_width, 7, ink)
	if _flap_detent >= 0:
		var base := Vector2(bounds.size.x - 7, band - 2)
		_lcd.draw_line(base, base + Vector2((_flap_detent - 1) * 3, -4), ink, 1.5, true)
		_lcd.draw_circle(base, 1.0, ink)
	if _lines.is_empty():
		return
	var area := bounds.size.y - band
	var hero_baseline := band + area * (0.55 if _lines.size() > 1 else 0.72)
	_fit_text(_lines[0], Vector2(2, hero_baseline), bounds.size.x - 4.0, mini(15, roundi(area * 0.63)), ink)
	if _lines.size() > 1:
		_fit_text(_lines[1], Vector2(2, bounds.size.y - 3), bounds.size.x - 4.0, 9, _face.accent)


func _fit_text(value: String, baseline: Vector2, width: float, preferred: int, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	var font_size := preferred
	while font_size > 5 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	_lcd.draw_string(font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, tint)
