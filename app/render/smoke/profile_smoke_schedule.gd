extends RefCounted

## Pure 240 Hz scheduler for presentation-only smoke emitters.
## A failed interval latches a fault until reset; event overflow is never truncated.

const TICKS_PER_SECOND := 240
const MAX_INTERVAL_TICKS := 24
const MAX_EVENTS_PER_EMITTER := 32
const MAX_INPUT_CHANGES := 25
const NO_TINT := Color(-1.0, -1.0, -1.0, -1.0)

var entries: Array[Dictionary] = []
## SM-26: each entry's constants for the 240 Hz loop (parsed colours, tick lengths), parallel to `entries`.
var _plans: Array[Dictionary] = []
## SM-26: a hold entry without palette timing skips the ticks on which no input changes; false evaluates every tick
## (the parity test's reference).
var skip_steady_ticks := true
var _runtime: Dictionary = {}
## SM-28: slot -> the inputs of a steady entry's last interval without changes, and the record they gave.
var _steady: Dictionary = {}
var _fault := ""
var _last_tick := -1


func configure(profile_entries: Array[Dictionary], slot_info: Dictionary) -> bool:
	entries.clear()
	_plans.clear()
	_runtime.clear()
	_steady.clear()
	_fault = ""
	_last_tick = -1
	for entry: Dictionary in profile_entries:
		var slot := str(entry.get("slot", ""))
		if slot.is_empty() or not slot_info.has(slot):
			_fault = "unknown slot"
			return false
		var registration: Variant = slot_info[slot]
		var kind := str(registration.get("kind", "")) if registration is Dictionary else str(registration)
		if kind != "show" and kind != "source":
			_fault = "invalid slot kind"
			return false
		var runtime_entry := entry.duplicate(true)
		var descriptor: Dictionary = registration if registration is Dictionary else {}
		runtime_entry["activation_policy"] = str(descriptor.get("activation_policy", "source_running" if kind == "source" else "independent_request"))
		runtime_entry["source_id"] = str(descriptor.get("source_id", "$propulsion"))
		runtime_entry["kind"] = kind
		if kind == "source" or str(runtime_entry.activation_policy) == "source_and_request":
			if registration is not Dictionary or str(registration.get("source_kind", "")).is_empty():
				_fault = "source slot has no accepted source kind"
				return false
			runtime_entry["source_kind"] = str(registration.source_kind)
		entries.append(runtime_entry)
		_plans.append(_plan(runtime_entry))
		_runtime[slot] = {
			"signal_level": 0.0,
			"source_kind": "",
			"source_running": false,
			"burst_until": -1,
			"burst_level": 0.0,
			"activation_tick": -1,
			"output_level": 0.0,
			"output_color": _base_color(runtime_entry),
			"source_tint": NO_TINT,
			"palette_segment": -1,
			"output_wash": Vector3.ZERO,
			"wash_mps": Vector3.ZERO,
		}
	return true


func reset() -> void:
	_fault = ""
	_steady.clear()
	_last_tick = -1
	for entry: Dictionary in entries:
		var slot := str(entry.slot)
		_runtime[slot] = {
			"signal_level": 0.0,
			"source_kind": "",
			"source_running": false,
			"burst_until": -1,
			"burst_level": 0.0,
			"activation_tick": -1,
			"output_level": 0.0,
			"output_color": _base_color(entry),
			"source_tint": NO_TINT,
			"palette_segment": -1,
			"output_wash": Vector3.ZERO,
			"wash_mps": Vector3.ZERO,
		}


func cancel_bursts() -> void:
	for state: Dictionary in _runtime.values():
		state.burst_until = -1
		state.burst_level = 0.0


func rebase(tick: int, freeze: bool = false) -> void:
	if tick >= 0:
		if freeze and _last_tick >= 0 and tick > _last_tick:
			var shift := tick - _last_tick
			for state: Dictionary in _runtime.values():
				if int(state.activation_tick) >= 0:
					state.activation_tick += shift
				if int(state.burst_until) >= 0:
					state.burst_until += shift
		_last_tick = tick


func fault_reason() -> String:
	return _fault


