## Optional Névé driving lesson. Markers sit on the existing bridge approach.
## Score accepted states only. The lesson has no collision or control authority.
extends Node3D

const Session := preload("res://sim/ground_vehicle/session.gd")
const Frames := preload("res://render/frames.gd")
const SPAWN := "track_rollers"
enum Stage { PIVOT, REVERSE, LEFT, RIGHT, STOP, CREST, COMPLETE }
# Metres forward and right from Circuit · Bridge. The crest is 6.2 m ahead.
const GOALS := [Vector2.ZERO, Vector2(0, -0.78), Vector2(1.15, -0.36),
	Vector2(2.75, 0.36), Vector2(4.20, 0), Vector2(5.85, 0)]
const GATE_HALF_M := 0.47
const BOX_HALF_M := 0.43
const HOLD_TICKS := int(Session.FIXED_HZ * 0.75)
const PIVOT_TICKS := int(Session.FIXED_HZ * 0.25)
const DISPLAY_INTERVAL := int(Session.FIXED_HZ / 12.0)

var stage: int = Stage.PIVOT
var independent_tracks := false
var camera_button := "C"
var gamepad := false
var elapsed_ticks := 0
var recoveries := 0
var clean_gates := 0
var stop_error_m := 0.0
var _stopped_ticks := 0
var _last_tick := -1
var _previous_along := NAN
var _missed := false
var _pivot_armed := false
var _pivot_sweep := 0.0
var _previous_yaw := 0.0
var _north := 0.0
var _east := 0.0
var _heading := 0.0
var _road: Callable
var _markers: Array[MeshInstance3D] = []
var _active: StandardMaterial3D
var _preview: StandardMaterial3D
var _layer: CanvasLayer
var _guide: Label
var _es := false


func setup(course: Dictionary, road: Callable) -> bool:
	if not road.is_valid() or not _markers.is_empty():
		return false
	for spawn: Dictionary in course.get("spawns", []):
		if spawn.id != SPAWN:
			continue
		_north = spawn.north_m
		_east = spawn.east_m
		_heading = spawn.heading_rad
		_road = road
		_active = _paint(Color("ffbd32"))
		_preview = _paint(Color("96c8d6"))
		for index in GOALS.size():
			_build_marker(index)
		_road = Callable()
		_build_guide()
		restart()
		return true
	return false


func restart(recovered := false) -> void:
	stage = Stage.PIVOT
	recoveries = recoveries + 1 if recovered else 0
	elapsed_ticks = 0
	clean_gates = 0
	stop_error_m = 0.0
	_stopped_ticks = 0
	_last_tick = -1
	_previous_along = NAN
	_missed = false
	_pivot_armed = false
	_pivot_sweep = 0.0
	_show_stage()
	_update_guide(Vector2.ZERO, 0.0)


