## Characterize the two consumers against an independent caller-ID witness.
extends SceneTree

const Calibration := preload("res://render/auto_calibration.gd")
const Phases := preload("res://render/frame_phases.gd")


class Witness:
	extends RefCounted
	var lock := Mutex.new()
	var thread := -1

	func capture() -> void:
		lock.lock()
		thread = OS.get_thread_caller_id()
		lock.unlock()

	func read() -> int:
		lock.lock()
		var result := thread
		lock.unlock()
		return result


func _initialize() -> void:
	_sample.call_deferred()


func _sample() -> void:
	var main := OS.get_main_thread_id()
	if OS.get_thread_caller_id() != main:
		quit(1)
		return
	var phases := Phases.new()
	if not phases.start(root):
		quit(1)
		return
	var instance := Calibration.new(root, "audit")
	var saved: bool = instance._separate_render_thread
	instance.free()
	var witness := Witness.new()
	RenderingServer.call_on_render_thread(witness.capture)
	for i in 120:
		await process_frame
		if witness.read() != -1:
			break
	var renderer := witness.read()
	var reported := RenderingServer.is_on_render_thread()
	var meta := phases.metadata()
	phases.stop()
	if renderer == -1 or reported != (renderer == main):
		quit(1)
		return
	print("THREAD_MATRIX ", JSON.stringify({
		setting = int(ProjectSettings.get_setting("rendering/driver/threads/thread_model", 1)),
		separate = renderer != main, calibration = saved, phases = meta.separate_render_thread,
		poll_10_ms = Calibration.reads_timings(saved, 110000, 100000),
		poll_50_ms = Calibration.reads_timings(saved, 150000, 100000)
	}))
	quit(0)
