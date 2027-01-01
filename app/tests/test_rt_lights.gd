extends SceneTree
## VQ-RT-N1: lamp selection and stop distances for traced positional-light shadows, plus the controller's ownership
## guards (single owner, shadow-opacity proxy, yield hold) and its lane-engine call guard. Headless, no GPU: the
## engine methods exist only on the ray-tracing lane build.

const VisualEvidence := preload("res://render/visual_evidence.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Lights := preload("res://render/ray_tracing/light_selection.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const Registry := preload("res://render/ray_tracing/scene_registry.gd")
const Airplane := preload("res://render/airplane.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Projected := preload("res://render/projected_shadow.gd")
const KitLights := preload("res://render/world/aircraft_lights.gd")
const Helicopter := preload("res://aircraft/hx700_model.gd")
const HelicopterLights := preload("res://render/rotor/heli_night_lights.gd")
const Vfx := preload("res://render/lighting/lighting_vfx.gd")
const LampWash := preload("res://render/lighting/lamp_wash.gd")
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
## The capture route's ticks (test_lighting_lamp_wash.gd): 1922/240 s is inside the first 60 ms strobe pulse,
## 2040/240 s between pulses.
const FLASH_S := 1922.0 / 240.0
const BETWEEN_S := 2040.0 / 240.0

var checks := 0
var failures := 0


## VQ-RT-N2b: a controller whose engine status is `status` (patch 0016 adds max_lights and lights_matched).
class FakeStatusController extends "res://render/ray_tracing/controller.gd":
	var status := {}
	var reads := 0
	var source_api := false

	func _engine_has(method: StringName) -> bool:
		return source_api if method == &"openrc_rt_set_light_sources" else super(method)

	func _engine_status() -> Dictionary:
		reads += 1
		return status.duplicate()


class StripController extends "res://render/ray_tracing/controller.gd":
	func _emission_wanted() -> bool:
		return true


class RecordingController extends "res://render/ray_tracing/controller.gd":
	var calls: Array[StringName] = []

	func _engine(method: StringName, _arguments: Array = []) -> Variant:
		calls.append(method)
		return null


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, (" (" + detail + ")") if not detail.is_empty() else "")


func run() -> void:
	_test_samples()
	_test_select()
	_test_slot_audit()
	_test_stop_distance()
	_test_decoy()
	_test_sun_and_status()
	_test_single_owner()
	_test_yield_hold()
	_test_engine_guard()
	_test_scan()
	_test_managed_bindings()
	_test_lamp_sample_refresh()
	_test_pilot_station_stop()
	_test_club_fixtures_in_view()
	_test_lamps_off()
	_test_sixteen_limit()
	var saved_quality: String = Policy.quality
	var saved_flashes: bool = Policy.reduced_flashes
	ShaderClock.register()
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": false})
	_test_stock_kit_roles()
	_test_helicopter_kit_roles()
	_test_rgb_rig_roles(false)
	_test_rgb_rig_roles(true)
	Policy.apply({"aircraft_lighting_quality": saved_quality, "aircraft_lighting_reduced_flashes": saved_flashes})
	Controller._claim = null
	print("RT lights: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _test_samples() -> void:
	check("high quality traces 4 rays per light", Lights.light_samples(16) == 4 and Lights.light_samples(32) == 4)
	check("medium quality traces 2", Lights.light_samples(8) == 2 and Lights.light_samples(15) == 2)
	check("low quality traces 1", Lights.light_samples(4) == 1 and Lights.light_samples(1) == 1)


func _candidate(kind: int, position: Vector3, stop: float = 0.2, active := true) -> Dictionary:
	return {"kind": kind, "position": position, "stop": stop, "active": active}


func _test_slot_audit() -> void:
	var pool := [_candidate(Lights.Kind.NAV, Vector3.UP), _candidate(Lights.Kind.LANDING, Vector3.DOWN)]
	var audit := Lights.SlotAudit.new()
	var prediction := PackedInt32Array([1, -1, 1, 0])
	audit.engine = func(_method: StringName, _args: Array) -> PackedInt32Array: return prediction
	var control := Lights.select_ranked(pool, Vector3.ZERO, null, [], 2)
	var observed := Lights.select_ranked(pool, Vector3.ZERO, null, [], 2, false, {}, false, audit)
	check("valid native slots match in role order", observed == control and audit.comparisons == 1 and audit.errors == 0)
	for broken in [[1, -1, 0, 1], [1, -1, 1, 9], [1], [], [1, 1, -1, 0]]:
		prediction.clear()
		prediction.append_array(PackedInt32Array(broken))
		observed = Lights.select_ranked(pool, Vector3.ZERO, null, [], 2, false, {}, false, audit)
		check("slot audit leaves submissions unchanged", observed == control and audit.errors == audit.comparisons - 1)


func _test_select() -> void:
	var aircraft := Vector3(5, 2, 0)
	var picked := Lights.select([
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(10, 0, 0)),
		_candidate(Lights.Kind.WASH, aircraft + Vector3(0.4, 0, 0), 0.1),
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(3, 0, 0)),
		_candidate(Lights.Kind.LANDING, aircraft + Vector3(0.5, 0, -0.2), 0.4),
		_candidate(Lights.Kind.LANDING, aircraft + Vector3(-0.3, 0, -0.2), 0.35),
	], aircraft)
	var kinds := picked.map(func(entry: Dictionary) -> int: return entry.kind)
	check("classes in priority order", kinds == [Lights.Kind.LANDING, Lights.Kind.LANDING, Lights.Kind.WASH,
		Lights.Kind.FIELD, Lights.Kind.FIELD])
	check("nearest first within a class", picked[0].stop == 0.35 and is_equal_approx(picked[3].distance, 3.0))
	check("distance to the aircraft is reported", is_equal_approx(picked[4].distance, 10.0))
	var filtered := Lights.select([
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(0, 0, 60.5)),
		_candidate(Lights.Kind.FIELD, aircraft + Vector3(0, 0, 59.5)),
		_candidate(Lights.Kind.LANDING, aircraft + Vector3(0, 0, 80)),
		_candidate(Lights.Kind.WASH, aircraft, 0.1, false),
		_candidate(Lights.Kind.FIELD, Vector3(NAN, 0, 0)),
		{"kind": Lights.Kind.FIELD, "active": true},
	], aircraft)
	check("field lamps beyond 60 m, inactive and invalid lights are dropped",
		filtered.size() == 2 and filtered[0].kind == Lights.Kind.LANDING and is_equal_approx(filtered[1].distance, 59.5))
	var many: Array = []
	for index in 12:
		many.append(_candidate(Lights.Kind.FIELD, aircraft + Vector3(12 - index, 0, 0)))
	many.append(_candidate(Lights.Kind.LANDING, aircraft + Vector3(0, -0.1, 0), 0.4))
	var capped := Lights.select(many, aircraft, null, [], 8)
	check("selector honors the supplied test capacity", capped.size() == 8)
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
	mesh.mesh = BoxMesh.new()
	controller._remember_source(mesh)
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
	check("no slot telemetry in the default route", not described.lights.has("slot_route"))
	controller.native_light_slots = true
	var slot_route: String = controller._describe_lamps().get("slot_route", "")
	check("unavailable or unbound native slots retain the script route",
		slot_route == ("inactive" if RenderingServer.has_method(Lights.SlotAudit.PLAN) else "unavailable"))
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
	check("landing, strip spill, then field lamps within reach and lit",
		kinds == [Lights.Kind.LANDING, Lights.Kind.STRIP, Lights.Kind.FIELD, Lights.Kind.FIELD])
	check("the landing light stops where its beam leaves the airframe box", picked.size() > 0
		and is_equal_approx(picked[0].stop, 0.3 / cos(0.0) + Lights.CARRIED_MARGIN_M))
	check("N2: the strip spill (internal child of the strip) gets the strip stop, not the airframe box's", picked.size() > 1
		and is_equal_approx(picked[1].stop, Lights.strip_stop(Lights.STRIP_DEFAULT_WIDTH_M)))
	check("N3: missing strip metadata keeps the spill point", Controller._strip_half_axis(spill) == Vector3.ZERO)
	strip.set_meta("lighting_centerline", PackedVector3Array([Vector3.LEFT, Vector3.ZERO, Vector3.RIGHT]))
	strip.rotation.y = PI / 2.0
	strip.scale = Vector3.ONE * 0.5
	check("N3: half-axis follows the displayed tape", Controller._strip_half_axis(spill).is_equal_approx(Vector3.FORWARD * 0.5))
	for middle in [Vector3.UP, Vector3.RIGHT * 2.0, Vector3(NAN, 0, 0)]:
		strip.set_meta("lighting_centerline", PackedVector3Array([Vector3.LEFT, middle, Vector3.RIGHT]))
		check("N3: no line across bent, folded or invalid tape", Controller._strip_half_axis(spill) == Vector3.ZERO)
	var neighbor := MeshInstance3D.new()
	neighbor.mesh = BoxMesh.new()
	strip.add_child(neighbor)
	var center := spill.global_position
	check("N3: no suppression on absent or ambiguous reflection geometry",
		not Controller._isolated_strip(spill, center, Vector3.FORWARD, 0.02, [])
		and not Controller._isolated_strip(spill, center, Vector3.FORWARD, 0.02, [strip, neighbor]))
	neighbor.position.y = 3.0
	check("N3: isolated registered tape", Controller._isolated_strip(spill, center, Vector3.FORWARD, 0.02, [strip, neighbor]))
	neighbor.free()
	strip.remove_meta("lighting_centerline")
	strip.rotation.y = 0.0
	strip.scale = Vector3.ONE
	controller._native_light_sources = true
	controller._lamp_apertures = true
	var sources := [{"base_id": 5, "stop": 0.02, "radius_m": 0.0, "rays": 4, "strip_half_axis": Vector3.LEFT,
		"kind": Lights.Kind.STRIP, "distance": 1.0}, {"base_id": 7, "stop": 0.0, "radius_m": 0.05, "rays": 1}]
	check("N3: N1 ABI retains five arguments", controller._lamp_arguments(sources, 1).size() == 5)
	controller._lamp_strips = true
	var packed: Array = controller._lamp_arguments(sources, 1)
	check("N3: axis follows the native ID order including ordinary apertures", packed.size() == 6
		and packed[5] == PackedVector3Array([Vector3.LEFT, Vector3.ZERO]) and Lights.aperture_samples(sources[0], null) == 4)
	controller._lamp_strips = false
	controller._lamp_apertures = false
	controller._native_light_sources = false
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
	check("describe lists role, stop and distance", listed.size() == 2 and listed[0]["role"] == "field"
		and is_equal_approx(listed[0].stop_m, 0.2) and listed[0].has("distance_m"))
	near_flood.free()
	picked = controller._select_lamps()
	check("a freed lamp is skipped and triggers a rescan", picked.size() == 1 and controller._lamp_scan_in <= 0)
	picked = controller._select_lamps()
	check("the rescan drops the freed lamp", controller._lamp_candidates.size() == 5)
	controller.free()
	world.free()


