## Exercise the real players and compare accepted simulation state across the sound toggle.
extends SceneTree

const Activity := preload("res://vehicles/ground/ground_scene.gd")
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id in ["mt8-bisonte", "monster-car-2"]:
		var baseline := PackedFloat64Array()
		for sound in [false, true]:
			var scene := Activity.new()
			scene.vehicle_id = id
			scene.enable_audio = sound
			scene.use_practice_fixture = true
			scene.enable_course_visual = false
			root.add_child(scene)
			scene.set_physics_process(false)
			scene.set_process(false)
			var state := _drive(scene, sound)
			scene.queue_free()
			await process_frame
			if state.is_empty() or (sound and state != baseline):
				printerr("FAIL %s audio lifecycle or simulation parity, enabled=%s" % [id, sound])
				quit(1)
				return
			baseline = state
		print("PASS %s audio lifecycle and simulation parity" % id)
	quit(0)


func _drive(scene: Activity, sound: bool) -> PackedFloat64Array:
	if not scene.startup_error.is_empty():
		return PackedFloat64Array()
	scene.session.release_pause_hold("garage")
	if not scene.session.tick_once(NEUTRAL) or not scene.session.resume():
		return PackedFloat64Array()
	scene._last_controls = NEUTRAL.duplicate()
	scene._last_controls.throttle = 0.75
	for tick in 96:
		if not scene.session.tick_once(scene._last_controls):
			return PackedFloat64Array()
		if tick % 4 == 3:
			scene._process(1.0 / 60.0)
	var state: PackedFloat64Array = scene.session.state_snapshot()
	var player := scene._car_audio()
	if not sound:
		return state if player == null else PackedFloat64Array()
	if player == null or not player.playing or player.pushed_frames <= 0:
		return PackedFloat64Array()
	for enabled in [false, true]:
		scene.handle_action("sound")
		scene._process(0.01)
		if player.playing != enabled:
			return PackedFloat64Array()
	scene.handle_action("reset")
	return state if not player.playing else PackedFloat64Array()
