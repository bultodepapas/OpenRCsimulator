class_name AirfieldLighting
extends Node3D

## LU-03: scene-local fixture hardware and club windows. Existing FieldLights owns every runway/windsock
## SpotLight3D; this node adds mesh detail, two veranda Omnis, the dusk driver, and two batched runway marker optics.

signal edge_color_changed(color: Color)

const Frames := preload("res://render/frames.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const Exposure := preload("res://render/world/exposure.gd")
const ClubFixtures := preload("res://render/landscape_upgrade/club_fixtures.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const Dusk := preload("res://render/lighting/dusk.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Occupancy := preload("res://render/lighting/scene_light_occupancy.gd")
const Selector := preload("res://render/lighting/scene_light_selector.gd")
const RegionalLighting := preload("res://render/landscape_upgrade/regional_lighting.gd")
const WINDOW_SHADER: Shader = preload("res://render/landscape_upgrade/window_glow.gdshader")
const HEAD_PATH := "res://assets/landscape/night-lighting/lamp-head.glb"
const LAMP_SHADER := preload("res://render/landscape_upgrade/field_lamp.gdshader")
const HEAD_SCALE := 2.4
const RUNWAY_MARKER_SHADER: Shader = preload("res://render/landscape_upgrade/runway_marker.gdshader")
const RUNWAY_GROUND_SPILL_SHADER: Shader = preload("res://render/landscape_upgrade/runway_ground_spill.gdshader")

## Mean per runway flood, scene-linear after current view exposure; art-directed, not a lux claim. At night exposure this cap,
## not the floods' candela, sets how bright the floodlit field reads: 800 washed the whole field (owner review
## 2026-12-13), 400 keeps a lit runway with the field around it falling off.
const RUNWAY_SPOT_DISPLAY_CAP := 400.0
const VERANDA_MAX_PAVILIONS := 2 # FW-92: pavilions that get the two veranda Omnis (build order); the rest keep glow and painted spill only.
const VERANDA_OMNI_RANGE_M := 8.0
const WINDOW_SPILL_SHADER: Shader = RUNWAY_GROUND_SPILL_SHADER # FW-92: existing soft pool shader, reused unchanged; no TIME read.
const WINDOW_SPILL_TINT := Color(1.0, 0.62, 0.34) # window_glow.gdshader warm_tint
const WINDOW_SPILL_RADIANCE := 0.001 # about 100 lx on the slab before a lit window (estimate); at night the display cap binds.
const WINDOW_SPILL_DISPLAY_CAP := 0.15 # scene-linear after exposure (shader scales alpha by 0.35); not a lux claim.
const WINDOW_SPILL_Y_M := 0.015 # above the porch slab top (0.15 m) or the ground, like the runway pools
const PORCH_SLAB_TOP_Y_M := 0.15 # Prefabs._pavilion slab
const PORCH_FRONT_WALL_Z_M := -3.0 # front wall plane; the porch slab reaches z = -6.1
const PORCH_EDGE_Z_M := -6.1
const REAR_WALL_Z_M := 3.0
const SLAB_REAR_EDGE_Z_M := 3.5
const SLAB_SIDE_EDGE_X_M := 5.0
const SPILL_PORCH_PAD_M := 1.0 # porch pool width = window width + pad
const SPILL_PORCH_DEPTH_M := 2.4 # starts at the wall
const SPILL_SCONCE_SIZE_M := 1.6
const SPILL_OUTSIDE_WIDTH_SCALE := 1.6 # ground pool width = window width * scale
const SPILL_OUTSIDE_DEPTH_M := 2.0 # centred 1.0 m beyond the slab edge
const RUNWAY_MARKER_DISPLAY_CAP := 1.0 # bounded screen contribution after exposure; art-directed, not a photometric claim.
const RUNWAY_MARKER_CORE_MIN_PX := 3.8 # practical optical core estimate, measured in the active viewport.
const RUNWAY_MARKER_HALO_MIN_PX := 12.0 # subdued glow diameter estimate; no bloom/post-process dependency.
const RUNWAY_MARKER_READABILITY_GAIN_FLOOR := 0.0025 # art-directed floor for a 50 mm light source at the far field.
const RUNWAY_MARKER_FADE_START_M := 300.0 # estimated useful field distance; no photometric claim.
const RUNWAY_MARKER_FADE_END_M := 600.0 # fade the readability aid outside the field.
const RUNWAY_GROUND_SPILL_DIAMETER_M := 0.65 # small dry-turf scatter patch; no reflective streak.
const RUNWAY_GROUND_SPILL_DISPLAY_CAP := 0.05 # bounded display contribution; no lux claim.
const RUNWAY_GROUND_SPILL_RADIANCE := 0.02
const MARKER_RANGE_M := 1.25
const MARKER_FULL_M := 1.0
const RUNWAY_EDGE_ROW := "runway_edge_stakes"
const RUNWAY_THRESHOLD_ROW := "threshold_stakes"
const FLOOD_HOUSING := Color("#41484a")
const FLOOD_SHADE := Color("#303638")
const METAL_DARK := Color("#373c3b")
const STAKE_BODY := Color("#666a62")
const WINDOW_WOOD := Color("#514133")
const WINDOW_DARK := Color("#282522")

const WINDOW_SPECS: Array[Dictionary] = [
	# Prefabs._window receives the bottom-left elevation; these are the actual glass-centre heights.
	{"center": Vector3(-2.8, 1.575, -3.02), "size": Vector2(1.5, 1.05), "yaw": PI},
	{"center": Vector3(2.8, 1.575, -3.02), "size": Vector2(1.5, 1.05), "yaw": PI},
	{"center": Vector3(-2.2, 1.65, 3.02), "size": Vector2(1.0, 0.7), "yaw": 0.0},
	{"center": Vector3(2.2, 1.65, 3.02), "size": Vector2(1.0, 0.7), "yaw": 0.0},
	{"center": Vector3(-4.52, 1.55, 0.0), "size": Vector2(1.2, 0.9), "yaw": -PI / 2.0},
	{"center": Vector3(4.52, 1.55, 0.0), "size": Vector2(1.2, 0.9), "yaw": PI / 2.0},
]

var _profile := "club"
var _activation := "auto"
var _last_snapshot := {}
var _head_directions := {}
var _environment: Environment
var _field_lights_node: Node3D
var _spot_bindings: Array[Dictionary] = []
var _sprite_bindings: Array[Dictionary] = []
var _omnis: Array[OmniLight3D] = []
var _spill_materials: Array[ShaderMaterial] = []
var _spill_nodes: Array[MultiMeshInstance3D] = []
var _veranda_pavilions := 0
var _pilot_lamp: OmniLight3D
var _window_materials: Array[ShaderMaterial] = []
var _ground_spill_material: ShaderMaterial
var _ground_spill_node: MultiMeshInstance3D
var _club_edge_color := Color.WHITE
var _marker_centres := PackedVector3Array()
var _marker_edge_indices := PackedInt32Array() # -1 for a bidirectional threshold marker
var _marker_energies := PackedFloat32Array()
var _marker_edge: OmniLight3D
var _marker_inward: SpotLight3D
var _marker_outward: SpotLight3D
var _selected_marker := -1
var _occupancy: Occupancy
var _peer_revision := -1
var _last_view_check := -1
var _view_signature := 0
var _budget_revision := -1
var _budget_initialized := false
var _capture_budget_details := OS.get_cmdline_user_args().has("--capture")
var _budget_marker_index := -1
var _budget_damage := -1
var _budget_powered := false
var _budget_club_powered := false
var manages_direct_lights := false
var _grants: Dictionary = {}
var _meter_source: Dictionary = {}
var _meter_floods: Array[Array] = []
var _target_cell := Vector3i.ZERO
var _rank_cell := Vector3i.ZERO
var _marker_has_direct := false
## LU-RT (runway_lamps.gd): real stake lamps light the turf themselves, so the painted edge pools and the single
## borrowed marker light step aside while they are active.
var _real_stake_lamps := false
var _marker_fade := 0.0
var _marker_energy := -1.0
var _stake_lamp := LampTable.lamp("runway_stake")
var _windsock_lamp := LampTable.lamp("windsock_flood")
var _veranda_lamp := LampTable.lamp("veranda_lamp")
var _pilot_station_lamp := LampTable.lamp("pilot_lamp")
var _last_night_factor := -1.0 # runway: stakes, floods, windsock, distant homes
var _last_club_factor := -1.0 # clubhouse, shelters, pilot lantern (LGT-58: they come on earlier, and in a dark storm)
var _last_exposure := -1.0
var _sdr_local_gain := 1.0
var _club_fixtures: ClubFixtures
var _regional: Node3D
var _poll_valid := false
var _polled_material: ShaderMaterial
var _polled_direction: Variant = null
var _polled_disc: Variant = null
var _polled_card := {}
var _polled_exposure := -1.0


## field_lights is FieldLights.load_from().lights; validated_scenery is the loader's normalized scenery result.
## Stake optics stay batched. Local light is allocated on approach to a powered marker.
static func build(field: Dictionary, field_lights: Dictionary = {}, validated_scenery: Dictionary = {}, regional := false) -> Node3D:
	Exposure.register() # the warm window shader shares the existing, live display-exposure global.
	var fixture_data := field_lights
	if not (fixture_data.get("fixtures", null) is Array):
		var loaded := FieldLights.load_from()
		fixture_data = loaded.lights if loaded.ok else {}
	# Load the script resource itself so fresh `--script` runs do not depend on the editor's global class cache.
	var helper_script: GDScript = load("res://render/landscape_upgrade/airfield_lighting.gd")
	var node: Variant = helper_script.new()
	node.name = "AirfieldLighting"
	node._meter_source = fixture_data
	node._build_fixture_hardware(fixture_data)
	node._build_clubhouse(validated_scenery)
	if regional:
		node._regional = RegionalLighting.build(validated_scenery)
		node.add_child(node._regional)
	node.set_meta("field_id", str(field.get("id", "")))
	node.set_meta("night_factor", 0.0)
	# A direct snapshot may be supplied by a caller; a fixture configuration has no sun fields and starts in daylight.
	node.apply_lighting(field_lights)
	return node as Node3D


func bind_club_fixtures(scenery: Node3D) -> ClubFixtures:
	if scenery == null or not scenery.has_meta("source_definition"):
		return null
	if is_instance_valid(_club_fixtures):
		return _club_fixtures
	_club_fixtures = ClubFixtures.new()
	_club_fixtures.build(scenery)
	_budget_revision = -1
	_budget_initialized = false
	_last_night_factor = -1.0
	apply_lighting(_last_snapshot)
	return _club_fixtures


## Binds to the actual world sky and the existing FieldLights root. The sky's own uniforms are the shared
## day/night source for still and flowing time.
func bind_environment(environment: Environment, field_lights_node: Node3D = null,
		sdr_local_gain: float = 1.0) -> void:
	_poll_valid = false
	_polled_material = null
	_environment = environment
	# For views with a fixed daytime exposure (rendering checks): every world of the game adapts, and uses 1.
	_sdr_local_gain = clampf(sdr_local_gain, 0.0, 1000.0)
	set_meta("sdr_local_gain", _sdr_local_gain)
	_last_night_factor = -1.0
	_last_exposure = -1.0
	if field_lights_node != null:
		_bind_field_lights(field_lights_node)
	set_process(_environment != null)
	_update_from_environment()


## Promote the closest stake around the vehicle. The physical beam fades out before a
## slot changes sides along the 4 m threshold spacing. One edge omni or two threshold spots.
func update_marker_target(target: Variant) -> void:
	if _real_stake_lamps:
		return
	var nearest := -1
	var best_squared := MARKER_RANGE_M * MARKER_RANGE_M
	if _last_night_factor > 0.0 and target is Vector3 and (target as Vector3).is_finite():
		var local: Vector3 = to_local(target) if is_inside_tree() else target as Vector3
		if ScenePolicy.level > 0:
			_target_cell = Vector3i((local / 4.0).floor())
		for i in _marker_centres.size():
			var d := _marker_centres[i].distance_squared_to(local)
			if d < best_squared:
				best_squared = d
				nearest = i
	if _refresh_budget(nearest, _last_night_factor > 0.0, _last_club_factor > 0.0):
		# Retire the previous marker before applying the newly admitted field subset.
		_apply_marker(nearest, 0.0)
		_last_night_factor = -1.0
		apply_lighting(_last_snapshot)
	if nearest < 0 and _selected_marker < 0: return
	_apply_marker(nearest, 1.0 - smoothstep(MARKER_FULL_M, MARKER_RANGE_M, sqrt(best_squared)))


func _marker_id(index: int) -> String:
	if index < 0: return ""
	return "marker/edge" if _marker_edge_indices[index] >= 0 else "marker/threshold"


func owns_direct_light(light: Light3D) -> bool:
	return is_ancestor_of(light) or (is_instance_valid(_field_lights_node) and _field_lights_node.is_ancestor_of(light)) \
		or (is_instance_valid(_club_fixtures) and light.get_meta("scene_light_club_owner", 0) == _club_fixtures.get_instance_id())


func _enter_tree() -> void:
	add_to_group("scene_light_consumers")
	if ScenePolicy.level > 0:
		refresh_scene_lights.call_deferred()


func refresh_scene_lights() -> void:
	apply_lighting(_last_snapshot)


func _exit_tree() -> void:
	if _occupancy != null:
		_occupancy.detach()
		_occupancy = null
	_budget_revision = -1


## `powered`: the runway's lamps have power; `club_powered`: those of the buildings.
func _refresh_budget(index: int, powered: bool, club_powered: bool) -> bool:
	var requested := ScenePolicy.level > 0
	if requested and _occupancy == null and is_inside_tree():
		_occupancy = Occupancy.new()
		_occupancy.attach(self)
	elif not requested and _occupancy != null:
		_occupancy.detach()
		_occupancy = null
	var view_changed := false
	var frame := Engine.get_process_frames()
	var any_powered := powered or club_powered
	if _occupancy != null and any_powered and ScenePolicy.level >= 2 and (_last_view_check < 0 or frame - _last_view_check >= 12):
		_last_view_check = frame
		var facts := []
		for camera in _occupancy.active_views():
			facts.append([camera.get_instance_id(), camera.get_camera_transform(), camera.get_camera_projection(), camera.get_viewport().get_visible_rect()])
		var signature := hash(facts)
		view_changed = signature != _view_signature
		_view_signature = signature
	if _occupancy != null and _occupancy.exact_pairing and DisplayServer.get_name() == "headless":
		_occupancy.poll_receiver_changes()
	var peers := _occupancy.revision if _occupancy != null else -1
	var marker := _marker_id(index)
	var damage := _club_fixtures.damage_revision if is_instance_valid(_club_fixtures) else -1
	if not view_changed and _budget_revision == ScenePolicy.revision and (not requested or (
			_peer_revision == peers and _budget_marker_index == index and _budget_damage == damage
			and _budget_powered == powered and _budget_club_powered == club_powered and _rank_cell == _target_cell)):
		return false
	var was_managed := manages_direct_lights
	_budget_revision = ScenePolicy.revision
	_budget_damage = damage
	_peer_revision = peers
	_budget_marker_index = index
	_budget_powered = powered
	_budget_club_powered = club_powered
	_rank_cell = _target_cell
	var next_grants := {}
	manages_direct_lights = false
	if requested and _occupancy != null:
		var groups: Array = []
		var point := (Vector3(_rank_cell) + Vector3.ONE * 0.5) * 4.0
		var datum := 0.0
		if is_inside_tree():
			point = to_global(point)
			datum = global_position.y
		var views: Array[Camera3D] = []
		if any_powered: views = _occupancy.active_views()
		for binding: Dictionary in _spot_bindings:
			groups.append({id = binding.id, importance = 2, minimum = 2, light = binding.node, costs = {"world/spot": 1}})
		var marker_bounds := AABB()
		if index >= 0:
			var center := to_global(_marker_centres[index]) if is_inside_tree() else _marker_centres[index]
			# Includes both rotated threshold AABBs before either native face exists.
			var extent := MARKER_RANGE_M * sqrt(3.0) if marker == "marker/threshold" else MARKER_RANGE_M
			marker_bounds = AABB(center, Vector3.ZERO).grow(extent + 0.001)
		if marker == "marker/threshold":
			groups.append({id = marker, bounds = marker_bounds, importance = 1, minimum = 2, reservation = 3, costs = {"world/spot": 2}})
		elif marker == "marker/edge":
			groups.append({id = marker, bounds = marker_bounds, importance = 2, minimum = 2, target = true, costs = {"world/omni": 1}})
		var runway_groups := groups.size()
		if is_instance_valid(_pilot_lamp):
			groups.append({id = "pilot", light = _pilot_lamp, importance = 2, minimum = 2, costs = {"world/omni": 1}})
		for i in _omnis.size():
			groups.append({id = "veranda/%d" % i, light = _omnis[i], importance = 3, minimum = 3, costs = {"world/omni": 1}})
		if is_instance_valid(_club_fixtures):
			_club_fixtures.append_budget_groups(groups)
		for i in groups.size():
			var group: Dictionary = groups[i]
			group.enabled = powered if i < runway_groups else club_powered
			group.incumbent = _grants.has(group.id)
			# Keep every group for validation, receiver charges and denial receipts.
			# Only eligible fixtures need a camera coverage estimate.
			if group.enabled and group.has("light") and group.get("minimum") is int and group.minimum <= ScenePolicy.level:
				_occupancy.rank_light(group, point, datum, views)
		var envelope := ScenePolicy.field_limits(_occupancy.counts)
		if envelope.paired > 0:
			_occupancy.charge_receivers(groups, envelope)
		# Each shared-world view is conservatively charged every admitted native source.
		# A second view never allocates another world slot.
		for camera in views:
			var view_key := "view/" + str(camera.get_viewport().get_path()).sha256_text().left(16)
			for kind: String in ["spot", "omni"]:
				var scope := view_key + "/" + kind
				var native_scope := "world/" + kind
				envelope.limits[scope] = envelope.limits[native_scope]
				envelope.fixed[scope] = envelope.fixed[native_scope]
				for group: Dictionary in groups:
					if group.costs.has(native_scope): group.costs[scope] = group.costs[native_scope]
		var result := Selector.select(groups, ScenePolicy.level, envelope.limits, envelope.fixed, _capture_budget_details)
		manages_direct_lights = result.ok
		result["field_route"] = "managed" if manages_direct_lights else "legacy"
		result["limits"] = envelope.limits
		result["fixed"] = envelope.fixed
		result["external_spot_omni"] = _occupancy.counts
		if manages_direct_lights:
			next_grants = result.grants
		set_meta("scene_light_budget", result)
	elif requested:
		set_meta("scene_light_budget", {"ok": false, "field_route": "legacy", "reason": "awaiting_world",
			"limits": {}, "fixed": {}, "grants": {}, "denied": {}, "used": {}})
	elif has_meta("scene_light_budget"):
		remove_meta("scene_light_budget")
	if _budget_initialized and was_managed == manages_direct_lights and _grants == next_grants:
		return false
	_budget_initialized = true
	_grants = next_grants
	if is_instance_valid(_club_fixtures):
		_club_fixtures.set_direct_grants(manages_direct_lights, _grants)
	if manages_direct_lights:
		for binding: Dictionary in _spot_bindings:
			if not _grants.has(binding.id):
				binding.node.visible = false
		for i in _omnis.size():
			if not _grants.has("veranda/%d" % i):
				_omnis[i].visible = false
		if is_instance_valid(_pilot_lamp) and not _grants.has("pilot"):
			_pilot_lamp.visible = false
		if is_instance_valid(_marker_edge) and not _grants.has("marker/edge"):
			_marker_edge.visible = false
		if is_instance_valid(_marker_inward) and not _grants.has("marker/threshold"):
			_marker_inward.visible = false
			_marker_outward.visible = false
		var active: Array = []
		for fx: Dictionary in _meter_source.get("fixtures", []):
			if fx.type == "flood" and _grants.has("flood/" + str(fx.id)):
				active.append(fx)
		_meter_floods = FieldLights.meter({"fixtures": active, "conversion": _meter_source.get("conversion", 1.0)})
	else:
		_meter_floods = FieldLights.meter(_meter_source)
	return true


## Light of the admitted floods at a render-space point (scene units), for the exposure meter.
func metered_light(point: Vector3, normal := Vector3.ZERO) -> float:
	return FieldLights.metered(_meter_floods, point, normal)


## LU-RT: true while runway_lamps.gd gives every stake its own light (painted pools and borrowed light retire).
func set_real_stake_lamps(active: bool) -> void:
	if active == _real_stake_lamps:
		return
	_real_stake_lamps = active
	if active and _selected_marker >= 0:
		_apply_marker(-1, 0.0)
	if is_instance_valid(_ground_spill_node):
		_ground_spill_node.visible = float(get_meta("night_factor", 0.0)) > 0.0 and not active


func _apply_marker(index: int, fade: float) -> void:
	var energy := 0.0
	if index >= 0:
		energy = _stake_lamp.limited(_marker_energies[index] * _sdr_local_gain, _last_exposure) * _last_night_factor * fade
	var admitted := index >= 0 and (not manages_direct_lights or _grants.has(_marker_id(index)))
	var changed := index != _selected_marker or admitted != _marker_has_direct
	_marker_has_direct = admitted
	if changed or fade != _marker_fade:
		if _ground_spill_material != null:
			_ground_spill_material.set_shader_parameter("direct_index", _marker_edge_indices[index] if admitted else -1)
			_ground_spill_material.set_shader_parameter("direct_mix", fade if admitted and _marker_edge_indices[index] >= 0 else 0.0)
	_marker_fade = fade
	_selected_marker = index
	if not changed and energy == _marker_energy: return
	_marker_energy = energy
	var edge := admitted and _marker_edge_indices[index] >= 0
	if edge and _marker_edge == null:
		_marker_edge = OmniLight3D.new()
		_marker_edge.name = "NearEdgeMarker"
		_marker_edge.omni_range = MARKER_RANGE_M
		_stake_lamp.apply_falloff(_marker_edge)
		add_child(_marker_edge, false, Node.INTERNAL_MODE_BACK)
	if _marker_edge != null:
		_marker_edge.visible = edge and energy > 0.0
		if edge:
			if changed:
				ScenePolicy.bind_fixture(_marker_edge, "marker/%d/edge" % index)
			_marker_edge.position = _marker_centres[index]
			_marker_edge.light_color = edge_color()
			_marker_edge.light_energy = energy
	var threshold := admitted and not edge
	if threshold and _marker_inward == null:
		_marker_inward = _threshold_face("NearThresholdInside", Color("#ff453c"))
		_marker_outward = _threshold_face("NearThresholdOutside", Color("#22e66d"))
	if _marker_inward != null:
		_marker_inward.visible = threshold and energy > 0.0
		_marker_outward.visible = _marker_inward.visible
		if threshold:
			var outward := Vector3.RIGHT if _marker_centres[index].x >= 0.0 else Vector3.LEFT
			for spot: SpotLight3D in [_marker_inward, _marker_outward]:
				if changed:
					ScenePolicy.bind_fixture(spot, "marker/%d/%s" % [index, spot.name])
				spot.position = _marker_centres[index]
				spot.basis = Basis.looking_at(outward if spot == _marker_outward else -outward)
				spot.light_energy = energy


func _threshold_face(label: String, tint: Color) -> SpotLight3D:
	var spot := SpotLight3D.new()
	spot.name = label
	spot.spot_range = MARKER_RANGE_M
	spot.spot_angle = 83.0
	_stake_lamp.apply_falloff(spot)
	spot.light_color = tint
	add_child(spot, false, Node.INTERNAL_MODE_BACK)
	return spot


## Applies a snapshot with sun_elevation_deg, or with sun_dir/disc_dir and optional sun_disc.
## In Auto each lamp follows the light outside (render/lighting/dusk.gd); geometry stays visible throughout daylight.
func apply_lighting(snapshot: Dictionary) -> void:
	# Explicit snapshots/profile changes must be superseded by the next sky poll.
	_poll_valid = false
	_last_snapshot = snapshot.duplicate()
	var elevation := _sun_elevation(snapshot)
	var factor := Dusk.share("field", elevation)
	# Regional homes/obstruction lights are independent of the club's light switch.
	if is_instance_valid(_regional):
		_regional.apply_night(factor)
	var club_factor := Dusk.share("building", elevation)
	if _profile == "off" or _activation != "auto":
		factor = 1.0 if _profile != "off" and _activation == "on" else 0.0
		club_factor = factor
	var exposure := _current_exposure()
	if _refresh_budget(_selected_marker, factor > 0.0, club_factor > 0.0):
		_last_night_factor = -1.0
	# In full daylight, exposure and sun direction do not change any fixture output.
	# Keep the snapshot current for later manual/profile changes, then avoid replaying the zero state.
	if factor == 0.0 and _last_night_factor == 0.0 and club_factor == 0.0 and _last_club_factor == 0.0:
		_last_exposure = exposure
		return
	if is_equal_approx(factor, _last_night_factor) and is_equal_approx(club_factor, _last_club_factor) \
			and is_equal_approx(exposure, _last_exposure):
		return
	_last_night_factor = factor
	_last_club_factor = club_factor
	_last_exposure = exposure
	set_meta("night_factor", factor)
	if _selected_marker >= 0:
		_apply_marker(_selected_marker if factor > 0.0 else -1, _marker_fade if factor > 0.0 else 0.0)
	if is_instance_valid(_club_fixtures):
		_club_fixtures.set_power(club_factor, exposure, _sdr_local_gain)
	# Zero-energy lights still select local-light shader variants on
	# Compatibility as they enter and leave the camera frustum. Keep the
	# fixture meshes visible and remove only unpowered light sources.
	for binding: Dictionary in _spot_bindings:
		var spot: SpotLight3D = binding.node
		if is_instance_valid(spot):
			spot.visible = factor > 0.0 and (not manages_direct_lights or _grants.has(binding.id))
			var wanted := float(binding.energy) * _sdr_local_gain
			if spot.visible:
				spot.light_energy = factor * (_windsock_lamp.limited(wanted, exposure) if binding.windsock
					else minf(wanted, float(binding.display_cap) / exposure))
			else:
				spot.light_energy = 0.0
	for binding: Dictionary in _sprite_bindings:
		var material: ShaderMaterial = binding.material
		if is_instance_valid(material):
			if not str(binding.marker_row).is_empty():
				# These two rows contain only additive glows. Drawing black
				# quads can still compile a new shader on the first daytime turn.
				if is_instance_valid(binding.node):
					binding.node.visible = factor > 0.0
				# Marker optics apply inverse-square size gain, dusk-aware display cap, and range fade in the shader.
				# Keep authored radiance intact until after sizing; pre-capping here attenuates twice.
				material.set_shader_parameter("radiance", float(binding.radiance) * _sdr_local_gain * factor)
				material.set_shader_parameter("night_factor", factor)
			else:
				material.set_shader_parameter("radiance", minf(float(binding.radiance) * _sdr_local_gain,
					float(binding.display_cap) / exposure) * (club_factor if binding.pilot else factor))
	for i in _omnis.size():
		var omni := _omnis[i]
		if is_instance_valid(omni):
			omni.visible = club_factor > 0.0 and (not manages_direct_lights or _grants.has("veranda/%d" % i))
			omni.light_energy = _veranda_lamp.energy(exposure, _sdr_local_gain) * club_factor if omni.visible else 0.0
	if is_instance_valid(_pilot_lamp):
		_pilot_lamp.light_energy = _pilot_station_lamp.energy(exposure, _sdr_local_gain) * club_factor
		_pilot_lamp.visible = (not manages_direct_lights or _grants.has("pilot")) and club_factor > 0.0
	for material: ShaderMaterial in _window_materials:
		if is_instance_valid(material):
			material.set_shader_parameter("night_glow", club_factor)
	if is_instance_valid(_ground_spill_material):
		_ground_spill_material.set_shader_parameter("night_factor", factor)
	if is_instance_valid(_ground_spill_node):
		_ground_spill_node.visible = factor > 0.0 and not _real_stake_lamps
	for material: ShaderMaterial in _spill_materials:
		if is_instance_valid(material):
			material.set_shader_parameter("night_factor", club_factor)
	for node: MultiMeshInstance3D in _spill_nodes:
		if is_instance_valid(node):
			node.visible = club_factor > 0.0


func edge_color() -> Color:
	return Color("#fff5e6") if _profile == "airfield" else _club_edge_color


## FW-71: profile changes only presentation; fixtures and physical proxies stay installed.
func set_profile(profile: String) -> bool:
	if not profile in ["club", "airfield", "off"]:
		return false
	var previous_color := edge_color()
	_profile = profile
	if previous_color != edge_color():
		edge_color_changed.emit(edge_color())
	_marker_energy = -1.0
	set_meta("field_lighting", profile)
	for binding: Dictionary in _spot_bindings:
		var spot: SpotLight3D = binding.node
		if is_instance_valid(spot):
			spot.light_color = FieldLights.kelvin_color(5000.0) if profile == "airfield" else binding.color
	for binding: Dictionary in _sprite_bindings:
		if not binding.head.is_empty():
			binding.material.set_shader_parameter("light_color", FieldLights.kelvin_color(5000.0) if profile == "airfield" else binding.head.color)
		elif not str(binding.marker_row).is_empty():
			var material: ShaderMaterial = binding.material
			material.set_shader_parameter("edge_color", edge_color())
			material.set_shader_parameter("halo_min_px", 10.0 if profile == "airfield" else RUNWAY_MARKER_HALO_MIN_PX)
	if is_instance_valid(_ground_spill_material):
		_ground_spill_material.set_shader_parameter("tint", edge_color())
	_last_night_factor = -1.0
	_last_exposure = -1.0
	apply_lighting(_last_snapshot)
	return true


## Manual override affects the visual lamp output only. Hardware and collision proxies stay installed.
func set_activation(activation: String) -> bool:
	if not activation in ["auto", "on", "off"]:
		return false
	_activation = activation
	set_meta("field_activation", activation)
	_last_night_factor = -1.0
	_last_exposure = -1.0
	apply_lighting(_last_snapshot)
	return true


func _process(_delta: float) -> void:
	_update_from_environment()


func _current_exposure() -> float:
	return maxf(float(_environment.tonemap_exposure) if _environment != null else Exposure.last, 0.001)


func _update_from_environment() -> void:
	if _environment == null or _environment.sky == null:
		return
	var material := _environment.sky.sky_material as ShaderMaterial
	if material == null:
		return
	# The visible sun disc can fade out near the horizon. Keep the geometric/apparent solar direction as the
	# transition source so `sun_disc == 0` does not switch the lamps on as a binary jump at sunset.
	var direction_value: Variant = material.get_shader_parameter("disc_dir")
	if not direction_value is Vector3:
		direction_value = material.get_shader_parameter("sun_dir")
	var sun_disc: Variant = null if direction_value is Vector3 else material.get_shader_parameter("sun_disc")
	var exposure := _current_exposure()
	var damage_changed := _occupancy != null and is_instance_valid(_club_fixtures) and _budget_damage != _club_fixtures.damage_revision
	if not damage_changed and (_occupancy == null or not _occupancy.exact_pairing) and (_occupancy == null or _occupancy.revision == _peer_revision) and _budget_revision == ScenePolicy.revision and _poll_valid and material == _polled_material and direction_value == _polled_direction \
			and sun_disc == _polled_disc and exposure == _polled_exposure and is_same(_polled_card, Dusk.card()):
		return
	if direction_value is Vector3:
		var direction: Vector3 = (direction_value as Vector3).normalized()
		apply_lighting({"sun_elevation_deg": rad_to_deg(asin(clampf(direction.y, -1.0, 1.0)))})
	elif (sun_disc is float or sun_disc is int) and float(sun_disc) <= 0.0:
		apply_lighting({"sun_disc": 0.0})
	_poll_valid = true
	_polled_material = material
	_polled_direction = direction_value
	_polled_disc = sun_disc
	_polled_exposure = exposure
	_polled_card = Dusk.card()


func _bind_field_lights(field_lights_node: Node3D) -> void:
	if _occupancy != null:
		_occupancy.detach()
		_occupancy = null
	_field_lights_node = field_lights_node
	# Light hardware must remain visible in daylight; energy/radiance, not scene visibility, carries the dusk transition.
	_field_lights_node.visible = true
	_budget_revision = -1
	_budget_initialized = false
	_spot_bindings.clear()
	_sprite_bindings.clear()
	_pilot_lamp = null
	for candidate: Node in field_lights_node.find_children("*", "", true, false):
		if candidate is OmniLight3D and candidate.name == FieldLights.PILOT_LAMP_NODE:
			_pilot_lamp = candidate as OmniLight3D
		elif candidate is SpotLight3D:
			var spot := candidate as SpotLight3D
			if not spot.has_meta("lu03_base_energy"):
				spot.set_meta("lu03_base_energy", spot.light_energy)
			_spot_bindings.append({"id": "flood/" + str(spot.name), "node": spot, "energy": float(spot.get_meta("lu03_base_energy")),
				"display_cap": _spot_display_cap(spot), "windsock": str(spot.get_meta("role", "")) == "windsock_flood", "color": spot.get_meta("fw_base_color", spot.light_color)})
			spot.set_meta("fw_base_color", _spot_bindings.back().color)
		elif candidate is GeometryInstance3D:
			var mesh: Mesh = null
			if candidate is MeshInstance3D:
				mesh = (candidate as MeshInstance3D).mesh
			elif candidate is MultiMeshInstance3D:
				var multimesh := (candidate as MultiMeshInstance3D).multimesh
				if multimesh != null:
					mesh = multimesh.mesh
			if mesh == null:
				continue
			for surface in mesh.get_surface_count():
				var material := mesh.surface_get_material(surface) as ShaderMaterial
				if material == null or material.get_shader_parameter("radiance") == null:
					continue
				if _head_directions.has(str(candidate.name)) and material.shader != LAMP_SHADER:
					candidate.position = _head_directions[str(candidate.name)].position
					material = material.duplicate() as ShaderMaterial
					material.shader = LAMP_SHADER
					material.set_shader_parameter("source_direction", _head_directions[str(candidate.name)].forward)
					material.set_shader_parameter("face_size", _head_directions[str(candidate.name)].face)
					material.set_shader_parameter("size_m", 0.26)
					mesh.surface_set_material(surface, material)
				var marker_row := _runway_marker_row(candidate.name)
				if not marker_row.is_empty():
					material = _runway_marker_material(material, marker_row)
					mesh.surface_set_material(surface, material)
				if not material.has_meta("lu03_base_radiance"):
					material.set_meta("lu03_base_radiance", float(material.get_shader_parameter("radiance")))
				_sprite_bindings.append({"material": material, "node": candidate,
					"radiance": float(material.get_meta("lu03_base_radiance")),
					"display_cap": maxf(float(material.get_shader_parameter("display_cap")), 0.0),
					"marker_row": marker_row, "pilot": str(candidate.get_meta("role", "")) == "pilot_station", "head": _head_directions.get(str(candidate.name), {})})
	# Share the exposure limit proportionally. Equal caps erase the throw compensation at night.
	var runway_energy := 0.0
	var runway_count := 0
	for binding: Dictionary in _spot_bindings:
		if binding.node.get_meta("role", "") == "runway_flood":
			runway_energy += float(binding.energy)
			runway_count += 1
	if runway_energy > 0.0:
		for binding: Dictionary in _spot_bindings:
			if binding.node.get_meta("role", "") == "runway_flood":
				binding.display_cap = RUNWAY_SPOT_DISPLAY_CAP * runway_count * float(binding.energy) / runway_energy
	_last_night_factor = -1.0
	_last_exposure = -1.0
	set_meta("bound_sprite_materials", _sprite_bindings.size())
	set_profile(_profile)


static func _runway_marker_row(node_name: String) -> String:
	if node_name == RUNWAY_EDGE_ROW or node_name == RUNWAY_THRESHOLD_ROW:
		return node_name
	return ""


static func _runway_marker_material(source: ShaderMaterial, row_name: String) -> ShaderMaterial:
	var material := source
	# Keep one material per existing row. Rebinding recognizes this shader and does not clone or duplicate it.
	if material.shader != RUNWAY_MARKER_SHADER:
		material = source.duplicate() as ShaderMaterial
		material.shader = RUNWAY_MARKER_SHADER
		material.set_shader_parameter("threshold_green", Color("#22e66d"))
		material.set_shader_parameter("threshold_red", Color("#ff453c"))
		material.set_shader_parameter("core_min_px", RUNWAY_MARKER_CORE_MIN_PX)
		material.set_shader_parameter("halo_min_px", RUNWAY_MARKER_HALO_MIN_PX)
		material.set_shader_parameter("readability_gain_floor", RUNWAY_MARKER_READABILITY_GAIN_FLOOR)
		material.set_shader_parameter("distance_fade_start_m", RUNWAY_MARKER_FADE_START_M)
		material.set_shader_parameter("distance_fade_end_m", RUNWAY_MARKER_FADE_END_M)
		material.set_shader_parameter("display_cap", RUNWAY_MARKER_DISPLAY_CAP)
	material.set_shader_parameter("threshold_mode", row_name == RUNWAY_THRESHOLD_ROW)
	return material


static func _spot_display_cap(spot: SpotLight3D) -> float:
	if not str(spot.get_meta("installation_id", "")).is_empty() and str(spot.get_meta("role", "")) in ["runway_flood", "club_flood"]:
		return RUNWAY_SPOT_DISPLAY_CAP
	return 24.0


func _build_fixture_hardware(lights: Dictionary) -> void:
	var fixtures: Array = lights.get("fixtures", [])
	if fixtures.is_empty():
		set_meta("fixture_hardware", {"flood_housings": 0, "marker_posts": 0})
		return
	_build_marker_ground_spill(fixtures)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The existing shaft supports the downloaded, independently aimed heads on one narrow crossarm.
	for installation: Dictionary in lights.get("installations", []):
		if str(installation.get("type", "")) == "mast":
			var mount := _render(float(installation.north), float(installation.east), float(installation.height) - 0.12)
			_add_box(surface, Transform3D(Basis.IDENTITY, mount), Vector3(2.3, 0.10, 0.12), METAL_DARK)
			# Short outriggers support the forward-set heads from above, clear of the lenses.
			for fixture: Dictionary in fixtures:
				if fixture.get("installation_id") != installation.id or fixture.get("role") != "runway_flood":
					continue
				var pivot := _render(fixture.north, fixture.east, fixture.height)
				var offset := pivot.z - mount.z
				var bracket := Vector3(pivot.x, mount.y, mount.z + offset * 0.5)
				_add_box(surface, Transform3D(Basis.IDENTITY, bracket), Vector3(0.045, 0.045, absf(offset) + 0.045), METAL_DARK)
	# Instances retain their meshes, but the loader holds the PackedScene weakly.
	# Pin one scene for this fixture pass so each head need only instantiate it.
	var housing: PackedScene
	var floods := 0
	var posts := 0
	for fx: Variant in fixtures:
		if not (fx is Dictionary):
			continue
		if str(fx.get("type", "")) == "flood":
			if housing == null and not str(fx.get("installation_id", "")).is_empty():
				housing = load(HEAD_PATH) as PackedScene
			if not _add_imported_flood(fx, housing):
				_add_flood_hardware(surface, fx)
			floods += 1
		elif str(fx.get("type", "")) == "stake_row":
			posts += _add_marker_row(surface, fx, float(lights.get("conversion", 100000.0)))
	if floods + posts == 0:
		return
	var mesh := surface.commit()
	if mesh.get_surface_count() == 0:
		return
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.84
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = "RunwayFixtureHardware"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	set_meta("fixture_hardware", {"flood_housings": floods, "marker_posts": posts})


## All low edge pools use one MultiMesh draw and no additional Light3D or shadow pass.
func _build_marker_ground_spill(fixtures: Array) -> void:
	for fx: Dictionary in fixtures:
		if str(fx.get("id", "")) != RUNWAY_EDGE_ROW or not (fx.get("points", null) is Array):
			continue
		var points: Array = fx.points
		if points.is_empty():
			return
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		_ground_spill_material = ShaderMaterial.new()
		_ground_spill_material.shader = RUNWAY_GROUND_SPILL_SHADER
		_ground_spill_material.set_shader_parameter("radiance", RUNWAY_GROUND_SPILL_RADIANCE)
		_ground_spill_material.set_shader_parameter("display_cap", RUNWAY_GROUND_SPILL_DISPLAY_CAP)
		_ground_spill_material.set_shader_parameter("night_factor", 0.0)
		quad.material = _ground_spill_material
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = quad
		batch.instance_count = points.size()
		var basis := Basis(Vector3.RIGHT, -PI / 2.0).scaled(Vector3(
			RUNWAY_GROUND_SPILL_DIAMETER_M, RUNWAY_GROUND_SPILL_DIAMETER_M, 1.0))
		for i in points.size():
			var point: Array = points[i]
			batch.set_instance_transform(i, Transform3D(basis, _render(float(point[0]), float(point[1]), 0.015)))
		var instance := MultiMeshInstance3D.new()
		instance.name = "RunwayEdgeGroundSpill"
		instance.multimesh = batch
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.extra_cull_margin = RUNWAY_GROUND_SPILL_DIAMETER_M
		add_child(instance)
		_ground_spill_node = instance
		set_meta("ground_spill_instances", points.size())
		return


## Reuse the downloaded module, with optical axis -Z; no procedural replacement housing.
func _add_imported_flood(fx: Dictionary, scene: PackedScene) -> bool:
	if str(fx.get("installation_id", "")).is_empty():
		return false # historical v1 fixtures retain their existing hardware
	if scene == null:
		push_error("Night lighting head resource missing: " + HEAD_PATH)
		return false
	var pos := _render(float(fx.north), float(fx.east), float(fx.height))
	var target := _render(float(fx.aim_north), float(fx.aim_east), float(fx.get("aim_height", 0.0)))
	var forward := (target - pos).normalized()
	var basis := Basis.looking_at(forward, Vector3.UP if absf(forward.y) < 0.99 else Vector3.FORWARD)
	var head := scene.instantiate() as Node3D
	head.name = str(fx.id) + "_housing"
	var runway := str(fx.get("role", "")) == "runway_flood"
	var head_scale := HEAD_SCALE if runway else 1.0
	head.transform = Transform3D(basis.scaled(Vector3.ONE * head_scale), pos)
	add_child(head)
	# Seat the luminous surface just outside the imported diffuser, aligned to its local -Z.
	var lens := head.get_node_or_null("LampHead/SeparateLens") as MeshInstance3D
	var face := Vector2.ZERO
	var depth := 0.0401
	if runway and lens != null:
		var bounds := lens.get_aabb()
		face = Vector2(bounds.size.x, bounds.size.y) * head_scale
		depth = -bounds.position.z + 0.0002
	_head_directions[str(fx.id) + "_lamp"] = {forward = forward, position = pos + forward * (depth * head_scale),
		face = face, color = FieldLights.kelvin_color(fx.color_temperature)}
	for child: Node in head.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true


func _add_flood_hardware(surface: SurfaceTool, fx: Dictionary) -> void:
	var north := float(fx.get("north", 0.0))
	var east := float(fx.get("east", 0.0))
	var height := float(fx.get("height", 0.0))
	var ground := _render(north, east, 0.0)
	_add_frustum(surface, Transform3D(Basis.IDENTITY, ground), 0.22, 0.17, 0.08, FLOOD_SHADE, 12)
	_add_frustum(surface, Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 0.08, 0.0)), 0.11, 0.095, 0.045, FLOOD_HOUSING, 10)
	var pos := _render(north, east, height)
	var target := _render(float(fx.get("aim_north", north)), float(fx.get("aim_east", east)), float(fx.get("aim_height", 0.0)))
	var forward := (target - pos).normalized()
	var up := Vector3.UP if absf(forward.y) < 0.99 else Vector3.FORWARD
	var basis := Basis.looking_at(forward, up)
	var housing := Transform3D(basis, pos)
	var small := height < 2.0
	var body := Vector3(0.36, 0.22, 0.32) if small else Vector3(0.62, 0.34, 0.42)
	_add_box(surface, _local_transform(housing, Vector3(0.0, 0.0, 0.025)), body, FLOOD_HOUSING)
	# The emitter face sits ahead of the body so the existing light sprite remains visible through the shielded head.
	_add_box(surface, _local_transform(housing, Vector3(0.0, 0.0, -body.z * 0.46)),
		Vector3(body.x * 0.72, body.y * 0.62, 0.018), Color("#e0cfa9"))
	_add_box(surface, _local_transform(housing, Vector3(0.0, body.y * 0.58, -0.10)),
		Vector3(body.x * 1.16, 0.055, body.z * 0.88), FLOOD_SHADE)
	for side: float in [-1.0, 1.0]:
		_add_box(surface, _local_transform(housing, Vector3(side * body.x * 0.48, 0.0, -0.08)),
			Vector3(0.045, body.y * 0.83, body.z * 0.62), FLOOD_SHADE)
	_add_box(surface, _local_transform(housing, Vector3(0.0, -0.23 if not small else -0.14, 0.24)),
		Vector3(0.09, 0.085, 0.48 if not small else 0.32), METAL_DARK)