func advance(start_tick: int, end_tick: int, request: Variant, source_sample: Variant) -> Dictionary:
	if not _fault.is_empty():
		return _failure(_fault)
	if start_tick < 0 or end_tick < start_tick or end_tick - start_tick > MAX_INTERVAL_TICKS:
		return _latch_failure("interval outside 0..24 tick bounds")
	if _last_tick >= 0 and start_tick != _last_tick:
		return _latch_failure("non-contiguous tick interval; reset required")

	var all_events: Dictionary = {}
	var event_log: Array[Dictionary] = []
	for entry_index: int in entries.size():
		var entry: Dictionary = entries[entry_index]
		var plan: Dictionary = _plans[entry_index]
		var steady: bool = skip_steady_ticks and bool(plan.steady)
		var slot := str(entry.slot)
		# A fault latches until reset() rebuilds this state, so a failed interval may leave it half advanced.
		var current: Dictionary = _runtime[slot]
		var inputs: Array = _steady_inputs(entry, request, source_sample) if steady else []
		if not inputs.is_empty() and _steady.has(slot) and _steady[slot].inputs == inputs:
			# SM-28: the same inputs without a change give the same record, now at this interval's first tick.
			var repeated: Dictionary = _steady[slot].record.duplicate()
			repeated.tick = start_tick
			var only: Array[Dictionary] = [repeated]
			all_events[slot] = only
			continue
		var changes_result := _input_changes(entry, start_tick, end_tick, request, source_sample, current)
		if not bool(changes_result.ok):
			return _latch_failure(str(changes_result.error))
		var changes: Array = changes_result.changes
		if changes_result.has("initial"):
			var initial: Dictionary = changes_result.initial
			current.signal_level = float(initial.level)
			if initial.has("kind"):
				current.source_kind = str(initial.kind)
				current.source_running = bool(initial.running)
			if str(entry.kind) == "source" and initial.has("tint"):
				current.source_tint = initial.tint
			current.wash_mps = initial.get("wash_mps", Vector3.ZERO)
		if changes.size() > MAX_INPUT_CHANGES:
			return _latch_failure("more than 25 input changes in one interval")
		var per_slot: Array[Dictionary] = []
		var input_index := 0
		for tick in range(start_tick, end_tick + 1):
			var input_changed := false
			while input_index < changes.size() and int(changes[input_index].tick) == tick:
				var change: Dictionary = changes[input_index]
				current.signal_level = float(change.level)
				if change.has("kind"):
					current.source_kind = str(change.kind)
					current.source_running = bool(change.running)
				if str(entry.kind) == "source" and change.has("tint"):
					current.source_tint = change.tint
				current.wash_mps = change.get("wash_mps", Vector3.ZERO)
				input_index += 1
				input_changed = true
			# A steady entry's evaluation depends only on its inputs: with none changed it returns the previous output
			# and rewrites the same state, so the tick emits nothing and is skipped.
			if steady and tick > start_tick and not input_changed:
				continue
			var output := _evaluate(entry, plan, current, tick)
			var color: Color = output.color
			var level := float(output.level)
			var palette_segment := int(output.get("palette_segment", -1))
			var color_changed := not _same_output(current.output_level, current.output_color, level, color)
			if str(entry.get("palette_mode", "step")) == "smooth":
				color_changed = not is_equal_approx(float(current.output_level), level) or (level > 0.0 and palette_segment != int(current.palette_segment))
			color_changed = color_changed or (level > 0.0 and not (current.get("output_wash", Vector3.ZERO) as Vector3).is_equal_approx(current.wash_mps))
			if tick == start_tick or color_changed:
				var item := {
					"tick": tick,
					"offset_s": float(tick - start_tick) / TICKS_PER_SECOND,
					"level": level,
					"color": color,
					"next_color": output.get("next_color", color),
					"transition_s": output.get("transition_s", 0.0),
					"wash_mps": current.wash_mps,
				}
				per_slot.append(item)
				if tick > start_tick:
					event_log.append({"slot": slot, "tick": tick, "level": level, "color": color})
			current.output_level = level
			current.output_color = color
			current.palette_segment = palette_segment
			current.output_wash = current.wash_mps
		if input_index != changes.size():
			return _latch_failure("input change escaped the interval")
		if per_slot.size() > MAX_EVENTS_PER_EMITTER:
			return _latch_failure("per-birth event capacity exceeded for " + slot)
		all_events[slot] = per_slot
		_steady.erase(slot)
		if not inputs.is_empty():
			_steady[slot] = {"inputs": inputs.duplicate(true), "record": per_slot[0]}

	_last_tick = end_tick
	return {"ok": true, "events": all_events, "event_log": event_log, "interval_ticks": end_tick - start_tick}


