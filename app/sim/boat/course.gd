## Directional buoy pairs on the Club oval. N/E in metres, time in fractional 240 Hz ticks.
extends RefCounted

const Impact := preload("res://physics/boat/impact.gd")
const BUOY_RADIUS := Impact.BUOY_RADIUS
const HALF_BEAM := Impact.HALF_BEAM
const STERN := Impact.STERN
const BOW := Impact.BOW
const SEGMENTS := 8
const HALF_WIDTH := 3.0
const LAPS := 3
# Center north, east, forward unit north, east. Begin on the near straight heading east.
const RETURN_BOX := [[90.0, 125.0, 0.0, 1.0]]
const GATES := [
	[102.0, 125.0, 0.0, 1.0], [102.0, 139.0, 0.0, 1.0],
	[110.0, 147.0, 1.0, 0.0], [118.0, 139.0, 0.0, -1.0],
	[118.0, 111.0, 0.0, -1.0], [110.0, 103.0, -1.0, 0.0],
	[102.0, 111.0, 0.0, 1.0],
]

const SLALOM := [
	[110.0, 101.0, 0.0, 1.0], [113.0, 109.0, 0.0, 1.0],
	[107.0, 117.0, 0.0, 1.0], [113.0, 125.0, 0.0, 1.0],
	[107.0, 133.0, 0.0, 1.0], [113.0, 141.0, 0.0, 1.0],
	[110.0, 149.0, 0.0, 1.0],
]

var slalom := false
var next := 0
var laps := 0
var start_tick := -1.0
var finish_tick := -1.0
var invalid := false
# One-based course marker, only set by the sweep that found the strike.
var hit_gate := 0
var contact := {}


func _init(weave := false) -> void:
	slalom = weave


func gates() -> Array:
	return SLALOM if slalom else GATES


## Sweep the hull centerline with nine overlapping discs. At the buoy contact
## radius the maximum gap relative to a capsule is under 1 mm. The center of
## each disc follows a chord over one tick, including yaw and pitch.
static func _strike(a: PackedFloat64Array, b: PackedFloat64Array, n: float, e: float) -> Dictionary:
	var best := {}
	var first := INF
	var an := 1.0 - 2.0 * (a[8] * a[8] + a[9] * a[9])
	var ae := 2.0 * (a[6] * a[9] + a[7] * a[8])
	var bn := 1.0 - 2.0 * (b[8] * b[8] + b[9] * b[9])
	var be := 2.0 * (b[6] * b[9] + b[7] * b[8])
	for i in SEGMENTS + 1:
		var x := lerpf(STERN, BOW, float(i) / SEGMENTS)
		var rn := n - an * x
		var re := e - ae * x
		var dn := b[0] - a[0] + (bn - an) * x
		var de := b[1] - a[1] + (be - ae) * x
		var d2 := dn * dn + de * de
		var along := rn * dn + re * de
		var gap := rn * rn + re * re - (BUOY_RADIUS + HALF_BEAM) ** 2
		var disc := along * along - d2 * gap
		if gap > 0.0 and (along <= 0.0 or disc < 0.0):
			continue
		var t := gap / (along + sqrt(disc)) if gap > 0.0 else 0.0
		if t > 1.0 or t >= first:
			continue
		first = t
		var nn := t * dn - rn
		var ne := t * de - re
		var length := sqrt(nn * nn + ne * ne)
		nn = nn / length if length > 1e-10 else 1.0
		ne = ne / length if length > 1e-10 else 0.0
		var arm := Impact.M.q_rotate(Impact.M.q_conj(b.slice(6, 10)), Impact.M.v3(nn, ne, 0.0))
		best = {nn = nn, ne = ne, n = a[0] + n + nn * BUOY_RADIUS, e = a[1] + e + ne * BUOY_RADIUS,
				local = Impact.M.v3(x - HALF_BEAM * arm[0], -HALF_BEAM * arm[1], 0.0), part = Impact.HULL}
	return best


static func _contact(a: PackedFloat64Array, b: PackedFloat64Array, marks: Array) -> Dictionary:
	var dn := b[0] - a[0]
	var de := b[1] - a[1]
	# Reject distant buoys before testing the swept hull.
	var length_sq := dn * dn + de * de
	for index in marks.size():
		var mark: Array = marks[index]
		if absf(b[0] - mark[0]) > 3.6 + absf(dn) or absf(b[1] - mark[1]) > 3.6 + absf(de):
			continue
		for side in [-1.0, 1.0]:
			var n: float = mark[0] + side * HALF_WIDTH * mark[3] - a[0]
			var e: float = mark[1] - side * HALF_WIDTH * mark[2] - a[1]
			var s := clampf((n * dn + e * de) / length_sq, 0.0, 1.0) if length_sq > 0.0 else 0.0
			if (n - s * dn) ** 2 + (e - s * de) ** 2 > (BOW + HALF_BEAM + BUOY_RADIUS) ** 2:
				continue
			var hit := _strike(a, b, n, e)
			if not hit.is_empty():
				hit.mark = 2 * index + (1 if side < 0.0 else 2)
				return hit
	return {}