func _add_marker_row(surface: SurfaceTool, fx: Dictionary, conversion: float) -> int:
	var points: Array = fx.get("points", [])
	var height := float(fx.get("height", 0.35))
	var cap_height := minf(0.085, height * 0.26)
	var cap_bottom := maxf(height - cap_height, 0.04)
	var shaft_height := maxf(cap_bottom - 0.045, 0.02)
	var lamp := Color(str(fx.get("color", "#e9d5a8"))) if fx.has("color") else FieldLights.kelvin_color(float(fx.get("color_temperature", 3000.0)))
	if fx.id == RUNWAY_EDGE_ROW:
		_club_edge_color = lamp
	var lens := Color(lerpf(0.27, lamp.r, 0.52), lerpf(0.28, lamp.g, 0.52), lerpf(0.27, lamp.b, 0.52))
	for i in points.size():
		var point: Variant = points[i]
		if not (point is Array) or (point as Array).size() < 2:
			continue
		var p := _render(float(point[0]), float(point[1]), 0.0)
		if fx.id in [RUNWAY_EDGE_ROW, RUNWAY_THRESHOLD_ROW]:
			_marker_centres.append(p + Vector3.UP * height)
			_marker_edge_indices.append(i if fx.id == RUNWAY_EDGE_ROW else -1)
			_marker_energies.append(float(fx.intensity) / conversion)
			_add_runway_stake(surface, p, height, float(fx.size) * 0.5)
			continue
		_add_frustum(surface, Transform3D(Basis.IDENTITY, p), 0.055, 0.047, 0.045, METAL_DARK, 8)
		_add_frustum(surface, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.045, 0.0)), 0.026, 0.019, shaft_height, STAKE_BODY, 8)
		_add_frustum(surface, Transform3D(Basis.IDENTITY, p + Vector3(0.0, cap_bottom, 0.0)), 0.043, 0.039, cap_height, lens, 8)
	return points.size()


