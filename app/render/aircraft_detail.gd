extends RefCounted
## Screen-space LOD stays in Godot's renderer. Only a model bind or a player
## preference change writes instance settings; flight has no visibility polling.

const MegaStickCovering := preload("res://aircraft/mega_stick_covering.gd")
const GROUP := &"openrc_aircraft_detail"
const DETACHED_LEVEL := &"openrc_detached_detail"
const ORIGINAL := &"openrc_aircraft_detail_original"
const INTERIOR := &"openrc_aircraft_enclosed_part"
const INTERIOR_SHADOW := &"openrc_aircraft_enclosed_shadow"
const EXTRA := "extra-300-electric"
const BIG_GASSER := "big-gasser-123"
# The Extra's wing covering and cowl hide these materials. Never cull a
# mixed-material assembly if one of its surfaces is part of the silhouette.
const ENCLOSED := [
	"Balsa_veta_Y", "Balsa_veta_X", "Contrachapado_Abedul", "Cobre_Esmaltado",
	"Estator_Epoxi", "Iman_Neodimio_Niquel", "LiPo_Termo", "LiPo_Etiqueta",
	"ESC_Termo", "Receptor", "Cable_Rojo", "Cable_Negro", "Cable_Amarillo",
	"Oro_Conector", "Goma_Pasacables_Servo", "Servo_Carcasa",
]
## Small parts lying against the skin or inside a shape that already casts, by family. The shadow
## passes repeat every one of these meshes, and their own shadow falls inside the airframe's.
const FLUSH := {
	# The Mustang builder splits cowl_band and anti_glare out of the fuselage skin for paint.
	"p51d-mustang-120": ["cowl_screws", "carb_throat", "scoop_throat", "scoop_outlet", "hood_*", "cockpit_tub", "gunsight*",
		"armour_plate", "tail_well", "tail_seals", "wheel_well_*", "*_fittings", "gun_port_*", "fuel_cap_*", "nav_light_*",
		"landing_lamp_*", "root_fillet_*", "stab_fillet_*", "exhaust_*", "pilot_kit", "pilot_neck",
		"pilot_goggles", "tail_light", "*_tab*", "wheel_*_hub", "arm_*"],
}
static var _level := "balanced"


static func apply(tree: SceneTree, config: Dictionary) -> void:
	var level := str(config.get("aircraft_detail", "balanced"))
	if level not in ["low", "balanced", "full"]: level = "balanced"
	if level == _level: return
	_level = level
	for plane: Node3D in tree.get_nodes_in_group(MegaStickCovering.GROUP):
		if not MegaStickCovering.set_detail(plane, level):
			push_error("Could not apply Mega Stick aircraft detail")
	for node: Node in tree.get_nodes_in_group(GROUP):
		_apply_mesh(node as MeshInstance3D)


static func bind(root: Node3D, family: String) -> void:
	# Home can prepare a model off-tree or detach the whole scene between visits.
	# Neither receives live group updates. Catch up before the first draw.
	_remember_detail(root)
	root.tree_exiting.connect(_remember_detail.bind(root))
	root.tree_entered.connect(_resume_detail.bind(root))
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null: continue
		mi.set_meta(ORIGINAL, Vector2(mi.lod_bias, mi.visibility_range_end))
		if family == EXTRA:
			if _enclosed(mi.mesh): mi.set_meta(INTERIOR, true)
			# A scuff is a mark on covering or paint. Wires, the pilot, motor
			# windings and ribs need neither a contact BVH nor stain geometry.
			var part := String(mi.name)
			if not (part.begins_with("Film_") or part == "Capota" or part.begins_with("Capota_")):
				mi.set_meta(&"airframe_scuff_skip", true)
		elif family == BIG_GASSER and not _gasser_skin(mi):
			mi.set_meta(&"airframe_scuff_skip", true)
		mi.add_to_group(GROUP, true)
		_apply_mesh(mi)


static func _remember_detail(root: Node3D) -> void:
	root.set_meta(DETACHED_LEVEL, _level)


## Low may have skipped a frame library. An idle prediction must never
## synchronously load that missing input when the player raises detail.
static func can_resume_cached(root: Node3D) -> bool:
	if root.get_meta(DETACHED_LEVEL, _level) == _level or not root.is_in_group(MegaStickCovering.GROUP):
		return true
	var family: String = root.get_meta("covering_family")
	for path in MegaStickCovering.resources(family, _level, root.get_meta("vehicle_paint", "")):
		if not ResourceLoader.has_cached(path): return false
	return true


static func _resume_detail(root: Node3D) -> void:
	var previous: String = root.get_meta(DETACHED_LEVEL)
	root.remove_meta(DETACHED_LEVEL)
	if previous == _level: return
	if root.is_in_group(MegaStickCovering.GROUP) and not MegaStickCovering.set_detail(root, _level):
		push_error("Could not restore Mega Stick aircraft detail")
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.is_in_group(GROUP): _apply_mesh(mi)


