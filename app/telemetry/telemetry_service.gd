## TELEM-02…06: the one owner of product telemetry in a session. AppRoot adds it on the interactive route and
## gives it a context provider; nothing else collects or sends. While the effective state is not "on" it does no
## work at all (no processing, hardware reads or allocations beyond this node).
##
## On: it measures process cadence in fixed windows, summarizes accepted activities, seals closed batches into a
## memory-only queue and sends them one at a time. Turning it off first closes the gate and advances the consent
## generation (late answers of the old generation are ignored), then cancels the request, drops every pending byte,
## window and the session token, and saves the choice. It never touches simulation, inputs or replay; the context
## provider only reads state AppRoot already owns.
extends Node

const Release := preload("res://telemetry/telemetry_release.gd")
const Contract := preload("res://telemetry/telemetry_contract.gd")
const Pilot := preload("res://telemetry/telemetry_pilot.gd")
const Policy := preload("res://telemetry/telemetry_policy.gd")
const ConsentStore := preload("res://telemetry/telemetry_consent_store.gd")
const Hardware := preload("res://telemetry/telemetry_hardware.gd")
const FrameWindow := preload("res://telemetry/telemetry_frame_window.gd")
const Queue := preload("res://telemetry/telemetry_queue.gd")
const Sender := preload("res://telemetry/telemetry_sender.gd")

## Effective state or status changed (Settings and Home listen).
signal state_changed

const WARMUP_US := 10000000
const SEAL_INTERVAL_US := 60000000
const SESSION_MAX_US := 14400000000 # four hours
const PILOT_WINDOW_US := 600000000 # Notice limits observation to ten minutes even if queue retention grows.
## TELEM-19: a running activity is summarized every 5 minutes, so quitting from a flight (nothing is flushed at exit)
## loses only its last slice and unsealed events (about 6 minutes at most) instead of the whole flight.
const ACTIVITY_SLICE_US := 300000000

## TelemetryRelease.current() result; {ok = false} keeps everything unavailable.
var release: Dictionary = {"ok": false, "reason": "unset"}
var interactive := false
var consent_path := ConsentStore.DEFAULT_PATH
var persist_choice: Callable = ConsentStore.save_choice
var locale := "en"
## Returns the observation context each frame: {mode, activity (a simulated vehicle session), vehicle, custom,
## eligible, simulated_seconds, fixed_wing_accepted, window_size, vsync, max_fps, input_class,
## graphics_profile, graphics_revision, activity_id, activity_revision}.
## See AppRoot._telemetry_context().
var context_provider := Callable()
## Read the backend once per summary, keyed by the currently observed session.
var backend_provider := Callable()
## Injected clocks for tests.
var clock_usec: Callable = func() -> int: return Time.get_ticks_usec()
var system_language: Callable = func() -> String: return OS.get_locale_language()
var frames_drawn: Callable = func() -> int: return Engine.get_frames_drawn()
var utc_day: Callable = func() -> int: return floori(Time.get_unix_time_from_system() / 86400.0)
## Hardware facts override for tests ({} reads the engine).
var hardware_facts: Dictionary = {}

var state := Policy.UNAVAILABLE
var reason := "unset"
var choice := "unset"
var choice_notice := ""
var save_error := OK
var suspended := false
var generation := 0
var queue := Queue.new()
var sender: Node
var local_drops := 0

var _session_id := ""
var _session_start_usec := 0
var _next_policy_check := 0
var _session_day := 0
var _seq := 0
var _pending: Array[Dictionary] = []
var _pending_origins: Array[int] = []
var _pending_context: Dictionary = {}
var _pending_session := ""
var _last_seal_usec := 0
var _hardware: Dictionary = {}
var _window: RefCounted
var _window_origin := -1
var _window_key: Array = []
var _window_context: Dictionary = {}
var _scale_low := 0.0
var _scale_high := 0.0
var _scale_target := Vector2i.ZERO
var _window_mode := ""
var _window_vehicle := ""
var _warmup_left_us := 0
var _last_usec := -1
var _last_drawn := 0
var _pilot: Pilot
var _activity: Dictionary = {}
var _last_crash_generation := ""
var _last_crash_sequence := -1
## True once this admission has observed the moment an activity begins (a non-activity frame or a reset); an
## activity already running when telemetry was admitted, or a later 5-minute slice, is not a complete observation.
var _activity_from_start := false
var _errors: Dictionary = {}
var _error_origins: Dictionary = {}
var _error_context: Dictionary = {}


