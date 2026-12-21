## MGS-04/08. Stock film and timber share the original mechanical rig. Custom
## kits keep their atlas and UV carriers. No tier supplies simulation geometry.
extends RefCounted

const SkinQuality := preload("res://render/skin_quality.gd")
const DIR := "res://assets/aircraft/mega-stick/"
const GROUP := &"mega_stick_covering"


static func _show_frame(level: String, paint: String) -> bool:
	return level != "low" and paint not in ["classic_red", "abisal"]


static func resources(family: String, level: String, paint: String) -> PackedStringArray:
	var paths := PackedStringArray([DIR + family + "-film.res"])
	if _show_frame(level, paint): paths.append(DIR + family + "-frame.res")
	return paths


static func _library(family: String, kind: String) -> MeshLibrary:
	var library := load(DIR + family + "-" + kind + ".res") as MeshLibrary
	if library == null or library.get_meta("rig", "") != "mega-stick-v1/" + family + "/" + kind \
			or str(library.get_meta("geometry_sha256", "")).length() != 64:
		return null
	return library


static func bind(airplane: Dictionary, family: String, custom: bool) -> bool:
	var root: Node3D = airplane.root
	var library := _library(family, "film")
	if library == null: return false
	var carriers := {}
	for mesh: MeshInstance3D in root.find_children("mesh_*", "MeshInstance3D", true, false):
		var mat := mesh.get_active_material(0)
		if mat != null and mat.resource_name == "MS_skin":
			carriers[str(mesh.name).trim_prefix("mesh_")] = mesh
	if library.get_item_list().size() != carriers.size(): return false
	var pivots: Dictionary = library.get_meta("pivots", {})
	var swept := family in ["mega-stick-forward-sweep", "mega-stick-aft-sweep"]
	if pivots.size() != (4 if swept else 0): return false
	for key: String in pivots:
		if not airplane.hinges.has(key) or not carriers.has(key): return false
		var hinge: Dictionary = airplane.hinges[key]
		var pivot: Transform3D = pivots[key]
		var node: Node3D = hinge.node
		if not pivot.is_finite() or not pivot.basis.is_conformal() or carriers[key].get_parent() != node:
			return false
		# Rebase the animation axis while keeping every child at its rest pose.
		var correction := pivot.affine_inverse() * node.transform
		for child: Node3D in node.get_children():
			child.transform = correction * child.transform
		node.transform = pivot
		hinge.rest = pivot.basis
		hinge.axis = pivot.basis.x
		hinge.pivot = pivot.origin
	airplane.visual_pivots = pivots.duplicate()
	var film := StandardMaterial3D.new()
	film.resource_name = "MS_film"
	film.cull_mode = BaseMaterial3D.CULL_DISABLED
	film.albedo_color = Color("ca2635")
	film.roughness = 0.36
	for i in library.get_item_list():
		var group := library.get_item_name(i)
		var carrier := carriers.get(group) as MeshInstance3D
		if carrier == null: return false
		var layer := _layer(carrier, "film_" + group, library.get_item_mesh(i), film)
		if group == "wing_upper":
			if layer.mesh.get_surface_count() != 2: return false
			var struts := StandardMaterial3D.new()
			struts.resource_name = "MS_struts"
			struts.albedo_color = Color("3c3937")
			struts.roughness = 0.42
			struts.cull_mode = BaseMaterial3D.CULL_DISABLED
			layer.set_surface_override_material(1, struts)
		carrier.visible = custom
		layer.visible = not custom
		(carrier if not custom else layer).set_meta("airframe_scuff_skip", true)
	root.set_meta("stock_film", film)
	root.set_meta("film_library", library)
	root.set_meta("covering_family", family)
	root.add_user_signal("covering_changed")
	root.add_to_group(GROUP)
	# Paint application resolves the finish before deciding whether to load wood.
	return true


## The source selector cuts fabric in Blender root coordinates. Keep the
## whole wing, including its controls, on one ruler in the neutral pose.
static func configure_cut(mat: ShaderMaterial, family: String, layer: String) -> void:
	# Rojo clásico is opaque even with the timber installed.
	if mat.get_shader_parameter("part") == 6:
		mat.set_meta("full_shader", mat.get_meta("low_shader"))
		mat.shader = mat.get_meta("low_shader")
	var group := layer.trim_prefix("film_")
	var datum := -1.31
	var slope := 0.0
	match family:
		"mega-stick", "mega-stick-glider": datum = -1.45
		"mega-stick-forward-sweep":
			datum = -1.331682
			slope = tan(deg_to_rad(-5.0))
		"mega-stick-aft-sweep": slope = tan(deg_to_rad(7.5))
	var zone := 0
	match group:
		"core": zone = 0
		"horizontal_tail", "elevator": zone = 2
		"vertical_tail", "rudder": zone = 3
		_:
			zone = 1
			datum = -1.45
			if "_upper" in group: datum += 0.1147 / 0.206
	var span_scale := 1.53 / 1.03 if family == "mega-stick-glider" and zone == 1 else 1.0
	mat.set_shader_parameter("cut", Vector4(zone, datum, slope, span_scale))


