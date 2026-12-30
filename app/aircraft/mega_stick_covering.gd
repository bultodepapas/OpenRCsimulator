## MGS-04/08. Stock film and timber share the original mechanical rig. Custom
## kits keep their atlas and UV carriers. No tier supplies simulation geometry.
extends RefCounted

const DIR := "res://assets/aircraft/mega-stick/"
const FIXED_WINGS := ["wing_left", "wing_right", "wing_upper"]
const GROUP := &"mega_stick_covering"


static func _show_frame(level: String, paint: String) -> bool:
	return level != "low" and paint not in ["classic_red", "abisal", "abisal_organico", "lazos_de_palacio", "vuelo_rosa", "ojo_del_tiempo",
		"curare_jade", "plata_estelar", "invierno_bordado", "cromo_espejo",
		"cromo_bronce", "cromo_placa", "chapa_remachada", "carbono_hierro",
		"carbono_negro", "dona_expres", "correo_estelar", "orbital_courier",
		"hangar_gris", "cruz_alpina", "azul_oro", "aire_37",
		"tigres", "tigres_taller", "plumas", "plumas_exhibicion",
		"perfil_aguila", "aguila_luz", "aguila_abanico", "aguila_espectro",
		"aguila_perfil", "aguila_carriles", "aguila_pico", "orbital_blanco",
		"orbital_teselas", "orbital_reentrada",
	]


static func resources(family: String, level: String, paint: String) -> PackedStringArray:
	var paths := PackedStringArray([DIR + family + "-film.res"])
	if level != "low": paths.append(DIR + family + "-hardware.res")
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
		if mesh.name in [&"mesh_engine", &"mesh_gear"]:
			# Keep paint's source independent of the shared GLB and of the spinner.
			var metal := mat.duplicate() as StandardMaterial3D
			metal.vertex_color_use_as_albedo = true
			mesh.set_surface_override_material(0, metal)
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
	_rake_steering(airplane.gear.steering)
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
	var group := layer.trim_prefix("film_")
	# Keep the installed skin tier when the live aircraft detail changes.
	# Ailerons and flaps share the wing chart but have no transparent panels.
	if mat.has_meta("window_shader"):
		var fixed := group in FIXED_WINGS
		mat.set_shader_parameter("fixed_wing", fixed)
		if fixed:
			var compact: bool = mat.shader == mat.get_meta("low_shader")
			mat.set_meta("full_shader", mat.get_meta("window_low_shader" if compact else "window_shader"))
			mat.set_meta("low_shader", mat.shader)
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


## The tail wire runs up the rudder's raked hinge line, so it must turn about that line. The importer lets steering
## pivots turn about the airplane's vertical; move the rake from the authored node to the mount above the turn.
static func _rake_steering(steering: Node3D) -> void:
	var mount := steering.get_parent() as Node3D
	var wire := steering.get_child(0) as Node3D
	var rake := wire.basis
	mount.basis *= rake
	steering.position = rake.inverse() * steering.position
	wire.basis = Basis.IDENTITY


## Preserve the four live nodes, including wheel pivots and finish overrides.
## The cold Low path retains the compact GLB and never loads this library.
static func _ensure_hardware(root: Node3D, level: String) -> bool:
	if level == "low" or root.has_meta("hardware_library"): return true
	var library := _library(root.get_meta("covering_family"), "hardware")
	if library == null: return false
	var pending := ["engine", "gear", "wheel_left", "wheel_right"]
	var carriers := {}
	for i in library.get_item_list():
		var key := library.get_item_name(i)
		if not pending.has(key): return false
		pending.erase(key)
		var node := root.find_child("mesh_" + key, true, false) as MeshInstance3D
		var replacement := library.get_item_mesh(i)
		if node == null or replacement == null or replacement.get_surface_count() != 1: return false
		carriers[i] = {path = root.get_path_to(node), low = node.mesh}
	if not pending.is_empty(): return false
	root.set_meta("hardware_library", library)
	root.set_meta("hardware_carriers", carriers)
	return true


