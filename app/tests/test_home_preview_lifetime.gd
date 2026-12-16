extends SceneTree
## UI-39-S5/S7/S8: recently shown models survive a Home's replacement where memory allows; a cached miss
## resumes right after its feedback frame is drawn; a predicted detached model joins the tree hidden.

const Capacity := preload("res://ui/home_preview_capacity.gd")
const SEQUENCE := ["guaro3d-twin-porter", "moonrunner-x99", "openrc-fpv5-x1", "rc-blimp-5m", "sebart-avanti-s-a200-p100rx"]

var _checks := 0
var _failures := 0
var _pressure := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var script: Script = load("res://ui/home_scene.gd")
	Capacity.pressure_probe = func() -> bool: return _pressure
	await process_frame # the shelf is added deferred by the first Home
	await _shelf(script)
	await _after_draw(script)
	await _warm(script)
	script.discard_parked_preview()
	Capacity.override = -1
	Capacity.park_override = -1
	Capacity.pressure_probe = Callable()
	print("Home preview lifetime: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _shelf(script: Script) -> void:
	_check("headless devices park only the model on show", Capacity.park_limit() == 1)
	Capacity.override = 8
	Capacity.park_override = 4
	var first: Node3D = script.new()
	root.add_child(first)
	await process_frame
	await process_frame
	var roots := {}
	for id: String in SEQUENCE:
		first.show_aircraft(id)
		roots[id] = first.airplane.root
	first.free()
	await process_frame
	_check("the model on show is parked", script._parked.get("key", "") == SEQUENCE[4])
	_check("the next most recent models are parked up to the limit",
		script._parked_extra_order == [SEQUENCE[1], SEQUENCE[2], SEQUENCE[3]])
	_check("older models are released", not script._parked_extra.has(SEQUENCE[0]) and not is_instance_valid(roots[SEQUENCE[0]]))
	_check("parked extras wait hidden on the shelf", (roots[SEQUENCE[2]] as Node3D).get_parent().name == script.PREVIEW_SHELF
		and not (roots[SEQUENCE[2]] as Node3D).visible)
	var second: Node3D = script.new(SEQUENCE[4])
	root.add_child(second)
	await process_frame
	_check("the next Home adopts the model on show", second.airplane.root == roots[SEQUENCE[4]])
	_check("parked models count as prepared for prediction", second.preview_cached(SEQUENCE[2], ""))
	_check("prediction does not rebuild a parked model", second.stage_idle_preview(SEQUENCE[2], "", 60_000) == "skip")
	second.show_aircraft(SEQUENCE[2])
	_check("a parked model returns without a rebuild", second.airplane.root == roots[SEQUENCE[2]] and second.airplane.root.visible
		and second.airplane.root.get_parent() == second)
	_check("an adopted model leaves the shelf", not script._parked_extra.has(SEQUENCE[2]) and script._parked_extra_order.size() == 2)
	second.show_aircraft(SEQUENCE[0])
	second.free()
	await process_frame
	_check("a second replacement keeps the most recent models", script._parked.get("key", "") == SEQUENCE[0]
		and script._parked_extra_order.size() == 3 and script._parked_extra_order.back() == SEQUENCE[2])
	var released: Array[WeakRef] = []
	for key: String in script._parked_extra_order:
		released.append(weakref((script._parked_extra[key].model as Dictionary).root))
	_pressure = true
	script._release_extras_under_pressure()
	await process_frame
	_check("memory pressure releases the parked extras", script._parked_extra.is_empty()
		and released.all(func(ref: WeakRef) -> bool: return ref.get_ref() == null))
	_check("memory pressure keeps the model on show", not script._parked.is_empty())
	_pressure = false
	var shelf := root.get_node_or_null(NodePath(String(script.PREVIEW_SHELF)))
	var check: Timer = shelf.get_node_or_null("PressureCheck") if shelf != null else null
	_check("the shelf checks memory during a flight", check != null and not check.is_stopped()
		and check.process_mode == Node.PROCESS_MODE_ALWAYS)
	var pressured: Node3D = script.new(SEQUENCE[0])
	root.add_child(pressured)
	await process_frame
	pressured.show_aircraft(SEQUENCE[1])
	pressured.show_aircraft(SEQUENCE[3])
	_pressure = true
	pressured.free()
	await process_frame
	_check("a Home replaced under pressure parks only the model on show", script._parked_extra.is_empty()
		and script._parked.get("key", "") == SEQUENCE[3])
	_pressure = false
	script.discard_parked_preview()
	_check("discarding frees every parked model", script._parked.is_empty() and script._parked_extra.is_empty())


func _after_draw(script: Script) -> void:
	var home: Node3D = script.new()
	root.add_child(home)
	await process_frame
	var resumed := {frame = -1}
	var wait := func() -> void:
		await home._after_draw()
		resumed.frame = Engine.get_process_frames()
	var frame := Engine.get_process_frames()
	wait.call()
	RenderingServer.frame_post_draw.emit()
	_check("a drawn frame resumes the wait in the same step", resumed.frame == frame)
	resumed.frame = -1
	frame = Engine.get_process_frames()
	wait.call()
	await process_frame
	_check("without a draw the next step resumes it", resumed.frame == frame + 1)
	resumed.frame = -1
	wait.call()
	home._preview_drawn.emit() # a relay from the same step: nothing was drawn yet
	_check("a same-step relay does not end the wait", resumed.frame == -1)
	home.free()
	_check("leaving the tree ends the wait", resumed.frame != -1)


func _warm(script: Script) -> void:
	Capacity.override = 4
	var home: Node3D = script.new()
	root.add_child(home)
	await process_frame
	_check("nothing to warm without a detached model", not home.warm_detached_preview())
	var built: Dictionary = home._build_model(SEQUENCE[2], "")
	var source: Dictionary = home._parked_inputs(SEQUENCE[2], built, "", true)
	var pose: Dictionary = home._parked_pose(SEQUENCE[2], built, source)
	home._preview_models[SEQUENCE[2]] = built
	home._preview_geometry[SEQUENCE[2]] = home._parked_geometry(built, pose, source, true)
	home._preview_order.push_front(SEQUENCE[2])
	home.preview_pending = true
	_check("a pending selection defers warming", not home.warm_detached_preview() and built.root.get_parent() == null)
	home.preview_pending = false
	_check("a detached prediction joins the tree", home.warm_detached_preview() and built.root.get_parent() == home)
	_check("it stays hidden and disabled", not built.root.visible and built.root.process_mode == Node.PROCESS_MODE_DISABLED)
	_check("the model on show is unchanged", home.airplane.root != built.root and home.airplane.root.visible)
	home.show_aircraft(SEQUENCE[2])
	_check("selecting a warmed model shows it without a rebuild", home.airplane.root == built.root and built.root.visible)
	home.free()
	await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: " + label)