## What a steady entry reads in an interval without changes, or [] when something changes in it or is out of the
## ordinary. Everything that _input_changes() refuses must end up here as [], so that it is still refused.
func _steady_inputs(entry: Dictionary, request: Variant, source_sample: Variant) -> Array:
	var show := str(entry.kind) == "show"
	var gated := str(entry.activation_policy) == "source_and_request"
	var asked: Variant = _request_for_slot(request, str(entry.slot)) if show else null
	if asked is Dictionary and (not asked.get("changes") is Array or not asked.changes.is_empty()):
		return []
	if show and not gated:
		return [asked, null]
	if not source_sample is Dictionary:
		return []
	var source: Variant = source_sample
	if source_sample.get("sources") is Dictionary:
		source = source_sample.sources.get(str(entry.source_id))
	if not source is Dictionary or not source.get("changes") is Array or not source.changes.is_empty():
		return []
	return [asked, source]


func _input_changes(entry: Dictionary, start_tick: int, end_tick: int, request: Variant,
		source_sample: Variant, current: Dictionary) -> Dictionary:
	var source: Variant = source_sample
	if source_sample is Dictionary and source_sample.get("sources") is Dictionary:
		source = source_sample.sources.get(str(entry.get("source_id", "$propulsion")), {"kind": "", "running": false, "level": 0.0})
	var raw: Variant = source if str(entry.kind) == "source" else _request_for_slot(request, str(entry.slot))
	if str(entry.get("activation_policy", "")) == "source_and_request":
		return _gated_show_changes(entry, start_tick, end_tick, raw, source, current)
	return _read_changes(entry, start_tick, end_tick, raw, current)


func _read_changes(entry: Dictionary, start_tick: int, end_tick: int, raw: Variant, current: Dictionary) -> Dictionary:
	if raw is Dictionary and raw.has("changes"):
		var changes_raw: Variant = raw.changes
		if not changes_raw is Array:
			return {"ok": false, "error": "changes must be an array"}
		if changes_raw.size() > MAX_INPUT_CHANGES:
			return {"ok": false, "error": "more than 25 input changes in one interval"}
		var output: Array[Dictionary] = []
		var initial := {"level": float(current.signal_level), "kind": str(current.source_kind),
			"running": bool(current.source_running), "wash_mps": current.get("wash_mps", Vector3.ZERO),
			"tint": current.get("source_tint", NO_TINT)}
		if raw.has("level"):
			var initial_level := _finite_level(raw.level)
			if initial_level < 0.0:
				return {"ok": false, "error": "snapshot level must be finite and in 0..1"}
			initial.level = initial_level
		if str(entry.kind) == "source" and raw.has("kind"):
			if typeof(raw.get("running")) != TYPE_BOOL:
				return {"ok": false, "error": "source sample requires running state"}
			initial.kind = str(raw.kind)
			initial.running = bool(raw.running)
		if str(entry.kind) == "source":
			initial.tint = _tint(raw.get("tint", null), initial.tint)
		initial.wash_mps = _wash(raw.get("wash_mps", Vector3.ZERO))
		var last_tick := start_tick - 1
		for raw_change: Variant in changes_raw:
			if not raw_change is Dictionary:
				return {"ok": false, "error": "change must be a dictionary"}
			var change: Dictionary = raw_change
			if typeof(change.get("tick")) != TYPE_INT or int(change.tick) < start_tick or int(change.tick) > end_tick:
				return {"ok": false, "error": "change tick outside current interval"}
			if int(change.tick) <= last_tick:
				return {"ok": false, "error": "change ticks must be strictly increasing"}
			last_tick = int(change.tick)
			var level := _finite_level(change.get("level", NAN))
			if level < 0.0:
				return {"ok": false, "error": "change level must be finite and in 0..1"}
			var normalized := {"tick": int(change.tick), "level": level, "kind": "", "running": false, "wash_mps": Vector3.ZERO}
			if str(entry.kind) == "source":
				if not change.has("kind") or typeof(change.get("running")) != TYPE_BOOL:
					return {"ok": false, "error": "source changes require kind and running"}
				normalized.kind = str(change.kind)
				normalized.running = bool(change.running)
				normalized.tint = _tint(change.get("tint", null), initial.tint)
			normalized.wash_mps = _wash(change.get("wash_mps", initial.wash_mps))
			output.append(normalized)
		return {"ok": true, "changes": output, "initial": initial}
	if raw is Dictionary:
		var level := _finite_level(raw.get("level", NAN))
		if level < 0.0:
			return {"ok": false, "error": "snapshot level must be finite and in 0..1"}
		var change := {"tick": start_tick, "level": level, "kind": "", "running": false, "wash_mps": Vector3.ZERO}
		if str(entry.kind) == "source":
			if typeof(raw.get("running")) != TYPE_BOOL or not raw.has("kind"):
				return {"ok": false, "error": "source sample requires kind and running"}
			change.kind = str(raw.kind)
			change.running = bool(raw.running)
			change.tint = _tint(raw.get("tint", null), current.get("source_tint", NO_TINT))
		change.wash_mps = _wash(raw.get("wash_mps", Vector3.ZERO))
		return {"ok": true, "changes": [change]}
	if str(entry.kind) == "source":
		return {"ok": false, "error": "source sample must include accepted kind and running state"}
	var scalar_level := _finite_level(raw)
	if scalar_level < 0.0:
		return {"ok": false, "error": "request must be finite and in 0..1"}
	return {"ok": true, "changes": [{"tick": start_tick, "level": scalar_level, "kind": "", "running": false, "wash_mps": Vector3.ZERO}]}


