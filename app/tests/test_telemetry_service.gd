# TELEM-02…06: the telemetry service end to end with injected clocks, a scripted observation context and a fake
# sender: nothing before Enable, cadence windows, activity summaries, sealing, sending, the off switch and its
# generation fence, locale gating, service suspension and session rotation. No network.
# Run: godot --headless --path . --script res://tests/test_telemetry_service.gd
extends SceneTree

const Service := preload("res://telemetry/telemetry_service.gd")
const Store := preload("res://telemetry/telemetry_consent_store.gd")
const Contract := preload("res://telemetry/telemetry_contract.gd")
const Queue := preload("res://telemetry/telemetry_queue.gd")
const FlightEvent := preload("res://statistics/flight_event.gd")

const PATH := "user://test_telemetry_service_consent.cfg"
const FRAME_US := 16667


class FakeSender extends Node:
	signal finished(serial: int, status: int, retry_after_s: float)
	var sent: Array[Dictionary] = []
	var cancels := 0
	var _busy := false

	func busy() -> bool:
		return _busy

	func send(endpoint: String, body: PackedByteArray, serial: int) -> bool:
		sent.append({"endpoint": endpoint, "body": body, "serial": serial})
		_busy = true
		return true

	func cancel() -> void:
		cancels += 1
		_busy = false

	func answer(status: int, retry_after := -1.0) -> void:
		var last: Dictionary = sent[-1]
		_busy = false
		finished.emit(int(last.serial), status, retry_after)