func _test_managed_bindings() -> void:
	var previous_level := ScenePolicy.level
	ScenePolicy.level = 3
	var world := Node3D.new()
	get_root().add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var field := Node3D.new()
	field.name = "FieldLights"
	world.add_child(field)
	var spot := _light(SpotLight3D.new(), Vector3.ZERO)
	field.add_child(spot)
	ScenePolicy.bind_fixture(spot, "threshold/north")
	var internal := _light(OmniLight3D.new(), Vector3.ZERO)
	internal.hide()
	world.add_child(internal, false, Node.INTERNAL_MODE_BACK)
	var controller := RecordingController.new()
	controller._model = world
	controller._sun = sun
	controller.integrated = true
	controller._lamp_api = true
	var first := controller._select_lamps()
	check("a managed binding records the applied fixture and revision", first.size() == 1
		and first[0].fixture_id == "threshold/north" and first[0].binding_revision == 1)
	internal.show()
	check("a preexisting internal neighbor is included in the managed scan", controller._select_lamps().is_empty())
	var isolated_view := SubViewport.new()
	isolated_view.own_world_3d = true
	get_root().add_child(isolated_view)
	var isolated_root := Node3D.new()
	isolated_view.add_child(isolated_root)
	internal.reparent(isolated_root)
	check("a native light at the same position in an independent World3D cannot collide", controller._select_lamps().size() == 1)
	internal.reparent(world)
	check("moving that neighbor back into the traced world immediately restores the conflict",
		controller._select_lamps().is_empty() and controller._describe_lamps().ambiguous_fixtures == PackedStringArray(["threshold/north"]))
	internal.free()
	isolated_view.free()
	var probe := _light(OmniLight3D.new(), Vector3.ONE, 0)
	world.add_child(probe, false, Node.INTERNAL_MODE_BACK)
	world.set_meta("scene_light_budget", {"ok": true, "grants": {"threshold/north": true}, "external_spot_omni": Vector2i(1, 2)})
	var evidence := VisualEvidence.scene_lights(world)
	check("capture reports effective level, visible and powered native bindings and a detached field receipt",
		evidence.effective_level == 3 and evidence.native_lit == {"spot": 1, "omni": 0}
		and evidence.native_visible == {"spot": 1, "omni": 1} and evidence.bindings[0].fixture_id == "threshold/north"
		and evidence.field_receipts[0].external_spot_omni == [1, 2]
		and world.get_meta("scene_light_budget").external_spot_omni is Vector2i)
	probe.free()
	var adjacent := _light(OmniLight3D.new(), Vector3(0.02, 0, 0))
	world.add_child(adjacent)
	check("an unselected native neighbor at the inclusive 2 cm shader boundary prevents tracing",
		controller._select_lamps().is_empty() and controller._lamps_ambiguous == 1)
	adjacent.position.x = 0.0201
	check("outside the shader match radius the fixture traces again", controller._select_lamps().size() == 1)
	adjacent.hide()
	adjacent.position = Vector3.ZERO
	check("a hidden colocated neighbor does not participate", controller._select_lamps().size() == 1)
	ScenePolicy.bind_fixture(spot, "threshold/south")
	spot.set_meta("role", "pilot_station")
	var rebound := controller._select_lamps()
	check("a reused native lamp immediately replaces the old identity, hysteresis and stop",
		rebound.size() == 1 and rebound[0].id != first[0].id and rebound[0].fixture_id == "threshold/south"
		and rebound[0].binding_revision == 2 and rebound[0].stop == Lights.BARE_LAMP_STOP_M
		and not controller._lamp_ids.has(first[0].id))
	adjacent.show()
	ScenePolicy.bind_fixture(adjacent, "shelter/west")
	controller.request_lamp_rescan()
	check("opposed eligible lights at one origin both retain raster visibility", controller._select_lamps().is_empty()
		and controller._lamps_ambiguous == 2 and spot.visible and adjacent.visible)
	controller._native_light_sources = true
	controller._max_lights = 1024
	ScenePolicy.level = 5
	var distant := _light(OmniLight3D.new(), Vector3(0, 1, 500))
	world.add_child(distant)
	var maximum := controller._select_lamps()
	var arguments := controller._lamp_arguments(maximum, 2)
	check("Maximum lists both coincident lamps and an untagged distant source by native RID",
		controller._lamps_ambiguous == 0 and maximum.size() == 3 and controller._lamp_method() == &"openrc_rt_set_light_sources"
		and arguments[0].size() == 3 and arguments[0].has(distant.get_base().get_id())
		and arguments[1].size() == 3 and arguments[2] == 2)
	check("native lamps default to the three-argument interface", arguments.size() == 3)
	distant.light_size = 0.08
	spot.light_size = 0.03
	controller._lamp_apertures = true
	var discs := controller._select_lamps()
	var packed := controller._lamp_arguments(discs, 2)
	var far_id: int = discs.find_custom(func(lamp: Dictionary) -> bool: return lamp.distance > 400.0)
	var near_id: int = discs.find_custom(func(lamp: Dictionary) -> bool: return lamp.fixture_id == "threshold/south")
	check("apertures follow fixture IDs after ranking, independent of stop and shared count",
		packed.size() == 5 and near_id >= 0 and far_id >= 0 and is_equal_approx(packed[3][near_id], 0.03)
		and is_equal_approx(packed[3][far_id], 0.08) and packed[4][near_id] == 4 and packed[4][far_id] == 1
		and is_equal_approx(packed[1][near_id], Lights.BARE_LAMP_STOP_M))
	check("a distant lamp near the camera gets four samples", Lights.aperture_samples(discs[far_id], distant.global_position) == 4)
	check("a zero radius needs one ray even nearby", Lights.aperture_samples({"radius_m": 0.0}, null) == 1)
	var edge := {"kind": Lights.Kind.FIELD, "position": Vector3.ZERO, "radius_m": 0.1, "distance": 20.0,
		"base_id": 5, "stop": 0.02, "rays": 1}
	for index in 9:
		var expected := index if index < 8 else 0
		check("N1 disc pilot step %d" % index, Lights.disc_transition(edge, Vector3.RIGHT * (11.0 + index * 0.25)) == expected)
	edge.distance = 12.0
	check("N1 disc uses the nearer aircraft", Lights.disc_transition(edge, Vector3.RIGHT * 20.0) == 4)
	edge.disc_step = 4
	check("N1 disabled disc trial sends ordinary samples", controller._lamp_arguments([edge], 2)[4][0] == 1)
	controller._disc_transition = true
	check("N1 disc token is separate from the ray count", controller._lamp_arguments([edge], 2)[4][0] == 0x4e3104)
	controller._disc_transition = false
	edge.kind = Lights.Kind.LANDING
	check("N1 landing stays at four", Lights.disc_transition(edge, null) == 0 and Lights.aperture_samples(edge, null) == 4)
	edge.kind = Lights.Kind.FIELD
	edge.radius_m = 0.0
	check("N1 point excluded", Lights.disc_transition(edge, null) == 0)
	edge.strip_half_axis = Vector3.LEFT
	check("N1 strip excluded", Lights.disc_transition(edge, null) == 0)
	controller._lamp_apertures = false
	distant.hide()
	check("an unpowered source leaves the native selection immediately", controller._select_lamps().size() == 2)
	distant.free()
	ScenePolicy.level = 3
	controller._native_light_sources = false
	adjacent.free()
	check("deleting an unselected neighbor drops its ambiguity immediately", controller._select_lamps().size() == 1)
	controller._lights_live = true
	controller._generation = Controller._world_generation - 1
	controller._stop_tracing()
	check("a delayed stop from an obsolete generation leaves the engine untouched",
		controller.calls.is_empty() and not controller._lights_live)
	controller._commit_frame(Registry.new(), {"epoch": controller._publication_epoch})
	check("a failed late publication cannot clear a successor's lights or report a current build failure",
		controller.calls.is_empty() and not controller._commit_failed)
	controller._generation = Controller._world_generation
	controller._commit_frame(Registry.new(), {"epoch": controller._publication_epoch - 1})
	check("a queued draw invalidated by stop remains unpublished", controller.calls.is_empty() and not controller._commit_failed)
	controller._commit_frame(Registry.new(), {"epoch": controller._publication_epoch})
	check("a failed current publication clears the adapter's scene and traced lights", controller._commit_failed
		and controller.calls == [&"openrc_rt_set_scene", &"openrc_rt_set_lights"])
	controller.free()
	world.free()
	ScenePolicy.level = previous_level


