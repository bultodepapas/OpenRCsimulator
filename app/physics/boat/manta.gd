## RCB-06. Estimated two-sponson hull, fixed Blender datum and steerable outboard.
## FRD metres. Shares the Sprint cell integrator and accepted contact transitions.
extends RefCounted

const Boat := preload("res://physics/boat/model.gd")
const Design := preload("res://data/boats/manta_720.gd")
const Drive := preload("res://physics/boat/manta_drive.gd")
const Inventory := preload("res://physics/mass_inventory.gd")
const Datum := preload("res://physics/fixed_datum_body.gd")
const Impact := Boat.Impact
const M := Boat.M
const IGNITION := Impact.COUNT
const SLOSH := Drive.SIZE
const SLOSH_RATE := SLOSH + 1
const HINGE := -0.284
const LEG := 0.083
const DEPTH := 0.052


# Steering leg, propeller rim and both running surfaces, in FRD metres.
const FEATURES := [
	[-0.345,0.0,0.079,Impact.RUDDER], [-0.367,0.0,0.074,Impact.PROP], [-0.27,-0.128,0.042,Impact.HULL],
	[-0.27,0.128,0.042,Impact.HULL], [0.075,-0.179,0.0,Impact.HULL], [0.075,0.179,0.0,Impact.HULL],
	[0.178,-0.137,0.041,Impact.HULL], [0.178,0.137,0.041,Impact.HULL], [0.341,-0.145,0.019,Impact.HULL],
	[0.341,0.145,0.019,Impact.HULL], [0.45,-0.147,-0.026,Impact.HULL], [0.45,0.147,-0.026,Impact.HULL],
]
# Horizontal capsules [stern, bow, offset, radius, part]. Include the
# connecting deck and exposed drive separately from the two bows.
const CAPSULES := [
	[-0.23,0.32,-0.134,0.044,Impact.HULL], [-0.23,0.32,0.134,0.044,Impact.HULL],
	[0.32,0.430,-0.146,0.02,Impact.HULL], [0.32,0.430,0.146,0.02,Impact.HULL],
	[-0.154,0.13,0.0,0.09,Impact.HULL], [-0.356,-0.24,0.0,0.028,Impact.RUDDER],
]


## Three strips per float cover the inner bevel, shoe and outer bevel. The central bridge
## starts above the still-water line and contributes only on wet entry.
static func stations() -> PackedFloat64Array:
	var cells := PackedFloat64Array()
	for i in Design.FLOATS.size() - 1:
		var a: Array = Design.FLOATS[i]
		var b: Array = Design.FLOATS[i + 1]
		var length: float = (b[0] - a[0]) * 0.001
		var count := ceili(length / 0.055)
		for j in count:
			var t := (j + 0.5) / count
			var x := lerpf(a[0], b[0], t) * 0.001
			var y := lerpf(a[1], b[1], t) * 0.001
			var w := lerpf(a[2], b[2], t) * 0.001
			var keel := lerpf(a[3], b[3], t) * 0.001
			var deck := lerpf(a[4], b[4], t) * 0.001
			var keel_rise: float = (a[3] - b[3]) * 0.001 / length
			var deck_rise: float = (a[4] - b[4]) * 0.001 / length
			for sign_y: float in [-1.0, 1.0]:
				for strip: Array in [[-0.81,0.30,0.12], [-0.16,1.0,0.0], [0.61,0.54,0.10]]:
					cells.append_array(PackedFloat64Array([x, sign_y * (y + w * strip[0]),
							lerpf(keel, deck, strip[2]), deck, length / count * w * strip[1],
							lerpf(keel_rise, deck_rise, strip[2])]))
	for i in 8:
		for j in 4:
			var y := (j - 1.5) * 0.043
			var bottom := (0.011 * (y / 0.12) ** 2) - (0.003 if i == 0 else 0.007)
			cells.append_array(PackedFloat64Array([-0.244 + (i+0.5) * 0.057, y, bottom, -0.022, 0.057 * 0.043, 0.0]))
	return cells


static func properties(spec: Dictionary, c: PackedFloat64Array) -> Dictionary:
	# Inertia of the dry assembly. Battery stays aboard at zero charge.
	var base := {mass_kg = spec.dry_kg, cg_body_m = M.v3(-0.009, 0.0, 0.0),
			inertia = PackedFloat64Array([0.021,0.063,0.079,0.0,0.0,0.0])}
	if spec.nitro:
		var fuel := clampf(c[2], 0.0, 1.0) * float(spec.capacity) * Design.FUEL_KG_ML
		return Inventory.with_point_mass(base, fuel, M.v3(0.065, clampf(c[SLOSH], -0.035, 0.035), 0.001))
	return Inventory.with_point_mass(base, spec.pack_kg, M.v3(0.026, 0.0, 0.0))