var _failures := 0
var _now := 0
var _frames := 0
var _day := 20775 # 2026-11-18, as days since the Unix epoch
var _ctx := {}


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	await process_frame # the root must be in the tree so add_child() runs _ready() at once
	_remove()
	_unavailable()
	_lab_veto()
	_audience()
	_lifecycle()
	_failed_revocation_restart()
	_event_contexts()
	_context_boundaries()
	_dynamic_scale()
	_activities()
	_pilot_funnel()
	_pilot_boundaries()
	_crash_revisions_across_slices()
	_off_switch_and_suspension()
	_rotation_and_partial_activity()
	_epoch_entry_boundaries()
	_observation_retention()
	_sealing_can_evict_the_active_batch()
	await _notification_can_disable_after_rotation()
	_activity_delivery_boundaries()
	_activity_retry_and_withdrawal()
	_quit_in_flight_keeps_slices()
	_remove()
	print("all telemetry service checks passed" if _failures == 0 else "%d failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _service(release := {}) -> Node:
	var s: Node = Service.new()
	s.release = release if not release.is_empty() else {"ok": true, "reason": "qualification",
		"endpoint": "http://127.0.0.1:9/v1/batches", "operator": "Test", "contact": "-", "release_id": "v0.2.9",
		"channel": "stable", "notice": Contract.NOTICE_VERSION, "qualification": true}
	s.interactive = true
	s.consent_path = PATH
	s.locale = "en"
	s.clock_usec = func() -> int: return _now
	s.frames_drawn = func() -> int: return _frames
	s.utc_day = func() -> int: return _day
	s.hardware_facts = {"os": "Linux", "architecture": "x86_64", "cpu": "AMD Ryzen 5 5600X", "threads": 12,
		"memory_bytes": 17179869184, "gpu": "NVIDIA GeForce RTX 3060", "renderer": "forward_plus", "driver": "vulkan"}
	s.context_provider = func() -> Dictionary: return _ctx
	s.sender = FakeSender.new()
	_ctx = {"mode": "home", "activity": false, "vehicle": "", "eligible": true, "window_size": Vector2i(1920, 1080), "vsync": 1,
		"max_fps": 0, "graphics_profile": "unknown", "input_class": "keyboard"}
	root.add_child(s)
	return s


func _enabled_service() -> Node:
	var s := _service()
	_check("explicit grant for this run", s.enable() == OK and s.state == "on")
	return s


## Advance `seconds` of eligible 60 Hz frames, letting the service process each one.
func _run(s: Node, seconds: float) -> void:
	var steps := int(seconds * 1000000.0 / FRAME_US)
	for i: int in steps:
		_now += FRAME_US
		_frames += 1
		if _ctx.has("simulated_seconds"):
			_ctx.simulated_seconds = float(_ctx.simulated_seconds) + FRAME_US / 1000000.0
		s._process(0.0)


func _batches(s: Node) -> Array:
	var out := []
	for item: Dictionary in s.queue.items:
		out.append(JSON.parse_string(item.body.get_string_from_utf8()))
	return out


func _events(s: Node, name: String) -> Array:
	var out := []
	for batch: Variant in _batches(s):
		for event: Dictionary in batch.events:
			if event.name == name:
				out.append(event)
	for event: Dictionary in s._pending:
		if event.name == name:
			out.append(event)
	return out


func _lab_veto() -> void:
	if OS.get_environment("OPENRC_TELEMETRY_DISABLE") == "":
		return
	var blocked := _service({"ok": true, "notice": Contract.NOTICE_VERSION, "qualification": true,
		"endpoint": "https://telemetry.example.invalid/v1/batches"})
	_check("a qualification label cannot bypass the lab veto for a remote endpoint",
		blocked.state == "unavailable" and blocked.enable() == ERR_UNAVAILABLE and blocked._session_id == "")
	blocked.free()
	var s := _enabled_service()
	s._seal(_now)
	_check("loopback fixture has pending bytes", not s.queue.items.is_empty())
	s.release.qualification = false
	_now += Service.SEAL_INTERVAL_US
	s._process(0.0)
	_check("local policy purges a live session and stays closed",
		s.state == "unavailable" and s.queue.items.is_empty() and s._session_id == ""
		and s.sender.sent.is_empty() and s.enable() == ERR_UNAVAILABLE)
	s.free()
	_remove()


func _unavailable() -> void:
	Store.save_choice("enabled", Contract.NOTICE_VERSION, PATH)
	var s := _service({"ok": false, "reason": "development"})
	_check("a build without telemetry is unavailable even with a saved grant", s.state == "unavailable"
		and not s.is_processing())
	_check("an unavailable build cannot be enabled", s.enable() == ERR_UNAVAILABLE and s.state == "unavailable")
	s.disable()
	_check("disabling an unavailable build writes nothing", Store.load_choice(PATH).choice == "enabled")
	s.queue_free()
	_remove()


func _audience() -> void:
	var s := _service()
	var reads := [0]
	s.system_language = func() -> String:
		reads[0] += 1
		return "pt_BR"
	s.set_locale("de")
	_check("unreviewed language blocks audience probes", s.enable() == ERR_UNAVAILABLE and reads[0] == 0)
	s.set_locale("es_MX")
	_check("no language probes before consent", reads[0] == 0 and s.preview_text().is_empty())
	s.enable()
	var start: Dictionary = _events(s, "session_started")[0]
	_check("only language categories are sent, no country or region", reads[0] == 1 and start.audience == {
		"ui_language": "es", "system_language": "pt"})
	s.set_locale("en")
	_check("language describes admission only", reads[0] == 1 and _events(s, "session_started") == [start])
	s.disable()
	_check("withdrawal drops audience data", s.preview_text().is_empty())
	s.system_language = func() -> String: return "pl-PL"
	s.enable()
	_check("unknown fields cannot send free text", _events(s, "session_started")[0].audience == {
		"ui_language": "en", "system_language": "other"})
	_check("unset system language stays unknown", Service._language("C") == "unknown" and Service._language("") == "unknown")
	s.disable()
	s.queue_free()
	_remove()


func _lifecycle() -> void:
	var s := _service()
	_check("first launch asks and collects nothing", s.state == "ask" and s.reason == "unset" and not s.is_processing(),
		"%s processing=%s" % [str(s.status()), s.is_processing()])
	_run(s, 70.0)
	_check("nothing is queued or sent before Enable", s.queue.items.is_empty() and s._pending.is_empty()
		and s.sender.sent.is_empty())
	_check("Enable grants this launch and records the answered notice", s.enable() == OK and Store.load_choice(PATH).choice == "seen" and s.state == "on")
	_check("admission starts a session", _events(s, "session_started").size() == 1)
	_run(s, 41.0)
	var windows := _events(s, "performance_window")
	_check("ten seconds of warmup, then a complete 30 s steady window", windows.size() == 2
		and windows[0].phase == "warmup" and not windows[0].window_complete and windows[1].phase == "steady"
		and windows[1].window_complete and windows[1].mode == "home" and windows[1].vehicle_id == "none", str(windows))
	_check("drawn frames equal processed intervals at 60 Hz", int(windows[1].rendered_frames) == int(windows[1].interval_count))
	_run(s, 20.0)
	_check("a batch is sealed after 60 s", s.queue.items.size() == 1, str(s.queue.items.size()))
	var batch: Dictionary = _batches(s)[0]
	_check("the sealed batch carries the classified context only", batch.context.gpu_family == "nvidia_rtx"
		and batch.context.cpu_family == "amd_ryzen" and batch.context.resolution_class == "1080p"
		and batch.context.fps_cap_bucket == "unlimited" and batch.context.input_class == "keyboard"
		and batch.context.workload.gpu_model == "rtx_3060" and batch.context.workload.gpu_generation == "rtx_30"
		and batch.events[0].hardware.cpu_series == "ryzen_4000_5000"
		and not JSON.stringify(batch).contains("GeForce") and not JSON.stringify(batch).contains("5600"), str(batch.context))
	_check("the sealed batch satisfies the contract", Contract.check_batch(_ints(batch)) == "", Contract.check_batch(_ints(batch)))
	_check("it was sent to the configured endpoint", s.sender.sent.size() == 1
		and s.sender.sent[0].endpoint == "http://127.0.0.1:9/v1/batches" and s.sender.sent[0].body == s.queue.items[0].body)
	_check("the preview shows the exact pending bytes", s.preview_text().contains(s.queue.items[0].body.get_string_from_utf8()))
	s.sender.answer(202)
	_check("202 removes it", s.queue.items.is_empty() and s.queue.sent_ok == 1 and s.status().sent == 1)
	_check("without a graphics provider the context's own value applies", batch.context.graphics_profile == "unknown")
	_ctx.graphics_profile = "custom"
	s.note_error("asset_load_failed")
	s.note_error("asset_load_failed")
	s.note_error("not_a_category")
	_run(s, 61.0)
	var errors := _events(s, "error_count")
	_check("errors are coalesced counters", errors.size() == 1 and int(errors[0].count) == 2
		and errors[0].category == "asset_load_failed", str(errors))
	_check("a new window uses the applied graphics profile", s._pending_context.get("graphics_profile") == "custom",
		str(s._pending_context))
	_ctx.eligible = false
	_run(s, 1.0)
	_check("a pause closes the open window as partial", _events(s, "performance_window").back().window_complete == false)
	_ctx.eligible = true
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(PATH + ".tmp")) # the decline cannot be written
	_check("a failed decline is reported, stays off and leaves no grant on disk", s.disable() != OK and s.state == "off"
		and Store.load_choice(PATH).choice != "enabled" and s.status().save_error != OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH + ".tmp"))
	s.queue_free()