func _init() -> void:
	name = "Telemetry"
	# Deadlines still apply while the shell pauses gameplay. AppRoot excludes paused frames.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _ready() -> void:
	if sender == null: # tests may supply a stand-in with the same busy/send/cancel/finished contract
		sender = Sender.new()
	if sender.get_parent() == null:
		add_child(sender)
	sender.finished.connect(_on_sent)
	refresh()


## A persisted positive choice can predate a failed revocation. Only Enable in this launch grants collection.
func refresh() -> void:
	_enforce_local_policy()
	var saved := ConsentStore.load_choice(consent_path) if Contract.is_true(release.get("ok")) and interactive else \
		{"choice": "unset", "notice": ""}
	choice = "seen" if saved.choice in ["enabled", "ask"] else str(saved.choice)
	choice_notice = str(saved.notice)
	_apply()


func set_locale(code: String) -> void:
	if code == locale:
		return
	locale = code
	_apply()


## Facts for TelemetryPolicy.evaluate().
func facts() -> Dictionary:
	return {"release": release, "interactive": interactive, "locale": locale, "choice": choice,
		"notice": choice_notice, "suspended": suspended}


## The deliberate, telemetry-specific Enable action (first-launch choice or Settings). Returns the save result;
## a failed save still enables this session (the player asked) and Settings says it was not saved.
func enable() -> Error:
	if _enforce_local_policy():
		_apply()
		return ERR_UNAVAILABLE
	if not Contract.is_true(release.get("ok")) or not interactive or suspended:
		return ERR_UNAVAILABLE
	var decision := Policy.evaluate(_facts_with("enabled", str(release.notice)))
	if decision.state != Policy.ON:
		return ERR_UNAVAILABLE
	save_error = persist_choice.call("seen", str(release.notice), consent_path)
	choice = "enabled"
	choice_notice = str(release.notice)
	_apply()
	return save_error


## Close before persistence. A failed decline can leave the next launch asking, never collecting.
func disable() -> Error:
	choice = "disabled"
	choice_notice = str(release.get("notice", ""))
	_stop()
	save_error = persist_choice.call("disabled", choice_notice, consent_path) \
		if Contract.is_true(release.get("ok")) and interactive else OK
	_apply()
	return save_error


## Coalesced, bounded software-outcome counters (Contract.ERROR_CATEGORIES); never text.
func note_error(category: String) -> void:
	if state != Policy.ON or not category in Contract.ERROR_CATEGORIES:
		return
	var now := int(clock_usec.call())
	_rotate_if_due(now)
	_expire_unsealed(now)
	var context := _context(_read_context())
	if not _errors.is_empty() and context != _error_context:
		_seal(now)
	_error_context = context
	if not _errors.has(category):
		_error_origins[category] = now
	_errors[category] = mini(int(_errors.get(category, 0)) + 1, Contract.ERROR_MAX_COUNT)


## An explicit selection on Home. Remember only a stock ID after the current grant.
func note_aircraft_choice(vehicle: String) -> void:
	if state == Policy.ON and _pilot != null:
		var now := int(clock_usec.call())
		_rotate_if_due(now)
		_expire_unsealed(now)
		if _pilot != null:
			_pilot.choose(vehicle)


## Accepted fixed-wing classifier output (statistics service flight_events_accepted).
func note_flight_events(events: Array) -> void:
	if state != Policy.ON:
		return
	var now := int(clock_usec.call())
	_rotate_if_due(now)
	_expire_unsealed(now)
	if _activity.is_empty() or _pilot != null:
		_refresh_activity(now)
	if _activity.is_empty() or _activity.classification != "accepted_fixed_wing":
		return
	for event: Variant in events:
		if not event is Dictionary:
			continue
		var kind := str(event.get("type", ""))
		if kind == "CRASH":
			# Revision zero announces the accident. Later revisions update the same one.
			# Keep a local high-water mark for the detector generation across telemetry slices.
			var detector_generation := str(event.get("generation_id", ""))
			var sequence := int(event.get("sequence", -1))
			if int(event.get("revision", -1)) != 0 or detector_generation == "" or sequence < 0:
				continue
			if detector_generation == _last_crash_generation and sequence <= _last_crash_sequence:
				continue
			_last_crash_generation = detector_generation
			_last_crash_sequence = sequence
		if _pilot != null:
			_pilot.accepted(event, now)
		var key := "takeoffs" if kind == "TAKEOFF" else "landings" if kind == "LANDING_SUCCESS" else \
			"aircraft_crashes" if kind == "CRASH" else ""
		if key != "":
			_activity[key] = mini(int(_activity[key]) + 1, Contract.ACTIVITY_MAX_COUNT)