func _test_lamp_sample_refresh() -> void:
	var previous_level := ScenePolicy.level
	ScenePolicy.level = 5
	var world := Node3D.new()
	get_root().add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var controller := RecordingController.new()
	controller._model = world
	controller._sun = sun
	controller.integrated = true
	controller._lamp_api = true
	controller._native_light_sources = true
	for label in ["B", "A"]:
		var light := _light(OmniLight3D.new(), Vector3.RIGHT)
		light.name = label
		ScenePolicy.bind_fixture(light, label)
		world.add_child(light)
	controller.enable_frame_costs()
	controller._costs.begin()
	var start := Time.get_ticks_usec()
	var first := controller._select_lamps()
	controller._costs.finish(start)
	var stages: Dictionary = controller._costs.report().microseconds
	check("the optional profile separates discovery, sampling and ranking",
		stages.has_all(["light_discovery", "light_sampling", "light_ranking"]))
	check("tied native fixtures follow identity order, independent of discovery order",
		first.size() == 2 and first[0].fixture_id == "A" and first[1].fixture_id == "B")
	var a := world.get_node("A") as OmniLight3D
	a.position = Vector3.RIGHT * 3.0
	a.set_meta("role", "pilot_station")
	var moved := controller._select_lamps()
	check("movement and a changed stop rerank without mutating the previous frame",
		moved.size() == 2 and moved[1].id == first[0].id and moved[1].position == a.position
		and moved[1].stop == Lights.BARE_LAMP_STOP_M and first[0].position == Vector3.RIGHT
		and first[0].stop == Lights.FIELD_STOP_M and controller._lamp_scans == 1)
	ScenePolicy.bind_fixture(a, "temporary")
	ScenePolicy.bind_fixture(a, "A")
	var rebound := controller._select_lamps()
	check("a fixture returning on a new revision loses its old hysteresis without rescanning",
		rebound.size() == 2 and rebound[1].binding_revision == 3 and not controller._lamp_ids.has(first[0].id)
		and controller._lamp_scans == 1)
	a.free()
	var replacement := _light(OmniLight3D.new(), Vector3.RIGHT)
	replacement.name = "A"
	ScenePolicy.bind_fixture(replacement, "A")
	world.add_child(replacement)
	var replaced := controller._select_lamps()
	check("a replacement at the same path and revision cannot inherit the old lamp identity",
		replaced.size() == 2 and replaced[1].fixture_id == "A" and replaced[1].id != first[0].id
		and replaced[1].binding_revision == 1 and replaced[1].stop == Lights.FIELD_STOP_M and controller._lamp_scans == 2)
	controller.free()
	world.free()
	ScenePolicy.level = previous_level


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


