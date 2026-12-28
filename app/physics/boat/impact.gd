## RCB-06. Estimated contact law, SI and NED. The last accepted frame contains
## everything needed to resume a slide, a float strike or assisted righting.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const Lake := preload("res://physics/lake_surface.gd")
const Design := preload("res://data/boats/sport_460.gd")
const MASS: float = Design.DATA.mass.value
const IZ: float = Design.DATA.iz.value
const BUOY_RADIUS := 0.15
const HALF_BEAM: float = Design.DATA.beam.value * 0.5
const STERN: float = HALF_BEAM - Design.DATA.cg.value
const BOW: float = Design.DATA.length.value - Design.DATA.cg.value - HALF_BEAM
const FLOAT_MASS := 1.65 # Effective mass with entrained water, kg.
const SETTLE_TICKS := 360
const RIGHT_TICKS := 240
enum { FREE, BANK, ROLL, BUOY, RIGHTING }
# 0..2 are sampled controls and inverted dwell. 3..4 are course timestamps.
enum { HULL = 5, PROP, RUDDER, SCUFF_X, SCUFF_Y, SCUFF_Z, AT, SPEED, CLOSING,
	NORTH, EAST, NN, NE, MARK, KICK, COUNT }

# FRD feature centres or deepest rim points. The last value identifies the part.
const FEATURES := [
	[-0.205, 0.0, 0.066, RUDDER], [-0.180, 0.0, 0.060, PROP],
	[-0.147, 0.0, 0.034, HULL], [-0.147, -0.067, 0.012, HULL],
	[-0.147, 0.067, 0.012, HULL], [0.075, 0.0, 0.030, HULL],
	[0.19, 0.0, 0.015, HULL], [0.313, 0.0, -0.033, HULL],
]


static func initial() -> PackedFloat64Array:
	var a := PackedFloat64Array()
	a.resize(COUNT)
	a[3] = -1.0
	a[4] = -1.0
	return a


static func valid(a: PackedFloat64Array, mode: int, tick: int) -> bool:
	if mode < FREE or mode > RIGHTING or a[AT] < 0.0 or a[AT] > tick or floor(a[AT]) != a[AT]:
		return false
	for i in range(HULL, RUDDER + 1):
		if a[i] < 0.0 or a[i] > 1.0:
			return false
	if mode == FREE or mode == RIGHTING:
		return a[AT] == 0.0 and a[MARK] == 0.0 and (mode != RIGHTING or tick < RIGHT_TICKS)
	if a[AT] == 0.0 or a[0] != 0.0 or a[SPEED] < 0.0 or a[CLOSING] < 0.0 or a[KICK] < 0.0:
		return false
	if mode != ROLL and absf(a[NN] * a[NN] + a[NE] * a[NE] - 1.0) > 0.000001:
		return false
	return a[MARK] >= 1 and a[MARK] <= 14 and a[MARK] == floor(a[MARK]) if mode == BUOY else a[MARK] == 0.0


## At a shoreline use the inward distance gradient. A buoy supplies its own
## horizontal contact normal and the centreline station from the swept test.
static func bank_contact(b: PackedFloat64Array, lake: Dictionary) -> Dictionary:
	var shore := Lake.shore_distance_validated(lake, b[0], b[1])
	if shore > 0.33 and b[2] + 0.33 < float(lake.water_level_down_m) + Lake._bed_depth(lake.bed_profile, shore - 0.33):
		return {}
	var q := b.slice(6, 10)
	var hit := {}
	var worst := -INF
	for f: Array in FEATURES:
		var local := M.v3(f[0], f[1], f[2])
		var off := M.q_rotate(q, local)
		var n := b[0] + off[0]
		var e := b[1] + off[1]
		var terrain := Lake._terrain_point_state(lake, n, e)
		var depth := b[2] + off[2] - terrain[6]
		if depth < 0.0 and terrain[0] > 0.5:
			continue
		if depth > worst:
			worst = depth
			hit = {n = n, e = e, local = local, part = f[3]}
	if hit.is_empty():
		return {}
	var x: float = hit.n
	var y: float = hit.e
	var dn := Lake.shore_distance_validated(lake, x + 0.005, y) - Lake.shore_distance_validated(lake, x - 0.005, y)
	var de := Lake.shore_distance_validated(lake, x, y + 0.005) - Lake.shore_distance_validated(lake, x, y - 0.005)
	var length := sqrt(dn * dn + de * de)
	hit.nn = dn / length if length > 1e-10 else 1.0
	hit.ne = de / length if length > 1e-10 else 0.0
	return hit


