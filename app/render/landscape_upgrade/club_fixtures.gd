extends Node3D
## Work lights and a red pole beacon on the actual, damageable scenery placements.
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const ParkedAircraft := preload("res://scenery/parked_aircraft.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const FieldPolicy := preload("res://render/shadow_field_policy.gd")
const MAX_PARKED_BATCHES := 8
const MAX_SHELTERS := 2
const MAX_FLAGS := 1
## Flagpole beacon waveform: a low-intensity red marker (ICAO low-intensity class, 10-32 cd; a pole under 10 m needs
## no 2,000 cd L-864) flashing at the obstruction-light rate of 30 per minute with a soft LED "incandescent" ramp,
## slower than a filament's 0.1-0.3 s at the owner's request (2026-12-13): it swells, holds, fades, then rests.
## Research: docs/research/scenery-investigations/SC-FIREFLY-RT/README.md#flagpole-beacon.
const BEACON_PERIOD_S := 2.0
const BEACON_RISE_S := 0.35
const BEACON_HOLD_S := 0.25
const BEACON_FALL_S := 0.5
## Phases for tests and captures: full brightness, and dark (between pulses).
const BEACON_PEAK_S := 0.45
const BEACON_DARK_S := 1.5

var _fixtures: Array[Dictionary] = []
var _beacons: Array[Dictionary] = []
var _work_lamp := LampTable.lamp("club_work_light")
var _flag_lamp := LampTable.lamp("flag_beacon")
var _lens := 0.0 # emission of a lit lens, bounded for the current eye
var _work_energy := 0.0
var _flag_energy := 0.0
var _last_pulse := -1.0
var _clock_s := 0.0
var _candidates := {} # mount -> existing GeometryInstance3D nodes
var _candidates_ready := false
var _casters: Array[GeometryInstance3D] = []
var _managed := false
var _grants: Dictionary = {}
var damage_revision := 0
var _supports_shadows := false
var _shadow_active := false
var _shadow_revision := -1
var _quality_allows_shadows := false


func build(scenery: Node3D) -> void:
	name = "ClubFixtures"
	scenery.add_child(self)
	_supports_shadows = DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"] \
		and scenery.get_meta("stats", {}).get("quality", "high") == "high"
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
	_work_lamp.apply_falloff(light)
	light.spot_range = 7.0
	light.distance_fade_enabled = true
	light.distance_fade_shadow = 35.0
	light.distance_fade_begin = 55.0
	light.distance_fade_length = 20.0
	var fixture_id := "%s/work/%d" % [mount.get_meta("damage_id"), int(x)]
	ScenePolicy.bind_fixture(light, fixture_id)
	light.set_meta("scene_light_club_owner", get_instance_id())
	mount.add_child(light, true)
	_fixtures.append({id = fixture_id, light = light, material = face.material_override})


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
	_flag_lamp.apply_falloff(light)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 55.0
	light.distance_fade_shadow = 35.0
	light.distance_fade_length = 20.0
	var fixture_id := "%s/flag" % mount.get_meta("damage_id")
	ScenePolicy.bind_fixture(light, fixture_id)
	light.set_meta("scene_light_club_owner", get_instance_id())
	mount.add_child(light)
	_beacons.append({id = fixture_id, light = light, material = face.material_override})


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


func append_budget_groups(groups: Array) -> void:
	for fixture: Dictionary in _fixtures:
		if fixture.light.get_parent().visible:
			groups.append({id = fixture.id, light = fixture.light, importance = 3, minimum = 3, costs = {"world/spot": 1}})
	for fixture: Dictionary in _beacons:
		if fixture.light.get_parent().visible:
			groups.append({id = fixture.id, light = fixture.light, importance = 2, minimum = 2, costs = {"world/omni": 1}})


func set_direct_grants(managed: bool, grants: Dictionary) -> void:
	_managed = managed
	_grants = grants
	# Revoke outgoing direct and shadow bindings before the owner powers any new ones.
	if managed:
		for fixtures: Array in [_fixtures, _beacons]:
			for fixture: Dictionary in fixtures:
				if not grants.has(fixture.id):
					fixture.light.visible = false
					fixture.light.shadow_enabled = false
	_refresh_shadows(true)


func set_power(factor: float, exposure: float, view_gain: float) -> void:
	_lens = factor * minf(2.0 * view_gain, 1.2 / exposure)
	_work_energy = factor * _work_lamp.energy(exposure, view_gain)
	_flag_energy = factor * _flag_lamp.energy(exposure, view_gain)
	_refresh_shadows()
	for fixture: Dictionary in _fixtures:
		_drive(fixture, _work_energy, _lens)
	_last_pulse = -1.0
	set_clock(_clock_s)


func set_clock(clock_s: float) -> void:
	_clock_s = clock_s
	if _supports_shadows and _shadow_revision != ShadowSettings.revision:
		_refresh_shadows()
	if _beacons.is_empty():
		return
	var pulse := 0.0
	if _lens > 0.0:
		pulse = 0.24 if Policy.reduced_flashes else beacon_pulse(clock_s)
	if pulse == _last_pulse:
		return
	_last_pulse = pulse
	for fixture: Dictionary in _beacons:
		_drive(fixture, _flag_energy * pulse, _lens * 0.45 * pulse)


## The beacon's relative output at a clock time (0 dark, 1 full): smooth rise, hold, smooth fall, rest.
static func beacon_pulse(clock_s: float) -> float:
	var t := fposmod(clock_s, BEACON_PERIOD_S)
	if t < BEACON_RISE_S:
		return smoothstep(0.0, BEACON_RISE_S, t)
	if t < BEACON_RISE_S + BEACON_HOLD_S:
		return 1.0
	return 1.0 - smoothstep(BEACON_RISE_S + BEACON_HOLD_S, BEACON_RISE_S + BEACON_HOLD_S + BEACON_FALL_S, t)


func _drive(fixture: Dictionary, energy: float, lens: float) -> void:
	var light: Light3D = fixture.light
	var mat: StandardMaterial3D = fixture.material
	light.light_energy = energy
	light.visible = energy > 0.0 and (not _managed or _grants.has(fixture.id))
	light.shadow_enabled = _shadow_active and light.visible and (light.get_parent() as Node3D).visible
	mat.emission_enabled = lens > 0.0
	mat.emission = light.light_color
	mat.emission_energy_multiplier = lens


func apply_damage(damage: Dictionary) -> void:
	damage_revision += 1
	for mount: Node3D in get_children():
		mount.visible = damage.get(mount.get_meta("damage_id"), {}).get("state", "") != "broken"
	_refresh_shadows(true)


func _collect_casters(scenery: Node3D) -> void:
	var fleet := scenery.get_node_or_null("ParkedAircraft") as Node3D
	var admitted_batches: Array[GeometryInstance3D] = []
	for mount: Node3D in get_children():
		var eligible: Array[GeometryInstance3D] = []
		var id := str(mount.get_meta("damage_id"))
		var shelter := scenery.get_node_or_null(NodePath("PitShelter_" + id.replace(":", "_"))) as MeshInstance3D
		if shelter != null:
			eligible.append(shelter)
		for flag: Node in scenery.get_meta("flag_cues", []):
			if flag is MeshInstance3D and flag.get_meta("damage_motion_id", "") == id:
				eligible.append(flag)
		if fleet != null and mount.has_node("WorkLight"):
			for node in fleet.get_children():
				var batch := node as MultiMeshInstance3D
				if batch == null or batch.multimesh == null or batch.multimesh.mesh == null: continue
				if batch not in admitted_batches and admitted_batches.size() >= MAX_PARKED_BATCHES: continue
				if _batch_in_range(fleet, batch, mount):
					eligible.append(batch)
					if batch not in admitted_batches:
						admitted_batches.append(batch)
		_candidates[mount] = eligible


## Retain the original GPU batches. Admit a batch when at least one actual
## placement intersects a work lamp's finite range, independent of camera pose.
func _batch_in_range(fleet: Node3D, batch: MultiMeshInstance3D, mount: Node3D) -> bool:
	var placement := fleet.transform * batch.transform
	var mesh_bounds := batch.multimesh.mesh.get_aabb()
	var placements: Array = batch.get_meta("placements", [])
	if placements.size() != batch.multimesh.instance_count: return false
	for parked: Dictionary in placements:
		var bounds := (placement * ParkedAircraft.transform_for(parked)) * mesh_bounds
		for fixture: Dictionary in _fixtures:
			var spot := fixture.light as SpotLight3D
			if spot.get_parent() != mount: continue
			var point := mount.transform * spot.position
			if point.distance_squared_to(point.clamp(bounds.position, bounds.end)) <= spot.spot_range * spot.spot_range:
				return true
	return false


func _mount_granted(mount: Node3D) -> bool:
	for fixtures: Array in [_fixtures, _beacons]:
		for fixture: Dictionary in fixtures:
			if fixture.light.get_parent() == mount and _grants.has(fixture.id):
				return true
	return false


func _refresh_shadows(force := false) -> void:
	if _supports_shadows and _shadow_revision != ShadowSettings.revision:
		var state := ShadowSettings.effective()
		_quality_allows_shadows = state.native and (state.quality in ["high", "ultra"] or (state.quality == "current" and state.high_profile))
		_shadow_revision = ShadowSettings.revision
	var active := _quality_allows_shadows and _lens > 0.0 and (not _managed or ScenePolicy.admits_detail(5))
	if active == _shadow_active and not force: return
	_shadow_active = active
	if active and not _candidates_ready:
		_collect_casters(get_parent() as Node3D)
		_candidates_ready = true
	var requested: Array[GeometryInstance3D] = []
	if active:
		for mount: Node3D in _candidates:
			if mount.visible and (not _managed or _mount_granted(mount)):
				for caster: GeometryInstance3D in _candidates[mount]:
					if is_instance_valid(caster) and caster not in requested: requested.append(caster)
	FieldPolicy.apply_fixture_casters(_casters, requested)
	_casters = requested
	for fixture: Dictionary in _fixtures + _beacons:
		var light := fixture.light as Light3D
		light.shadow_enabled = active and light.visible and (light.get_parent() as Node3D).visible


func _enter_tree() -> void:
	add_to_group("shadow_policy_consumers")
	if not _candidates.is_empty():
		_refresh_shadows(true)


func apply_shadow_policy() -> void:
	_refresh_shadows()


func _exit_tree() -> void:
	FieldPolicy.apply_fixture_casters(_casters, [])
	_casters.clear()
	_shadow_active = false