## VQ-RT-N2 (review of 2026-12-12): the clubhouse's and shelters' lamps are candidates with their family stops, and
## are listed while the camera looks at them with the aircraft far away; the view is re-read at a bounded cadence.
func _test_club_fixtures_in_view() -> void:
	var world := Node3D.new()
	world.name = "World"
	get_root().add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var plane := Node3D.new()
	plane.position = Vector3(0, 30, -300)
	world.add_child(plane)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.7, 0)
	world.add_child(camera)
	camera.look_at(Vector3(0, 1.9, 18.7), Vector3.UP)
	var field := Node3D.new()
	field.name = "Field"
	world.add_child(field)
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	field.add_child(scenery)
	var fixtures := Node3D.new()
	fixtures.name = "ClubFixtures"
	scenery.add_child(fixtures)
	var shelter := Node3D.new()
	shelter.name = "pit_shelter_0"
	fixtures.add_child(shelter)
	var lamps := {}
	for spec: Array in [["WorkLight", Vector3(-7, 2.81, 18.5)], ["WorkLight2", Vector3(7, 2.81, 18.5)]]:
		var work := SpotLight3D.new()
		work.name = spec[0]
		work.position = spec[1]
		work.rotation.x = -PI / 2.0
		work.spot_range = 7.0
		work.spot_angle = 65.0
		work.light_energy = 2.0
		shelter.add_child(work, true)
		lamps[spec[0]] = work
	var pole := Node3D.new()
	pole.name = "flagpole_0"
	fixtures.add_child(pole)
	var beacon := OmniLight3D.new()
	beacon.name = "FlagBeacon"
	beacon.position = Vector3(2, 8.06, 16.25)
	beacon.omni_range = 2.3
	beacon.light_energy = 0.9
	pole.add_child(beacon)
	var clubhouse := Node3D.new()
	clubhouse.name = "AirfieldLighting"
	world.add_child(clubhouse)
	var pavilion := Node3D.new()
	pavilion.name = "PavilionLighting_7"
	clubhouse.add_child(pavilion)
	var veranda := OmniLight3D.new()
	veranda.name = "VerandaPool_West"
	veranda.position = Vector3(-4.18, 1.95, 18.68)
	veranda.omni_range = 8.0
	veranda.light_energy = 0.032
	pavilion.add_child(veranda)
	var fire := Node3D.new()
	fire.name = "Campfire"
	world.add_child(fire)
	var flame := OmniLight3D.new()
	flame.name = "WarmFireLight"
	flame.position = Vector3(5, 0.62, 24)
	flame.omni_range = 4.2
	flame.light_energy = 0.05
	fire.add_child(flame)

	var controller: Node = Controller.new()
	controller._model = plane
	controller._sun = sun
	controller._camera = camera
	controller._max_lights = 16
	controller._scan_lamps()
	check("N2 view: without the field node the shelters' and flagpole's lamps are not candidates",
		controller._lamp_candidates.size() == 2)
	controller.world_root = field
	controller._scan_lamps()
	var stops := {}
	for candidate: Dictionary in controller._lamp_candidates:
		stops[str((candidate.light as WeakRef).get_ref().name)] = candidate.stop
	check("N2 view: the field's ClubFixtures lamps are candidates beside the clubhouse and campfire lamps",
		controller._lamp_candidates.size() == 5 and stops.has("WorkLight") and stops.has("WorkLight2") and stops.has("FlagBeacon"))
	check("N2 view: each fixture family gets its stop", stops.get("WorkLight") == Lights.WORK_LIGHT_STOP_M
		and stops.get("WorkLight2") == Lights.WORK_LIGHT_STOP_M and stops.get("FlagBeacon") == Lights.BEACON_STOP_M
		and stops.get("VerandaPool_West") == Lights.FIELD_STOP_M and stops.get("WarmFireLight") == Lights.FIELD_STOP_M)
	var volume: Dictionary = controller._camera_view(false)
	check("N2 view: the flight camera gives a view volume along its gaze", not volume.is_empty()
		and (volume.forward as Vector3).dot(Vector3(0, 0, 1)) > 0.99 and (volume.origin as Vector3).is_equal_approx(camera.global_position)
		and float(volume.tan_x) > 0.0 and is_equal_approx(float(volume.tan_y), tan(deg_to_rad(camera.fov) * 0.5) * Lights.VIEW_MARGIN))
	var picked: Array[Dictionary] = controller._select_lamps()
	check("N2 view: looking at the clubhouse lists all five lamps although the aircraft is 300 m away", picked.size() == 5
		and picked.all(func(entry: Dictionary) -> bool: return float(entry.view_score) > 0.0 and float(entry.near_score) == 0.0))
	controller._lamps = picked
	var described: Dictionary = controller._describe_lamps()
	check("N2 view: the status reports the view and each lamp's view score", described.view == true
		and described.view_radius_m == Lights.VIEW_RADIUS_M and described.list.size() == 5 and float(described.list[0].view_score) > 0.0)
	# Turning away: the view is kept for LAMP_VIEW_FRAMES selections, then the lamps behind the camera leave the list.
	camera.look_at(Vector3(0, 1.7, -50), Vector3.UP)
	var kept := 0
	for frame in Controller.LAMP_VIEW_FRAMES - 1:
		if controller._select_lamps().size() == 5:
			kept += 1
	check("N2 view: the view is re-read at a bounded cadence, not every frame", kept == Controller.LAMP_VIEW_FRAMES - 1)
	check("N2 view: after the refresh the lamps behind the camera cost no slot", controller._select_lamps().is_empty())
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	check("N2 view: an orthogonal camera gives no view volume", controller._camera_view(false).is_empty())
	controller._camera = null
	check("N2 view: no camera gives no view volume", controller._camera_view(false).is_empty())
	controller.free()
	world.free()


