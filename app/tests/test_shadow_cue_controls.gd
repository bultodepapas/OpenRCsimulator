## VQ-04b: V and saved cue precedence, plus detached projector source lifecycle.
extends SceneTree

const Main := preload("res://main.gd")
const Shadow := preload("res://render/shadow.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Projected := preload("res://render/projected_shadow.gd")
const Atmosphere := preload("res://render/atmosphere.gd")

var _checks := 0
var _failures := 0


class RaisedTerrain extends Node:
	var queries := 0

	func render_terrain_sample(_north: float, _east: float) -> PackedFloat64Array:
		queries += 1
		return PackedFloat64Array([2.0])


func _initialize() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("shadow cue controls: " + label)


func _select(technique: String, cue: String, quality: String = "current") -> void:
	ShadowSettings.apply({"shadow_technique": technique, "shadow_aircraft_cue": cue, "shadow_quality": quality})


func _press_v(flight: Node) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_V
	event.pressed = true
	flight._unhandled_input(event)


func _flight_modes() -> void:
	_select("auto", "sun")
	var flight := Main.new()
	flight.interactive_start = true
	flight._initialize_shadow_mode({})
	_check("interactive flight initializes from the saved cue", flight._shadow_mode == "sun")
	_press_v(flight)
	flight._sync_shadow_preference()
	_check("V selects vertical without the saved Sun overriding it", flight._shadow_mode == "vertical")
	_select("auto", "sun", "low")
	flight._sync_shadow_preference()
	_check("changing quality preserves the V selection", flight._shadow_mode == "vertical")
	_press_v(flight)
	_check("V then selects off", flight._shadow_mode == "off")
	_press_v(flight)
	_check("V cycles back to sun", flight._shadow_mode == "sun")
	_select("auto", "off", "low")
	flight._sync_shadow_preference()
	_check("a changed preference applies to the running flight", flight._shadow_mode == "off")
	_press_v(flight)
	flight._sync_shadow_preference()
	_check("V can enable the cue after a saved Off", flight._shadow_mode == "sun")
	_select("auto", "vertical", "low")
	flight._sync_shadow_preference()
	_check("selecting Vertical updates the local mode", flight._shadow_mode == "vertical")
	_select("auto", "auto", "low")
	flight._sync_shadow_preference()
	_check("selecting Automatic restores the default cue", flight._shadow_mode == "sun")
	flight.free()

	_select("auto", "off")
	var direct := Main.new()
	direct.interactive_start = false
	direct._initialize_shadow_mode({"shadow": "vertical"})
	_check("direct CLI starts with its explicit cue", direct._shadow_mode == "vertical")
	_select("auto", "sun")
	direct._sync_shadow_preference()
	_check("direct CLI ignores saved cue changes", direct._shadow_mode == "vertical")
	_press_v(direct)
	_check("V remains available after an explicit launch cue", direct._shadow_mode == "off")
	direct.free()
	var direct_default := Main.new()
	direct_default.interactive_start = false
	_select("auto", "off")
	direct_default._initialize_shadow_mode({})
	_check("direct launch without a cue ignores interactive preferences", direct_default._shadow_mode == "sun")
	direct_default.free()
	var explicit_interactive := Main.new()
	explicit_interactive.interactive_start = true
	explicit_interactive._initialize_shadow_mode({"shadow": "vertical"})
	_select("auto", "sun")
	explicit_interactive._sync_shadow_preference()
	_check("an explicit launch cue outranks interactive settings", explicit_interactive._shadow_mode == "vertical")
	explicit_interactive.free()


func _model(name: String) -> Node3D:
	var model := Node3D.new()
	model.name = name
	var geometry := MeshInstance3D.new()
	geometry.mesh = BoxMesh.new()
	model.add_child(geometry)
	return model


func _main_shadow_presentation() -> void:
	_select("auto", "sun")
	var host := Node3D.new()
	root.add_child(host)
	var model := _model("FlightAircraft")
	host.add_child(model)
	var carrier := Shadow.create(host)
	Shadow.bind_model(carrier, model)
	var projected: Node = carrier.get_node("ProjectedShadow")
	var receiver: MeshInstance3D = projected.get("receiver")
	var mask: ShaderMaterial = projected.get("mask_material")
	var flight := Main.new()
	flight.interactive_start = true
	flight._initialize_shadow_mode({})
	flight._airplane = {"root": model}
	flight._shadow = carrier
	var pose := {"basis": Basis.IDENTITY, "pos": Vector3(1, 3, 2)}
	var sun: Vector3 = flight._camera_light_direction(false)
	flight._update_aircraft_shadow(pose, false)
	_check("Main sends the current sun direction to the projected cue", receiver.visible
		and (mask.get_shader_parameter("light_direction") as Vector3).is_equal_approx(sun.normalized()))
	_press_v(flight)
	flight._update_aircraft_shadow(pose, false)
	_check("Main renders the Vertical cue selected by V", flight._shadow_mode == "vertical" and receiver.visible
		and mask.get_shader_parameter("light_direction") == Vector3.UP)
	_select("auto", "off")
	flight._update_aircraft_shadow(pose, false)
	_check("Main applies a changed Off preference", flight._shadow_mode == "off" and not receiver.visible)
	_press_v(flight)
	flight._update_aircraft_shadow(pose, false)
	_check("Main renders Sun when V follows saved Off", flight._shadow_mode == "sun" and receiver.visible
		and (mask.get_shader_parameter("light_direction") as Vector3).is_equal_approx(sun.normalized()))
	flight.free()
	host.free()


## SA-06/SA-09: one Vertical-strength rule for Home and flight, and the bounded Sun direction in fixed time.
func _cue_rules() -> void:
	_select("auto", "vertical")
	_check("SA-09: the saved Vertical aid keeps full strength without celestial light", Shadow.cue_strength("auto", 0.0) == 1.0)
	_select("auto", "sun")
	_check("SA-09: Sun follows the celestial strength", Shadow.cue_strength("auto", 0.4) == 0.4
		and Shadow.cue_strength("sun", 0.0) == 0.0)
	_check("SA-09: a flight-local Vertical overrides a saved Sun", Shadow.cue_strength("vertical", 0.0) == 1.0)
	var host := Node3D.new()
	root.add_child(host)
	var model := _model("LowSunAircraft")
	host.add_child(model)
	var carrier := Shadow.create(host)
	Shadow.bind_model(carrier, model)
	var projected: Node = carrier.get_node("ProjectedShadow")
	var receiver: MeshInstance3D = projected.get("receiver")
	var mask: ShaderMaterial = projected.get("mask_material")
	var flight := Main.new()
	flight.interactive_start = true
	flight._initialize_shadow_mode({})
	flight._airplane = {"root": model}
	flight._shadow = carrier
	flight._lighting = Atmosphere.parameters().merged({"sun_elevation_deg": 2.0, "sun_azimuth_deg": 250.0, "shadow_strength": 1.0}, true) # as a real snapshot, it carries the cloud deck
	var pose := {"basis": Basis.IDENTITY, "pos": Vector3(1, 3, 2)}
	var returned: Vector3 = flight._camera_light_direction(true)
	flight._update_aircraft_shadow(pose, true)
	var bounded := Atmosphere.shadow_direction(flight._lighting)
	_check("SA-06: a fixed 2° sun projects the cue along the field cues' bounded direction",
		(mask.get_shader_parameter("light_direction") as Vector3).is_equal_approx(bounded.normalized())
		and bounded.y >= sin(deg_to_rad(Atmosphere.SHADOW_MIN_ELEVATION_DEG)) - 1e-6)
	_check("SA-06: the camera keeps the raw fixed-time sun", returned.is_equal_approx(Atmosphere.sun_direction(flight._lighting)))
	flight._lighting.shadow_strength = 0.0
	flight._update_aircraft_shadow(pose, true)
	_check("SA-09: a Sun cue disappears without celestial light", not flight._shadow.visible)
	_select("auto", "vertical")
	flight._update_aircraft_shadow(pose, true)
	_check("SA-09: the Vertical aid stays visible without celestial light, as in Home",
		flight._shadow_mode == "vertical" and flight._shadow.visible and receiver.visible)
	flight.free()
	host.free()


func _projector_lifecycle() -> void:
	_select("auto", "off")
	var host := Node3D.new()
	root.add_child(host)
	var model := _model("Aircraft")
	host.add_child(model)
	var carrier := Shadow.create(host)
	Shadow.bind_model(carrier, model)
	_check("saved Off defers projector allocation", carrier.get_node_or_null("ProjectedShadow") == null)
	var sun := Vector3(0.4, 0.8, -0.3).normalized()
	Shadow.update(carrier, Basis.IDENTITY, Vector3(1, 3, 2), 2.0, 2.0, sun, 1.0, "sun")
	var projected: Node = carrier.get_node("ProjectedShadow")
	var receiver: MeshInstance3D = projected.get("receiver")
	var viewport: SubViewport = projected.get("viewport")
	var mask: ShaderMaterial = projected.get("mask_material")
	_check("a flight-local Sun cue overrides saved Off", receiver.visible
		and (mask.get_shader_parameter("light_direction") as Vector3).is_equal_approx(sun))
	Shadow.update(carrier, Basis.IDENTITY, Vector3(1, 3, 2), 2.0, 2.0, sun, 1.0, "vertical")
	_check("flight-local Vertical points straight up", receiver.visible and mask.get_shader_parameter("light_direction") == Vector3.UP)
	_select("auto", "off", "low")
	_check("settings replay retains the flight-local Vertical override", receiver.visible
		and mask.get_shader_parameter("light_direction") == Vector3.UP)
	Shadow.update(carrier, Basis.IDENTITY, Vector3(1, 3, 2), 2.0, 2.0, sun, 1.0, "off")
	_select("auto", "sun", "low")
	_check("flight-local Off remains off through a policy change", not receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	Shadow.update(carrier, Basis.IDENTITY, Vector3(1, 3, 2), 2.0, 2.0, sun, 1.0, "sun")
	_select("native", "sun", "low")
	_check("Native suppresses even an explicit flight-local cue", not receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	_select("off", "sun", "low")
	_check("master Off also suppresses the flight-local cue", not receiver.visible)
	_select("projected", "off", "low")
	_check("projected route restores the same flight-local cue", receiver.visible
		and (mask.get_shader_parameter("light_direction") as Vector3).is_equal_approx(sun))

	host.remove_child(model)
	_check("detaching a source immediately hides its projector", not receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED
		and not bool(projected.get("_last_request")[3]))
	_select("projected", "off", "high")
	model.visible = false
	model.visible = true
	_check("policy and visibility changes cannot revive a detached source", not receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED
		and not bool(projected.get("_last_request")[3]))
	host.add_child(model)
	_check("reattaching a source restores the still-requested cue", receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
	carrier.visible = false
	host.remove_child(model)
	host.add_child(model)
	_check("source reattachment does not revive a hidden carrier", not receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	carrier.visible = true
	_check("showing the carrier restores its cue", receiver.visible)
	host.remove_child(model)
	_select("native", "sun", "high")
	host.add_child(model)
	_check("reattaching during Native mode does not revive projection", not receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	_select("projected", "sun", "high")
	_check("projection returns when the global route permits it again", receiver.visible)
	model.free()
	_select("auto", "sun")
	_check("a freed source cannot be revived by a policy update", not receiver.visible
		and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	host.free()

	var detached := Node3D.new()
	var detached_model := _model("DetachedAircraft")
	detached.add_child(detached_model)
	var detached_carrier := Shadow.create(detached)
	Shadow.bind_model(detached_carrier, detached_model)
	var detached_projected: Node = detached_carrier.get_node("ProjectedShadow")
	Shadow.update(detached_carrier, Basis.IDENTITY, Vector3(0, 2, 0), 2.0, 2.0, sun, 1.0, "sun")
	_check("detached construction still accepts a valid source", (detached_projected.get("receiver") as MeshInstance3D).visible)
	root.add_child(detached)
	_check("a constructed projector stays visible when its scene enters the tree", (detached_projected.get("receiver") as MeshInstance3D).visible)
	detached.free()


func _standalone_projector_entry() -> void:
	# No carrier/field owner can repair this fixture's pose or visibility for it.
	var host := Node3D.new()
	var branch := Node3D.new()
	branch.position = Vector3(9.0, 4.0, -3.0)
	branch.rotation.y = 0.7
	branch.scale = Vector3(1.4, 0.8, 1.1)
	host.add_child(branch)
	var model := _model("StandaloneSource")
	model.position = Vector3(2.0, 1.0, -1.0)
	branch.add_child(model)
	var projected := Projected.new()
	host.add_child(projected)
	projected.setup(model, Projected.collect(model))
	var sun := Vector3(0.4, 0.8, -0.3).normalized()
	projected.refresh(2.0, sun, 0.4, true)
	root.add_child(host)
	_check_projector_pose("first entry", projected, model, sun)
	root.remove_child(host)
	_check("whole subtree exit disables its projector", not projected.receiver.visible
		and projected.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	host.position = Vector3(-5.0, 2.0, 8.0)
	host.rotation.y = -0.3
	root.add_child(host)
	_check_projector_pose("whole subtree reentry", projected, model, sun)
	root.remove_child(host)
	branch.visible = false
	root.add_child(host)
	_check("hidden ancestor survives whole subtree reentry", not projected.receiver.visible
		and projected.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	branch.visible = true
	_check("showing the ancestor restores the requested projection", projected.receiver.visible)
	host.free()

	var hidden_host := Node3D.new()
	var hidden_branch := Node3D.new()
	hidden_branch.visible = false
	hidden_host.add_child(hidden_branch)
	var hidden_model := _model("InitiallyHiddenSource")
	hidden_branch.add_child(hidden_model)
	var hidden_projected := Projected.new()
	hidden_host.add_child(hidden_projected)
	hidden_projected.setup(hidden_model, Projected.collect(hidden_model))
	hidden_projected.refresh(1.0, sun, 0.4, true)
	root.add_child(hidden_host)
	_check("first entry respects a hidden source ancestor", not hidden_projected.receiver.visible
		and hidden_projected.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	hidden_host.free()

	var late_host := Node3D.new()
	root.add_child(late_host)
	var late_model := _model("LateSource")
	late_model.position = Vector3(-7.0, 3.0, 4.0)
	var late_projected := Projected.new()
	late_host.add_child(late_projected)
	late_projected.setup(late_model, Projected.collect(late_model))
	late_projected.refresh(3.0, sun, 0.4, true)
	_check("a live projector waits for its source's first entry", not late_projected.receiver.visible)
	late_host.add_child(late_model)
	_check_projector_pose("late source first entry", late_projected, late_model, sun)
	late_host.free()


func _check_projector_pose(label: String, projected: Node, model: Node3D, sun: Vector3) -> void:
	# The symmetric box is centered on the source. Intersect its center ray with
	# the receiver plane independently of the projector's framing helper.
	var center := model.global_position
	var expected := center - sun * ((center.y - Projected.HEIGHT) / sun.y)
	_check(label + " restores a visible projection", projected.receiver.visible
		and projected.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
	_check(label + " uses the global source origin", projected.receiver.global_position.distance_to(expected) < 0.0001)
	var actual: Basis = projected.mask_material.get_shader_parameter("aircraft_basis")
	_check(label + " uses the global source basis", actual.is_equal_approx(model.global_basis))


## SA-02: in Auto a casting native sun owns the aircraft's ground shadow; the Sun cue fills only its fade band.
func _native_handoff() -> void:
	_select("auto", "sun")
	var host := Node3D.new()
	root.add_child(host)
	var camera := Camera3D.new()
	camera.far = 5000.0
	host.add_child(camera)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.directional_shadow_max_distance = 300.0
	sun.directional_shadow_fade_start = 0.8
	host.add_child(sun)
	ShadowSettings.apply_sun(sun, true)
	var model := _model("HandoffAircraft")
	host.add_child(model)
	var carrier := Shadow.create(host)
	Shadow.bind_model(carrier, model)
	var receiver: MeshInstance3D = carrier.get_node("ProjectedShadow").get("receiver")
	var material := carrier.material_override as StandardMaterial3D
	var cue_alpha := func(depth: float, cue: String) -> float:
		Shadow.update(carrier, Basis.IDENTITY, Vector3(0, 3, -depth), 1.0, 1.0, Vector3.UP, 1.0, cue)
		return material.albedo_color.a
	var full := Shadow.alpha(3.0)
	_check("SA-02: Auto suppresses the Sun cue where the native sun draws the shadow", sun.shadow_enabled
		and cue_alpha.call(20.0, "sun") == 0.0 and not receiver.visible)
	# At 45 degrees this footprint centres near 239 m. A two-metre bank
	# reaches into the native fade, while the normal field relief cannot.
	var slant := Vector3(0, 1, 1).normalized()
	var approach := Vector3(0, 3, -236)
	_check("known field relief can skip the query inside native coverage",
		Shadow.native_covers_ground(host, Basis.IDENTITY, approach, 1, 1, slant, 0.007))
	_check("a possible bank crossing the fade keeps the terrain query",
		not Shadow.native_covers_ground(host, Basis.IDENTITY, approach, 1, 1, slant, 2.0))
	var band: float = cue_alpha.call(270.0, "sun")
	# The engine fades by view depth at the receiving point: the footprint centre, not the aircraft.
	var depth := -carrier.global_position.z
	_check("SA-02: the cue complements the engine's fade band", absf(depth - 270.0) < 1.0
		and is_equal_approx(band, full * smoothstep(240.0, 300.0, depth)) and band > 0.0 and band < full
		and receiver.visible)
	_check("SA-02: beyond native range the cue owns the shadow", is_equal_approx(cue_alpha.call(400.0, "sun"), full))
	_check("SA-02: the Vertical aid is not handed off", is_equal_approx(cue_alpha.call(20.0, "vertical"), full)
		and receiver.visible)
	sun.light_energy = 0.0
	_check("SA-02: a sun without energy casts nothing, so the cue stays", is_equal_approx(cue_alpha.call(20.0, "sun"), full))
	sun.light_energy = 1.0
	camera.far = 200.0
	_check("SA-02: a nearer camera far plane ends the native range first", is_equal_approx(cue_alpha.call(250.0, "sun"), full))
	camera.far = 5000.0
	_select("projected", "sun")
	_check("SA-02: Projected keeps the full cue near the camera", not sun.shadow_enabled
		and is_equal_approx(cue_alpha.call(20.0, "sun"), full))
	ShadowSettings.apply_sun(sun, false)
	_select("auto", "sun")
	_check("SA-02: a vetoed sun (night, source off) leaves the cue to the projector", not sun.shadow_enabled
		and is_equal_approx(cue_alpha.call(20.0, "sun"), full))
	host.free()


func _first_fade_frame() -> void:
	_select("auto", "sun")
	var host := Node3D.new()
	root.add_child(host)
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.directional_shadow_max_distance = 300.0
	sun.directional_shadow_fade_start = 0.8
	host.add_child(sun)
	ShadowSettings.apply_sun(sun, true)
	var model := _model("IncomingAircraft")
	host.add_child(model)
	var flight := Main.new()
	var terrain := RaisedTerrain.new()
	flight.session = terrain
	flight._initialize_shadow_mode({})
	flight._airplane = {"root": model}
	flight._shadow = Shadow.create(host)
	Shadow.bind_model(flight._shadow, model)
	flight._lighting = Atmosphere.parameters().merged({"sun_elevation_deg": 90.0, "sun_azimuth_deg": 0.0, "shadow_strength": 1.0}, true) # as a real snapshot, it carries the cloud deck
	var receiver: MeshInstance3D = flight._shadow.get_node("ProjectedShadow").receiver
	for depth in [100.0, 270.0]:
		model.position = Vector3(0, 5, -depth)
		flight._update_aircraft_shadow({"basis": Basis.IDENTITY, "pos": model.position}, true)
		if depth == 100.0:
			_check("native owns the approach before fade", not receiver.visible)
	_check("first fade frame uses the current elevated terrain", receiver.visible
		and is_equal_approx(receiver.global_position.y, 2.0 + Projected.HEIGHT))
	var before := terrain.queries
	_select("off", "sun")
	flight._update_aircraft_shadow({"basis": Basis.IDENTITY, "pos": model.position}, true)
	_check("Off skips terrain and projected work", terrain.queries == before and not receiver.visible)
	flight.free()
	terrain.free()
	host.free()


func _run() -> void:
	_flight_modes()
	_main_shadow_presentation()
	_cue_rules()
	_native_handoff()
	_first_fade_frame()
	_projector_lifecycle()
	_standalone_projector_entry()
	_select("auto", "auto")
	await process_frame
	print("Shadow cue controls: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
