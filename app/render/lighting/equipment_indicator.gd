extends RefCounted
## Small authored electronics apertures. Bind only the named powered material on the selected host.
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const Exposure := preload("res://render/world/exposure.gd")

var _material: BaseMaterial3D
var _nominal := 0.0
var _lights: Array[Light3D] = []
var _last_emission := -1.0
var _banks: Array[Transform3D] = []
var _host: MeshInstance3D
var _compatibility := false
var _last_energy := -1.0
var _lamp := LampTable.lamp("equipment_diffuser")


## The quad's two banks per face are separated across local X. Its cover lies beyond the dies.
func bind(host: MeshInstance3D, material_name: String, normal: Vector3, split_banks: bool, install_spill := true,
		cover_depth := 0.0) -> bool:
	if host == null or host.mesh == null:
		return false
	for index in host.mesh.get_surface_count():
		var source := host.get_active_material(index) as BaseMaterial3D
		if source == null or source.resource_name != material_name or not source.emission_enabled:
			continue
		_material = source.duplicate() as BaseMaterial3D
		_nominal = Exposure.day_energy(source)
		_material.set_meta(&"driven_emission", true)
		host.set_surface_override_material(index, _material)
		if not install_spill:
			return true
		var vertices: PackedVector3Array = host.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
		if vertices.is_empty():
			return false
		_host = host
		if normal == Vector3.ZERO:
			# A single diffuser follows the case vertex nearest the centre of its surface.
			var center := Vector3.ZERO
			for vertex: Vector3 in vertices:
				center += vertex
			center /= vertices.size()
			var contact := vertices[0]
			for vertex: Vector3 in vertices:
				if center.distance_squared_to(vertex) < center.distance_squared_to(contact):
					contact = vertex
			var diffuser := OmniLight3D.new()
			diffuser.omni_range = 0.09
			diffuser.position = contact
			_install(diffuser)
			return true
		_lamp = LampTable.lamp("equipment_bank")
		_compatibility = RenderingServer.get_current_rendering_method() == "gl_compatibility"
		for side in (2 if split_banks else 1):
			var bounds := AABB()
			var found := false
			for point: Vector3 in vertices:
				if split_banks and (point.x > 0.0) != (side == 1):
					continue
				bounds = bounds.expand(point) if found else AABB(point, Vector3.ZERO)
				found = true
			if found:
				var contact := bounds.get_center()
				contact += normal * (maxf(cover_depth - contact.dot(normal), 0.0) + 0.0005)
				_banks.append(Transform3D(Basis.looking_at(normal), contact))
		return not _banks.is_empty()
	return false


func _install(light: Light3D) -> void:
	_lamp.apply_falloff(light)
	light.visible = false
	light.name = _material.resource_name + "_spill"
	light.light_color = _material.emission
	light.distance_fade_enabled = true
	light.distance_fade_begin = 3.0
	light.distance_fade_length = 3.0
	_host.add_child(light, true)
	_lights.append(light)


static func spill_allowed() -> bool:
	return Policy.quality != "low" if ScenePolicy.level == 0 else (
		ScenePolicy.admits_detail(4) and ScenePolicy.aircraft_spill_limit(Policy.quality) > 0)


func set_power(gain: float, exposure: float, allowed := spill_allowed()) -> void:
	if _material == null:
		return
	var eye := maxf(exposure, 0.001)
	var emission := gain * Exposure.lens_energy(_nominal) # LGT-17: as bright on the screen as by day
	if not _banks.is_empty():
		# Compatibility applies material emission gain before its sRGB conversion.
		var cap := minf(0.7, 0.45 / eye)
		emission = gain * minf(_nominal, sqrt(cap) if _compatibility else cap)
	if emission != _last_emission:
		if _material.emission_enabled != (emission > 0.0):
			_material.emission_enabled = emission > 0.0
		_material.emission_energy_multiplier = emission
		_last_emission = emission
	if _host == null:
		return
	var energy := gain * _lamp.energy(eye) if allowed else 0.0
	if energy == _last_energy:
		return
	if energy > 0.0 and _lights.is_empty():
		for bank: Transform3D in _banks:
			var diode := SpotLight3D.new()
			diode.spot_range = 0.12
			diode.spot_angle = 68.0
			diode.transform = bank
			_install(diode)
	for light: Light3D in _lights:
		light.light_energy = energy
		if (_last_energy > 0.0) != (energy > 0.0):
			light.visible = energy > 0.0
	_last_energy = energy


## Each directional bank contributes one instance, independent of local-light quality.
func append_glows(batch: MultiMesh) -> void:
	for bank: Transform3D in _banks:
		var index := batch.visible_instance_count
		batch.set_instance_transform(index, bank)
		batch.set_instance_custom_data(index, _material.emission.srgb_to_linear())
		batch.visible_instance_count += 1