## What Settings shows.
func status() -> Dictionary:
	return {"state": state, "reason": reason, "choice": choice, "save_error": save_error,
		"sent": queue.sent_ok, "pending": queue.items.size() + (1 if not _pending.is_empty() else 0),
		"operator": str(release.get("operator", "")), "contact": str(release.get("contact", "")),
		"endpoint": str(release.get("endpoint", "")), "qualification": Contract.is_true(release.get("qualification"))}


## The exact data waiting in memory: sealed batches byte for byte, then the events not yet sealed.
func preview_text() -> String:
	if state != Policy.ON:
		return ""
	var cutoff := int(clock_usec.call()) - Queue.TTL_USEC
	var parts := PackedStringArray()
	for item: Dictionary in queue.items:
		if roundi(float(item.observed) * 1000000.0) > cutoff:
			parts.append(item.body.get_string_from_utf8())
	var pending: Array[Dictionary] = []
	for index: int in _pending.size():
		if _pending_origins[index] > cutoff:
			pending.append(_pending[index])
	if not pending.is_empty():
		parts.append(JSON.stringify(_batch(pending, _pending_context, _pending_session, "0".repeat(32)), "  ", false))
	return "\n\n".join(parts)


func _process(_delta: float) -> void:
	if state != Policy.ON:
		set_process(false)
		return
	var now := int(clock_usec.call())
	if now >= _next_policy_check:
		_next_policy_check = now + SEAL_INTERVAL_US
		if _enforce_local_policy():
			_apply()
			return
	_rotate_if_due(now)
	_expire_unsealed(now)
	_observe(now)
	if (not _pending.is_empty() or not _errors.is_empty()) and now - _last_seal_usec >= SEAL_INTERVAL_US:
		_seal(now)
	_expire_request(now)
	if not sender.busy():
		var item := queue.begin(now / 1000000.0, generation)
		if not item.is_empty() and not sender.send(str(release.endpoint), item.body, int(item.serial)):
			queue.complete(int(item.serial), 0, now / 1000000.0) # never leave the queue waiting on a request that did not start


func _exit_tree() -> void:
	_stop() # quitting drops pending data; nothing is flushed or retried


## A new local veto is sticky until restart. The sender separately gates every request.
func _enforce_local_policy() -> bool:
	if not Contract.is_true(release.get("ok")):
		return false
	if OS.is_debug_build() and not OS.has_feature("template_release") and Contract.is_true(release.get("qualification")) \
			and Release.valid_endpoint(str(release.get("endpoint", "")), true):
		return false
	if not Policy.production_disabled():
		return false
	release = {"ok": false, "reason": "local_policy"}
	return true


func _apply() -> void:
	_enforce_local_policy()
	var decision := Policy.evaluate(facts())
	var was_on := state == Policy.ON
	state = decision.state
	reason = decision.reason
	if state == Policy.ON and not was_on:
		_start()
	elif state != Policy.ON and was_on:
		_stop()
	set_process(state == Policy.ON and is_inside_tree())
	state_changed.emit()


func _facts_with(next_choice: String, notice: String) -> Dictionary:
	var out := facts()
	out.choice = next_choice
	out.notice = notice
	return out


## No region, script, locale suffix or free text leaves this boundary.
static func _language(code: String) -> String:
	var language := code.to_lower().get_slice("_", 0).get_slice("-", 0)
	if language in ["", "c", "posix", "und"]:
		return "unknown"
	return language if language in Contract.LANGUAGES else "other"