## SM-26: the entry's loop constants, read where _evaluate and _color_record read the entry: colours parsed once,
## tick lengths converted once. Fields an entry's mode does not use are not read, as before.
func _plan(entry: Dictionary) -> Dictionary:
	var palette: Array = entry.get("palette", [])
	var colors: Array[Color] = []
	for value: Variant in palette:
		colors.append(_parse_color(str(value)))
	var mode := str(entry.mode)
	var timed := colors.size() >= 2 and float(entry.step_s) > 0.0
	var plan := {
		"source": str(entry.kind) == "source",
		"source_kind": str(entry.get("source_kind", "")),
		"enabled": bool(entry.get("enabled", false)),
		"gated": str(entry.get("activation_policy", "")) == "source_and_request",
		"mode": mode,
		"base": colors[0] if not colors.is_empty() else _parse_color(str(entry.color)),
		"colors": colors,
		"timed": timed,
		"smooth": str(entry.get("palette_mode", "step")) == "smooth",
		"step_ticks": _seconds_to_ticks(float(entry.step_s)) if timed else 0,
		"phase_ticks": roundi(float(entry.get("phase_offset_s", 0.0)) * TICKS_PER_SECOND) if timed else 0,
		"steady": mode == "hold" and not timed,
	}
	if mode == "burst":
		plan.burst_ticks = _seconds_to_ticks(float(entry.burst_s))
	elif mode == "pulse":
		var period_ticks := _seconds_to_ticks(float(entry.pulse_period_s))
		plan.period_ticks = period_ticks
		plan.duty_ticks = clampi(roundi(period_ticks * float(entry.pulse_duty)), 1, period_ticks)
	return plan


func _evaluate(_entry: Dictionary, plan: Dictionary, state: Dictionary, tick: int) -> Dictionary:
	var signal_level := float(state.signal_level)
	if plan.source:
		if not bool(state.source_running) or str(state.source_kind) != plan.source_kind:
			signal_level = 0.0
	if not plan.enabled:
		signal_level = 0.0
	var previous := float(state._previous_signal_level) if state.has("_previous_signal_level") else 0.0
	var mode: String = plan.mode
	if previous <= 0.0 and signal_level > 0.0:
		state.activation_tick = tick
		if mode == "burst":
			state.burst_until = tick + int(plan.burst_ticks)
			state.burst_level = signal_level
	if signal_level <= 0.0 and (plan.source or plan.gated):
		state.burst_until = -1
	var level := 0.0
	match mode:
		"hold":
			level = signal_level
		"burst":
			level = float(state.burst_level) if tick < int(state.burst_until) else 0.0
		"pulse":
			if signal_level > 0.0 and int(state.activation_tick) >= 0:
				var period_ticks: int = plan.period_ticks
				var phase := posmod(tick - int(state.activation_tick), period_ticks)
				if phase < int(plan.duty_ticks):
					level = signal_level
	state._previous_signal_level = signal_level
	var color_record := _color_record(plan, tick, int(state.activation_tick))
	if plan.source and not plan.timed:
		var tint: Color = state.get("source_tint", NO_TINT)
		if tint.a >= 0.0:
			var applied := Color(tint.r, tint.g, tint.b, plan.base.a * tint.a)
			color_record["color"] = applied
			color_record["next_color"] = applied
	color_record["level"] = level
	return color_record