## The unpowered opal dome shares the sprite's optical centre and radius. Keep the
## stepped socket below the glass so the approach and departure faces stay clear.
static func _add_runway_stake(surface: SurfaceTool, ground: Vector3, height: float, radius: float) -> void:
	var base := Transform3D(Basis.IDENTITY, ground)
	var socket := height - 0.72 * radius
	_add_frustum(surface, base, 0.055, 0.049, 0.014, METAL_DARK, 12, false)
	_add_frustum(surface, base.translated(Vector3.UP * 0.014), 0.038, 0.021, 0.018, STAKE_BODY, 12, false)
	_add_frustum(surface, base.translated(Vector3.UP * 0.032), 0.018, 0.015, socket - 0.049, Color("#d59532"), 10, false, false)
	_add_frustum(surface, base.translated(Vector3.UP * (socket - 0.017)), 0.022, 0.032, 0.012, STAKE_BODY, 16, true, false)
	_add_frustum(surface, base.translated(Vector3.UP * (socket - 0.005)), 0.032, 0.033, 0.005, METAL_DARK, 16, false)
	var centre := base.translated(Vector3.UP * height)
	var glass := Color("#727978")
	_add_frustum(surface, base.translated(Vector3.UP * socket), radius * 0.70, radius, height - socket, glass, 16, false, false)
	_add_frustum(surface, centre, radius, radius * 0.76, radius * 0.64, glass, 16, false, false)
	_add_frustum(surface, centre.translated(Vector3.UP * radius * 0.64), radius * 0.76, radius * 0.28, radius * 0.32, glass, 16, false)