func observe(tick: int, state: PackedFloat64Array, telemetry: Dictionary, brake: float) -> void:
	if stage == Stage.COMPLETE or tick <= _last_tick:
		return
	if _last_tick != tick - 1:
		_stopped_ticks = 0
		_previous_along = NAN
		_pivot_armed = false
	_last_tick = tick
	elapsed_ticks += 1
	var dn := state[0] - _north
	var de := state[1] - _east
	var car := Vector2(dn * cos(_heading) + de * sin(_heading),
		de * cos(_heading) - dn * sin(_heading))
	var yaw := atan2(2.0 * (state[6] * state[9] + state[7] * state[8]),
		1.0 - 2.0 * (state[8] * state[8] + state[9] * state[9])) - _heading
	var upright := 1.0 - 2.0 * (state[7] * state[7] + state[8] * state[8]) > 0.7
	var grounded := upright and not bool(telemetry.airborne)
	var delta_pos := _relative(car)
	var heading_error := wrapf(yaw - (PI / 2 if stage <= Stage.REVERSE else 0.0), -PI, PI)
	# Keep the complete tracked footprint inside the marks, including on a diagonal.
	var extent := _extent(heading_error)
	var passed := false
	if stage == Stage.PIVOT or stage == Stage.STOP:
		var inside := maxf(absf(delta_pos.x), absf(delta_pos.y)) + extent <= BOX_HALF_M
		var still := state[3] ** 2 + state[4] ** 2 + state[5] ** 2 < 0.05 ** 2 and absf(state[12]) < 0.3
		if stage == Stage.PIVOT:
			# A left three-quarter turn has the same final pose. Require a
			# continuous right sweep from a settled start inside the box.
			if not inside or not grounded:
				_pivot_armed = false
			elif _pivot_armed:
				_pivot_sweep += wrapf(yaw - _previous_yaw, -PI, PI)
				if _pivot_sweep < -deg_to_rad(15) or _pivot_sweep > PI:
					_pivot_armed = false
			elif still and absf(wrapf(yaw, -PI, PI)) < deg_to_rad(15):
				_pivot_armed = true
				_pivot_sweep = 0.0
			_previous_yaw = yaw
			inside = inside and _pivot_armed and absf(_pivot_sweep - PI / 2) < deg_to_rad(15)
		else:
			inside = inside and brake > 0.05
		if inside and grounded and still and absf(heading_error) < deg_to_rad(15):
			_stopped_ticks += 1
		else:
			_stopped_ticks = 0
		passed = _stopped_ticks >= (PIVOT_TICKS if stage == Stage.PIVOT else HOLD_TICKS)
		if passed and stage == Stage.STOP:
			stop_error_m = delta_pos.length()
	elif _previous_along < 0.0 and delta_pos.x >= 0.0:
		var directed := state[3] < 0.0 if stage == Stage.REVERSE else state[3] > 0.0
		passed = grounded and directed and absf(heading_error) < deg_to_rad(45) \
			and absf(delta_pos.y) + extent <= GATE_HALF_M
		if passed and not _missed:
			clean_gates += 1
		if not passed:
			_missed = true
	if passed:
		stage += 1
		_missed = false
		_stopped_ticks = 0
		_show_stage()
	if stage != Stage.COMPLETE:
		_previous_along = _relative(car).x
	var interval := int(Session.FIXED_HZ / 30.0) if stage == Stage.PIVOT else DISPLAY_INTERVAL
	if passed or elapsed_ticks % interval == 0:
		_update_guide(car, yaw, state[12])


func _extent(angle: float) -> float:
	return 0.18 * (absf(cos(angle)) + absf(sin(angle)))


# Return signed distance beyond the line and lateral error in the gate frame.
func _relative(car: Vector2) -> Vector2:
	var delta_pos: Vector2 = car - GOALS[stage]
	return Vector2(-delta_pos.y, delta_pos.x) if stage == Stage.REVERSE else delta_pos


func _show_stage() -> void:
	for i in _markers.size():
		_markers[i].visible = i == stage or i == stage + 1
		_markers[i].material_override = _active if i == stage else _preview


func _words(en: String, es: String) -> String:
	return es if _es else en