func _start() -> void:
	generation += 1
	_hardware = {}
	var now := int(clock_usec.call())
	_new_session(now, int(utc_day.call()))
	_pilot = Pilot.new(now, _append)
	_append({"name": "session_started", "hardware": Hardware.hardware(hardware_facts), "audience": {
		"ui_language": _language(locale), "system_language": _language(system_language.call())}}, now)


## Close the gate's consequences: no request, no queued byte, no window, activity or token survives.
func _stop() -> void:
	generation += 1
	if sender != null:
		sender.cancel()
	queue.purge()
	_session_id = ""
	_hardware = {}
	_last_crash_generation = ""
	_discard_unsealed()


func _clear_pending() -> void:
	_pending.clear()
	_pending_origins.clear()
	_pending_context = {}
	_pending_session = ""


func _discard_unsealed() -> void:
	_pilot = null
	_clear_pending()
	_window = null
	_window_origin = -1
	_window_key = []
	_window_context = {}
	_scale_target = Vector2i.ZERO
	_scale_low = 0.0
	_scale_high = 0.0
	_last_usec = -1
	_activity = {}
	_activity_from_start = false
	_errors.clear()
	_error_origins.clear()
	_error_context = {}


func _expire_unsealed(now: int) -> void:
	var cutoff := now - Queue.TTL_USEC
	if _pilot != null and (_pilot.stage == Pilot.Stage.DONE \
			or now - _session_start_usec >= mini(PILOT_WINDOW_US, Queue.TTL_USEC)):
		_pilot = null
	# Session rotation discards every unsealed origin. Before the first TTL
	# none can have expired, even if the pending array is out of time order.
	if cutoff < _session_start_usec:
		return
	var before := _pending.size()
	for index: int in range(before - 1, -1, -1):
		if _pending_origins[index] <= cutoff:
			_pending.remove_at(index)
			_pending_origins.remove_at(index)
	if _pending.size() != before:
		if _pending.is_empty():
			_clear_pending()
		state_changed.emit.call_deferred()
	for category: String in _error_origins.keys():
		if int(_error_origins[category]) <= cutoff:
			_error_origins.erase(category)
			_errors.erase(category)
			if _errors.is_empty():
				_error_context = {}
	if _window != null and _window_origin <= cutoff:
		_window = null
		_window_origin = -1
		_last_usec = -1
	if _last_usec <= cutoff:
		_last_usec = -1
	if not _activity.is_empty() and int(_activity.origin) <= cutoff:
		_activity = {}
		_activity_from_start = false


func _new_session(now: int, day: int) -> void:
	_session_id = Contract.random_id()
	_session_start_usec = now
	_session_day = day
	_last_seal_usec = now
	_seq = 0


func _rotate_if_due(now: int) -> void:
	# Signals can arrive before the next frame. Retire the old epoch before accepting any observation.
	var day := int(utc_day.call())
	if now - _session_start_usec < SESSION_MAX_US and day == _session_day:
		return
	# The exact crossing may have happened while suspended. Discard unsealed observations instead of
	# joining epochs or giving old observations a fresh queue deadline. Sealed bytes keep their age.
	_discard_unsealed()
	_expire_request(now)
	_new_session(now, day)
	_refresh_activity(now)
	state_changed.emit.call_deferred()


func _refresh_activity(now: int) -> void:
	var ctx := _read_context()
	var active := Contract.is_true(ctx.get("activity"))
	_track_activity(ctx, _mode(ctx), _vehicle(ctx, active), now, active)


func _expire_request(now: int) -> void:
	var dropped_before: int = queue.dropped
	queue.expire(now / 1000000.0)
	if sender.busy() and queue.active_serial < 0:
		sender.cancel()
	if queue.dropped != dropped_before:
		state_changed.emit.call_deferred()


