## The render thread may miss physics ticks. Space each sample by its accepted
## simulation time and keep the same two-second window at any render rate.
extends Control

const WINDOW_TICKS := 480
const COLORS := [Color("79efd0"), Color("f4d183"), Color("85aaff"), Color("f29ac4")]
const STOPS := Color("d7a46f")
var samples: Array[PackedFloat64Array] = []
var ticks: Array[int] = []
var bump_m := 0.05
var droop_m := 0.07
var corners := ["FL", "FR", "RL", "RR"]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	custom_minimum_size = Vector2(336, 124)


func configure(model: Dictionary, spanish: bool) -> void:
	bump_m = model.travel_bump_m
	droop_m = model.travel_droop_m
	corners = ["DI", "DD", "TI", "TD"] if spanish else ["FL", "FR", "RL", "RR"]
	clear_history()


func observe(tick: int, travel: PackedFloat64Array) -> void:
	if not ticks.is_empty():
		if tick < ticks.back():
			clear_history()
		elif tick == ticks.back():
			return
	if travel.size() != 4:
		return
	while not ticks.is_empty() and ticks.front() < tick - WINDOW_TICKS:
		ticks.pop_front()
		samples.pop_front()
	ticks.append(tick)
	samples.append(travel.duplicate())
	queue_redraw()


func clear_history() -> void:
	samples.clear()
	ticks.clear()
	queue_redraw()


func travel_fraction(travel_m: float) -> float:
	# Keep the nominal stops inset. Beyond the elastic margin, pin the
	# trace to the edge so an overload cannot hide behind the legend.
	var pad := maxf(0.001, (bump_m + droop_m) * 0.1)
	return clampf((bump_m + pad - travel_m) / (bump_m + droop_m + 2.0 * pad), 0.0, 1.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.10, 0.11, 0.88))
	var left := 10.0
	var top := 32.0
	var height := size.y - 46.0
	var width := size.x - 2.0 * left
	var font := ThemeDB.fallback_font
	for i in 4:
		draw_string(font, Vector2(left + i * 29, 18), corners[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, COLORS[i])
	var scale_label := "−%.0f … +%.0f mm" % [droop_m * 1000.0, bump_m * 1000.0]
	draw_string(font, Vector2(133, 18), scale_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, STOPS)
	draw_string(font, Vector2(size.x - 34, 18), "2 s", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var zero := top + height * travel_fraction(0.0)
	draw_line(Vector2(left, zero), Vector2(left + width, zero), Color(0.7, 0.8, 0.8, 0.35))
	for y in [top + height * travel_fraction(bump_m), top + height * travel_fraction(-droop_m)]:
		draw_dashed_line(Vector2(left, y), Vector2(left + width, y), STOPS, 1.0, 5.0)
	if samples.size() < 2: return
	for wheel in 4:
		var points := PackedVector2Array()
		for i in samples.size():
			var age := float(ticks[-1] - ticks[i]) / WINDOW_TICKS
			points.append(Vector2(left + width * (1.0 - age), top + height * travel_fraction(samples[i][wheel])))
		draw_polyline(points, COLORS[wheel], 1.5, true)