func _update_guide(car: Vector2, yaw: float, yaw_rate := 0.0) -> void:
	if stage == Stage.COMPLETE:
		_guide.text = _words("Trail complete · %d/4 clean gates · Stop error %d cm",
			"Prueba superada · %d/4 puertas limpias · Error al parar %d cm") % [clean_gates, roundi(stop_error_m * 100)]
		_guide.text += _words("\n%d recoveries · Last attempt %.1f s", "\n%d recuperaciones · Último intento %.1f s") % [
			recoveries, elapsed_ticks * Session.DT]
		return
	var delta_pos := _relative(car)
	var detail := "%.2f m" % delta_pos.length()
	var prompt := ""
	var target := 0.0
	match stage:
		Stage.PIVOT:
			if _pivot_armed:
				prompt = _words("Shift + D · Pivot 90° right, then release", "Shift + D · Gira 90° a la derecha y suelta")
				if independent_tracks:
					prompt = _words("Shift + W + ↓ · Pivot 90° right", "Shift + W + ↓ · Gira 90° a la derecha")
				if gamepad:
					prompt = _words("Steer gently right 90° without throttle", "Gira suavemente 90° a la derecha sin acelerar")
					if independent_tracks:
						prompt = _words("Gently move left up, right down · 90°", "Suave, izquierda arriba y derecha abajo · 90°")
				target = PI / 2
				var remaining := wrapf(target - yaw, -PI, PI)
				if _stopped_ticks > 0:
					prompt = _words("Keep the controls centred", "Mantén los controles en neutro")
				elif yaw_rate > 0.3 and remaining <= 0.095 * yaw_rate:
					prompt = _words("Release now and let the tracks settle", "Suelta ya y deja que se detengan las orugas")
				elif remaining < -deg_to_rad(5):
					prompt = _words("Correct gently to the left", "Corrige suavemente a la izquierda")
			else:
				prompt = _words("Stop in the box facing the bridge", "Para en el cuadro mirando al puente")
				if absf(delta_pos.x) + _extent(yaw) > BOX_HALF_M:
					prompt = _words("Back up to the start box", "Retrocede al cuadro inicial") if delta_pos.x > 0 else _words("Drive to the start box", "Avanza al cuadro inicial")
		Stage.REVERSE:
			prompt = _words("Reverse through the gate · %s cycles views", "Retrocede por la puerta · %s cambia la vista") % camera_button
			target = PI / 2 + atan2(-delta_pos.y, maxf(-delta_pos.x, 0.35))
			detail = _words("Gate %.2f m behind", "Puerta a %.2f m atrás") % maxf(0.0, -delta_pos.x)
			if absf(delta_pos.y) >= 0.01:
				detail += (" · %d cm " % roundi(absf(delta_pos.y) * 100)) + (_words("right", "derecha") if delta_pos.y > 0 else _words("left", "izquierda"))
		Stage.LEFT, Stage.RIGHT, Stage.CREST:
			prompt = _words("Drive forward through the amber gate", "Avanza por la puerta amarilla")
			if stage == Stage.CREST:
				prompt = _words("Restart uphill and cross the last gate", "Arranca en la subida y cruza la última puerta")
			target = atan2(-delta_pos.y, -delta_pos.x) if delta_pos.x < -0.35 else 0.0
		Stage.STOP:
			var room := BOX_HALF_M - _extent(yaw)
			prompt = _words("Hold the brake in the box for 0.75 s", "Mantén el freno en el cuadro durante 0,75 s")
			if delta_pos.x > room:
				prompt = _words("Past the box by %d cm · Back up slowly", "Te pasaste %d cm · Retrocede despacio") % roundi((delta_pos.x - room) * 100)
			elif delta_pos.x < -room:
				prompt = _words("Move forward into the box", "Avanza hasta entrar en el cuadro")
				target = atan2(-delta_pos.y, -delta_pos.x) if delta_pos.x < -0.35 or absf(delta_pos.y) > room else 0.0
			elif absf(delta_pos.y) > room:
				prompt = _words("Outside the box · Back up and realign", "Fuera del cuadro · Retrocede y alinea")
			elif absf(wrapf(yaw, -PI, PI)) >= deg_to_rad(15):
				prompt = _words("Line up with the bridge", "Alinea el vehículo con el puente")
			detail = _words("Centre %+.2f m", "Centro %+.2f m") % -delta_pos.x
			if absf(delta_pos.y) > room:
				detail += (" · %d cm " % ceili((absf(delta_pos.y) - room) * 100 - 0.0001)) + (_words("too far right", "a la derecha") if delta_pos.y > 0 else _words("too far left", "a la izquierda"))
	if _missed and delta_pos.x >= 0.0:
		prompt = _words("Missed gate · Return across the line and retry", "Puerta fallida · Regresa y vuelve a cruzar")
	var angle := roundi(rad_to_deg(wrapf(target - yaw, -PI, PI)))
	var bearing := _words("Straight", "Recto")
	if absi(angle) > 5:
		bearing = (_words("Right", "Derecha") if angle > 0 else _words("Left", "Izquierda")) + " %d°" % absi(angle)
	elif stage == Stage.STOP and absf(delta_pos.y) + _extent(yaw) > BOX_HALF_M:
		bearing = _words("Realign", "Alinea")
	if _stopped_ticks > 0:
		bearing = _words("Hold", "Mantén") + " %.1f s" % (_stopped_ticks * Session.DT)
	_guide.text = "%d/6   %s\n%s   ·   %s" % [stage + 1, prompt, bearing, detail]


