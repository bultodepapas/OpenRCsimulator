## DR-42: draws the club's drone race ground (scenery/race_venue.gd): props, painted ground, lamps and the course gates.
## Render only. Mast, arch and pylon light is baked (tools/scenery/race_venue/bake_ground.py); each gate lights its
## surroundings from its LED frame in the shaders (light.gdshaderinc), in the colour the LEDs show at that moment. All of
## it is set in on-screen terms, so every renderer and detail level shows the same place. One real lamp, on the gate
## nearest the aircraft, carries that colour onto the aircraft, whose materials are not ours.
## Cost: the props of the whole ground are merged by material, about ten draws; night-only parts are hidden by day.
extends Node3D

const RaceVenue := preload("res://scenery/race_venue.gd")
const CourseVisual := preload("res://vehicles/multirotor/race_course_visual.gd")
const Exposure := preload("res://render/world/exposure.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const Dusk := preload("res://render/lighting/dusk.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const GrassMask := preload("res://render/landscape_upgrade/scenery_grass_mask.gd")

const ASSETS := "res://assets/scenery/race_venue/"
const GROUND := "res://assets/landscape/rc-ground/"
const SHADERS := "res://render/race_venue/"
## Render-space rectangle of the baked ground: x, z of the north-west corner, width and depth (bake.json region).
const REGION := Vector4(26.0, -84.0, 66.0, 62.0)
const GROUND_LIFT_M := 0.012
const PUCK_SPACING_M := 2.5
## Beyond this distance a gate number is a few pixels; each number is a draw.
const NUMBER_RANGE_M := 70.0
## Exposure above which the light of the lamps shows on the ground (light.gdshaderinc venue_night leaves zero at 10^0.35).
const NIGHT_EXPOSURE := 2.2
const GATES_MAX := 16 # light.gdshaderinc
## The gate lamp reaches an aircraft this close (m). Nearer than the lamp's own pool distance the long LED frame stops
## acting like a point, and its light grows with 1 / distance only.
const SPILL_REACH_M := 7.0
## Size of the lamp's beam at the aircraft (m), across and behind it, so it lights little else.
const SPILL_MARGIN_M := 1.0
## Length of LED strip that the lamp table's "race_gate" stands for (m); a gate lights by the strip it has.
const SPILL_STRIP_M := 5.0

## Plain material -> [albedo (sRGB values), roughness, metallic].
const PLAIN := {
	"ALU": [Color(0.74, 0.75, 0.77), 0.38, 0.75], "BLACK": [Color(0.10, 0.10, 0.11), 0.6, 0.0],
	"WHITE": [Color(0.88, 0.89, 0.90), 0.55, 0.0], "FABRIC_A": [Color(0.84, 0.13, 0.42), 0.85, 0.0],
	"FABRIC_B": [Color(0.13, 0.30, 0.84), 0.85, 0.0], "FABRIC_DARK": [Color(0.15, 0.16, 0.19), 0.9, 0.0],
	"ORANGE": [Color(0.95, 0.38, 0.08), 0.6, 0.0], "WOOD": [Color(0.55, 0.42, 0.28), 0.8, 0.0],
	"RUBBER": [Color(0.13, 0.13, 0.13), 0.9, 0.0],
}
## Emitting material -> [linear colour, on-screen level switched off (below zero: glowing fabric), switched on].
const EMITTERS := {
	"LED": [Color(0.45, 0.85, 1.0), 0.75, 1.3], "LAMP": [Color(1.0, 0.93, 0.80), 0.55, 2.2],
	"GLOW_A": [Color(0.93, 0.10, 0.40), -0.42, 0.85], "GLOW_B": [Color(0.10, 0.28, 0.98), -0.42, 0.85],
}

static var _prop_surfaces := {}

var course_visual: RefCounted
var _pools: GeometryInstance3D
var _sprites: GeometryInstance3D
var _lamps: Array[ShaderMaterial] = [] # the ground's own lamps, as against the gates of a course
var _lamps_on := -1.0
## The course whose gates stand on the ground: this view's own, or the one the FPV quad draws.
var _lighting: RefCounted
var _lit: Array[ShaderMaterial] = []
var _course_lit: Array[ShaderMaterial] = []
var _course_axes := PackedVector4Array()
var _shown_revision := -1
var _spill: SpotLight3D
var _spill_gate := -1
var _spill_lamp := LampTable.lamp("race_gate")


## The race ground's node, or null (with a warning) when its data or assets are refused.
static func build(field: Dictionary, installed: Dictionary) -> Node3D:
	if installed.is_empty():
		return null
	var loaded := RaceVenue.load_version(int(installed.version))
	var resolved: Dictionary = RaceVenue.course(loaded.venue, field) if loaded.ok else loaded
	if not resolved.ok:
		push_warning("Race venue not drawn: " + "; ".join(resolved.errors))
		return null
	ShaderClock.register()
	Exposure.register()
	var view: Node3D = load("res://render/race_venue/race_venue_view.gd").new()
	view.name = "RaceVenue"
	view._build_spill()
	view._build_ground(loaded.venue.track.pad)
	view._build_props(loaded.venue)
	view._build_lights(loaded.venue)
	if installed.gates:
		view._build_gates(resolved.course)
	view._apply_night()
	return view


static func grass_exclusions(installed: Dictionary) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var loaded: Dictionary = RaceVenue.load_version(int(installed.version)) if not installed.is_empty() else {ok = false}
	if loaded.ok:
		for item: Array in RaceVenue.mown_polygons(loaded.venue):
			records.append(GrassMask._record(item[0], "race_venue", item[1]))
	return records


## The FPV quad draws the selected course itself: this view then drops its own gates and takes light from those.
func use_gates_of(visual: RefCounted) -> void:
	if course_visual != null and course_visual != visual:
		course_visual.free_nodes()
		course_visual = null
	_light_from(visual)


## Every surface of the ground takes the gates' light from this course (null = no gates stand).
func _light_from(visual: RefCounted) -> void:
	_lighting = visual
	_shown_revision = -1
	_spill_gate = -1
	var count := 0
	if visual != null:
		var centres := PackedVector4Array()
		var axes := PackedVector4Array()
		centres.resize(GATES_MAX)
		axes.resize(GATES_MAX)
		count = mini(visual.gate_frames.size(), GATES_MAX)
		for i in count:
			var gate: Dictionary = visual.gate_frames[i]
			centres[i] = Vector4(gate.centre.x, gate.centre.y, gate.centre.z, gate.w)
			axes[i] = Vector4(gate.across.x, gate.across.z, gate.h, 0.0)
		var own: Array[ShaderMaterial] = []
		for gate: Array in visual.gate_materials: # the masts light the gates; a gate stands clear of its neighbours
			_receive(gate[0])
		for part: MultiMeshInstance3D in [visual.feet, visual.sandbags]:
			var plain := part.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
			part.material_override = _material("plain", {tint = plain.albedo_color, roughness = plain.roughness}, own)
		for material: ShaderMaterial in _lit + own:
			material.set_shader_parameter("gate_centre", centres)
			material.set_shader_parameter("gate_axis", axes)
		_course_lit = own
		_course_axes = axes
	else:
		_course_lit = []
	for material: ShaderMaterial in _lit + _course_lit:
		material.set_shader_parameter("gate_count", count)
	_update_gate_light()


func _update_gate_light() -> void:
	if _lighting == null or _lighting.led_revision == _shown_revision:
		return
	_shown_revision = _lighting.led_revision
	var colours := PackedVector4Array()
	colours.resize(GATES_MAX)
	for i in mini(_lighting.led_light.size(), GATES_MAX):
		var light: Color = _lighting.led_light[i]
		colours[i] = Vector4(light.r, light.g, light.b, 0.0)
		_course_axes[i].w = 0.35 if _lighting.gate_states[i] == 0 else 0.0 # calm LEDs swell (race_gate.gdshader)
	for material: ShaderMaterial in _lit + _course_lit:
		material.set_shader_parameter("gate_colour", colours)
		material.set_shader_parameter("gate_axis", _course_axes)


## The lamp on the gate frame's point nearest the aircraft, in the gate's colour.
func _update_spill() -> void:
	var at: Vector3 = Exposure.view_target
	var best := SPILL_REACH_M
	var gate := -1
	var source := Vector3.ZERO
	if _lighting != null and Exposure.last > NIGHT_EXPOSURE and at.is_finite() and ScenePolicy.admits_detail(2):
		for i in _lighting.gate_frames.size():
			var point := frame_point(_lighting.gate_frames[i], at)
			var distance := point.distance_to(at)
			if distance < best:
				best = distance
				gate = i
				source = point
	# The next gate of a race already has a lamp of its own.
	_spill.visible = gate >= 0 and not (gate == _lighting.next_gate and _lighting.gate_light.visible)
	if not _spill.visible:
		return
	if gate != _spill_gate:
		_spill_gate = gate
		ScenePolicy.bind_fixture(_spill, "race_venue/gate/%d" % gate)
	var light: Color = _lighting.led_light[gate]
	var level := maxf(light.r, maxf(light.g, light.b))
	# Aimed at the aircraft, so the ground keeps only the light its own shader gives it.
	var way := at - source if best > 0.05 else Vector3.UP
	_spill.transform = Transform3D(Basis.looking_at(way, Vector3.RIGHT if absf(way.normalized().y) > 0.99 else Vector3.UP), source)
	_spill.spot_angle = clampf(rad_to_deg(atan2(SPILL_MARGIN_M, best)), 12.0, 70.0)
	_spill.light_color = Color(light / maxf(level, 1.0e-3), 1.0).linear_to_srgb()
	_spill.spot_range = best + SPILL_MARGIN_M
	var frame: Dictionary = _lighting.gate_frames[gate]
	var strip: float = 4.0 * (frame.w + frame.h) / SPILL_STRIP_M
	var fade := 1.0 - pow(best / SPILL_REACH_M, 2.0)
	_spill.light_energy = _spill_lamp.energy(Exposure.last, strip * level) * minf(1.0, best / _spill_lamp.pool_m) * fade


## The point of a gate's LED frame nearest to `at`.
static func frame_point(gate: Dictionary, at: Vector3) -> Vector3:
	var from: Vector3 = at - gate.centre
	var x := clampf(from.dot(gate.across), -gate.w, gate.w)
	var y := clampf(from.dot(gate.up), -gate.h, gate.h)
	if gate.w - absf(x) < gate.h - absf(y):
		x = gate.w if x >= 0.0 else -gate.w
	else:
		y = gate.h if y >= 0.0 else -gate.h
	return gate.centre + gate.across * x + gate.up * y


func _process(_delta: float) -> void:
	_apply_night()
	if course_visual != null:
		course_visual.set_exposure(Exposure.last)
		course_visual.update(0.0, {}, ShaderClock.last_clock)
	_update_gate_light()
	_update_spill()


## The crew switches the lamps on when it gets dark or a storm hides the light (LGT-58).
func _apply_night() -> void:
	var share := Dusk.share("building", Dusk.sun_elevation_in(get_world_3d().environment if is_inside_tree() else null, 45.0))
	if share != _lamps_on:
		_lamps_on = share
		for material: ShaderMaterial in _lamps:
			material.set_shader_parameter("lamps_on", share)
	_sprites.visible = share > 0.0
	_pools.visible = Exposure.last > NIGHT_EXPOSURE


func _build_gates(course: Dictionary) -> void:
	course_visual = CourseVisual.new()
	course_visual.build(self, course)
	for label: Label3D in course_visual.number_labels:
		label.visibility_range_end = NUMBER_RANGE_M
	_light_from(course_visual)


func _build_spill() -> void:
	_spill = SpotLight3D.new()
	_spill.name = "GateSpill"
	_spill.shadow_enabled = false
	_spill.visible = false
	_spill_lamp.apply_falloff(_spill)
	add_child(_spill)


static func _receive(material: ShaderMaterial) -> void:
	material.set_shader_parameter("fixture_light", load(ASSETS + "fixture-light.png"))
	material.set_shader_parameter("region", REGION)


## A material in the light of the masts and gates; `into` lists who gets the gates' colours.
func _material(shader: String, parameters := {}, into := _lit) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + shader + ".gdshader")
	_receive(material)
	into.append(material)
	for key: String in parameters:
		material.set_shader_parameter(key, parameters[key])
	return material


