## VQ-07h · opt-in Home idle cadence and the player's global frame-limit ownership.
extends SceneTree

const Budget := preload("res://render/home_render_budget.gd")
var _now := 1_000_000
var _top := true
var _ready_to_limit := false
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _drive(budget: Node, frames: int, interval_usec := 16_000) -> void:
	for _frame in frames:
		_now += interval_usec
		budget._process(0.0)


func _run() -> void:
	var original_limit := Engine.max_fps
	Engine.max_fps = 0
	var budget := Budget.new()
	budget.clock_usec = func() -> int: return _now
	budget.target_interval_ms = func() -> float: return 16.67
	budget.may_adjust = func() -> bool: return _top
	budget.window_active = func() -> bool: return true
	budget.idle_cap_eligible = func() -> bool: return _ready_to_limit
	root.add_child(budget)
	budget.set_process(false)
	_drive(budget, 400)
	_check("pending work preserves the unlimited player setting", Engine.max_fps == 0)
	_ready_to_limit = true
	_drive(budget, 120)
	_check("idle delay starts after work settles", Engine.max_fps == 0)
	_drive(budget, 120)
	_check("settled Home limits its cadence", Engine.max_fps == 30)
	var samples := budget._intervals.size()
	_drive(budget, 400, 33_333)
	_check("capped frames never enter the resolution trial", budget._step == 0 and samples == budget._intervals.size())
	root.window_input.emit(InputEventKey.new())
	_check("raw input restores unlimited before another frame", Engine.max_fps == 0)
	_drive(budget, 400)
	_top = false
	_drive(budget, 1)
	_check("cover relinquishes the cap", Engine.max_fps == 0)
	_top = true
	_drive(budget, 400)
	Engine.max_fps = 60
	_drive(budget, 1)
	_check("an external writer wins even while idle", Engine.max_fps == 60)
	_drive(budget, 400)
	_check("Home can lease the new higher setting", Engine.max_fps == 30)
	_ready_to_limit = false
	_drive(budget, 1)
	_check("speculative work restores the new setting", Engine.max_fps == 60)
	_ready_to_limit = true
	Engine.max_fps = 20
	_drive(budget, 400)
	_check("a stricter player cap stays in force", Engine.max_fps == 20)
	Engine.max_fps = 120
	_drive(budget, 400)
	_check("exit starts with an owned temporary limit", Engine.max_fps == 30)
	budget.free()
	_check("leaving Home restores 120", Engine.max_fps == 120)
	Engine.max_fps = original_limit
	print("Home idle frame cap: %d failures" % _failures)
	quit(1 if _failures else 0)
