## RCB-07. The Home preview builds only the dry model. Active rides add a
## bounded, world-space trail and shaft observer on first presentation.
extends Node3D

const ID := "openrc-speedboat-460"
const Manta := preload("res://data/boats/manta_720.gd")
const Nitro := preload("res://vehicles/boat/manta_nitro.gd")
const MANTA_PATH := "res://assets/vehicles/boat/manta720.glb"
const MANTA_STAND_PATH := "res://assets/vehicles/boat/manta720-stand.glb"
const ShaderClock := preload("res://render/shader_clock.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const Frames := preload("res://render/frames.gd")
const PropBlur := preload("res://render/propeller_blur.gd")
const Lake := preload("res://physics/lake_surface.gd")
const MODEL_PATH := "res://assets/vehicles/boat/boat.glb"
const WATER_DETAIL := "res://assets/vehicles/boat/water_detail.png"
const WAKE_SHADER := preload("res://vehicles/boat/wake.gdshader")
const SCUFF_SHADER := preload("res://vehicles/boat/impact_scuff.gdshader")
const SAMPLES := 192
const LOW_SAMPLES := 64
const SPACING_M := 0.08
const LIFETIME_S := 1.8

var vehicle_id := ID
var skin := ""
var _manta := false
var _nitro: Nitro
var _model: Node3D
var _hull: MeshInstance3D
var _scuff: ShaderMaterial
var _damage := Vector3.ZERO
var _strike := Vector3.ZERO
var _straight_rudder: Mesh
var _rudder: Node3D
var _pushrod: Node3D
var _horn_offset: Vector3
var _boot: Vector3
var _prop: Node3D
var _blur: Node3D
var _blur_prepared := false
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


func _ready() -> void:
	build()


func build() -> bool:
	if _model != null:
		return true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_manta = Manta.is_manta(vehicle_id)
	var path := MANTA_PATH if _manta else MODEL_PATH
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			_model = scene.instantiate() as Node3D
	elif FileAccess.file_exists(path):
		# Developer checkout before the first scene import.
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) == OK:
			_model = document.generate_scene(state) as Node3D
	if _model == null:
		push_error("The Club speedboat GLB could not be loaded.")
		return false
	add_child(_model)
	# Each drive has its own paint family even when the hull GLB is shared.
	if VehiclePaint.has_family(vehicle_id):
		var paint := VehiclePaint.apply(self, vehicle_id, skin)
		if not paint.ok:
			push_warning(paint.error)
			_model.free()
			_model = null
			return false
	_hull = _model.find_child("hull", true, false) as MeshInstance3D
	_rudder = _model.find_child("rudder_hinge", true, false) as Node3D
	_pushrod = _model.find_child("pushrod", true, false) as Node3D
	var boot := _model.find_child("steering_boot", true, false) as Node3D
	if _pushrod != null and boot != null and _rudder != null:
		_horn_offset = _rudder.transform.affine_inverse() * _pushrod.position
		_boot = boot.position
	else:
		_pushrod = null
	_prop = _model.find_child("propeller", true, false) as Node3D
	if _manta and (_hull == null or _rudder == null or _prop == null or _prop.get_parent() != _rudder):
		push_error("Manta requires a hull and a propeller on the outboard hinge.")
		_model.free()
		_model = null
		return false
	if vehicle_id == Manta.NITRO:
		_nitro = Nitro.new()
		_rudder.add_child(_nitro)
	return true


## Accepted damage fractions and last hull contact in the model frame (+X
## starboard, +Y up, -Z forward). Seeking a replay can also undo any strike.
func set_damage(hull: float, prop: float, rudder: float,
		local_point: Vector3 = Vector3(0, 0, -0.30)) -> void:
	var damage := Vector3(hull, prop, rudder).clampf(0.0, 1.0)
	if _model == null or (damage == _damage and (damage.x == 0.0 or local_point == _strike)):
		return
	if _hull != null and (damage.x != _damage.x or local_point != _strike):
		if damage.x == 0.0:
			_hull.material_overlay = null
		else:
			_show_scuff(local_point, damage.x)
	if _prop != null and damage.y != _damage.y:
		# Tilt the shaft, leaving local Z free to spin. The blur follows the pivot.
		_prop.rotation.y = damage.y * 0.28
	# Only rebuild the blade at visible increments during a slide.
	var bend := snappedf(damage.z, 0.0625)
	if _manta:
		# A bent transom bracket tilts the entire steerable leg and shaft.
		_rudder.rotation.z = bend * 0.22
	elif _rudder is MeshInstance3D and bend != snappedf(_damage.z, 0.0625):
		_bend_rudder(_rudder, bend)
	_damage = damage
	_strike = local_point


