extends SceneTree
## Actual OmniLight3D placement and grants: strip-local hardware, independent of navigation lamps.
const Lights := preload("res://render/world/aircraft_lights.gd")
const Vfx := preload("res://render/lighting/lighting_vfx.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const RGB_STRIP := preload("res://render/lighting/rgb_strip.gdshader")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var saved := {"aircraft_lighting_quality": Policy.quality,
		"aircraft_lighting_reduced_flashes": Policy.reduced_flashes,
		"aircraft_lighting_show_vfx": Policy.show_vfx}
	ShaderClock.register()
	Policy.apply({"aircraft_lighting_quality": "high"})
	var stage := Node3D.new()
	root.add_child(stage)
	await process_frame
	_test_moving_strips(stage)
	_test_axial_and_legacy_strips(stage)
	_test_curved_stations(stage)
	_test_invalid_mounts(stage)
	stage.free()
	Policy.apply(saved)
	await process_frame
	print("Lighting spill attachment: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _test_moving_strips(stage: Node3D) -> void:
	var actor := Node3D.new()
	actor.name = "MovingStrips"
	stage.add_child(actor)
	var kit := Node3D.new()
	kit.name = "NightKit"
	actor.add_child(kit)
	# Unequal segments: arc midpoint is (-0.3, 0.15, 0.3), not the bounds center.
	var line := PackedVector3Array([Vector3(-0.7, 0.15, 0.1), Vector3(-0.7, 0.15, 0.3),
		Vector3(-0.1, 0.15, 0.3), Vector3(-0.1, 0.15, 0.7)])
	var left := _strip(kit, "strip_left", line, true)
	var right := _strip(kit, "strip_top_right", PackedVector3Array([Vector3(0.2, 0, 0), Vector3(0.8, 0, 0)]), true)
	_strip(kit, "strip_belly", PackedVector3Array([Vector3(0, 0, -0.2), Vector3(0, 0, 0.4)]), true)
	_check("generated strips expose their centerline and outward face", left.has_meta("lighting_centerline")
		and left.get_meta("lighting_centerline", PackedVector3Array()) == line
		and left.get_meta("lighting_face", Vector3.ZERO) == Vector3.UP)
	actor.transform = Transform3D(Basis.from_euler(Vector3(0.2, -0.4, 0.3)).scaled(Vector3(1.5, 0.7, 1.1)), Vector3(2, 3, -4))
	left.transform = Transform3D(Basis.from_euler(Vector3(0.3, 0.2, -0.25)).scaled(Vector3(0.8, 1.2, 0.6)), Vector3(-0.6, 0.2, -0.1))
	right.position = Vector3(0.4, 0.5, 0.1)
	var vfx := Vfx.new()
	var result: Dictionary = vfx.configure(actor, kit, _profile(["strip_left", "strip_top_right", "strip_belly"]))
	_check("strips configure spill without navigation anchors", result.ok and vfx._spills.size() == 2
		and kit.get_node_or_null("nav_left") == null and kit.get_node_or_null("nav_right") == null)
	if vfx._spills.size() != 2:
		vfx.dispose()
		actor.free()
		return
	var left_light: OmniLight3D = vfx._spills[0].light
	var right_light: OmniLight3D = vfx._spills[1].light
	vfx.set_mode("all")
	vfx.advance(1.0, _telemetry())
	_check("actual lights sit outside their own arc midpoints under nonuniform transforms",
		_outward_from(left, left_light, Vector3(-0.3, 0.15, 0.3))
		and _outward_from(right, right_light, Vector3(0.5, 0, 0)))
	_check("source strips own their spills without scaling the world light volume",
		left_light.get_parent() == left and right_light.get_parent() == right
		and left_light.is_scale_disabled() and right_light.is_scale_disabled()
		and left_light.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE)
		and right_light.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE))
	_check("both lights sample the authored middle segment color", left_light.light_color.is_equal_approx(Color.GREEN)
		and right_light.light_color.is_equal_approx(Color.GREEN))
	_check("upper-only right zone owns the second bounded spill", vfx._spills[1].zone_id == "strip_top_right"
		and int(vfx.budget_info().spill_lights_allocated) == 2 and int(vfx.budget_info().scene_grant.spill_lights) == 2)
	var wreck_copy := actor.duplicate()
	_check("an illuminated aircraft duplicates its hardware without copying the rig's live spill",
		kit.find_children("strip_spill_*", "OmniLight3D", true, false).size() == 2
		and wreck_copy.has_node("NightKit/strip_left")
		and wreck_copy.find_children("strip_spill_*", "OmniLight3D", true, false).is_empty())
	wreck_copy.free()
	var expect_shadow := DisplayServer.get_name() != "headless" \
		and RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"] and ShadowSettings.native_enabled()
	_check("High spill retains bounded range and follows the renderer and native shadow policy", is_equal_approx(left_light.light_specular, 0.35)
		and left_light.shadow_enabled == expect_shadow and is_equal_approx(left_light.omni_range, 2.7))
	var previous_position := left_light.global_position
	var left_local_mount := left_light.position
	var right_local_mount := right_light.position
	var origin := actor.position
	actor.position += Vector3(100000.0, -20000.0, 75000.0)
	vfx.advance(1.0, _telemetry())
	_check("translating the aircraft preserves millimetre-scale local spill mounts",
		left_light.position.is_equal_approx(left_local_mount) and right_light.position.is_equal_approx(right_local_mount))
	actor.position = origin
	left.rotate_x(0.35)
	left.position += Vector3(0.2, -0.1, 0.3)
	actor.rotate_y(-0.25)
	# GroundGear/displayed articulation can run after the rig. No advance or frame
	# wait may be needed for either the strip's or its host's final pose to propagate.
	_check("late strip and host articulation immediately move spills before the next advance",
		left_light.global_position.distance_to(previous_position) > 0.1
		and left_light.global_position.is_equal_approx(left.global_transform * left_local_mount)
		and right_light.global_position.is_equal_approx(right.global_transform * right_local_mount)
		and left_light.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE))
	vfx.advance(1.0, _telemetry()) # A held visual clock must still consume the displayed pose.
	_check("articulation moves the light at a held clock without changing its station color",
		left_light.global_position.distance_to(previous_position) > 0.1
		and _outward_from(left, left_light, Vector3(-0.3, 0.15, 0.3))
		and left_light.light_color.is_equal_approx(Color.GREEN))
	left.set_meta("gate_open", false)
	vfx.advance(1.0, _telemetry())
	_check("the emitting strip's own gate revokes its spill", not left_light.visible and right_light.visible
		and int(vfx.budget_info().scene_grant.spill_lights) == 1)
	left.set_meta("gate_open", true)
	left.visible = false
	vfx.advance(1.0, _telemetry())
	_check("hidden strip cannot illuminate the aircraft", not left_light.visible and is_zero_approx(left_light.light_energy))
	left.visible = true
	vfx.advance(1.0, _telemetry())
	_check("showing the strip reacquires its spill grant", left_light.visible and right_light.visible)
	left.visible = false
	vfx.reset()
	_check("hidden source cannot retain a cached grant through reset", not left_light.visible and right_light.visible
		and int(vfx.budget_info().scene_grant.spill_lights) == 1)
	left.visible = true
	vfx.advance(1.0, _telemetry())
	var original_transform := left.transform
	left.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.ZERO, Vector3.BACK), original_transform.origin)
	vfx.advance(1.0, _telemetry())
	_check("singular host transform is rejected before an inverse or light write", not left_light.visible
		and left_light.position.is_finite() and is_zero_approx(left_light.light_energy))
	left.transform = original_transform
	vfx.advance(1.0, _telemetry())
	left.reparent(stage)
	vfx.advance(1.0, _telemetry())
	vfx.set_mode("all")
	_check("detached live strip stays dark across synchronous mode changes", not left_light.visible
		and int(vfx.budget_info().scene_grant.spill_lights) == 1)
	left.reparent(kit)
	vfx.advance(1.0, _telemetry())
	_check("reattached strip resumes at its current pose", left_light.visible
		and _outward_from(left, left_light, Vector3(-0.3, 0.15, 0.3)))
	vfx.advance(1.0, _telemetry(40.0))
	_check("existing far-range policy hides both lights and releases grants", not left_light.visible and not right_light.visible
		and int(vfx.budget_info().scene_grant.spill_lights) == 0)
	vfx.advance(1.0, _telemetry(0.0, 10000.0))
	_check("night exposure cap remains active after attachment", left_light.visible
		and absf(left_light.light_energy - Vfx.LampWash.spill_energy(10000.0)) < 0.0000000001)
	Policy.quality = "low"
	vfx.advance(1.0, _telemetry())
	_check("Low quality suppresses transformed spills", not left_light.visible and not right_light.visible
		and not left_light.shadow_enabled and not right_light.shadow_enabled
		and int(vfx.budget_info().scene_grant.spill_lights) == 0)
	Policy.quality = "high"
	vfx.advance(1.0, _telemetry())
	vfx.set_mode("nav")
	_check("NAV mode synchronously returns every spill grant", not left_light.visible and not right_light.visible
		and not left_light.shadow_enabled and not right_light.shadow_enabled
		and int(vfx.budget_info().scene_grant.spill_lights) == 0)
	vfx.set_mode("all")
	vfx.advance(1.0, _telemetry())
	var freed_mesh: WeakRef = weakref(left.mesh)
	left.free()
	vfx.advance(1.0, _telemetry())
	_check("freed source releases geometry and leaves no stale illumination or quota", freed_mesh.get_ref() == null
		and not is_instance_valid(left_light) and right_light.visible
		and int(vfx.budget_info().spill_lights_allocated) == 1 and int(vfx.budget_info().scene_grant.spill_lights) == 1)
	vfx.dispose()
	_check("disposal releases both actual spill nodes", not is_instance_valid(left_light)
		and not is_instance_valid(right_light) and int(vfx.budget_info().spill_lights_allocated) == 0)
	actor.free()