func _add(node_name: String, mesh: Mesh, material: Material, shadows := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _build_ground(pad: Dictionary) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(REGION.z, REGION.w)
	var centre := Vector3(REGION.x + 0.5 * REGION.z, GROUND_LIFT_M, REGION.y + 0.5 * REGION.w)
	var mask: Texture2D = load(ASSETS + "ground-mask.png")
	var turf: Texture2D = load(GROUND + "grass-albedo.jpg")
	var paint := _material("ground_paint", {mask = mask, turf_albedo = turf, soil_albedo = load(GROUND + "dirt-albedo.jpg"),
		soil_normal = load(GROUND + "dirt-normal.jpg")})
	paint.render_priority = -2
	_add("GroundPaint", plane, paint).position = centre
	var glow := _material("ground_glow", {mask = mask, turf_albedo = turf,
		pad = Vector2(pad.east_m, -pad.north_m)})
	glow.render_priority = -1
	var pools := _add("GroundLight", plane, glow)
	pools.position = centre
	_pools = pools


## [{material, arrays}] of a prop's mesh, read once per process.
static func _surfaces(kind: String) -> Array:
	if not _prop_surfaces.has(kind):
		var result: Array = []
		var scene: PackedScene = load(ASSETS + kind + ".glb")
		var root := scene.instantiate()
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				result.append({material = mesh.surface_get_material(i).resource_name, arrays = mesh.surface_get_arrays(i)})
		root.free()
		_prop_surfaces[kind] = result
	return _prop_surfaces[kind]


func _build_props(venue: Dictionary) -> void:
	var batches := {}
	for prop: Dictionary in venue.props:
		var at := placement(prop)
		for surface: Dictionary in _surfaces(str(prop.kind)):
			var id: String = surface.material
			var cloth: bool = str(prop.kind).begins_with("feather_flag") and id.begins_with("FABRIC")
			var group: String = "Cloth" if cloth else ("Solids" if PLAIN.has(id) else ("Emitters" if EMITTERS.has(id) else id))
			if not batches.has(group):
				batches[group] = _empty_arrays()
			_append(batches[group], surface.arrays, at, group, id, fposmod(float(prop.north_m) * 0.37 + float(prop.east_m) * 0.61, 1.0))
	var emitters := _material("emitter")
	_lamps.append(emitters)
	var materials := {"Solids": _material("solid"), "Emitters": emitters, "Cloth": _material("cloth"),
		"NET": _material("net"), "SCREEN": _material("panel", {picture = load(ASSETS + "course-map.png"), day_level = 0.75, night_level = 0.7}),
		"BANNER": _material("panel", {picture = load(ASSETS + "arch-banner.png"), night_level = 0.45})}
	for group: String in batches:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, batches[group])
		_add(group.capitalize(), mesh, materials[group], group in ["Solids", "Cloth"])


