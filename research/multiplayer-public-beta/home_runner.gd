## MP-PUB-02b. Opt in to the Club entry on the ordinary Home screen.
extends SceneTree

const Launcher := preload("res://networking/club_launcher.gd")
const Shell := preload("res://app_root.gd")

var app: Shell
var work := ""
var _loaded := false


func _initialize() -> void:
	_launch.call_deferred()


func _launch() -> void:
	work = ProjectSettings.globalize_path(get_script().resource_path.get_base_dir())
	app = preload("res://app_root.tscn").instantiate()
	app.online_factory = _make_launcher
	app.user_args = PackedStringArray()
	if DisplayServer.get_name() == "headless":
		app.preferences_path = work.path_join("home.cfg")
	root.add_child(app)


func _make_launcher() -> Node:
	if not _loaded:
		_loaded = Launcher.ClubFlight.load_client(work)
	if not _loaded:
		return null
	return Launcher.new(work)