func _failed_revocation_restart() -> void:
	for previous: String in ["ask", "enabled", "seen"]:
		Store.save_choice(previous, Contract.NOTICE_VERSION, PATH)
		var resumed := _service()
		_check("answered notice stays silent after " + previous, resumed.state == "off" and not resumed.is_processing())
		resumed.free()
		Store.save_choice(previous, "old", PATH)
		var changed := _service()
		_check("a changed notice asks again after " + previous, changed.state == "ask" and changed.reason == "new_notice")
		changed.free()

	var refused := func(_choice: String, _notice: String, _path: String) -> Error: return ERR_FILE_NO_PERMISSION
	for legacy: bool in [false, true]:
		_remove()
		if legacy:
			Store.save_choice("enabled", Contract.NOTICE_VERSION, PATH)
		var s := _service()
		_check("a new process starts with no grant or token", s.state == ("off" if legacy else "ask") and s._session_id.is_empty())
		if legacy:
			s.persist_choice = refused
			_check("an explicit grant with unwritable storage applies in memory", s.enable() != OK and s.state == "on")
		else:
			_check("ordinary Enable records the answered notice", s.enable() == OK and s.state == "on"
				and Store.load_choice(PATH).choice == "seen")
			s.persist_choice = refused
		_run(s, 65)
		_check("the active process had an in-flight request", s.sender.busy())
		var saved := "enabled" if legacy else "seen"
		_check("failed revocation cancels the request and preserves the old file", s.disable() != OK
			and s.state == "off" and s.queue.items.is_empty() and not s.sender.busy() and Store.load_choice(PATH).choice == saved)
		s.free()
		var restarted := _service()
		_run(restarted, 65)
		_check("restart with the surviving choice sends nothing", restarted.state == "off"
			and restarted.sender.sent.is_empty() and restarted._pending.is_empty() and restarted._session_id.is_empty())
		restarted.free()
	_remove()


func _event_contexts() -> void:
	var s := _enabled_service()
	_run(s, 0.1)
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "mt8-bisonte",
		"simulated_seconds": 0.0, "input_class": "keyboard"}, true)
	_run(s, 1)
	s.note_error("asset_load_failed")
	_ctx.input_class = "gamepad"
	s.note_error("asset_load_failed")
	s.note_error("asset_load_failed")
	_run(s, 1)
	_ctx.merge({"mode": "home", "activity": false, "input_class": "rc"}, true)
	_run(s, 0.1)
	s._seal(_now)
	var errors := {}
	var activity_inputs := []
	for batch: Dictionary in _batches(s):
		for event: Dictionary in batch.events:
			if event.name == "error_count":
				errors[batch.context.input_class] = int(event.count)
			elif event.name == "activity_summary":
				activity_inputs.append(batch.context.input_class)
	_check("error counters keep the context of their occurrences", errors == {"keyboard": 1, "gamepad": 2}, str(errors))
	_check("the outgoing activity keeps its slice-entry context on return to Home",
		activity_inputs == ["keyboard"], str(activity_inputs))
	s.free()


func _dynamic_scale() -> void:
	var s := _enabled_service()
	_ctx.merge({"viewport_size": Vector2i(2560, 1440), "scale_3d": 1.0, "dynamic_scale": true})
	_run(s, 23.0)
	_ctx.scale_3d = 0.75
	_run(s, 18.0)
	var windows := _events(s, "performance_window")
	_check("dynamic scaling keeps a complete steady window", windows.size() == 2 and windows[1].window_complete
		and s._pending_context.workload.render_class == "mixed" and s._pending_context.workload.render_scale == "mixed")
	_run(s, 31.0)
	_check("next steady window starts fresh", s._pending_context.workload.render_class == "1080p"
		and s._pending_context.workload.render_scale == "68_75")
	s.queue_free()


func _context_boundaries() -> void:
	for change: Dictionary in [
		{"window_size": Vector2i(3840, 2160)}, {"window_size": Vector2i(1919, 1080)},
		{"vsync": DisplayServer.VSYNC_DISABLED}, {"max_fps": 60},
		{"input_class": "gamepad"}, {"graphics_revision": 1}, {"activity_revision": 1},
		{"activity_id": 2}, {"screen": 1}, {"scale_3d": 0.75}, {"window_mode": Window.MODE_FULLSCREEN},
	]:
		var s := _enabled_service()
		_ctx.merge({"mode": "flight", "activity": true, "vehicle": "f4u-corsair-250", "activity_id": 1,
			"simulated_seconds": 0.0, "max_fps": 50, "graphics_profile": "custom"}, true)
		_run(s, 25.0)
		var old_context: Dictionary = s._window_context
		_ctx.merge(change, true)
		_run(s, 41.0)
		var measured := []
		var batches := _batches(s)
		batches.append({"context": s._pending_context, "events": s._pending})
		for b: Dictionary in batches:
			for event: Dictionary in b.events:
				if event.name == "performance_window":
					measured.append({"context": b.context, "event": event})
		_check("context change splits a partial and restarts warmup: " + str(change),
			measured.size() == 4 and measured[1].context == old_context
			and measured[1].event.phase == "steady" and not measured[1].event.window_complete
			and int(measured[1].event.interval_sum_us) < 15_050_000
			and measured[2].event.phase == "warmup" and not measured[2].event.window_complete
			and measured[3].context == s._window_context and measured[3].event.window_complete
			and int(measured[3].event.interval_sum_us) >= 30_000_000, str(measured))
		if change.has("activity_revision"):
			_check("a presentation/recorder boundary alone does not complete an activity",
				_events(s, "activity_summary").is_empty())
		s.queue_free()


