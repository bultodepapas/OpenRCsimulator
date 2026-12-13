## TPD-02b. Authored centreline seats in model metres (+Z aft, +Y up).
## Resolve from the stock visual's aircraft ID and the compiled uniform scale.
## The result includes that scale exactly once. No scene transforms enter physics.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const STIK := "jensen-das-ugly-stik-60"
const LE := -0.115
const THRUST := -0.005
const MOUNT_AFT := 0.226
const MOUNT_UP := -0.087752
const HALF_HEIGHT := 0.035
const EXIT_UP := MOUNT_UP - HALF_HEIGHT - Law.PROBE_M
# Version 2 separates each roll at its own station. A v1 centre-exit checkpoint is incompatible.
const RECIPE := "stik-sliding-pod-2"


## Shared by the packed rolls and the release kinematics. In unscaled pod-local metres.
static func station(index: int, count: int) -> float:
	return (index - (count - 1) * 0.5) * 0.046


static func resolve(aircraft_id: String, scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale <= 0.0 or scale > 5.0:
		return {}
	match aircraft_id:
		STIK, "stik-electric-6s", "stik-glow-61fx-2t", "stik-glow-55ax-2t", "stik-glow-fs64v-4t":
			# Jensen floor between F4/F5, behind the gear strap (rear Z 0.080834).
			return _seat(aircraft_id, scale, 0.8, 1.0, MOUNT_AFT, MOUNT_UP + HALF_HEIGHT, LE, THRUST)
		"f4u-corsair-250":
			# g2.2 fuselage_core, Y -0.166 to -0.156 under this bay. Both retracts stay outboard.
			return _seat(aircraft_id, scale, 0.6, 1.4, 0.155, -0.1622, 0.0, 0.0, 0.0006)
		"p51d-mustang-120":
			# Ahead of the well doors (Z -0.025) and radiator. Seat on the descending cowl.
			return _seat(aircraft_id, scale, 0.9, 1.2, -0.170, -0.1955, 0.0, 0.0, 0.00125)
		"sebart-avanti-s-a200-p100rx":
			# Vantage Jet fuselage_core, level between nose gear and turbine.
			return _seat(aircraft_id, scale, 0.8, 1.25, 0.145, -0.069)
		"gp-extra-300s-60":
			# Rounded fuselage stations aft of the alloy legs, below the wing centre section.
			return _seat(aircraft_id, scale, 0.95, 1.0, 0.075, -0.0973, -0.1088, 0.0, 0.0037)
		"turbo-lumber-evolution":
			# r2 cabin floor behind the crossed cables and both gear legs (Z <= 0.066).
			return _seat(aircraft_id, scale, 0.95, 1.0, 0.198, -0.0965)
	# Extra EP and Twin Porter lack three-point ground clearance for this bay.
	# The MoonRunner belly lands. Other visuals need their own measured seat.
	return {}


static func _seat(id: String, scale: float, minimum: float, size: float, aft: float,
		roof: float, le := 0.0, thrust := 0.0, slope_allowance := 0.0) -> Dictionary:
	if scale < minimum:
		return {}
	# Keep a full-size roll aperture on small builds and a compact pod on larger builds.
	# The seat stays on the airframe. The sill follows pod size. The toy radius is fixed.
	var pod_scale := clampf(size * scale, 1.0, 1.4)
	# Sloping skins need a small extra offset proportional to bay length, even at the size limits.
	var up := roof * scale - (HALF_HEIGHT + slope_allowance) * pod_scale
	var recipe := RECIPE if id == STIK else id + "-sliding-pod-2"
	if scale != 1.0:
		recipe += "-" + var_to_bytes(scale).hex_encode()
	return {
		recipe = recipe, le = le * scale, thrust = thrust * scale,
		mount_aft = aft * scale, mount_up = up, pod_scale = pod_scale,
		exit_up = up - HALF_HEIGHT * pod_scale - Law.PROBE_M,
	}
