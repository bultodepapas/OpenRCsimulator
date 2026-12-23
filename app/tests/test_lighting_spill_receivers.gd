extends SceneTree
## FW-RGB-17D.1: measure direct spill on an exposed and an occluded opaque receiver.

const FieldLights := preload("res://render/world/field_lights.gd")
const Lights := preload("res://render/world/aircraft_lights.gd")
const Vfx := preload("res://render/lighting/lighting_vfx.gd")
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Clock := preload("res://render/shader_clock.gd")
const Exposure := preload("res://render/world/exposure.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
const SIZE := Vector2i(1920, 1080)
const EXPOSED := Vector3(-0.30, 0.0, 0.0)
const BLOCKED := Vector3(0.30, 0.0, 0.0)
## Lamps are read at a night exposure: by day their real light is far below the 8-bit readback.
const NIGHT_EXPOSURE := 1000.0
const TELEMETRY := {"effects_allowed": false, "distance_m": 0.0, "exposure": NIGHT_EXPOSURE}
const SIGNAL_MIN := 0.01 # linear blue, above the noise floor of the 8-bit readback
const MAX_LEAK_FRACTION := 0.05 # FW-RGB-17D.1 acceptance criterion

var _viewport: SubViewport
var _camera: Camera3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("Aircraft spill receiver pixels SKIPPED: native rendering required at 1920x1080.")
		quit(0)
		return
	Clock.register()
	Exposure.set_value(NIGHT_EXPOSURE)
	Policy.apply({"aircraft_lighting_quality": "standard"})
	ShadowSettings.apply({"shadow_technique": "native"})
	_create_scene()
	var actor := Node3D.new()
	_viewport.add_child(actor)
	var kit := Node3D.new()
	kit.name = "NightKit"
	actor.add_child(kit)
	var path := PackedVector3Array([Vector3(0, 0.18, -0.05), Vector3(0, 0.18, 0.05)])
	var strip := Lights.strip("strip_left", path, Color.BLUE, Vector3.UP, true)
	kit.add_child(strip)
	var profile := {"brightness": 1.0, "zones": [{"id": "strip_left", "enabled": true, "brightness": 1.0,
		"pattern": {"id": "steady", "palette": ["#0000FF"]}}], "sequence": [], "effects": []}
	var vfx := Vfx.new()
	var configured: Dictionary = vfx.configure(actor, kit, profile)
	var spill := strip.get_node_or_null("strip_spill_left") as OmniLight3D
	_check("actual strip creates its budgeted light", bool(configured.ok) and spill != null)
	if spill != null:
		vfx.set_mode("off")
		vfx.advance(0.0, TELEMETRY)
		var dark := await _measure()
		vfx.set_mode("all")
		var high_increment := Vector2.ZERO
		var supports_shadow := RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"]
		for quality: String in ["low", "standard", "high"]:
			Policy.apply({"aircraft_lighting_quality": quality})
			vfx.advance(0.0, TELEMETRY)
			var grant := int(vfx.budget_info().scene_grant.spill_lights)
			_check(quality + " scene grant", grant == (0 if quality == "low" else 1))
			_check(quality + " native local shadow policy", spill.shadow_enabled == (quality == "high" and supports_shadow))
			var increment := (await _measure()) - dark
			_report(quality, spill.shadow_enabled, increment)
			if quality == "low":
				_check("low quality adds no light to either receiver", increment.abs().length() < 0.001)
			else:
				_check(quality + " has a resolved blue increment on the exposed receiver", increment.x > SIGNAL_MIN)
				if quality == "high":
					high_increment = increment
					if supports_shadow:
						_check(quality + " suppresses direct light behind the opaque barrier",
							increment.y <= MAX_LEAK_FRACTION * increment.x)
					else:
						_check("fallback retains the matched shadowless receiver response",
							absf(increment.x - increment.y) <= 0.10 * increment.x)

		# Turn off native shadows while the same High source remains granted.
		# Both receivers must now respond equally at the original camera pose.
		ShadowSettings.apply({"shadow_technique": "off"})
		vfx.advance(0.0, TELEMETRY)
		_check("disabling native shadows preserves High light without shadow work", spill.visible and not spill.shadow_enabled)
		var unshadowed := (await _measure()) - dark
		_report("unshadowed control", false, unshadowed)
		_check("the two receivers have matched positive response without occlusion",
			unshadowed.x > SIGNAL_MIN and absf(unshadowed.y - unshadowed.x) <= 0.10 * unshadowed.x)
		_check("High retains exposed illumination", high_increment.x > SIGNAL_MIN
			and absf(high_increment.x - unshadowed.x) <= 0.10 * unshadowed.x)
	vfx.dispose()
	actor.free()
	await _check_fitted_navigation()
	await _check_landing_beam()
	_viewport.free()
	await process_frame
	print("Aircraft spill receiver pixels: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_fitted_navigation() -> void:
	Policy.apply({"aircraft_lighting_quality": "standard"})
	# Behind the lower tape's emitting plane, outside the wing silhouette.
	# Tilt this patch toward the strip so a front/back reversal cannot pass by backface rejection.
	var back_point := Vector3(-0.09, 0.22, -0.12)
	var back_paint := StandardMaterial3D.new()
	back_paint.roughness = 1.0
	var target := MeshInstance3D.new()
	var patch := QuadMesh.new()
	patch.size = Vector2(0.05, 0.05)
	patch.material = back_paint
	target.mesh = patch
	_viewport.add_child(target)
	target.position = back_point
	target.basis = Basis.looking_at(Vector3(0, 0.35, 1).normalized(), Vector3.UP, true)
	var aircraft := Node3D.new()
	aircraft.position = Vector3(0, 0.12, 0)
	_viewport.add_child(aircraft)
	var wing := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(0.34, 0.04, 0.16)
	wing.mesh = slab
	aircraft.add_child(wing)
	var profile := Profile.preset("custom")
	profile.version = 2
	profile["installation"] = "fitted"
	profile.brightness = 1.0
	for zone: Dictionary in profile.zones:
		zone.enabled = zone.id in ["strip_left", "nav_left", "nav_right"]
		if zone.enabled:
			zone.pattern.id = "steady"
			zone.pattern.palette = [{"strip_left": "#0000FF", "nav_left": "#FF1208", "nav_right": "#10FF20"}[zone.id]]
			zone.brightness = 0.3 if zone.id == "strip_left" else 1.0
			zone.reactive = {"source": "none", "gain": 0.0}
	var rig := Rig.new()
	var configured := rig.configure(aircraft, profile)
	_check("removable navigation kit fits a measured wing", configured.ok)
	rig.set_mode("off")
	rig.advance(0.5, TELEMETRY)
	var dark := await _read_image()
	rig.set_mode("nav")
	rig.advance(0.5, TELEMETRY)
	var lit := await _read_image()
	if dark != null and lit != null:
		# Both regions lie on the neutral floor beyond the slab, outside both visible lenses.
		var port := _rgb(lit, EXPOSED) - _rgb(dark, EXPOSED)
		var starboard := _rgb(lit, BLOCKED) - _rgb(dark, BLOCKED)
		print(JSON.stringify({"mode": "fitted navigation", "port_delta_linear": [port.x, port.y, port.z],
			"starboard_delta_linear": [starboard.x, starboard.y, starboard.z]}))
		_check("port receiver gains red in the same frame as starboard gains green", port.x > SIGNAL_MIN and starboard.y > SIGNAL_MIN)
		_check("each receiver separates its own lens color", port.x > 4.0 * maxf(port.y, port.z) and starboard.y > 4.0 * maxf(starboard.x, starboard.z))
	rig.set_mode("all")
	rig.advance(0.5, TELEMETRY)
	var all := await _read_image()
	var tape_point := Vector3(-0.09, 0.0, 0.12)
	if dark != null and all != null:
		var port := _rgb(all, EXPOSED) - _rgb(dark, EXPOSED)
		var starboard := _rgb(all, BLOCKED) - _rgb(dark, BLOCKED)
		var tape := _rgb(all, tape_point) - _rgb(dark, tape_point)
		var behind := _rgb(all, back_point) - _rgb(dark, back_point)
		print(JSON.stringify({"mode": "fitted all", "linear_rgb": [[port.x, port.y, port.z], [starboard.x, starboard.y, starboard.z], [tape.x, tape.y, tape.z]]}))
		_check("Standard simultaneously grants three real sources in ALL", rig.budget_info().vfx.scene_grant.spill_lights == 3)
		_check("the three exposed receivers simultaneously gain red, green and blue",
			port.x > maxf(SIGNAL_MIN, maxf(port.y, port.z)) and starboard.y > maxf(SIGNAL_MIN, maxf(starboard.x, starboard.z))
			and tape.z > maxf(SIGNAL_MIN, 4.0 * maxf(tape.x, tape.y)))
		_check("fitted tape excludes its rear hemisphere on Standard", behind.z < 0.01 * tape.z)
		var tape_spot := rig.get_kit().get_node_or_null("strip_left/strip_spill_left") as SpotLight3D
		_check("lower tape owns a directional source", tape_spot != null)
		if tape_spot != null:
			tape_spot.look_at(back_point)
			var reversed := await _read_image()
			_check("turning the cone toward the rear control lights that same material", reversed != null
				and (_rgb(reversed, back_point) - _rgb(dark, back_point)).z > SIGNAL_MIN)
	for zone: Dictionary in profile.zones:
		zone.enabled = zone.id == "strobe_left"
		if zone.enabled:
			zone.brightness = 1.0
			zone.pattern.id = "steady"
			zone.pattern.palette = ["#FF2920"]
	configured = rig.configure(aircraft, profile)
	_check("fit accepts a separate red strobe with navigation off", configured.ok)
	rig.set_mode("nav")
	rig.advance(0.5, TELEMETRY)
	var between := await _read_image()
	rig.advance(1.01, TELEMETRY)
	var pulse := await _read_image()
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": true})
	rig.advance(1.5, TELEMETRY)
	var held := await _read_image()
	if between != null and pulse != null and held != null:
		var flash_delta := _rgb(pulse, EXPOSED) - _rgb(between, EXPOSED)
		var held_delta := _rgb(held, EXPOSED) - _rgb(between, EXPOSED)
		_check("a real receiver gains the strobe's red channel only on the pulse", flash_delta.x > SIGNAL_MIN and flash_delta.x > 4.0 * maxf(flash_delta.y, flash_delta.z))
		_check("reduced flashes holds that same red illumination between pulses", held_delta.distance_to(flash_delta) < 0.01 * flash_delta.x)
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": false})
	rig.dispose()
	rig.free()
	aircraft.free()


## The aircraft moves around the same matte patch. The camera and receiver normal stay fixed.
func _check_landing_beam() -> void:
	var env := _viewport.find_world_3d().environment
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.tonemap_exposure = 1.0
	Exposure.set_value(1.0)
	var aircraft := Node3D.new()
	_viewport.add_child(aircraft)
	aircraft.set_meta("light_anchors", {"landing": {"position": Vector3.ZERO}})
	var kit := Lights.attach(aircraft, {}, "none")
	var beam := kit.get_node("landing_light") as SpotLight3D
	Lights.set_mode(kit, "off")
	var dark := await _landing_red()
	Lights.set_mode(kit, "all")
	_place_beam(aircraft, beam, 0.25, 0.0)
	var near_red := (await _landing_red()) - dark
	_place_beam(aircraft, beam, 0.5, 0.0)
	var axial := (await _landing_red()) - dark
	_place_beam(aircraft, beam, 0.5, 8.0)
	var inner := (await _landing_red()) - dark
	_place_beam(aircraft, beam, 0.5, 18.0)
	var outside := (await _landing_red()) - dark
	var angular := FieldLights.angular_transport(cos(deg_to_rad(8.0)), 16.0, 1.0)
	_check("doubling landing-light distance retains one quarter of the receiver signal",
		near_red > 0.04 and near_red < 0.95 and absf(axial / maxf(near_red, 0.0001) - 0.25) < 0.025)
	_check("the landing beam fades inside its cone and extinguishes outside 16 degrees",
		absf(inner / maxf(axial, 0.0001) - angular) < 0.08 and absf(outside) < 0.001)

	# Lock a second exposure for the entire approach sweep, including its OFF reference.
	env.tonemap_exposure = 2048.0
	Lights.set_mode(kit, "off")
	var approach_dark := await _landing_red()
	Lights.set_mode(kit, "all")
	var samples := PackedFloat64Array()
	for distance: float in [10.0, 20.0, 40.0, 81.0]:
		_place_beam(aircraft, beam, distance, 0.0)
		samples.append((await _landing_red()) - approach_dark)
	var reference := FieldLights.radial_transport(10.0, 80.0, 2.0)
	for index in [1, 2]:
		var expected := FieldLights.radial_transport(10.0 * pow(2.0, index), 80.0, 2.0) / reference
		_check("approach receiver at %d m matches finite inverse-square transport" % (10 * (1 << index)),
			samples[0] > 0.04 and samples[0] < 0.95 and absf(samples[index] / maxf(samples[0], 0.0001) / expected - 1.0) < 0.10)
	_check("the approach beam extinguishes beyond its 80 m range", absf(samples[3]) < 0.001)
	kit.free()
	aircraft.set_meta("light_anchors", {"landing": {"position": Vector3.LEFT * 0.0465},
		"landing_right": {"position": Vector3.RIGHT * 0.0465}})
	kit = Lights.attach(aircraft, {}, "none")
	beam = kit.get_node("landing_light") as SpotLight3D
	_place_beam(aircraft, beam, 20.0, 0.0)
	var paired := (await _landing_red()) - approach_dark
	_check("paired factory apertures deliver the rated single-beam signal at 20 m",
		samples[1] > 0.01 and absf(paired / maxf(samples[1], 0.0001) - 1.0) < 0.10)
	print(JSON.stringify({"mode": "landing beam", "paired_red_20_m": paired, "renderer": RenderingServer.get_current_rendering_method(),
		"near_red": near_red, "axial_red": axial, "eight_deg_red": inner, "outside_red": outside,
		"approach_red_10_20_40_81_m": Array(samples)}))
	aircraft.free()


func _place_beam(aircraft: Node3D, beam: SpotLight3D, distance: float, angle_deg: float) -> void:
	# The source is always 30 degrees from the card normal and clear of the camera ray.
	var to_source := Vector3(-0.5, sqrt(0.75), 0.0)
	var axis := (-to_source).rotated(Vector3.BACK, deg_to_rad(angle_deg))
	aircraft.basis = Basis.looking_at(axis, Vector3.FORWARD) * beam.basis.inverse()
	aircraft.position = EXPOSED + distance * to_source


func _landing_red() -> float:
	var frame := await _read_image()
	return _rgb(frame, EXPOSED).x if frame != null else 0.0


func _create_scene() -> void:
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.own_world_3d = true
	_viewport.positional_shadow_atlas_size = 2048
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ViewportColor.configure(_viewport)
	root.add_child(_viewport)
	var lighting := Environment.new()
	lighting.background_mode = Environment.BG_COLOR
	lighting.background_color = Color.BLACK
	lighting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lighting.ambient_light_color = Color.WHITE
	lighting.ambient_light_energy = 0.025
	lighting.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	lighting.tonemap_exposure = NIGHT_EXPOSURE
	lighting.ambient_light_energy /= NIGHT_EXPOSURE
	var world := WorldEnvironment.new()
	world.environment = lighting
	_viewport.add_child(world)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.7, 0.7, 0.7)
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	_box(Vector3(0, -0.015, 0), Vector3(0.84, 0.03, 0.3), paint)
	# At x=0.15 the ray to BLOCKED is 94 mm above the receiver. This 180 mm
	# high, 8 mm thick barrier intercepts the ray and leaves the camera ray clear.
	_box(Vector3(0.15, 0.09, 0), Vector3(0.008, 0.18, 0.2), paint)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 0.56
	_camera.near = 0.01
	_viewport.add_child(_camera)
	_camera.look_at_from_position(Vector3(0, 1, 0), Vector3.ZERO, Vector3.FORWARD)
	_camera.current = true


func _box(position: Vector3, size_m: Vector3, paint: StandardMaterial3D) -> void:
	var geometry := BoxMesh.new()
	geometry.size = size_m
	geometry.material = paint
	var instance := MeshInstance3D.new()
	instance.mesh = geometry
	instance.position = position
	_viewport.add_child(instance)


func _measure() -> Vector2:
	var image := await _read_image()
	if image == null: return Vector2.ZERO
	return Vector2(_rgb(image, EXPOSED).z, _rgb(image, BLOCKED).z)


func _read_image() -> Image:
	for frame in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	if image == null or image.get_size() != SIZE:
		_check("read a complete 1080p image", false)
		return null
	return image


func _rgb(image: Image, point: Vector3) -> Vector3:
	var p := Vector2i(_camera.unproject_position(point))
	if not Rect2i(Vector2i.ZERO, SIZE).encloses(Rect2i(p - Vector2i(4, 4), Vector2i(9, 9))):
		_check("receiver lies inside the measured viewport", false)
		return Vector3.ZERO
	var total := Vector3.ZERO
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var pixel := image.get_pixel(p.x + dx, p.y + dy)
			if not _viewport.use_hdr_2d: pixel = pixel.srgb_to_linear()
			total += Vector3(pixel.r, pixel.g, pixel.b)
	return total / 81.0


func _report(mode: String, shadows: bool, increment: Vector2) -> void:
	print(JSON.stringify({"mode": mode, "shadows": shadows, "exposed_blue_delta": increment.x,
		"blocked_blue_delta": increment.y, "renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(), "adapter": RenderingServer.get_video_adapter_name()}))


func _check(label: String, ok: bool) -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label)
	if not ok: _failures += 1
