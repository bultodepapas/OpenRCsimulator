## Short clumps in the mower's lee beside the pit slabs, batched with the field vegetation.
extends RefCounted

const Plants := preload("res://scenery/imported_vegetation.gd")
const ImportedGrass := preload("res://scenery/imported_near_grass.gd")
const NearGrass := preload("res://render/near_grass.gd")
const Support := preload("res://scenery/support_surfaces.gd")
const Palette := preload("res://scenery/palette.gd")
const SHORT := "grass_lolipop_small"
const TALL := "grass_lolipop_tall"


static func append(batches: Dictionary, shelters: Dictionary, field: Dictionary, scenery: Dictionary,
		lake: Dictionary, quality: String, extra_exclusions: Array = []) -> int:
	if quality == "low" or shelters.is_empty():
		return 0
	var footprints := ImportedGrass.exclusions_for(scenery, lake)
	var triangles := 0
	for shelter: Dictionary in shelters.values():
		# Only this foundation's 40 cm mowing clearance is planted. Paths, neighbouring
		# buildings, the water, and every managed field surface retain their clearance.
		var others := footprints.filter(func(f: Dictionary) -> bool: return f.id != shelter.footprint_id)
		others.append_array(extra_exclusions)
		var xf: Transform3D = shelter.xf
		# The 30 m grass search radius encloses this 28.6 m slab in any orientation.
		var nearby := ImportedGrass._nearby_exclusions(-xf.origin.z, xf.origin.x, others)
		triangles += _plant_edges(batches, xf, shelter.seed, quality, field, nearby)
	return triangles


static func _plant_edges(batches: Dictionary, xf: Transform3D, seed: int, quality: String,
		field: Dictionary, exclusions: Array) -> int:
	var slab: Dictionary = Support.SURFACE_SPECS.pit_shelter
	var source_counts := {SHORT: int(Plants.get_asset(SHORT).source_triangles),
		TALL: int(Plants.get_asset(TALL).source_triangles)}
	var triangles := 0
	for side: float in [-1.0, 1.0]:
		for post in 9:
			var patch := post + (9 if side > 0.0 else 0)
			var x := (post - 4) * 3.5
			# The front has gaps for foot traffic. At the rear, runoff feeds wider patches.
			var front := side < 0.0
			var count := (4 if front else 6) + int(3.0 * Palette.hash01(seed, patch, 10))
			var spread := lerpf(0.26, 0.64 if front else 1.08, Palette.hash01(seed, patch, 11))
			for i in count:
				if quality == "balanced" and i % 2 != 0:
					continue
				var key := 16 * patch + i
				# Low shoots root right at the concrete. Their tips remain below the
				# 100 mm top. The taller clumps stand clear of the exposed edge.
				var at_curb := i < 3
				var tall := not at_curb and Palette.hash01(seed, key, 12) > (0.76 if front else 0.47)
				var asset := TALL if tall else SHORT
				var size := Palette.hash01(seed, key, 13)
				var h := lerpf(0.10, 0.19, size) if tall else lerpf(0.05, 0.09, size)
				var dx := (Palette.hash01(seed, key, 14) * 2.0 - 1.0) * spread
				# Both scanned clumps fit within a radius of 0.85 times their height.
				var offset := h * 0.86 + 0.008 + 0.095 * Palette.hash01(seed, key, 15)
				if at_curb:
					offset = lerpf(0.016, 0.038, Palette.hash01(seed, key, 15))
				var p := xf * Vector3(x + dx, 0.0, side * (float(slab.half_depth_m) + offset))
				if not NearGrass.accepts(-p.z, p.x, field, exclusions):
					continue
				var yaw := TAU * Palette.hash01(seed, key, 16)
				var placement := Plants.fit_to_height(asset, h, Transform3D(Basis(Vector3.UP, yaw), p))
				var tint := Color.WHITE.darkened(0.14 * Palette.hash01(seed, key, 17))
				if not Plants.queue(batches, asset, placement, seed + key, "", tint).is_empty():
					triangles += int(source_counts[asset])
	return triangles
