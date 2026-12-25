## Offline albedo sampler for the stock aircraft's procedural finishes. Draw a 2x2
## point per vertex so both screen derivatives stay local to that sample.
extends RefCounted

const WIDTH := 128
const VERTEX_BODY := """
	int column = VERTEX_ID % int(sample_grid.x);
	int row = VERTEX_ID / int(sample_grid.x);
	vec2 pixel = vec2(float(column), float(row)) + vec2(0.5);
	POSITION = vec4(pixel / sample_grid * 2.0 - 1.0, 0.0, 1.0);
	POINT_SIZE = 2.0;
"""

static func colors(tree: SceneTree, arrays: Array, source: ShaderMaterial) -> PackedColorArray:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var rows := ceili(float(vertices.size()) / WIDTH)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(WIDTH * 2, rows * 2)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	tree.root.add_child(viewport)
	var camera := Camera3D.new()
	camera.position.z = 3.0
	viewport.add_child(camera)
	var mesh := ArrayMesh.new()
	var points := arrays.duplicate()
	points[Mesh.ARRAY_INDEX] = null
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, points)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.ignore_occlusion_culling = true
	instance.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	var shader := Shader.new()
	# Keep the original vertex body (including object-space varyings), fragment
	# code and uniforms. Only the clip position and lighting of this bake change.
	var code := source.shader.code.replace("shader_type spatial;",
		"shader_type spatial;\nrender_mode unshaded, fog_disabled;\nuniform vec2 sample_grid;")
	if not "void vertex() {" in code:
		push_error("Unsupported procedural parked finish: " + source.shader.resource_path)
		viewport.free()
		return PackedColorArray()
	shader.code = code.replace("void vertex() {", "void vertex() {\n" + VERTEX_BODY)
	var material := ShaderMaterial.new()
	material.shader = shader
	for uniform: Dictionary in source.shader.get_shader_uniform_list():
		var value: Variant = source.get_shader_parameter(uniform.name)
		if value != null: material.set_shader_parameter(uniform.name, value)
	material.set_shader_parameter("sample_grid", Vector2(WIDTH, rows))
	# One colour per vertex cannot carry insignia or rivets: finishes that can leave them out do so.
	for part in ["markings_on", "fine_detail"]:
		if material.get_shader_parameter(part) != null: material.set_shader_parameter(part, false)
	instance.material_override = material
	viewport.add_child(instance)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.free()
	var result := PackedColorArray()
	if image == null or image.is_empty(): return result
	result.resize(vertices.size())
	for i in vertices.size():
		var sample := image.get_pixel(2 * (i % WIDTH) + 1, 2 * (i / WIDTH) + 1)
		if sample.a < 0.99:
			push_error("Missing procedural finish sample %d on %s" % [i, source.shader.resource_path])
			return PackedColorArray()
		result[i] = sample.srgb_to_linear()
	return result
