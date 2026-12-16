extends RefCounted

## HELI-13a. Articulated HX-700 r1 laboratory geometry, nose/left/up in metres.
## Nominal pivots and lever arms from the neutral-reference and motion-source
## snapshots. Rod lengths in construction.json order. No scene dependencies.
const M := preload("res://physics/math3d.gd")
const SOURCE := "1919de349b74286bc36770ab2d7d08f743fd8a4062608d488c7e4e276103725f"
const LENGTHS := [0.046868020925181615, 0.046868020925181615, 0.04550012000582548,
	0.07350000780090953, 0.07350000780090953, 0.8100179844484681,
	0.02621850810595456, 0.01840679126077791, 0.01840679126077791]
const HORN_LIMIT := 40.0 * PI / 180.0
const COMMAND_LIMITS_DEG := [13.0, 10.0, 10.0, 20.0]
const SWASH_Y := 0.03464101615137755
const CLOSURE_M := 1.0e-10


## Intersect a circular lever with a sphere around the other end of the
## rod. (a,b) is the neutral arm, (x,y) the opposite pin relative to the
## pivot, dz its out-of-plane distance. Follow the branch nearest neutral.
static func _angle(a: float, b: float, x: float, y: float, dz: float, length: float) -> float:
	var c := a * x + b * y
	var s := a * y - b * x
	var radius := sqrt(c * c + s * s)
	var projection := 0.5 * (a * a + b * b + x * x + y * y + dz * dz - length * length)
	if not is_finite(radius) or not is_finite(projection) or absf(projection) >= radius:
		return NAN
	var center := M.atan2_(s, c)
	var span := M.acos_(projection / radius)
	var plus := wrapf(center + span, -PI, PI)
	var minus := wrapf(center - span, -PI, PI)
	return plus if absf(plus) < absf(minus) else minus


## Positive component of a rod along its slider axis.
static func _reach(length: float, x: float, y: float) -> float:
	var square := length * length - x * x - y * y
	return sqrt(square) if square > 0.0 else NAN


## Construct the tilted ring from its unit normal. Its first tangent has
## zero lateral component. The three pickup balls lie 40 mm from the mast.
static func _tangent(n: PackedFloat64Array) -> PackedFloat64Array:
	var x := M.v3(n[2], 0.0, -n[0])
	return M.scale(x, 1.0 / M.norm(x))


static func _ring(n: PackedFloat64Array, height: float) -> Array:
	var x := _tangent(n)
	var y := M.cross(n, x)
	var origin := M.v3(0.0, 0.0, height)
	var front := M.add(origin, M.scale(x, 0.020))
	return [M.add(front, M.scale(y, SWASH_Y)), M.sub(front, M.scale(y, SWASH_Y)),
		M.sub(origin, M.scale(x, 0.040))]


## Inputs are *mechanical* collective, lateral, longitudinal and tail
## setpoints in radians. Apply the source cyclic ring and virtual phase
## once. Outputs are FL, FR, rear, tail horn angles in radians.
static func targets(command: PackedFloat64Array) -> PackedFloat64Array:
	if command.size() != 4:
		return PackedFloat64Array()
	for i: int in 4:
		if not is_finite(command[i]) or absf(command[i]) > deg_to_rad(COMMAND_LIMITS_DEG[i]):
			return PackedFloat64Array()
	var lateral := M.sin_(command[1])
	var forward := M.sin_(command[2])
	var ring := M.sin_(deg_to_rad(COMMAND_LIMITS_DEG[1]))
	var scale := 0.6 * ring / maxf(ring, sqrt(lateral * lateral + forward * forward))
	var phase := deg_to_rad(53.13)
	var n := M.v3(scale * (forward * M.cos_(phase) + lateral * M.sin_(phase)),
		scale * (forward * M.sin_(phase) - lateral * M.cos_(phase)), 1.0)
	n = M.scale(n, 1.0 / M.norm(n))
	var grip := _main_grip(command[0])
	var balls := _ring(n, grip[2] - 0.008 - _reach(LENGTHS[3], grip[0] - 0.027, 0.0))
	var result := PackedFloat64Array()
	for i: int in 2:
		var ball: PackedFloat64Array = balls[i]
		var side := 1.0 if i == 0 else -1.0
		result.append(-_angle(-0.018, 0.0, ball[0] - 0.038, ball[2] - 0.2175,
			ball[1] - side * 0.0234, LENGTHS[i]))
	result.append(_angle(-0.018, 0.0, balls[2][1] - 0.018, balls[2][2] - 0.2175,
		balls[2][0] + 0.0399, LENGTHS[2]))
	var tail := _tail_grip(command[3])
	var slide := tail[1] + _reach(LENGTHS[7], tail[0] - 0.0146, 0.0) - 0.0265
	var crank := _angle(-0.014, 0.0, -0.014, slide - 0.0254, 0.0065, LENGTHS[6])
	result.append(-_angle(0.0, 0.013, -0.810 + 0.018 * M.sin_(crank), 0.0184,
		0.018 * (1.0 - M.cos_(crank)), LENGTHS[5]))
	for angle: float in result:
		if not is_finite(angle) or absf(angle) > HORN_LIMIT:
			return PackedFloat64Array()
	return result


