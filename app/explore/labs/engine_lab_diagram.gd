## XPL-06 / XPL-07: the engine lab's panel diagrams, drawn from the lab's state (no frame time).
## "cycle": a cylinder section, the port-timing wheel and the pressure strip; "ignition": the CDI chain and the
## advance curve; "carburettor": the WJ-71's air bore, butterflies, venturi, circuits, pump and metering side.
## Port heights, timings, venturi profile and butterfly angles are measured; pressures, flows and mixture are the
## lab's illustrative bench (engine_lab_model.gd).
extends Control

const Model := preload("res://explore/labs/engine_lab_model.gd")

const INK := Color(0.86, 0.88, 0.92)
const DIM := Color(0.55, 0.58, 0.64)
const METAL := Color(0.42, 0.45, 0.5)
const METAL_LIGHT := Color(0.68, 0.7, 0.74)
const EXHAUST := Color(1.0, 0.5, 0.18)
const TRANSFER := Color(0.3, 0.75, 1.0)
const REED := Color(0.45, 0.9, 0.5)
const BURN := Color(1.0, 0.35, 0.2)
const SPARK := Color(1.0, 0.95, 0.4)
const FUEL := Color(1.0, 0.72, 0.15)
const AIR := Color(0.8, 0.88, 1.0)
const FRESH := Color(0.25, 0.72, 1.0)
const BURNT := Color(0.42, 0.36, 0.32)
const PANEL := Color(0.12, 0.13, 0.16)

const W := 480.0 # the diagrams are laid out on a W x H canvas, scaled to the panel's width
const H := 336.0

var lab: Object # engine_lab.gd
var mode := "cycle"
var _font: Font


func _ready() -> void:
	_font = get_theme_default_font()
	clip_contents = true
	resized.connect(func() -> void: custom_minimum_size.y = H * minf(size.x / W, 1.25))


func _text(position: Vector2, text: String, color := INK, size := 13, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	if _font == null:
		_font = get_theme_default_font()
	draw_string(_font, position, text, align, width, size, color)


func _box(rect: Rect2, title: String, lit: float, accent: Color, sub := "") -> void:
	draw_rect(rect, PANEL.lerp(accent.darkened(0.55), clampf(lit, 0.0, 1.0) * 0.6))
	draw_rect(rect, DIM.lerp(accent, clampf(lit, 0.0, 1.0)), false, 1.5 + 1.5 * lit)
	_text(rect.position + Vector2(6, 17), title, INK if lit > 0.3 else METAL_LIGHT, 13, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8)
	if not sub.is_empty():
		_text(rect.position + Vector2(6, 33), sub, DIM, 11, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8)


func _arrow(from: Vector2, to: Vector2, color: Color, width := 2.0) -> void:
	draw_line(from, to, color, width, true)
	var direction := (to - from).normalized()
	var normal := Vector2(-direction.y, direction.x)
	draw_colored_polygon(PackedVector2Array([to, to - direction * 8.0 + normal * 4.5, to - direction * 8.0 - normal * 4.5]), color)


func _draw() -> void:
	if lab == null or lab.op.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.11))
	var fit := minf(size.x / W, 1.25)
	draw_set_transform(Vector2((size.x - W * fit) * 0.5, 0.0), 0.0, Vector2(fit, fit))
	match mode:
		"ignition":
			_draw_ignition()
		"carburettor":
			_draw_carburettor()
		_:
			_draw_cycle()


# --- Cycle -----------------------------------------------------------------------------------------------------