func _build_guide() -> void:
	_es = TranslationServer.get_locale().begins_with("es")
	_layer = CanvasLayer.new()
	add_child(_layer)
	_layer.visible = is_visible_in_tree()
	visibility_changed.connect(func(): _layer.visible = is_visible_in_tree())
	_guide = Label.new()
	_guide.name = "PrecisionGuide"
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guide.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_guide.add_theme_font_size_override("font_size", 17)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10202cdd")
	style.border_color = Color("ffbd32")
	style.border_width_left = 4
	style.set_corner_radius_all(6)
	_guide.add_theme_stylebox_override("normal", style)
	_layer.add_child(_guide)
	_guide.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_guide.offset_left = -278
	_guide.offset_right = 278
	_guide.offset_top = 74
	_guide.offset_bottom = 132


func _paint(color: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	return paint


func _point(p: Vector2) -> Vector3:
	var n := _north + p.x * cos(_heading) - p.y * sin(_heading)
	var e := _east + p.x * sin(_heading) + p.y * cos(_heading)
	return Frames.ned_to_render([n, e, -float(_road.call(n, e).height_m) - 0.011])


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(vertex)


func _line(st: SurfaceTool, a: Vector2, b: Vector2) -> void:
	var width := (b - a).orthogonal().normalized() * 0.018
	var count := ceili(a.distance_to(b) / 0.18)
	for i in count:
		var start := a.lerp(b, float(i) / count)
		var end := a.lerp(b, float(i + 1) / count)
		_quad(st, _point(start - width), _point(end - width), _point(end + width), _point(start + width))


# Each marker uses one draw. The lines conform to the sampled approach. Uprights
# mark the active crossing at chassis height without introducing physical walls.
func _build_marker(index: int) -> void:
	var centre: Vector2 = GOALS[index]
	var forward := Vector2(0, -1) if index == Stage.REVERSE else Vector2(1, 0)
	var across := Vector2(-forward.y, forward.x)
	var box := index == Stage.PIVOT or index == Stage.STOP
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	if box:
		for sign_value: float in [-1.0, 1.0]:
			var side := centre + across * BOX_HALF_M * sign_value
			_line(st, side - forward * BOX_HALF_M, side + forward * BOX_HALF_M)
			side = centre + forward * BOX_HALF_M * sign_value
			_line(st, side - across * BOX_HALF_M, side + across * BOX_HALF_M)
		if index == Stage.PIVOT:
			for sign_value: float in [-1.0, 1.0]:
				_line(st, centre + across * 0.37, centre + across * 0.26 + forward * 0.08 * sign_value)
	else:
		_line(st, centre - across * GATE_HALF_M, centre + across * GATE_HALF_M)
		for sign_value: float in [-1.0, 1.0]:
			st.set_color(Color.WHITE)
			_line(st, centre - forward * 0.06, centre - forward * 0.19 + across * 0.14 * sign_value)
			var base := _point(centre + across * (GATE_HALF_M + 0.025) * sign_value)
			for axis: Vector2 in [across, forward]:
				var direction := axis.rotated(_heading)
				var half := Vector3(direction.y, 0, -direction.x) * 0.025
				for band in 3:
					st.set_color(Color("293642") if band == 1 else Color.WHITE)
					var low := base + Vector3.UP * band * 0.08
					var high := low + Vector3.UP * 0.08
					_quad(st, low - half, low + half, high + half, high - half)
	var marker := MeshInstance3D.new()
	marker.name = "TrailMarker%d" % (index + 1)
	marker.mesh = st.commit()
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	_markers.append(marker)
