## RCB-02..06. Estimated sealed V-bottom launch. World NED, body FRD about loaded CG.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Lake := preload("res://physics/lake_surface.gd")
const Loader := preload("res://data/lake_loader.gd")
const VM := preload("res://sim/vehicle_model.gd")
const Design := preload("res://data/boats/sport_460.gd")

const Impact := preload("res://physics/boat/impact.gd")

const STATIONS := 16
const GRAVITY := 9.80665
const CELL := 6
const SHAFT_INERTIA := 0.0000028
const RUDDER_TRAVEL := PI / 6.0
## Planing lift coefficient per radian of incidence and per unit of wetted bottom area. High-speed approximation of
## Savitsky (1964) for a flat plate, C_L0 = 0.0120 tau^1.1 sqrt(lambda), tau in degrees and C_L0 on beam squared:
## 0.37 to 0.41 per radian from 2 to 6 degrees at a wetted length-beam ratio lambda of 4, and 0.52 to 0.58 at 2.
## Quoted as eq. 35 by Ghadimi et al. (2015), doi 10.3329/jname.v12i2.22351. No deadrise loss, no small-hull test.
const PLANING_SLOPE := 0.37
## Smallest spread of the wetted length, squared. Keeps the pressure continuous while
## the first cells touch the water.
const PLANING_BLEND_M2 := 0.0001


## Measured from the transom toward the stem. The renderer uses the same section coordinates.
static func section(t: float) -> PackedFloat64Array:
	var rise := t * t * t * t
	var beam := 0.5 * float(Design.DATA.beam.value) * (1.0 - rise)
	var keel := 0.034 - 0.067 * rise
	return PackedFloat64Array([beam, keel, keel - beam * 0.3249196962329063])


static func stations(count: int = STATIONS) -> PackedFloat64Array:
	var cells := PackedFloat64Array()
	var length: float = Design.DATA.length.value
	var cg: float = Design.DATA.cg.value
	for i in count:
		var t := (i + 0.5) / count
		var shape := section(t)
		var aft := section(float(i) / count)
		var fore := section((i + 1.0) / count)
		for j in 4:
			var side := (j - 1.5) * 0.5
			var rise := (lerpf(aft[1], aft[2], absf(side)) - lerpf(fore[1], fore[2], absf(side))) * count / length
			cells.append_array(PackedFloat64Array([length * t - cg, side * shape[0],
					lerpf(shape[1], shape[2], absf(side)), -0.036 - 0.006 * t, 0.5 * length * shape[0] / count, rise]))
	return cells


