extends SceneTree
## VQ-RT-N1: lamp selection and stop distances for traced positional-light shadows, plus the controller's ownership
## guards (single owner, shadow-opacity proxy, yield hold) and its lane-engine call guard. Headless, no GPU: the
## engine methods exist only on the ray-tracing lane build.

const Lights := preload("res://render/ray_tracing/light_selection.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const Registry := preload("res://render/ray_tracing/scene_registry.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func run() -> void:
	_test_samples()
	_test_select()
	_test_stop_distance()
	_test_decoy()
	_test_sun_and_status()
	_test_single_owner()
	_test_yield_hold()
	_test_engine_guard()
	_test_scan()
	_test_pilot_station_stop()
	Controller._claim = null
	print("RT lights: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _test_samples() -> void:
	check("high quality traces 4 rays per light", Lights.light_samples(16) == 4 and Lights.light_samples(32) == 4)
	check("medium quality traces 2", Lights.light_samples(8) == 2 and Lights.light_samples(15) == 2)
	check("low quality traces 1", Lights.light_samples(4) == 1 and Lights.light_samples(1) == 1)


func _candidate(kind: int, position: Vector3, stop: float = 0.2, active := true) -> Dictionary:
	return {"kind": kind, "position": position, "stop": stop, "active": active}


func _test_select() -> void:
	var aircraft := Vector3(5, 2, 0)
	var picked := Lights.select([
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(10, 0, 0)),
		_candidate(Lights.Kind.SPILL, aircraft + Vector3(0.4, 0, 0), 0.1),
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(3, 0, 0)),
		_candidate(Lights.Kind.LANDING, aircraft + Vector3(0.5, 0, -0.2), 0.4),
		_candidate(Lights.Kind.LANDING, aircraft + Vector3(-0.3, 0, -0.2), 0.35),
	], aircraft)
	var kinds := picked.map(func(entry: Dictionary) -> int: return entry.kind)
	check("classes in priority order", kinds == [Lights.Kind.LANDING, Lights.Kind.LANDING, Lights.Kind.SPILL,
		Lights.Kind.FIELD, Lights.Kind.FIELD])
	check("nearest first within a class", picked[0].stop == 0.35 and is_equal_approx(picked[3].distance, 3.0))
	check("distance to the aircraft is reported", is_equal_approx(picked[4].distance, 10.0))
	var filtered := Lights.select([
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(0, 0, 60.5)),
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(0, 0, 59.5)),
		_candidate(Lights.Kind.LANDING, aircraft + Vector3(0, 0, 80)),
		_candidate(Lights.Kind.SPILL, aircraft, 0.1, false),
		_candidate(Lights.Kind.FIELD, Vector3(NAN, 0, 0)),
		{"kind": Lights.Kind.FIELD, "active": true},
	], aircraft)
	check("field lamps beyond 60 m, inactive and invalid lights are dropped",
		filtered.size() == 2 and filtered[0].kind == Lights.Kind.LANDING and is_equal_approx(filtered[1].distance, 59.5))
	var many: Array = []
	for index in 12:
		many.append(_candidate(Lights.Kind.FIELD, aircraft + Vector3(12 - index, 0, 0)))
	many.append(_candidate(Lights.Kind.LANDING, aircraft + Vector3(0, -0.1, 0), 0.4))
	var capped := Lights.select(many, aircraft)
	check("at most eight lights", capped.size() == Lights.MAX_LIGHTS)
	check("the cap keeps the aircraft's lamp and the nearest field lamps",
		capped[0].kind == Lights.Kind.LANDING and is_equal_approx(capped[7].distance, 7.0))
	var tie := Lights.select([_candidate(Lights.Kind.FIELD, aircraft + Vector3(2, 0, 0), 0.21),
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(-2, 0, 0), 0.22)], aircraft)
	check("equal distances keep the input order", tie[0].stop == 0.21 and tie[1].stop == 0.22)
	var packed := Lights.pack(picked)
	check("packed entries carry position and stop", packed.size() == 5
		and packed[0].is_equal_approx(Vector4(4.7, 2, -0.2, 0.35)))
	check("nothing selected packs to an empty list", Lights.pack(Lights.select([], aircraft)).is_empty())


