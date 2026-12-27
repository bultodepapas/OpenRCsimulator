## MP-PUB-02b. This check runs without an extension, relay or invitation.
extends SceneTree

const Shell := preload("res://app_root.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Pits := preload("res://scenery/club_pits.gd")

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