## Native comparison boundary. Plane = CG immersion, local immersion gradient in FRD,
## world down unit vector in FRD, vertical particle speed. Cells = x,y,bottom,deck,area,
## rise of the bottom per metre forward.
## Integrate sealed vertical columns clipped against the local tangent to the analytic lake.
## Wet area scales empirical planing pressure and viscous forces separately from displaced volume.
static func hull_loads(body: PackedFloat64Array, plane: PackedFloat64Array, cells: PackedFloat64Array,
		damage: float = 0.0) -> PackedFloat64Array:
	var u := body[3]
	var v := body[4]
	var w := body[5]
	var p := body[10]
	var q := body[11]
	var r := body[12]
	var dx := plane[4]
	var dy := plane[5]
	var dz := plane[6]
	var fx := 0.0
	var fy := 0.0
	var fz := 0.0
	var mx := 0.0
	var my := 0.0
	var mz := 0.0
	# RCB-03. Planing pressure follows the angle at which water meets each cell, so trim,
	# hull rocker, heave and pitch rate all act through it. A level flat bottom gets none.
	# Full abrasion doubles the quadratic skin resistance of wetted cells.
	var lift_scale := 499.0 * PLANING_SLOPE * maxf(0.0, dz)
	var resistance := 2.0 * (1.0 + damage)
	# First pass: mean and spread of the wetted length. The planing pressure then rises
	# toward the leading edge as the square of the distance from the trailing edge of the
	# equivalent rectangle. That centers it 75% of the wetted length ahead of the transom, the high-speed limit
	# of Savitsky's l_p / L = 0.75 - 1 / (5.21 Cv^2 / lambda^2 + 2.39), eq. 3.12 in Chen (2013), City University London.
	# Side force made by forward speed has the same distribution, as on any slender keel.
	# Spread evenly it would act behind the CG once the bow lifts and hold the boat straight.
	var middle := 0.0
	var slope := 0.0
	var share := 4.0
	var sum := 0.0
	var first := 0.0
	var second := 0.0
	for i in range(0, cells.size(), CELL):
		var h := plane[0] + cells[i] * plane[1] + cells[i + 1] * plane[2]
		var hb := h + cells[i + 2] * plane[3]
		var ht := h + cells[i + 3] * plane[3]
		if maxf(hb, ht) <= 0.0:
			continue
		var depth := cells[i + 2] - cells[i + 3]
		if minf(hb, ht) < 0.0:
			depth = maxf(hb, ht) / absf(plane[3])
		var wet := cells[i + 4] * minf(1.0, depth / 0.012)
		sum += wet
		first += wet * cells[i]
		second += wet * cells[i] * cells[i]
	if sum > 0.0:
		middle = first / sum
		var spread := maxf(0.0, second / sum - middle * middle)
		slope = 1.0 / sqrt(12.0 * (spread + PLANING_BLEND_M2))
		share = 1.0 / (0.25 + spread * slope * slope)
	for i in range(0, cells.size(), CELL):
		var x := cells[i]
		var y := cells[i + 1]
		var bottom := cells[i + 2]
		var top := cells[i + 3]
		var area := cells[i + 4]
		var rise := cells[i + 5]
		var h := plane[0] + x * plane[1] + y * plane[2]
		var hb := h + bottom * plane[3]
		var ht := h + top * plane[3]
		if maxf(hb, ht) <= 0.0:
			continue
		var depth := bottom - top
		if minf(hb, ht) < 0.0:
			depth = maxf(hb, ht) / absf(plane[3])
		var z := bottom - 0.5 * depth if plane[3] > 0.0 else top + 0.5 * depth
		var wet := area * minf(1.0, depth / 0.012)
		var vx := u + q * z - r * y - dx * plane[7]
		var vy := v + r * x - p * z - dy * plane[7]
		var vz := w + p * y - q * x - dz * plane[7]
		var heave := vx * dx + vy * dy + vz * dz
		# Signed damping opposes local vertical motion. Positive heave is entry.
		var up := 998.0 * GRAVITY * area * depth + wet * heave * (690.0 + 260.0 * maxf(0.0, heave))
		# The pressure acts normal to the bottom and only against entry, so its work
		# -lift * entry is never positive, including rotational motion.
		var shape := 0.5 + (x - middle) * slope
		var pressure := share * shape * shape
		var lift := 0.0
		var entry := vz + rise * vx
		if vx > 0.0 and entry > 0.0:
			lift = lift_scale * pressure * wet * vx * minf(entry, 0.30 * vx)
		var ax := -up * dx - wet * vx * (0.9 + resistance * absf(vx)) - lift * rise
		var ay := -up * dy - wet * vy * (95.0 + 110.0 * pressure * absf(vx) + 420.0 * absf(vy))
		var az := -up * dz - lift
		fx += ax
		fy += ay
		fz += az
		mx += y * az - z * ay
		my += z * ax - x * az
		mz += x * ay - y * ax
	return PackedFloat64Array([fx, fy, fz, mx, my, mz])


## First-order free surface across the small hull. Wave phase uses absolute N/E.
## The vertical particle approximation is independent of the moving point's gap rate.
static func water_plane(body: PackedFloat64Array, time: float, lake: Dictionary) -> PackedFloat64Array:
	var height := body[2] - float(lake.water_level_down_m)
	var dn := 0.0
	var de := 0.0
	var velocity := 0.0
	if not lake.waves.is_empty():
		var distance := Lake.shore_distance_validated(lake, body[0], body[1])
		var fade_radius: float = lake.wave_bounds.shore_fade_m
		var fade := smoothstep(0.0, fade_radius, distance)
		var displacement := 0.0
		for wave: Dictionary in lake.waves:
			var k := TAU / float(wave.wavelength_m)
			var kn := k * M.cos_(wave.heading_rad)
			var ke := k * M.sin_(wave.heading_rad)
			var omega := TAU / float(wave.period_s)
			var a: float = wave.amplitude_m
			var phase := kn * body[0] + ke * body[1] - omega * time + float(wave.phase_rad)
			var c := a * fade * M.cos_(phase)
			displacement += a * M.sin_(phase)
			dn += kn * c
			de += ke * c
			velocity += omega * c
		height += displacement * fade
		if distance > 0.0 and distance < fade_radius:
			# Central differences of signed distance supply the fade gradient near shore.
			var delta := 0.001
			var t := distance / fade_radius
			var scale := displacement * 6.0 * t * (1.0 - t) / (fade_radius * 2.0 * delta)
			dn += scale * (Lake.shore_distance_validated(lake, body[0] + delta, body[1])
					- Lake.shore_distance_validated(lake, body[0] - delta, body[1]))
			de += scale * (Lake.shore_distance_validated(lake, body[0], body[1] + delta)
					- Lake.shore_distance_validated(lake, body[0], body[1] - delta))
	var inv := M.q_conj(RB._att(body))
	var gradient := M.q_rotate(inv, M.v3(dn, de, 1.0))
	var down := M.q_rotate(inv, M.v3(0.0, 0.0, 1.0))
	return PackedFloat64Array([height, gradient[0], gradient[1], gradient[2], down[0], down[1], down[2], velocity])