static func _main_grip(pitch: float) -> PackedFloat64Array:
	return M.v3(0.027 * M.cos_(pitch) + 0.0005 * M.sin_(pitch), 0.036,
		0.345 + 0.027 * M.sin_(pitch) - 0.0005 * M.cos_(pitch))


static func _tail_grip(pitch: float) -> PackedFloat64Array:
	return M.v3(0.0151 * M.cos_(pitch) + 0.0081 * M.sin_(pitch),
		0.0081 * M.cos_(pitch) - 0.0151 * M.sin_(pitch), 0.0)


## Solve all three rod constraints together. The heights give the vertical
## components of the ring tangents. Iterate horizontal offsets until all
## physical distances close. Never return a partially converged plane.
static func _swash(horns: PackedFloat64Array, errors: PackedFloat64Array) -> Dictionary:
	var pins := [
		M.v3(0.038 - 0.018 * M.cos_(horns[0]), 0.0234, 0.2175 + 0.018 * M.sin_(horns[0])),
		M.v3(0.038 - 0.018 * M.cos_(horns[1]), -0.0234, 0.2175 + 0.018 * M.sin_(horns[1])),
		M.v3(-0.0399, 0.018 * (1.0 - M.cos_(horns[2])), 0.2175 - 0.018 * M.sin_(horns[2]))]
	var n := M.v3(0, 0, 1)
	var balls := _ring(n, 0.263)
	var z := M.v3(0, 0, 0)
	for iteration: int in 16:
		for i: int in 3:
			var delta := M.sub(balls[i], pins[i])
			z[i] = pins[i][2] + _reach(LENGTHS[i], delta[0], delta[1])
		var height := (z[0] + z[1] + z[2]) / 3.0
		var u := (z[2] - height) / 0.040
		var v := (z[0] - z[1]) / (2.0 * SWASH_Y)
		var nz := _reach(1.0, u, v)
		if not is_finite(nz):
			break
		var horizontal := sqrt(1.0 - u * u)
		n = M.v3(u * nz / horizontal, -v / horizontal, nz)
		balls = _ring(n, height)
		var closed := true
		for i: int in 3:
			errors[i] = M.norm(M.sub(balls[i], pins[i])) - LENGTHS[i]
			closed = closed and absf(errors[i]) <= CLOSURE_M
		if closed:
			return {ok = true, normal = n, height_m = height}
	return {ok = false, message = "unresolved swash plane"}


static func _plane(horns: PackedFloat64Array, errors: PackedFloat64Array) -> Dictionary:
	if horns.size() != 4:
		return {ok = false, message = "invalid HX horn layout"}
	for angle: float in horns:
		if not is_finite(angle) or absf(angle) > HORN_LIMIT:
			return {ok = false, message = "invalid HX horn angle"}
	errors.resize(LENGTHS.size())
	return _swash(horns, errors)


static func _head(plane: Dictionary, phase_rad: float, errors: PackedFloat64Array) -> PackedFloat64Array:
	var n: PackedFloat64Array = plane.normal
	var theta := deg_to_rad(32.0) - phase_rad
	var local := M.v3(n[0] * M.cos_(theta) + n[1] * M.sin_(theta),
		-n[0] * M.sin_(theta) + n[1] * M.cos_(theta), n[2])
	var x := _tangent(local)
	var offset := M.add(M.scale(x, 0.027), M.scale(M.cross(local, x), 0.036))
	var center := M.add(M.v3(0, 0, plane.height_m), M.scale(local, 0.008))
	var main := PackedFloat64Array()
	for i: int in 2:
		var sign_side := 1.0 if i == 0 else -1.0
		var ball := M.add(center, M.scale(offset, sign_side))
		ball[0] *= sign_side
		ball[1] *= sign_side
		var pitch := _angle(0.027, -0.0005, ball[0], ball[2] - 0.345, ball[1] - 0.036, LENGTHS[3 + i])
		main.append(pitch)
		errors[3 + i] = M.norm(M.sub(ball, _main_grip(pitch))) - LENGTHS[3 + i]
		if not is_finite(errors[3 + i]) or absf(errors[3 + i]) > CLOSURE_M:
			return PackedFloat64Array()
	return main