func _test_stop_distance() -> void:
	var box := AABB(Vector3(-1, -0.3, -0.5), Vector3(2, 0.6, 1.2)) # z from -0.5 (nose) to 0.7
	check("exit along the beam axis", is_equal_approx(Lights.box_exit(Vector3(0, 0, -0.2), Vector3.FORWARD, box), 0.3))
	check("exit along a tilted axis", is_equal_approx(Lights.box_exit(Vector3.ZERO, Vector3(0, -1, -1), box), 0.3 * sqrt(2.0)))
	check("an omni light uses the nearest face", is_equal_approx(Lights.box_exit(Vector3(0.9, 0, 0), Vector3.ZERO, box), 0.1))
	check("outside the box there is no exit", Lights.box_exit(Vector3(0, 0, -0.6), Vector3.FORWARD, box) < 0.0)
	check("non-finite input has no exit", Lights.box_exit(Vector3(NAN, 0, 0), Vector3.FORWARD, box) < 0.0)
	check("inside: exit plus margin", is_equal_approx(Lights.carried_stop(Vector3(0, 0, -0.2), Vector3.FORWARD, box), 0.35))
	check("model scale converts to metres",
		is_equal_approx(Lights.carried_stop(Vector3(0, 0, -0.2), Vector3.FORWARD, box, 2.0), 0.65))
	check("clamped to the lamp's own housing",
		is_equal_approx(Lights.carried_stop(Vector3(0, 0, -0.49), Vector3.FORWARD, box), Lights.CARRIED_MIN_STOP_M))
	check("clamped to the longest stop", is_equal_approx(Lights.carried_stop(Vector3(0, 0, 0.6), Vector3.FORWARD,
		AABB(Vector3(-1, -1, -3), Vector3(2, 2, 4))), Lights.CARRIED_MAX_STOP_M))
	check("outside the box: the short stop", is_equal_approx(Lights.carried_stop(Vector3(0, 0, -0.8), Vector3.FORWARD, box),
		Lights.CARRIED_MIN_STOP_M))
	check("no bounds: the short stop", is_equal_approx(Lights.carried_stop(Vector3(0, 0, -0.2), Vector3.FORWARD,
		AABB(Vector3.ZERO, Vector3.ZERO)), Lights.CARRIED_MIN_STOP_M))
	check("the stop constants are the N1 numbers", Lights.CARRIED_MIN_STOP_M == 0.10 and Lights.CARRIED_MAX_STOP_M == 1.5
		and Lights.CARRIED_MARGIN_M == 0.05 and Lights.FIELD_STOP_M == 0.20 and Lights.FIELD_RADIUS_M == 60.0)


func _test_decoy() -> void:
	var sun := Vector3(0.5, 0.7, 0.5).normalized()
	check("a daylight sun keeps the nadir decoy", Lights.decoy_direction([sun]) == Vector3.DOWN)
	check("a sun at the nadir moves the decoy", Lights.decoy_direction([Vector3.DOWN]).dot(Vector3.DOWN) < Lights.DECOY_MAX_COS)
	var two := [Vector3.DOWN, Vector3(0.6, -0.8, 0)]
	var decoy := Lights.decoy_direction(two)
	check("the decoy matches none of the avoided lights", decoy.dot(two[0]) < 0.99 and decoy.dot(two[1].normalized()) < 0.99)
	check("the decoy is a unit vector", is_equal_approx(decoy.length(), 1.0))