static func _layer(carrier: MeshInstance3D, name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var layer := MeshInstance3D.new()
	layer.name = name
	layer.mesh = mesh
	layer.transform = carrier.transform
	layer.set_meta("extras", carrier.get_meta("extras"))
	layer.set_surface_override_material(0, material)
	carrier.get_parent().add_child(layer)
	return layer


## Validate all carriers before adding the first layer. A rejected repaint
## must leave the previous finish, frame and trim settings intact.
static func ensure_frame(root: Node3D, level: String, paint: String) -> bool:
	if not _show_frame(level, paint) or root.has_meta("frame_library"): return true
	var film: MeshLibrary = root.get_meta("film_library")
	var frame := _library(root.get_meta("covering_family"), "frame")
	if frame == null or frame.get_item_list().size() != film.get_item_list().size(): return false
	var carriers := {}
	for i in frame.get_item_list():
		var group := frame.get_item_name(i)
		var carrier := root.find_child("film_" + group, true, false) as MeshInstance3D
		var mesh := frame.get_item_mesh(i)
		if carrier == null or mesh == null or mesh.get_surface_count() == 0: return false
		carriers[i] = carrier
	var wood := StandardMaterial3D.new()
	wood.resource_name = "MS_frame"
	wood.albedo_color = Color("bd925c")
	wood.roughness = 0.79
	for i in carriers:
		var layer := _layer(carriers[i], "frame_" + frame.get_item_name(i), frame.get_item_mesh(i), wood)
		layer.set_meta("airframe_scuff_skip", true)
	root.set_meta("frame_library", frame)
	return true


## Called on paint and live settings changes only. Keep already-bound nodes
## stable for the flight's shadow and wreck references. Low starts without wood.
static func set_detail(root: Node3D, level: String, install_paint := false) -> bool:
	var paint := str(root.get_meta("vehicle_paint", ""))
	if not ensure_frame(root, level, paint): return false
	var clear := _show_frame(level, paint)
	# Only a repaint may change the trim override. Aircraft detail can still
	# switch carriers on the installed paint while a flight is running.
	if install_paint:
		root.set_meta(&"film_trim_override", null if SkinQuality.mode == SkinQuality.FOLLOW else SkinQuality.fine_trim(clear))
	var trim := bool(root.get_meta(&"film_trim_override", clear))
	var film: MeshLibrary = root.get_meta("film_library")
	var identity := str(film.get_meta("geometry_sha256"))
	if clear:
		identity += str(root.get_meta("frame_library").get_meta("geometry_sha256"))
	var digest := identity.sha256_text()
	var changed: bool = root.get_meta("covering_sha256", digest) != digest
	root.set_meta("covering_sha256", digest)
	for layer: MeshInstance3D in root.find_children("frame_*", "MeshInstance3D", true, false):
		layer.visible = clear
		layer.visibility_range_end = 18.0 if level == "balanced" else 0.0
	# Repainting starts from the builder's original material, even while a
	# patterned finish is active. Keep that per-model source in the same tier.
	var stock: StandardMaterial3D = root.get_meta("stock_film")
	_stock_detail(stock, clear)
	for layer: MeshInstance3D in root.find_children("film_*", "MeshInstance3D", true, false):
		var mat := layer.get_active_material(0)
		if mat is StandardMaterial3D and mat != stock:
			_stock_detail(mat, clear)
		elif mat is ShaderMaterial and mat.has_meta("full_shader"):
			mat.shader = mat.get_meta("full_shader" if clear else "low_shader")
			mat.set_shader_parameter("fine_detail", trim)
	if changed:
		# A parked preview may be on the shelf without a live shadow owner.
		root.set_meta("covering_shadow_dirty", true)
		root.emit_signal("covering_changed")
	return true


static func _stock_detail(mat: StandardMaterial3D, clear: bool) -> void:
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if clear else BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.albedo_color.a = 0.46 if clear else 1.0