static func install_practice(model: RefCounted) -> void:
	model.state_layout_identity += "+club-return-v1"
	model.endpoint_transition = _practice.bind(model.endpoint_transition)


static func _practice(prior: Dictionary, candidate: Dictionary, context: Dictionary, plant: Callable) -> Dictionary:
	var frame: Dictionary = plant.call(prior, candidate, context)
	if frame.modes[0] == Impact.FREE:
		var hit := _contact(prior.body, frame.body, RETURN_BOX)
		if not hit.is_empty():
			Impact.strike(frame, context.tick, hit, true)
			frame.events.append({type = "boat_buoy_hit", time_s = context.time_s, mark = hit.mark})
	return frame


func observe(a: PackedFloat64Array, b: PackedFloat64Array, tick: int) -> void:
	if invalid or finish_tick >= 0.0:
		return
	var gate: Array = gates()[next]
	contact = _contact(a, b, gates())
	if not contact.is_empty():
		hit_gate = ceili(contact.mark * 0.5)
		invalid = true
		return
	var dn := b[0] - a[0]
	var de := b[1] - a[1]
	var along: float = dn * gate[2] + de * gate[3]
	var before: float = (a[0] - gate[0]) * gate[2] + (a[1] - gate[1]) * gate[3]
	if before >= 0.0 or before + along < 0.0:
		return
	var f: float = -before / along
	var lateral: float = (a[0] + f * dn - gate[0]) * gate[3] - (a[1] + f * de - gate[1]) * gate[2]
	if absf(lateral) > HALF_WIDTH:
		return
	var crossing: float = tick - 1.0 + f
	if slalom and next == SLALOM.size() - 1:
		laps = 1
		finish_tick = crossing
	elif next == 0:
		if start_tick < 0.0:
			start_tick = crossing
		else:
			laps += 1
			if laps == LAPS:
				finish_tick = crossing
	next = (next + 1) % gates().size()


func elapsed(tick: int) -> float:
	if start_tick < 0.0:
		return 0.0
	return ((finish_tick if finish_tick >= 0.0 else float(tick)) - start_tick) / 240.0


## The model owns timing alongside the boat so a refused step cannot advance a lap.
## Both courses use the timestamp slots reserved by the plant.
static func install(model: RefCounted, weave: bool) -> void:
	model.identity.course = "club-slalom-v2" if weave else "club-oval-v2"
	model.state_layout_identity += "+" + model.identity.course
	model.modes_size = 4
	model.endpoint_transition = _endpoint.bind(model.endpoint_transition, weave)
	model.state_validator = _valid.bind(model.state_validator, weave)


static func _valid(frame: Dictionary, context: Dictionary, plant: Callable, weave: bool) -> bool:
	var target := 1 if weave else LAPS
	var m: PackedInt64Array = frame.modes
	var a: PackedFloat64Array = frame.aux
	if not plant.call(frame, context) or m[1] < 0 or m[1] >= (SLALOM.size() if weave else GATES.size()) \
			or m[2] < 0 or m[2] > target or m[3] not in [0, 1] or m[3] != int(m[0] != Impact.FREE) or m[0] == Impact.RIGHTING:
		return false
	if a[3] == -1.0:
		return m[1] == 0 and m[2] == 0 and a[4] == -1.0
	if a[3] <= 0.0 or a[3] > context.tick:
		return false
	if m[2] == target:
		return a[4] > a[3] and a[4] <= context.tick and m[3] == 0 and m[1] == (0 if weave else 1)
	return a[4] == -1.0 and (not weave or m[1] > 0)


func read_frame(frame_modes: PackedInt64Array, frame_aux: PackedFloat64Array) -> void:
	next = frame_modes[1]
	laps = frame_modes[2]
	invalid = frame_modes[3] != 0
	start_tick = frame_aux[3]
	finish_tick = frame_aux[4]


static func _endpoint(prior: Dictionary, candidate: Dictionary, context: Dictionary, plant: Callable, weave: bool) -> Dictionary:
	var frame: Dictionary = plant.call(prior, candidate, context)
	if frame.modes[0] != 0:
		frame.modes[3] = 1
		return frame
	var progress := new(weave)
	progress.read_frame(frame.modes, frame.aux)
	progress.observe(prior.body, frame.body, context.tick)
	# Keep the impact pose. Cut the sampled drive just as for grounding,
	# publishing only the first strike and the gate actually touched.
	if progress.hit_gate != 0:
		Impact.strike(frame, context.tick, progress.contact, true)
		frame.events.append({type = "boat_buoy_hit", time_s = context.time_s, gate = progress.hit_gate})
	frame.modes[1] = progress.next
	frame.modes[2] = progress.laps
	frame.modes[3] = int(progress.invalid)
	frame.aux[3] = progress.start_tick
	frame.aux[4] = progress.finish_tick
	return frame