## VQ-RT-N2: with ray tracing or trace_lights off, no tree watch is connected and no lamp is scanned or listed.
func _test_lamps_off() -> void:
	var world := Node3D.new()
	get_root().add_child(world)
	var plane := Node3D.new()
	world.add_child(plane)
	var controller: Node = Controller.new()
	controller._model = plane
	for setup: Array in [[false, true, true], [true, false, true], [true, true, false]]:
		controller.integrated = setup[0]
		controller._lamp_api = setup[1]
		controller.trace_lights = setup[2]
		controller._watch_lamps()
		controller._submit_frame(null)
		check("N2: lamps off %s: no watch, no scan, nothing listed" % str(setup), controller._lamp_watch == null
			and not node_added.is_connected(controller._on_node_added) and controller._lamp_scans == 0
			and controller._lamp_candidates.is_empty() and controller._lamps.is_empty())
	controller.integrated = true
	controller._lamp_api = true
	controller.trace_lights = true
	controller._watch_lamps()
	check("N2: traced lamps watch the tree once", node_added.is_connected(controller._on_node_added)
		and controller._describe_lamps().watching)
	controller._lamp_scan_in = 50
	var added := OmniLight3D.new()
	world.add_child(added)
	check("N2: a light entering the tree requests a rescan", controller._lamp_scan_in == 0)
	controller._lamp_scan_in = 50
	world.add_child(Node3D.new())
	check("N2: other nodes do not", controller._lamp_scan_in == 50)
	controller.retire()
	check("N2: retire disconnects the watch", not node_added.is_connected(controller._on_node_added) and controller._lamp_watch == null)
	controller.free()
	world.free()