func _test_axial_and_legacy_strips(stage: Node3D) -> void:
	var actor := Node3D.new()
	actor.name = "AxialStrips"
	stage.add_child(actor)
	var kit := Node3D.new()
	kit.name = "NightKit"
	actor.add_child(kit)
	# Total length 5 m: arc midpoint x=0.5, whereas the X bounds midpoint is 1 m.
	var line := PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 2), Vector3(2, 0, 2), Vector3(1, 0, 2)])
	var strip := _strip(kit, "strip_left", line, false)
	var material := strip.get_active_material(0) as ShaderMaterial
	material.set_shader_parameter("axis_dir", Vector3.LEFT)
	material.set_shader_parameter("axis_range", Vector2(-2, 2))
	var vfx := Vfx.new()
	vfx.configure(actor, kit, _profile(["strip_left"]))
	vfx.set_mode("all")
	vfx.advance(0.0, _telemetry())
	_check("fitted axial color follows the midpoint's actual 0.75 station", vfx._spills.size() == 1)
	if vfx._spills.size() == 1:
		var light: OmniLight3D = vfx._spills[0].light
		_check("returning fitted path emits blue at its physical midpoint", light.light_color.is_equal_approx(Color.BLUE)
			and _outward_from(strip, light, Vector3(0.5, 0, 2)))
	vfx.dispose()
	strip.remove_meta("lighting_centerline")
	strip.remove_meta("lighting_face")
	strip.remove_meta("lighting_width_m")
	if strip.has_meta("lighting_surface_normals"): strip.remove_meta("lighting_surface_normals")
	# Exercise an actual historical quad rather than stripping metadata from the new physical housing.
	var legacy_mesh := QuadMesh.new()
	legacy_mesh.size = Vector2(2.0, 0.02)
	legacy_mesh.material = material
	strip.mesh = legacy_mesh
	strip.position = Vector3(1, 0, 1)
	strip.set_surface_override_material(0, material)
	material.set_shader_parameter("axis_range", Vector2(-1, 2))
	vfx.configure(actor, kit, _profile(["strip_left"]))
	vfx.set_mode("all")
	vfx.advance(0.0, _telemetry())
	_check("historical unannotated strip retains a finite mesh-center fallback", vfx._spills.size() == 1)
	if vfx._spills.size() == 1:
		var light: OmniLight3D = vfx._spills[0].light
		_check("legacy fallback samples its own axial middle color", light.light_color.is_equal_approx(Color.GREEN)
			and _outward_from(strip, light, Vector3.ZERO))
	vfx.dispose()
	actor.free()