func _draw_cycle() -> void:
	var model: Model = lab.model
	var op: Dictionary = lab.op
	var theta: float = lab.theta
	var k := 1650.0
	var cx := 72.0
	var y0 := 222.0
	var y := func(u: float) -> float: return y0 - u * k
	var hw: float = model.bore * 0.5 * k
	var head: float = model.head
	var p_cc := Model.sample(op.p_cc, theta)
	var p_cyl := Model.sample(op.p_cyl, theta)
	# Crankcase, tinted by its pressure.
	var tint := Color(1.0, 0.35, 0.25) if p_cc > 1.0 else Color(0.3, 0.6, 1.0)
	draw_circle(Vector2(cx, y0), 46.0, PANEL.lerp(tint, clampf(absf(p_cc - 1.0) * 1.6, 0.05, 0.6)))
	draw_arc(Vector2(cx, y0), 46.0, 0.0, TAU, 48, METAL, 3.0)
	# Transfer duct, outside the left wall, from the crankcase to its window.
	var t_top: float = y.call(model.transfer_top)
	var t_bottom: float = y.call(model.transfer_bottom)
	var duct := PackedVector2Array([Vector2(cx - hw - 18, y0 - 30), Vector2(cx - hw - 18, t_top),
		Vector2(cx - hw, t_top), Vector2(cx - hw, t_bottom), Vector2(cx - hw - 8, t_bottom), Vector2(cx - hw - 8, y0 - 30)])
	var t_open: float = model.transfer_open(theta)
	draw_colored_polygon(duct, PANEL.lerp(TRANSFER, 0.25 + 0.5 * t_open))
	# Cylinder contents above the crown.
	var crown: float = model.crown_u(theta)
	var gas := _gas_color(theta, op)
	draw_rect(Rect2(cx - hw, y.call(head), 2.0 * hw, y.call(crown) - y.call(head)), gas)
	var since_fire := fposmod(theta - float(op.fire), 360.0)
	if since_fire < 180.0:
		var burned := Model.wiebe(theta, float(op.fire), Model.BURN)
		var flame_r: float = pow(burned, 1.0 / 3.0) * (y.call(crown) - y.call(head) + hw)
		var heat := exp(-since_fire / 45.0)
		if burned > 0.0:
			draw_circle(Vector2(cx, y.call(head)), minf(flame_r, 120.0), Color(_flame_color(heat), 0.55 * heat + 0.1))
	# Walls with the port windows cut in.
	var e_top: float = y.call(model.exhaust_top)
	var e_bottom: float = y.call(model.exhaust_bottom)
	var base: float = y.call(0.035)
	var wall := 9.0
	draw_rect(Rect2(cx - hw - wall, y.call(head) - 12, 2.0 * hw + 2.0 * wall, 12), METAL) # head
	draw_rect(Rect2(cx - hw - wall, y.call(head), wall, t_top - y.call(head)), METAL)
	draw_rect(Rect2(cx - hw - wall, t_bottom, wall - 8, base - t_bottom), METAL)
	draw_rect(Rect2(cx + hw, y.call(head), wall, e_top - y.call(head)), METAL)
	draw_rect(Rect2(cx + hw, e_bottom, wall, base - e_bottom), METAL)
	# Exhaust duct to the muffler.
	var e_open: float = model.exhaust_open(theta)
	draw_rect(Rect2(cx + hw + wall, e_top, 26, e_bottom - e_top), PANEL.lerp(EXHAUST, 0.25 + 0.55 * e_open))
	draw_line(Vector2(cx + hw + wall, e_top), Vector2(cx + hw + wall + 26, e_top), METAL, 2.0)
	draw_line(Vector2(cx + hw + wall, e_bottom), Vector2(cx + hw + wall + 26, e_bottom), METAL, 2.0)
	# Spark plug and its spark.
	draw_rect(Rect2(cx - 5, y.call(head) - 26, 10, 14), METAL_LIGHT)
	if lab.spark_active:
		_star(Vector2(cx, y.call(head) - 2), 9.0, SPARK)
	# Piston, rod and crank.
	var link: Array = model.linkage(theta)
	var pin := Vector2(cx, y.call(link[0]))
	var crank_pin := Vector2(cx + float(link[1]) * k, y0 - float(link[2]) * k)
	draw_rect(Rect2(cx - hw + 1, y.call(crown), 2.0 * hw - 2, 44), METAL_LIGHT)
	draw_line(Vector2(cx - hw + 1, y.call(crown) + 5), Vector2(cx + hw - 1, y.call(crown) + 5), METAL, 1.5)
	draw_circle(Vector2(cx, y0), float(model.radius) * k + 7.0, METAL)
	draw_line(pin, crank_pin, METAL_LIGHT.darkened(0.1), 7.0, true)
	draw_circle(pin, 4.0, METAL)
	draw_circle(crank_pin, 5.0, INK)
	# Reed valve under the crankcase.
	var reed: float = model.reed_open(theta, float(op.throttle))
	var ry := y0 + 46.0
	draw_rect(Rect2(cx - 22, ry, 44, 8), METAL)
	var lift := reed * 0.9
	draw_line(Vector2(cx - 18, ry), Vector2(cx - 18 + 16 * cos(lift), ry - 16 * sin(lift)), REED, 3.0)
	draw_line(Vector2(cx + 18, ry), Vector2(cx + 18 - 16 * cos(lift), ry - 16 * sin(lift)), REED, 3.0)
	# Flow arrows.
	if reed > 0.05:
		_arrow(Vector2(cx, ry + 26), Vector2(cx, ry - 8), REED, 2.0 + 3.0 * reed)
	if t_open > 0.01 and p_cc > p_cyl - 0.05:
		_arrow(Vector2(cx - hw - 4, (t_top + t_bottom) * 0.5), Vector2(cx - hw + 22, t_top - 22), TRANSFER, 2.0 + 3.0 * t_open)
	if e_open > 0.01:
		_arrow(Vector2(cx + hw - 6, (e_top + e_bottom) * 0.5 - 6), Vector2(cx + hw + wall + 30, (e_top + e_bottom) * 0.5), EXHAUST, 2.0 + 3.0 * e_open)
	_text(Vector2(cx + hw + wall + 2, e_bottom + 14), "Exhaust", EXHAUST, 11)
	_text(Vector2(2, y0 - 50), "Transfer", TRANSFER, 11)
	_text(Vector2(cx + 26, ry + 12), "Reed", REED, 11)
	_text(Vector2(cx - 20, y0 + 4), "", DIM, 11)
	_draw_wheel(Vector2(250, 112), 82.0)
	_draw_values(Vector2(348, 18))
	_draw_strip(Rect2(4, 270, W - 8, H - 274))


