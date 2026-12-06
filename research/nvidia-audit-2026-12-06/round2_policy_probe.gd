extends SceneTree
## Research witnesses and controls; no rendered GPU, SDK, real menu or performance execution.

const Calibration := preload("res://render/auto_calibration.gd")
const Report := preload("res://render/auto_graphics_report.gd")
const Gate := preload("res://render/pipeline_cache_gate.gd")

class AuditSession extends RefCounted:
	var sim := {"paused": false}
	var held := false
	func hold_for_menu() -> void:
		held = true
		sim.paused = true

class AuditFlight extends Node:
	var session := AuditSession.new()

class AuditApp extends Node:
	var flight: Node
	var ground_vehicle: Node3D
	var _loading_active := false

var _checks := 0
var _observed := 0
var _results: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _record(label: String, expected_observation: bool, data: Dictionary) -> void:
	_checks += 1
	if expected_observation:
		_observed += 1
	else:
		printerr("R2 observation differed: " + label)
	_results[label] = {"observed": expected_observation, "data": data}


func _samples(value: float) -> PackedFloat64Array:
	var values := PackedFloat64Array()
	values.resize(Calibration.MIN_SAMPLES)
	values.fill(value)
	return values


func _run() -> void:
	var low_gpu := _samples(1.0)
	var incomplete_aux := Calibration.evaluate(low_gpu, true, "forward_plus")
	_record("calibration_helper_accepts_missing_auxiliary_coverage",
		incomplete_aux.complete and incomplete_aux.scene_offset == 1 and not incomplete_aux.cpu_bound,
		{"classification": "pure_function_boundary_not_normal_collector_reachability", "gpu_samples": low_gpu.size(),
		"cpu_samples": 0, "interval_samples": 0, "verdict": incomplete_aux})
	var cpu_control := Calibration.evaluate(low_gpu, true, "forward_plus", _samples(20.0), _samples(25.0))
	_record("adequate_cpu_pressure_blocks_promotion", cpu_control.cpu_bound and cpu_control.scene_offset == 0,
		{"classification": "existing_correct_behavior_control", "verdict": cpu_control})
	var inputs := {"adapter": "NVIDIA GeForce RTX 3090", "os": "Windows", "arm64": false,
		"screen": Vector2i(1920, 1080), "usable": Vector2i(1920, 1080), "scale": 1.0,
		"refresh": 60.0, "cpu_threads": 8, "forward_plus": false}
	var decision := Report.decide(inputs)
	var report := {"inputs": {"rendering_method": "gl_compatibility",
		"gpu": Report.GpuCapability.lookup(inputs.adapter)}, "decisions": decision,
		"applied": {"saved_renderer_mode": {"mode": "auto", "renderer": ""},
		"scene_detail_automatic": {"level": "medium"}, "calibration": {}}}
	var summary := Report.player_summary(report)
	_record("player_summary_reports_model_renderer",
		decision.renderer == "high" and summary.mode == "high",
		{"classification": "descriptive_model_runtime_distinction_not_by_itself_a_defect_or_live_UI_test", "model_renderer": decision.renderer,
		"supplied_runtime_renderer": "gl_compatibility", "summary": summary})

	var app := AuditApp.new()
	app.name = "AppRoot"
	root.add_child(app)
	var flight := AuditFlight.new()
	app.add_child(flight)
	app.flight = flight
	var gate: Node = Gate.new()
	root.add_child(gate)
	var initial_chunk: float = float(gate._idle_chunk_mb)
	gate._process(0.0)
	_record("live_flight_defers_pipeline_cache", Gate.flight_running(self) and gate._deferring,
		{"classification": "existing_correct_behavior_control", "chunk_mb": ProjectSettings.get_setting(Gate.SETTING)})
	flight.session.hold_for_menu()
	gate._process(0.0)
	_record("held_session_with_unpaused_tree_keeps_deferring",
		not paused and flight.session.sim.paused and Gate.flight_running(self) and gate._deferring,
		{"classification": "synthetic_menu_hold_state_source_chain_checked_separately", "tree_paused": paused,
		"session_held": flight.session.held, "simulation_paused": flight.session.sim.paused,
		"chunk_mb": ProjectSettings.get_setting(Gate.SETTING)})
	paused = true
	gate._process(0.0)
	_record("tree_pause_restores_pipeline_cache_threshold", not Gate.flight_running(self) and not gate._deferring,
		{"classification": "existing_correct_behavior_control", "chunk_mb": ProjectSettings.get_setting(Gate.SETTING)})
	paused = false
	app._loading_active = true
	gate._process(0.0)
	_record("loading_restores_pipeline_cache_threshold", not Gate.flight_running(self) and not gate._deferring,
		{"classification": "existing_correct_behavior_control", "chunk_mb": ProjectSettings.get_setting(Gate.SETTING)})
	gate.free()
	app.free()
	ProjectSettings.set_setting(Gate.SETTING, initial_chunk)
	print("NV_R2_JSON " + JSON.stringify({"engine": Engine.get_version_info().string,
		"scope": "Linux headless software fixtures; no SDK, GPU, real menu or pipeline-cache I/O",
		"cases": _results}))
	print("NV_R2_PROBE checks=%d observed=%d" % [_checks, _observed])
	quit(0 if _checks == 7 and _observed == 7 else 1)