## The v19 exports merge wood, cockpit and film into different assemblies
## per finish. Admit an assembly when any surface carries exterior skin.
## This only filters stain queries. Transparent still shows the structure.
static func _gasser_skin(mi: MeshInstance3D) -> bool:
	if String(mi.name).begins_with("Capota"): return true
	for surface in mi.mesh.get_surface_count():
		var material := mi.mesh.surface_get_material(surface)
		if material == null: return true
		var label := String(material.resource_name)
		# Base and Transparent wheel pants share red paint with cockpit details.
		if label == "Pintura_Roja" or label.begins_with("Canopy_") or label.begins_with("Film_") \
				or label.contains("Carenado") or label.contains("Capota"):
			return true
	return false


## BG-07. Only the stain BVH needs a subset of a mixed assembly. The imported
## mesh and paint overrides stay intact, even for the transparent covering.
static func scuff_faces(root: Node3D, mesh: Mesh) -> PackedVector3Array:
	var faces := mesh.get_faces()
	if root.get_meta("aircraft_id", "") != BIG_GASSER or not mesh is ArrayMesh:
		return faces
	var assembly := mesh as ArrayMesh
	var result := PackedVector3Array()
	var offset := 0
	var start := 0
	# get_faces() concatenates triangle surfaces in order. Copy contiguous
	# exterior spans in native code. Preserve unknown materials and layouts.
	for i in assembly.get_surface_count():
		if assembly.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			return faces
		var count := assembly.surface_get_array_index_len(i)
		if count == 0: count = assembly.surface_get_array_len(i)
		if count <= 0 or count % 3 != 0 or offset + count > faces.size():
			return faces
		var material := assembly.surface_get_material(i)
		var label := String(material.resource_name) if material != null else ""
		if label in ENCLOSED or label.begins_with("Casco_") or label.begins_with("Piloto_") \
				or label in ["Asiento_Carbono", "Tablero_Serigrafia_v8", "Cuero_Negro"]:
			if offset > start: result.append_array(faces.slice(start, offset))
			start = offset + count
		offset += count
	if start == 0 or offset != faces.size(): return faces
	if start < offset: result.append_array(faces.slice(start))
	return result


static func _enclosed(mesh: Mesh) -> bool:
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface)
		if material == null or String(material.resource_name) not in ENCLOSED: return false
	return mesh.get_surface_count() > 0


## For an intact aircraft about to fly: the opaque covering around the enclosed
## parts already casts their whole silhouette, so they leave the shadow passes.
## Inspection and Workshop views never call this and keep every shadow.
static func conceal_enclosed_shadows(root: Node3D) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not mi.has_meta(INTERIOR) or mi.has_meta(INTERIOR_SHADOW): continue
		mi.set_meta(INTERIOR_SHADOW, mi.cast_shadow)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The same for an intact aircraft's flush parts. They stay visible at every distance.
static func conceal_flush_shadows(root: Node3D) -> void:
	var patterns: Array = FLUSH.get(root.get_meta("aircraft_id", ""), [])
	if patterns.is_empty(): return
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var part := String(mi.name)
		if patterns.any(func(pattern: String) -> bool: return part.match(pattern)):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A separated wing exposes its ribs. The prepared copy keeps normal mesh LOD,
## while its internal structure can draw at any distance the author allowed.
static func expose_wreck_mesh(mi: MeshInstance3D) -> void:
	if not mi.has_meta(INTERIOR): return
	var original: Vector2 = mi.get_meta(ORIGINAL)
	mi.visibility_range_end = original.y
	mi.cast_shadow = mi.get_meta(INTERIOR_SHADOW, mi.cast_shadow)
	mi.remove_meta(INTERIOR)


static func level() -> String:
	return _level


## The player's multiplier on every authored mesh LOD bias.
static func lod_factor() -> float:
	return 0.4 if _level == "low" else (2.0 if _level == "full" else 1.0)


## A stock finish can request finer UV detail. Change the pre-preset value,
## so a later quality change still scales the correct paint's bias.
static func set_paint_bias(mi: MeshInstance3D, bias: float) -> void:
	if mi.has_meta(ORIGINAL):
		var original: Vector2 = mi.get_meta(ORIGINAL)
		mi.set_meta(ORIGINAL, Vector2(bias, original.y))
		_apply_mesh(mi)
	else:
		mi.lod_bias = bias


static func _apply_mesh(mi: MeshInstance3D) -> void:
	var original: Vector2 = mi.get_meta(ORIGINAL)
	mi.lod_bias = clampf(original.x * lod_factor(), 0.001, 128.0)
	if mi.has_meta(INTERIOR):
		var distance := 4.0 if _level == "low" else (18.0 if _level == "balanced" else 0.0)
		if original.y > 0.0:
			distance = minf(original.y, distance) if distance > 0.0 else original.y
		mi.visibility_range_end = distance