## Fraction of the swept propeller disc below the local surface. The shaft
## points forward, so the immersion gradient on the disc is the FRD y,z pair.
## This estimates geometric coverage only. Air entrainment is not modelled.
static func prop_immersion(plane: PackedFloat64Array) -> float:
	var depth := plane[0] - 0.180 * plane[1] + 0.046 * plane[3]
	var reach := 0.5 * float(Design.DATA.diameter.value) * sqrt(plane[2] * plane[2] + plane[3] * plane[3])
	if reach < 1e-12:
		return 0.5 if depth == 0.0 else float(depth > 0.0)
	if absf(depth) >= reach:
		return float(depth > 0.0)
	var d := depth / reach
	return 0.5 + (M.asin_(d) + d * sqrt(1.0 - d * d)) / PI


## Forward-only motor with PWM duty, current limiting, pack sag, low-charge foldback
## and estimated positive-advance prop coefficients. Near zero speed the shaft coasts.
static func drive(continuous: PackedFloat64Array, throttle: float, immersion: float = 1.0, speed: float = 0.0) -> Dictionary:
	var soc := clampf(continuous[2], 0.0, 1.0)
	# Fixed transmitter travel limit chosen for the Club practice course.
	var duty := 0.73 * clampf(throttle, 0.0, 1.0) * smoothstep(0.01, 0.09, soc)
	var ocv := 9.9 + 2.7 * soc
	var omega := maxf(0.0, continuous[0])
	var motor_k := 60.0 / (TAU * float(Design.DATA.kv.value))
	var winding := clampf((ocv * duty - motor_k * omega) / (0.075 + duty * duty * 0.055), 0.0, 16.0)
	var current := duty * winding
	var diameter: float = Design.DATA.diameter.value
	var n := omega / TAU
	var advance := maxf(0.0, speed) / maxf(0.001, n * diameter)
	var scale := 998.0 * n * n * diameter * diameter * diameter * diameter * clampf(immersion, 0.0, 1.0)
	var thrust := scale * 0.068 * maxf(0.0, 1.0 - advance)
	var torque := scale * diameter * 0.012 * maxf(0.18, 1.0 - 0.8 * advance)
	var mount := motor_k * winding - 0.0000016 * omega
	return {voltage = ocv - 0.055 * current, current = current, thrust = thrust,
			torque = torque, mount = mount, acceleration = (mount - torque) / SHAFT_INERTIA}


static func _sample(frame: Dictionary, input: PackedFloat64Array, _clock: Dictionary) -> Dictionary:
	var sample: PackedFloat64Array = frame.aux.duplicate()
	sample[0] = clampf(input[0], 0.0, 1.0) if frame.modes[0] == Impact.FREE else 0.0
	sample[1] = clampf(input[1], -1.0, 1.0) if frame.modes[0] == Impact.FREE else 0.0
	return {aux = sample, modes = frame.modes}