func _milestones(s: Node) -> Array:
	return _events(s, "pilot_progress").map(func(event: Dictionary) -> String: return event.milestone)


func _runway(s: Node, plane := "f4u-corsair-250") -> void:
	s._process(0.0)
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": plane, "fixed_wing_accepted": true,
		"runway_start": true, "simulated_seconds": 0.0, "activity_id": 42}, true)
	s._process(0.0)


func _pilot_funnel() -> void:
	var s := _enabled_service()
	s.note_aircraft_choice("f4u-corsair-250")
	_runway(s)
	var takeoff := FlightEvent.make({}, "TAKEOFF", 2, 1, "local-flight", "", "")
	_now += 60000000
	s.note_flight_events([takeoff, takeoff])
	_ctx.airborne_seconds = 29.999
	s._process(0.0)
	_check("one observed Home choice and first takeoff, exact 60 s boundary",
		_milestones(s) == ["ready", "chosen", "takeoff_60_179"], str(_milestones(s)))
	_ctx.airborne_seconds = 30.0
	s._process(0.0)
	s._activity.active_us = Service.ACTIVITY_SLICE_US - FRAME_US
	_now += FRAME_US
	s._process(0.0)
	_ctx.airborne_seconds = 119.999
	s.note_flight_events([FlightEvent.make({}, "LANDING_SUCCESS", 3, 2, "wrong", "", "")])
	_check("a slice preserves one accepted flight, no time from a different landing",
		_events(s, "activity_summary").size() == 1 and _milestones(s) == ["ready", "chosen", "takeoff_60_179", "airborne_30"])
	_ctx.airborne_seconds = 120.0
	s.note_flight_events([FlightEvent.make({}, "LANDING_SUCCESS", 4, 3, "local-flight", "", ""),
		FlightEvent.make({}, "TOUCH_AND_GO", 4, 4, "local-flight", "", ""), takeoff])
	_check("touch and go is a landing, not a second confirmed takeoff", _milestones(s).back() == "landed")
	s.note_flight_events([FlightEvent.make({}, "TAKEOFF", 5, 5, "local-second", "", "")])
	_check("ordered funnel includes the final accepted sample at landing",
		_milestones(s) == ["ready", "chosen", "takeoff_60_179", "airborne_30", "airborne_120", "landed", "again"])
	s._seal(_now)
	for batch: Dictionary in _batches(s):
		_check("pilot batch is closed v3 with no flight identifiers",
			Contract.check_batch(_ints(batch)) == "" and not JSON.stringify(batch).contains("local-"))
	_check("preview includes milestones", s.preview_text().contains("pilot_progress"))
	s.disable()
	_check("revocation erases the attempt and preview", s._pilot == null and _milestones(s).is_empty()
		and not s.preview_text().contains("pilot_progress"))
	s.queue_free()


func _pilot_boundaries() -> void:
	var initial_day := _day
	for phase: String in ["ground", "lt30", "later"]:
		var s := _enabled_service()
		_runway(s, "jensen-das-ugly-stik-60")
		var flight := ""
		var expected := ["ready"]
		if phase != "ground":
			flight = "flight"
			_now += 180000000 if phase == "later" else 1000
			s.note_flight_events([FlightEvent.make({}, "TAKEOFF", 1, 1, flight, "", "")])
			expected.append("takeoff_ge180" if phase == "later" else "takeoff_lt60")
			_ctx.airborne_seconds = 30.0 if phase == "later" else 15.0
			if phase == "later":
				expected.append("airborne_30")
		var crash := FlightEvent.make({}, "CRASH", 2, 2, flight, "", "accident")
		s.note_flight_events([crash, crash])
		expected.append("crash_" + phase)
		if phase == "lt30":
			_ctx.merge({"mode": "home", "activity": false}, true)
			expected.append("home_after_crash")
		else:
			_ctx.activity_revision = 1
			expected.append("reset_after_crash")
		s._process(0.0)
		_check("one " + phase + " crash and its observed next action", _milestones(s) == expected, str(_milestones(s)))
		s.queue_free()
	for boundary: String in ["custom", "air_start", "rotation", "expiry", "reset", "mid_flight"]:
		var s := _enabled_service()
		if boundary != "mid_flight":
			s._process(0.0)
		_ctx.merge({"mode": "flight", "activity": true, "vehicle": "f4u-corsair-250", "activity_id": 42,
			"fixed_wing_accepted": true, "runway_start": boundary != "air_start", "custom": boundary == "custom",
			"simulated_seconds": 0.0}, true)
		s._process(0.0)
		if boundary == "rotation":
			_day += 1
		if boundary == "expiry":
			_now += 600000000 # Ten minutes from grant, independent of queue settings.
		if boundary == "reset":
			_ctx.activity_revision = 1
		s.note_flight_events([FlightEvent.make({}, "TAKEOFF", 1, 1, "flight", "", "")])
		if boundary == "expiry":
			_check("pilot observation ends at ten minutes", s._pilot == null and "takeoff_ge180" not in _milestones(s))
		else:
			_check("pilot attempt stays isolated across " + boundary,
				_milestones(s) == (["ready"] if boundary == "reset" else []), str(_milestones(s)))
		s.queue_free()
	_day = initial_day


