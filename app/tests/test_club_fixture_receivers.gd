extends SceneTree
## Matched receiver frames with the production parked wing and wind-deformed flag, both lamps off-camera.
const Fixtures := preload("res://render/landscape_upgrade/club_fixtures.gd")
const Prefabs := preload("res://scenery/prefabs.gd")
const MeshKit := preload("res://scenery/mesh_kit.gd")
const Parked := preload("res://scenery/parked_aircraft.gd")
const FieldPolicy := preload("res://render/shadow_field_policy.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Flag := preload("res://render/flag.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
## This scene is drawn at exposure 1. Real lamps are visible there only with the gain of the fixed-exposure route.
const LOCAL_GAIN := 1000.0
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_caster_ownership()
	if DisplayServer.get_name() == "headless":
		_view.free()
		_camera.free()
		print("Club fixture pixels skipped on headless display; %d ownership checks, %d failed" % [_checks, _failures])
		quit(1 if _failures else 0)
		return
	ShadowSettings.apply({"shadow_technique": "native", "shadow_quality": "high"})
	var native := RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"]
	print("Field fixture renderer ", RenderingServer.get_current_rendering_method(), "/", RenderingServer.get_current_rendering_driver_name(), " on ", RenderingServer.get_video_adapter_name())
	_view.size = Vector2i(1920, 1080)
	_view.positional_shadow_atlas_size = 2048
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ViewportColor.configure(_view)
	root.add_child(_view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.BLACK
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	world.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_view.add_child(world)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_view.add_child(_camera)
	_camera.current = true

	var scenery := Node3D.new()
	_view.add_child(scenery)
	scenery.set_meta("source_definition", {groups = [
		{id = "bay", type = "instances", placements = [{prefab = "pit_shelter", east = 0, north = 0, heading = 0}]},
		{id = "mast", type = "instances", placements = [{prefab = "flagpole", east = 12, north = 0, heading = 0}]}]})
	var fleet := Node3D.new()
	fleet.name = "ParkedAircraft"
	scenery.add_child(fleet)
	var wing := MultiMeshInstance3D.new()
	wing.multimesh = MultiMesh.new()
	wing.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	wing.multimesh.mesh = Parked.mesh("jensen-das-ugly-stik-60")
	wing.multimesh.instance_count = 1
	var placement := {"east": -7.0, "north": 0.0, "heading": 0.0, "elevation": 0.76}
	var parked_pose := Parked.transform_for(placement)
	wing.multimesh.set_instance_transform(0, parked_pose)
	wing.set_meta("placements", [placement])
	wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fleet.add_child(wing)
	var flag := Flag.build({pivot = Vector3(0.06, 7.85, 0)}, Transform3D(Basis.IDENTITY, Vector3(12, 0, 0)), 42)
	flag.set_meta("damage_motion_id", "prop:mast:00")
	scenery.add_child(flag)
	scenery.set_meta("flag_cues", [flag])
	var shelter := MeshInstance3D.new()
	shelter.name = "PitShelter_prop_bay_00"
	var shell := MeshKit.new()
	Prefabs.build("pit_shelter", shell, 42, "summer")
	shelter.mesh = shell.to_mesh(StandardMaterial3D.new())
	shelter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scenery.add_child(shelter)
	var fixtures := Fixtures.new()
	fixtures.build(scenery)
	_camera.size = 1.4
	# Oblique view looks below the diffuser and resolves upper wing, fuselage and cockpit.
	_camera.look_at_from_position(parked_pose.origin + Vector3(0, 1.5, 2.0), parked_pose.origin + Vector3.UP * 0.25)
	fixtures.set_power(0, 1, 1)
	var dark := await _sample()
	fixtures.set_power(1, 1, LOCAL_GAIN)
	var delta := await _sample() - dark
	_check("parked aircraft receives the bay light", delta.x > 0.01 and delta.y > 0.01, delta)

	var work := fixtures.get_node("pit_shelter_0/WorkLight") as SpotLight3D
	_check("High quality admits the supported local shadow pass", work.shadow_enabled == native and
		(wing.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) == native
		and (shelter.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) == native, Vector3.ZERO)
	# The actual parked wing lies between the work lamp and this white bench card.
	# View the card from below wing height. Switching the global shadow technique
	# leaves both lamp/receiver geometry and the observing camera fixed.
	var card := MeshInstance3D.new()
	card.mesh = BoxMesh.new()
	(card.mesh as BoxMesh).size = Vector3(0.35, 0.01, 0.35)
	card.position = parked_pose.origin + Vector3(0.38, -0.25, -0.17)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scenery.add_child(card)
	_camera.size = 0.040
	_camera.look_at_from_position(card.position + Vector3(0, 0.16, 0.55), card.position + Vector3.UP * 0.005)
	fixtures.set_power(0, 1, 1)
	dark = await _sample()
	fixtures.set_power(1, 1, LOCAL_GAIN)
	var blocked := await _sample() - dark
	ShadowSettings.apply({"shadow_technique": "off", "shadow_quality": "high"})
	fixtures.set_clock(Fixtures.BEACON_PEAK_S)
	var exposed := await _sample() - dark
	_check("bay card is illuminated without the wing's shadow", exposed.y > 0.01 and not work.shadow_enabled, exposed)
	if native:
		_check("parked wing limits transmitted work light to five percent", blocked.y <= 0.05 * exposed.y, blocked)
	else:
		_check("Compatibility uses its calibrated unshadowed local light", absf(blocked.y - exposed.y) <= 0.05 * exposed.y, blocked)
	ShadowSettings.apply({"shadow_technique": "native", "shadow_quality": "high"})
	fixtures.set_clock(Fixtures.BEACON_PEAK_S)
	for attempt in 120:
		if not str(flag.diagnostics().country).is_empty():
			break
		await process_frame
	flag.reset_wind(37.0, [0.0, 4.0, 0.0])
	var points: PackedVector3Array = flag._material.get_shader_parameter("cloth_points")
	var target := flag.to_global(points[10].lerp(points[20], 0.5))
	_camera.size = 0.18
	_camera.look_at_from_position(target + Vector3.BACK * 1.4, target)
	fixtures.set_clock(Fixtures.BEACON_DARK_S)
	dark = await _sample()
	fixtures.set_clock(Fixtures.BEACON_PEAK_S)
	delta = await _sample() - dark
	_check("red beacon lights the printed cloth during its pulse", delta.x > 0.004 and delta.x > 2.0 * maxf(delta.y, delta.z), delta)
	fixtures.set_clock(Fixtures.BEACON_DARK_S)
	delta = await _sample() - dark
	_check("cloth returns to the original dark frame", delta.length() < 0.001, delta)
	var beacon := fixtures.get_node("flagpole_0/FlagBeacon") as OmniLight3D
	_check("dark pulse releases beacon shadow pass", not beacon.shadow_enabled, Vector3.ZERO)
	fixtures.set_clock(Fixtures.BEACON_PEAK_S)
	_check("bright pulse shadows the deformed flag on supported renderers",
		beacon.shadow_enabled == native and (flag.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) == native, Vector3.ZERO)
	# Keep the receiver visible from the side while the printed cloth remains
	# between the receiver and the off-camera beacon, at the same held wind pose.
	var ray := (target - beacon.global_position).normalized()
	var side := ray.cross(Vector3.UP).normalized()
	var behind := target + ray * 0.45
	card.basis = Basis(side, -ray, side.cross(-ray)).orthonormalized()
	card.position = behind + ray * 0.005
	_camera.size = 0.024
	# Observe from behind the fabric, at grazing incidence on the card, so
	# camera visibility and source occlusion are independently controllable.
	var camera_side := side if side.z < 0.0 else -side
	_camera.look_at_from_position(behind + camera_side * 0.45 - ray * 0.15, behind)
	fixtures.set_clock(Fixtures.BEACON_DARK_S)
	dark = await _sample()
	fixtures.set_clock(Fixtures.BEACON_PEAK_S)
	blocked = await _sample() - dark
	ShadowSettings.apply({"shadow_technique": "native", "shadow_quality": "medium"})
	fixtures.set_clock(Fixtures.BEACON_PEAK_S)
	exposed = await _sample() - dark
	_check("medium retains positive beacon spill with zero local shadow work", exposed.x > 0.01 and not beacon.shadow_enabled, exposed)
	flag.hide()
	var clear_view := await _sample() - dark
	_check("card stays visible to the camera with and without fabric", absf(clear_view.x - exposed.x) < 0.03 * exposed.x, clear_view)
	flag.show()
	if native:
		_check("deformed flag limits transmitted beacon light to five percent", blocked.x <= 0.05 * exposed.x, blocked)
	else:
		_check("fallback retains the unshadowed flag receiver response", absf(blocked.x - exposed.x) <= 0.05 * exposed.x, blocked)
	ShadowSettings.apply({"shadow_technique": "native", "shadow_quality": "high"})
	fixtures.set_clock(Fixtures.BEACON_PEAK_S)
	fixtures.apply_damage({"prop:bay:00": {"state": "broken"}})
	_check("broken bay releases existing wing batch without suppressing a live beacon",
		not work.shadow_enabled and wing.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and beacon.shadow_enabled == native, Vector3.ZERO)
	fixtures.apply_damage({})
	fixtures.set_power(0, 1, 1)
	_check("daylight restores the original wing and fabric cast modes", not work.shadow_enabled and not beacon.shadow_enabled
		and wing.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and flag.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, Vector3.ZERO)
	_view.free()
	await process_frame
	print("Club fixture receivers: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_caster_ownership() -> void:
	var shelter := MeshInstance3D.new()
	shelter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var meshes: Array[GeometryInstance3D] = [shelter]
	for local_first in [true, false]:
		FieldPolicy.apply_fixture_casters([], meshes)
		FieldPolicy._request_cast(shelter, &"field", true)
		if local_first:
			FieldPolicy.apply_fixture_casters(meshes, [])
		else:
			FieldPolicy._request_cast(shelter, &"field", false)
		_check("overlapping native and fixture owners keep the remaining caster", shelter.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, Vector3.ZERO)
		if local_first:
			FieldPolicy._request_cast(shelter, &"field", false)
		else:
			FieldPolicy.apply_fixture_casters(meshes, [])
		_check("last owner restores original shelter cast mode", shelter.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, Vector3.ZERO)
	shelter.free()


func _sample() -> Vector3:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	assert(image.get_size() == _view.size)
	var total := Vector3.ZERO
	# Central half-frame, sparsely sampled. No fixture mesh enters this rectangle.
	for y in range(270, 810, 12):
		for x in range(480, 1440, 12):
			var color := image.get_pixel(x, y)
			if not _view.use_hdr_2d:
				color = color.srgb_to_linear()
			total += Vector3(color.r, color.g, color.b)
	return total / 3600.0


func _check(caption: String, ok: bool, value: Vector3) -> void:
	_checks += 1
	print(caption, " linear RGB change ", value)
	if not ok:
		_failures += 1
		printerr("FAIL ", caption)