static func _flame_color(heat: float) -> Color:
	return BURNT.lerp(Color(1.0, 0.62, 0.18), clampf(heat, 0.0, 1.0))


func _gas_color(theta: float, op: Dictionary) -> Color:
	var model: Model = lab.model
	var since_to := fposmod(theta - model.to, 360.0)
	var ratio: float = op.delivery_ratio
	var purity := clampf(0.3 + 0.75 * ratio, 0.0, 1.0)
	var fresh := purity * 0.85
	if since_to <= model.ec - model.to:
		fresh = purity * Model.cumulative_at(lab.effects.transfer_cumulative, theta) * 0.85
	elif fposmod(theta - float(op.fire), 360.0) < 180.0:
		fresh = 0.0
	return BURNT.lerp(FRESH, fresh).darkened(0.1)


func _star(centre: Vector2, radius: float, color: Color) -> void:
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		draw_line(centre, centre + Vector2(cos(a), sin(a)) * radius, color, 2.0, true)
	draw_circle(centre, radius * 0.35, Color.WHITE)


func _wheel_angle(theta: float) -> float:
	return -PI * 0.5 + deg_to_rad(theta) # TDC at the top, turning clockwise on screen


func _draw_wheel(centre: Vector2, radius: float) -> void:
	var model: Model = lab.model
	var op: Dictionary = lab.op
	var theta: float = lab.theta
	draw_circle(centre, radius + 4, Color(0.1, 0.11, 0.14))
	draw_arc(centre, radius + 4, 0.0, TAU, 64, METAL, 1.0)
	var rings := [[model.eo, model.ec, radius - 4, EXHAUST], [model.to, model.tc, radius - 14, TRANSFER],
		[180.0, 360.0, radius - 24, REED], [float(op.fire), float(op.fire) + Model.BURN, radius - 34, BURN]]
	for ring: Array in rings:
		var open := false
		var a0: float = ring[0]
		var a1: float = ring[1]
		var span := fposmod(a1 - a0, 360.0)
		open = fposmod(theta - a0, 360.0) <= span
		var color: Color = ring[3]
		draw_arc(centre, ring[2], _wheel_angle(a0), _wheel_angle(a0 + span), 40, color if open else color.darkened(0.45), 7.0 if open else 5.0, true)
	for mark: Array in [[0.0, "TDC"], [180.0, "BDC"]]:
		var a := _wheel_angle(mark[0])
		draw_line(centre + Vector2(cos(a), sin(a)) * (radius - 40), centre + Vector2(cos(a), sin(a)) * (radius + 4), DIM, 1.0)
		var label_pos := centre + Vector2(cos(a), sin(a)) * (radius + 14) + Vector2(-13, 5)
		_text(label_pos, mark[1], DIM, 11)
	# Trigger (white) and firing (yellow) marks.
	var trigger_a := _wheel_angle(model.trigger)
	draw_line(centre + Vector2(cos(trigger_a), sin(trigger_a)) * (radius - 2), centre + Vector2(cos(trigger_a), sin(trigger_a)) * (radius + 8), INK, 2.0)
	var fire_a := _wheel_angle(float(op.fire))
	draw_circle(centre + Vector2(cos(fire_a), sin(fire_a)) * (radius + 6), 4.0, SPARK)
	# The crank pointer.
	var a := _wheel_angle(theta)
	draw_line(centre, centre + Vector2(cos(a), sin(a)) * (radius + 2), INK, 2.5, true)
	draw_circle(centre, 4.0, INK)
	_text(centre + Vector2(-40, 5), "%d°" % int(round(theta)), INK, 15, HORIZONTAL_ALIGNMENT_CENTER, 80)


