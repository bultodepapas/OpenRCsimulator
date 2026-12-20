extends SceneTree
## UI-39-S3: measured Home build costs are conservative, survive a restart only for the same build and
## device, and admit startup staging when no cooked cost covers the device.

const BuildCosts := preload("res://ui/home_preview_build_costs.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const PATH := "user://test_home_preview_costs.cfg"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	BuildCosts.enabled = true
	BuildCosts.path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	BuildCosts.clear()
	_estimates()
	_persistence()
	await _staging()
	BuildCosts.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	BuildCosts.path = BuildCosts.PATH
	BuildCosts.enabled = false
	print("Home preview build costs: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _estimates() -> void:
	_check("an unmeasured appearance has no cost", BuildCosts.usec("mt8-bisonte", "") == -1)
	BuildCosts.record("mt8-bisonte", "", 40_000)
	_check("a first sample is the estimate", BuildCosts.usec("mt8-bisonte", "") == 40_000)
	BuildCosts.record("mt8-bisonte", "", 90_000)
	_check("a slower sample replaces the estimate at once", BuildCosts.usec("mt8-bisonte", "") == 90_000)
	BuildCosts.record("mt8-bisonte", "", 10_000)
	_check("a faster sample lowers it gradually", BuildCosts.usec("mt8-bisonte", "") == 70_000)
	BuildCosts.record("mt8-bisonte", "", -5)
	BuildCosts.record("mt8-bisonte", "", BuildCosts.MAX_USEC + 1)
	_check("implausible samples are ignored", BuildCosts.usec("mt8-bisonte", "") == 70_000)
	BuildCosts.record("mt8-bisonte", "azul_glaciar", 25_000)
	_check("each paint has its own cost", BuildCosts.usec("mt8-bisonte", "azul_glaciar") == 25_000)
	SkinQuality.mode = "low"
	_check("another skin tier needs its own measurement", BuildCosts.usec("mt8-bisonte", "") == -1)
	BuildCosts.record("mt8-bisonte", "", 12_000)
	SkinQuality.mode = SkinQuality.FOLLOW
	_check("reverting keeps the first tier's cost", BuildCosts.usec("mt8-bisonte", "") == 70_000)


func _persistence() -> void:
	BuildCosts.save()
	_check("the profile file is written", FileAccess.file_exists(PATH))
	BuildCosts.clear()
	_check("a restart reads the same build's costs", BuildCosts.usec("mt8-bisonte", "") == 70_000)
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("costs", "identity", "another build")
	cfg.save(PATH)
	BuildCosts.clear()
	_check("another build, renderer or device starts empty", BuildCosts.usec("mt8-bisonte", "") == -1)
	cfg.set_value("costs", "identity", BuildCosts.identity())
	cfg.set_value("costs", "usec", {BuildCosts._key("mt8-bisonte", ""): "fast",
		BuildCosts._key("openrc-fpv5-x1", ""): 0, BuildCosts._key("rc-blimp-5m", "tiburon-blanco"): 1234})
	cfg.save(PATH)
	BuildCosts.clear()
	_check("malformed rows are dropped", BuildCosts.usec("mt8-bisonte", "") == -1 and BuildCosts.usec("openrc-fpv5-x1", "") == -1
		and BuildCosts.usec("rc-blimp-5m", "tiburon-blanco") == 1234)
	BuildCosts.enabled = false
	_check("disabled costs read nothing", BuildCosts.usec("rc-blimp-5m", "tiburon-blanco") == -1)
	BuildCosts.enabled = true


func _staging() -> void:
	var home: Node3D = load("res://ui/home_scene.gd").new()
	root.add_child(home)
	await process_frame
	var deadline := Time.get_ticks_usec() + 4_000_000
	_check("an unmeasured appearance is not staged", not home.stage_startup_preview("openrc-fpv5-x1", "", deadline))
	BuildCosts.record("openrc-fpv5-x1", "", 30_000)
	_check("a measured appearance is staged under the cover", home.stage_startup_preview("openrc-fpv5-x1", "", deadline))
	var staged: Dictionary = home._preview_models.get("openrc-fpv5-x1", {})
	_check("the staged model stays detached until selected", not staged.is_empty() and staged.root.get_parent() == null)
	_check("staging records its own cost", BuildCosts.usec("openrc-fpv5-x1", "") > 0)
	BuildCosts.record("mt8-bisonte", "", 3_000_000)
	_check("a cost beyond the remaining cover is refused",
		not home.stage_startup_preview("mt8-bisonte", "", Time.get_ticks_usec() + 2_000_000))
	home.show_aircraft("openrc-fpv5-x1")
	_check("selecting a staged model reuses it", home.airplane.root == staged.root and staged.root.get_parent() == home)
	home.free()
	load("res://ui/home_scene.gd").discard_parked_preview()
	await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: " + label)
