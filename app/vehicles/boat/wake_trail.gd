## A bounded, world-space foam trail for a single hull or float.
## Consumers provide accepted, rendered contact locations and the simulation clock.
extends Node3D

const ShaderClock := preload("res://render/shader_clock.gd")
const Lake := preload("res://physics/lake_surface.gd")
const WATER_DETAIL := "res://assets/vehicles/boat/water_detail.png"
const WAKE_SHADER := preload("res://vehicles/boat/wake.gdshader")
const SAMPLES := 192
const LOW_SAMPLES := 64
const SPACING_M := 0.08
const LIFETIME_S := 1.8

var _trail: MultiMeshInstance3D
var _foam: ShaderMaterial
var _lake: Dictionary
var _next := 0
var _last_time := -1.0
var _last_emission := -1.0
var _last_point := Vector3.ZERO
var effects_enabled := true
var spray_enabled := true
var _epoch := 0.0
var _deposits := PackedColorArray()


func configure_lake(lake: Dictionary) -> void:
	reset_effects()
	_lake = lake
	if _foam != null:
		_bind_waves()


func reset_effects() -> void:
	_epoch = 0.0
	_next = 0
	_last_time = -1.0
	_last_emission = -1.0
	if _trail != null:
		_trail.multimesh.visible_instance_count = 0
		_trail.hide()


func advance_trail(time_s: float) -> void:
	if time_s == _last_time:
		return
	_last_time = time_s
	if _trail != null and _trail.visible:
		_foam.set_shader_parameter("ride_seconds", ShaderClock.value(time_s))
		_foam.set_shader_parameter("trail_seconds", time_s - _epoch)
		if time_s - _last_emission >= LIFETIME_S:
			_trail.hide()


func deposit(point: Vector3, forward: Vector3, speed: float, wash: float, stamp: float,
		contact: Color, tunnel := false) -> void:
	if not effects_enabled or (stamp - _last_emission < 0.055 and point.distance_squared_to(_last_point) < SPACING_M * SPACING_M):
		return
	if _trail == null:
		_create_trail(tunnel)
	_emit(point, forward, speed, wash, stamp, contact)


func _emit(point: Vector3, forward: Vector3, speed: float, wash: float, stamp: float,
		contact: Color = Color(1.0, 1.0, 0.0)) -> void:
	var inset := 8.0
	if not _lake.is_empty():
		inset = Lake.shore_distance_validated(_lake, -point.z, point.x)
	if inset <= 0.1:
		return
	var batch := _trail.multimesh
	# Compatibility stores custom data at half precision. Keep timestamps
	# small and expire old entries permanently, including after long stops.
	if stamp - _epoch >= 8.0:
		var shift := stamp - _epoch
		_epoch = stamp
		for i in batch.visible_instance_count:
			var data := _deposits[i]
			data.r = maxf(-2.0, data.r - shift)
			_deposits[i] = data
			batch.set_instance_custom_data(i, data)
	batch.set_instance_transform(_next, Transform3D(Basis.looking_at(forward), point))
	_deposits[_next] = Color(stamp - _epoch, minf(speed, 12.0), wash, inset)
	batch.set_instance_custom_data(_next, _deposits[_next])
	batch.set_instance_color(_next, contact)
	_next = (_next + 1) % batch.instance_count
	if batch.visible_instance_count < batch.instance_count:
		batch.visible_instance_count += 1
	_last_point = point
	_last_emission = stamp
	if not _trail.visible:
		_trail.show()


func _bind_waves() -> void:
	var waves: Array = _lake.get("waves", [])
	var bounds: Dictionary = _lake.get("wave_bounds", {})
	_foam.set_shader_parameter("shore_fade", float(bounds.get("shore_fade_m", 5.5)))
	_foam.set_shader_parameter("mean_y", -float(_lake.get("water_level_down_m", 0.0)))
	_foam.set_shader_parameter("wave_count", waves.size())
	for i in waves.size():
		var wave: Dictionary = waves[i]
		var k := TAU / float(wave.wavelength_m)
		var h := float(wave.heading_rad)
		var shape := Vector4(k * cos(h), k * sin(h), TAU / float(wave.period_s), wave.amplitude_m)
		_foam.set_shader_parameter("wave" + str(i), shape)
		_foam.set_shader_parameter("phase" + str(i), wave.phase_rad)


func _create_trail(tunnel := false) -> void:
	# Each instance is a deposit. The shader spreads two crests, a center
	# wash and six ballistic spray quads from the same time-stamped transform.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in (9 if spray_enabled else 3):
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE,
				Vector2.ONE, Vector2.DOWN, Vector2.ZERO]:
			surface.set_uv(uv)
			surface.add_vertex(Vector3(uv.x - 0.5, part, uv.y - 0.5))
	surface.index()
	_foam = ShaderMaterial.new()
	_foam.shader = WAKE_SHADER
	_foam.set_shader_parameter("tunnel_hull", tunnel)
	_foam.set_shader_parameter("froth", load(WATER_DETAIL))
	_foam.render_priority = 4
	_bind_waves()
	_deposits.resize(SAMPLES if spray_enabled else LOW_SAMPLES)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.use_colors = true
	batch.mesh = surface.commit()
	batch.instance_count = _deposits.size()
	batch.visible_instance_count = 0
	_trail = MultiMeshInstance3D.new()
	_trail.name = "SternTrail"
	_trail.multimesh = batch
	_trail.material_override = _foam
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 4.0
	_trail.top_level = true
	add_child(_trail)
	_trail.global_transform = Transform3D.IDENTITY
