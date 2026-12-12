extends Node3D
## Work lights and a red pole beacon on the actual, damageable scenery placements.
const Policy := preload("res://render/lighting/lighting_policy.gd")
const MAX_SHELTERS := 2
const MAX_FLAGS := 1

var _fixtures: Array[Dictionary] = []
var _beacons: Array[Dictionary] = []
var _base_energy := 0.0
var _last_pulse := -1.0
var _clock_s := 0.0


func build(scenery: Node3D) -> void:
	name = "ClubFixtures"
	scenery.add_child(self)
	var shelters := 0
	var flags := 0
	for group: Dictionary in scenery.get_meta("source_definition").get("groups", []):
		if group.get("type") != "instances":
			continue
		for i in group.placements.size():
			var placement: Dictionary = group.placements[i]
			var prefab: String = placement.prefab
			if not ((prefab == "pit_shelter" and shelters < MAX_SHELTERS) or (prefab == "flagpole" and flags < MAX_FLAGS)):
				continue
			var mount := Node3D.new()
			mount.name = "%s_%d" % [prefab, i]
			mount.set_meta("damage_id", "prop:%s:%02d" % [group.id, i])
			mount.position = Vector3(placement.east, 0.0, -placement.north)
			mount.rotation.y = -deg_to_rad(placement.heading)
			add_child(mount)
			if prefab == "pit_shelter":
				shelters += 1
				for x: float in [-7.0, 7.0]:
					_work_light(mount, x)
			else:
				flags += 1
				_flag_beacon(mount)
	set_power(0.0, 1.0, 1.0)
	apply_damage(scenery.get_meta("damage_state", {}))


func _work_light(mount: Node3D, x: float) -> void:
	# The rafter underside is at 2.93 m on the centreline. Seat the housing against it.
	var center := Vector3(x, 2.88, 0.0)
	var fixture := BoxMesh.new()
	fixture.size = Vector3(0.72, 0.10, 0.18)
	_mesh(mount, fixture, center, Color("#464d51"))
	var diffuser := BoxMesh.new()
	diffuser.size = Vector3(0.66, 0.016, 0.14)
	var face := _mesh(mount, diffuser, center + Vector3.DOWN * 0.054, Color("#d7d9d3"))
	var light := SpotLight3D.new()
	light.name = "WorkLight"
	light.position = face.position + Vector3.DOWN * 0.012
	light.rotation.x = -PI / 2.0
	light.light_color = Color("#fff5e6")
	light.spot_angle = 65.0
	light.spot_attenuation = 0.75
	light.spot_range = 7.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 55.0
	light.distance_fade_length = 20.0
	mount.add_child(light, true)
	_fixtures.append({light = light, material = face.material_override})


func _flag_beacon(mount: Node3D) -> void:
	var bracket := BoxMesh.new()
	bracket.size = Vector3(0.045, 0.035, 0.40)
	_mesh(mount, bracket, Vector3(0, 7.99, 0.18), Color("#595d60"))
	var holder := CylinderMesh.new()
	holder.top_radius = 0.050
	holder.bottom_radius = 0.055
	holder.height = 0.035
	holder.radial_segments = 12
	_mesh(mount, holder, Vector3(0, 8.02, 0.36), Color("#393b3c"))
	var lens := SphereMesh.new()
	lens.radius = 0.046
	lens.height = 0.069
	lens.radial_segments = 12
	lens.rings = 6
	var face := _mesh(mount, lens, Vector3(0, 8.055, 0.36), Color("#772d2a"))
	var light := OmniLight3D.new()
	light.name = "FlagBeacon"
	light.position = face.position
	light.light_color = Color("#ff211a")
	light.omni_range = 2.3
	light.omni_attenuation = 1.8
	mount.add_child(light)
	_beacons.append({light = light, material = face.material_override})


func _mesh(parent: Node3D, mesh: PrimitiveMesh, center: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.46
	node.material_override = mat
	parent.add_child(node)
	return node


func set_power(factor: float, exposure: float, view_gain: float) -> void:
	# Bound fixture output in the same eye-adaptation space as the veranda lighting.
	_base_energy = factor * minf(2.0 * view_gain, 1.2 / exposure)
	for fixture: Dictionary in _fixtures:
		_drive(fixture, _base_energy)
	_last_pulse = -1.0
	set_clock(_clock_s)


func set_clock(clock_s: float) -> void:
	_clock_s = clock_s
	if _beacons.is_empty():
		return
	var pulse := 0.0
	if _base_energy > 0.0:
		pulse = 0.24 if Policy.reduced_flashes else 1.0 - smoothstep(0.35, 0.55, fposmod(clock_s, 2.0))
	if pulse == _last_pulse:
		return
	_last_pulse = pulse
	for fixture: Dictionary in _beacons:
		_drive(fixture, _base_energy * 0.45 * pulse)


func _drive(fixture: Dictionary, energy: float) -> void:
	var light: Light3D = fixture.light
	var mat: StandardMaterial3D = fixture.material
	light.light_energy = energy
	light.visible = energy > 0.0
	mat.emission_enabled = energy > 0.0
	mat.emission = light.light_color
	mat.emission_energy_multiplier = energy


func apply_damage(damage: Dictionary) -> void:
	for mount: Node3D in get_children():
		mount.visible = damage.get(mount.get_meta("damage_id"), {}).get("state", "") != "broken"