func _activities() -> void:
	var s := _enabled_service()
	var queries: Array[int] = []
	s.backend_provider = func(id: int) -> String:
		queries.append(id)
		return "native" if queries.size() == 1 else "not_applicable"
	_run(s, 1.0)
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "f4u-corsair-250", "fixed_wing_accepted": true, "simulated_seconds": 0.0}, true)
	_run(s, 5.0)
	var crash := FlightEvent.make({}, "CRASH", 1, 3, "flight", "episode", "accident")
	s.note_flight_events([{"type": "TAKEOFF"}, {"type": "TOUCHDOWN"}, {"type": "LANDING_SUCCESS"}, crash, "x"])
	_run(s, 5.0)
	_ctx.merge({"mode": "home", "activity": false, "vehicle": "", "fixed_wing_accepted": false}, true)
	_ctx.erase("simulated_seconds")
	_run(s, 1.0)
	var summaries := _events(s, "activity_summary")
	_check("a fixed-wing flight is summarized when it returns home", summaries.size() == 1, str(summaries))
	if summaries.size() == 1:
		var a: Dictionary = summaries[0]
		_check("backend read once per flight, never on Home", queries == [0] and a.physics_backend == "native")
		_check("accepted classifier counts, durations and outcome", a.vehicle_id == "f4u-corsair-250"
			and a.classification == "accepted_fixed_wing" and int(a.takeoffs) == 1 and int(a.landings) == 1
			and int(a.aircraft_crashes) == 1 and a.outcome == "returned_home" and a.complete_observation == true
			and int(a.active_seconds) == 9 and int(a.simulated_seconds) == 9, str(a))
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "mt8-bisonte", "simulated_seconds": 0.0}, true)
	_run(s, 3.0)
	_ctx.simulated_seconds = 0.0 # restarted
	_run(s, 2.0)
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "my-own-truck", "custom": true}, true)
	_run(s, 2.0)
	_ctx.merge({"mode": "home", "activity": false, "vehicle": "", "custom": false}, true)
	_ctx.erase("simulated_seconds")
	_run(s, 1.0)
	summaries = _events(s, "activity_summary")
	_check("a vehicle change and reset each refresh the backend", queries.size() == 4)
	_check("a restart closes the car's activity as reset, with no classifier counts", summaries.size() == 4
		and summaries[1].outcome == "reset" and summaries[1].classification == "unsupported"
		and summaries[1].takeoffs == null and summaries[1].vehicle_id == "mt8-bisonte", str(summaries))
	_check("custom content is never named", summaries.size() == 4 and summaries[3].vehicle_id == "custom"
		and not JSON.stringify(_batches(s)).contains("my-own-truck"))
	# Workshop editing is measured as its own mode with no vehicle, and is not a vehicle activity.
	_ctx.merge({"mode": "workshop", "activity": false, "vehicle": "my-draft", "custom": true}, true)
	_run(s, 12.0)
	_ctx.merge({"mode": "home", "activity": false, "vehicle": "", "custom": false}, true)
	_run(s, 1.0)
	var workshop_windows := _events(s, "performance_window").filter(func(w: Dictionary) -> bool: return w.mode == "workshop")
	_check("Workshop editing: windows with no vehicle and no activity summary", not workshop_windows.is_empty()
		and workshop_windows.all(func(w: Dictionary) -> bool: return w.vehicle_id == "none")
		and _events(s, "activity_summary").size() == 4 and not JSON.stringify(_batches(s)).contains("my-draft"), str(workshop_windows))
	s.queue_free()


func _crash_revisions_across_slices() -> void:
	var s := _enabled_service()
	_run(s, 1.0)
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "f4u-corsair-250", "fixed_wing_accepted": true,
		"simulated_seconds": 0.0}, true)
	_run(s, 1.0)
	var first := FlightEvent.make({}, "CRASH", 2, 7, "flight", "episode", "first")
	var update := FlightEvent.make({}, "CRASH", 3, 8, "flight", "episode", "first", {}, true, 1)
	var next := FlightEvent.make({}, "CRASH", 4, 12, "flight", "episode-2", "second", {}, true)
	_check("crash fixtures follow the semantic event contract", FlightEvent.valid(first) and FlightEvent.valid(update)
		and FlightEvent.valid(next))
	s.note_flight_events([first, first])
	_run(s, 300.0)
	s.note_flight_events([update, first, next, next])
	# The detector may reset even when the sampled simulated clock changes by less than 0.5 seconds.
	_ctx.simulated_seconds = float(_ctx.simulated_seconds) - 0.25
	_run(s, 0.1)
	var short_restart := FlightEvent.make({"generation_id": "short-reset"}, "CRASH", 1, 1, "new-flight", "episode", "third")
	s.note_flight_events([short_restart, short_restart])
	# Statistics can emit the next generation before the telemetry frame sampler sees the reset.
	var restarted := FlightEvent.make({"generation_id": "reset"}, "CRASH", 2, 1, "new-flight", "episode", "fourth")
	s.note_flight_events([restarted])
	_ctx.simulated_seconds = 0.0
	_run(s, 1.0)
	s.note_flight_events([restarted])
	var next_after_reset := FlightEvent.make({"generation_id": "reset"}, "CRASH", 4, 2, "new-flight", "episode", "fifth")
	s.note_flight_events([next_after_reset])
	_ctx.merge({"mode": "home", "activity": false}, true)
	_run(s, 1.0)
	var summaries := _events(s, "activity_summary")
	_check("crash counts track initial events across slices and detector generations",
		summaries.size() == 3 and summaries[0].outcome == "slice" and summaries[1].outcome == "reset"
		and summaries[2].outcome == "returned_home"
		and summaries.map(func(a: Dictionary) -> int: return int(a.aircraft_crashes)) == [1, 3, 1], str(summaries))
	_check("classifier identifiers stay out of the telemetry preview", not s.preview_text().contains("short-reset")
		and not s.preview_text().contains("generation_id") and not s.preview_text().contains("sequence"))
	s.queue_free()


