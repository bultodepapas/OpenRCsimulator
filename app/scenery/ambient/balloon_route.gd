## Stock Club solo pass. Called once on the installed, validated field inventory.
## Any admitted wind follows a diameter of the ellipse centred 520 m north
## (135 m north radius, 495 m east radius). Its farthest point is under 734 m
## from the pilot, inside the flat 800 m horizon. Survey the bounding rectangle
## with a margin for the rig, envelope and the final 20 Hz interpolation step.
extends RefCounted


static func clear(world: Dictionary) -> bool:
	if str(world.get("identity", "")).is_empty() or world.get("proxies", []).is_empty():
		return false
	for p: Dictionary in world.proxies:
		if float(p.bounds_north_max) < 375.0 or float(p.bounds_north_min) > 665.0 \
				or float(p.bounds_east_max) < -506.0 or float(p.bounds_east_min) > 506.0:
			continue
		# Minimum permitted centroid 80 m, rig 13.696 m and 0.5 m rotation/
		# sampling margin leave over 40 m above a 25 m obstacle.
		if not float(p.bounds_down_min) >= -25.0:
			return false
	return true