func _build_clubhouse(scenery: Dictionary) -> void:
	var windows := 0
	var lamps := 0
	var pavilions := 0
	var groups: Array = scenery.get("groups", [])
	for group: Variant in groups:
		if not (group is Dictionary) or str(group.get("type", "")) != "instances":
			continue
		for placement: Variant in group.get("placements", []):
			if not (placement is Dictionary) or str(placement.get("prefab", group.get("prefab", ""))) != "pavilion":
				continue
			var pavilion := Node3D.new()
			pavilion.name = "PavilionLighting_%d" % get_child_count()
			pavilion.transform = _placement_xf(float(placement.get("north", 0.0)), float(placement.get("east", 0.0)), float(placement.get("heading", 0.0)))
			add_child(pavilion)
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			for window: Dictionary in WINDOW_SPECS:
				_add_window_insert(surface, window)
			_add_sconce_hardware(surface)
			var mesh := surface.commit()
			if mesh.get_surface_count() > 0:
				var interior_material := StandardMaterial3D.new()
				interior_material.vertex_color_use_as_albedo = true
				interior_material.vertex_color_is_srgb = true
				interior_material.roughness = 0.9
				interior_material.cull_mode = BaseMaterial3D.CULL_DISABLED
				mesh.surface_set_material(0, interior_material)
				var room := MeshInstance3D.new()
				room.name = "PavilionShallowInteriors"
				room.mesh = mesh
				room.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pavilion.add_child(room)
			var panes := _window_and_lamp_glow(pavilion)
			if _veranda_pavilions < VERANDA_MAX_PAVILIONS:
				_add_veranda_omnis(pavilion)
				_veranda_pavilions += 1
				lamps = 2
			pavilion.set_meta("spill_instances", _add_window_spill(pavilion))
			pavilion.set_meta("window_count", WINDOW_SPECS.size())
			pavilion.set_meta("mullion_count", WINDOW_SPECS.size())
			pavilion.set_meta("window_centers_y_m", [1.575, 1.575, 1.65, 1.65, 1.55, 1.55])
			pavilion.set_meta("shallow_window_depth_m", 0.16)
			pavilion.set_meta("glow_instances", panes)
			windows += WINDOW_SPECS.size()
			lamps = 2
			pavilions += 1
	set_meta("clubhouse", {"pavilions": pavilions, "windows": windows, "wall_lamps": lamps, "omnis": _omnis.size()})