func _show_scuff(point: Vector3, severity: float) -> void:
	if _scuff == null:
		_scuff = ShaderMaterial.new()
		_scuff.shader = SCUFF_SHADER
	# Project strikes on the steering gear back to the transom.
	if _manta:
		point.z = minf(point.z, 0.244 if absf(point.x) < 0.095 else 0.270)
		point.y = maxf(point.y, -0.013 if absf(point.x) < 0.095 else -0.042)
	else:
		point.z = minf(point.z, 0.147)
		point.y = maxf(point.y, -0.034)
	_scuff.set_shader_parameter("contact", point)
	_scuff.set_shader_parameter("severity", severity)
	_hull.material_overlay = _scuff


## The Sprint exports its horn and foil as one mesh. Bend only the foil
## below its mounting pin, keeping steering and pushrod travel intact.
func _bend_rudder(part: MeshInstance3D, severity: float) -> void:
	if _straight_rudder == null:
		_straight_rudder = part.mesh
	if severity == 0.0:
		part.mesh = _straight_rudder
		return
	var bent := ArrayMesh.new()
	var root := Vector3(0, 0.023, 0)
	var tilt := Basis(Vector3.BACK, 0.38 * severity)
	for surface in _straight_rudder.get_surface_count():
		var arrays := _straight_rudder.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in vertices.size():
			if vertices[i].y < root.y + 0.0001:
				vertices[i] = root + tilt * (vertices[i] - root)
				normals[i] = tilt * normals[i]
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		bent.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		bent.surface_set_material(surface, _straight_rudder.surface_get_material(surface))
	part.mesh = bent


func configure_lake(lake: Dictionary) -> void:
	reset_effects()
	_lake = lake
	if _foam != null:
		_bind_waves()


## Only called under an opaque loading cover. Reset before revealing the view.
func prime_surfaces() -> void:
	# The initial disarmed pose already sampled time zero. Allow a covered
	# exhaust draw at the same instant before the first real ignition.
	if _nitro != null:
		_nitro.reset()
	present(0.0, 0.0, 0.0, 12000.0, 12000.0)
	if _hull != null and _damage.x == 0.0:
		_show_scuff(Vector3(0, 0.033, -0.3), 1.0)
	if effects_enabled:
		if _trail == null:
			_create_trail()
		_emit(global_position + global_basis.z * 0.16, -global_basis.z, 4.0, 0.8, 0.0)


func reset_effects() -> void:
	if _nitro != null:
		_nitro.reset()
		_rudder.rotation.x = 0.0
	if _scuff != null and _damage.x == 0.0:
		_hull.material_overlay = null
	_epoch = 0.0
	_next = 0
	_last_time = -1.0
	_last_emission = -1.0
	if _trail != null:
		_trail.multimesh.visible_instance_count = 0
		_trail.hide()
	if _blur != null:
		_blur.update(0.0)


func present(time_s: float, steering: float,
		shaft_angle: float = 0.0, shaft_rpm: float = 0.0, engine_rpm: float = 0.0) -> void:
	if _prop == null or _rudder == null:
		return
	if time_s < _last_time:
		reset_effects()
	_prop.rotation.z = shaft_angle
	var angle := clampf(steering, -1.0, 1.0) * PI / 6.0
	if not is_equal_approx(angle, _rudder.rotation.y):
		_rudder.rotation.y = angle
		if _pushrod != null:
			# In the common boat frame the rod follows the horn and slides through the boot.
			var pin := _rudder.transform * _horn_offset
			_pushrod.transform = Transform3D(Basis.looking_at(_boot - pin), pin)
	if _nitro != null and effects_enabled:
		# A small mount oscillation avoids sampling the firing rate above display Nyquist.
		var load := clampf(engine_rpm / 30000.0, 0.0, 1.0)
		_rudder.rotation.x = 0.008 * sqrt(load) * sin(time_s * TAU * 13.0)
		if spray_enabled:
			_nitro.present(time_s, load)
	if not _blur_prepared and shaft_rpm > 0.0:
		_blur_prepared = true
		# The shared observer measures descendants of the shaft pivot. Blender
		# exports the whole rotating assembly as one mesh at that pivot.
		if _prop is MeshInstance3D:
			var blades := _prop
			_prop = Node3D.new()
			_prop.transform = blades.transform
			blades.name = "blades"
			_prop.name = "propeller"
			blades.get_parent().add_child(_prop)
			blades.reparent(_prop, false)
			blades.transform = Transform3D.IDENTITY
		_blur = PropBlur.attach({root = _model, propeller = _prop, has_propeller = true}, null, self)
	if _blur != null:
		_blur.update(shaft_rpm)
	if time_s == _last_time:
		return
	_last_time = time_s
	if _trail != null and _trail.visible:
		_foam.set_shader_parameter("ride_seconds", ShaderClock.value(time_s))
		_foam.set_shader_parameter("trail_seconds", time_s - _epoch)
		if time_s - _last_emission >= LIFETIME_S:
			_trail.hide()