func _off_switch_and_suspension() -> void:
	var s := _enabled_service()
	_run(s, 65.0)
	_check("a request is in flight", s.sender.sent.size() == 1 and s.sender.busy())
	var generation: int = s.generation
	_check("turning off saves the choice", s.disable() == OK and Store.load_choice(PATH).choice == "disabled")
	_check("off drops every pending byte, window and token", s.state == "off" and s.reason == "declined"
		and s.queue.items.is_empty() and s._pending.is_empty() and s._session_id == "" and s._window == null
		and s.generation > generation and s.sender.cancels >= 1 and not s.is_processing())
	s.sender.finished.emit(int(s.sender.sent[0].serial), 202, -1.0)
	_check("a late answer from before the switch changes nothing", s.queue.sent_ok == 0)
	_run(s, 70.0)
	_check("nothing is collected while off", s.queue.items.is_empty() and s._pending.is_empty())
	s.enable()
	var session_after: String = s._session_id
	_check("re-enabling starts a fresh session", session_after != "" and s.state == "on")
	s.set_locale("de")
	_check("an unreviewed language turns collection off without changing the saved choice", s.state == "off"
		and s.reason == "locale" and s._session_id == "" and Store.load_choice(PATH).choice == "seen")
	s.set_locale("es")
	_check("a reviewed language resumes with another fresh session", s.state == "on" and s._session_id != session_after)
	_run(s, 65.0)
	s.sender.answer(410)
	_check("410 suspends this process but keeps the player's choice", s.state == "off" and s.reason == "suspended"
		and s.queue.items.is_empty() and Store.load_choice(PATH).choice == "seen")
	_check("a suspended service cannot be re-enabled in-process", s.enable() == ERR_UNAVAILABLE and s.state == "off")
	s.queue_free()


func _rotation_and_partial_activity() -> void:
	_ctx = {}
	var s := _enabled_service()
	# The explicit grant begins this observation, while a flight is already running: that activity is not complete.
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "p51d-mustang-120", "fixed_wing_accepted": true, "simulated_seconds": 0.0}, true)
	_check("explicit enable admits this process", s.state == "on")
	_run(s, 3.0)
	_ctx.merge({"mode": "home", "activity": false, "vehicle": "", "fixed_wing_accepted": false}, true)
	_ctx.erase("simulated_seconds")
	_run(s, 1.0)
	var summaries := _events(s, "activity_summary")
	_check("an activity already running at admission is not a complete observation", summaries.size() == 1
		and summaries[0].complete_observation == false, str(summaries))
	s._seal(_now)
	var first: String = s._session_id
	_day = 20776
	_run(s, 31.0)
	_check("the UTC day boundary rotates the session token", s._session_id != first and s._session_id != "")
	var sessions := {}
	for batch: Variant in _batches(s):
		sessions[batch.session_id] = true
	_check("old batches keep their own token", sessions.has(first), str(sessions.keys()))
	_now += 4 * 3600 * 1000000
	var second: String = s._session_id
	_now += FRAME_US
	s._process(0.0) # the first frame after the bound retires the previous token
	_check("four hours rotate the session token before observing a new frame", s._session_id != second
		and s._pending.is_empty() and s._seq == 0)
	s.queue_free()


func _epoch_entry_boundaries() -> void:
	for entry: String in ["frame", "error", "flight_event"]:
		_day = 20777
		var s := _enabled_service()
		_ctx.merge({"mode": "flight", "activity": true, "vehicle": "f4u-corsair-250",
			"simulated_seconds": 0.0, "fixed_wing_accepted": true}, true)
		_run(s, 15.0)
		s._seal(_now)
		s._process(0.0)
		var old_session: String = s._session_id
		var old_generation: int = s.generation
		var sealed: Dictionary = s.queue.items[0].duplicate(true)
		_check("the old epoch has an in-flight batch, an open window and an activity",
			s.sender.busy() and s._window != null and not s._window.is_empty() and not s._activity.is_empty())

		s.note_error("asset_load_failed")
		s.note_error("renderer_unavailable")
		s.note_flight_events([{"type": "TAKEOFF"}])
		for _index: int in Contract.MAX_EVENTS - 1:
			s._append(Contract.error_count(0, "aircraft_validation_failed", 1), _now)
		var notified := [false]
		s.state_changed.connect(func() -> void: notified[0] = true)

		_ctx.eligible = false
		if entry == "flight_event":
			_now = s._session_start_usec + Service.SESSION_MAX_US
			_ctx.simulated_seconds = 100.0
			s.note_flight_events([{"type": "LANDING_SUCCESS"}])
		elif entry == "error":
			_day = 20776 # a UTC clock correction also retires the epoch
			s.note_error("simulation_fault")
		else:
			_day = 20778
			_now += FRAME_US
			s._process(0.0)

		_check("the first post-boundary " + entry + " opens a fresh epoch before collection",
			s._session_id != old_session and s.generation == old_generation and s._window == null
			and s._last_usec == -1 and s._pending_session.is_empty() and s._pending.is_empty()
			and s._seq == 0 and not notified[0])
		var expected_errors: Dictionary = {"simulation_fault": 1} if entry == "error" else {}
		_check("the old epoch's unsealed observations do not cross the boundary",
			s._errors == expected_errors and not s._activity.is_empty() and not s._activity.complete
			and int(s._activity.active_us) == 0 and int(s._activity.takeoffs) == 0
			and int(s._activity.landings) == (1 if entry == "flight_event" else 0))
		if entry == "flight_event":
			_check("an expired old request is canceled on the exact four-hour rotation",
				s.queue.items.is_empty() and not s.sender.busy() and s.sender.cancels == 1)
		else:
			_check("a sealed batch retains its bytes, serial, retry state and original deadline",
				s.queue.items.size() == 1 and s.queue.items[0] == sealed and s.sender.busy())
			_now = roundi((float(sealed.observed) + Queue.TTL_S) * 1000000.0)
			s._process(0.0)
			_check("the old request expires at its original deadline after rotation",
				not s.queue.is_active(int(sealed.serial)) and s.sender.cancels == 1)
		s.sender.finished.emit(int(sealed.serial), 410, -1.0)
		_check("a late refusal from an expired request cannot suspend a later epoch", s.state == "on")
		s.queue_free()
	_day = 20775