func _add_window_insert(surface: SurfaceTool, spec: Dictionary) -> void:
	var size: Vector2 = spec.size
	var width := size.x
	var height := size.y
	var frame := Transform3D(Basis(Vector3.UP, float(spec.yaw)), spec.center)
	# The original opaque pane closes the wall. The sill and returns frame this 160 mm insert.
	_add_face(surface, _local_transform(frame, Vector3(0, 0, 0.040)), size - Vector2(0.04, 0.04), WINDOW_DARK)
	var recess := Color("#796f60")
	for side: float in [-1.0, 1.0]:
		_add_box(surface, _local_transform(frame, Vector3(side * (width * 0.5 - 0.035), 0, 0.08)),
			Vector3(0.045, height - 0.05, 0.16), recess)
		_add_box(surface, _local_transform(frame, Vector3(0, side * (height * 0.5 - 0.035), 0.08)),
			Vector3(width - 0.10, 0.04, 0.16), recess)
		# Rubber beading catches the glass on the outer lip of each return.
		_add_face(surface, _local_transform(frame, Vector3(side * (width * 0.5 - 0.065), 0, 0.155)),
			Vector2(0.022, height - 0.095), WINDOW_DARK)
		_add_face(surface, _local_transform(frame, Vector3(0, side * (height * 0.5 - 0.065), 0.155)),
			Vector2(width - 0.15, 0.022), WINDOW_DARK)
	# At the porch, a shelf and books read through the glass. The back windows have short roller shades.
	var on_porch := frame.basis.z.z < -0.5
	var at_rear := frame.basis.z.z > 0.5
	var lining := Color("#918576") if on_porch else Color("#6e7168")
	_add_face(surface, _local_transform(frame, Vector3(0, 0, 0.053)), size - Vector2(0.15, 0.15), lining)
	if at_rear:
		_add_box(surface, _local_transform(frame, Vector3(0, height * 0.23, 0.080)),
			Vector3(width - 0.16, height * 0.28, 0.026), Color("#b7b19a"))
	else:
		var handed := -1.0 if frame.origin.x < 0.0 else 1.0
		_add_box(surface, _local_transform(frame, Vector3(0, -height * 0.23, 0.085)),
			Vector3(width * 0.68, 0.035, 0.06), WINDOW_WOOD)
		_add_box(surface, _local_transform(frame, Vector3(handed * width * 0.22, -height * 0.23 + 0.13, 0.080)),
			Vector3(0.075, 0.23, 0.040), Color("#515e56"))
		_add_box(surface, _local_transform(frame, Vector3(handed * width * 0.14, -height * 0.23 + 0.10, 0.080)),
			Vector3(0.055, 0.17, 0.042), Color("#a28b69"))
	# At z = 0.145 the glass sits behind this meeting rail, in line with the prefab transom.
	var sash := Color("#b6b5a7")
	_add_box(surface, _local_transform(frame, Vector3(0, height * 0.08, 0.146)),
		Vector3(width - 0.11, 0.031, 0.018), sash)
	_add_box(surface, _local_transform(frame, Vector3(0, 0, 0.147)),
		Vector3(0.04, height - 0.10, 0.026), sash)


