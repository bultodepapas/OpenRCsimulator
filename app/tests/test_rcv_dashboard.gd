## RCV-53. Render-only dashboard checks with synthetic accepted samples.
extends SceneTree

const Dashboard := preload("res://vehicles/ground/ground_dashboard.gd")
const Dynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Plot := preload("res://vehicles/ground/telemetry_plot.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _history() -> void:
	var plot := Plot.new()
	var travel := PackedFloat64Array([0.001, 0.002, -0.001, -0.002])
	for spacing in [4, 8]:
		plot.clear_history()
		for tick in range(0, 961, spacing):
			plot.observe(tick, travel)
			plot.observe(tick, travel)
		check(plot.ticks.front() == 480 and plot.ticks.back() == 960, "two seconds at tick interval %d" % spacing)
		check(plot.samples.size() == 480 / spacing + 1, "duplicate samples ignored")
	plot.observe(12, travel)
	check(plot.ticks.size() == 1 and plot.ticks[0] == 12, "rewind clears prior range")
	plot.observe(521, travel)
	check(plot.ticks.size() == 1 and plot.ticks[0] == 521, "drop stale samples after a slow frame")
	plot.configure({"travel_droop_m": 0.004, "travel_bump_m": 0.009}, false)
	check(plot.travel_fraction(0.010) > 0.0 and plot.travel_fraction(0.010) < plot.travel_fraction(0.009)
		and plot.travel_fraction(-0.005) < 1.0 and plot.travel_fraction(-0.005) > plot.travel_fraction(-0.004),
		"elastic deflection remains visible beyond both nominal stops")
	plot.free()


func _layout(size: Vector2i, kind: String, spanish: bool) -> void:
	var view := SubViewport.new()
	view.size = size
	view.disable_3d = true
	root.add_child(view)
	var hud := Dashboard.new()
	hud.tracked = kind == "tracked"
	hud.crawler = kind == "crawler"
	hud.nitro = kind == "nitro"
	hud.airfield = true
	hud.track_available = true
	view.add_child(hud)
	hud.configure_model({"tire_radius_m": 0.025, "drive_torque_fade_rad_s": 120.0, "track_scrub_speed_m_per_s": 0.38,
		"travel_bump_m": 0.009 if hud.tracked else 0.05, "travel_droop_m": 0.004 if hud.tracked else 0.07})
	hud.set_controllers([{"id": 1, "name": "Gamepad", "kind": "gamepad", "connected": true, "known": true}], 1, false)
	hud.set_menu(false)
	hud.begin_drive()
	var state := PackedFloat64Array()
	state.resize(31)
	state[Dynamics.WHEEL_SPIN] = 40.0
	state[Dynamics.WHEEL_SPIN + 1] = -40.0
	var snapshot := {"surface_id": "bridge_deck", "damage": {"stage": "damaged", "drive_scale": 0.7},
		"suspension_travel_m": PackedFloat64Array([-0.001, -0.0008, 0.002, 0.002]),
		"nitro": {"fuel_kg": 0.20, "fuel_fraction": 0.9, "engine_running": true, "engine_rpm": 21000.0}}
	hud.update_snapshot(snapshot, false, 0.5, true, true, state, {})
	for i in 4: await process_frame
	var label := "%s %s %s" % [kind, size, TranslationServer.get_locale()]
	check(hud.telemetry.text.contains("Puente" if spanish else "Bridge deck") and hud.telemetry.text.contains("REC"),
		label + " bridge and recording state")
	check(hud._surface_title("helicopter-pad-surface") == ("Helipuerto" if spanish else "Helipad"),
		label + " helipad localized")
	check(hud.toast.text.is_empty() and not hud.toast.visible, label + " no stale readiness")
	check(hud.plot.get_global_rect().end.y <= hud.telemetry.get_global_rect().position.y, label + " speed unobstructed")
	check(hud.gauges.get_global_rect().end.y <= hud.plot.get_global_rect().position.y, label + " contact loads unobstructed")
	check(hud.control_hint.get_global_rect().end.y <= size.y and hud.plot.get_global_rect().position.y >= 0,
		label + " fits viewport")
	check(hud.condition_status.visible and hud.condition_status.get_global_rect().end.y <= hud.control_hint.get_global_rect().position.y,
		label + " damage and controls clear")
	check((hud.modes.get_item_index(3) >= 0) == hud.tracked, label + " training mode availability")
	check((hud.independent_tracks != null) == hud.tracked, label + " independent drive only on tracks")
	if hud.tracked:
		check(hud.gauges.text.begins_with("BOGIE") and hud.plot.bump_m == 0.009 and hud.plot.droop_m == 0.004,
			label + " bogie range follows model")
		check(hud.plot.get_global_rect().end.y <= hud.track_meter.get_global_rect().position.y
			and hud.track_meter.get_global_rect().end.y <= hud.telemetry.get_global_rect().position.y,
			label + " track meter clear of plot and speed")
		check(hud.track_meter.visible and hud.track_meter.speeds == Vector2(1, -1) and hud.track_meter.brake == 0.0,
			label + " opposing belts at zero chassis speed")
		check(hud._lesson.visible and hud.heading_marker.button_pressed, label + " initial hints and direction")
		hud.update_snapshot(snapshot, false, 7.0, false, true, state, {})
		check(not hud._lesson.visible, label + " tip expires in simulation time")
		hud.update_snapshot(snapshot, false, 7.5, false, true, state, {"brake": 0.5})
		check(hud.track_meter.brake == 0.5 and hud._lesson.visible, label + " brake request and lesson")
		hud.track_tips.button_pressed = false
		state[Dynamics.WHEEL_SPIN] = -40.0
		hud.update_snapshot(snapshot, false, 8.0, false, false, state, {"reverse": true, "throttle": 0.5})
		check(hud.track_meter.speeds == Vector2(-1, -1) and not hud._lesson.visible, label + " reverse with tips off")
		check(not hud.plot.visible and hud.plot.ticks.is_empty(), label + " hidden plot releases history")
		check(hud.track_meter.contact_notes == ["", ""], label + " unknown support is not reported as lost")
		snapshot.wheel_in_contact = PackedByteArray([0, 1, 0, 1])
		snapshot.wheel_load_n = PackedFloat64Array([0, 12, 0, 18])
		snapshot.wheel_slip_speed_m_per_s = PackedFloat64Array([1.5, 0.0, 0.0, 0.42])
		hud.update_snapshot(snapshot, false, 8.1, false, true, state, {})
		check(hud.track_meter.contact_notes == (["SIN APOYO", "PATINA"] if spanish else ["NO LOAD", "SLIP"]),
			label + " slipping on one belt and airborne on the other")
		snapshot.wheel_in_contact = PackedByteArray([0, 1, 1, 1])
		snapshot.wheel_load_n = PackedFloat64Array([0, 12, 18, 0])
		hud.update_snapshot(snapshot, false, 8.2, false, true, state, {})
		check(hud.track_meter.contact_notes == (["SOLO ATRÁS", "SOLO DELANTE"] if spanish else ["REAR ONLY", "FRONT ONLY"]),
			label + " ignore scrub from unloaded stations and show the supported end")
		snapshot.wheel_in_contact.fill(1)
		snapshot.wheel_load_n.fill(8.0)
		snapshot.wheel_slip_speed_m_per_s.fill(0.05)
		hud.update_snapshot(snapshot, false, 8.3, false, true, state, {})
		check(hud.track_meter.contact_notes == ["", ""], label + " full contact clears warnings")
		var refreshes := 0
		for i in 300:
			if hud.track_meter.observe(state, {}, snapshot):
				refreshes += 1
		check(refreshes == 0, label + " 300 identical samples skip redraw")
		hud.track_meter.pivot_angle = PI
		check(hud.track_meter.observe(state, {}, snapshot), label + " angle alone redraws the meter")
		hud.track_meter.reset_pivot()
		check(hud.track_meter.observe(state, {}, snapshot), label + " expired angle clears the meter")
		check(not hud.track_meter.observe(state, {}, snapshot), label + " stationary meter stays idle")
		hud.independent_tracks.button_pressed = true
		hud.reset_track_help()
		hud.set_controllers([{"id": 1, "name": "DualSense", "kind": "gamepad", "connected": true, "known": true}], 1, false)
		hud.update_snapshot(snapshot, false, 8.4, true, true, state, {"track_left": 0.5, "track_right": -1.0})
		for i in 3: await process_frame
		check(hud.track_meter.requests == Vector2(0.5, -1.0) and hud.control_hint.text.contains("R2")
			and hud.control_hint.text.contains("L2") and hud.control_hint.text.contains("stick"),
			label + " separate demands and device-specific help")
		check(hud.status.text.contains("ORUGAS" if spanish else "INDEPENDENT") and
			hud.track_meter.get_global_rect().end.x <= size.x and hud.control_hint.get_global_rect().end.y <= size.y
			and hud.gauges.get_global_rect().end.y <= hud.plot.get_global_rect().position.y,
			label + " independent layout fits with contacts and recording")
		hud.set_menu(true)
		hud.update_input_status(true, false, true)
		hud.set_spawn_proposal("track_rollers", "track_rollers")
		for i in 5: await process_frame
		hud.update_input_status(false, false, true)
		for i in 4: await process_frame
		var bounds := hud.menu_scroll.get_global_rect()
		check(bounds.encloses(hud.restart_at_button.get_global_rect()) and bounds.encloses(hud.keep_run_button.get_global_rect()),
			label + " same-location lesson restart and cancellation are visible without scrolling")
	view.free()


func _run() -> void:
	_history()
	var previous := TranslationServer.get_locale()
	for locale in ["en", "es"]:
		TranslationServer.set_locale(locale)
		for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
			for kind in ["tracked", "crawler", "nitro"]:
				await _layout(size, kind, locale == "es")
	TranslationServer.set_locale(previous)
	print("RCV dashboard: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
