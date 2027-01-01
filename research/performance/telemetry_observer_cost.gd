## TELEM-12-R2 component probe. Synthetic context and clock, real observer and queue.
## Uses an in-memory sender. The rendered diagnostic also records draw cadence.
extends SceneTree

const Current := preload("res://telemetry/telemetry_service.gd")
const WindowSample := preload("res://telemetry/telemetry_frame_window.gd")
const AIRCRAFT := "jensen-das-ugly-stik-60"
const HZ := 60

class TimedService extends Current:
	var observer_us := 0

	func _process(delta: float) -> void:
		var start := Time.get_ticks_usec()
		super._process(delta)
		observer_us = Time.get_ticks_usec() - start


class Sink extends Node:
	signal finished(serial: int, status: int, retry: float)
	var bodies: Array[PackedByteArray] = []
	var ticket := -1

	func busy() -> bool:
		return ticket >= 0

	func send(_endpoint: String, body: PackedByteArray, serial: int) -> bool:
		bodies.append(body)
		ticket = serial
		return true

	func cancel() -> void:
		ticket = -1

	func acknowledge() -> void:
		var serial := ticket
		ticket = -1
		finished.emit(serial, 202, 0.0)

var real_display := false
var frame := 0
var now := 0
var context := {}
var expected := {}
var failed := false
var app: Node
var ui: RefCounted


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var smoke := "--smoke" in OS.get_cmdline_user_args()
	if not OS.is_debug_build() or OS.get_environment("OPENRC_TELEMETRY_DISABLE") != "1":
		quit(2)
		return
	if "--rendered" in OS.get_cmdline_user_args():
		real_display = OS.get_name() == "macOS" or "--visible" in OS.get_cmdline_user_args()
		if not await _start_flight(true):
			quit(2)
			return
		await _rendered_pairs()
		await ui.close_app(app)
		if not failed:
			print("RENDERED PASS")
		quit(1 if failed else 0)
		return
	if "--app-context" in OS.get_cmdline_user_args():
		if not await _start_flight():
			quit(2)
			return
	var variants := {"current": Current}
	if "--baseline" in OS.get_cmdline_user_args():
		variants["baseline"] = load("res://baseline/telemetry_service.gd")
	print("Engine ", Engine.get_version_info().string, " CPU ", OS.get_processor_name())
	for cycle: int in range(-1, 1 if smoke else 6):
		var labels := variants.keys()
		if cycle % 2 == 0:
			labels.reverse()
		var modes := ["off", "normal", "early"]
		if cycle % 2 != 0:
			modes.reverse()
		for mode: String in modes:
			for label: String in labels:
				if mode == "off" and label != "current":
					continue
				var result := _flight(variants[label], mode, 2 if smoke else 301)
				if mode == "normal":
					result.merge(_seals(variants[label], 2 if smoke else 64))
				result.merge({"cycle": cycle, "mode": mode, "version": label})
				print("OBSERVER ", JSON.stringify(result))
				await process_frame
	if app != null:
		await ui.close_app(app)
	if not failed:
		print("OBSERVER PASS")
	quit(1 if failed else 0)


## Keep the session fixed across pairs. Only the telemetry clocks advance.
func _start_flight(rendered := false) -> bool:
	if (DisplayServer.get_name() == "headless") == rendered:
		return false
	if real_display:
		root.grab_focus()
	else:
		root.size = Vector2i(1920, 1080)
	TranslationServer.set_locale("en")
	ui = load("res://tests/ui_driver.gd").new(self)
	# Match the screened Apple Silicon runway without changing player settings.
	var stock := "--mac-stock" in OS.get_cmdline_user_args()
	if stock:
		if OS.get_name() != "macOS" or OS.get_environment("OPENRC_RC_TRACK") != "off":
			printerr("--mac-stock requires macOS and OPENRC_RC_TRACK=off")
			return false
		load("res://scenery/club_pits.gd").stock_inventory = true
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = "user://cost-settings.cfg"
	app.update_state_path = "user://cost-update.cfg"
	app.telemetry_route_override = false
	if not real_display:
		app.window_focus_probe = func() -> bool: return true
	if not rendered:
		app.window_minimized_probe = func() -> bool: return false
	root.add_child(app)
	await ui.settle()
	if real_display and not await ui.wait_until(func() -> bool: return root.has_focus() and root.can_draw(), 10000):
		return false
	if app.telemetry != null or app.home == null:
		return false
	app.flight_loading_enabled = true
	app.set_aircraft(AIRCRAFT)
	app.set_start_choice("runway")
	if stock:
		app.preferences.weather_config = app.WeatherSettings.preset("calm")
	app.home.fly_button.grab_focus()
	await ui.tap(KEY_ENTER)
	if not await ui.wait_until(func() -> bool: return app.flight != null and not app._loading_active \
			and app.flight.session != null, 150000 if rendered else 30000):
		return false
	for _i: int in 20:
		await process_frame
	if not rendered:
		app.process_mode = Node.PROCESS_MODE_DISABLED
	return true