## VQ-RT-N2b: the list length is the engine's `max_lights` (16 with patch 0016), 8 without it; the engine's matched
## count is reported beside the listed one, and a shortfall is a warning counter.
func _test_sixteen_limit() -> void:
	var world := Node3D.new()
	world.name = "World"
	get_root().add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var plane := Node3D.new()
	world.add_child(plane)
	var floods := Node3D.new()
	floods.name = "FieldLights"
	world.add_child(floods)
	for index in 20:
		floods.add_child(_light(OmniLight3D.new(), Vector3(2.0 + index, 2, 0)))
	var controller := FakeStatusController.new()
	controller._model = plane
	controller._sun = sun
	controller.status = {"max_lights": 16}
	controller._read_light_limit()
	check("N2b: without the lamp API there is no capacity or status read", controller._max_lights == 0
		and controller.reads == 0)
	controller._lamp_api = true
	controller._read_light_limit()
	check("N2b: the limit is read from the engine status", controller._max_lights == 16 and controller.reads == 1)
	# A package can implement the RID method while its Light3D fails to expose the base RID.
	var original_base: RID = sun.get_base()
	sun.set_base(RID())
	controller.source_api = true
	controller.status.max_light_sources = 1024
	controller._read_light_limit()
	check("an empty Light3D base keeps the usable positional interface", not controller._native_light_sources
		and controller._max_lights == 16 and controller._lamp_method() == &"openrc_rt_set_lights")
	sun.set_base(original_base)
	controller.source_api = false
	var picked: Array[Dictionary] = controller._select_lamps()
	check("N2b: 20 lit field lamps give 16 listed, 4 dropped", picked.size() == 16 and controller._lamps_dropped == 4)
	controller._lamps = picked
	controller.status = {"max_lights": 16, "lights_matched": 16}
	controller.integrated = true # describe() reads the status on the lane engine only
	var described: Dictionary = controller.describe().lights
	check("N2b: status shows the limit and the engine's matched count", described.max == 16 and described.count == 16
		and described.matched == 16 and described.unmatched_reads == 0, str(described))
	# The dummy renderer can return the same empty base for every light.
	picked[0].base_id = 0x100000001
	picked[1].base_id = 0x200000001
	var buffer := PackedInt64Array([picked[0].base_id])
	described = controller._describe_lamps({"light_buffer_sources": buffer})
	check("position matching does not claim source identity", not described.list[0].has("in_light_buffer"))
	controller._native_light_sources = true
	described = controller._describe_lamps({"light_buffer_sources": buffer})
	check("report buffer membership by light base", described.list[0].in_light_buffer and not described.list[1].in_light_buffer)
	controller._native_light_sources = false
	described = controller._describe_lamps({"lights_matched": 14})
	check("N2b: fewer matched than listed is a warning counter", described.matched == 14 and described.unmatched_reads == 1)
	controller.status = {}
	controller._read_light_limit()
	picked = controller._select_lamps()
	check("N2b: an engine without max_lights keeps 8", controller._max_lights == Lights.LEGACY_POSITION_ABI_CAPACITY and picked.size() == 8)
	controller._lamps = picked
	described = controller._describe_lamps({})
	check("N2b: without lights_matched nothing is counted", described.matched == 14 and described.unmatched_reads == 1
		and described.max == 8)
	controller.free()
	world.free()


## A night flight's scene: world (sun's parent), the aircraft built from the catalog, and a controller that traces lamps.
func _night_scene(model: Node3D) -> Dictionary:
	var world := Node3D.new()
	world.name = "World"
	get_root().add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	world.add_child(model)
	var controller: Node = Controller.new()
	controller._model = model
	controller._sun = sun
	controller._bounds = Projected.collect(model).get("bounds", AABB())
	controller.integrated = true
	controller._lamp_api = true
	controller._watch_lamps()
	return {"world": world, "controller": controller}


func _roles(controller: Node) -> Dictionary:
	var roles := {}
	for entry: Dictionary in controller._lamp_candidates:
		var light := (entry.light as WeakRef).get_ref() as Light3D
		if light != null:
			roles[str(light.name) + "@" + str(light.get_parent().name)] = Lights.KIND_NAMES[int(entry.kind)]
	return roles


func _entry(controller: Node, light: Node) -> Dictionary:
	for entry: Dictionary in controller._lamp_candidates:
		if (entry.light as WeakRef).get_ref() == light:
			return entry
	return {}


func _listed(picked: Array, light: Node) -> Dictionary:
	for entry: Dictionary in picked:
		if str(entry.id) == str(light.get_path()):
			return entry
	return {}