static func _hardware_detail(root: Node3D, level: String) -> String:
	if not root.has_meta("hardware_library"): return ""
	var library: MeshLibrary = root.get_meta("hardware_library")
	var carriers: Dictionary = root.get_meta("hardware_carriers")
	for i in carriers:
		var node := root.get_node(carriers[i].path) as MeshInstance3D
		var mesh: Mesh = carriers[i].low if level == "low" else library.get_item_mesh(i)
		if mesh == node.mesh: continue
		var finish := node.get_active_material(0)
		node.mesh = mesh
		node.set_surface_override_material(0, finish)
		if finish is ShaderMaterial and finish.has_meta("paint_in_pivot"):
			var bounds := node.get_aabb()
			finish.set_shader_parameter("diameter", bounds.size.y)
			finish.set_shader_parameter("mesh_y_min", bounds.position.y)
	return "" if level == "low" else str(library.get_meta("geometry_sha256"))


## Validate all carriers before adding the first layer. A rejected repaint
## must leave the previous finish, frame and trim settings intact.
static func ensure_frame(root: Node3D, level: String, paint: String) -> bool:
	if not _ensure_hardware(root, level): return false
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
	root.set_meta("frame_wood", wood)
	root.set_meta("frame_library", frame)
	return true


# The frame library is shared. Tint only the installed instance, including
# timber first loaded by a Low → Full switch after the skin was applied.
static func _frame_finish(root: Node3D, paint: String) -> void:
	if not root.has_meta("frame_library") or root.get_meta("frame_finish", "") == paint:
		return
	var colors := PackedStringArray()
	var metal := 0.0
	match paint:
		"derrame_carbono":
			colors.append("28292e")
			metal = 0.21
		"derrame_plata":
			colors.append("d4d8de")
			metal = 0.69
		"derrame_policromo", "derrame_cobalto", "cristal_interior", "cristal_rines", "cristal_acrilico", "cristal_goma":
			colors = PackedStringArray(["1baeba", "c94d86", "eab038"])
	var wood: StandardMaterial3D = root.get_meta("frame_wood")
	var finishes: Array = root.get_meta("frame_palette", [])
	# Keep the palette alive for the lifetime of the installed geometry.
	# No additional material is needed until the first tinted repaint.
	while finishes.size() < colors.size():
		finishes.append(wood.duplicate())
	if not colors.is_empty():
		root.set_meta("frame_palette", finishes)
		for i in colors.size():
			var finish: StandardMaterial3D = finishes[i]
			finish.albedo_color = Color(colors[i])
			finish.metallic = metal
			finish.roughness = 0.27 if metal > 0.0 else 0.43
	var index := 0
	for layer: MeshInstance3D in root.find_children("frame_*", "MeshInstance3D", true, false):
		layer.set_surface_override_material(0, wood if colors.is_empty() else finishes[index % colors.size()])
		index += 1
	root.set_meta("frame_finish", paint)


## Called on paint and live settings changes only. Keep already-bound nodes
## stable for the flight's shadow and wreck references. Low starts without wood.
static func set_detail(root: Node3D, level: String) -> bool:
	var paint := str(root.get_meta("vehicle_paint", ""))
	if not ensure_frame(root, level, paint): return false
	var clear := _show_frame(level, paint)
	if clear: _frame_finish(root, paint)
	var film: MeshLibrary = root.get_meta("film_library")
	var wings_only := paint == "armadura_carmesi"
	var identity := str(film.get_meta("geometry_sha256")) + _hardware_detail(root, level)
	if clear:
		identity += str(root.get_meta("frame_library").get_meta("geometry_sha256"))
		if wings_only: identity += "/fixed-wings"
	var digest := identity.sha256_text()
	var changed: bool = root.get_meta("covering_sha256", digest) != digest
	root.set_meta("covering_sha256", digest)
	for layer: MeshInstance3D in root.find_children("frame_*", "MeshInstance3D", true, false):
		layer.visible = clear and (not wings_only or str(layer.name).trim_prefix("frame_") in FIXED_WINGS)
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
			if clear and mat.has_meta("window_shader"):
				mat.set_shader_parameter("range_limited", level == "balanced")
	if changed:
		# A parked preview may be on the shelf without a live shadow owner.
		root.set_meta("covering_shadow_dirty", true)
		root.emit_signal("covering_changed")
	return true


static func _stock_detail(mat: StandardMaterial3D, clear: bool) -> void:
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if clear else BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.albedo_color.a = 0.46 if clear else 1.0