func _add_sconce_hardware(surface: SurfaceTool) -> void:
	var front := Basis(Vector3.UP, PI)
	for side: float in [-1.0, 1.0]:
		var mount := Transform3D(front, Vector3(side * 4.18, 2.05, -3.02))
		# Shallow cast backplate, rubber lens seal and opal diffuser under the original warm quad.
		_add_box(surface, _local_transform(mount, Vector3(0, 0, 0.012)), Vector3(0.21, 0.34, 0.055), METAL_DARK)
		_add_box(surface, _local_transform(mount, Vector3(0, 0, 0.070)), Vector3(0.162, 0.274, 0.095), Color("#262b28"))
		_add_box(surface, _local_transform(mount, Vector3(0, 0, 0.114)), Vector3(0.130, 0.246, 0.025), Color("#b9bdb4"))
		# The folded hood falls towards the field. The two slim retaining clips leave the diffuser exposed.
		var hood := _local_transform(mount, Vector3(0, 0.159, 0.080))
		hood.basis = front * Basis(Vector3.RIGHT, deg_to_rad(12.0))
		_add_box(surface, hood, Vector3(0.235, 0.029, 0.179), FLOOD_HOUSING)
		_add_box(surface, _local_transform(mount, Vector3(0, -0.137, 0.084)), Vector3(0.174, 0.021, 0.105), FLOOD_SHADE)
		for clip: float in [-1.0, 1.0]:
			_add_box(surface, _local_transform(mount, Vector3(clip * 0.074, 0, 0.112)),
				Vector3(0.014, 0.252, 0.034), FLOOD_HOUSING)


