## A stock repaint must agree with an independent build and keep one owner of the parked root.
extends SceneTree

const HomeScene := preload("res://ui/home_scene.gd")
const Resources := preload("res://ui/home_preview_resources.gd")
const Paint := preload("res://render/vehicle_paint.gd")
const Detail := preload("res://render/aircraft_detail.gd")
const Exposure := preload("res://render/world/exposure.gd")
const STIK := "jensen-das-ugly-stik-60"
const JET := "sebart-avanti-s-a200-p100rx"
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _snapshot(model: Node3D) -> Dictionary:
	var result := {}
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null: continue
		var row := [node.lod_bias, node.get_meta(Paint.ORIGINAL_LOD_BIAS, -1.0), node.get_meta(Detail.ORIGINAL, Vector2.ZERO)]
		for index in node.mesh.get_surface_count():
			var mat := node.get_active_material(index)
			if mat is StandardMaterial3D:
				row.append([mat.resource_name, mat.albedo_color, mat.emission_enabled, mat.emission, mat.emission_energy_multiplier, mat.roughness, mat.metallic, mat.transparency,
					mat.albedo_texture.resource_path if mat.albedo_texture != null else "",
					mat.metallic_texture.resource_path if mat.metallic_texture != null else "",
					mat.roughness_texture.resource_path if mat.roughness_texture != null else "",
					mat.normal_texture.resource_path if mat.normal_texture != null else ""])
			elif mat is ShaderMaterial:
				row.append(mat.shader.resource_path if mat.shader != null else "")
			else:
				row.append(null)
		# Unnamed procedural meshes get process-global serials on each build.
		# Compare their actual position in the hierarchy instead.
		var path := ""
		var part: Node = node
		while part != model:
			var label := str(part.name)
			if label.begins_with("@"): label = "@%d" % part.get_index()
			path = "/" + label + path
			part = part.get_parent()
		result[path] = row
	return result


func _wait(scene: Node) -> void:
	var until := Time.get_ticks_msec() + 15000
	while scene.preview_pending and Time.get_ticks_msec() < until:
		await process_frame


func _run() -> void:
	var resources := Resources.new()
	root.add_child(resources)
	Detail.apply(self, {"aircraft_detail": "low"})
	var scene := HomeScene.new(STIK)
	scene.preview_resources = resources
	root.add_child(scene)
	await process_frame
	Exposure.set_value(8.0) # an evening exposure: a glowing finish must be held at it, repainted or new
	for route: Array in [[STIK, "silver_ace", "honeybee", ""], [JET, "elan_35", "jeti_ruby", ""],
			["monster-car-2", "azul_electrico", "field_service_27", "baja_46", "naranja_lava", ""],
			["mt8-bisonte", "azul_glaciar", "verde_militar", "amarillo_rayo", ""]]:
		var id: String = route[0]
		_check(id + " base", scene.show_aircraft(id))
		var model: Node3D = scene.airplane.root
		var shape: Dictionary = scene._preview_geometry[id].shape
		var original := _snapshot(model)
		for skin: String in route.slice(1):
			var key := HomeScene._preview_key(id, skin)
			var old := scene._shown_key
			scene.request_aircraft(id, skin)
			await _wait(scene)
			_check(key + " ready", scene.preview_state() == "ready" and scene._shown_key == key)
			_check(key + " same model", scene.airplane.root == model and model.get_meta("vehicle_paint", "") == skin)
			_check(key + " owns geometry", is_same(scene._preview_geometry[scene._shown_key].shape, shape)
				and not scene._preview_models.has(old) and not scene._preview_geometry.has(old)
				and not scene._preview_order.has(old) and scene._preview_order.back() == key)
			var fresh := HomeScene._build_model(id, skin)
			if not fresh.has("vehicle"):
				HomeScene.World.dress_aircraft(fresh.root, scene._lighting)
			var actual := _snapshot(scene.airplane.root)
			var expected := _snapshot(fresh.root)
			_check(key + " matches new build", actual == expected)
			if actual != expected:
				for path: String in actual:
					if actual[path] != expected.get(path):
						print("Mismatch ", path, " ", actual[path], " vs ", expected.get(path))
						break
			# Keep overrides alive through RID teardown on the headless renderer.
			var keep: Array[Material] = []
			for node: MeshInstance3D in fresh.root.find_children("*", "MeshInstance3D", true, false):
				for surface in node.get_surface_override_material_count():
					keep.append(node.get_surface_override_material(surface))
			fresh.root.free()
			keep.clear()
		_check(id + " returned to original", original == _snapshot(scene.airplane.root))
		var body: String = {"mt8-bisonte": "sierra_74", "monster-car-2": "manta_09"}.get(id, "")
		if not body.is_empty():
			scene.request_aircraft(id, body)
			await _wait(scene)
			var swapped: Node3D = scene.airplane.root
			var fresh := HomeScene._build_model(id, body)
			_check(body + " installs its own shell and geometry", scene.preview_state() == "ready"
				and scene._shown_key == HomeScene._preview_key(id, body) and swapped != model
				and not is_same(scene._preview_geometry[scene._shown_key].shape, shape)
				and _snapshot(swapped) == _snapshot(fresh.root))
			fresh.root.free()
			scene.request_aircraft(id, "")
			await _wait(scene)
			_check(body + " restores the factory shell", scene.preview_state() == "ready"
				and scene.airplane.root != swapped and _snapshot(scene.airplane.root) == original)
	# Reject even after staging a change to an earlier surface.
	var base: Node3D = scene.airplane.root
	var saved := _snapshot(base)
	var meshes := base.find_children("*", "MeshInstance3D", true, false)
	var last := meshes.back() as MeshInstance3D
	last.set_meta(Paint.ORIGIN_MESH_META, last.mesh)
	_check("late incompatibility", not Paint.repaint_parked(base, "mt8-bisonte", "azul_glaciar"))
	_check("rejection leaves every surface unchanged", saved == _snapshot(base) and base.get_meta("vehicle_paint") == "")
	last.remove_meta(Paint.ORIGIN_MESH_META)
	resources.set_admissions_paused(true)
	scene.request_aircraft("mt8-bisonte", "verde_militar")
	var old_generation := scene._preview_generation
	await process_frame
	scene.request_aircraft("mt8-bisonte", "")
	resources.set_admissions_paused(false)
	scene._repaint_ready(true, "mt8-bisonte", "verde_militar", old_generation)
	await process_frame
	await process_frame
	_check("reversal keeps original", scene._shown_key == "mt8-bisonte" and _snapshot(base) == saved)
	_check("custom paint requires normal build", not Paint.can_repaint(base, "mt8-bisonte", "custom:example"))
	_check("special shader requires normal build", not Paint.can_repaint(base, "guaro3d-twin-porter", "nuit_ivoire"))
	# A future stock finish may touch a lamp lens. Its normal builder must
	# establish light bindings on the new instance before that paint can show.
	base.set_meta("light_material_groups", {"MT8_Paint_Orange": "navigation"})
	scene.request_aircraft("mt8-bisonte", "azul_glaciar")
	await _wait(scene)
	_check("lighting conflict builds independently", scene.airplane.root != base
		and scene._shown_key == "mt8-bisonte#azul_glaciar" and scene.preview_state() == "ready")
	_check("lighting fallback leaves previous root intact", is_instance_valid(base) and _snapshot(base) == saved)
	scene.free()
	HomeScene.discard_parked_preview()
	resources.free()
	await process_frame
	await process_frame
	print("Home parked paint: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