## Return wet speed for the mixer even when the visible wake is disabled.
func observe(body: PackedFloat64Array, time_s: float, wash: float, native: RefCounted,
		plane: PackedFloat64Array, steering_rad := 0.0) -> float:
	var sample: PackedFloat64Array
	# The native observer is calibrated for the Sprint V-bottom.
	if _manta:
		sample = wake_sample(body, plane, wash, true)
	elif native != null and native.has_method("wake_sample"):
		sample = native.wake_sample(body, plane, wash)
	else:
		sample = wake_sample(body, plane, wash)
	if sample.is_empty():
		return 0.0
	var stern := Vector3(sample[1], -sample[5], -sample[0])
	if not effects_enabled or (time_s - _last_emission < 0.055 and stern.distance_squared_to(_last_point) < SPACING_M * SPACING_M):
		return sample[4]
	if _trail == null:
		_create_trail()
	var forward := Vector3(sample[3], 0.0, -sample[2]).normalized()
	var jet := (0.5 + clampf(steering_rad, -PI / 6.0, PI / 6.0) * 3.0 / PI) if _manta else 1.0
	_emit(stern, forward, sample[4], wash, time_s, Color(sample[6], sample[7], sample[8], jet))
	return sample[4]


## Linear cut of one side of the V. Return the wet fraction of half-beam.
static func _wet_span(keel: float, chine: float) -> float:
	if keel <= 0.0 and chine <= 0.0:
		return 0.0
	if keel >= 0.0 and chine >= 0.0:
		return 1.0
	return maxf(keel, chine) / absf(keel - chine)


## The Manta's 62 mm stern sections each have a flat shoe between two
## sloping chines. Clip those three strips separately at the local waterline.
static func _wet_shoe(depth: float, lateral: float, down: float) -> float:
	var inside := depth - 0.02046 * lateral
	var outside := depth + 0.01054 * lateral
	var inner_chine := depth - 0.02728 * lateral - 0.00924 * down
	var outer_chine := depth + 0.02449 * lateral - 0.01023 * down
	return (0.22 * _wet_span(inner_chine, inside) + _wet_span(inside, outside)
			+ 0.45 * _wet_span(outside, outer_chine)) / 1.67


## Wet transom and horizontal speed of that point, including yaw and roll.
## A rotating wet prop can leave bubbles with the keel clear of the surface.
static func wake_sample(body: PackedFloat64Array, plane: PackedFloat64Array, wash: float,
		manta := false) -> PackedFloat64Array:
	if body.size() != 13 or plane.size() != 8 or not is_finite(plane[0]):
		return PackedFloat64Array()
	var axes := Frames.quat_to_render(body.slice(6, 10))
	var aft := 0.270 if manta else 0.1472
	var down := 0.042 if manta else 0.034
	var stern := axes * Vector3(0.0, -down, aft)
	var forward := -axes.z.slide(Vector3.UP)
	var depth := plane[0] - aft * plane[1] + down * plane[3]
	var u := body[3] + down * body[11]
	var v := body[4] - aft * body[12] - down * body[10]
	var w := body[5] + aft * body[11]
	var vertical := u * plane[4] + v * plane[5] + w * plane[6]
	var port: float
	var starboard: float
	if manta:
		port = _wet_shoe(depth - 0.128 * plane[2], -plane[2], plane[3])
		starboard = _wet_shoe(depth + 0.128 * plane[2], plane[2], plane[3])
	else:
		var edge := depth - 0.0675 * 0.3249196962329063 * plane[3]
		port = _wet_span(depth, edge - 0.0675 * plane[2])
		starboard = _wet_span(depth, edge + 0.0675 * plane[2])
	var speed := sqrt(maxf(0.0, u*u + v*v + w*w - vertical*vertical)) if maxf(port, starboard) > 0.0 else 0.0
	if axes.y.y <= 0.0 or forward.length_squared() < 0.01 or (speed < 0.12 and wash < 0.025):
		return PackedFloat64Array()
	var closing := u * plane[1] + v * plane[2] + w * plane[3] - plane[7]
	return PackedFloat64Array([body[0] - stern.z, body[1] + stern.x, -forward.z, forward.x, speed,
			body[2] - aft * plane[4] + down * plane[6] - depth,
			port, starboard, clampf((closing - 0.25) / 1.5, 0.0, 1.0)])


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


func _create_trail() -> void:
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
	_foam.set_shader_parameter("tunnel_hull", _manta)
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