func _draw_values(origin: Vector2) -> void:
	var model: Model = lab.model
	var op: Dictionary = lab.op
	var theta: float = lab.theta
	var lines: Array = []
	var before := 360.0 - theta
	lines.append(["%d° after TDC" % int(round(theta)) if theta <= 180.0 else "%d° before TDC" % int(round(before)), INK])
	lines.append(["Piston %.1f mm down" % (model.travel(theta) * 1000.0), INK])
	lines.append(["Cylinder %.1f bar" % Model.sample(op.p_cyl, theta), BURN])
	lines.append(["Crankcase %+.2f bar" % (Model.sample(op.p_cc, theta) - 1.0), TRANSFER])
	var e: float = model.exhaust_open(theta)
	var t: float = model.transfer_open(theta)
	var r: float = model.reed_open(theta, float(op.throttle))
	lines.append(["Exhaust " + ("%d %% open" % int(e * 100.0) if e > 0.0 else "shut"), EXHAUST if e > 0.0 else DIM])
	lines.append(["Transfers " + ("%d %% open" % int(t * 100.0) if t > 0.0 else "shut"), TRANSFER if t > 0.0 else DIM])
	lines.append(["Reed " + ("open" if r > 0.02 else "shut"), REED if r > 0.02 else DIM])
	lines.append(["Spark %d° BTDC" % int(round(op.advance)), SPARK])
	for i in lines.size():
		_text(origin + Vector2(0, i * 19), lines[i][0], lines[i][1], 13)
	_text(origin + Vector2(0, lines.size() * 19 + 6), "Ports measured", DIM, 11)
	_text(origin + Vector2(0, lines.size() * 19 + 20), "Pressures illustrative", DIM, 11)


func _draw_strip(rect: Rect2) -> void:
	var model: Model = lab.model
	var op: Dictionary = lab.op
	draw_rect(rect, Color(0.1, 0.11, 0.14))
	var x := func(theta: float) -> float: return rect.position.x + rect.size.x * theta / 360.0
	# Port-open bands.
	draw_rect(Rect2(x.call(model.eo), rect.position.y, x.call(model.ec) - x.call(model.eo), 4), EXHAUST.darkened(0.2))
	draw_rect(Rect2(x.call(model.to), rect.position.y + 4, x.call(model.tc) - x.call(model.to), 4), TRANSFER.darkened(0.2))
	draw_rect(Rect2(x.call(180.0), rect.position.y + 8, x.call(360.0) - x.call(180.0), 4), REED.darkened(0.3))
	var cylinder := PackedVector2Array()
	var crank := PackedVector2Array()
	var bottom := rect.end.y - 12.0
	var height := rect.size.y - 26.0
	for i in range(0, 361, 3):
		var theta := float(i)
		cylinder.append(Vector2(x.call(theta), bottom - height * clampf(Model.sample(op.p_cyl, theta) / 50.0, 0.0, 1.0)))
		crank.append(Vector2(x.call(theta), bottom - height * clampf((Model.sample(op.p_cc, theta) - 0.6) / 0.8, 0.0, 1.0)))
	draw_polyline(cylinder, BURN, 2.0, true)
	draw_polyline(crank, TRANSFER, 1.5, true)
	var cursor: float = x.call(lab.theta)
	draw_line(Vector2(cursor, rect.position.y), Vector2(cursor, rect.end.y), INK, 1.5)
	draw_line(Vector2(x.call(float(op.fire)), rect.position.y + 12), Vector2(x.call(float(op.fire)), rect.end.y - 12), SPARK, 1.0)
	_text(Vector2(rect.position.x + 2, rect.end.y - 1), "TDC", DIM, 10)
	_text(Vector2(x.call(180.0) - 10, rect.end.y - 1), "BDC", DIM, 10)
	_text(Vector2(rect.end.x - 22, rect.end.y - 1), "TDC", DIM, 10)
	_text(Vector2(rect.position.x + 60, rect.end.y - 1), "Cylinder 0–50 bar", BURN, 10)
	_text(Vector2(x.call(180.0) + 40, rect.end.y - 1), "Crankcase 0.6–1.4 bar", TRANSFER, 10)