func _observe(now: int) -> void:
	var ctx := _read_context()
	var eligible := Contract.is_true(ctx.get("eligible"))
	var mode := _mode(ctx)
	var in_activity := Contract.is_true(ctx.get("activity"))
	var vehicle := _vehicle(ctx, in_activity)
	var key := [mode, vehicle, ctx.get("window_size", Vector2i.ZERO), ctx.get("vsync", -1),
		_frame_cap(ctx), ctx.get("input_class", "unknown"), ctx.get("graphics_profile", "unknown"),
		ctx.get("graphics_revision", 0), ctx.get("screen", -1), ctx.get("window_mode", -1),
		ctx.get("viewport_size", Vector2i.ZERO), ctx.get("scaling_mode", -1), ctx.get("scene_detail", "unknown"),
		-1.0 if ctx.get("dynamic_scale", false) else ctx.get("scale_3d", 0.0), ctx.get("activity_id", 0), ctx.get("activity_revision", 0)]
	var restarted := _track_activity(ctx, mode, vehicle, now, in_activity)
	var changed := restarted or key != _window_key
	if not eligible or changed:
		_close_window(now, false)
		_last_usec = -1
		if changed:
			_window_key = key
			_scale_target = Vector2i.ZERO
			_window_context = _context(ctx)
			_window_mode = mode
			_window_vehicle = vehicle
			_warmup_left_us = WARMUP_US
	if not eligible:
		return
	var drawn := int(frames_drawn.call())
	if _last_usec < 0:
		_last_usec = now
		_last_drawn = drawn
		return
	var interval_origin := _last_usec
	var interval := now - interval_origin
	if interval <= 0:
		return # no time passed on the monotonic clock: nothing to observe yet
	var draws := drawn - _last_drawn
	_last_usec = now
	_last_drawn = drawn
	if interval > 0 and interval <= Contract.GAP_EXCLUDE_US and not _activity.is_empty():
		_activity.active_us = int(_activity.active_us) + now - maxi(interval_origin, int(_activity.origin))
		# Cut on the threshold frame. Waiting for the next observation drops the interval
		# between the last sampled frame and the new origin from both active and simulated time.
		if int(_activity.active_us) >= int(_activity.slice_us):
			_end_activity(now, "slice", false)
			_activity_from_start = false
			_update_summary(ctx, mode, vehicle, now, true)
			_activity.continuation = true
	if _window == null:
		_window = FrameWindow.new()
		_window_origin = interval_origin
	var result: String = _window.record(interval, draws if draws >= 0 else -1)
	if result == FrameWindow.FULL:
		_close_window(now, false)
		_window = FrameWindow.new()
		_window_origin = interval_origin
		result = _window.record(interval, draws if draws >= 0 else -1)
	if result == FrameWindow.INVALID or result == FrameWindow.FULL:
		local_drops += 1 # an unrepresentable observation: drop it and restart from the next frame
		_close_window(now, false)
		_last_usec = -1
		return
	if result == FrameWindow.RECORDED and ctx.get("dynamic_scale", false):
		var scale := float(ctx.get("scale_3d", 0.0))
		_scale_target = ctx.get("viewport_size", Vector2i.ZERO)
		_scale_low = scale if _window.interval_count == 1 else minf(_scale_low, scale)
		_scale_high = scale if _window.interval_count == 1 else maxf(_scale_high, scale)
	if result == FrameWindow.RECORDED and _warmup_left_us > 0:
		_warmup_left_us -= interval
		if _warmup_left_us <= 0:
			_close_window(now, false, "warmup")
			return
	if _warmup_left_us <= 0 and _window != null and _window.is_complete():
		_close_window(now, true)


func _close_window(now: int, complete: bool, phase := "") -> void:
	if _window == null or _window.is_empty():
		_window = null
		_window_origin = -1
		return
	if phase == "":
		phase = "warmup" if _warmup_left_us > 0 else "steady"
	var event: Dictionary = _window.event(0, _window_mode, _window_vehicle, phase, complete)
	var origin := _window_origin
	_window = null
	_window_origin = -1
	if not event.is_empty():
		var context := _window_context
		if _scale_target != Vector2i.ZERO:
			context = context.duplicate(true)
			context.workload.merge(Hardware.scale_bands(_scale_target, _scale_low, _scale_high), true)
			_scale_target = Vector2i.ZERO
		_append(event, now, context, origin)


func _track_activity(ctx: Dictionary, mode: String, vehicle: String, now: int, active: bool) -> bool:
	var restarted := _update_summary(ctx, mode, vehicle, now, active)
	if _pilot != null:
		_pilot.observe(ctx, _activity, now, restarted)
	return restarted