## Diagnostic only. Keep the simulator running with neutral controls and force one
## partial window per enabled leg so even short pairs exercise the seal path.
func _rendered_pairs() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if real_display:
		if not root.has_focus() or not root.can_draw():
			failed = true
			return
		root.focus_exited.connect(_focus_lost)
		var output: Vector2i = app.Reconstruction.viewport_output_size(root)
		print("VISIBLE driver=", RenderingServer.get_current_rendering_driver_name(), " output=", output,
			" nominal_3d=", app.Reconstruction.nominal_input_size(output, root.scaling_3d_scale))
	print("Render ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method(),
		" display=", DisplayServer.get_name(), " window=", DisplayServer.window_get_size(),
		" viewport=", root.get_visible_rect().size, " scale=", root.scaling_3d_scale,
		" vsync=", DisplayServer.window_get_vsync_mode())
	for cycle: int in range(-1, 6):
		for enabled: bool in [cycle % 2 != 0, cycle % 2 == 0]:
			var s := _make(TimedService)
			var session: Object = app.flight.session
			var backend: String = app.NativeFallback.classify(session.stage_backend_status())
			if enabled:
				app.telemetry = s
				s.context_provider = app._telemetry_context
				s.backend_provider = app._telemetry_backend
				s.clock_usec = Time.get_ticks_usec
				s.frames_drawn = Engine.get_frames_drawn
				if s.enable() != OK:
					failed = true
			for _i: int in 5:
				await process_frame
			var sim_start: float = session.sim.time()
			var draws := Engine.get_frames_drawn()
			var start := Time.get_ticks_usec()
			var last := start
			var times := PackedInt64Array()
			var sealed := false
			var seal_us := 0
			var seal_frame_us := 0
			var observer_times := PackedInt64Array()
			var slowest_frame_us := 0
			var slowest_observer_us := 0
			while last - start < 6000000:
				var sealing := enabled and not sealed and last - start >= 3000000
				if sealing:
					var seal_start := Time.get_ticks_usec()
					s._close_window(last, false)
					s._seal(last)
					seal_us = Time.get_ticks_usec() - seal_start
					sealed = true
				await process_frame
				var current := Time.get_ticks_usec()
				if real_display and (failed or not root.has_focus() or not root.can_draw()):
					app.telemetry = null
					s.free()
					failed = true
					return
				var duration := current - last
				times.append(duration)
				if sealing:
					seal_frame_us = duration
				observer_times.append(s.observer_us)
				if duration > slowest_frame_us:
					slowest_frame_us = duration
					slowest_observer_us = s.observer_us
				last = current
				if s.sender.busy():
					s.sender.acknowledge()
			var rendered := Engine.get_frames_drawn() - draws
			var simulated: float = session.sim.time() - sim_start
			var windows := 0
			for body: PackedByteArray in s.sender.bodies:
				var batch: Dictionary = JSON.parse_string(body.get_string_from_utf8())
				for event: Dictionary in batch.events:
					if event.name == "performance_window":
						windows += 1
			if backend != "native" or rendered < 2 or simulated <= 0 or session != app.flight.session \
					or s.local_drops or s.queue.dropped or (enabled and (windows == 0 or s._activity.physics_backend != backend)) \
					or (not enabled and (s.is_processing() or not s.sender.bodies.is_empty())):
				failed = true
			print("RENDERED ", JSON.stringify({"cycle": cycle, "enabled": enabled, "backend": backend,
				"windows": windows, "draws": rendered, "sim_s": simulated, "elapsed_us": last - start,
				"seal_us": seal_us, "seal_frame_us": seal_frame_us, "observer_us": _stats(observer_times),
				"slowest_observer_us": slowest_observer_us, "frame_us": _stats(times), "scale": root.scaling_3d_scale, "cap": Engine.max_fps}))
			app.telemetry = null
			s.free()
	if real_display:
		root.focus_exited.disconnect(_focus_lost)
	# Isolate display queries after timing. Keep these reads out of the paired legs.
	var queries := {
		"mode": func(): return root.mode,
		"screen": func(): return root.current_screen,
		"screens": func(): return DisplayServer.get_screen_count(),
		"vsync": func(): return DisplayServer.window_get_vsync_mode(root.get_window_id()),
		"focus": func(): return DisplayServer.window_is_focused(root.get_window_id()),
	}
	for key: String in queries:
		var times := PackedInt64Array()
		for _i: int in 64:
			var start := Time.get_ticks_usec()
			queries[key].call()
			times.append(Time.get_ticks_usec() - start)
		print("DISPLAY ", key, " ", _stats(times))


func _focus_lost() -> void:
	printerr("Visible telemetry run lost focus")
	failed = true


