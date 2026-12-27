## Explicit opt-in only. The wrapper stages the extension beside this script.
extends SceneTree

const Launcher := preload("res://networking/club_launcher.gd")
const UiInput := preload("res://ui/ui_input.gd")
var launcher := Launcher.new()
var work := ""


func _initialize() -> void:
	UiInput.isolate_joypads()
	_launch.call_deferred()


func _launch() -> void:
	work = ProjectSettings.globalize_path(get_script().resource_path.get_base_dir())
	var runway := false
	var device := -1
	for arg in OS.get_cmdline_user_args():
		if arg == "--runway":
			runway = true
		elif arg.begins_with("--device=") and arg.trim_prefix("--device=").is_valid_int():
			device = arg.trim_prefix("--device=").to_int()
			if device < 0 or device > 2147483647:
				_finish("Invalid controller ID.")
				return
		else:
			_finish("Invalid Club launcher option.")
			return
	if not Launcher.ClubFlight.load_client(work):
		_finish("Could not load the optional Club client.")
		return
	auto_accept_quit = false
	launcher.finished.connect(_finish)
	root.close_requested.connect(launcher.request_end)
	root.add_child(launcher)
	launcher.launch(work, OS.get_environment("OPENRC_MP_INVITATION"), runway, device)


func _finish(reason: String) -> void:
	if not reason.is_empty():
		printerr(reason)
	quit(0 if reason.is_empty() else 1)