## Evaluate the achieved pose at one main shaft phase. The input order
## matches targets(). Two opposing links give separate blade-local pitches.
static func evaluate(horns: PackedFloat64Array, phase_rad: float) -> Dictionary:
	if not is_finite(phase_rad) or absf(phase_rad) > 1.0e6:
		return {ok = false, message = "invalid HX shaft phase"}
	var errors := PackedFloat64Array()
	var plane := _plane(horns, errors)
	if not plane.ok:
		return plane
	var main := _head(plane, phase_rad, errors)
	if main.is_empty():
		return {ok = false, message = "HX head linkage refused pose"}
	# Tail horn to bellcrank, sliding sleeve and two symmetric grip links.
	var pin := M.v3(0.810 + 0.013 * M.sin_(horns[3]), -0.018, 0.013 * M.cos_(horns[3]) - 0.0184)
	var crank := _angle(0.0, -0.018, pin[0], pin[1], pin[2], LENGTHS[5])
	var lever := M.v3(0.018 * M.sin_(crank), -0.018 * M.cos_(crank), 0.0)
	errors[5] = M.norm(M.sub(pin, lever)) - LENGTHS[5]
	var dx := 0.014 * (1.0 - M.cos_(crank))
	var dy := 0.0254 - 0.014 * M.sin_(crank)
	var slide := dy - _reach(LENGTHS[6], dx, 0.0065)
	errors[6] = M.norm(M.v3(dx, dy - slide, 0.0065)) - LENGTHS[6]
	var yoke := M.v3(0.0146, 0.0265 + slide, 0.0)
	var tail := PackedFloat64Array()
	for i: int in 2:
		var pitch := -_angle(0.0151, 0.0081, yoke[0], yoke[1], 0.0, LENGTHS[7 + i])
		tail.append(pitch)
		errors[7 + i] = M.norm(M.sub(yoke, _tail_grip(pitch))) - LENGTHS[7 + i]
	for error: float in errors:
		if not is_finite(error) or absf(error) > CLOSURE_M:
			return {ok = false, message = "HX rod closure failed"}
	return {ok = true, height_m = plane.height_m, normal = plane.normal, main_pitch_rad = main,
		tail_pitch_rad = tail, bellcrank_rad = crank, slide_m = slide, residuals_m = errors}


## Offline projection at frozen horn angles. Phase is the source shaft
## coordinate, not aerodynamic azimuth. Blade B samples the other half turn.
static func main_harmonics(horns: PackedFloat64Array) -> Dictionary:
	var errors := PackedFloat64Array()
	var plane := _plane(horns, errors)
	if not plane.ok:
		return plane
	var samples := PackedFloat64Array()
	var mean := 0.0
	var cosine := 0.0
	var sine := 0.0
	const PAIRS := 16
	for i: int in PAIRS:
		var phase := PI * i / PAIRS
		var pair := _head(plane, phase, errors)
		if pair.is_empty():
			return {ok = false, message = "HX head refused harmonic sample"}
		mean += pair[0] + pair[1]
		cosine += (pair[0] - pair[1]) * M.cos_(phase)
		sine += (pair[0] - pair[1]) * M.sin_(phase)
		samples.append_array(pair)
	mean /= 2.0 * PAIRS
	cosine /= PAIRS
	sine /= PAIRS
	var peak := 0.0
	for i: int in PAIRS:
		var phase := PI * i / PAIRS
		var first := cosine * M.cos_(phase) + sine * M.sin_(phase)
		peak = maxf(peak, absf(samples[2 * i] - mean - first))
		peak = maxf(peak, absf(samples[2 * i + 1] - mean + first))
	return {ok = true, mean_rad = mean, cosine_rad = cosine, sine_rad = sine, peak_residual_rad = peak}
