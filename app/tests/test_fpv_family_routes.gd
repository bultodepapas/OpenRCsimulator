## CAM-FPV-01e. Exercise the same argument dispatch as a launched application.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Backend := preload("res://render/camera/fpv_native_optics.gd")
var failed := 0


func _check(ok: bool, text: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL FPV family route: ", text)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ui := Driver.new(self)
	for selector: String in ["--vehicle=mt8-bisonte", "--airship=historico", "--multirotor=openrc-fpv5-x1"]:
		var args := PackedStringArray(["--fpv-optics=gdscript_reference", selector])
		var app := AppRoot.new()
		app.user_args = args
		root.add_child(app)
		await process_frame
		var activity := app.ground_vehicle
		_check(activity != null and app.flight == null and app.home == null, selector + " starts its own activity directly")
		if activity != null:
			_check(activity.fpv_optics_options == {"backend": "gdscript_reference", "experimental_macos": false},
				selector + " forwards selection independently of physics or saved preferences")
		await ui.close_app(app)
	var ordinary := PackedStringArray(["--aircraft=p51d-mustang-120", "--fpv-optics=native_gdextension"])
	var untouched := Backend.launch_options(ordinary, true)
	_check(untouched.ok and untouched.route_args == ordinary and untouched.options.is_empty(), "fixed-wing owns its existing arguments")
	for bad: PackedStringArray in [PackedStringArray(["--vehicle=monster-car-2", "--fpv-optics=unknown"]),
			PackedStringArray(["--airship=historico", "--fpv-optics=gdscript_reference", "--fpv-optics=gdscript_reference"]),
			PackedStringArray(["--multirotor=openrc-fpv5-x1", "--experimental-fpv-macos=3"])]:
		_check(not Backend.launch_options(bad, true).ok, "reject invalid or duplicate options at dispatch")
	print("FPV family routes: %d failed" % failed)
	quit(1 if failed else 0)