static func _stage(body: PackedFloat64Array, continuous: PackedFloat64Array, time: float,
		context: Dictionary, lake: Dictionary, cells: PackedFloat64Array, evaluator: Callable) -> Dictionary:
	# The endpoint integrates the constrained bed and cradle motion.
	# Keep shaft decay, servo and pack integration in the ordinary stages.
	if context.has("modes") and context.modes[0] in [Impact.BANK, Impact.RIGHTING]:
		return {loads = PackedFloat64Array([0, 0, 0, 0, 0, 0]),
				rotor_momentum = M.v3(SHAFT_INERTIA * continuous[0], 0.0, 0.0),
				derivative = PackedFloat64Array([-12.0*continuous[0], -continuous[1]/0.055, 0.0, continuous[0]])}
	var plane := water_plane(body, time, lake)
	var damage: float = context.aux[Impact.HULL] if context.aux.size() >= Impact.COUNT else 0.0
	var loads: PackedFloat64Array = evaluator.call(body, plane, cells, damage)
	if loads.size() != 6:
		return {}
	var fraction := prop_immersion(plane)
	# Both centres lie on the centreline, 46 mm below the CG. Project
	# v + omega cross r minus the lake particle velocity onto their axes.
	var advance := maxf(0.0, body[3] + 0.046 * body[11] - plane[4] * plane[7])
	var motor := drive(continuous, context.aux[0], fraction, advance)
	var thrust: float = motor.thrust
	var authority_factor := 1.0
	if context.aux.size() >= Impact.COUNT:
		thrust *= 1.0 - 0.8 * context.aux[Impact.PROP]
		authority_factor -= 0.85 * context.aux[Impact.RUDDER]
	# Rudder side force opposes local lateral flow plus steering incidence in prop wash.
	var wash := M.sqrt_(advance * advance + 1.6 * thrust)
	var lateral := body[4] - 0.205 * body[12] - 0.046 * body[10] - plane[5] * plane[7]
	var rudder_depth := plane[0] - 0.205 * plane[1] + 0.046 * plane[3]
	var authority := smoothstep(-0.02, 0.02, rudder_depth)
	var rudder_sine := M.sin_(continuous[1])
	var side := -0.080 * authority_factor * authority * wash * (lateral + wash * rudder_sine)
	var axial := thrust - absf(side * rudder_sine)
	loads[0] += axial
	loads[1] += side
	loads[3] -= float(motor.mount) + 0.046 * side
	loads[4] += 0.046 * axial
	loads[5] -= 0.205 * side
	# Submerged running gear and chine strips add rotational resistance.
	loads[3] -= authority * 0.036 * body[10]
	loads[4] -= authority * 0.12 * body[11]
	loads[5] -= authority * 0.09 * body[12]
	var servo := clampf((float(context.aux[1]) * RUDDER_TRAVEL - continuous[1]) / 0.055, -5.0, 5.0)
	return {loads = loads, derivative = PackedFloat64Array([motor.acceleration, servo,
			-float(motor.current) / (3600.0 * float(Design.DATA.capacity.value)), continuous[0]]),
			rotor_momentum = M.v3(SHAFT_INERTIA * continuous[0], 0.0, 0.0)}


static func _valid(frame: Dictionary, _context: Dictionary) -> bool:
	var c: PackedFloat64Array = frame.continuous
	var a: PackedFloat64Array = frame.aux
	return c[0] >= 0.0 and c[0] <= 4000.0 and absf(c[1]) <= RUDDER_TRAVEL + 1e-9 \
			and c[2] >= 0.0 and c[2] <= 1.0 and c[3] >= 0.0 \
			and a[0] >= 0.0 and a[0] <= 1.0 and absf(a[1]) <= 1.0 and a[2] >= 0.0 \
			and Impact.valid(a, frame.modes[0], _context.tick)


static func _endpoint(previous: Dictionary, candidate: Dictionary, context: Dictionary,
		lake: Dictionary, slide_solver: Callable, shape := {}) -> Dictionary:
	var body: PackedFloat64Array = candidate.body
	var mode: PackedInt64Array = candidate.modes
	var aux: PackedFloat64Array = candidate.aux
	var events: Array[Dictionary] = []
	candidate.events = events
	if mode[0] == Impact.BANK:
		Impact.run_up(previous, candidate, lake, context.dt, slide_solver, shape)
	elif mode[0] == Impact.BUOY:
		Impact.separate(candidate, (context.tick - aux[Impact.AT]) * context.dt, shape)
	elif mode[0] == Impact.RIGHTING:
		Impact.right(previous, candidate, context.tick, lake)
	elif mode[0] == Impact.FREE:
		var upright := 1.0 - 2.0 * (body[7] * body[7] + body[8] * body[8])
		if upright < -0.1:
			aux[2] += float(context.dt)
		elif upright > 0.1:
			aux[2] = 0.0
		var hit := Impact.bank_contact(body, lake, shape)
		if not hit.is_empty():
			Impact.strike(candidate, context.tick, hit, false, shape)
			events.append({type = "boat_grounded", time_s = context.time_s, part = hit.part})
		elif aux[2] >= 0.6:
			mode[0] = Impact.ROLL
			aux[0] = 0.0
			aux[Impact.AT] = context.tick
			aux[Impact.SPEED] = M.norm(body.slice(3, 6))
			events.append({type = "boat_capsized", time_s = context.time_s})
	return candidate