func _update_summary(ctx: Dictionary, mode: String, vehicle: String, now: int, active: bool) -> bool:
	var simulated := float(ctx.get("simulated_seconds", -1.0))
	var activity_id := int(ctx.get("activity_id", 0))
	var restarted := false
	if not _activity.is_empty():
		if not active or mode != _activity.mode or vehicle != _activity.vehicle:
			_end_activity(now, "returned_home" if mode == "home" else "unknown", true)
			_activity_from_start = true
		elif activity_id != int(_activity.id):
			_end_activity(now, "interrupted", false)
			_activity_from_start = true
		elif simulated >= 0.0 and simulated + 0.5 < float(_activity.sim_last):
			_end_activity(now, "reset", true)
			_activity_from_start = true
			restarted = true
		else:
			if simulated >= 0.0:
				_activity["sim_last"] = simulated
			return false
	if not active:
		_activity_from_start = true
		_last_crash_generation = ""
		return false
	var fixed_wing := Contract.is_true(ctx.get("fixed_wing_accepted")) and vehicle in Contract.FIXED_WING_VEHICLES
	var backend: Variant = backend_provider.call(activity_id) if backend_provider.is_valid() else ctx.get("physics_backend")
	# Without a simulated clock the summary reports 0 simulated seconds and says the observation is incomplete.
	_activity = {"mode": mode, "vehicle": vehicle, "active_us": 0, "id": activity_id, "origin": now,
		"context": _context(ctx), "slice_us": ACTIVITY_SLICE_US,
		"sim_start": maxf(simulated, 0.0), "sim_last": maxf(simulated, 0.0),
		"complete": _activity_from_start and simulated >= 0.0,
		"classification": "accepted_fixed_wing" if fixed_wing else "unsupported",
		"takeoffs": 0, "landings": 0, "aircraft_crashes": 0,
		# Captured at the activity start: a backend change needs a new flight or reset, which ends this activity.
		"physics_backend": Contract.physics_backend(backend)}
	return restarted


func _end_activity(now: int, outcome: String, finished: bool) -> void:
	var a := _activity
	_activity = {}
	# Returning Home directly on the cut must not add an empty summary to vehicle counts.
	if a.get("continuation", false) and a.active_us == 0 and a.sim_start == a.sim_last \
			and a.takeoffs == 0 and a.landings == 0 and a.aircraft_crashes == 0:
		return
	var fixed := str(a["classification"]) == "accepted_fixed_wing"
	_append({"name": "activity_summary", "vehicle_id": str(a.vehicle),
		"active_seconds": clampi(int(a.active_us) / 1000000, 0, Contract.ACTIVITY_MAX_ACTIVE_S),
		"simulated_seconds": clampi(int(float(a.sim_last) - float(a.sim_start)), 0, Contract.ACTIVITY_MAX_SIMULATED_S),
		"outcome": outcome, "complete_observation": finished and Contract.is_true(a.get("complete")),
		"classification": str(a.classification),
		"takeoffs": int(a.takeoffs) if fixed else null,
		"landings": int(a.landings) if fixed else null,
		"aircraft_crashes": int(a.aircraft_crashes) if fixed else null,
		"physics_backend": str(a.get("physics_backend", "unknown"))}, now, a.context, int(a.origin))


## Number the event, keep batches context-stable and seal when full. `event` arrives without its seq.
func _append(event: Dictionary, now: int, observed_context: Dictionary = {}, origin_usec := -1) -> void:
	if state != Policy.ON or _session_id == "":
		return
	var origin := now if origin_usec < 0 else origin_usec
	if now - origin >= Queue.TTL_USEC:
		return
	var context := _context(_read_context()) if observed_context.is_empty() else observed_context
	if not _pending.is_empty() and (context != _pending_context or _pending_session != _session_id):
		_seal(now)
	if _pending.is_empty():
		_pending_context = context
		_pending_session = _session_id
	_seq += 1
	var numbered := {"name": event.name, "seq": _seq}
	for key: String in event:
		if key != "name" and key != "seq": # builders may carry a placeholder seq; the session numbers events
			numbered[key] = event[key]
	_pending.append(numbered)
	_pending_origins.append(origin)
	if _pending.size() >= Contract.MAX_EVENTS:
		_seal(now)
	else:
		state_changed.emit.call_deferred()


func _seal(now: int) -> void:
	_expire_unsealed(now)
	_last_seal_usec = now
	if _pending_context == _error_context:
		_flush_errors_into_pending()
	_seal_pending(now)
	if not _errors.is_empty():
		_pending_context = _error_context
		_pending_session = _session_id
		_flush_errors_into_pending()
		_seal_pending(now)