func _test_sun_and_status() -> void:
	var sun := DirectionalLight3D.new()
	var other := DirectionalLight3D.new()
	sun.shadow_opacity = 1.0
	check("the casting sun is traced", Controller.sun_casts(sun, sun))
	check("another casting light is not this sun", not Controller.sun_casts(sun, other))
	check("no casting light, no sun term", not Controller.sun_casts(sun, null) and not Controller.sun_casts(null, null))
	sun.shadow_opacity = 0.001
	check("zero shadow opacity counts as no native shadow", not Controller.sun_casts(sun, sun))
	sun.shadow_opacity = 0.0
	check("opacity zero is not traced", not Controller.sun_casts(sun, sun))
	sun.shadow_opacity = 0.01
	check("a faint shadow is still traced", Controller.sun_casts(sun, sun))
	sun.free()
	other.free()
	check("enabled status confirms", Controller.status_confirms({"enabled": true}))
	check("an inactive scene does not confirm", not Controller.status_confirms({"enabled": true, "active": false}))
	check("disabled or missing status does not confirm",
		not Controller.status_confirms({"enabled": false, "active": true}) and not Controller.status_confirms({}))


func _flight_objects() -> Dictionary:
	var model := Node3D.new()
	var mesh := MeshInstance3D.new()
	model.add_child(mesh)
	return {"airplane": {"root": model}, "mesh": mesh, "camera": Camera3D.new(), "sun": DirectionalLight3D.new()}


func _free_flight_objects(objects: Dictionary) -> void:
	for key: String in ["camera", "sun"]:
		(objects[key] as Node).free()
	(objects.airplane.root as Node).free()


func _test_single_owner() -> void:
	Controller._claim = null
	var first: Node = Controller.new()
	var second: Node = Controller.new()
	var objects := _flight_objects()
	check("no holder, no conflict", not Controller.claim_conflict(second))
	first.state = first.State.BINDING
	Controller._claim = weakref(first) # as configure() leaves it once binding starts
	check("a bound controller blocks another", Controller.claim_conflict(second))
	check("the holder does not conflict with itself", not Controller.claim_conflict(first))
	check("a second configure is refused", not second.configure(objects.airplane, objects.camera, objects.sun, null)
		and second.reason == "another aircraft is ray traced" and second.state == second.State.FAILED)
	check("the refused controller does not take the claim", Controller._claim.get_ref() == first)
	second.retire()
	check("retiring the refused controller keeps the holder's claim", Controller._claim != null
		and Controller._claim.get_ref() == first)
	first.state = first.State.FAILED
	check("a failed holder no longer blocks", not Controller.claim_conflict(second))
	first.state = first.State.ACTIVE
	first.retire()
	check("retire releases the claim", Controller._claim == null and not Controller.claim_conflict(second))
	var third: Node = Controller.new()
	if RenderingServer.get_rendering_device() == null:
		check("without a conflict the renderer check decides",
			not third.configure(objects.airplane, objects.camera, objects.sun, null) and third.reason == "renderer_unsupported")
	check("a refused configure leaves no claim", Controller._claim == null)
	Controller._claim = weakref(third)
	third.state = third.State.READY
	third._fail("test")
	check("a failure releases the claim", Controller._claim == null)
	var gone: Node = Controller.new()
	gone.state = gone.State.READY
	Controller._claim = weakref(gone)
	gone.free()
	check("a freed holder no longer blocks", not Controller.claim_conflict(second))
	Controller._claim = null
	for controller: Node in [first, second, third]:
		controller.free()
	_free_flight_objects(objects)