func _color_record(plan: Dictionary, tick: int, activation_tick: int) -> Dictionary:
	var base: Color = plan.base
	if not plan.timed or activation_tick < 0:
		return {"color": base, "next_color": base, "transition_s": 0.0, "palette_segment": -1}
	var colors: Array[Color] = plan.colors
	var step_ticks: int = plan.step_ticks
	var elapsed := maxi(0, tick - activation_tick) + int(plan.phase_ticks)
	var segment := floori(float(elapsed) / step_ticks)
	var index := posmod(segment, colors.size())
	var color := colors[index]
	if not plan.smooth:
		return {"color": color, "next_color": color, "transition_s": 0.0, "palette_segment": segment}
	var next := colors[(index + 1) % colors.size()]
	var remainder := posmod(elapsed, step_ticks)
	# Particle COLOR is consumed by the stock material as sRGB vertex color.
	# Interpolate in linear RGB, then convert once at the renderer boundary.
	var linear := color.srgb_to_linear().lerp(next.srgb_to_linear(), float(remainder) / step_ticks)
	return {"color": linear.linear_to_srgb(), "next_color": next,
		"transition_s": float(step_ticks - remainder) / TICKS_PER_SECOND, "palette_segment": segment}


func _gated_show_changes(entry: Dictionary, start_tick: int, end_tick: int,
		request: Variant, source: Variant, current: Dictionary) -> Dictionary:
	var request_entry := entry.duplicate()
	request_entry.kind = "show"
	var source_entry := entry.duplicate()
	source_entry.kind = "source"
	var request_result := _read_changes(request_entry, start_tick, end_tick, request, current)
	if not request_result.ok:
		return request_result
	var source_result := _read_changes(source_entry, start_tick, end_tick, source, current)
	if not source_result.ok:
		return source_result
	var request_state: Dictionary = request_result.get("initial", {"level": float(current.signal_level)}).duplicate()
	var source_state: Dictionary = source_result.get("initial", {"kind": "", "running": false, "level": 0.0}).duplicate()
	var request_index := 0
	var source_index := 0
	var changes: Array[Dictionary] = []
	for tick in range(start_tick, end_tick + 1):
		var changed := tick == start_tick
		while request_index < request_result.changes.size() and int(request_result.changes[request_index].tick) == tick:
			request_state = request_result.changes[request_index]
			request_index += 1
			changed = true
		while source_index < source_result.changes.size() and int(source_result.changes[source_index].tick) == tick:
			source_state = source_result.changes[source_index]
			source_index += 1
			changed = true
		if changed:
			var allowed := bool(source_state.get("running", false)) and str(source_state.get("kind", "")) == str(entry.get("source_kind", ""))
			changes.append({"tick": tick, "level": float(request_state.level) if allowed else 0.0,
				"kind": str(source_state.get("kind", "")), "running": allowed,
				"wash_mps": source_state.get("wash_mps", Vector3.ZERO)})
	return {"ok": true, "changes": changes}


func _wash(value: Variant) -> Vector3:
	if value is Vector3 and value.is_finite():
		return value.limit_length(100.0)
	return Vector3.ZERO


func _tint(value: Variant, fallback: Color = NO_TINT) -> Color:
	if value is Color:
		var c: Color = value
		if is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a) \
				and c.a >= 0.0 and c.r >= 0.0 and c.g >= 0.0 and c.b >= 0.0 \
				and c.r <= 1.0 and c.g <= 1.0 and c.b <= 1.0 and c.a <= 1.0:
			return c
	return fallback


func _request_for_slot(request: Variant, slot: String) -> Variant:
	if request is Dictionary and request.has(slot):
		return request[slot]
	return request


func _same_output(a_level: float, a_color: Color, b_level: float, b_color: Color) -> bool:
	if a_level <= 0.0 and b_level <= 0.0:
		return true
	return is_equal_approx(a_level, b_level) and a_color.is_equal_approx(b_color)


func _finite_level(value: Variant) -> float:
	if typeof(value) == TYPE_BOOL:
		return 1.0 if bool(value) else 0.0
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return -1.0
	var number := float(value)
	if not is_finite(number) or number < 0.0 or number > 1.0:
		return -1.0
	return number


func _base_color(entry: Dictionary) -> Color:
	var palette: Array = entry.get("palette", [])
	return _parse_color(str(palette[0] if not palette.is_empty() else entry.get("color", "#FFFFFFFF")))


func _parse_color(text: String) -> Color:
	return Color.from_string(text, Color.WHITE)


func _seconds_to_ticks(seconds: float) -> int:
	return maxi(1, roundi(seconds * TICKS_PER_SECOND))


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message, "events": {}, "event_log": [], "interval_ticks": 0}


func _latch_failure(message: String) -> Dictionary:
	_fault = message
	return _failure(message)