func _make(script: Script) -> Node:
	frame = 0
	now = 0
	context = {"mode": "home", "activity": false, "eligible": true, "window_size": Vector2i(1920, 1080),
		"max_fps": 60, "vsync": 1, "graphics_profile": "custom", "input_class": "rc"}
	var s: Node = script.new()
	s.release = Current.Release.qualification("http://127.0.0.1:9/v1/batches", "v0.9.0")
	s.sender = Sink.new()
	s.interactive = true
	s.locale = "en"
	s.consent_path = "user://observer-cost-%s.cfg" % OS.get_process_id()
	s.persist_choice = func(_a: String, _b: String, _c: String) -> int: return OK
	s.clock_usec = func() -> int: return now
	s.frames_drawn = func() -> int: return frame
	s.utc_day = func() -> int: return 20000
	s.context_provider = func() -> Dictionary: return context
	s.queue.random = func() -> float: return 0.0
	root.add_child(s)
	return s


func _stats(times: PackedInt64Array) -> Array:
	times.sort()
	return [times[times.size() / 2], times[ceili(0.95 * times.size()) - 1], times[-1]]


func _flight(script: Script, mode: String, seconds: int) -> Dictionary:
	var s := _make(script)
	var on := mode != "off"
	if on:
		if app != null:
			app.telemetry = s
			if "backend_provider" in s:
				s.context_provider = app._telemetry_context
				s.backend_provider = app._telemetry_backend
			else:
				s.context_provider = Callable(app, "_baseline_telemetry_context")
		if s.enable() != OK:
			failed = true
		s._process(0.0)
	context.merge({"mode": "flight", "activity": true, "activity_id": 1, "vehicle": AIRCRAFT,
		"runway_start": true, "fixed_wing_accepted": true, "simulated_seconds": 0.0}, true)
	if on:
		s._process(0.0)
		if app != null:
			var observation: Dictionary = s.context_provider.call()
			if not observation.eligible or observation.vehicle != AIRCRAFT or not observation.fixed_wing_accepted:
				failed = true
			print("Provider backend=", s._activity.physics_backend, " window=", observation.window_size,
				" viewport=", observation.viewport_size, " eligible=", observation.eligible)
		if mode == "early":
			s._activity.slice_us = 30000000
	var times := PackedInt64Array()
	var total := 0
	var send_frames := []
	for i: int in range(1, seconds * HZ + 1):
		frame = i
		now = i * 1000000 / HZ
		context.simulated_seconds = float(i) / HZ
		var t := Time.get_ticks_usec()
		if on:
			s._process(0.0)
		var elapsed := Time.get_ticks_usec() - t
		total += elapsed
		times.append(elapsed)
		if mode == "early" and i == 30 * HZ:
			s._activity.slice_us = 270000000
		if s.sender.busy():
			send_frames.append(elapsed)
			s.sender.acknowledge()
	var bytes := 0
	var seconds_reported := 0
	var messages := []
	for body: PackedByteArray in s.sender.bodies:
		bytes += body.size()
		var batch: Dictionary = JSON.parse_string(body.get_string_from_utf8())
		batch.erase("session_id")
		batch.erase("batch_id")
		messages.append(batch)
		for event: Dictionary in batch.events:
			if event.name == "activity_summary":
				seconds_reported += int(event.active_seconds)
	if not expected.has(mode):
		expected[mode] = messages
	if messages != expected[mode] or s.local_drops or s.queue.dropped or (not on and (bytes or s.is_processing())) \
			or (on and seconds >= 301 and (messages.size() != 5 or seconds_reported != 300)):
		failed = true
		printerr("Wire mismatch, incorrect coverage or dropped events in ", mode)
	if app != null:
		app.telemetry = null
	s.free()
	return {"frames": times.size(), "us": _stats(times), "total_us": total, "bytes": bytes,
		"send_us": send_frames, "requests": messages.size(), "ack_seconds": seconds_reported}


func _seals(script: Script, repeats: int) -> Dictionary:
	var s := _make(script)
	s.enable()
	var window := WindowSample.new()
	for _i: int in 1800:
		window.record(16667, 1)
	var result := {}
	var ctx: Dictionary = s._context(context)
	for n: int in [2, 16]:
		var times := PackedInt64Array()
		for _j: int in repeats:
			s._clear_pending()
			s._pending_context = ctx
			s._pending_session = s._session_id
			for k: int in n:
				s._pending.append(window.event(k + 1, "flight", AIRCRAFT, "steady", true))
				s._pending_origins.append(0)
			var t := Time.get_ticks_usec()
			s._seal(now)
			times.append(Time.get_ticks_usec() - t)
			if s.queue.items.size() != 1 or s.local_drops:
				failed = true
			else:
				result["bytes_%d" % n] = s.queue.items[0].body.size()
			s.queue.purge()
		result["seal_%d" % n] = _stats(times)
	s.free()
	return result
