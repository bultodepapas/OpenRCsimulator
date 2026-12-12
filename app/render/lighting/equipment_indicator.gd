extends RefCounted
## Small authored electronics apertures. Bind only the named powered material on the selected host.
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")

var _material: BaseMaterial3D
var _nominal := 0.0
var _lights: Array[Light3D] = []
var _last_gain := -1.0
var _last_energy := -1.0


## The quad's two banks per face are separated across local X. Use a vertex on each bank nearest its centre.
func bind(host: MeshInstance3D, material_name: String, normal: Vector3, split_banks: bool, install_spill := true) -> bool:
	if host == null or host.mesh == null:
		return false
	for index in host.mesh.get_surface_count():
		var source := host.get_active_material(index) as BaseMaterial3D
		if source == null or source.resource_name != material_name or not source.emission_enabled:
			continue
		_material = source.duplicate() as BaseMaterial3D
		_nominal = _material.emission_energy_multiplier
		host.set_surface_override_material(index, _material)
		if not install_spill:
			return true
		var vertices: PackedVector3Array = host.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
		if vertices.is_empty():
			return false
		var banks: Array[PackedVector3Array] = [PackedVector3Array()]
		if split_banks:
			banks.append(PackedVector3Array())
		for v: Vector3 in vertices:
			banks[1 if split_banks and v.x > 0.0 else 0].append(v)
		for bank: PackedVector3Array in banks:
			if bank.is_empty():
				continue
			var center := Vector3.ZERO
			for point: Vector3 in bank:
				center += point
			center /= bank.size()
			var contact := bank[0]
			for point: Vector3 in bank:
				if center.distance_squared_to(point) < center.distance_squared_to(contact):
					contact = point
			var light: Light3D
			if normal == Vector3.ZERO:
				var diffuser := OmniLight3D.new()
				diffuser.omni_range = 0.09
				light = diffuser
			else:
				var diode := SpotLight3D.new()
				diode.spot_range = 0.16
				diode.spot_angle = 68.0
				diode.basis = Basis.looking_at(normal)
				light = diode
			light.name = material_name + "_spill"
			light.position = contact + normal * 0.0005
			light.light_color = source.emission
			light.distance_fade_enabled = true
			light.distance_fade_begin = 3.0
			light.distance_fade_length = 3.0
			host.add_child(light, true)
			_lights.append(light)
		return true
	return false


func set_power(gain: float, exposure: float) -> void:
	if _material == null:
		return
	if gain != _last_gain:
		_material.emission_enabled = gain > 0.0
		_material.emission_energy_multiplier = gain * _nominal
		_last_gain = gain
	var allowed := Policy.quality != "low" if ScenePolicy.level == 0 else (
		ScenePolicy.admits_detail(4) and ScenePolicy.aircraft_spill_limit(Policy.quality) > 0)
	var energy := gain * minf(0.012, 0.015 / maxf(exposure, 0.001)) if allowed else 0.0
	if energy == _last_energy:
		return
	_last_energy = energy
	for light: Light3D in _lights:
		light.light_energy = energy
		light.visible = energy > 0.0
