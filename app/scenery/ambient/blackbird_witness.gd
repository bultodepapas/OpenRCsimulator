## Acoustic witness for the fixed stock Club pilot. Survey the entire triangle
## between the eye and the native crossing window, including intervening frames.
extends RefCounted

const EYE := Vector3(0, 1.7, 0)
const EYE_TOLERANCE := 0.05

var window: Vector3
var clear := false
var route_clear := false


func setup(world: Dictionary, edge: Vector3) -> void:
	window = edge
	clear = not str(world.get("identity", "")).is_empty() and not world.get("proxies", []).is_empty()
	route_clear = clear
	for proxy: Dictionary in world.get("proxies", []):
		# The full exposed route lies in the flat 800 m Club disk. Check
		# the whole east/west strip with the same 19 m hull as native culling.
		if float(proxy.bounds_north_max) >= -edge.z - 19. and float(proxy.bounds_north_min) <= -edge.z + 19. \
				and float(proxy.bounds_east_min) <= 800. and float(proxy.bounds_east_max) >= -800. \
				and -float(proxy.bounds_down_min) >= edge.y - 19. and -float(proxy.bounds_down_max) <= edge.y + 19.:
			route_clear = false

		if overlaps(float(proxy.bounds_north_min), float(proxy.bounds_north_max),
				float(proxy.bounds_east_min), float(proxy.bounds_east_max),
				-float(proxy.bounds_down_max), -float(proxy.bounds_down_min)):
			clear = false


## Conservative vertical and lateral bounds over this obstacle's north interval.
## The whole window is inside the stock field's flat 800 m terrain radius.
func overlaps(n_min: float, n_max: float, e_min: float, e_max: float, low: float, high: float) -> bool:
	if n_max < -EYE_TOLERANCE or n_min > -window.z:
		return false
	var near_t := clampf(n_min / -window.z, 0., 1.)
	var far_t := clampf(n_max / -window.z, 0., 1.)
	var width := far_t * window.x + EYE_TOLERANCE
	return e_min <= width and e_max >= -width \
		and high >= lerpf(EYE.y, window.y, near_t) - EYE_TOLERANCE \
		and low <= lerpf(EYE.y, window.y, far_t) + EYE_TOLERANCE


func visible_from(eye: Vector3, aircraft: Vector3, radius: float) -> bool:
	return clear and eye.distance_to(EYE) <= EYE_TOLERANCE and aircraft.is_finite() \
		and not overlaps(-aircraft.z-radius, -aircraft.z+radius, aircraft.x-radius,
			aircraft.x+radius, aircraft.y-radius, aircraft.y+radius)