func _window_and_lamp_glow(parent: Node3D) -> int:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := ShaderMaterial.new()
	material.shader = WINDOW_SHADER
	if OS.get_environment("OPENRC_RT_GLASS") == "smooth":
		material.set_shader_parameter("pane_roughness", 0.08)
	material.set_shader_parameter("night_glow", 0.0)
	quad.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	multimesh.use_custom_data = true
	multimesh.instance_count = WINDOW_SPECS.size() + 2
	for i in WINDOW_SPECS.size():
		var spec: Dictionary = WINDOW_SPECS[i]
		var size: Vector2 = spec.size
		var orientation := Basis(Vector3.UP, float(spec.yaw))
		var outward := orientation * Vector3(0.0, 0.0, 1.0)
		var scaled := orientation * Basis.from_scale(Vector3(size.x - 0.14, size.y - 0.14, 1.0))
		var center: Vector3 = spec.center + outward * 0.145
		multimesh.set_instance_transform(i, Transform3D(scaled, center))
		multimesh.set_instance_custom_data(i, Color(1.0, 0.0, 0.0, 0.0))
	for i in 2:
		var front := Basis(Vector3.UP, PI)
		var center := Vector3(-4.18 if i == 0 else 4.18, 2.05, -3.02) + Vector3(0.0, 0.0, -0.13)
		var scaled := front.scaled(Vector3(0.12, 0.24, 1.0))
		multimesh.set_instance_transform(WINDOW_SPECS.size() + i, Transform3D(scaled, center))
	var glow := MultiMeshInstance3D.new()
	glow.name = "PavilionWarmWindowsAndLamps"
	glow.multimesh = multimesh
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.extra_cull_margin = 4.0
	parent.add_child(glow)
	_window_materials.append(material)
	return multimesh.instance_count


