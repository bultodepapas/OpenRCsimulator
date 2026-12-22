## VQ-07e: capture the field alone, never the live vehicle. Beyond the active
## strip, materials blend back to the sky. Water owns its separate receiver.
extends ReflectionProbe

const Atmosphere := preload("res://render/atmosphere.gd")
const Clock := preload("res://render/shader_clock.gd")
const High := preload("res://render/high_graphics_profile.gd")
const FIELD_LAYER := 8
const SWITCH := "OPENRC_FIELD_REFLECTIONS"

var _grass: ShaderMaterial
var _captured_sun := Vector3.ZERO
var _captured_cloud := Vector2.ZERO
var _captured_clock := 0.0
var _offset := 0.001


static func attach(field_root: Node3D, field: Dictionary, grass: ShaderMaterial) -> void:
	if OS.get_environment(SWITCH) != "on" or High.daylight == "off" or not High.active():
		return
	# Photographic and urban sites have separate sky and water policies.
	if field.id not in ["default", "green_paradise"] or not Atmosphere.sky_experiment.is_empty():
		return
	_install(field_root, field, grass)


static func _install(field_root: Node3D, field: Dictionary, grass: ShaderMaterial) -> void:
	for surface: Dictionary in field.surfaces:
		if surface.id == field.runway:
			var probe := new()
			probe.name = "StripReflection"
			probe._grass = grass
			probe.position = Vector3(surface.center_east, 1.6, -surface.center_north)
			probe.size = Vector3(120.0, 28.0, 90.0)
			probe.blend_distance = 10.0
			probe.max_distance = 200.0
			probe.mesh_lod_threshold = 4.0
			probe.update_mode = ReflectionProbe.UPDATE_ONCE
			probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
			probe.cull_mask = FIELD_LAYER
			probe.reflection_mask = 1
			field_root.add_child(probe)
			return


## The lake and the strip share the static capture layer. Walk the completed
## field once, even if the activity is still paused under the loading cover.
static func mark_field(field_root: Node, water: Node) -> void:
	if field_root.has_meta(&"reflection_layers_ready"):
		return
	var pending: Array[Node] = [field_root]
	while not pending.is_empty():
		var item: Node = pending.pop_back()
		pending.append_array(item.get_children())
		if item is GeometryInstance3D and item != water and (water != null or item.layers != 0):
			item.layers |= FIELD_LAYER
	field_root.set_meta(&"reflection_layers_ready", true)


func _ready() -> void:
	mark_field(get_parent(), get_parent().get_node_or_null("Lake/Water"))
	request_refresh()


func _process(_delta: float) -> void:
	_sync(false)


## World and Atmosphere also invalidate the cube on explicit sky edits.
func request_refresh() -> void:
	_sync(true)


func _sync(force: bool) -> void:
	# During time flow the ground uniform can follow the moon at night.
	var sun: Vector3 = _grass.get_shader_parameter(&"sun_dir")
	var daylight := sun.y > sin(deg_to_rad(2.0))
	if not Atmosphere.state.is_empty() and get_parent().get_meta(&"lighting_snapshot", {}).is_empty():
		daylight = daylight and Atmosphere.state.light_source == "sun"
	if not daylight:
		hide()
		return
	var phase := Atmosphere.cloud_phase
	var cloud := Atmosphere.last_cloud_offset + Vector2(phase.x, phase.y)
	# Refresh on a meaningful change of light or a quarter-cell of drift.
	# Limit weather recaptures even in a fast wind. Paused time stays still.
	var elapsed := fposmod(Clock.last_clock - _captured_clock, Clock.WRAP_S)
	if not force and visible and _captured_sun.dot(sun) >= cos(deg_to_rad(3.0)) \
			and (elapsed < 4.0 or cloud.distance_squared_to(_captured_cloud) < 0.0625):
		return
	show()
	_captured_sun = sun
	_captured_cloud = cloud
	_captured_clock = Clock.last_clock
	# Godot requeues UPDATE_ONCE on a transform change. Keep the anchor bounded.
	position.x += _offset
	_offset = -_offset