func _test_curved_stations(stage: Node3D) -> void:
	var actor := Node3D.new()
	actor.name = "CurvedStrips"
	stage.add_child(actor)
	var kit := Node3D.new()
	kit.name = "NightKit"
	actor.add_child(kit)
	var line := PackedVector3Array()
	var normals := PackedVector3Array()
	for index in 64:
		var angle := 0.2 + 0.8 * float(index) / 63.0
		var normal := Vector3(sin(angle), cos(angle), 0.0)
		line.append(normal)
		normals.append(normal)
	var strip := _strip(kit, "strip_left", line, true, normals)
	var vfx := Vfx.new()
	vfx.configure(actor, kit, _profile(["strip_left"]))
	vfx.set_mode("all")
	vfx.advance(0.0, _telemetry())
	_check("densified internal paths beyond 32 stations retain their spill", vfx._spills.size() == 1)
	if vfx._spills.size() == 1:
		var light: OmniLight3D = vfx._spills[0].light
		# Equal circular chords place the midpoint halfway between stations 31 and 32.
		var center := (line[31] + line[32]) * 0.5
		var outward := (normals[31] + normals[32]).normalized()
		var offset := light.global_position - center
		_check("curved path interpolates its own surface normal at the arc midpoint", light.visible
			and offset.length() > 0.001 and offset.normalized().distance_to(outward) < 0.0001
			and absf(offset.dot(Vector3(outward.y, -outward.x, 0))) < 0.00001)
	vfx.dispose()
	strip.set_meta("lighting_surface_normals", PackedVector3Array())
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("present empty surface normals fail closed", vfx._spills.is_empty())
	strip.set_meta("lighting_surface_normals", PackedVector3Array([Vector3.UP]))
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("surface normal count must match the fitted centerline", vfx._spills.is_empty())
	var invalid_normals := normals.duplicate()
	invalid_normals[0] = Vector3(NAN, 0, 0)
	strip.set_meta("lighting_surface_normals", invalid_normals)
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("nonfinite surface normal away from the midpoint is rejected", vfx._spills.is_empty())
	invalid_normals[0] = Vector3.UP * 2.0
	strip.set_meta("lighting_surface_normals", invalid_normals)
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("surface normal metadata must contain unit directions", vfx._spills.is_empty())
	for index in invalid_normals.size():
		invalid_normals[index] = Vector3.UP if index < 32 else Vector3.DOWN
	strip.set_meta("lighting_surface_normals", invalid_normals)
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("opposing midpoint normals cannot create a collapsed attachment", vfx._spills.is_empty())
	strip.remove_meta("lighting_surface_normals")
	var excessive_line := PackedVector3Array()
	for index in 193: excessive_line.append(Vector3(float(index) * 0.01, 0, 0))
	strip.set_meta("lighting_centerline", excessive_line)
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("internal station limit remains bounded at 192", vfx._spills.is_empty())
	vfx.dispose()
	actor.free()


