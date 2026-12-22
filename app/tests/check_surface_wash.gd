## Isolated HX-700 hover. Exercise the production turf and lake shaders
## with a fixed pose, then require the clock wrap and reset to match.
extends SceneTree

const Model := preload("res://aircraft/hx700_model.gd")
const Rotors := preload("res://render/rotor/heli_rotor_visual.gd")
const Ground := preload("res://render/ground.gd")
const Clock := preload("res://render/shader_clock.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Water := preload("res://render/lake/water_material.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Wash := preload("res://render/rotor/surface_wash.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Surface wash needs a renderer")
		quit(2)
		return
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Clock.register()
	Detail.apply(self, {ground_detail = "ultra"})
	var camera := Camera3D.new()
	camera.environment = Atmosphere.environment()
	camera.fov = 38
	root.add_child(camera)
	camera.look_at_from_position(Vector3(1.50, 1.32, -1.65), Vector3(0, 0.27, 0.15), Vector3.UP)
	var sun := Atmosphere.create_sun(root)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 8
	var model := Model.build()
	Model.align_main_rotor_radius(model, 0.775)
	root.add_child(model.root)
	model.root.position = Vector3(0, 0.24, 0)
	var rotors := Rotors.attach(model, root)
	var state := {omega_rad_s = 167.0, tail_omega_rad_s = 780.0, induced_mps = 4.9, a1 = 0.0, b1 = 0.0}
	rotors.update(state, 1.0, 2.0)
	var wash := Wash.helicopter(model.main_rotor_mount.global_position, Basis.IDENTITY,
		{hub_x_m = 0.0, hub_y_m = 0.0, hub_z_m = 0.0, rotor_radius_m = 0.775},
		state, func(_x, _z): return 0.0, Vector3.ZERO)
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(64, 64)
	plane.subdivide_width = 64
	plane.subdivide_depth = 64
	var arrays := plane.get_mesh_arrays()
	var shores := PackedVector2Array()
	shores.resize(arrays[Mesh.ARRAY_VERTEX].size())
	shores.fill(Vector2(8, 0)) # open water, beyond the shore fade
	arrays[Mesh.ARRAY_TEX_UV2] = shores
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	surface.mesh = mesh
	root.add_child(surface)
	var grass := Ground.grass_material()
	preload("res://render/grass_ground_material.gd").configure(grass)
	grass.set_shader_parameter("tile_m", 1.5)
	grass.set_shader_parameter("club_field_detail", true)
	var lake := LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	if not lake.ok:
		quit(1)
		return
	# Finite scene depth for the lake refraction and absorption paths.
	var bed := MeshInstance3D.new()
	bed.mesh = plane
	bed.position.y = -2.8
	var sediment := StandardMaterial3D.new()
	sediment.albedo_color = Color(0.24, 0.32, 0.26)
	bed.material_override = sediment
	root.add_child(bed)
	var success := true
	for kind in ["grass", "lake"]:
		bed.visible = kind == "lake"
		surface.material_override = grass if kind == "grass" else Water.create(lake.lake)
		var frames := {}
		for label in ["off", "on", "next", "wrap", "reset"]:
			var t := 0.125 if label == "next" else (Clock.WRAP_S if label == "wrap" else 0.0)
			Clock.update(t, Vector3.ZERO, Vector4.ZERO if label in ["off", "reset"] else wash)
			for i in 3:
				await RenderingServer.frame_post_draw
			var pixels := root.get_texture().get_image()
			if not out.is_empty():
				var path := out.path_join(kind + "-" + label + ".png")
				if FileAccess.file_exists(path) or pixels.save_png(path) != OK:
					printerr("Use a fresh output directory for ", path)
					quit(1)
					return
			frames[label] = pixels.get_data()
		var ok: bool = frames.off != frames.on and frames.on != frames.next \
			and frames.on == frames.wrap and frames.off == frames.reset
		print(kind, " response, motion, wrap and reset ", ok)
		success = success and ok
	print("Surface wash ", "PASS" if success else "FAIL")
	quit(0 if success else 1)