func _observation_retention() -> void:
	_now = 0
	var s := _enabled_service()
	_ctx.eligible = false
	s._process(0.0) # Session start at monotonic time zero.
	_now = 60_000_000
	s._seal(_now)
	var sealed: Dictionary = s.queue.items[0]
	_check("sealing keeps the oldest observation timestamp", sealed.created == 60.0 and sealed.observed == 0.0)
	_now = Queue.TTL_USEC - 1
	s._process(0.0)
	_check("the batch can start one microsecond before its observation deadline", s.sender.busy())
	_now = Queue.TTL_USEC
	s._process(0.0)
	_check("an unanswered request is canceled at the original deadline",
		s.queue.items.is_empty() and not s.sender.busy() and s.sender.cancels == 1)
	_now += 1_000_000
	s.sender.finished.emit(int(sealed.serial), 202, -1.0)
	s.sender.finished.emit(int(sealed.serial), 410, -1.0)
	_check("late acceptance and refusal have no effect", s.queue.sent_ok == 0 and s.state == "on")
	s.queue_free()

	_now = 0
	s = _enabled_service()
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "f4u-corsair-250",
		"simulated_seconds": 0.0, "fixed_wing_accepted": true}, true)
	_run(s, 0.1)
	s.note_flight_events([{"type": "TAKEOFF"}])
	s.note_error("asset_load_failed")
	var last_old := _now
	_now += Queue.TTL_USEC - 1
	s.note_error("simulation_fault")
	s._append(Contract.error_count(0, "renderer_unavailable", 1), _now)
	_now = last_old + Queue.TTL_USEC
	s.note_flight_events([{"type": "LANDING_SUCCESS"}])
	s._seal(_now)
	var counts := _events(s, "error_count")
	_check("pre-seal expiry removes old data while keeping fresh events and counters",
		_events(s, "session_started").is_empty() and counts.size() == 2
		and counts[0].category == "renderer_unavailable" and counts[1].category == "simulation_fault", str(counts))
	_check("a long stall discards the old window and starts an incomplete activity",
		s._window == null and s._last_usec == -1 and not s._activity.complete
		and s._activity.active_us == 0 and s._activity.takeoffs == 0 and s._activity.landings == 1)
	s.note_error("asset_load_failed")
	s._expire_unsealed(_now + Queue.TTL_USEC)
	_check("expiring the last unsealed error discards its observed context",
		s._errors.is_empty() and s._error_context.is_empty())
	s.queue_free()


func _sealing_can_evict_the_active_batch() -> void:
	_now = 0
	var s := _enabled_service()
	_ctx.eligible = false
	s._process(0.0)
	s._seal(_now)
	s._process(0.0)
	var active: int = s.queue.active_serial
	for _index: int in Queue.MAX_BATCHES:
		s.note_error("asset_load_failed")
		s._seal(_now)
	_check("capacity eviction during sealing cancels the active request immediately",
		s.queue.items.size() == Queue.MAX_BATCHES and not s.queue.is_active(active)
		and not s.sender.busy() and s.sender.cancels == 1)
	s.sender.finished.emit(active, 410, -1.0)
	_check("an evicted request cannot suspend collection", s.state == "on")
	s.queue_free()


func _notification_can_disable_after_rotation() -> void:
	var s := _enabled_service()
	s.set_process(false)
	var old: String = s._session_id
	var observed := [false, false]
	s.state_changed.connect(func() -> void:
		if observed[0]:
			return
		observed[0] = true
		observed[1] = s.state == "on" and s._session_id != old and s._errors.get("simulation_fault") == 1
		s.disable())
	_day += 1
	s.note_error("simulation_fault")
	await process_frame
	_check("a state listener can revoke consent after observing the completed rotation",
		observed == [true, true] and s.state == "off" and s._session_id.is_empty()
		and s.queue.items.is_empty() and s._errors.is_empty())
	s.queue_free()
	_day = 20775


## TELEM-30: exact synthetic 10 Hz intervals avoid truncation in whole-second reports.
func _advance_second(s: Node) -> void:
	var start := float(_ctx.simulated_seconds)
	for frame: int in 10:
		_now += 100000
		_frames += 1
		_ctx.simulated_seconds = start + (frame + 1) / 10.0
		s._process(0.0)


func _reported_seconds(events: Array, field := "active_seconds") -> int:
	var total := 0
	for event: Dictionary in events:
		if event.name == "activity_summary":
			total += int(event[field])
	return total


