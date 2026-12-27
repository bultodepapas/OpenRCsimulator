## MP-PUB-02b. Advertise only the installed desktop experiment. No extension,
## invitation or network activity is needed to start an offline flight.
extends Node

const FILES := {
	"Linux": ["codec.gdextension", "codec.so", "cloudflare-quiche/0.30.2/lib/libopenrc_quiche.so"],
	"Windows": ["codec.gdextension", "codec.dll", "openrc_quiche.dll"],
	"macOS": ["codec.gdextension", "codec.dylib", "cloudflare-quiche/0.30.2/lib/libopenrc_quiche.dylib"],
}
const PINS := "res://club_files.json"

var _directory := ""
var _loaded := false


func _ready() -> void:
	if not OS.has_feature("template_release") or not FILES.has(OS.get_name()):
		return
	if OS.get_name() == "macOS" and not OS.has_feature("arm64"):
		return
	var app := get_parent()
	if app.online_factory.is_valid() or not app.user_args.is_empty():
		return
	_directory = location(OS.get_executable_path(), OS.get_name())
	if FileAccess.file_exists(PINS) and installed(_directory, OS.get_name()):
		app.online_factory = _open
	var check := OS.get_environment("OPENRC_CLUB_PACKAGE_CHECK")
	if DisplayServer.get_name() == "headless" and check in ["offline", "installed"]:
		_check_home.call_deferred(check == "installed")


static func location(executable: String, platform: String) -> String:
	var root := executable.get_base_dir()
	if platform == "macOS":
		# Keep native libraries next to the signed app, outside its sealed contents.
		root = root.get_base_dir().get_base_dir().get_base_dir()
	return root.path_join("experimental-club")


static func installed(directory: String, platform: String, pins: Dictionary = {}) -> bool:
	if not FILES.has(platform):
		return false
	for path: String in FILES[platform]:
		var file := directory.path_join(path)
		if not FileAccess.file_exists(file):
			return false
		if not pins.is_empty() and (not pins.has(path) or FileAccess.get_sha256(file) != pins[path]):
			return false
	return true


func _open() -> Node:
	# Trust only the hashes in the game's own pack. An invitation never
	# supplies an extension, a library search path or a replacement pin.
	var pins: Variant = JSON.parse_string(FileAccess.get_file_as_string(PINS))
	if not pins is Dictionary or pins.is_empty() or not installed(_directory, OS.get_name(), pins):
		return null
	var launcher: Script = load("res://networking/club_launcher.gd")
	if not _loaded:
		_loaded = launcher.ClubFlight.load_client(_directory)
	if not _loaded:
		return null
	# The installation may be read-only. Never stage keys beside the game.
	return launcher.new(OS.get_user_data_dir())


func _check_home(expected: bool) -> void:
	var app := get_parent()
	while app.home_build_pending or not app.home:
		await get_tree().process_frame
	var button: Button = app.home.online_button
	var ok: bool = not ClassDB.class_exists("OpenRCClubClient") and (button != null) == expected
	if ok and expected:
		ok = button.is_visible_in_tree() and not button.disabled
	if ok and expected:
		button.pressed.emit()
		while app._home_preparation_route_pending:
			await get_tree().process_frame
		ok = app.online != null and app.online.lobby.visible and ClassDB.class_exists("OpenRCClubClient")
		if ok:
			app.online.lobby.exit_button.pressed.emit()
			while app.online or app.home_build_pending:
				await get_tree().process_frame
	ok = ok and app.screens.is_top("home") and app.home != null and not app.home.fly_button.disabled
	print("MP-PUB package installed=", expected, " home_return=", ok)
	get_tree().quit(0 if ok else 1)
