extends SceneTree

const Grass := preload("res://render/runway_grass.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Session := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const Aircraft := preload("res://render/airplane.gd")
const Gear := preload("res://render/ground_gear.gd")
const Layers := preload("res://scenery/ambient/layers.gd")
const Clock := preload("res://render/shader_clock.gd")
const Ground := preload("res://render/ground.gd")
const Display := preload("res://app_state/display_preferences.gd")

var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		printerr("FAIL ", label)
		failed += 1


func _run() -> void:
	_check("a profile without a GPU recommendation starts with grass off", Display.recommended_defaults().interactive_grass == "off")
	var invalid := Display.defaults()
	invalid.interactive_grass = "true"
	_check("reject invalid grass levels", not Display.validate(invalid).ok)
	_check("lowest main survives rotation", Grass.clearance(PackedFloat64Array([-0.8, -0.1, 0.002])) == 0.0)
	_check("signed separation", Grass.clearance(PackedFloat64Array([-0.8, -0.2, -0.9])) == 0.2)
	_check("incomplete observations sleep", is_inf(Grass.clearance(PackedFloat64Array())))
	_check("invalid observations sleep", is_inf(Grass.clearance(PackedFloat64Array([0, NAN, 0]))))
	var field := Node3D.new()
	root.add_child(field)
	var ground := Atmosphere.ground_material(null)
	field.set_meta("lighting_materials", [ground])
	field.set_meta("surfaces_consolidated", true)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 50.0
	_check_windows(camera)
	camera.position = Vector3(-1, 1.2, -11)
	camera.look_at(Vector3(0, 0.15, -15))
	var front := Grass._foreground(camera.position, camera.basis, camera.get_camera_projection())
	var projected := camera.unproject_position(Vector3(front.x, 0, front.y)) / root.get_visible_rect().size
	_check("raised chase view keeps the foreground patch in the lower fifth",
		absf(projected.x - 0.5) < 0.01 and projected.y > 0.8 and projected.y < 0.9)
	camera.position = Vector3(1, 0.32, -14)
	camera.look_at(Vector3(0, 0, -15))
	for spec in [["jensen_ugly_stik_60", Aircraft.STIK_ID, 0.024, 0.022],
			["gp_extra_300s_60", Aircraft.EXTRA_ID, 0.022, 0.010]]:
		_exercise(field, camera, ground, spec)
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus":
		await _check_contact_shader()
		await _check_pixels(field, camera)
	Detail.apply(self, {})
	field.free()
	camera.free()
	print("interactive runway grass: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)


func _check_windows(camera: Camera3D) -> void:
	var projection := camera.get_camera_projection()
	for sign_z: float in [-1.0, 1.0]:
		var basis := Basis.IDENTITY if sign_z > 0.0 else Basis(Vector3.UP, PI)
		var edge := -15.0 + sign_z * 6.0
		var eye := Vector3(12, 0.17, edge + sign_z * (Grass.VERGE + 0.001))
		var outside := Grass._foreground(eye, basis, projection)
		eye.z -= 0.002 * sign_z
		_check("foreground crosses either verge continuously",
			outside.distance_to(Grass._foreground(eye, basis, projection)) < 0.01)
	# Keep the logical canvas at 1080p across four different internal sizes.
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.size_2d_override = Vector2i(1920, 1080)
	root.add_child(view)
	for rows in [1080, 1440, 2160]:
		view.size = Vector2i(roundi(rows * 16.0 / 9.0), rows)
		_check("focal pixels use %d render rows" % rows,
			is_equal_approx(Grass._focal_pixels(view, projection), 0.5 * rows * absf(projection.y.y)))
	view.scaling_3d_scale = 0.5
	_check("4K at half scale has 1080p reach",
		is_equal_approx(Grass._focal_pixels(view, projection), 540.0 * absf(projection.y.y)))
	view.free()


func _check_mixed_detail(grass: Node3D) -> void:
	var eye := Vector3(0, 0.2, -15)
	var planes: Array[Plane] = []
	var distant := Vector2(9, -15)
	var nearby := Vector2(0.5, -15)
	var aircraft: MultiMeshInstance3D = grass._patches[0]
	var front: MultiMeshInstance3D = grass._patches[1]
	grass._place(0, distant, eye, 1158.0, planes)
	grass._place(1, nearby, eye, 1158.0, planes)
	_check("near foreground leaves distant aircraft sparse", aircraft.visible and front.visible
		and aircraft.multimesh.instance_count == 497 and front.multimesh.instance_count == 1988)
	_check("all sparse roots match the dense prefix",
		aircraft.multimesh.buffer == front.multimesh.buffer.slice(0, 497 * 12))
	_check("1080p rejects wheel detail at nine metres", not grass._place(2, distant, eye, 1158.0, planes))
	grass._place(0, distant, eye, 2316.0, planes)
	_check("native 4K keeps dense blades and wheel detail at nine metres",
		aircraft.multimesh == front.multimesh and grass._place(2, distant, eye, 2316.0, planes))
	# A sphere around a horizontal patch spends its radius vertically too.
	# In an overhead view every centre is at least the camera height away.
	var focus := Vector2(eye.x, eye.z)
	_check("overhead 6 m skips all three invisible ranks",
		grass._place(0, focus, Vector3(0, 6, -15), 1158.0, planes)
		and aircraft.multimesh.instance_count == 497)
	_check("overhead 5.78 m keeps resolving roots",
		grass._place(0, focus, Vector3(0, 5.78, -15), 1158.0, planes)
		and aircraft.multimesh.instance_count == 1988)
	_check("overhead 8.32 m skips invisible wheel detail",
		not grass._place(2, focus, Vector3(0, 8.32, -15), 1158.0, planes))
	_check("overhead 8.26 m keeps wheel detail",
		grass._place(2, focus, Vector3(0, 8.26, -15), 1158.0, planes))


## Evaluate the production contact functions directly. Frame differences in
## a full grass patch can hide a single missed sidewall or a centre-line flip.
func _check_contact_shader() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(8, 8)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var quad := ColorRect.new()
	quad.size = view.size
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded;
#include "res://render/runway_grass_contact.gdshaderinc"
uniform float approach = 0.0;
void fragment() {
	vec4 tyre = vec4(0.0, 0.0, 0.0, 0.0381);
	vec4 axle = vec4(1.0, 0.0, 0.0, 0.012);
	float mirror_x = UV.x < 0.5 ? -1.0 : 1.0;
	vec3 base = vec3(0.045 * mirror_x, -0.0381, 0.0);
	vec3 joint = normalize(vec3(-0.84 * mirror_x, 1.0, 0.63)) * 0.030;
	vec3 tip = normalize(vec3(-1.2 * mirror_x, 1.0, 0.9)) * 0.060;
	vec4 hit = brush(base, joint, tip, 0.060, false, vec2(0.0), vec4(0.0), tyre, axle);
	if (UV.y > 0.25) {
		float x = UV.y < 0.5 ? 0.012 : (UV.y < 0.75 ? 0.015 : 0.0001);
		hit = brush(vec3(x * mirror_x, -0.0381, 0.0), vec3(0, 0.01, 0), vec3(0, 0.02, 0), 0.02, true, vec2(0.0), vec4(0.0), tyre, axle);
	}
	if (UV.x > 0.25 && UV.x < 0.75) {
		vec2 span = UV.y < 0.5 ? vec2(0.007, 0.0) : vec2(0.0, 0.007);
		hit = brush(vec3(0.017 * mirror_x, -0.0381, 0.0), vec3(0, 0.006, 0.008),
			vec3(0, 0.010, 0.017), 0.020, false, span, vec4(0.0), tyre, axle);
	}
	if (UV.x < 0.125 || UV.x > 0.875) {
		// Sample the span between the two roller stations, not either wheel.
		float height = UV.y > 0.75 ? 0.095 : 0.034;
		vec4 front = vec4(0.0, height, -0.082, 0.034);
		vec4 rear = vec4(0.0, height, 0.082, 0.034);
		vec3 point = vec3(0.022 * mirror_x, 0.0, 0.0);
		if (UV.y > 0.25 && UV.y < 0.5) point.x = 0.120 * mirror_x;
		if (UV.y > 0.5 && UV.y < 0.75) point.z = 0.140 * mirror_x;
		hit = belt_brush(point, vec3(0, 0.01, 0), vec3(0, 0.02, 0), 0.02, true, vec2(0.0), vec4(0.0),
			front, rear, vec4(1.0, 0.0, 0.0, 0.044));
	}
	// A straight stem clears the tyre by 9 mm. Only the petals reach it.
	if ((UV.x > 0.25 && UV.x < 0.375) || (UV.x > 0.625 && UV.x < 0.75)) {
		vec3 stalk = vec3((0.021 + approach) * mirror_x, -0.0381, 0.0);
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec4 head = vec4(up, 0.0108);
		if (UV.y < 0.25) {
			hit = brush(stalk, up * 0.03, up * 0.06, 0.06, true, vec2(0.0), head, tyre, axle);
		} else if (UV.y < 0.50) {
			// Same head centre and radius, but its plane is parallel to the sidewall.
			vec3 slope = vec3(-mirror_x, 0.0, 0.0);
			hit = brush(stalk + up * 0.06 - slope * 0.06, vec3(0.0), slope * 0.06, 0.06,
				true, vec2(0.0), vec4(slope, head.w), tyre, axle);
		} else if (UV.y < 0.75) {
			hit = belt_brush(stalk, up * 0.03, up * 0.06, 0.06, true, vec2(0.0), head,
				vec4(0.0, 0.0, -0.08, tyre.w), vec4(0.0, 0.0, 0.08, tyre.w), axle);
		} else {
			hit = brush(stalk + up * 0.01, up * 0.03, up * 0.06, 0.06, true,
				vec2(0.0095, 0.0), vec4(0.0), tyre, axle);
		}
	}
	// Both cap and tread lie within shading distance, but the root is
	// outside the old radius + leaf + 40 mm sphere. Test each belt too.
	if (UV.x > 0.375 && UV.x < 0.625 && UV.y > 0.25 && UV.y < 0.50) {
		vec3 point = vec3(0.093 * mirror_x, -0.072, 0.0);
		vec4 wide = vec4(1.0, 0.0, 0.0, 0.084);
		vec3 shoot = vec3(0.0, 0.012, 0.0);
		if (UV.y < 0.375) {
			hit = brush(point, 0.5 * shoot, shoot, 0.012, true, vec2(0.0), vec4(0.0),
				vec4(0.0, 0.0, 0.0, 0.060), wide);
		} else {
			hit = belt_brush(point, 0.5 * shoot, shoot, 0.012, true, vec2(0.0), vec4(0.0),
				vec4(0.0, 0.0, -0.08, 0.060), vec4(0.0, 0.0, 0.08, 0.060), wide);
		}
	}
	COLOR = vec4(hit.w, hit.x * mirror_x, hit.z, 1.0);
}
"""
	material.shader = shader
	quad.material = material
	view.add_child(quad)
	root.add_child(view)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := view.get_texture().get_image()
	for x in [0, 7]:
		var run := frame.get_pixel(x, 0)
		_check("continuous tread presses outwards between rollers", run.r > 0.99 and run.g > 0.99)
		_check("clear between belts", frame.get_pixel(x, 2).r < 0.01)
		_check("clear past belt ends", frame.get_pixel(x, 4).r < 0.01)
		_check("lifted belt releases grass", frame.get_pixel(x, 6).r < 0.01)
	for x in [2, 5]:
		_check("petals alone catch the tyre", frame.get_pixel(x, 0).g > 0.75)
		_check("edge-on petals clear the sidewall", frame.get_pixel(x, 2).r < 0.01)
		_check("belt catches a head between rollers", frame.get_pixel(x, 4).g > 0.75)
		_check("basal leaf edge presses at the root", frame.get_pixel(x, 6).r > 0.3)
	for x in [3, 4]:
		var shoulder := frame.get_pixel(x, 1)
		_check("a broad leaflet catches the sidewall", shoulder.r > 0.8 and shoulder.g > 0.8)
		_check("a parallel leaflet stays clear", frame.get_pixel(x, 6).r < 0.01)
		for y in [2, 3]:
			var corner := frame.get_pixel(x, y)
			_check("wide tread corner shades without pressing", corner.r < 0.01
				and absf(corner.b - (1.0 - smoothstep(0.0, 0.021, 0.009))) < 0.01)
	for x in [1, 6]:
		var oblique := frame.get_pixel(x, 0)
		var graze := frame.get_pixel(x, 2)
		var clear := frame.get_pixel(x, 4)
		var centre := frame.get_pixel(x, 6)
		_check("oblique sidewall presses outwards", oblique.r > 0.99 and oblique.g > 0.99)
		_check("cap graze gives partial pressure", graze.r > 0.1 and graze.r < 0.9)
		_check("parallel miss only shades", clear.r < 0.01 and clear.b > 0.8)
		_check("centre keeps pressure without full sideways flip", centre.r > 0.99 and centre.g < 0.3)
	# Move the stalk away and return it to the original 9 mm sidewall gap.
	# The head must release cleanly, with a continuous graze in between.
	for gap: float in [0.0018, 0.005, 0.0]:
		material.set_shader_parameter("approach", gap)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var pressure := view.get_texture().get_image().get_pixel(5, 0).r
		if gap == 0.0:
			_check("recontact reproduces petal pressure", pressure == frame.get_pixel(5, 0).r)
		elif gap > 0.002:
			_check("separating the tyre releases the flower", pressure < 0.01)
		else:
			_check("a grazing flower gets partial pressure", pressure > 0.05 and pressure < 0.8)
	view.free()


func _exercise(field: Node3D, camera: Camera3D, ground: ShaderMaterial, spec: Array) -> void:
	var session := Session.new()
	session.setup("res://data/aircraft/%s.json" % spec[0], spec[1])
	session.set_field(Field.load_from().field)
	session.input_enabled = false
	session.start_choice = Session.START_RUNWAY
	root.add_child(session)
	session.reset()
	var airplane := Aircraft.build(spec[1])
	root.add_child(airplane.root)
	airplane.root.position = Vector3(0.0, 0.22, -15.0)
	Aircraft.prepare_flight_view(airplane)
	var observer := Gear.attach(airplane, session)
	Detail.apply(self, {ground_detail = "ultra", interactive_grass = "off"})
	# Explicit binding exercises presentation without requiring a GPU in CI.
	observer.bind_runway_grass(field, camera)
	_check("off allocates no layer", field.get_child_count(true) == 0)
	var state: PackedFloat64Array = session.sim.state.duplicate()
	var callbacks: int = session.sim.stepped.get_connections().size()
	Detail.apply(self, {ground_detail = "ultra", interactive_grass = "high"})
	var grass := field.get_node_or_null("InteractiveRunwayGrass")
	_check("%s bound" % spec[1], grass != null)
	if grass != null:
		_check("static field walks exclude the live grass", field.get_children().is_empty()
			and field.get_child_count(true) == 1)
		_check("model-specific rubber widths", is_equal_approx(grass._sizes[0].y, spec[2])
			and is_equal_approx(grass._sizes[2].y, spec[3]))
		var tuft: ArrayMesh = grass._patches[0].multimesh.mesh
		_check("six leaves still fit twelve triangles per tuft", tuft.surface_get_array_len(0) == 24
			and tuft.surface_get_array_index_len(0) == 36)
		var total := 0
		for patch: MultiMeshInstance3D in grass._patches:
			total += patch.multimesh.instance_count
			_check("primary only, no extra shadow pass", patch.layers == Layers.PRIMARY
				and patch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_check("trim only unreachable corners in shared buffers", total == 5140
			and grass._patches[0].multimesh.instance_count == 1988
			and grass._patches[0].multimesh == grass._patches[1].multimesh
			and grass._patches[2].multimesh == grass._patches[4].multimesh)
		_check("only wheel windows use the tighter pixel cutoff",
			not grass._patches[0].get_instance_shader_parameter(&"wheel_detail")
			and not grass._patches[1].get_instance_shader_parameter(&"wheel_detail")
			and grass._patches[2].get_instance_shader_parameter(&"wheel_detail"))
		var material: ShaderMaterial = grass._material
		for level: String in ["low", "medium", "high"]:
			Detail.apply(self, {ground_detail = "ultra", interactive_grass = level})
			var divisor: int = {"low": 4, "medium": 2, "high": 1}[level]
			_check(level + " keeps the same material and stable rank prefixes",
				is_instance_valid(grass) and grass._material == material
				and grass._broad.visible_instance_count == 1988 / divisor
				and grass._patches[2].multimesh.visible_instance_count == 388 / divisor
				and grass._sparse.instance_count == 497)
		_check_mixed_detail(grass)
		observer.present_at(1.0)
		_check("real runway start activates the layer", grass._active and grass._weight == 1.0)
		_check("snapshot reports submitted candidates", grass.snapshot().visible_batches > 0)
		var aircraft: MultiMeshInstance3D = grass._patches[0]
		var span := Grass.GRID * Grass.PITCH * aircraft.scale.x
		var covered := true
		for wheel: Node3D in grass._wheels:
			var delta := wheel.global_position - aircraft.global_position
			covered = covered and Vector2(delta.x, delta.z).length() < 0.4 * span
		_check("the aircraft window connects all three wheel patches", covered)
		if spec[1] == Aircraft.STIK_ID:
			var hub: Vector3 = airplane.propeller.global_position
			var delta := hub - aircraft.global_position
			_check("the Stik hub projects inside the broad grass window",
				Vector2(delta.x, delta.z).length() < 0.3 * span)
		_check("foreground covers the same width on both models",
			aircraft.scale.x > 1.0 and grass._patches[1].scale.x * Grass.PITCH == Grass.FOREGROUND_PITCH)
		_check("light receiver is bound once", field.get_meta("lighting_materials").size() == 2
			and Atmosphere.is_cloud_receiver(grass._material))
		_check("read-only presentation", session.sim.state == state and session.sim.stepped.get_connections().size() == callbacks)
		grass.present(PackedFloat64Array([-0.675, -0.75, -0.7]))
		_check("smooth climb fade", is_equal_approx(grass._weight, 0.5))
		grass.present(PackedFloat64Array([-0.9, -1, -1]))
		_check("at 90 cm all submissions stop", grass._armed and not grass._active and grass._weight == 0.0
			and grass._patches.all(func(p: Node3D) -> bool: return not p.visible))
		grass.present(PackedFloat64Array([-1, -1.5, -1.4]))
		_check("disarm at one metre", not grass._armed and field.get_meta("lighting_materials").size() == 1)
		observer.present_at(1.0)
		session.resetting.emit()
		_check("reset retires without another frame", not grass._active and grass._weight == 0.0)
		airplane.root.position.x = 85.0
		observer.present_at(1.0)
		_check("outside the field", not grass._active and grass._weight == 0.0)
		airplane.root.position.x = 0.0
		observer.present_at(1.0)
		grass.present(PackedFloat64Array())
		_check("invalid data retires an active patch", not grass._active and grass._weight == 0.0)
		observer.present_at(1.0)
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = "off"})
		_check("live off releases all windows and restores the ground", not is_instance_valid(grass)
			and field.get_child_count(true) == 0 and ground.get_shader_parameter("runway_response") == 0.0)
		Detail.apply(self, {ground_detail = "ultra", interactive_grass = "high"})
		_check("live re-enable creates one layer", field.get_child_count(true) == 1)
		Detail.apply(self, {ground_detail = "full", interactive_grass = "high"})
		_check("lowering detail releases the layer", field.get_child_count(true) == 0)
	airplane.root.free()
	session.free()


func _pixels() -> PackedByteArray:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_data()


## The node state and draw count still look correct if a flipped Vulkan projection
## collapses every blade. Hold the model and clock fixed and check actual pixels.
func _check_pixels(field: Node3D, camera: Camera3D) -> void:
	Detail.apply(self, {ground_detail = "ultra", interactive_grass = "high"})
	var ground := Ground.grass_material()
	ground.set_shader_parameter("club_field_detail", true)
	ground.set_shader_parameter("tile_m", 1.5)
	preload("res://render/grass_ground_material.gd").configure(ground)
	Ground.configure_surfaces(ground, Field.load_from().field.surfaces)
	field.set_meta("lighting_materials", [ground])
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 60)
	surface.mesh = plane
	surface.material_override = ground
	field.add_child(surface)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 2.5
	field.add_child(sun)
	var model := Aircraft.build(Aircraft.STIK_ID)
	field.add_child(model.root)
	var wheel: Node3D = model.gear.left
	model.root.position = Vector3(0, 0.0381, -15) - wheel.global_position
	camera.near = 0.02
	camera.position = wheel.global_position + Vector3(-0.32, 0.035, 0.075)
	camera.look_at(wheel.global_position - Vector3(0, 0.025, 0))
	var grass := Grass.install(field, camera, model.gear)
	var loaded := PackedFloat64Array([0, 0, 0])
	Clock.update(8.0)
	var off := await _pixels()
	grass.present(loaded)
	grass.visible = false
	var thatch := await _pixels()
	_check("mown underlayer reaches the gaps with the jet off", thatch != off)
	grass.visible = true
	var on := await _pixels()
	_check("blades reach the framebuffer independently of the underlayer", on != thatch)
	# Change just the posed left wheel. Hide the geometry so the only pixels
	# that can change through this touchdown and bounce belong to the grass.
	model.root.visible = false
	var rest := wheel.transform
	var touching := await _pixels()
	wheel.global_position += Vector3.UP * 0.15
	grass.present(loaded)
	var clear := await _pixels()
	_check("isolated tyre brush changes the tips", clear != touching)
	wheel.global_position -= Vector3.UP * 0.14
	grass.present(loaded)
	var skimming := await _pixels()
	_check("lowering the tyre brushes tips before touchdown", skimming != clear and skimming != touching)
	wheel.transform = rest
	grass.present(loaded)
	_check("touchdown repeats the same contact", await _pixels() == touching)
	wheel.global_position += Vector3.UP * 0.08
	grass.present(loaded)
	_check("a bounce clears the tips and contact shade", await _pixels() == clear)
	wheel.transform = rest
	model.root.visible = true
	grass.present(loaded)
	_check("returning to contact at the same tick repeats the image", await _pixels() == on)
	Clock.update(8.0, Vector3.ZERO, Vector4(0, -15.45, 0.1524, 1.0), Vector2(0, 1))
	surface.visible = false
	var blown := await _pixels()
	Clock.update(8.0)
	_check("outflow changes blades independently of ground shading", await _pixels() != blown)
	# 1.25 m is a whole number of snap strides on all three Stik lattices.
	# Move the camera with the rig so the view of the gear stays identical.
	model.root.visible = false
	var original_eye := camera.position
	var original_model: Vector3 = model.root.position
	var first_cut := await _pixels()
	Clock.update(19.0)
	_check("still grass never rerolls with the clock", await _pixels() == first_cut)
	camera.position.x += 1.25
	model.root.position.x += 1.25
	grass.present(loaded)
	_check("another strip of turf has different blades", await _pixels() != first_cut)
	camera.position = original_eye
	model.root.position = original_model
	grass.present(loaded)
	_check("returning to the same strip restores its precise pattern", await _pixels() == first_cut)
	model.root.visible = true
	Clock.update(8.0)
	surface.visible = true
	grass.present(PackedFloat64Array([-1, -1, -1]))
	_check("sleep restores the baseline pixels", await _pixels() == off)
	# Sight horizontally over a 5 cm ruler. Only uncut tips can reach the upper half.
	surface.visible = false
	model.root.visible = false
	for site: Vector3 in [Vector3(12, 0.05, -8), Vector3(12, 0.05, -22),
			Vector3(12, 0.05, -15), Vector3(0, 0.05, -8)]:
		camera.position = site
		camera.look_at(site + Vector3.RIGHT)
		grass.present(loaded)
		grass.visible = false
		var empty := await _pixels()
		grass.visible = true
		var strip := await _pixels()
		var above := strip.slice(0, strip.size() >> 1) != empty.slice(0, empty.size() >> 1)
		if site.x == 0:
			_check("rotor pad stays clear", strip == empty)
		elif site.z == -15:
			_check("cut blades stay below 5 cm", strip != empty and not above)
		else:
			_check("uncut tips exceed 5 cm at z=%d" % site.z, above)
	surface.visible = true
	model.root.visible = true
	# Keep the same angular pixel size as a 1080p, 50-degree pilot even on a smaller test viewport.
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(25.0)) * root.size.y / 1080.0))
	camera.position = Vector3(0, 1.7, 0)
	camera.look_at(Vector3(-47, 0, -15))
	model.root.position.x -= 47.0
	Clock.update(8.0, Vector3.ZERO, Vector4(-47.5, -15, 0.1524, 1.0), Vector2.RIGHT)
	grass.present(loaded)
	grass.visible = false
	var filtered := await _pixels()
	grass.sleep()
	_check("filtered ground response survives pilot distance", await _pixels() != filtered)
	Clock.update(0.0)
	grass.free()
	model.root.visible = false
	surface.visible = false
	await _check_verge(field, camera, model.gear, ground)
	await _vehicle_pixels(field, camera)


## Isolate the layer from the sky, vehicle and ground. A fourth wheel that
## merely moves a detail window must not satisfy the contact test.
func _vehicle_pixels(field: Node3D, camera: Camera3D) -> void:
	camera.fov = 60.0
	var centre := Vector3(0, 0.05, -15)
	camera.look_at_from_position(centre + Vector3(0.19, 0.04, 0.05), centre - Vector3.UP * 0.04)
	var nodes := {}
	for corner: String in ["FL", "FR", "RL", "RR"]:
		var wheel := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.042, 0.1, 0.1)
		wheel.mesh = box
		wheel.visible = false
		wheel.position = centre + (Vector3.ZERO if corner == "RR" else Vector3.UP * 0.15)
		field.add_child(wheel)
		nodes[corner + "_WheelMesh"] = wheel
	var car := Grass.install_drive(field, camera, {}, {"nodes": nodes}, 0.05)
	car.present_drive(centre)
	var loaded := await _pixels()
	nodes.RR_WheelMesh.position.y += 0.15
	car.present_drive(centre)
	var untouched := await _pixels()
	_check("rear right tyre alone presses blades", untouched != loaded)
	await _tread_pixels(field, car, untouched)
	nodes.RR_WheelMesh.position = centre
	car.present_drive(centre)
	_check("rear right tyre returns exactly after bounce", await _pixels() == loaded)
	car.free()
	for node: Node3D in nodes.values():
		node.free()
	var quad := Grass.install_rotor(field, camera, {})
	quad.present_rotor(centre, 0.025)
	var still := await _pixels()
	Clock.update(0.0, Vector3.ZERO, Vector4(0, -15, 0.13, 0.9))
	_check("radial wash bends the wheel-free grid", await _pixels() != still)
	Clock.update(0.0)
	_check("removing the rotor flow restores the same crowns", await _pixels() == still)
	quad.free()


## Only the runway leaves are visible. Keep the posed wheels raised throughout
## so the test can't pass through ground shading or live pressure.
func _tread_pixels(field: Node3D, car: Node3D, untouched: PackedByteArray) -> void:
	var marks := preload("res://vehicles/ground/surface_tracks.gd").new()
	field.add_child(marks)
	marks.setup(null, null, 2)
	marks.bind_runway_grass(car, car._material)
	for stain: float in [0.0, 0.8]:
		for z: float in [-15.18, -14.82]:
			marks.stamp(0, Vector3(0, 0, z), Vector3.BACK, 0.12, 18, 0, stain, 0, "runway", 0)
		marks.draw(0.0)
		var fresh := await _pixels()
		_check("tread moves the visible shoots", fresh != untouched)
		marks.draw(0.0)
		_check("pause holds the exact impression", await _pixels() == fresh)
		marks.draw(7.0)
		var recovered := await _pixels()
		_check("stems rise after the tyre leaves", recovered != fresh)
		_check("only transferred soil persists on the standing blades", (recovered != untouched) == (stain > 0.0))
		marks.draw(24.0)
		_check("expiry restores pristine turf", await _pixels() == untouched)
	marks.free()


func _check_verge(field: Node3D, camera: Camera3D, gear: Dictionary, ground: ShaderMaterial) -> void:
	var loaded := PackedFloat64Array([0, 0, 0])
	var shaft := Node3D.new()
	field.add_child(shaft)
	# The stock circuit's access ramp is 32 mm above the blade roots here.
	# Keep the entire image inside that footprint and the model out of view.
	camera.fov = 50.0
	camera.position = Vector3(-10, 0.24, -22)
	camera.look_at(Vector3(-9.95, 0, -22))
	var empty := await _pixels()
	var grass := Grass.install(field, camera, gear, Track.load_default().track)
	grass.present(loaded)
	_check("fully covered foreground avoids a draw", not grass._patches[1].visible)
	_check("raised access excludes all standing blades", await _pixels() == empty)
	_check("access uses the same field bounds on both materials",
		ground.get_shader_parameter(&"runway_access") == grass._material.get_shader_parameter(&"runway_access"))
	# The view still fits over the shoulder, but the grid now straddles its
	# eastern edge. Only the shader can exclude the roots inside the frame.
	camera.position.x += 2.2
	grass.present(loaded)
	_check("partly covered window masks roots per tuft", grass._patches[1].visible and await _pixels() == empty)
	camera.position.x -= 2.2
	grass.free()
	_check("switching off clears the circuit mask", ground.get_shader_parameter(&"runway_access") == Vector4.ZERO)
	var meadow := Node3D.new()
	meadow.name = "RunwayMeadow"
	meadow.visible = false
	field.add_child(meadow)
	grass = Grass.install(field, camera, gear, {}, shaft, 0.1524)
	grass.present(loaded)
	var standing := await _pixels()
	_check("the same patch grows when the circuit is absent", standing != empty)
	meadow.visible = true
	_check("meadow adds low broad leaves in the rough", await _pixels() != standing)
	meadow.visible = false
	_check("meadow off restores plain grass", await _pixels() == standing)
	# Hold wind, clock, tyre positions and all camera matrices fixed. Vary
	# only the invisible test shaft and its accepted rotational speed.
	shaft.position = Vector3(-9.92, 0.173, -22)
	grass.present(loaded, 3600.0)
	_check("a partial sweep cannot clip as a full disc", await _pixels() == standing)
	grass.present(loaded, 9000.0)
	var clipped := await _pixels()
	_check("low swept rim clips tall tips", grass._cutting and clipped != standing)
	shaft.position.z -= 0.45
	grass.present(loaded, 9000.0)
	_check("no clipping beyond the axial slab", await _pixels() == standing)
	shaft.position = Vector3(-9.92, 0.30, -22)
	grass.present(loaded, 9000.0)
	_check("a raised propeller clears the verge", not grass._cutting and await _pixels() == standing)
	shaft.position.y = 0.173
	grass.present(loaded, 9000.0)
	_check("the same tip intersection repeats", await _pixels() == clipped)
	shaft.rotation.x = PI * 0.5
	grass.present(loaded, 9000.0)
	_check("horizontal disc clears the tips", not grass._cutting and await _pixels() == standing)
	shaft.rotation.x = 0.0
	shaft.visible = false
	grass.present(loaded, 9000.0)
	_check("hidden rotor cannot trim", not grass._cutting and await _pixels() == standing)
	shaft.visible = true
	shaft.position.y = 0.14
	grass.present(loaded, 9000.0)
	_check("ground penetration disarms the effect", not grass._cutting and await _pixels() == standing)
	shaft.position.y = 0.173
	grass.present(loaded, 9000.0)
	grass.present(loaded, 0.0)
	_check("stopped propeller clears the brush", not grass._cutting and await _pixels() == standing)
	grass.present(loaded, 9000.0)
	grass.sleep()
	_check("sleep disarms the disc", not grass._cutting and await _pixels() == empty)
	# Keep the ground, vehicle and ambient meadow meshes hidden. Only the
	# procedural heads should add high-chroma yellow to this isolated view.
	var site := Vector3(8.03, 0, -8.18)
	camera.look_at_from_position(site + Vector3(-0.13, 0.32, 0), site)
	grass.present(loaded)
	var plain := await _pixels()
	var before := _gold_pixels().size()
	meadow.visible = true
	var flowers := await _pixels()
	var gold := _gold_pixels()
	_check("gold heads rise above the verge", gold.size() > before)
	# Slide only the foreground window. The lens and clock stay fixed, so
	# thinning the petals should leave most surviving pixels in place.
	var front: MultiMeshInstance3D = grass._patches[1]
	var window: Vector4 = grass._windows[1]
	var anchored := false
	for step in range(4, 13):
		var moving := window
		moving.x -= 0.04 * step
		front.set_instance_shader_parameter(&"window", moving)
		await _pixels()
		var remaining := _gold_pixels()
		if remaining.size() < 0.15 * gold.size() or remaining.size() > 0.80 * gold.size():
			continue
		var overlap := 0
		for pixel: Vector2i in remaining:
			if gold.has(pixel):
				overlap += 1
		anchored = overlap >= 0.85 * remaining.size()
		if anchored:
			break
	_check("the moving fringe thins petals without dragging them down", anchored)
	front.set_instance_shader_parameter(&"window", window)
	var runway := Vector3(8.03, 0, -15)
	camera.look_at_from_position(runway + Vector3(-0.13, 0.32, 0), runway)
	grass.present(loaded)
	var mown := await _pixels()
	meadow.visible = false
	_check("meadow accents stay off the mown strip", await _pixels() == mown)
	camera.look_at_from_position(site + Vector3(-0.13, 0.32, 0), site)
	grass.present(loaded)
	_check("verge returns to plain blades", await _pixels() == plain)
	meadow.visible = true
	_check("returning to the verge restores the same plants", await _pixels() == flowers)
	grass.free()
	meadow.free()
	shaft.free()


func _gold_pixels() -> Dictionary:
	var image := root.get_texture().get_image()
	var pixels := {}
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var rgb := image.get_pixel(x, y)
			if rgb.r > 0.45 and rgb.g > 0.27 and rgb.r > rgb.g and rgb.b < 0.45 * rgb.g:
				pixels[Vector2i(x, y)] = true
	return pixels
