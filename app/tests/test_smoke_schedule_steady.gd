## SM-26: skipping a steady entry's unchanged ticks leaves every scheduler result and runtime state identical to
## evaluating each 240 Hz tick, for every mode, palette and activation policy, under seeded random inputs.
extends SceneTree

const Schedule := preload("res://render/smoke/profile_smoke_schedule.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	var entries: Array[Dictionary] = [
		_entry("engine", "hold"),
		_entry("wing_left", "hold"),
		_entry("wing_right", "hold", ["#FF0000FF", "#0000FFFF", "#FFFFFFFF"], 0.1, "step"),
		_entry("tail", "hold", ["#FF8800FF", "#00FF88FF"], 0.05, "smooth"),
		_entry("burst", "burst"),
		_entry("pulse", "pulse", ["#FFFFFFFF", "#202020FF"], 0.2, "step"),
		_entry("gated", "hold"),
		_entry("disabled", "hold"),
	]
	entries[4].burst_s = 0.3
	entries[5].pulse_period_s = 0.25
	entries[5].pulse_duty = 0.4
	entries[7].enabled = false
	var slots := {
		"engine": {"kind": "source", "source_kind": "glow_prop"},
		"wing_left": {"kind": "show"}, "wing_right": {"kind": "show"}, "tail": {"kind": "show"},
		"burst": {"kind": "show"}, "pulse": {"kind": "show"},
		"gated": {"kind": "show", "activation_policy": "source_and_request", "source_kind": "glow_prop"},
		"disabled": {"kind": "show"},
	}
	var fast = Schedule.new()
	var exact = Schedule.new()
	exact.skip_steady_ticks = false
	check("both schedules configure", fast.configure(entries.duplicate(true), slots) and exact.configure(entries.duplicate(true), slots))
	check("hold entries without palette timing are steady, the others are not",
		fast._plans.map(func(plan: Dictionary) -> bool: return plan.steady) == [true, true, false, false, false, false, true, true])
	var random := RandomNumberGenerator.new()
	random.seed = 61901
	var tick := 0
	var identical := true
	var emitted := 0
	var request := {}
	var source := {}
	for interval in 1200:
		var end_tick := tick + random.randi_range(1, 8)
		# SM-28: every second interval repeats its inputs without a change, as a flight mostly does.
		if interval % 2 == 0:
			request = _request(random, tick, end_tick)
			source = _source(random, tick, end_tick)
		else:
			for asked: Variant in request.values() + [source]:
				if asked is Dictionary and asked.has("changes"):
					asked.changes = []
		var fast_result: Dictionary = fast.advance(tick, end_tick, request.duplicate(true), source.duplicate(true))
		var exact_result: Dictionary = exact.advance(tick, end_tick, request.duplicate(true), source.duplicate(true))
		identical = identical and var_to_bytes(fast_result) == var_to_bytes(exact_result) \
			and var_to_bytes(fast._runtime) == var_to_bytes(exact._runtime)
		if not identical:
			printerr("first difference in interval %d (ticks %d..%d)" % [interval, tick, end_tick])
			break
		for slot: String in exact_result.get("events", {}):
			emitted += exact_result.events[slot].size()
		tick = end_tick
	check("1200 intervals give identical results and runtime state", identical)
	check("the random inputs exercised the emitters", emitted > 1000)
	print("smoke schedule steady ticks: %d checks, %d failures; %d events compared" % [checks, failures, emitted])
	quit(1 if failures else 0)


## A request map: scalars, snapshots, and level changes at random ticks inside the interval.
func _request(random: RandomNumberGenerator, start_tick: int, end_tick: int) -> Dictionary:
	var request := {}
	for slot: String in ["wing_left", "wing_right", "tail", "burst", "pulse", "gated", "disabled"]:
		match random.randi_range(0, 3):
			0:
				request[slot] = 1.0 if random.randf() < 0.7 else 0.0
			1:
				request[slot] = {"level": snappedf(random.randf(), 0.25)}
			_:
				var changes: Array = []
				for at in range(start_tick, end_tick + 1):
					if random.randf() < 0.15:
						changes.append({"tick": at, "level": snappedf(random.randf(), 0.25)})
				request[slot] = {"level": snappedf(random.randf(), 0.5), "changes": changes}
	return request


## A source sample whose running state, level and propeller wash change at random ticks.
func _source(random: RandomNumberGenerator, start_tick: int, end_tick: int) -> Dictionary:
	var changes: Array = []
	for at in range(start_tick, end_tick + 1):
		if random.randf() < 0.1:
			changes.append({"tick": at, "kind": "glow_prop" if random.randf() < 0.9 else "electric_prop",
				"running": random.randf() < 0.8, "level": snappedf(random.randf(), 0.25),
				"wash_mps": Vector3(random.randf_range(-3, 3), 0.0, random.randf_range(5, 15)) if random.randf() < 0.5 else Vector3.ZERO})
	return {"kind": "glow_prop", "running": random.randf() < 0.85, "level": 0.6, "changes": changes}


func _entry(slot: String, mode: String, palette: Array = [], step_s := 0.0, palette_mode := "step") -> Dictionary:
	return {
		"slot": slot, "enabled": true, "color": "#C8C8C8FF", "amount": 1.0, "width_m": 0.2, "lifetime_s": 2.0,
		"shape": "ribbon", "mode": mode, "burst_s": 0.0, "pulse_period_s": 0.0, "pulse_duty": 0.0,
		"palette": palette, "step_s": step_s, "palette_mode": palette_mode,
	}


func check(label: String, condition: bool) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)