func _activity_delivery_boundaries() -> void:
	# Test only. Split the first five minutes at 30 seconds, preserving later boundaries.
	# Receipt here means a fake 202, never a claim about persisted server rollups.
	for early: bool in [false, true]:
		var s := _enabled_service()
		var reads: Array[int] = []
		s.backend_provider = func(id: int) -> String:
			reads.append(id)
			return "native"
		s.queue.random = func() -> float: return 0.0
		_runway(s)
		if early:
			s._activity.slice_us = 30000000
		var acknowledged := 0
		var simulated := 0
		for second: int in range(1, 302):
			_advance_second(s)
			if early and second == 30:
				s._activity.slice_us = Service.ACTIVITY_SLICE_US - 30000000
			if s.sender.busy():
				var batch: Dictionary = JSON.parse_string(s.sender.sent[-1].body.get_string_from_utf8())
				acknowledged += _reported_seconds(batch.events)
				simulated += _reported_seconds(batch.events, "simulated_seconds")
				s.sender.answer(202)
			if second in [15, 60, 299, 301]:
				var waiting := _reported_seconds(_events(s, "activity_summary"))
				var open := int(s._activity.active_us) / 1000000
				var expected := 300 if second == 301 else 30 if early and second >= 60 else 0
				_check("one backend read per slice", reads.size() == 1 + int(early and second >= 30) + int(second >= 300))
				var detail := "early=%s active=%d open=%d waiting=%d ack=%d requests=%d bytes=%d" % [
					early, second, open, waiting, acknowledged, s.queue.hour_attempts, s.queue.hour_bytes]
				_check("quit snapshot " + detail, acknowledged == expected and simulated == expected and waiting == 0
					and open + waiting + acknowledged == second and s.queue.hour_attempts == second / 60
					and s.queue.dropped == 0 and s.local_drops == 0)
		s.free()

	# Maximum jitter delays the fifth normal send until second 340. A queued slice is
	# distinct from an acknowledged one even with a responsive receiver.
	var delayed := _enabled_service()
	delayed.queue.random = func() -> float: return 1.0
	_runway(delayed)
	for _second: int in 300:
		_advance_second(delayed)
		if delayed.sender.busy():
			delayed.sender.answer(202)
	_ctx.merge({"mode": "home", "activity": false}, true)
	delayed._process(0.0)
	var pending := _events(delayed, "activity_summary")
	_check("Home at a slice boundary leaves one queued summary and no empty tail",
		delayed.queue.sent_ok == 4 and delayed.queue.items.size() == 1 and pending.size() == 1
		and _reported_seconds(pending) == 300 and _reported_seconds(_batches(delayed)[0].events) == 300)
	delayed.free()


func _activity_retry_and_withdrawal() -> void:
	var s := _enabled_service()
	s.queue.random = func() -> float: return 0.0
	_runway(s)
	for _second: int in 300:
		_advance_second(s)
		if s.sender.busy() and s.queue.hour_attempts < 5:
			s.sender.answer(202)
	_check("the threshold frame seals exactly 300 seconds", s.sender.busy()
		and _reported_seconds(_events(s, "activity_summary")) == 300 and s._activity.active_us == 0)
	var original: PackedByteArray = s.sender.sent[-1].body
	s.sender.answer(0)
	_advance_second(s)
	_check("a lost response retries identical bytes and preserves the next interval",
		s.sender.busy() and s.sender.sent[-1].body == original and s._activity.active_us == 1000000)
	s.sender.answer(202)
	_ctx.merge({"mode": "home", "activity": false}, true)
	s._process(0.0)
	var tail := _events(s, "activity_summary")
	_check("returning Home after retry accounts only for the new interval",
		tail.size() == 1 and tail[0].active_seconds == 1 and tail[0].simulated_seconds == 1 and not tail[0].complete_observation
		and tail[0].outcome == "returned_home")
	s.disable()
	_check("withdrawal discards the remaining activity without another send",
		s.sender.sent.size() == 6 and s._pending.is_empty() and s.queue.items.is_empty() and not s.sender.busy())
	s.free()


## TELEM-19: a 12-minute flight that ends by quitting (no return to Home) still reports 10 minutes of usage in
## 5-minute slices; before, nothing was reported for flights shorter than the 30-minute slice.
func _quit_in_flight_keeps_slices() -> void:
	_day = 20775
	var s := _enabled_service()
	_run(s, 1.0)
	_ctx.merge({"mode": "flight", "activity": true, "vehicle": "f4u-corsair-250", "fixed_wing_accepted": true,
		"simulated_seconds": 0.0}, true)
	# Answer during flight so this test measures the final unsealed slice, independently of offline expiry.
	for _second: int in 751:
		_run(s, 1.0)
		if s.sender.busy():
			s.sender.answer(202)
	var slices := {}
	var bodies: Array = []
	for item: Dictionary in s.sender.sent:
		bodies.append(JSON.parse_string(item.body.get_string_from_utf8()))
	bodies.append_array(_batches(s))
	for batch: Variant in bodies:
		for event: Dictionary in batch.events:
			if event.name == "activity_summary":
				slices[int(event.seq)] = event
	var total := 0
	var all_slices := true
	for event: Dictionary in slices.values():
		total += int(event.active_seconds)
		all_slices = all_slices and event.outcome == "slice" and event.complete_observation == false
	_check("quitting a 12-minute flight keeps two 5-minute slices", slices.size() == 2 and total >= 590
		and all_slices, str(slices.values()))
	s.queue_free() # quitting: the open third slice is dropped, as before


func _ints(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _ints(value[key])
		return out
	if value is Array:
		return value.map(_ints)
	if typeof(value) == TYPE_FLOAT and value == floorf(value):
		return int(value)
	return value


func _remove() -> void:
	for name: String in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(name):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(name))
