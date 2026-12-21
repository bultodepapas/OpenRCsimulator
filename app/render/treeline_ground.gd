## Field-local canopy cover. Card and mesh trees share the same root positions,
## even when the FPV renderer changes their representation during a flight.
extends Node

const ShadowSettings := preload("res://render/shadow_settings.gd")
const Treeline := preload("res://render/treeline.gd")
const Preferences := preload("res://render/field_detail_preferences.gd")
const MAX_SIZE := 2048
const MARGIN_M := 18.0
# Projected crown half-widths as fractions of tree height, from treeline.gdshader.
const CROWN := [0.416383, 0.324097, 0.187867]

var _trees: Node3D
var _positions: Array
var _materials: Array[ShaderMaterial]
var _cover: ImageTexture


func setup(trees: Node3D, positions: Array, materials: Array[ShaderMaterial]) -> void:
	name = "TreelineGround"
	_trees = trees
	_positions = positions
	_materials = materials
	add_to_group(Preferences.TREELINE_GROUND)
	add_to_group(&"shadow_policy_consumers")
	_trees.visibility_changed.connect(refresh)


func _enter_tree() -> void:
	refresh()


func apply_shadow_policy() -> void:
	if _cover == null:
		return
	var enabled := ShadowSettings.projected_enabled()
	for material in _materials:
		material.set_shader_parameter("grove_projected", enabled)


func refresh() -> void:
	if not is_inside_tree() or not is_instance_valid(_trees):
		return
	# Follow the grove's own visibility, including capture overrides.
	# Hiding an entire field temporarily should not rebuild its texture.
	var active := _trees.visible and Preferences.ground_detail() == "ultra"
	if active == (_cover != null):
		if active:
			apply_shadow_policy()
		return
	if active:
		var bounds := footprint(_positions)
		var image := bake(_positions, bounds)
		_cover = ImageTexture.create_from_image(image)
		var pilot := Vector2(_trees.position.x, _trees.position.z)
		var origin := bounds.position + pilot
		# Exclude the open flying area from all canopy sampling. Allow the
		# widest crown, the longest projected reach and filtering at its edge.
		var nearest_sq := INF
		for point: Array in _positions:
			nearest_sq = minf(nearest_sq, Vector2(point[0], point[1]).length_squared())
		var clear := maxf(0.0, sqrt(nearest_sq) - 52.0)
		for material in _materials:
			material.set_shader_parameter("grove_map", _cover)
			material.set_shader_parameter("grove_clear", Vector3(pilot.x, pilot.y, clear * clear))
			material.set_shader_parameter("grove_bounds", Vector4(origin.x, origin.y, 1.0 / bounds.size.x, 1.0 / bounds.size.y))
		apply_shadow_policy()
	else:
		for material in _materials:
			material.set_shader_parameter("grove_bounds", Vector4.ZERO)
			material.set_shader_parameter("grove_map", null)
		_cover = null


static func footprint(positions: Array) -> Rect2:
	var bounds := Rect2(Vector2(positions[0][1], -positions[0][0]), Vector2.ZERO)
	for point: Array in positions:
		bounds = bounds.expand(Vector2(point[1], -point[0]))
	return bounds.grow(MARGIN_M)


## Build small reusable radial stamps. Image blends overlapping crowns in native
## code. The only retained storage is a single mipmapped R8 texture per field.
static func bake(positions: Array, bounds: Rect2) -> Image:
	var scale := minf(1.0, MAX_SIZE / maxf(bounds.size.x, bounds.size.y))
	var size := Vector2i((bounds.size * scale).ceil())
	var cover := Image.create_empty(size.x, size.y, false, Image.FORMAT_LA8)
	cover.fill(Color.BLACK)
	var stamps := {}
	for point: Array in positions:
		var tree := Treeline.identity(point[0], point[1])
		var radius := maxi(2, roundi((CROWN[tree.species] * tree.height + 1.5) * scale))
		if not stamps.has(radius):
			stamps[radius] = _stamp(radius)
		var stamp: Image = stamps[radius]
		var uv := (Vector2(point[1], -point[0]) - bounds.position) / bounds.size
		var center := Vector2i(uv * Vector2(size))
		cover.blend_rect(stamp, Rect2i(Vector2i.ZERO, stamp.get_size()), center - Vector2i.ONE * radius)
	cover.convert(Image.FORMAT_R8)
	cover.generate_mipmaps()
	return cover


static func _stamp(radius: int) -> Image:
	var side := radius * 2 + 1
	var stamp := Image.create_empty(side, side, false, Image.FORMAT_LA8)
	for y in side:
		for x in side:
			var r := Vector2(x - radius, y - radius).length() / radius
			# Irregular outer lobes leave small gaps between neighbouring crowns.
			var variation := sin(x * 1.71 + y * 2.19) * sin(y * 1.47 - x * 0.83)
			var cover := 0.64 * (1.0 - smoothstep(0.20, 1.0, r * (1.0 + 0.22 * variation)))
			cover += 0.36 * (1.0 - smoothstep(0.0, 0.35, r))
			stamp.set_pixel(x, y, Color(1, 1, 1, cover))
	return stamp