# --- Ignition --------------------------------------------------------------------------------------------------

func _draw_ignition() -> void:
	var model: Model = lab.model
	var op: Dictionary = lab.op
	var theta: float = lab.theta
	var cdi: Dictionary = lab.state.get("cdi", {})
	var stage := str(cdi.get("id", ""))
	var near := 1.0 - clampf(absf(Model.angle_delta(theta, model.trigger)) / 25.0, 0.0, 1.0)
	var since_trigger := fposmod(theta - model.trigger, 360.0)
	var sensed := 1.0 if since_trigger < 6.0 else 0.0
	var firing := 1.0 if lab.spark_active else 0.0
	var charge := float(cdi.get("charge", 1.0))
	_box(Rect2(8, 6, 150, 46), "Flywheel magnet", near, SPARK, "on the crank, front")
	_box(Rect2(186, 6, 140, 46), "Hall sensor", maxf(sensed, near * 0.5), SPARK, "switches as it passes")
	_arrow(Vector2(158, 29), Vector2(184, 29), SPARK if near > 0.5 else DIM)
	_arrow(Vector2(256, 52), Vector2(256, 76), SPARK if sensed > 0.0 else DIM)
	var cdi_rect := Rect2(8, 78, W - 16, 104)
	draw_rect(cdi_rect, Color(0.1, 0.11, 0.14))
	draw_rect(cdi_rect, DIM, false, 1.0)
	_text(cdi_rect.position + Vector2(6, 15), "CDI module · battery 6–12 V", DIM, 11)
	var charging := 1.0 if stage == "charging" else 0.0
	_box(Rect2(16, 100, 98, 46), "Step-up", charging, REED, "to ~300 V")
	_box(Rect2(126, 100, 104, 46), "Capacitor", charge * 0.6 + firing * 0.4, FUEL, "stores the spark")
	draw_rect(Rect2(132, 150, 92 * charge, 7), FUEL)
	draw_rect(Rect2(132, 150, 92, 7), DIM, false, 1.0)
	var delay := 1.0 if stage == "delay" else 0.0
	_box(Rect2(242, 100, 96, 46), "Switch", maxf(firing, delay * 0.5), SPARK, "timed by rpm")
	_box(Rect2(350, 100, W - 366, 46), "Coil", firing, SPARK, "10–25 kV out")
	for xs: Array in [[114, 126], [230, 242], [338, 350]]:
		_arrow(Vector2(xs[0], 123), Vector2(xs[1], 123), SPARK if firing > 0.0 else DIM, 1.5)
	_text(Vector2(16, 174), "Advance %d° BTDC at %d rpm · " % [int(round(op.advance)), int(op.rpm)] + str(cdi.get("title", "")), INK, 12)
	_arrow(Vector2(W * 0.5, 182), Vector2(W * 0.5, 196), SPARK if firing > 0.0 else DIM)
	_box(Rect2(8, 196, 150, 40), "HT lead, left", firing, SPARK)
	_box(Rect2(W - 158, 196, 150, 40), "HT lead, right", firing, SPARK)
	_box(Rect2(170, 196, W - 340, 40), "Both plugs", firing, SPARK, "fire together")
	if firing > 0.0:
		_star(Vector2(W * 0.5 + 50, 212), 9.0, SPARK)
		_star(Vector2(W * 0.5 + 72, 222), 9.0, SPARK)
	# Advance curve.
	var rect := Rect2(36, 246, W - 48, H - 264)
	draw_rect(rect, Color(0.1, 0.11, 0.14))
	var points := PackedVector2Array()
	for i in 46:
		var rpm := 200.0 * i
		points.append(Vector2(rect.position.x + rect.size.x * rpm / 9000.0, rect.end.y - rect.size.y * model.advance(rpm) / 32.0))
	draw_polyline(points, SPARK, 2.0, true)
	var here := Vector2(rect.position.x + rect.size.x * float(op.rpm) / 9000.0, rect.end.y - rect.size.y * float(op.advance) / 32.0)
	draw_circle(here, 5.0, INK)
	_text(Vector2(4, rect.position.y + 10), "30°", DIM, 10)
	_text(Vector2(4, rect.end.y), "0°", DIM, 10)
	_text(Vector2(rect.position.x, H - 2), "0", DIM, 10)
	_text(Vector2(rect.end.x - 60, H - 2), "9000 rpm", DIM, 10)
	_text(Vector2(rect.position.x + 50, H - 2), "Advance curve (typical RC CDI; illustrative)", DIM, 10)


