## Field-local canopy cover. Card and mesh trees share the same root positions,
## even when the FPV renderer changes their representation during a flight.
extends Node3D

const Margins := preload("res://render/landscape_upgrade/club_margins.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Treeline := preload("res://render/treeline.gd")
const Preferences := preload("res://render/field_detail_preferences.gd")
const MAX_SIZE := 2048
const MARGIN_M := 18.0
# Projected crown half-widths as fractions of tree height, from treeline.gdshader.
const CROWN := [0.416383, 0.324097, 0.187867]

enum Mode { OFF, TREES, CLUB_NEAR, CLUB_ALL }

var _trees: Node3D
var _positions: Array
var _materials: Array[ShaderMaterial]
var _cover: ImageTexture
var _club: bool
var _near_understory: bool
var _margins: Node3D
var _mode := Mode.OFF


func setup(trees: Node3D, positions: Array, materials: Array[ShaderMaterial], club := false) -> void:
	name = "TreelineGround"
	_trees = trees
	_positions = positions
	_materials = materials
	_club = club
	_near_understory = club and OS.get_environment("OPENRC_CLUB_UNDERSTORY") == "1"
	add_to_group(Preferences.GROUND_CONSUMERS)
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


func _requested_mode() -> Mode:
	# Follow the grove's own visibility, including capture overrides.
	# Hiding an entire field temporarily should not rebuild its texture.
	if not _trees.visible:
		return Mode.OFF
	var ground := Preferences.ground_detail()
	if ground == "ultra":
		return Mode.CLUB_ALL if _club and Preferences.detailed_trees() else Mode.TREES
	if ground == "full" and _near_understory and Preferences.detailed_trees():
		return Mode.CLUB_NEAR
	return Mode.OFF


func margin_count() -> int:
	var count := 0
	if _margins != null:
		for batch: MultiMeshInstance3D in _margins.get_children():
			count += batch.multimesh.instance_count
	return count


func refresh() -> void:
	if not is_inside_tree() or not is_instance_valid(_trees):
		return
	var requested := _requested_mode()
	if requested == _mode:
		apply_shadow_policy()
		return
	_mode = requested
	if _margins != null:
		_margins.free()
		_margins = null
	var positions := _positions
	var plants := []
	if _mode == Mode.CLUB_NEAR:
		# Crop the footprint instead of widening distant crowns with coarser texels.
		positions = Margins.within_radius(_positions, Treeline.FAR_RING_START_M)
		plants = Margins.plants(Treeline.FAR_RING_START_M)
	elif _mode == Mode.CLUB_ALL:
		plants = Margins.plants()
	if not plants.is_empty():
		_margins = Margins.build(plants)
		add_child(_margins)
	if _mode != Mode.OFF and not positions.is_empty():
		var bounds := footprint(positions, plants)
		var image := bake(positions, bounds, plants)
		_cover = ImageTexture.create_from_image(image)
		var pilot := Vector2(_trees.position.x, _trees.position.z)
		var origin := bounds.position + pilot
		# Exclude the open flying area from all canopy sampling. Allow the
		# widest crown, the longest projected reach and filtering at its edge.
		var nearest_sq := INF
		for point: Array in positions:
			nearest_sq = minf(nearest_sq, Vector2(point[0], point[1]).length_squared())
		for plant: Array in plants:
			nearest_sq = minf(nearest_sq, Vector2(plant[0], plant[1]).length_squared())
		var clear := maxf(0.0, sqrt(nearest_sq) - 52.0)
		for material in _materials:
			material.set_shader_parameter("grove_map", _cover)
			material.set_shader_parameter("grove_clear", Vector3(pilot.x, pilot.y, clear * clear))
			material.set_shader_parameter("grove_bounds", Vector4(origin.x, origin.y, 1.0 / bounds.size.x, 1.0 / bounds.size.y))
		apply_shadow_policy()
	elif _cover != null:
		for material in _materials:
			material.set_shader_parameter("grove_bounds", Vector4.ZERO)
			material.set_shader_parameter("grove_map", null)
		_cover = null


static func footprint(positions: Array, plants: Array = []) -> Rect2:
	var bounds := Rect2(Vector2(positions[0][1], -positions[0][0]), Vector2.ZERO)
	for point: Array in positions:
		bounds = bounds.expand(Vector2(point[1], -point[0]))
	for plant: Array in plants:
		bounds = bounds.expand(Vector2(plant[1], -plant[0]))
	return bounds.grow(MARGIN_M)


## Build small reusable radial stamps. Image blends overlapping crowns in native
## code. The optional second channel stores low vegetation separately from trees.
static func bake(positions: Array, bounds: Rect2, plants: Array = []) -> Image:
	var scale := minf(1.0, MAX_SIZE / maxf(bounds.size.x, bounds.size.y))
	var size := Vector2i((bounds.size * scale).ceil())
	var format := Image.FORMAT_LA8 if plants.is_empty() else Image.FORMAT_RGBA8
	var cover := Image.create_empty(size.x, size.y, false, format)
	cover.fill(Color.BLACK)
	if not plants.is_empty():
		_paint(cover, bounds, scale, plants, Color.GREEN, true)
	_paint(cover, bounds, scale, positions, Color.WHITE if plants.is_empty() else Color.RED, false)
	cover.convert(Image.FORMAT_R8 if plants.is_empty() else Image.FORMAT_RG8)
	cover.generate_mipmaps()
	return cover


static func _paint(cover: Image, bounds: Rect2, scale: float, points: Array, tint: Color, low: bool) -> void:
	var stamps := {}
	var size := Vector2(cover.get_size())
	for point: Array in points:
		var width: float
		if low:
			width = point[2] * 0.65
		else:
			var tree := Treeline.identity(point[0], point[1])
			width = CROWN[tree.species] * tree.height
		var radius := maxi(2, roundi((width + 1.5) * scale))
		if not stamps.has(radius):
			stamps[radius] = _stamp(radius, cover.get_format(), tint)
		var stamp: Image = stamps[radius]
		var uv := (Vector2(point[1], -point[0]) - bounds.position) / bounds.size
		var center := Vector2i(uv * size)
		cover.blend_rect(stamp, Rect2i(Vector2i.ZERO, stamp.get_size()), center - Vector2i.ONE * radius)


static func _stamp(radius: int, format: Image.Format, tint: Color) -> Image:
	var side := radius * 2 + 1
	var stamp := Image.create_empty(side, side, false, format)
	for y in side:
		for x in side:
			var r := Vector2(x - radius, y - radius).length() / radius
			# Irregular outer lobes leave small gaps between neighbouring crowns.
			var variation := sin(x * 1.71 + y * 2.19) * sin(y * 1.47 - x * 0.83)
			var cover := 0.64 * (1.0 - smoothstep(0.20, 1.0, r * (1.0 + 0.22 * variation)))
			cover += 0.36 * (1.0 - smoothstep(0.0, 0.35, r))
			stamp.set_pixel(x, y, Color(tint, cover))
	return stamp