func _seal_pending(now: int) -> void:
	if _pending.is_empty():
		return
	var batch := _batch(_pending, _pending_context, _pending_session, Contract.random_id())
	var oldest := int(_pending_origins.min())
	# Encode synchronously before clearing the borrowed event list.
	var checked := Contract.checked_encoding(batch)
	_clear_pending()
	if checked.error != "":
		local_drops += 1
		push_warning("telemetry: dropped a batch that failed the local contract check (%s)" % checked.error)
		return
	queue.push(checked.body, generation, now / 1000000.0, oldest / 1000000.0)
	if sender.busy() and queue.active_serial < 0:
		sender.cancel()
	# Observers may change admission or record errors. Notify after the collector transition finishes.
	state_changed.emit.call_deferred()


func _flush_errors_into_pending() -> void:
	if _errors.is_empty() or _pending.size() >= Contract.MAX_EVENTS:
		return
	for category: String in Contract.ERROR_CATEGORIES:
		if _errors.has(category) and _pending.size() < Contract.MAX_EVENTS:
			_seq += 1
			_pending.append(Contract.error_count(_seq, category, int(_errors[category])))
			_pending_origins.append(int(_error_origins[category]))
			_errors.erase(category)
			_error_origins.erase(category)
	if _errors.is_empty():
		_error_context = {}


func _batch(events: Array[Dictionary], context: Dictionary, session_id: String, batch_id: String) -> Dictionary:
	return {"schema_version": Contract.SCHEMA_VERSION, "notice_version": str(release.get("notice", "")),
		"session_id": session_id, "batch_id": batch_id,
		"build": {"release_id": str(release.get("release_id", "")), "channel": str(release.get("channel", "")),
			"engine_minor": Contract.ENGINE_MINOR},
		"context": context, "events": events}


func _read_context() -> Dictionary:
	return context_provider.call() if context_provider.is_valid() else {}


func _mode(ctx: Dictionary) -> String:
	var mode := str(ctx.get("mode", "other"))
	return mode if mode in Contract.MODES else "other"


func _vehicle(ctx: Dictionary, active: bool) -> String:
	# Home and Workshop editing have no simulated vehicle.
	return Contract.vehicle_id(str(ctx.get("vehicle", "")), Contract.is_true(ctx.get("custom"))) \
		if active else "none"


func _frame_cap(ctx: Dictionary) -> int:
	return int(ctx.get("max_fps", hardware_facts.get("max_fps", Engine.max_fps)))


## Hardware is classified once per admission (after the grant). Project a detached wire context.
func _context(ctx: Dictionary) -> Dictionary:
	if _hardware.is_empty():
		var facts := hardware_facts.duplicate()
		facts.window_size = Vector2i.ZERO
		_hardware = Hardware.context(facts)
	var out := _hardware.duplicate()
	var size: Vector2i = ctx.get("window_size", Vector2i.ZERO)
	out.workload = Hardware.workload(ctx, _hardware.workload)
	out.resolution_class = Hardware.resolution_class(size)
	out.resolution_basis = "viewport_coordinates" if size != Vector2i.ZERO else "unknown"
	out.vsync = Hardware.vsync(int(ctx.get("vsync", -1)))
	out.fps_cap_bucket = Hardware.fps_cap(_frame_cap(ctx))
	var profile := str(ctx.get("graphics_profile", "unknown"))
	out.graphics_profile = profile if profile in Contract.CONTEXT_VALUES.graphics_profile else "unknown"
	var input := str(ctx.get("input_class", "unknown"))
	out.input_class = input if input in Contract.CONTEXT_VALUES.input_class else "unknown"
	return out


func _on_sent(serial: int, status: int, retry_after_s: float) -> void:
	if state != Policy.ON or not queue.is_active(serial):
		return # a request from an earlier generation, or the gate closed meanwhile
	var outcome: String = queue.complete(serial, status, int(clock_usec.call()) / 1000000.0, retry_after_s)
	if outcome == Queue.SUSPEND:
		# The service refused this build: off for this process; the saved choice is unchanged.
		suspended = true
		_stop()
		_apply()
		return
	state_changed.emit()