# --- Carburettor -----------------------------------------------------------------------------------------------

func _draw_carburettor() -> void:
	var model: Model = lab.model
	var op: Dictionary = lab.op
	var theta: float = lab.theta
	var carb: Dictionary = model.data.get("carburettor", {})
	var profile: Array = carb.get("profile", [])
	var cx := 226.0
	var y_of := func(model_y: float) -> float: return 318.0 - (model_y + 0.104) * 4600.0
	var w := 3000.0
	# The bore from the measured diameter profile; air enters at the bottom and leaves at the top for the reed.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for row: Array in profile:
		var yy: float = y_of.call(float(row[0]))
		left.append(Vector2(cx - float(row[1]) * 0.5 * w, yy))
		right.append(Vector2(cx + float(row[1]) * 0.5 * w, yy))
	if left.size() > 1:
		var bore := left.duplicate()
		for i in range(right.size() - 1, -1, -1):
			bore.append(right[i])
		draw_colored_polygon(bore, Color(0.14, 0.17, 0.22))
		draw_polyline(left, METAL_LIGHT, 3.0, true)
		draw_polyline(right, METAL_LIGHT, 3.0, true)
	_text(Vector2(cx - 60, 26), "to the reed valve", DIM, 10, HORIZONTAL_ALIGNMENT_CENTER, 120)
	_text(Vector2(cx - 40, 334), "air in", DIM, 10, HORIZONTAL_ALIGNMENT_CENTER, 80)
	var share: float = op.main_share
	# Air parcels rising through the bore; they turn to mixture past the main nozzle.
	var advance := 0.5 + 1.2 * float(op.delivery_ratio)
	var shift := advance * Model.cumulative_at(lab.air_cumulative, theta)
	var top_y: float = y_of.call(-0.045)
	for i in 40:
		var s := fposmod(float(i) / 40.0 + shift, 1.0)
		var yy := lerpf(322.0, top_y, s)
		var model_y := -0.104 + (318.0 - yy) / 4600.0
		var half := _half_width(profile, model_y) * w
		var x := cx + (fposmod(float(i) * 0.618, 1.0) * 1.6 - 0.8) * half
		draw_circle(Vector2(x, yy), 2.2, Color(AIR if model_y < -0.0811 else FRESH, 0.85))
	# Choke and throttle butterflies at the file's shaft angles (90 deg: edge-on to the air, open).
	for spec: Array in [[float(carb.get("choke_y", -0.0897)), float(op.choke_deg), "Choke"],
			[float(carb.get("throttle_y", -0.066)), float(op.plate_deg), "Throttle"]]:
		var yy: float = y_of.call(spec[0])
		var half := _half_width(profile, spec[0]) * w
		var a := deg_to_rad(spec[1])
		var d := Vector2(cos(a), -sin(a)) * half
		draw_line(Vector2(cx, yy) - d, Vector2(cx, yy) + d, INK, 4.0, true)
		draw_circle(Vector2(cx, yy), 3.0, METAL)
		_text(Vector2(cx - half - 50, yy + 4), spec[2], DIM, 11)
	var venturi_y := float(carb.get("venturi", {}).get("y", -0.08)) if carb.get("venturi") is Dictionary else -0.08
	var vhalf := _half_width(profile, venturi_y) * w
	_text(Vector2(cx - vhalf - 50, y_of.call(venturi_y) + 16), "Venturi", DIM, 11)
	# Main nozzle in the venturi, fed through the H needle.
	var nozzle_y: float = y_of.call(-0.0811)
	var nhalf := _half_width(profile, -0.0811) * w
	draw_rect(Rect2(cx + nhalf - 9, nozzle_y - 2, 11, 4), FUEL if share > 0.02 else METAL)
	if share > 0.02:
		for i in 6:
			var s := fposmod(float(i) / 6.0 + shift * 2.0, 1.0)
			draw_circle(Vector2(cx + nhalf - 11 - s * 24.0, nozzle_y - s * 46.0), 2.2 * (1.0 - s * 0.6), Color(FUEL, clampf(share * 1.5, 0.0, 1.0)))
	# Idle ports beside the throttle plate: the primary behind it, two progression ports ahead of it.
	var throttle_y := float(carb.get("throttle_y", -0.066))
	var ty: float = y_of.call(throttle_y)
	var thalf := _half_width(profile, throttle_y) * w
	var idle_on := 1.0 - share
	for dy: float in [-12.0, 7.0, 14.0]:
		draw_circle(Vector2(cx + thalf, ty + dy), 3.0, FUEL if idle_on > 0.05 else METAL)
	if idle_on > 0.05:
		for i in 4:
			var s := fposmod(float(i) / 4.0 + shift * 2.0, 1.0)
			draw_circle(Vector2(cx + thalf - 4 - s * 18.0, ty - 12 - s * 30.0), 1.8, Color(FUEL, clampf(idle_on * 1.5, 0.0, 1.0)))
	# Metering side (right): chamber over a diaphragm with air below; lever, inlet needle; H and L needles.
	var demand := 0.4 + 0.6 * Model.sample(op.reed_flow, theta) / maxf(_peak(op.reed_flow), 1e-6)
	var chamber := Rect2(318, 252, 150, 46)
	draw_rect(chamber, Color(FUEL, 0.18))
	draw_rect(chamber, METAL_LIGHT, false, 2.0)
	var diaphragm_y := chamber.end.y - 3.0 - 7.0 * demand
	draw_line(Vector2(chamber.position.x, diaphragm_y), Vector2(chamber.end.x, diaphragm_y), REED, 3.0)
	_text(Vector2(chamber.position.x, chamber.end.y + 14), "Metering diaphragm, air below", DIM, 10)
	var needle_x := chamber.position.x + 18
	var lift := 2.0 + 5.0 * demand
	var pivot := Vector2(chamber.position.x + 74, chamber.position.y + 24)
	draw_line(Vector2(needle_x, chamber.position.y + 20 - lift), Vector2(chamber.position.x + 126, diaphragm_y - 2), METAL_LIGHT, 2.5)
	draw_circle(pivot, 3.0, INK)
	draw_line(Vector2(needle_x, chamber.position.y - 14 - lift), Vector2(needle_x, chamber.position.y + 18 - lift), INK, 3.0)
	_text(Vector2(pivot.x - 6, pivot.y - 6), "lever", DIM, 10)
	_text(Vector2(needle_x + 6, chamber.position.y - 4), "inlet needle", DIM, 10)
	var h_x := chamber.position.x + 64.0
	var l_x := chamber.position.x + 134.0
	draw_polyline(PackedVector2Array([Vector2(h_x, chamber.position.y), Vector2(h_x, nozzle_y), Vector2(cx + nhalf + 2, nozzle_y)]), Color(FUEL, 0.3 + 0.6 * share), 3.0)
	draw_polyline(PackedVector2Array([Vector2(l_x, chamber.position.y), Vector2(l_x, ty - 12), Vector2(cx + thalf + 2, ty - 12)]), Color(FUEL, 0.3 + 0.6 * idle_on), 3.0)
	_needle(Vector2(h_x, nozzle_y + 14.0), "H %.2f" % lab.needle_high, clampf(lab.needle_high / 3.0, 0.0, 1.0))
	_needle(Vector2(l_x, (chamber.position.y + ty) * 0.5), "L %.2f" % lab.needle_low, clampf(lab.needle_low / 3.0, 0.0, 1.0))
	_text(Vector2(h_x - 30, nozzle_y - 6), "main nozzle", DIM, 10)
	_text(Vector2(l_x - 50, ty - 18), "idle ports", DIM, 10)
	# Pump side (left): impulse chamber over the diaphragm, fuel chamber with flap valves under it.
	var p := Model.sample(op.p_cc, theta) - 1.0
	var pulse := Color(1.0, 0.4, 0.3) if p > 0.0 else Color(0.35, 0.65, 1.0)
	var pump := Rect2(14, 214, 110, 56)
	draw_rect(pump, Color(0.1, 0.11, 0.14))
	draw_rect(pump, METAL_LIGHT, false, 2.0)
	var mid := pump.position.y + pump.size.y * 0.5 + clampf(p * 34.0, -12.0, 12.0)
	draw_colored_polygon(PackedVector2Array([pump.position + Vector2(2, 2), Vector2(pump.end.x - 2, pump.position.y + 2), Vector2(pump.end.x - 2, mid), Vector2(pump.position.x + 2, mid)]), Color(pulse, 0.35))
	draw_colored_polygon(PackedVector2Array([Vector2(pump.position.x + 2, mid), Vector2(pump.end.x - 2, mid), pump.end - Vector2(2, 2), Vector2(pump.position.x + 2, pump.end.y - 2)]), Color(FUEL, 0.35))
	draw_line(Vector2(pump.position.x, mid), Vector2(pump.end.x, mid), REED, 3.0)
	draw_line(Vector2(pump.position.x + 55, pump.position.y), Vector2(pump.position.x + 55, pump.position.y - 18), pulse, 3.0)
	_text(Vector2(pump.position.x, pump.position.y - 22), "Pump · crankcase %+.2f bar" % p, pulse, 11)
	var sucking := p < 0.0
	_arrow(Vector2(pump.position.x + 18, pump.end.y + 30), Vector2(pump.position.x + 18, pump.end.y + 2), FUEL if sucking else DIM, 2.0)
	_text(Vector2(pump.position.x + 24, pump.end.y + 26), "tank", DIM, 10)
	_arrow(Vector2(pump.end.x - 18, pump.end.y - 2), Vector2(pump.end.x - 18, pump.end.y + 26), FUEL if not sucking else DIM, 2.0)
	draw_polyline(PackedVector2Array([Vector2(pump.end.x - 18, pump.end.y + 26), Vector2(pump.end.x - 18, 330), Vector2(296, 330), Vector2(296, chamber.position.y - 14 - lift), Vector2(needle_x, chamber.position.y - 14 - lift)]), Color(FUEL, 0.45), 2.0)
	# Readout and mixture (top left).
	var circuit: String = {"idle": "idle ports", "idle_main": "idle ports + main jet", "main": "main jet"}.get(str(op.circuit), "")
	var lines := [
		["Throttle %d %% · plate %d°" % [int(round(float(op.throttle) * 100.0)), int(round(op.plate_deg))], INK],
		["Choke " + ("open" if op.choke < 0.05 else "%d %% closed" % int(round(float(op.choke) * 100.0))), INK],
		["Engine about %d rpm" % int(op.rpm), INK],
		["Venturi air %.0f m/s" % op.venturi_speed, AIR],
		["Suction at jet %.2f kPa" % op.nozzle_dp, AIR],
		["Fuel: " + circuit, FUEL],
	]
	for i in lines.size():
		_text(Vector2(8, 16 + i * 17), lines[i][0], lines[i][1], 12)
	_mixture_bar(Rect2(8, 118, 130, 30), float(op.afr))