func _test_yield_hold() -> void:
	var objects := _flight_objects()
	var mesh: MeshInstance3D = objects.mesh
	var controller: Node = Controller.new()
	controller._model = objects.airplane.root
	controller.state = controller.State.READY
	controller._confirmed_from = 5
	controller.yield_ownership()
	check("a yield while READY holds the aircraft", controller._held and controller.state == controller.State.READY)
	check("held: casting is not taken", not controller._take_casting()
		and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and controller._owned.is_empty())
	controller.resume()
	check("resume ends the hold and restarts the confirmation", not controller._held and controller._confirmed_from == -1)
	check("after resume casting can be taken", controller._take_casting()
		and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	controller.state = controller.State.ACTIVE
	check("an active controller owns the aircraft", controller.owns_aircraft())
	controller.yield_ownership()
	check("a yield while ACTIVE restores casting at once", mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		and not controller.owns_aircraft() and controller.state == controller.State.SUSPENDED and controller.reason == "yielded")
	check("the yielded aircraft stays held", controller._held and not controller._take_casting())
	controller.resume()
	check("resume returns a yielded controller to READY", controller.state == controller.State.READY
		and controller.reason == "preparing" and not controller._held)
	var binding: Node = Controller.new()
	binding.state = binding.State.BINDING
	binding.yield_ownership()
	check("a yield while BINDING is kept", binding._held)
	var retired: Node = Controller.new()
	retired.state = retired.State.RETIRED
	retired.yield_ownership()
	check("a retired controller ignores a yield", not retired._held)
	for node: Node in [controller, binding, retired]:
		node.free()
	_free_flight_objects(objects)


func _test_engine_guard() -> void:
	var official := not RenderingServer.has_method(&"openrc_rt_set_scene") and not RenderingServer.has_method(&"openrc_rt_set_lights")
	var controller: Node = Controller.new()
	controller.integrated = true # as on the lane engine: every engine path is taken below
	controller._lights_live = true
	controller._scene_live = true
	controller._stop_tracing()
	check("stopping clears the lamp and scene flags", not controller._lights_live and not controller._scene_live)
	controller._commit_frame(null, {"direction": Vector3.UP})
	check("a commit after retirement does nothing", not controller._commit_failed)
	controller._commit_frame(Registry.new(), {"direction": Vector3.UP, "tan_radius": 0.0, "samples": 1,
		"spheres": PackedVector4Array(), "lights": PackedVector4Array(), "light_samples": 1})
	check("a failed build is reported", controller._commit_failed)
	var described: Dictionary = controller.describe()
	check("describe reports the lamps", described.has("lights") and described.lights.count == 0
		and described.lights.enabled == false and described.has("held"))
	check("lamps are off without the engine's light method", not controller._lamps_supported())
	controller._submit_frame(null)
	check("a lamps-only frame without lamps publishes nothing", not controller._scene_live and not controller._lights_live)
	controller.retire()
	if official:
		check("the official engine receives no ray-tracing call", controller._engine_calls == 0)
	else:
		print("RT lights: lane engine detected; the zero-call check applies to the official engine only")
	controller.free()


func _light(node: Light3D, at: Vector3, energy := 1.0) -> Light3D:
	node.position = at
	node.light_energy = energy
	# FW-95 drops lights whose range does not reach the pilot or the aircraft (Godot's default range is 5 m).
	if node is SpotLight3D:
		(node as SpotLight3D).spot_range = 200.0
	elif node is OmniLight3D:
		(node as OmniLight3D).omni_range = 200.0
	return node


func _test_scan() -> void:
	var world := Node3D.new()
	world.name = "World"
	get_root().add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var plane := Node3D.new()
	plane.position = Vector3(10, 2, 0)
	world.add_child(plane)
	var kit := Node3D.new()
	kit.name = "NightKit"
	plane.add_child(kit)
	var landing := _light(SpotLight3D.new(), Vector3(-0.3, 0, -0.2)) as SpotLight3D
	landing.name = "landing_light"
	kit.add_child(landing)
	var strip := MeshInstance3D.new()
	strip.name = "strip_left"
	strip.position = Vector3(0.5, -0.25, 0.1)
	kit.add_child(strip)
	var spill := _light(OmniLight3D.new(), Vector3.ZERO)
	spill.name = "strip_spill_left"
	strip.add_child(spill, false, Node.INTERNAL_MODE_BACK) # as lighting_vfx.gd attaches it
	var floods := Node3D.new()
	floods.name = "FieldLights"
	world.add_child(floods)
	var near_flood := _light(SpotLight3D.new(), Vector3(10, 6, 20))
	floods.add_child(near_flood)
	floods.add_child(_light(SpotLight3D.new(), Vector3(10, 6, 100)))
	var fire := Node3D.new()
	fire.name = "Campfire"
	world.add_child(fire)
	fire.add_child(_light(OmniLight3D.new(), Vector3(5, 0.5, 5), 0.0)) # flame off
	var clubhouse := Node3D.new()
	clubhouse.name = "AirfieldLighting"
	world.add_child(clubhouse)
	var pavilion := Node3D.new()
	clubhouse.add_child(pavilion)
	pavilion.add_child(_light(OmniLight3D.new(), Vector3(10, 2, -30)))
	var stray := Node3D.new()
	stray.name = "Other"
	world.add_child(stray)
	stray.add_child(_light(OmniLight3D.new(), Vector3(10, 2, 1)))

	var controller: Node = Controller.new()
	controller._model = plane
	controller._sun = sun
	controller._bounds = AABB(Vector3(-1, -0.3, -0.5), Vector3(2, 0.6, 1.2))
	controller._scan_lamps()
	check("candidates: kit lamps and the field owners' lights only", controller._lamp_candidates.size() == 6)
	var picked: Array[Dictionary] = controller._select_lamps()
	var kinds := picked.map(func(entry: Dictionary) -> int: return entry.kind)
	check("landing, spill, then field lamps within reach and lit",
		kinds == [Lights.Kind.LANDING, Lights.Kind.SPILL, Lights.Kind.FIELD, Lights.Kind.FIELD])
	check("the landing light stops where its beam leaves the airframe box", picked.size() > 0
		and is_equal_approx(picked[0].stop, 0.3 / cos(0.0) + Lights.CARRIED_MARGIN_M))
	check("the spill light stops just outside the nearest face", picked.size() > 1
		and is_equal_approx(picked[1].stop, Lights.CARRIED_MIN_STOP_M))
	check("field lamps use the field stop", picked.size() > 3 and picked[2].stop == Lights.FIELD_STOP_M
		and is_equal_approx(picked[2].distance, near_flood.global_position.distance_to(plane.global_position)))
	check("the listed position is the rendered one", picked.size() > 0
		and picked[0].position.is_equal_approx(landing.global_position))
	landing.rotation = Vector3(deg_to_rad(-6.0), 0, 0)
	plane.scale = Vector3.ONE * 2.0
	controller._scan_lamps()
	picked = controller._select_lamps()
	check("a tilted beam in a scaled model", picked.size() > 0
		and is_equal_approx(picked[0].stop, 2.0 * 0.3 / cos(deg_to_rad(6.0)) + Lights.CARRIED_MARGIN_M))
	kit.visible = false
	picked = controller._select_lamps()
	check("hidden kit lamps are not listed", picked.size() == 2 and picked[0].kind == Lights.Kind.FIELD)
	controller._lamps = picked
	var listed: Array = controller._describe_lamps().list
	check("describe lists class, stop and distance", listed.size() == 2 and listed[0]["class"] == "field"
		and is_equal_approx(listed[0].stop_m, 0.2) and listed[0].has("distance_m"))
	near_flood.free()
	picked = controller._select_lamps()
	check("a freed lamp is skipped and triggers a rescan", picked.size() == 1 and controller._lamp_scan_in <= 0)
	picked = controller._select_lamps()
	check("the rescan drops the freed lamp", controller._lamp_candidates.size() == 5)
	controller.free()
	world.free()


## FW-93: a field lamp carrying role "pilot_station" gets the bare-lamp stop; another field lamp keeps the field stop.
func _test_pilot_station_stop() -> void:
	var world := Node3D.new()
	world.name = "World"
	get_root().add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var floods := Node3D.new()
	floods.name = "FieldLights"
	world.add_child(floods)
	var pilot := _light(OmniLight3D.new(), Vector3(1, 1.15, 1))
	pilot.set_meta("role", "pilot_station")
	floods.add_child(pilot)
	var flood := _light(SpotLight3D.new(), Vector3(2, 6, 2))
	flood.set_meta("role", "runway_flood")
	floods.add_child(flood)
	var controller: Node = Controller.new()
	controller._sun = sun
	controller._scan_lamps()
	var stops := {}
	for candidate: Dictionary in controller._lamp_candidates:
		stops[candidate.id] = candidate.stop
	check("pilot-station lamp gets the 0.05 m stop, another field lamp keeps 0.20 m", Lights.BARE_LAMP_STOP_M == 0.05
		and stops.get(str(pilot.get_path())) == Lights.BARE_LAMP_STOP_M and stops.get(str(flood.get_path())) == Lights.FIELD_STOP_M)
	controller.free()
	world.free()
