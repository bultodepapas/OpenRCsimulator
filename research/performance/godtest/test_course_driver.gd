extends SceneTree
## Cross-language admission: feed the Python-resolved roster to the real driver
## without attaching it to Startup or changing application/profile state.
const Driver := preload("res://debug/godtest_driver.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	var path := OS.get_environment("OPENRC_COURSE_CATALOG_TEST")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if not path.is_empty() else null
	_check(parsed is Array and parsed.size() == 20, "twenty resolved Python course manifests supplied")
	if failures:
		quit(2)
		return
	var driver := Driver.new()
	for manifest: Dictionary in parsed:
		driver.config = manifest.duplicate(true)
		driver.requested_phases.assign(manifest.phases)
		var problem: String = driver._course_manifest_problem()
		_check(problem.is_empty(), "runtime accepts " + str(manifest.id) + ": " + problem)
		driver.requested_phases.reverse()
		_check(not driver._course_manifest_problem().is_empty(), "runtime rejects reordered lifecycle")
		driver.requested_phases.assign(manifest.phases)
		driver.config.dynamic_resolution_fps = 0
		_check(not driver._course_manifest_problem().is_empty(), "runtime rejects rendering experiments even at explicit zero")
		driver.config.erase("dynamic_resolution_fps")
		driver.config.course.kind = "unknown"
		_check(not driver._course_manifest_problem().is_empty(), "runtime rejects unknown physical kind")
	driver.config = {}
	driver.requested_phases.assign(["car_course"])
	_check(not driver._course_manifest_problem().is_empty(), "new phase requires its course contract")
	driver.requested_phases.assign(["recover"])
	_check(driver._course_manifest_problem().is_empty(), "legacy phase remains unaffected")
	driver.free()
	print("GOD_COURSE_DRIVER: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)