func _test_invalid_mounts(stage: Node3D) -> void:
	var actor := Node3D.new()
	actor.name = "InvalidStrips"
	stage.add_child(actor)
	var kit := Node3D.new()
	kit.name = "NightKit"
	actor.add_child(kit)
	var line := PackedVector3Array([Vector3.ZERO, Vector3.RIGHT])
	var strip := _strip(kit, "strip_left", line, true)
	var vfx := Vfx.new()
	strip.set_meta("lighting_centerline", PackedVector3Array([Vector3.ZERO, Vector3(NAN, 0, 0)]))
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("nonfinite path skips allocation with a diagnostic", vfx._spills.is_empty() and not vfx.warnings().is_empty())
	strip.set_meta("lighting_centerline", line)
	strip.set_meta("lighting_face", Vector3.ZERO)
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("zero outward normal does not create an invalid light", vfx._spills.is_empty())
	strip.set_meta("lighting_face", Vector3.UP)
	strip.set_meta("lighting_width_m", NAN)
	vfx.configure(actor, kit, _profile(["strip_left"]))
	_check("nonfinite physical width does not create an invalid light", vfx._spills.is_empty())
	vfx.dispose()
	actor.free()


func _strip(kit: Node3D, node_name: String, line: PackedVector3Array, path_uv: bool,
		normals := PackedVector3Array()) -> MeshInstance3D:
	var strip := Lights.strip(node_name, line, Color.WHITE, Vector3.UP, path_uv, 0.015, normals)
	var material := ShaderMaterial.new()
	material.shader = RGB_STRIP
	material.set_shader_parameter("face_dir", Vector3.UP)
	material.set_shader_parameter("width_m", 0.015)
	material.set_shader_parameter("use_path_uv", path_uv)
	strip.set_surface_override_material(0, material)
	kit.add_child(strip)
	return strip


func _profile(enabled_zones: Array) -> Dictionary:
	var profile := Profile.preset("custom")
	profile.brightness = 1.0
	for zone: Dictionary in profile.zones:
		zone.enabled = zone.id in enabled_zones
		zone.brightness = 1.0
		zone.reactive = {"source": "none", "gain": 0.0}
		zone.pattern = {"id": "segments", "palette": ["#FF0000", "#00FF00", "#0000FF"],
			"period_ticks": 240, "phase_turns": 0.0, "floor": 1.0, "duty": 0.5, "reverse": false, "segments": 3}
	for effect: Dictionary in profile.effects:
		effect.enabled = false
	return profile


func _telemetry(distance := 0.0, exposure := 1.0) -> Dictionary:
	return {"distance_m": distance, "exposure": exposure, "effects_allowed": false}


func _outward_from(strip: MeshInstance3D, light: OmniLight3D, center: Vector3) -> bool:
	var basis := strip.global_transform.basis
	var offset := light.global_position - strip.global_transform * center
	# A true outward normal is perpendicular to both transformed plane tangents, even under shear.
	return offset.is_finite() and offset.length() > 0.0005 and offset.length() < 0.051 \
		and absf(offset.dot(basis * Vector3.RIGHT)) < 0.00001 \
		and absf(offset.dot(basis * Vector3.BACK)) < 0.00001 and offset.dot(basis * Vector3.UP) > 0.0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: _failures += 1
