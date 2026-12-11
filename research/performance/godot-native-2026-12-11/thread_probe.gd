## GOD / VQ. Sample from the main thread after the engine starts processing frames.
extends SceneTree

const Cal := preload("res://render/auto_calibration.gd")
const Phases := preload("res://render/frame_phases.gd")


func _initialize() -> void:
	_observe.call_deferred()


func _observe() -> void:
	var probe := Phases.new()
	if not probe.start(root):
		quit(1)
		return
	await process_frame
	await process_frame
	var config := int(ProjectSettings.get_setting("rendering/driver/threads/thread_model", 1))
	var observed := RenderingServer.is_on_render_thread()
	var calibration := Cal.uses_separate_render_thread()
	var timing := Cal.reads_timings(calibration, 110000, 100000)
	var meta := probe.metadata()
	print("THREAD_OBSERVATION ", JSON.stringify({setting = config, on_render_thread = observed,
		calibration_separate = calibration, phase_separate = meta.separate_render_thread,
		poll_after_10ms = timing, display = DisplayServer.get_name()}))
	probe.stop()
	quit(0)
