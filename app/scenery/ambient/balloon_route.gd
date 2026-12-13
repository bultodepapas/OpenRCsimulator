## Stock Club solo pass. Called once on the installed, validated field inventory.
## Expanded hull covers both drift signs through the final interpolation drain.
## This whole rectangle is inside the flat 800 m horizon ring, beyond the 229 m
## flight box and 300 m pilot exclusion. Visual ridges begin at north 1,600 m.
extends RefCounted


static func clear(world: Dictionary) -> bool:
	if str(world.get("identity", "")).is_empty() or world.get("proxies", []).is_empty():
		return false
	for p: Dictionary in world.proxies:
		if float(p.bounds_north_max) < 510.0 or float(p.bounds_north_min) > 530.0 \
				or float(p.bounds_east_max) < -506.0 or float(p.bounds_east_min) > 506.0:
			continue
		# Minimum permitted centroid 90 m, rig 13.696 m and 0.5 m rotation/
		# sampling margin. Round the maximum obstacle top down to 35 m.
		if not float(p.bounds_down_min) >= -35.0:
			return false
	return true