static func _residual(down: float, pitch: float, cells: PackedFloat64Array, mass: float, cg_x := 0.0) -> PackedFloat64Array:
	var x := -M.sin_(pitch)
	var z := M.cos_(pitch)
	var plane := PackedFloat64Array([down, x, 0.0, z, x, 0.0, z, 0.0])
	var loads := hull_loads(PackedFloat64Array([0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]), plane, cells)
	return PackedFloat64Array([loads[0] * x + loads[2] * z + mass * GRAVITY, loads[4] - mass * GRAVITY * z * cg_x])


## Balance weight and pitch moment in calm water before applying the launch phase.
static func _trim(cells: PackedFloat64Array, mass: float, cg_x := 0.0, initial_down := -0.003) -> PackedFloat64Array:
	var down := initial_down
	var pitch := 0.025
	var eps := 0.000001
	for iteration in 12:
		var f := _residual(down, pitch, cells, mass, cg_x)
		if absf(f[0]) < 1e-8 and absf(f[1]) < 1e-9:
			return PackedFloat64Array([down, pitch])
		var a := _residual(down + eps, pitch, cells, mass, cg_x)
		var b := _residual(down, pitch + eps, cells, mass, cg_x)
		var det := (a[0] - f[0]) * (b[1] - f[1]) - (b[0] - f[0]) * (a[1] - f[1])
		if absf(det) < 1e-18:
			break
		down -= eps * (f[0] * b[1] - f[1] * b[0]) / det
		pitch -= eps * (f[1] * a[0] - f[0] * a[1]) / det
	return PackedFloat64Array()


static func build(lake: Dictionary, native_hull: Callable = Callable()) -> Dictionary:
	if not Lake.is_valid_definition(lake) or lake.get("id") != "near_runway" \
			or lake.get("bed_profile", []).size() < 2 or not Lake.has_valid_waves(lake):
		return {ok = false, message = "Sprint 460 requires a valid Club lake."}
	var data := Design.DATA
	if not Design.valid(data):
		return {ok = false, message = "Invalid Sprint 460 quantities."}
	var mass: float = data.mass.value
	var inertia := PackedFloat64Array([data.ix.value, data.iy.value, data.iz.value, 0.0, 0.0, 0.0])
	var cells := stations()
	var trim := _trim(cells, mass)
	var surface := Lake.water_height_down(lake, 90.0, 125.0, 0.0)
	if trim.is_empty() or not is_finite(surface):
		return {ok = false, message = "No balanced launch on this lake."}
	var body := RB.make_state(M.v3(90.0, 125.0, surface + trim[0]), M.v3(0.0, 0.0, 0.0),
			M.q_from_euler(PI / 2.0, trim[1], 0.0), M.v3(0.0, 0.0, 0.0))
	if not Impact.bank_contact(body, lake).is_empty():
		return {ok = false, message = "Insufficient water at launch."}
	var water := lake.duplicate(true)
	var model := VM.new()
	model.callback_protocol = VM.PROTOCOL_FRAMED_SAMPLED
	model.state_layout_identity = "openrc-speedboat-460-impact-v2"
	model.input_size = 2
	model.continuous_size = 4
	model.aux_size = Impact.COUNT
	model.modes_size = 1
	model.identity = {vehicle = data.id, law = "rcb-strip-v6", data = JSON.stringify(data).sha256_text(),
			lake = Loader.identity(water), hull = "native" if native_hull.is_valid() else "reference"}
	model.sample_tick = _sample
	model.stage_sampled = _stage.bind(water, cells, native_hull if native_hull.is_valid() else hull_loads)
	var slider := Impact.slide
	if native_hull.is_valid() and native_hull.get_object() != null and native_hull.get_object().has_method("slide"):
		slider = Callable(native_hull.get_object(), "slide")
	model.endpoint_transition = _endpoint.bind(water, slider)
	model.state_validator = _valid
	return {ok = true, model = model, body = body, mass = mass, inertia = inertia,
			continuous = PackedFloat64Array([0.0, 0.0, 1.0, 0.0]),
			aux = Impact.initial(), modes = PackedInt64Array([0])}
