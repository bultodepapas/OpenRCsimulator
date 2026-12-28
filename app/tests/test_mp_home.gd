## MP-PUB-02b. This check runs without an extension, relay or invitation.
extends SceneTree

const Shell := preload("res://app_root.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Pits := preload("res://scenery/club_pits.gd")
const ClubPackage := preload("res://networking/club_package.gd")

var _failed := 0
var _checks := 0
var _attempts := 0


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failed += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _missing_client() -> Node:
	_attempts += 1
	return null


func _run() -> void:
	var directory := "user://test_club_%d" % OS.get_process_id()
	_check("Windows sidecars", ClubPackage.location("D:/Game/OpenRC Simulator.exe", "Windows")
		== "D:/Game/experimental-club")
	_check("Mac sidecars outside bundle", ClubPackage.location(
		"/Applications/OpenRC Simulator.app/Contents/MacOS/OpenRC Simulator", "macOS")
		== "/Applications/experimental-club")
	_check("Linux sidecars", ClubPackage.location("/games/openrc-simulator.x86_64", "Linux")
		== "/games/experimental-club")
	for platform: String in ClubPackage.FILES:
		var pins := {}
		for file: String in ClubPackage.FILES[platform]:
			var path := directory.path_join(file)
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			_write(path, file)
			pins[file] = FileAccess.get_sha256(path)
		_check("complete package offers Club", ClubPackage.installed(directory, platform))
		_check("matching pins allow load", ClubPackage.installed(directory, platform, pins))
		for file: String in ClubPackage.FILES[platform]:
			var path := directory.path_join(file)
			DirAccess.remove_absolute(path)
			_check("missing file disables Club", not ClubPackage.installed(directory, platform))
			_write(path, "modified")
			_check("changed file blocks loading", not ClubPackage.installed(directory, platform, pins))
			_write(path, file)
		for file: String in ClubPackage.FILES[platform]:
			DirAccess.remove_absolute(directory.path_join(file))
	for folder in ["cloudflare-quiche/0.30.2/lib", "cloudflare-quiche/0.30.2", "cloudflare-quiche", ""]:
		DirAccess.remove_absolute(directory.path_join(folder))
	var driver := UiDriver.new(self)
	var prefs := "user://test_mp_home_%d.cfg" % OS.get_process_id()
	for enabled in [false, true]:
		var app: Shell = preload("res://app_root.tscn").instantiate()
		app.user_args = PackedStringArray()
		app.preferences_path = prefs
		if enabled:
			app.online_factory = _missing_client
		root.add_child(app)
		await driver.settle()
		var screen := app.home
		var preview := app.home_scene
		_check("only an explicit launcher adds Online", (screen.online_button != null) == enabled)
		if enabled:
			_check("experimental status visible before opening", screen.online_button.text.contains("Experimental"))
		var aircraft: String = screen.aircraft_id
		screen._page_buttons[1].pressed.emit()
		screen.set_hangar_filter("boat")
		var index: int = screen._catalog_ids.find(Shell.VehicleRoster.BOAT_ID)
		_check("boat is offered in the Hangar", index >= 0 and screen._catalog_buttons[index].visible)
		screen._catalog_buttons[index].pressed.emit()
		await driver.settle()
		_check("boat selects local lake without changing the airplane", screen.activity_id == Shell.VehicleRoster.BOAT_ID
			and screen.aircraft_id == aircraft and not screen.fly_button.disabled)
		if enabled:
			_check("Club is unavailable for the speedboat", screen.online_button.disabled)
		screen.online_requested.emit()
		await driver.settle()
		_check("no online fallback from the boat", _attempts == 0 and app.online == null)
		screen.set_hangar_filter("all")
		app.set_aircraft(aircraft)
		if enabled:
			_check("airplane restores Club entry", not screen.online_button.disabled)
		_check("no attempted connection on Home", _attempts == 0)
		var visit := Pits.selection(true)
		screen.online_requested.emit()
		await driver.settle()
		_check("guarded launch", _attempts == int(enabled))
		_check("a missing client leaves the same usable Home", app.screens.is_top("home")
			and app.home == screen and app.home_scene == preview and app.online == null
			and app.flight == null and not screen.fly_button.disabled)
		_check("no networking code is required", not ResourceLoader.has_cached("res://networking/club_launcher.gd")
			and not ClassDB.class_exists("OpenRCClubClient"))
		_check("stock scenery override scoped to the activity", not Pits.stock_inventory and Pits.selection(true) == visit)
		await driver.close_app(app)
	if FileAccess.file_exists(prefs):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs))
	print("MP-PUB offline Home: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _write(path: String, content: String) -> void:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	handle.store_string(content)
	handle.close()