## Body coordinates of the shaft centre, thrust orientation and wetted disc.
## Positive helm swings the leg to starboard and pushes the stern to port.
static func outboard(plane: PackedFloat64Array, angle: float, diameter: float) -> PackedFloat64Array:
	var cs := M.cos_(angle)
	var sn := M.sin_(angle)
	var x := HINGE - LEG * cs
	var y := LEG * sn
	var depth := plane[0] + x * plane[1] + y * plane[2] + DEPTH * plane[3]
	var lateral := sn * plane[1] + cs * plane[2]
	var radius := diameter * 0.5 * sqrt(plane[3] * plane[3] + lateral * lateral)
	var d := clampf(depth / maxf(radius, 1e-12), -1.0, 1.0)
	var wet := 0.5 + (M.asin_(d) + d * sqrt(1.0 - d*d)) / PI
	return PackedFloat64Array([x, y, cs, sn, wet])


static func inflow(b: PackedFloat64Array, plane: PackedFloat64Array, hub: PackedFloat64Array) -> PackedFloat64Array:
	var u := b[3] + DEPTH * b[11] - hub[1] * b[12] - plane[4] * plane[7]
	var v := b[4] + hub[0] * b[12] - DEPTH * b[10] - plane[5] * plane[7]
	return PackedFloat64Array([u * hub[2] - v * hub[3], v * hub[2] + u * hub[3]])


static func _sample(frame: Dictionary, input: PackedFloat64Array, clock: Dictionary) -> Dictionary:
	var sample := Boat._sample(frame, input, clock)
	sample.aux[IGNITION] = 1.0 if input[2] > 0.5 and frame.modes[0] == Impact.FREE and frame.continuous[2] > 0.0 else 0.0
	return sample


static func _stage(b: PackedFloat64Array, c: PackedFloat64Array, time: float, context: Dictionary,
		lake: Dictionary, cells: PackedFloat64Array, evaluator: Callable, spec: Dictionary, initial: Dictionary) -> Dictionary:
	var plane := Boat.water_plane(b, time, lake)
	var hub := outboard(plane, c[1], spec.diameter)
	var flow := inflow(b, plane, hub)
	var a: PackedFloat64Array = context.aux
	var source := Drive.sample(c, a[0], a[IGNITION] > 0.5, hub[4], flow[0], spec)
	var d: PackedFloat64Array = source.derivative
	# The electric receiver shares the propulsion pack. With no power
	# the servo stays at its last angle. Nitro has a separate radio supply.
	if spec.nitro or c[2] > 0.0:
		d[1] = clampf((a[1] * Boat.RUDDER_TRAVEL - c[1]) / 0.075, -4.0, 4.0)
	var constrained: bool = context.modes[0] in [Impact.BANK, Impact.RIGHTING]
	var loads := PackedFloat64Array([0,0,0,0,0,0])
	if not constrained:
		loads = evaluator.call(b, plane, cells, a[Impact.HULL])
		if loads.size() != 6:
			return {}
		var thrust: float = source.thrust * (1.0 - 0.8 * a[Impact.PROP])
		var side := -0.16 * hub[4] * absf(flow[0]) * flow[1] * (1.0 - 0.85 * a[Impact.RUDDER])
		var fx := thrust * hub[2] + side * hub[3]
		var fy := -thrust * hub[3] + side * hub[2]
		loads[0] += fx
		loads[1] += fy
		loads[3] -= DEPTH * fy + float(source.mount) * hub[2] + hub[4] * 0.08 * b[10]
		loads[4] += DEPTH * fx + float(source.mount) * hub[3] - hub[4] * 0.18 * b[11]
		loads[5] += hub[0] * fy - hub[1] * fx - hub[4] * 0.16 * b[12]
	var props := properties(spec, c) if spec.nitro else initial
	if spec.nitro:
		# Damped transverse fuel displacement under lateral specific force.
		# A full tank has no free travel. No independent fluid momentum solve.
		var shift := -clampf(loads[1] / (float(props.mass_kg) * Boat.GRAVITY), -1.0, 1.0)
		d[SLOSH] = c[SLOSH_RATE]
		d[SLOSH_RATE] = 144.0 * (0.035 * shift * (1.0 - c[2]) - c[SLOSH]) - 18.0 * c[SLOSH_RATE]
	var spin := Drive.SHAFT_INERTIA * c[0] + Drive.ENGINE_INERTIA * c[Drive.CRANK]
	var momentum := M.v3(spin * hub[2], -spin * hub[3], 0.0)
	# The direction of stored shaft momentum changes as the outboard turns.
	loads[3] += spin * hub[3] * d[1]
	loads[4] += spin * hub[2] * d[1]
	var force := loads.slice(0, 3)
	var moment := M.sub(loads.slice(3, 6), M.cross(props.cg_body_m, force))
	return {loads = loads, derivative = d, rotor_momentum = momentum,
			body_derivative = Datum.derivative(b, props, force, moment, Boat.GRAVITY, momentum)}


