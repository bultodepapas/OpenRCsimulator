## Incident sunlight at finite water volumes in the stock Club. Dark on an
## unknown sky route. The observer's cover, night light and lightning never enter.
extends RefCounted

const SkyMirror := preload("res://render/sun/sky_mirror.gd")
const StormBank := preload("res://render/weather/storm_bank.gd")
const INVALID := Vector3(INF, INF, INF)
var _result := {storm_center = Vector3.ZERO, storm_radii = Vector3.ZERO, storm_wetness = 0.0,
	storm_incident = 0.0, spray_incident = 0.0}
var _curtain_id := 0
var _bank_boxes: Array[AABB] = []


func sample(environment: Environment, eye: Vector3, sun: Vector3, nozzle: Vector3,
		want_rain: bool, want_spray: bool) -> Dictionary:
	_result.storm_wetness = 0.0
	_result.storm_incident = 0.0
	_result.spray_incident = 0.0
	if environment == null or environment.sky == null or not eye.is_finite() \
			or not sun.is_normalized() or sun.y <= 0.06:
		return _result
	var sky := environment.sky.sky_material as ShaderMaterial
	if sky == null or float(sky.get_shader_parameter(&"sun_disc")) <= 0.0:
		return _result
	var bank: StormBank
	if environment.has_meta(&"fw_storm_bank"):
		var ref: WeakRef = environment.get_meta(&"fw_storm_bank") as WeakRef
		if ref != null:
			bank = ref.get_ref() as StormBank
	# The stock pasture has a clear ten-metre disc. Require an elevated Sun
	# before relying on the surveyed clearance from the nearest trees.
	if want_spray and nozzle.is_finite() and eye.distance_squared_to(nozzle)<180.0*180.0 \
			and sun.y>0.72 and (bank == null or not bank.is_visible_in_tree()):
		_result.spray_incident = _transmission(sky, nozzle + Vector3(0, 1, 3), sun)
	if not want_rain or bank == null or not bank.is_visible_in_tree():
		return _result
	var sheet := bank.get_node_or_null("RainCurtain0") as MeshInstance3D
	if sheet == null or not sheet.mesh is QuadMesh or not sheet.material_override is ShaderMaterial:
		return _result
	# Observe the currently drawn bank. A distant copy after a camera cut has
	# no support until the weather owner refreshes it for the new eye.
	if bank.global_position.distance_squared_to(eye)>22000.0*22000.0:
		return _result
	var size: Vector2 = (sheet.mesh as QuadMesh).size
	var center := bank.global_position + Vector3(size.x * 0.34, size.y * 0.18, 0.0)
	var radii := Vector3(size.x * 0.09, size.y * 0.12, size.x * 0.045)
	_result.storm_center = center
	_result.storm_radii = radii
	if sheet.get_instance_id() != _curtain_id:
		_curtain_id = sheet.get_instance_id()
		_bank_boxes.clear()
		for puff: Node in bank.get_children():
			if puff is MeshInstance3D and str(puff.name).begins_with("CloudLobe") and puff.mesh is QuadMesh:
				var puff_size: Vector2 = (puff.mesh as QuadMesh).size
				var extent := Vector3(puff_size.x, puff_size.y, puff_size.x)
				_bank_boxes.append(AABB(puff.position - extent*0.5, extent))
	if _bank_boxes.is_empty():
		return _result
	var origin := center - bank.global_position
	for bounds: AABB in _bank_boxes:
		# Minkowski expansion conservatively shades the entire wet patch on contact.
		if AABB(bounds.position-radii, bounds.size+radii*2.0).intersects_ray(origin,sun) != null:
			return _result
	var wetness: Variant = (sheet.material_override as ShaderMaterial).get_shader_parameter(&"opacity")
	if not (wetness is float and wetness>0.0 and wetness<=1.0):
		return _result
	# Admit only the common clear portion of five rays through this small shaft.
	# At a sharp edge prefer an ordinary shower to an unsupported lit half.
	var incident := _transmission(sky, center, sun)
	for offset: Vector3 in [Vector3(radii.x,0,0), Vector3(-radii.x,0,0),
			Vector3(0,radii.y,radii.z), Vector3(0,-radii.y,-radii.z)]:
		if incident<=0.0:
			break
		incident = minf(incident, _transmission(sky, center+offset, sun))
	_result.storm_incident = incident
	_result.storm_wetness = wetness
	return _result


static func _transmission(sky: ShaderMaterial, point: Vector3, sun: Vector3) -> float:
	if not bool(sky.get_shader_parameter(&"layered_appearance")):
		var cover: Variant = sky.get_shader_parameter(&"cloud_coverage")
		var cirrus: Variant = sky.get_shader_parameter(&"cirrus_strength")
		return 1.0 if cover is float and cover==0.0 and cirrus is float and cirrus==0.0 else 0.0
	var count := int(sky.get_shader_parameter(&"appearance_layer_count"))
	var layers: Variant = sky.get_shader_parameter(&"appearance_layer_parameters")
	var motion: Variant = sky.get_shader_parameter(&"appearance_layer_motion")
	var seeds: Variant = sky.get_shader_parameter(&"appearance_layer_seeds")
	var density := float(sky.get_shader_parameter(&"appearance_cloud_density"))
	if count<0 or count>8 or not is_finite(density):
		return 0.0
	if count==0 or density==0.0:
		return 1.0
	if not layers is PackedVector4Array or not motion is PackedVector4Array \
			or not seeds is PackedInt32Array or mini(layers.size(),mini(motion.size(),seeds.size()))<count:
		return 0.0
	var clear := 1.0
	for i in count:
		var layer: Vector4 = layers[i]
		var flow: Vector4 = motion[i]
		if not layer.is_finite() or not flow.is_finite() or layer.y<=0.0:
			return 0.0
		if layer.x<=point.y or layer.z<=0.0 or layer.w<=0.0:
			continue
		var p := point + sun*((layer.x-point.y)/sun.y)
		var cells := (Vector2(p.x,p.z)/layer.y + Vector2(flow.x,flow.y)).posmod(64.0)
		var body: float
		match roundi(flow.w):
			0, 4:
				body = SkyMirror.cloud_density(cells,seeds[i],layer.z,flow.z)
			1:
				body = SkyMirror.stretched_density(cells,seeds[i],layer.z,Vector2(3,51)/64.0)
			2:
				body = SkyMirror.stretched_density(cells,seeds[i],layer.z,Vector2(7,45)/64.0)
			_:
				# Continuous stratus has a horizon floor. Keep the opt-in dark there.
				return 0.0
		clear *= 1.0-clampf(body*layer.w*density,0.0,0.98)
	return exp(-SkyMirror.DISC_OPTICAL_SCALE*(1.0-clear))
