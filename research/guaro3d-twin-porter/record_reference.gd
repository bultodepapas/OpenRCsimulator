extends SceneTree
## Retain a short complete reference baseline before experimental data tuning.
const Flight := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Log := preload("res://sim/flight_log.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	var field := Field.load_from()
	var session := Flight.new()
	session.input_enabled = false
	session.crash_auto_restart = false
	session.setup_stage_backend("gdscript_reference")
	session.setup(Catalog.data_for("guaro3d-twin-porter", "pack"), "guaro3d-twin-porter")
	if output.is_empty() or not field.ok or not session.set_field(field.field):
		push_error("Reference baseline setup failed")
		quit(1)
		return
	session.start_choice = Flight.START_AIRBORNE
	session.reset()
	var writer := Log.new(session)
	if not session.start_error.is_empty() or writer.start(output) != OK:
		push_error("Reference baseline start failed: " + session.start_error)
		quit(1)
		return
	for tick in 240:
		if not session._session_after_input(): break
		session.sim.step()
	var ok: bool = session.sim.tick == 240 and writer.stop("GTP reference baseline") == OK
	session.free()
	print("GTP_REFERENCE_RECORDED" if ok else "GTP_REFERENCE_FAILED")
	quit(0 if ok else 1)
