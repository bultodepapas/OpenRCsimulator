## Source-baked shrub clumps on the shared north hedge spans, in render coordinates.
extends RefCounted

const Profile = preload("res://scenery/club_hedge_profile.gd")
const Palette = preload("res://scenery/palette.gd")
const DIRECTORY := "res://assets/landscape/vegetation/club_hedge/"
const ClumpShader = preload("res://scenery/club_hedge.gdshader")


static func build(group_id: String, points: Array, seed: int, quality: String) -> Node3D:
	var root := Node3D.new()
	var spans := Profile.spans(group_id, points)
	if spans.is_empty():
		return root
	var material := ShaderMaterial.new()
	material.shader = ClumpShader
	material.set_shader_parameter("clumps", load(DIRECTORY + "hedge_clumps.png"))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	var twig_mesh: Mesh
	if quality != "low":
		twig_mesh = load(DIRECTORY + "twig_cluster.obj") as Mesh
	var holly: Array[Transform3D] = []
	var prunus: Array[Transform3D] = []
	for i in range(spans.size()):
		var span: Dictionary = spans[i]
		var start: Vector3 = _render_point(span.start)
		var end: Vector3 = _render_point(span.end)
		var tangent := start.direction_to(end)
		var front := tangent.cross(Vector3.UP)
		var half_width := float(span.width) * 0.5
		var height := float(span.height)
		var up := Vector3.UP * height
		var edge := front * half_width
		var variant := int(span.variant) % 4
		# Two sloped faces give depth when following the fence. A separate overhead bake
		# keeps branches visible between them in aerial and FPV views.
		_quad(surface, start + edge, end + edge, start + edge * 0.22 + up,
			end + edge * 0.22 + up, variant, 0)
		_quad(surface, start - edge, end - edge, start - edge * 0.22 + up,
			end - edge * 0.22 + up, variant, 1)
		var crown := up * 0.72
		_quad(surface, start + edge * 0.60 + crown, end + edge * 0.60 + crown,
			start - edge * 0.60 + crown, end - edge * 0.60 + crown, variant, 2)
		if quality == "low" or (i % 20 != 0 and (quality != "high" or i % 20 != 10)):
			continue
		# Fit a complete source twig cluster inside the contact span. Use its circumscribed
		# radius so the seeded rotation cannot move leaves into the wire or the 14 m opening.
		var bounds := twig_mesh.get_aabb()
		var radius := Vector2(bounds.size.x, bounds.size.z).length() * 0.5
		var fit := minf(height * 0.95 / bounds.size.y, half_width / radius)
		var yaw := Palette.hash01(seed, i, 67) * TAU
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * fit)
		var place := (start + end) * 0.5 + front * (half_width - radius * fit)
		var foot := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
		var placement := Transform3D(basis, place - basis * foot)
		if i % 40 < 20:
			holly.append(placement)
		else:
			prunus.append(placement)
	var body := MeshInstance3D.new()
	body.name = "ContinuousShrubs"
	body.mesh = surface.commit()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	_twigs(root, holly, twig_mesh, "holly")
	_twigs(root, prunus, twig_mesh, "prunus")
	return root


static func _render_point(ne: Vector2) -> Vector3:
	return Vector3(ne.y, 0.0, -ne.x)


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		variant: int, view: int) -> void:
	# Keep interpolation inside the bake's four-pixel gutter at both ends.
	var tile := Vector2(float(variant % 2) * 512.0, float((variant >> 1) * 3 + view) * 160.0)
	var uv0 := (tile + Vector2(4.5, 4.5)) / 1024.0
	var uv1 := (tile + Vector2(507.5, 155.5)) / 1024.0
	# Vary the crowns along the row, sharing endpoint tints across adjoining
	# spans. The dense lower branches receive less sky light on both faces.
	var start_tint := _leaf_tint(a.x)
	var end_tint := _leaf_tint(b.x)
	var base := Color(0.54, 0.60, 0.55) if view != 2 else Color.WHITE
	var positions := [a, c, d, a, d, b]
	var uvs := [Vector2(uv0.x, uv1.y), uv0, Vector2(uv1.x, uv0.y), Vector2(uv0.x, uv1.y), Vector2(uv1.x, uv0.y), uv1]
	for i in range(6):
		surface.set_uv(uvs[i])
		var tint := start_tint if i in [0, 1, 3] else end_tint
		surface.set_color(tint * base if i in [0, 3, 5] else tint)
		surface.set_normal(Vector3.UP)
		surface.add_vertex(positions[i])


static func _leaf_tint(east: float) -> Color:
	var warmth := 0.5 + 0.32 * sin(east * 0.17) + 0.18 * sin(east * 0.41)
	return Color(0.78, 0.90, 0.96).lerp(Color(1.0, 1.0, 0.72), warmth)


static func _twigs(parent: Node3D, placements: Array[Transform3D], twig_mesh: Mesh, species: String) -> void:
	if placements.is_empty():
		return
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(DIRECTORY + species + ".png") as Texture2D
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.35
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.95
	# Cull individual accents independently when the camera approaches a reach.
	# The continuous base keeps their footprint covered at the transition.
	for i in range(placements.size()):
		var instance := MeshInstance3D.new()
		instance.name = "%s_%d" % [species, i]
		instance.mesh = twig_mesh
		instance.transform = placements[i]
		instance.material_override = material
		instance.visibility_range_end = 38.0
		instance.visibility_range_end_margin = 4.0
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