static func _valid(frame: Dictionary, context: Dictionary, spec: Dictionary) -> bool:
	var c: PackedFloat64Array = frame.continuous
	return Boat._valid(frame, context) and Drive.valid(c, spec) and frame.aux[IGNITION] in [0.0, 1.0] \
			and (not spec.nitro or (absf(c[SLOSH]) <= 0.06 and absf(c[SLOSH_RATE]) <= 1.0))


static func _endpoint(previous: Dictionary, candidate: Dictionary, context: Dictionary,
		lake: Dictionary, slider: Callable, shape: Dictionary) -> Dictionary:
	var c: PackedFloat64Array = candidate.continuous
	if c[2] < 0.0 and c[2] >= -0.0001:
		c[2] = 0.0
	if c[2] <= 0.0:
		candidate.aux[IGNITION] = 0.0
		candidate.aux[0] = 0.0
	var frame := Boat._endpoint(previous, candidate, context, lake, slider, shape)
	if frame.modes[0] != Impact.FREE:
		frame.aux[IGNITION] = 0.0
	return frame


static func _impact_properties(c: PackedFloat64Array, spec: Dictionary) -> Dictionary:
	return properties(spec, c)


## Rebalance at the current fill when retrieving a partially spent tank.
## The righting cradle supplies its own constrained body instead.
static func launch_body(lake: Dictionary, props: Dictionary, cells: PackedFloat64Array) -> PackedFloat64Array:
	var trim := Boat._trim(cells, props.mass_kg, props.cg_body_m[0])
	var surface := Boat.Lake.water_height_down(lake, 90.0, 125.0, 0.0)
	if trim.is_empty() or not is_finite(surface):
		return PackedFloat64Array()
	return Boat.RB.make_state(M.v3(90.0, 125.0, surface + trim[0]), M.v3(0.0, 0.0, 0.0),
			M.q_from_euler(PI / 2.0, trim[1], 0.0), M.v3(0.0, 0.0, 0.0))


static func build(lake: Dictionary, native_hull: Callable, spec: Dictionary) -> Dictionary:
	if not Boat.Lake.is_valid_definition(lake) or lake.get("id") != "near_runway" \
			or lake.get("bed_profile", []).size() < 2 or not Boat.Lake.has_valid_waves(lake) \
			or spec.is_empty() or spec != Design.configuration(spec.get("id", ""), spec.get("option", -1)):
		return {ok = false, message = "Invalid Manta setup or Club lake."}
	var c := Drive.initial(spec)
	if spec.nitro:
		c.resize(Drive.SIZE + 2)
	var props := properties(spec, c)
	var cells := stations()
	var shape := {features = FEATURES, capsules = CAPSULES, radius = 0.49, ignition = IGNITION,
			front = 0.341, rear = 0.270, front_depth = 0.019, rear_depth = 0.042,
			properties = _impact_properties.bind(spec.duplicate())}
	var body := launch_body(lake, props, cells)
	if body.is_empty() or not Impact.bank_contact(body, lake, shape).is_empty():
		return {ok = false, message = "Insufficient water at launch."}
	var water := lake.duplicate(true)
	var model := Boat.VM.new()
	model.callback_protocol = Boat.VM.PROTOCOL_FRAMED_SAMPLED
	model.state_layout_identity = spec.id + "-v1"
	model.input_size = 3
	model.continuous_size = c.size()
	model.aux_size = Impact.COUNT + 1
	model.modes_size = 1
	model.identity = {vehicle = spec.id, law = "rcb-tunnel-v3", data = JSON.stringify(spec).sha256_text(),
			lake = Boat.Loader.identity(water), hull = "native" if native_hull.is_valid() else "reference"}
	model.sample_tick = _sample
	model.stage_sampled = _stage.bind(water, cells, native_hull if native_hull.is_valid() else Boat.hull_loads,
			spec.duplicate(), props)
	var slider := Boat.Impact.slide
	if native_hull.is_valid() and native_hull.get_object() != null and native_hull.get_object().has_method("slide"):
		slider = Callable(native_hull.get_object(), "slide")
	model.endpoint_transition = _endpoint.bind(water, slider, shape)
	model.state_validator = _valid.bind(spec.duplicate())
	var aux := Impact.initial()
	aux.resize(model.aux_size)
	return {ok = true, model = model, body = body, mass = props.mass_kg, inertia = props.inertia,
			continuous = c, aux = aux, modes = PackedInt64Array([0]), shape = shape}
