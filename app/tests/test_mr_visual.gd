## DR-29/30: parked preview parity and independently driven rotor observers.
extends SceneTree

const ViewportColor := preload("res://render/viewport_color.gd")
const Exposure := preload("res://render/world/exposure.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Quality := preload("res://render/skin_quality.gd")
const Visual = preload("res://vehicles/multirotor/multirotor_visual.gd")
const Data = preload("res://physics/multirotor_data.gd")
const Catalog = preload("res://vehicles/multirotor/multirotor_catalog.gd")
const Presentation = preload("res://ui/home_presentation.gd")
const Blur = preload("res://render/propeller_blur.gd")
const Shadow = preload("res://render/shadow.gd")
const Model = preload("res://assets/multirotors/ion-r5/ion_r5.glb")

var checks := 0
var failures := 0


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL: " + label)


func _initialize() -> void:
	_run.call_deferred()


## Compare every visible surface and its transform/material values, including procedural fallback meshes.
static func visible_geometry(node: Node3D) -> Dictionary:
	var out := {}
	for item: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if not item.is_visible_in_tree():
			continue
		var surfaces := []
		for surface in item.mesh.get_surface_count():
			var active := item.get_active_material(surface)
			if active is ShaderMaterial:
				var paint := active as ShaderMaterial
				surfaces.append([var_to_bytes(item.mesh.surface_get_arrays(surface)), paint.shader,
					paint.get_shader_parameter("part"), paint.get_shader_parameter("fine_detail")])
				continue
			var material := active as BaseMaterial3D
			surfaces.append([var_to_bytes(item.mesh.surface_get_arrays(surface)), material.albedo_color,
				material.metallic, material.roughness, material.transparency, material.albedo_texture,
				material.normal_texture, material.uv1_scale, material.clearcoat])
		out[str(node.get_path_to(item))] = [Blur.relative(node, item), surfaces]
	return out


func _run() -> void:
	var loaded := Data.load_file(Catalog.DATA_PATH)
	var prepared := Data.prepare(loaded.data, loaded.sha256)
	check("stock data prepares", prepared.ok)
	if not prepared.ok:
		quit(1)
		return
	_check_diode_banks(prepared.prepared)
	if DisplayServer.get_name() != "headless":
		await _check_diode_pixels(prepared.prepared)
	await compare(prepared.prepared, "res://assets/multirotors/missing-preview.glb")
	var saved := Quality.mode
	for tier: String in Quality.TIERS:
		Quality.mode = tier
		for skin: String in ["apex_solar", "copperline", "prism_venom", ""]:
			await compare(prepared.prepared, Visual.MODEL_PATH, skin)
	Quality.mode = saved
	print("MR visual: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_carbon(body: MeshInstance3D, skin: String) -> void:
	var tier := Quality.level()
	var found := 0
	for i in body.mesh.get_surface_count():
		var source := body.mesh.surface_get_material(i) as StandardMaterial3D
		if source.resource_name not in ["ION_Carbon_16", "ION_Carbon_17"]:
			continue
		found += 1
		var face := source.resource_name == "ION_Carbon_17"
		var active := body.get_active_material(i)
		var label := "%s %s %s" % [tier, skin, source.resource_name]
		check(label + " imported carbon stays unpainted",
			source.albedo_texture == null and source.normal_texture == null)
		if skin.is_empty():
			var carbon := active as StandardMaterial3D
			check(label + " twill follows the frame and retains the cut edge",
				carbon != null and carbon.albedo_texture != null and carbon.uv1_triplanar
				and not carbon.uv1_world_triplanar and carbon.roughness == source.roughness
				and carbon.clearcoat_enabled == face
				and carbon.normal_enabled == (tier != "low")
				and (carbon.normal_texture != null) == (tier != "low"))
		elif face and skin != "apex_solar":
			check(label + " uses its authored shader", active is ShaderMaterial)
		elif skin != "prism_venom":
			check(label + " keeps unmodified carbon", active == source)
	check("both carbon finishes found", found == 2)


func compare(data: Dictionary, path: String, skin := "") -> void:
	var parked := Visual.new()
	var flight := Visual.new()
	check("parked visual builds", parked.build(data, path, false, false, skin))
	check("default flight visual builds", flight.build(data, path, true, true, skin))
	root.add_child(parked.root)
	root.add_child(flight.root)
	await process_frame
	if flight.complete_rotors:
		check("only powered flights batch four diode glows", parked._glows == null and flight._glows.multimesh.visible_instance_count == 4)
		check("two front and two rear diode banks project from the flown ION enclosure",
			flight._indicators.size() == 2 and flight._indicators.all(func(indicator) -> bool:
				return indicator._lights.size() == 2 and indicator._lights.all(func(light: Light3D) -> bool:
					return light.is_visible_in_tree() and light.light_color == indicator._material.emission)))
		check("parked electronics keep their original lenses and darken their own emitters",
			parked._indicators.all(func(indicator) -> bool:
				return not indicator._material.emission_enabled and indicator._lights.is_empty()))
	check("preview retains Home shadow extent before any flight pose", Shadow.model_extent(parked.root).is_equal_approx(Shadow.model_extent(flight.root)))
	var body := PackedFloat64Array([2.0, 4.0, -1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var stopped := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	parked.pose(body, stopped, 0.0)
	flight.pose(body, stopped, 0.0)
	if flight.complete_rotors:
		_check_carbon(parked.root.find_child("ION_R5_body", true, false), skin)
		var saved_level := ScenePolicy.level
		ScenePolicy.level = 1
		flight.update_lights()
		check("Essential preserves powered diode lenses without local lights on a held pose",
			flight._indicators.all(func(indicator) -> bool:
				return indicator._material.emission_enabled and indicator._lights.all(func(light: Light3D) -> bool:
					return not light.visible and light.light_energy == 0.0)))
		ScenePolicy.level = 4
		flight.update_lights()
		check("Decorative restores the four powered diode spills on the same pose",
			flight._indicators.all(func(indicator) -> bool: return indicator._lights.all(func(light: Light3D) -> bool:
				return light.is_visible_in_tree() and light.light_energy > 0.0)))
		ScenePolicy.level = saved_level
		flight.update_lights()
	if skin == "apex_solar":
		for blade: MeshInstance3D in parked.root.find_children("ION_R5_blades_*", "MeshInstance3D", true, false):
			var front := Blur.relative(parked.root, blade).origin.z < 0.0
			var color := (blade.get_active_material(0) as BaseMaterial3D).albedo_color
			check("Apex Solar separates front and rear props", color.r > color.b if front else color.b > color.r)
	var before := visible_geometry(parked.root)
	check("preview retains exact visible geometry, transforms and materials", before == visible_geometry(flight.root))
	check("preview retains Home bounds", Presentation.mesh_bounds(parked.root, parked.root) == Presentation.mesh_bounds(flight.root, flight.root))
	check("preview retains camera mount and fallback classification", parked.fpv_mount_frd == flight.fpv_mount_frd
		and parked.fixture == flight.fixture and parked.complete_rotors == flight.complete_rotors)
	check("preview creates no rotor blur nodes", parked.rotors.size() == 4
		and parked.rotors.all(func(r: Dictionary) -> bool: return r.blur == null))
	check("flight creates four manually driven observers", flight.rotors.size() == 4
		and flight.rotors.all(func(r: Dictionary) -> bool: return r.blur != null and not r.blur.is_processing()))
	flight.prepare_rotor_draw(true)
	check("covered draw exercises both fade surfaces without spinning the rotors", flight.rotors.all(func(r: Dictionary) -> bool:
		return r.blur.blur > 0.0 and r.blur.blur < 1.0 and r.speed == 0.0 and r.phase == 0.0))
	if skin in ["copperline", "prism_venom"]:
		for rotor: Dictionary in flight.rotors:
			var observer := rotor.blur as Blur
			var blade := observer._fade_materials.front() as ShaderMaterial
			# Empty radial bands can also contribute a plain transparent material.
			check("%s blades and swept discs use separate opacity controls" % skin, blade != null
				and is_equal_approx(blade.get_shader_parameter("rotor_opacity"), 1.0 - observer.blur)
				and observer._disc_materials.any(func(disc: Material) -> bool:
					return disc is ShaderMaterial and disc != blade and disc.shader == blade.shader \
						and disc.get_shader_parameter("swept_disc") and disc.get_shader_parameter("rotor_opacity") > 0.0))
		var frame := parked.root.find_child("ION_R5_body", true, false) as MeshInstance3D
		var finishes := {}
		for i in frame.mesh.get_surface_count():
			var paint := frame.get_active_material(i) as ShaderMaterial
			if paint != null:
				finishes[paint.resource_name] = paint
		if skin == "prism_venom":
			check("Prism Venom binds separate opal and battery shaders", finishes.has_all(["ION_Carbon_17", "ION_LiPo_28"])
				and finishes.ION_Carbon_17.shader != finishes.ION_LiPo_28.shader)
			for rotor: Dictionary in parked.rotors:
				var front := (rotor.pivot as Node3D).position.z < 0.0
				var blades := rotor.pivot.find_child("ION_R5_blades_*", false, false) as MeshInstance3D
				var bell := rotor.pivot.find_child("ION_R5_bell_*", false, false) as MeshInstance3D
				var film := blades.get_active_material(0) as ShaderMaterial
				check("front and rear films stay off the gold motor hubs", film != null
					and film.get_shader_parameter("part") == (2 if front else 1)
					and (bell.get_active_material(0) as ShaderMaterial).shader != film.shader)
		else:
			check("brushed arm faces leave the carbon edges intact", finishes.has("ION_Carbon_17")
				and finishes.ION_Carbon_17.get_shader_parameter("brushing") is Texture2D and not finishes.has("ION_Carbon_16"))
			check("passive filters and lens are glazed separately from powered diodes", finishes.has_all(
				["ION_LED_18", "ION_LED_20", "ION_LED_22", "ION_Optics_08"]) and parked._indicators.size() == 2)
	flight.prepare_rotor_draw(false)
	check("handoff restores the complete parked geometry", before == visible_geometry(flight.root))
	flight.pose(body, PackedFloat64Array([0.0, 60.0, 500.0, 1500.0]), 0.016)
	check("each rotor retains its independent achieved-RPM blur", flight.blur_fraction(0) == 0.0
		and flight.blur_fraction(1) > 0.0 and flight.blur_fraction(1) < 1.0
		and flight.blur_fraction(2) == 1.0 and flight.blur_fraction(3) == 1.0)
	check("flight fades do not mutate the parked model", before == visible_geometry(parked.root))
	var phase := float(flight.rotors[3].phase)
	body[0] = 12.0
	body[2] = -5.0
	flight.pose(body, PackedFloat64Array([0.0, 60.0, 500.0, 1500.0]), 0.0)
	check("held frame preserves phase", float(flight.rotors[3].phase) == phase)
	check("unchanged RPM still follows body motion", flight.rotors.all(func(r: Dictionary) -> bool:
		return r.blur.global_transform.is_equal_approx(r.pivot.global_transform)))
	var phases := flight.rotors.map(func(r: Dictionary) -> float: return r.phase)
	flight.pose(body, stopped, 0.0)
	check("stopping preserves each rotor phase", phases == flight.rotors.map(func(r: Dictionary) -> float: return r.phase))
	var restored := visible_geometry(flight.root)
	check("stopping restores every original surface and material at its retained phase", before.size() == restored.size()
		and before.keys().all(func(key: String) -> bool: return restored.has(key) and before[key][1] == restored[key][1]))
	flight.root.free()
	check("retiring flight preserves the parked model", before == visible_geometry(parked.root))
	parked.root.free()


func _check_diode_banks(data: Dictionary) -> void:
	var level := ScenePolicy.level
	var eye := Exposure.last
	ScenePolicy.level = 1
	Exposure.set_value(1.0)
	var flight := Visual.new()
	check("Essential quad builds", flight.build(data, Visual.MODEL_PATH, false))
	root.add_child(flight.root)
	check("Essential skips creating spill nodes", flight.root.find_children("*", "Light3D", true, false).is_empty())
	ScenePolicy.level = 4
	flight.update_lights()
	for indicator in flight._indicators:
		var front: bool = indicator._material.resource_name == "ION_LED_19"
		var spots: Array = indicator._lights
		check("enabling detail on a held quad creates both spots", spots.size() == 2)
		if spots.size() != 2:
			continue
		# Measured bounds on the shipped ION R5, in metres.
		var seat := Vector3(0.01456, 0.00757, -0.05039) if front else Vector3(0.00406, 0.00455, 0.05095)
		for side in 2:
			var spot := spots[side] as SpotLight3D
			var position := Vector3(-seat.x if side == 0 else seat.x, seat.y, seat.z)
			check("bank is centered outside the correct acrylic face", spot.position.distance_to(position) < 0.00005
				and (-spot.basis.z).is_equal_approx(Vector3.FORWARD if front else Vector3.BACK))
			check("diodes use a small local pool without shadows", spot.light_energy > 0.0 and spot.light_energy < 0.00001
				and spot.spot_range < 0.15 and not spot.shadow_enabled)
	Exposure.set_value(1000.0)
	flight.update_lights()
	check("night adaptation limits emission and spill without extinguishing the lenses",
		flight._indicators.all(func(bank) -> bool:
			return (bank._material.emission_enabled and bank._material.emission_energy_multiplier < 0.04
				and bank._lights.size() == 2 and bank._lights[0].light_energy < 0.000001)))
	ScenePolicy.level = level
	Exposure.set_value(eye)
	flight.root.free()


## Isolate the actual stock emitters behind their cover from sky reflections and nearby spill.
func _check_diode_pixels(data: Dictionary) -> void:
	var level := ScenePolicy.level
	var eye := Exposure.last
	ScenePolicy.level = 1
	var flight := Visual.new()
	check("rendered quad builds", flight.build(data, Visual.MODEL_PATH, false))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ViewportColor.configure(viewport)
	root.add_child(viewport)
	viewport.add_child(flight.root)
	var camera := Camera3D.new()
	camera.near = 0.005
	camera.fov = 60.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	viewport.add_child(camera)
	var center := flight.model.global_position
	for exposure: float in [1.0, 1000.0]:
		Exposure.set_value(exposure)
		camera.environment.tonemap_exposure = exposure
		flight.update_lights()
		for front: bool in [true, false]:
			var axis := Vector3.FORWARD if front else Vector3.BACK
			# One real die in each bank. The rear bank center is a gap between two dies.
			var die := Vector3(0.01456, 0.00757, -0.04869) if front else Vector3(0.00203, 0.00455, 0.04925)
			for distance: float in [0.16, 5.0]:
				camera.look_at_from_position(center + axis * distance, center, Vector3.UP)
				await process_frame
				await RenderingServer.frame_post_draw
				var frame := viewport.get_texture().get_image()
				for sign_x: float in [-1.0, 1.0]:
					var pixel := Vector2i(camera.unproject_position(center + die * Vector3(sign_x, 1, 1)))
					var patch := frame.get_region(Rect2i(pixel - Vector2i(2, 2), Vector2i(5, 5)))
					patch = ViewportColor.display_image(patch, viewport.use_hdr_2d)
					var sum := Vector3.ZERO
					for y in 5:
						for x in 5:
							var color := patch.get_pixel(x, y)
							sum += Vector3(color.r, color.g, color.b)
					var contrast := minf(sum.y, sum.z) - sum.x if front else sum.x - sum.z
					check("%s bank %d retains hue at %s m and exposure %s (%s)" % [
						"teal" if front else "amber", int(sign_x), distance, exposure, sum], contrast > 0.12)
				await process_frame
	viewport.free()
	ScenePolicy.level = level
	Exposure.set_value(eye)
