extends SceneTree
## VQ-RT-S3: the magnifier inset holds the ray-traced aircraft shadow in yield (main.gd
## _hold_ray_tracing_for_magnifier), so the aircraft casts into the shadow maps while the inset, which has no
## composite, draws it. Covers nested holds, repeated frames, an inset opened before the mode binds, closing while
## suspended, and a mode retired or replaced while yielded. Headless, no GPU: nothing is traced.

const Controller := preload("res://render/ray_tracing/controller.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Helicopter := preload("res://aircraft/hx700_model.gd")
const Cue := preload("res://render/vehicle_shadow_cue.gd")

class TestRegistry extends "res://render/ray_tracing/scene_registry.gd":
	func commit(_instances: Variant = null, _frame_spheres: Variant = null) -> bool:
		return true

class TestFlight extends "res://main.gd":
	func _user_args() -> Dictionary:
		return {}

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
	_test_script_sources()
	_test_helicopter()
	_test_nesting()
	_test_inset_while_active()
	_test_inset_before_bind()
	_test_composite_handoff()
	_test_active_source_changes()
	_test_closed_while_suspended()
	_test_retired_or_replaced()
	Controller._claim = null
	print("RT magnifier hold: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _objects() -> Dictionary:
	var model := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	model.add_child(mesh)
	return {"airplane": {"root": model}, "model": model, "mesh": mesh, "camera": Camera3D.new(),
		"sun": DirectionalLight3D.new()}


func _controller(objects: Dictionary, state: int) -> Node:
	var controller: Node = Controller.new()
	controller._model = objects.model
	Controller.Projected.collect(objects.model, -INF, Callable(), false, controller._remember_source)
	controller._camera = objects.camera
	controller._sun = objects.sun
	controller.state = state
	return controller


func _test_script_sources() -> void:
	var objects := _objects()
	var rotor := Node3D.new()
	rotor.name = "propeller"
	objects.model.add_child(rotor)
	var hub := MeshInstance3D.new()
	hub.mesh = BoxMesh.new()
	hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	rotor.add_child(hub)
	var blade := MeshInstance3D.new()
	blade.mesh = BoxMesh.new()
	blade.set_meta(Controller.Projected.ARTICULATED_META, true)
	blade.set_meta(Controller.Projected.ROTOR_META, true)
	blade.visible = false
	rotor.add_child(blade)
	var controller := _controller(objects, Controller.State.READY)
	_activate(controller)
	check("the bound hidden blade leaves raster but the excluded hub keeps its casting mode",
		blade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not _casts(objects)
		and hub.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		and not hub.has_meta(Controller.PRIOR_CAST_META))
	controller.yield_ownership()
	blade.visible = true
	controller.resume()
	_activate(controller)
	check("a visible blade is retaken without claiming the hub", controller._owned.has(blade)
		and not controller._owned.has(hub))
	controller.yield_ownership()
	blade.mesh = SphereMesh.new()
	controller.resume()
	check("changed geometry refuses the stale handoff and leaves raster intact",
		not controller._take_casting() and controller.state == Controller.State.FAILED and _casts(objects)
		and blade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_free(objects, [controller])


func _test_helicopter() -> void:
	var built := Helicopter.build()
	if not built.get("root") is Node3D:
		check("the stock HX-700 builds", false)
		return
	var rotors := Cue.helicopter_rotors(built)
	Controller.Projected.tag_articulation(built)
	for pivot: Node3D in rotors:
		Controller.Projected.tag_rotor(pivot)
	var original := {}
	for mesh: MeshInstance3D in built.root.find_children("*", "MeshInstance3D", true, false):
		original[mesh] = mesh.cast_shadow
	var objects := {"model": built.root, "sun": DirectionalLight3D.new(), "camera": Camera3D.new()}
	var controller := _controller(objects, Controller.State.READY)
	_activate(controller)
	for pivot: Node3D in rotors:
		var blades := 0
		var intact := true
		for part: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
			if part.has_meta(Controller.Projected.ARTICULATED_META) and original[part] != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				blades += int(controller._owned.has(part))
			else:
				intact = intact and part.cast_shadow == original[part]
		check("HX-700 handoff takes blades and preserves the rest of " + str(pivot.name), blades > 0 and intact)
	controller.yield_ownership()
	check("HX-700 yield restores all original modes", original.keys().all(
		func(part: MeshInstance3D) -> bool: return part.cast_shadow == original[part]))
	_free(objects, [controller])


## An owned aircraft: its mesh is out of the shadow maps, as after a confirmed traced frame.
func _activate(controller: Node) -> void:
	controller.state = controller.State.READY
	controller._take_casting()
	controller.state = controller.State.ACTIVE
	controller.reason = ""


func _casts(objects: Dictionary) -> bool:
	return (objects.mesh as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _free(objects: Dictionary, nodes: Array) -> void:
	for node: Node in nodes:
		if is_instance_valid(node):
			node.free()
	for key: String in ["camera", "sun", "model"]:
		(objects[key] as Node).free()


func _test_nesting() -> void:
	var objects := _objects()
	var controller := _controller(objects, Controller.State.READY)
	controller.yield_ownership()
	controller.yield_ownership()
	check("two yields hold twice", controller._held and controller._hold_depth == 2)
	controller.resume()
	check("one resume leaves the other hold", controller._held and controller._hold_depth == 1
		and not controller._take_casting())
	controller._confirmed_from = 7
	controller.resume()
	check("the last resume releases and restarts the confirmation", not controller._held
		and controller._hold_depth == 0 and controller._confirmed_from == -1)
	controller.resume()
	check("an unmatched resume is harmless", not controller._held and controller._hold_depth == 0)
	_free(objects, [controller])


func _test_inset_while_active() -> void:
	var objects := _objects()
	var controller := _controller(objects, Controller.State.READY)
	_activate(controller)
	var flight := TestFlight.new()
	flight._ray_tracing = controller
	check("an owned aircraft is out of the shadow maps", controller.owns_aircraft() and not _casts(objects))
	for _frame: int in 5:
		flight._hold_ray_tracing_for_magnifier(true)
	check("the open inset yields once, however many frames it stays", controller._hold_depth == 1
		and controller.state == Controller.State.SUSPENDED and controller.reason == "yielded")
	check("the aircraft casts into the shadow maps while the inset shows", _casts(objects)
		and not controller.owns_aircraft())
	# A shadow rebind while the inset is open (main.gd _bind_aircraft_shadow) must not end the inset's hold.
	controller.yield_ownership()
	controller.resume()
	check("a nested rebind keeps the inset's hold", controller._held and controller.state == Controller.State.SUSPENDED
		and not controller._take_casting() and _casts(objects))
	flight._hold_ray_tracing_for_magnifier(false)
	check("closing the inset resumes: READY, awaiting a new confirmation", not controller._held
		and controller._hold_depth == 0 and controller.state == Controller.State.READY
		and controller.reason == "preparing" and _casts(objects))
	flight._hold_ray_tracing_for_magnifier(false)
	check("a closed inset does not resume twice", controller._hold_depth == 0 and controller.state == Controller.State.READY)
	check("after the inset the aircraft can be taken again", controller._take_casting() and not _casts(objects))
	controller._restore_casting()
	flight._ray_tracing = null
	_free(objects, [flight, controller])


func _test_inset_before_bind() -> void:
	var objects := _objects()
	var controller := _controller(objects, Controller.State.BINDING)
	var flight := TestFlight.new()
	flight._ray_tracing = controller
	var finished: Array[String] = []
	controller.bind_finished.connect(func(error: String) -> void: finished.append(error))
	flight._hold_ray_tracing_for_magnifier(true)
	check("an inset opened while binding holds", controller._held and controller.state == Controller.State.BINDING)
	controller._bound = true # the render thread finished the bind
	controller._pre_draw()
	check("the bind still completes", controller.state == Controller.State.READY and finished == [""])
	check("held: nothing is traced over the shadow-map shadow", not controller._scene_live
		and controller._effect != null and not controller._effect.enabled and controller._frames_submitted == 0)
	controller._pre_draw()
	check("held frames stay untraced and unconfirmed", controller.state == Controller.State.READY
		and not controller._scene_live and _casts(objects))
	flight._hold_ray_tracing_for_magnifier(false)
	check("closing the inset releases the hold", not controller._held and controller.state == Controller.State.READY)
	controller.retire()
	flight._ray_tracing = null
	_free(objects, [flight, controller])


## VQ-RT-S3: drive the real pre-draw transitions, simulating only GPU completion and failure.
func _test_composite_handoff() -> void:
	var objects := _objects()
	root.add_child(objects.model)
	root.add_child(objects.sun)
	ShadowSettings.apply({"shadow_technique": "native"})
	ShadowSettings.apply_sun(objects.sun, true)
	var controller := _controller(objects, Controller.State.BINDING)
	controller._registry = TestRegistry.new()
	controller._bound = true
	for phase: String in ["initial", "after inset"]:
		controller._pre_draw()
		var effect: CompositorEffect = controller._effect
		for frame in Controller.CONFIRM_FRAMES:
			controller._pre_draw()
			check("%s, confirmation frame %d: trace with raster alone visible" % [phase, frame],
				effect.enabled and not effect.apply_shadow and _casts(objects) and not controller.owns_aircraft())
			effect.traced_frames += 1
		controller._pre_draw()
		check(phase + ": replace raster on confirmation", effect.enabled and effect.apply_shadow
			and not _casts(objects) and controller.owns_aircraft())
		controller.yield_ownership()
		check(phase + ": yield restores raster", not effect.enabled and not effect.apply_shadow and _casts(objects))
		controller.resume()
	controller._pre_draw()
	controller._effect.last_error = "forced dispatch failure"
	controller._pre_draw()
	check("failed confirmation leaves raster active", controller.state == Controller.State.FAILED
		and _casts(objects) and not controller._effect.enabled and not controller._effect.apply_shadow)
	controller.retire()
	_free(objects, [controller])
	ShadowSettings.apply({})


func _test_active_source_changes() -> void:
	for change: String in ["replace", "remove", "reparent", "hinge", "free"]:
		var objects := _objects()
		root.add_child(objects.model)
		root.add_child(objects.sun)
		ShadowSettings.apply_sun(objects.sun, true)
		var controller := _controller(objects, Controller.State.BINDING)
		controller._registry = TestRegistry.new()
		controller._bound = true
		controller._pre_draw()
		controller._effect.traced_frames = Controller.CONFIRM_FRAMES
		controller._pre_draw()
		objects.mesh.notify_property_list_changed()
		controller._pre_draw()
		check(change + ": unchanged geometry remains traced after notification",
			controller.owns_aircraft() and not _casts(objects))
		match change:
			"replace": objects.mesh.mesh = SphereMesh.new()
			"remove": objects.model.remove_child(objects.mesh)
			"reparent": objects.mesh.reparent(root)
			"hinge":
				var hinge := Node3D.new()
				hinge.name = "elevator_hinge"
				objects.model.add_child(hinge)
				objects.mesh.reparent(hinge)
			"free": objects.mesh.free()
		controller._pre_draw()
		check(change + ": an invalid snapshot leaves native casting on before drawing",
			controller.state == Controller.State.FAILED and not controller._effect.enabled
			and not controller.owns_aircraft() and (change == "free" or _casts(objects)))
		controller.retire()
		if change in ["remove", "reparent"]:
			objects.mesh.free()
		_free(objects, [controller])


func _test_closed_while_suspended() -> void:
	var objects := _objects()
	var controller := _controller(objects, Controller.State.SUSPENDED)
	controller.reason = "native_shadows_inactive"
	var flight := TestFlight.new()
	flight._ray_tracing = controller
	flight._hold_ray_tracing_for_magnifier(true)
	check("an inset opened while suspended holds and keeps the reason", controller._held
		and controller.state == Controller.State.SUSPENDED and controller.reason == "native_shadows_inactive")
	flight._hold_ray_tracing_for_magnifier(false)
	check("closing it leaves the suspension to the frame's own checks", not controller._held
		and controller.state == Controller.State.SUSPENDED and controller.reason == "native_shadows_inactive")
	_activate(controller)
	flight._hold_ray_tracing_for_magnifier(true)
	check("opened again while active: yielded", controller.state == Controller.State.SUSPENDED
		and controller.reason == "yielded" and _casts(objects))
	flight._hold_ray_tracing_for_magnifier(false)
	check("closed while suspended by the yield: READY, aircraft still in the shadow maps", not controller._held
		and controller.state == Controller.State.READY and _casts(objects))
	flight._ray_tracing = null
	_free(objects, [flight, controller])


func _test_retired_or_replaced() -> void:
	var objects := _objects()
	var first := _controller(objects, Controller.State.READY)
	_activate(first)
	var flight := TestFlight.new()
	flight._ray_tracing = first
	flight._hold_ray_tracing_for_magnifier(true)
	first.retire() # a break-up retires the mode while the inset is open
	check("retired while yielded: the aircraft casts and the mode is over", first.state == Controller.State.RETIRED
		and _casts(objects) and not first.owns_aircraft())
	flight._hold_ray_tracing_for_magnifier(false)
	check("closing the inset after retirement is harmless", first.state == Controller.State.RETIRED
		and not first._held and first._hold_depth == 0)
	flight._hold_ray_tracing_for_magnifier(true)
	check("a retired controller ignores the inset", first._hold_depth == 0 and first.state == Controller.State.RETIRED)
	flight._hold_ray_tracing_for_magnifier(false)
	var second := _controller(objects, Controller.State.READY)
	flight._ray_tracing = second
	flight._hold_ray_tracing_for_magnifier(true)
	var third := _controller(objects, Controller.State.READY)
	flight._ray_tracing = third
	flight._hold_ray_tracing_for_magnifier(true)
	check("a replaced controller is released and the new one held", not second._held and third._hold_depth == 1)
	third.free()
	flight._ray_tracing = null
	flight._hold_ray_tracing_for_magnifier(false)
	check("a freed holder is ignored without a call", flight._magnifier_ray_tracing_hold == null
		or flight._magnifier_ray_tracing_hold.get_ref() == null)
	_free(objects, [flight, first, second])