static func damage(a: PackedFloat64Array, part: int, severity: float, local: PackedFloat64Array) -> void:
	var amount := clampf(severity, 0.0, 1.0)
	if amount <= 0.0:
		return
	a[part] += (1.0 - a[part]) * amount
	if part == HULL:
		for i in 3:
			a[SCUFF_X + i] = local[i]


## Resolve the normal velocity of a point on the hull, including yaw.
## A returning mooring acts as a moving constraint with no extra bounce.
static func _push(b: PackedFloat64Array, arm: PackedFloat64Array, nn: float, ne: float,
		normal_speed: float, gain: float, extra_inverse_mass: float) -> PackedFloat64Array:
	var q := b.slice(6, 10)
	var v := M.q_rotate(q, b.slice(3, 6))
	var lever := arm[0] * ne - arm[1] * nn
	var spin := M.q_rotate(q, b.slice(10, 13))
	var closing := maxf(0.0, normal_speed - v[0] * nn - v[1] * ne - spin[2] * lever)
	var inverse := 1.0 / MASS + lever * lever / IZ + extra_inverse_mass
	var impulse := gain * closing / inverse
	v[0] += impulse * nn / MASS
	v[1] += impulse * ne / MASS
	spin[2] += impulse * lever / IZ
	var inv := M.q_conj(q)
	var velocity := M.q_rotate(inv, v)
	var rates := M.q_rotate(inv, spin)
	for i in 3:
		b[3 + i] = velocity[i]
		b[10 + i] = rates[i]
	return PackedFloat64Array([closing, impulse, 0.5 * closing * closing / inverse])


static func strike(frame: Dictionary, tick: int, hit: Dictionary, buoy: bool) -> void:
	var b: PackedFloat64Array = frame.body
	var a: PackedFloat64Array = frame.aux
	a[0] = 0.0
	a[AT] = tick
	a[SPEED] = M.norm(b.slice(3, 6))
	a[NORTH] = hit.n
	a[EAST] = hit.e
	a[NN] = hit.nn
	a[NE] = hit.ne
	# A compliant float moves with the impulse. Retain some normal
	# speed on the bank to run up the slope before coming to rest.
	var arm := M.q_rotate(b.slice(6, 10), hit.local)
	var response := _push(b, arm, hit.nn, hit.ne, 0.0, 1.48 if buoy else 0.48, 1.0 / FLOAT_MASS if buoy else 0.0)
	a[CLOSING] = response[0]
	frame.modes[0] = BUOY if buoy else BANK
	if buoy:
		a[MARK] = hit.mark
		a[KICK] = response[1] / FLOAT_MASS
		separate(frame, 0.0)
	# Estimated loss of serviceability, not measured material fracture.
	var energy := response[2]
	damage(a, hit.part, smoothstep(0.4, 19.0 if hit.part == HULL else 8.0, energy) * (0.55 if buoy else 0.92), hit.local)


## One-axis damped mooring response with the impulse from the accepted tick.
static func buoy_offset(kick: float, age: float) -> float:
	return kick * exp(-3.4 * age) * sin(9.0 * age) / 9.0


## The float may spring back while the shaft is still coasting. Project
## the moving circle out of the horizontal capsule and cancel only inward
## relative motion. A persistent contact generates no new event or damage.
static func separate(frame: Dictionary, age: float) -> void:
	var b: PackedFloat64Array = frame.body
	var a: PackedFloat64Array = frame.aux
	var distance := BUOY_RADIUS + buoy_offset(a[KICK], age)
	var dn := b[0] - a[NORTH] + a[NN] * distance
	var de := b[1] - a[EAST] + a[NE] * distance
	if dn * dn + de * de > (BOW + HALF_BEAM + BUOY_RADIUS) ** 2:
		return
	var fn := 1.0 - 2.0 * (b[8] * b[8] + b[9] * b[9])
	var fe := 2.0 * (b[6] * b[9] + b[7] * b[8])
	var station := clampf(-(dn * fn + de * fe) / maxf(1e-12, fn * fn + fe * fe), STERN, BOW)
	dn += station * fn
	de += station * fe
	var length := sqrt(dn * dn + de * de)
	var overlap := HALF_BEAM + BUOY_RADIUS - length
	if overlap <= 0.0:
		return
	var nn := dn / length if length > 1e-10 else a[NN]
	var ne := de / length if length > 1e-10 else a[NE]
	b[0] += nn * overlap
	b[1] += ne * overlap
	var rate := a[KICK] * exp(-3.4 * age) * (cos(9.0 * age) - 3.4 / 9.0 * sin(9.0 * age))
	var normal_speed := -rate * (a[NN] * nn + a[NE] * ne)
	_push(b, M.v3(station * fn, station * fe, 0.0), nn, ne, normal_speed, 1.0, 0.0)