static func placement(prop: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(float(prop.heading_deg))), Vector3(prop.east_m, 0.0, -float(prop.north_m)))


static func _empty_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays


static func _append(into: Array, from: Array, at: Transform3D, group: String, id: String, phase: float) -> void:
	var base: int = into[Mesh.ARRAY_VERTEX].size()
	var count: int = from[Mesh.ARRAY_VERTEX].size()
	into[Mesh.ARRAY_VERTEX].append_array(at * (from[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	into[Mesh.ARRAY_NORMAL].append_array(Transform3D(at.basis, Vector3.ZERO) * (from[Mesh.ARRAY_NORMAL] as PackedVector3Array))
	var colours := PackedColorArray()
	colours.resize(count)
	var uv: PackedVector2Array = from[Mesh.ARRAY_TEX_UV] if from[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	uv.resize(count)
	var uv2 := PackedVector2Array()
	uv2.resize(count)
	if group == "Solids":
		var look: Array = PLAIN[id]
		var occlusion: Variant = from[Mesh.ARRAY_COLOR]
		for i in count:
			colours[i] = Color(look[0], occlusion[i].r if occlusion != null else 1.0)
		uv.fill(Vector2(look[1], look[2]))
	elif group == "Emitters":
		colours.fill(EMITTERS[id][0])
		uv2.fill(Vector2(EMITTERS[id][1], EMITTERS[id][2]))
	elif group == "Cloth":
		colours.fill(Color(PLAIN[id][0], phase))
	into[Mesh.ARRAY_COLOR].append_array(colours)
	into[Mesh.ARRAY_TEX_UV].append_array(uv)
	into[Mesh.ARRAY_TEX_UV2].append_array(uv2)
	var indices := PackedInt32Array(from[Mesh.ARRAY_INDEX])
	for i in indices.size():
		indices[i] += base
	into[Mesh.ARRAY_INDEX].append_array(indices)


## Ground lights flush with the turf along the racing line, and the halos of the flood lamps.
func _build_lights(venue: Dictionary) -> void:
	var rows: Array = [] # [position, colour, phase, radius, level]
	var line: Array = RaceVenue.racing_line(venue.track, 24)
	var length := 0.0
	var next := 0.0
	var pucks: Array = []
	for i in line.size():
		var a := Vector3(line[i][1], 0.05, -line[i][0])
		var b := Vector3(line[(i + 1) % line.size()][1], 0.05, -line[(i + 1) % line.size()][0])
		var span := a.distance_to(b)
		while next < length + span:
			pucks.append([a.lerp(b, (next - length) / span), next])
			next += PUCK_SPACING_M
		length += span
	for puck: Array in pucks:
		rows.append([puck[0], Color(0.25, 0.85, 1.0), puck[1] / length, 0.15, 1.3])
	for prop: Dictionary in venue.props:
		var at := placement(prop)
		if prop.kind == "light_mast":
			for k in 4:
				rows.append([at * Vector3(-0.66 + 0.44 * k, 6.50, -0.17), Color(1.0, 0.90, 0.74), -1.0, 0.75, 0.30])
		elif prop.kind == "start_arch":
			for x: float in [-1.9, 1.9]:
				for z: float in [-0.42, 0.42]:
					rows.append([at * Vector3(x, 5.10, z), Color(0.75, 0.92, 1.0), -1.0, 0.45, 0.30])
	var quad := QuadMesh.new()
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.use_colors = true
	sprites.use_custom_data = true
	sprites.mesh = quad
	sprites.instance_count = rows.size()
	for i in rows.size():
		sprites.set_instance_transform(i, Transform3D(Basis(), rows[i][0]))
		sprites.set_instance_color(i, rows[i][1])
		sprites.set_instance_custom_data(i, Color(rows[i][2], rows[i][3], rows[i][4], 0.0))
	var node := MultiMeshInstance3D.new()
	node.name = "LightSprites"
	node.multimesh = sprites
	node.material_override = _material("sprite")
	_lamps.append(node.material_override)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_sprites = node