## VQ-RT-N2 on the stock Ugly Stik and its real NightKit: the raster aperture lights (lighting_vfx.gd drive_stock), the
## lamp wash (lamp_wash.gd drive) and the landing beam (aircraft_lights.gd) are told apart by role.
func _test_stock_kit_roles() -> void:
	var built: Dictionary = Airplane.build(Catalog.DEFAULT_ID)
	if not built.get("root") is Node3D:
		check("N2: the stock Ugly Stik builds", false)
		return
	var model: Node3D = built.root
	var scene := _night_scene(model)
	var controller: Node = scene.controller
	var kit: Node3D = KitLights.attach(model)
	# The tip strobes alone: the free-running fin beacon would hold the flash slot at other instants
	# (its own traced slot is checked in test_aircraft_beacon.gd).
	var fin_beacon := kit.get_node_or_null("strobe_dorsal") as Node3D
	if fin_beacon != null:
		fin_beacon.visible = false
	var raster := Vfx.new()
	raster.drive_stock(model, kit, BETWEEN_S, 8.0, 5.0, 1.0, 100)
	var picked: Array[Dictionary] = controller._select_lamps()
	var roles := _roles(controller)
	check("N2: stock ALL between flashes: landing beam and two nav apertures by role, none unclassified",
		roles.get("landing_light@NightKit") == "landing" and roles.get("nav_spill@nav_left") == "nav"
		and roles.get("nav_spill@nav_right") == "nav" and controller._lamps_unclassified == 0, str(roles))
	var port := kit.get_node_or_null("nav_left/nav_spill") as SpotLight3D
	var tip: Dictionary = {}
	for source: Dictionary in raster._tip_sources:
		if source.lamp == kit.get_node("nav_left"):
			tip = source
	if port != null and not tip.is_empty():
		var stop := float(_entry(controller, port).get("stop", -1.0))
		check("N2: a nav aperture stops just past its lens: the lighting code's own aperture offset",
			is_equal_approx(stop, Lights.aperture_stop(float(tip.offset))) and stop < Lights.CARRIED_MIN_STOP_M, str(stop))
	var beam := kit.get_node("landing_light") as SpotLight3D
	controller._lamp_apertures = true
	controller.request_lamp_rescan()
	var disc := _listed(controller._select_lamps(), beam)
	check("the stock landing lamp samples its lens independently of the housing stop",
		not disc.is_empty() and disc.radius_m > 0.0 and disc.radius_m < disc.stop and disc.rays == 4
		and is_equal_approx(disc.radius_m * 2.0, float(kit.get_node("landing_lamp").get_meta("lamp_diameter_m", KitLights.NAV_SIZE_M))))
	controller._lamp_apertures = false
	check("N2: the landing beam keeps the airframe-box stop", float(_entry(controller, beam).get("stop", 0.0)) >= Lights.CARRIED_MIN_STOP_M)
	check("N2: steady nav lights are listed", not _listed(picked, port).is_empty())

	# The first pulse creates the strobe aperture light lazily; it is listed in that same frame.
	controller._lamp_scan_in = 50
	raster.drive_stock(model, kit, FLASH_S, 8.0, 5.0, 1.0, 100)
	var strobes := kit.find_children("strobe_spill", "SpotLight3D", true, false)
	check("N2: the lit strobe's light entering the tree requests a rescan", strobes.size() == 1 and controller._lamp_scan_in == 0)
	picked = controller._select_lamps()
	var flash: Dictionary = _listed(picked, strobes[0]) if strobes.size() == 1 else {}
	check("N2: the strobe is traced in the frame it first lights, as a reserved strobe with the aperture stop",
		not flash.is_empty() and int(flash.kind) == Lights.Kind.STROBE and bool(flash.reserved)
		and float(flash.stop) <= Lights.APERTURE_MAX_STOP_M)
	var steady_ids: Array = picked.filter(func(entry: Dictionary) -> bool: return int(entry.kind) != Lights.Kind.STROBE) \
		.map(func(entry: Dictionary) -> String: return str(entry.id))
	raster.drive_stock(model, kit, BETWEEN_S, 8.0, 5.0, 1.0, 100)
	picked = controller._select_lamps()
	check("N2: between pulses the dark strobe costs no slot and the steady lights stay",
		strobes.size() == 1 and _listed(picked, strobes[0]).is_empty()
		and picked.map(func(entry: Dictionary) -> String: return str(entry.id)) == steady_ids)
	raster.drive_stock(model, kit, FLASH_S + 1.0, 8.0, 5.0, 1.0, 100)
	picked = controller._select_lamps()
	check("N2: the next pulse reuses the listed light without a rescan", strobes.size() == 1
		and not _listed(picked, strobes[0]).is_empty() and controller._lamp_scan_in > 0)
	var described: Dictionary = controller._describe_lamps()
	controller._lamps = picked
	described = controller._describe_lamps()
	check("N2: status counts per role and names the roles", int(described.roles.strobe.chosen) == 1
		and int(described.roles.nav.candidates) >= 2 and int(described.roles.landing.lit) >= 0 and described.unclassified == 0
		and described.list.any(func(entry: Dictionary) -> bool: return entry.role == "strobe"), JSON.stringify(described.roles))

	# Traced flight hands the stock kit to the wash (main.gd); disposing the raster lights rescans.
	raster.dispose()
	picked = controller._select_lamps()
	check("N2: freed aperture lights are skipped and rescan", controller._lamp_scan_in <= 0)
	var wash := LampWash.new()
	wash.drive(model, kit, FLASH_S, 8.0, 5.0)
	picked = controller._select_lamps()
	var listed_wash: Dictionary = _listed(picked, wash.light) if wash.light != null else {}
	check("N2: the lamp wash (internal child of the kit) is a WASH", _roles(controller).get("lamp_wash@NightKit") == "wash"
		and not _roles(controller).has("nav_spill@nav_left") and not listed_wash.is_empty())
	var to_model: Transform3D = model.global_transform.affine_inverse()
	if wash.light != null and not listed_wash.is_empty():
		check("N2: the wash stop follows this frame's place", is_equal_approx(float(listed_wash.stop),
			Lights.carried_stop(to_model * wash.light.global_position, Vector3.ZERO, controller._bounds, 1.0)))
		wash.drive(model, kit, BETWEEN_S, 8.0, 5.0)
		picked = controller._select_lamps()
		listed_wash = _listed(picked, wash.light)
		check("N2: after the flash the wash moves and its stop is recomputed", not listed_wash.is_empty()
			and is_equal_approx(float(listed_wash.stop), Lights.carried_stop(to_model * wash.light.global_position,
				Vector3.ZERO, controller._bounds, 1.0)))

	# Re-parenting a carried light out of the kit drops it at the rescan it requests; putting it back lists it again.
	kit.remove_child(beam)
	model.add_child(beam)
	check("N2: a re-parented light requests a rescan", controller._lamp_scan_in == 0)
	picked = controller._select_lamps()
	check("N2: a light outside the kit is not carried", _entry(controller, beam).is_empty())
	model.remove_child(beam)
	kit.add_child(beam)
	picked = controller._select_lamps()
	check("N2: back in the kit it is a landing light again", int(_entry(controller, beam).get("kind", -1)) == Lights.Kind.LANDING)
	wash.release()
	controller.retire()
	controller.free()
	(scene.world as Node).free()


## VQ-RT-N2: the HX-700 carries three spots. Only the nose lamp is a landing beam.
func _test_helicopter_kit_roles() -> void:
	var built := Helicopter.build()
	if not built.get("root") is Node3D:
		check("N2: the stock HX-700 builds", false)
		return
	var saved_level := ScenePolicy.level
	ScenePolicy.level = 0
	var model: Node3D = built.root
	var scene := _night_scene(model)
	var controller: Node = scene.controller
	var kit := HelicopterLights.attach(built)
	var beam := kit.get_node("LandingLamp") as SpotLight3D
	var port := kit.get_node("nav_port/NavigationSpill") as SpotLight3D
	var starboard := kit.get_node("nav_starboard/NavigationSpill") as SpotLight3D
	check("N2: the dark HX-700 kit costs no slots", controller._select_lamps().is_empty())
	var scans: int = controller._lamp_scans
	kit.update_visual(-20.0, 0.6)
	var picked: Array = controller._select_lamps()
	var roles := _roles(controller)
	check("N2: Legacy finds the HX-700 beam and both nav spots at night without rescanning",
		picked.size() == 3 and controller._lamp_scans == scans and controller._lamps_unclassified == 0
		and roles.get("LandingLamp@HelicopterNightKit") == "landing"
		and roles.get("NavigationSpill@nav_port") == "nav" and roles.get("NavigationSpill@nav_starboard") == "nav", str(roles))
	check("N2: the HX-700 beam comes first and clears its housing along its axis",
		not picked.is_empty() and picked[0].reserved and picked[0].id == str(beam.get_path())
		and is_equal_approx(picked[0].stop, Lights.carried_stop(beam.position, -beam.basis.z, controller._bounds)))
	for spot in [port, starboard]:
		check("N2: each HX-700 nav spot sits at its lens", is_equal_approx(
			float(_listed(picked, spot).get("stop", -1.0)), Lights.aperture_stop(0.0)))

	ScenePolicy.level = 1
	kit.update_visual(-20.0, 0.6)
	picked = controller._select_lamps()
	check("N2: Essential traces only the HX-700 landing beam", picked.size() == 1 and picked[0].kind == Lights.Kind.LANDING)
	ScenePolicy.level = 2
	kit.set_mode("nav")
	model.position = Vector3(5, 2, 1)
	kit.update_visual(-20.0, 0.6)
	picked = controller._select_lamps()
	check("N2: Nearby follows the moved HX-700 in Nav mode", picked.size() == 2
		and picked.all(func(lamp: Dictionary) -> bool: return lamp.kind == Lights.Kind.NAV and lamp.reserved)
		and picked.any(func(lamp: Dictionary) -> bool: return lamp.position.is_equal_approx(port.global_position)))

	ScenePolicy.level = 5
	controller._native_light_sources = true
	controller._lamp_apertures = true
	kit.set_mode("all")
	kit.update_visual(-20.0, 0.6)
	picked = controller._select_lamps()
	var packed: Array = controller._lamp_arguments(picked, 2)
	# The headless renderer returns zero for every light RID. Fixture paths still distinguish the two nav spots.
	var fixtures := picked.map(func(lamp: Dictionary) -> String: return lamp.fixture_id)
	for spot: SpotLight3D in [beam, port, starboard]:
		var path := str(spot.get_path())
		var slot := fixtures.find(path)
		check("N2: Maximum submits %s once with its lens radius" % path,
			fixtures.count(path) == 1 and picked[slot].reserved and packed[0][slot] == spot.get_base().get_id()
			and is_equal_approx(packed[3][slot], 0.008 if spot == beam else 0.007), str(packed))
	kit.set_mode("off")
	kit.update_visual(-20.0, 0.6)
	check("N2: switching off the HX-700 releases every slot", controller._select_lamps().is_empty())
	controller.retire()
	controller.free()
	(scene.world as Node).free()
	ScenePolicy.level = saved_level