## Coulomb friction plus speed-dependent run-up resistance. Integrate the
## mean speed over the moving fraction of the step, with no sign reversal.
static func slide(vn: float, ve: float, spin: float, dt: float) -> PackedFloat64Array:
	var speed := sqrt(vn*vn + ve*ve)
	var drag := 5.4 + 1.5 * speed
	var moving := minf(dt, speed / drag)
	var gain := maxf(0.0, 1.0 - dt * drag / speed) if speed > 0.0 else 0.0
	var travel := 0.5 * (1.0 + gain) * moving
	return PackedFloat64Array([vn * travel, ve * travel, vn * gain, ve * gain, spin / (1.0 + dt * 9.0)])


static func run_up(prior: Dictionary, frame: Dictionary, lake: Dictionary, dt: float, solver: Callable) -> void:
	var old: PackedFloat64Array = prior.body
	var b: PackedFloat64Array = frame.body
	var q := old.slice(6, 10)
	var v := M.q_rotate(q, old.slice(3, 6))
	var spin := M.q_rotate(q, old.slice(10, 13))[2]
	var step: PackedFloat64Array = solver.call(v[0], v[1], spin, dt)
	b[0] = old[0] + step[0]
	b[1] = old[1] + step[1]
	var angles := M.q_to_euler(q)
	var yaw := angles[0] + (spin + step[4]) * 0.5 * dt
	var n := cos(yaw)
	var e := sin(yaw)
	var front := Lake._terrain_point_state(lake, b[0]+0.19*n, b[1]+0.19*e)[6]
	var rear := Lake._terrain_point_state(lake, b[0]-0.147*n, b[1]-0.147*e)[6]
	var slope := clampf(atan2(rear-front, 0.337), -0.4, 0.4)
	var pitch := lerpf(angles[1], slope, dt * 14.0)
	var attitude := M.q_from_euler(yaw, pitch, angles[2] / (1.0 + dt * 12.0))
	var bed := minf(front - 0.015 + 0.19*sin(pitch), rear - 0.034 - 0.147*sin(pitch))
	var target := minf(bed, float(lake.water_level_down_m))
	b[2] = lerpf(old[2], target, minf(1.0, dt * 38.0))
	var inv := M.q_conj(attitude)
	var velocity := M.q_rotate(inv, M.v3(step[2], step[3], (b[2]-old[2])/dt))
	var rates := M.q_rotate(inv, M.v3(0.0, 0.0, step[4]))
	for i in 4:
		b[6+i] = attitude[i]
	for i in 3:
		b[3+i] = velocity[i]
		b[10+i] = rates[i]
	# A dragging prop and rudder wear independently, only while in contact.
	var distance := sqrt(step[0]*step[0] + step[1]*step[1])
	if distance > 0.0:
		for index in 3:
			var f: Array = FEATURES[index]
			var local := M.v3(f[0], f[1], f[2])
			var off := M.q_rotate(attitude, local)
			var depth := b[2] + off[2] - Lake._terrain_point_state(lake, b[0]+off[0], b[1]+off[1])[6]
			var abrasion := distance * smoothstep(-0.001, 0.015, depth)
			var speed := sqrt(v[0]*v[0] + v[1]*v[1])
			var rate := [0.8, 0.65 + minf(prior.continuous[0] / 1800.0, 1.0), 0.3]
			damage(frame.aux, f[3], abrasion * float(rate[index]) * minf(1.0, speed/3.0), local)


## Assisted righting holds station. Apply the remaining fraction of a smooth
## roll so every checkpoint already contains all the pose information.
static func right(previous: Dictionary, frame: Dictionary, tick: int, lake: Dictionary) -> void:
	var old: PackedFloat64Array = previous.body
	var b: PackedFloat64Array = frame.body
	var t := smoothstep(0.0, 1.0, float(tick) / RIGHT_TICKS)
	var prev := smoothstep(0.0, 1.0, float(tick - 1) / RIGHT_TICKS)
	var gain := (1.0 - t) / (1.0 - prev)
	var angles := M.q_to_euler(old.slice(6, 10))
	var q := M.q_from_euler(angles[0], angles[1] * gain, angles[2] * gain)
	b[0] = old[0]
	b[1] = old[1]
	var surface := Lake.contact_height_down_validated(lake, b, tick / 240.0,
			Lake.shore_distance_validated(lake, b[0], b[1]))
	b[2] = lerpf(surface, old[2] + 0.045 * sin(PI * prev), gain) - 0.045 * sin(PI * t)
	for i in 4:
		b[6+i] = q[i]
	for i in 3:
		b[3+i] = 0.0
		b[10+i] = 0.0
	if tick == RIGHT_TICKS:
		frame.modes[0] = FREE