func _needle(position: Vector2, label: String, open: float) -> void:
	draw_line(position + Vector2(-14, 0), position + Vector2(10, 0), METAL_LIGHT, 4.0)
	draw_colored_polygon(PackedVector2Array([position + Vector2(10, -3), position + Vector2(10, 3), position + Vector2(16 - 6 * open, 0)]), METAL_LIGHT)
	_text(position + Vector2(-14, 16), label, DIM, 10)


func _mixture_bar(rect: Rect2, afr: float) -> void:
	# 6:1 (very rich) .. 18:1 (lean), the two-stroke sweet spot about 12-13.5 (illustrative).
	var x := func(value: float) -> float: return rect.position.x + rect.size.x * clampf((value - 6.0) / 12.0, 0.0, 1.0)
	draw_rect(Rect2(rect.position.x, rect.position.y + 12, rect.size.x, 6), Color(0.2, 0.22, 0.26))
	draw_rect(Rect2(x.call(12.0), rect.position.y + 12, x.call(13.5) - x.call(12.0), 6), REED.darkened(0.2))
	var marker: float = x.call(afr)
	draw_colored_polygon(PackedVector2Array([Vector2(marker, rect.position.y + 10), Vector2(marker - 5, rect.position.y + 2), Vector2(marker + 5, rect.position.y + 2)]), INK)
	var verdict := "good" if afr >= 11.5 and afr <= 14.5 else ("rich" if afr < 11.5 else "lean")
	_text(Vector2(rect.position.x, rect.end.y + 2), "Mixture %.1f:1 %s" % [afr, verdict], INK if verdict == "good" else EXHAUST, 12)
	_text(Vector2(rect.position.x, rect.end.y + 16), "rich ← → lean (illustrative)", DIM, 10)


func _half_width(profile: Array, model_y: float) -> float:
	if profile.is_empty():
		return 0.01
	var best: Array = profile[0]
	for row: Array in profile:
		if absf(float(row[0]) - model_y) < absf(float(best[0]) - model_y):
			best = row
	return float(best[1]) * 0.5


static func _peak(table: PackedFloat32Array) -> float:
	var best := 0.0
	for v in table:
		best = maxf(best, v)
	return best
