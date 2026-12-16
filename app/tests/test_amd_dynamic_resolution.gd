extends SceneTree
## Synthetic AMD adapter names exercise stock Compatibility policy and viewport setup.
## Device performance and driver identification still require rendered hardware checks.

const Policy := preload("res://render/auto_graphics_policy.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const Cadence := preload("res://render/flight_compatibility_resolution.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var previous := DisplayPreferences.first_run_defaults
	var previous_cap := Engine.max_fps
	Engine.max_fps = 0
	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	root.add_child(view)
	for adapter: String in ["AMD Radeon(TM) Vega 8 Graphics", "AMD Radeon(TM) 610M",
			"AMD Radeon 660M (radeonsi, rembrandt, LLVM 20.1.2)"]:
		var config := _recommendation(adapter, true)
		_check(adapter + " starts at 30 FPS and 75% with lightweight settings",
			config.dynamic_resolution_fps == 30 and config.render_scale == 75
			and config.scene_detail == "low" and config.msaa_3d == Viewport.MSAA_DISABLED)
		_check_viewport(view, adapter, config, 30)
		var fixed := Policy.first_run(adapter, "Linux")
		_check(adapter + " keeps the static ceiling without a cadence path",
			fixed.get("render_scale") == 75 and not fixed.has("dynamic_resolution_fps"))

	var manual := _recommendation("AMD Radeon 780M Graphics", true)
	_check("780M starts with adaptation off", manual.dynamic_resolution_fps == 0)
	manual.dynamic_resolution_fps = 60
	manual.render_scale = 75
	_check_viewport(view, "780M manual", manual, 60)

	# The same Mesa chip token as the named 660M cannot identify a specific GPU by itself.
	for adapter: String in ["AMD Radeon(TM) Graphics", "AMD Radeon Graphics (radeonsi, rembrandt, LLVM 20.1.2)",
			"AMD Radeon Graphics (radeonsi, renoir, LLVM 20.1.2)"]:
		var fallback := _recommendation(adapter, false)
		_check(adapter + " keeps the fixed 3D scale",
			fallback.dynamic_resolution_fps == 0 and fallback.render_scale == 100)

	DisplayPreferences.first_run_defaults = previous
	Engine.max_fps = previous_cap
	view.queue_free()
	print("AMD dynamic resolution (synthetic): %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _recommendation(adapter: String, eligible: bool) -> Dictionary:
	var gpu := Policy.GpuCapability.lookup(adapter)
	_check(adapter + " manual admission", Policy.compatibility_adaptation(gpu) == eligible)
	# Supply the same renderer capability to every fixture to test the independent policy gate.
	var result := Policy.decide({adapter = adapter, os = "Linux", screen = Vector2i(1920, 1080),
		refresh = 60.0, forward_plus = false, compatibility_adaptation_supported = true})
	_check(adapter + " selects Standard", result.renderer == "standard")
	DisplayPreferences.first_run_defaults = result.first_run
	return DisplayPreferences.recommended_defaults()


func _check_viewport(view: SubViewport, adapter: String, config: Dictionary, target: int) -> void:
	Reconstruction.apply(view, config, {high = false})
	var controller := Cadence.new()
	controller.tick(view, 1, true, config)
	var status: Dictionary = view.get_meta(Cadence.STATUS_META, {})
	_check(adapter + " starts observing at the requested target",
		status.get("state") == "observing" and status.get("target_fps") == target
		and status.get("saved_ceiling") == 0.75 and view.scaling_3d_scale == 0.75
		and view.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR)
	controller.stop(view)


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: ", label)