## FW-92: one painted MultiMesh draw per pavilion, no Light3D. Porch pools below the front windows and sconces,
## ground pools just outside the slab edge in front of every window. Hidden and idle by day.
func _add_window_spill(parent: Node3D) -> int:
	var flat := Basis(Vector3.RIGHT, -PI / 2.0)
	var transforms: Array[Transform3D] = []
	var y_porch := PORCH_SLAB_TOP_Y_M + WINDOW_SPILL_Y_M
	for i in WINDOW_SPECS.size():
		var spec: Dictionary = WINDOW_SPECS[i]
		var center: Vector3 = spec.center
		var width: float = (spec.size as Vector2).x
		var outward := Basis(Vector3.UP, float(spec.yaw)) * Vector3(0.0, 0.0, 1.0)
		var front := outward.z < -0.5
		if front:
			transforms.append(Transform3D(flat * Basis.from_scale(Vector3(width + SPILL_PORCH_PAD_M, SPILL_PORCH_DEPTH_M, 1.0)),
				Vector3(center.x, y_porch, PORCH_FRONT_WALL_Z_M - SPILL_PORCH_DEPTH_M * 0.5)))
			transforms.append(Transform3D(flat * Basis.from_scale(Vector3(width * SPILL_OUTSIDE_WIDTH_SCALE, SPILL_OUTSIDE_DEPTH_M, 1.0)),
				Vector3(center.x, WINDOW_SPILL_Y_M, PORCH_EDGE_Z_M - SPILL_OUTSIDE_DEPTH_M * 0.5)))
		elif absf(outward.x) > 0.5:
			var edge_x := signf(outward.x) * (SLAB_SIDE_EDGE_X_M + SPILL_OUTSIDE_DEPTH_M * 0.5)
			transforms.append(Transform3D(Basis(Vector3.UP, PI / 2.0) * flat * Basis.from_scale(Vector3(width * SPILL_OUTSIDE_WIDTH_SCALE, SPILL_OUTSIDE_DEPTH_M, 1.0)),
				Vector3(edge_x, WINDOW_SPILL_Y_M, center.z)))
		else:
			transforms.append(Transform3D(flat * Basis.from_scale(Vector3(width * SPILL_OUTSIDE_WIDTH_SCALE, SPILL_OUTSIDE_DEPTH_M, 1.0)),
				Vector3(center.x, WINDOW_SPILL_Y_M, SLAB_REAR_EDGE_Z_M + SPILL_OUTSIDE_DEPTH_M * 0.5)))
	for side: float in [-1.0, 1.0]:
		transforms.append(Transform3D(flat * Basis.from_scale(Vector3(SPILL_SCONCE_SIZE_M, SPILL_SCONCE_SIZE_M, 1.0)),
			Vector3(side * 4.18, y_porch, PORCH_FRONT_WALL_Z_M - SPILL_SCONCE_SIZE_M * 0.5)))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := ShaderMaterial.new()
	material.shader = WINDOW_SPILL_SHADER
	material.set_shader_parameter("tint", WINDOW_SPILL_TINT)
	material.set_shader_parameter("radiance", WINDOW_SPILL_RADIANCE)
	material.set_shader_parameter("display_cap", WINDOW_SPILL_DISPLAY_CAP)
	material.set_shader_parameter("night_factor", 0.0)
	quad.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = quad
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = "PavilionWindowSpill"
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 4.0
	instance.visible = false
	parent.add_child(instance)
	_spill_materials.append(material)
	_spill_nodes.append(instance)
	return transforms.size()


func _add_veranda_omnis(parent: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		var omni := OmniLight3D.new()
		omni.name = "VerandaPool_%s" % ("West" if side < 0.0 else "East")
		omni.position = Vector3(side * 4.18, 1.95, -3.32)
		omni.light_color = Color("#ffd0a0")
		omni.light_energy = 0.0
		omni.omni_range = VERANDA_OMNI_RANGE_M
		_veranda_lamp.apply_falloff(omni)
		omni.light_specular = 0.05
		omni.shadow_enabled = false
		parent.add_child(omni)
		_omnis.append(omni)


static func _sun_elevation(snapshot: Dictionary) -> float:
	var sun_disc: Variant = snapshot.get("sun_disc", 1.0)
	var elevation := 45.0
	if snapshot.get("sun_elevation_deg") is float or snapshot.get("sun_elevation_deg") is int:
		elevation = float(snapshot.sun_elevation_deg)
	else:
		var direction: Variant = snapshot.get("disc_dir")
		if direction is Vector3:
			elevation = rad_to_deg(asin(clampf((direction as Vector3).normalized().y, -1.0, 1.0)))
		elif (sun_disc is not float and sun_disc is not int or float(sun_disc) > 0.0) and snapshot.get("sun_dir") is Vector3:
			direction = snapshot.sun_dir
			elevation = rad_to_deg(asin(clampf((direction as Vector3).normalized().y, -1.0, 1.0)))
		elif (sun_disc is float or sun_disc is int) and float(sun_disc) <= 0.0:
			return -90.0 # Without a solar direction, the existing sky's moon-dominant state is the night fallback.
	return elevation


static func _render(north: float, east: float, up: float) -> Vector3:
	return Frames.ned_to_render([north, east, -up])


static func _placement_xf(north: float, east: float, heading_deg: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(heading_deg)), Frames.ned_to_render([north, east, 0.0]))


static func _local_transform(parent: Transform3D, local: Vector3) -> Transform3D:
	return Transform3D(parent.basis, parent.origin + parent.basis * local)


## Omit the hidden backs and sides of trim strips and window linings, sealed inside their jambs.
static func _add_face(surface: SurfaceTool, frame: Transform3D, size: Vector2, color: Color) -> void:
	var half_size := size * 0.5
	var a := frame * Vector3(-half_size.x, -half_size.y, 0)
	var b := frame * Vector3(-half_size.x, half_size.y, 0)
	var c := frame * Vector3(half_size.x, half_size.y, 0)
	var d := frame * Vector3(half_size.x, -half_size.y, 0)
	_add_triangle(surface, a, b, c, color, frame.basis.z)
	_add_triangle(surface, a, c, d, color, frame.basis.z)


static func _add_box(surface: SurfaceTool, xf: Transform3D, size: Vector3, color: Color) -> void:
	var x := size.x * 0.5
	var y := size.y * 0.5
	var z := size.z * 0.5
	var faces: Array[Array] = [
		[Vector3(x, -y, -z), Vector3(x, -y, z), Vector3(x, y, z), Vector3(x, y, -z), Vector3.RIGHT],
		[Vector3(-x, -y, z), Vector3(-x, -y, -z), Vector3(-x, y, -z), Vector3(-x, y, z), Vector3.LEFT],
		[Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(-x, y, z), Vector3.UP],
		[Vector3(-x, -y, z), Vector3(x, -y, z), Vector3(x, -y, -z), Vector3(-x, -y, -z), Vector3.DOWN],
		[Vector3(x, -y, z), Vector3(-x, -y, z), Vector3(-x, y, z), Vector3(x, y, z), Vector3.BACK],
		[Vector3(-x, -y, -z), Vector3(x, -y, -z), Vector3(x, y, -z), Vector3(-x, y, -z), Vector3.FORWARD],
	]
	for face: Array in faces:
		var local_normal: Vector3 = face[4]
		var normal: Vector3 = (xf.basis * local_normal).normalized()
		var a: Vector3 = xf * face[0]
		var b: Vector3 = xf * face[1]
		var c: Vector3 = xf * face[2]
		var d: Vector3 = xf * face[3]
		_add_triangle(surface, a, b, c, color, normal)
		_add_triangle(surface, a, c, d, color, normal)


static func _add_frustum(surface: SurfaceTool, xf: Transform3D, bottom_radius: float, top_radius: float,
		height: float, color: Color, segments: int, bottom_cap := true, top_cap := true) -> void:
	if height <= 0.0:
		return
	# Clockwise fronts in Godot. A reversed face flips its normal on double-sided
	# hardware and lets a lamp inside the diffuser light its own outer shell.
	var slope := (bottom_radius - top_radius) / height
	var top_center := xf * Vector3(0.0, height, 0.0)
	var radial := Vector3.RIGHT
	var bottom := xf * (radial * bottom_radius)
	var top := xf * (radial * top_radius + Vector3.UP * height)
	var normal := xf.basis * (radial + Vector3.UP * slope)
	for i in segments:
		var angle := TAU * float(i + 1) / float(segments)
		radial = Vector3(cos(angle), 0.0, sin(angle))
		var next_bottom := xf * (radial * bottom_radius)
		var next_top := xf * (radial * top_radius + Vector3.UP * height)
		var next_normal := xf.basis * (radial + Vector3.UP * slope)
		_add_triangle(surface, bottom, next_top, top, color, normal, next_normal, normal)
		_add_triangle(surface, bottom, next_bottom, next_top, color, normal, next_normal, next_normal)
		if top_cap:
			_add_triangle(surface, top_center, top, next_top, color, xf.basis.y)
		if bottom_cap:
			_add_triangle(surface, xf.origin, next_bottom, bottom, color, -xf.basis.y)
		bottom = next_bottom
		top = next_top
		normal = next_normal


static func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color,
		normal_a: Vector3, normal_b: Vector3 = Vector3.ZERO, normal_c: Vector3 = Vector3.ZERO) -> void:
	var na := normal_a.normalized()
	var nb := (normal_a if normal_b == Vector3.ZERO else normal_b).normalized()
	var nc := (normal_a if normal_c == Vector3.ZERO else normal_c).normalized()
	_emit_vertex(surface, a, color, na)
	_emit_vertex(surface, b, color, nb)
	_emit_vertex(surface, c, color, nc)


static func _emit_vertex(surface: SurfaceTool, position: Vector3, color: Color, normal: Vector3) -> void:
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(position)