## VQ-RT-N2 on an RGB rig (Neon RGB preset): legacy strips spill through omni lights, fitted ones through spots with
## aperture lights at the lenses. Every light of the rig is classified; none is taken for a landing beam.
func _test_rgb_rig_roles(fitted: bool) -> void:
	var built: Dictionary = Airplane.build(Catalog.DEFAULT_ID)
	if not built.get("root") is Node3D:
		check("N2: the stock Ugly Stik builds", false)
		return
	var model: Node3D = built.root
	var scene := _night_scene(model)
	var controller: Node = scene.controller
	var profile: Dictionary = Profile.preset("neon_rgb")
	if fitted:
		profile.version = 2
		profile["installation"] = "fitted"
	var rig := Rig.new()
	(scene.world as Node).add_child(rig)
	var configured: Dictionary = rig.configure(model, profile)
	var label := "fitted" if fitted else "legacy"
	check("N2: %s Neon RGB rig configures" % label, bool(configured.get("ok", false)), str(configured.get("errors", [])))
	rig.set_mode("all", 1.0)
	var telemetry := {"exposure": 1.0, "distance_m": 0.0, "effects_allowed": false}
	rig.advance(BETWEEN_S, telemetry)
	rig.advance(BETWEEN_S, telemetry)
	var picked: Array[Dictionary] = controller._select_lamps()
	var roles := _roles(controller)
	var strips: Array = roles.keys().filter(func(key: String) -> bool: return key.begins_with("strip_spill_"))
	var landing: Array = roles.keys().filter(func(key: String) -> bool: return roles[key] == "landing")
	check("N2: %s rig: strip spill lights are STRIP, only landing beams are landing" % label, strips.size() >= 1
		and strips.all(func(key: String) -> bool: return roles[key] == "strip")
		and landing.all(func(key: String) -> bool: return key.begins_with("landing_light"))
		and controller._lamps_unclassified == 0, str(roles))
	if fitted:
		check("N2: fitted rig: the aperture lights are NAV", roles.keys().any(func(key: String) -> bool: return roles[key] == "nav"), str(roles))
	var kit := model.get_node("NightKit") as Node3D
	for node: Node in kit.find_children("strip_spill_*", "Light3D", true, false):
		var entry := _entry(controller, node)
		var strip := node.get_parent() as MeshInstance3D
		check("N2: %s %s stops one tape width out" % [label, node.name], not entry.is_empty()
			and is_equal_approx(float(entry.stop), Lights.strip_stop(float(strip.get_meta("lighting_width_m", 0.0)))))
	var traced := picked.filter(func(entry: Dictionary) -> bool: return int(entry.kind) == Lights.Kind.STRIP)
	check("N2: %s rig: lit strips are traced" % label, traced.size() >= 1)
	var trial := StripController.new()
	trial._model = model
	trial._bounds = controller._bounds
	trial._sun = controller._sun
	trial._native_light_sources = true
	trial._lamp_apertures = true
	trial._lamp_strips = true
	trial._emissive = Controller.Emissive.new()
	trial._emissive.engine = func(_method: StringName, _arguments: Array) -> void: pass
	trial._emissive.update(model, true)
	trial._scan_lamps()
	var selected := trial._select_lamps()
	var lines := selected.filter(func(entry: Dictionary) -> bool: return entry.has("strip_half_axis"))
	if fitted:
		check("N3: isolated tape on the fitted Stik reaches the line sampler", not lines.is_empty())
	for lamp: Dictionary in lines:
		check("N3: only real tape uses the line sampler", lamp.kind == Lights.Kind.STRIP
			and lamp.strip_half_axis.length() > 0.09 and lamp.radius_m == 0.0 and lamp.rays == 4)
	trial._emissive.clear()
	selected = trial._select_lamps()
	check("N3: %s missing emitter restores point fallback" % label,
		not selected.any(func(entry: Dictionary) -> bool: return entry.has("strip_half_axis")))
	trial.free()
	rig.dispose()
	picked = controller._select_lamps()
	picked = controller._select_lamps()
	check("N2: %s rig disposed: its lights leave the candidates" % label, not _roles(controller).keys().any(
		func(key: String) -> bool: return key.begins_with("strip_spill_") or key.begins_with("nav_spill")))
	rig.free()
	controller.retire()
	controller.free()
	(scene.world as Node).free()
