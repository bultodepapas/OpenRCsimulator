extends SceneTree

# CR-22c-R2: cached shadows survive pooled wreck lifecycle changes.
const RotorWreck = preload("res://render/rotor/heli_wreck.gd")
const WreckScript = preload("res://render/crash/wreck.gd")
const ShadowSettings = preload("res://render/shadow_settings.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var wreck := WreckScript.new()
	root.add_child(wreck)
	await process_frame
	var body: RigidBody3D = wreck._bodies[0]
	var shape: BoxShape3D = wreck._shape_nodes[0].shape as BoxShape3D
	var shadow: MeshInstance3D = wreck._shadows[0]
	var material: ShaderMaterial = wreck._shadow_materials[0]

	body.freeze = true
	body.visible = true
	body.global_transform = Transform3D(Basis.IDENTITY, Vector3(2.0, 2.0, -3.0))
	wreck._update_contact_shadow(0)
	_check("first visible body projects a floor shadow", shadow.visible and is_equal_approx(shadow.global_position.y, 0.012))
	_check("projection caches exact body transform and box size",
		wreck._shadow_cache_valid[0] == 1
		and wreck._shadow_cache_transforms[0] == body.global_transform
		and wreck._shadow_cache_shape_sizes[0] == shape.size)
	var first_shadow_transform := shadow.global_transform
	var first_opacity: float = float(material.get_shader_parameter("opacity"))
	wreck._update_contact_shadow(0)
	_check("unchanged inputs retain the same projected shadow output",
		shadow.global_transform == first_shadow_transform
		and float(material.get_shader_parameter("opacity")) == first_opacity)

	# A frozen body can still be teleported by a reset/release or editor-side reposition.
	var teleported := Transform3D(Basis.from_euler(Vector3(0.0, 0.25, 0.0)), Vector3(4.0, 1.5, 6.0))
	body.sleeping = true
	body.global_transform = teleported
	wreck._update_contact_shadow(0)
	_check("sleeping frozen teleport refreshes the shadow",
		wreck._shadow_cache_transforms[0] == body.global_transform
		and shadow.global_position.is_equal_approx(Vector3(4.0, 0.012, 6.0)))

	var before_size := shape.size
	var before_width := shadow.global_transform.basis.get_scale().x
	shape.size += Vector3(0.5, 0.0, 0.0)
	wreck._update_contact_shadow(0)
	_check("box size change refreshes the projection",
		wreck._shadow_cache_shape_sizes[0] == shape.size
		and shadow.global_transform.basis.get_scale().x > before_width)
	shape.size = before_size
	wreck._update_contact_shadow(0)

	wreck.global_transform = Transform3D(Basis.IDENTITY, Vector3(8.0, 0.0, -4.0))
	var world_body_transform: Transform3D = body.global_transform
	wreck._update_contact_shadow(0)
	_check("root transform changes are seen through body global transform",
		wreck._shadow_cache_transforms[0] == world_body_transform
		and shadow.global_position.is_equal_approx(Vector3(world_body_transform.origin.x, 0.012, world_body_transform.origin.z)))

	body.visible = false
	wreck._update_contact_shadow(0)
	_check("hidden body hides its shadow and invalidates its cache",
		not shadow.visible and wreck._shadow_cache_valid[0] == 0)
	# Re-showing the slot must project again even if its transform is unchanged.
	body.visible = true
	wreck._update_contact_shadow(0)
	_check("re-shown body repopulates the cache", shadow.visible and wreck._shadow_cache_valid[0] == 1)

	# SA-20: the planes follow celestial strength and yield to a casting native sun near the camera.
	var base_opacity: float = float(material.get_shader_parameter("opacity"))
	wreck._started = true
	var strength := [0.0]
	wreck.shadow_strength_provider = func() -> float: return strength[0]
	wreck._refresh_shadow_light()
	_check("SA-20: no celestial light, no wreck shadow", not shadow.visible
		and float(material.get_shader_parameter("opacity")) == 0.0)
	strength[0] = 0.5
	wreck._refresh_shadow_light()
	_check("SA-20: the plane follows the celestial strength", shadow.visible
		and is_equal_approx(float(material.get_shader_parameter("opacity")), base_opacity * 0.5))
	var camera := Camera3D.new()
	camera.far = 5000.0
	root.add_child(camera)
	camera.current = true
	camera.global_position = shadow.global_position + Vector3(0, 2, 10)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	ShadowSettings.apply({})
	ShadowSettings.apply_sun(sun, true)
	wreck._refresh_shadow_light()
	_check("SA-20: Auto leaves the near wreck shadow to the casting native sun", sun.shadow_enabled and not shadow.visible)
	ShadowSettings.apply({"shadow_technique": "projected"})
	wreck._refresh_shadow_light()
	_check("SA-20: Projected draws it again", shadow.visible
		and is_equal_approx(float(material.get_shader_parameter("opacity")), base_opacity * 0.5))
	wreck._update_contact_shadow(0)
	_check("SA-20: a cached projection keeps the light share", is_equal_approx(
		float(material.get_shader_parameter("opacity")), base_opacity * 0.5))
	ShadowSettings.apply({})
	sun.free()
	camera.free()
	wreck._started = false

	wreck.reset()
	_check("reset hides every pooled shadow and clears every cache slot", _pool_shadow_cache_clear(wreck))

	# prepare() must also invalidate a fresh projection while rebuilding pool shapes.
	body.visible = true
	wreck._update_contact_shadow(0)
	var airplane := Node3D.new()
	root.add_child(airplane)
	await process_frame
	var prepared: bool = wreck.prepare(airplane)
	_check("empty test airframe prepares", prepared)
	_check("prepare leaves shadows hidden and cache invalid", _pool_shadow_cache_clear(wreck))

	_check_rotor_shadow()
	print("%d checks, %d failures" % [checks, failures])
	wreck.free()
	airplane.free()
	quit(1 if failures else 0)


func _check_rotor_shadow() -> void:
	var wreck := RotorWreck.new()
	root.add_child(wreck)
	var body := wreck._bodies[0]
	var box := wreck._shape_nodes[0]
	var shadow := wreck._shadows[0]
	body.freeze = true
	body.visible = true
	body.global_position = Vector3.UP
	wreck._update_contact_shadow(0)
	var before := shadow.global_position
	box.position.x += 0.5
	wreck._update_contact_shadow(0)
	_check("rotor projection follows an offset box on a stationary body",
		wreck._shadow_cache_valid[0] == 1 and wreck._shadow_cache_transforms[0] == box.global_transform
		and shadow.global_position.is_equal_approx(before + Vector3.RIGHT * 0.5))
	wreck._set_local_ground_plane(Vector3.UP * 0.1, Vector3.UP)
	wreck._update_contact_shadow(0)
	_check("changing ground invalidates a stationary rotor projection", is_equal_approx(shadow.global_position.y, 0.112))
	var normal := Vector3(0.1, 1.0, 0.2).normalized()
	wreck._set_local_ground_plane(Vector3.ZERO, normal)
	wreck._update_contact_shadow(0)
	_check("rotor shadow follows a new slope", is_equal_approx(shadow.global_position.dot(normal), 0.012))
	body.visible = false
	wreck._update_contact_shadow(0)
	_check("hidden rotor debris drops its shadow cache", not shadow.visible and wreck._shadow_cache_valid[0] == 0)
	wreck.free()


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print(("ok " if passed else "FAIL ") + label)


func _pool_shadow_cache_clear(wreck: Node) -> bool:
	for shadow: MeshInstance3D in wreck._shadows:
		if shadow.visible:
			return false
	for valid in wreck._shadow_cache_valid:
		if int(valid) != 0:
			return false
	return true
