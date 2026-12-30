## TPD-02b. Authored centreline seats in model metres (+Z aft, +Y up).
## Resolve from the stock visual's aircraft ID and the compiled uniform scale.
## The result includes that scale exactly once. No scene transforms enter physics.
## Measured on the drawn models with research/toy-parachute/measure_seats.gd (23 December 2026; Impulso XL and A-10,
## 30 December): skin height over the pod, parts that reach into it, and the gap to the ground line through the wheels.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const STIK := "jensen-das-ugly-stik-60"
const LE := -0.115
const THRUST := -0.005
const MOUNT_AFT := 0.226
const MOUNT_UP := -0.087752
const HALF_HEIGHT := 0.035
const BAYS := 4
const EXIT_UP := MOUNT_UP - HALF_HEIGHT - Law.PROBE_M
# Version 2 separates each roll at its own station. A v1 centre-exit checkpoint is incompatible.
const RECIPE := "stik-sliding-pod-2"


## Shared by the packed rolls and the release kinematics. In unscaled pod-local metres. The pod has four places; more toys
## share them, and the next one moves up when a toy leaves.
static func station(index: int, count: int) -> float:
	return (index % BAYS - (mini(count, BAYS) - 1) * 0.5) * 0.046


static func resolve(aircraft_id: String, scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale <= 0.0 or scale > 5.0:
		return {}
	match aircraft_id:
		STIK, "stik-electric-6s", "stik-glow-61fx-2t", "stik-glow-55ax-2t", "stik-glow-fs64v-4t":
			# Jensen floor between F4/F5, behind the gear strap (rear Z 0.080834).
			return _seat(aircraft_id, scale, 0.8, 1.0, MOUNT_AFT, MOUNT_UP + HALF_HEIGHT, LE, THRUST)
		"f4u-corsair-250":
			# g2.2 fuselage_core, Y -0.166 to -0.156 under this bay. Both retracts stay outboard.
			return _seat(aircraft_id, scale, 0.6, 1.4, 0.155, -0.1622, 0.0, 0.0, 0.0006, Vector2(0.0, 0.0076))
		"p51d-mustang-120":
			# Ahead of the well doors (Z -0.025) and radiator. Seat on the descending cowl.
			return _seat(aircraft_id, scale, 0.9, 1.2, -0.170, -0.1955, 0.0, 0.0, 0.00125, Vector2(0.0158, 0.0))
		"sebart-avanti-s-a200-p100rx":
			# Vantage Jet fuselage_core, level between nose gear and turbine.
			return _seat(aircraft_id, scale, 0.8, 1.25, 0.145, -0.069)
		"gp-extra-300s-60":
			# Rounded fuselage stations aft of the alloy legs, below the wing centre section.
			return _seat(aircraft_id, scale, 0.95, 1.0, 0.075, -0.0973, -0.1088, 0.0, 0.0037, Vector2(0.0, 0.0116))
		"turbo-lumber-evolution":
			# r2 cabin floor behind the crossed cables and both gear legs (Z <= 0.066).
			return _seat(aircraft_id, scale, 0.95, 1.0, 0.198, -0.0965, 0.0, 0.0, 0.0, Vector2(0.0083, 0.0))
		"mega-stick", "mega-stick-glider":
			# Flat floor behind the gear plate (its rear edge is near Z 0.11).
			return _seat(aircraft_id, scale, 0.7, 1.3, 0.26, -0.1476, 0.0, -0.074160009623)
		"mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep", "mega-stick-biplane":
			# Flat floor under the wing; nothing of the gear reaches the centreline here.
			return _seat(aircraft_id, scale, 0.6, 1.3, 0.05, -0.0324, 0.0, 0.042023986578)
		"big-gasser-123":
			# Behind the aluminium gear bow and its screws. The belly rises toward the tail.
			return _seat(aircraft_id, scale, 0.75, 1.4, 0.24, -0.0988, 0.0, 0.08766826044703596, 0.0, Vector2(0.0, 0.0280))
		"impulso-xl":
			# Flat floor under the wing, aft of the 4 mm step at Z 0.37.
			return _seat(aircraft_id, scale, 0.9, 1.0, 0.50, -0.1030, 0.29, 0.0, 0.0, Vector2(0.0, 0.0011))
		"a10-thunderbolt":
			# Bare belly between the centreline pylon (ends near Z 0.29) and the aft antennas (from Z 0.63).
			# The mains fold into the sponsons and the nose leg folds forward, so no wheel comes near.
			return _seat(aircraft_id, scale, 0.8, 1.3, 0.46, -0.0386, 0.0, 0.0, 0.0, Vector2(0.0, 0.0122))
	# Extra 300 EP leaves 7 mm to the ground and Twin Porter less than nothing behind its nose.
	# The MoonRunner belly lands. Other visuals need their own measured seat.
	return {}


static func _seat(id: String, scale: float, minimum: float, size: float, aft: float,
		roof: float, le := 0.0, thrust := 0.0, slope_allowance := 0.0, gap := Vector2.ZERO) -> Dictionary:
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
		# Drawing only: how far the skin rises above the pod roof at its front and rear edge. A filler block closes it.
		filler = gap * scale,
	}
