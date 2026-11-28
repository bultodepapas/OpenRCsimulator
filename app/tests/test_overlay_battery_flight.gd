# BAT-15: O9 Battery in a real flight scene. The synthetic 4S ocv_resistance pack (--electric-demo=4s-battery) reaches
# the overlay through OverlayManager.snapshot() and session.electrical_state(); the fixture checks of the sensors and
# the panel are in test_overlay_battery.gd.
# Run: godot --headless --path . --script res://tests/test_overlay_battery_flight.gd
extends SceneTree

const FPV_PROFILE := {camera_view = "fpv", camera_osd_profile = "openrc",
	camera_osd_layouts = {version = 2, pages = {"openrc/1": {items = {
		pack_current_a = {visible = true}, pack_power_w = {visible = true}, used_mah = {visible = true},
		instant_mah_km = {visible = true}, heading_deg = {visible = true}, climb_mps = {visible = true}}}}}}

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	TranslationServer.set_locale("en")
	_run()


func _run() -> void:
	# The headless display server sets its window to 64×64 on the first frame, over any earlier size: resize after it.
	await process_frame
	await _live_flight()
	await _live_pack_flight()
	await _live_ideal_flight()
	print("overlay battery flight: %d checks, %d failed" % [_count, _failures])
	quit(1 if _failures else 0)


func _texts(node: Node) -> String:
	var parts := PackedStringArray()
	for label: Node in node.find_children("*", "Label", true, false):
		if (label as Control).is_visible_in_tree():
			parts.append(label.text)
	return "\n".join(parts)


## A real flight scene with the synthetic 4S ocv_resistance pack (--electric-demo=4s-battery): snapshot() carries the
## session's electrical_state() to O9, which shows the older kind's V, A, mAh and %.
func _live_flight() -> void:
	var flight: Node = load("res://main.tscn").instantiate()
	flight.user_args = PackedStringArray(["--electric-demo=4s-battery"])
	flight.overlays_enabled = true
	flight.overlay_settings = { preset = "full", units = "metric" }
	root.size = Vector2i(1280, 720)
	root.add_child(flight)
	for i in 12:
		await process_frame
	var overlays: CanvasLayer = flight.get("_overlays")
	_check("electric demo flight builds the overlays", overlays != null)
	if overlays == null:
		flight.queue_free()
		return
	var panel: Control = overlays.frames.battery
	var session: Node = flight.get("session")
	var state: Dictionary = session.electrical_state()
	_check("the demo pack is dynamic and of the older kind", session.battery_is_dynamic() and state.get("ok", false) and not state.has("battery_kind"))
	_check("live: O9 shown, detailed in Full", panel.visible and panel.detailed, "%s %s" % [panel.visible, panel.detailed])
	_check("live: pack voltage and used/rated mAh from the session", panel.values.pack_v.text.ends_with(" V") and panel.values.pack_v.text != "–"
		and panel.values.used.text.ends_with(" mAh"), "%s | %s" % [panel.values.pack_v.text, panel.values.used.text])
	_check("live: no cell or temperature sensors for the older kind", not panel.values.cell_avg.visible and not panel.values.temperature.visible)
	_check("live: no true SOC in the Full preset", not _texts(overlays).contains("SOC"))
	flight.queue_free()
	await process_frame


## BAT-13/15: the Lumber without --battery flies its default finite pack (owner default, 2026-10-19): O9 shows the
## pack_ecm cell rows and temperature from radio-style sensors, and still no true SOC outside Diagnostics.
func _live_pack_flight() -> void:
	var flight: Node = load("res://main.tscn").instantiate()
	flight.user_args = PackedStringArray(["--aircraft=turbo-lumber-evolution"])
	flight.camera_preferences = FPV_PROFILE.duplicate(true)
	flight.overlays_enabled = true
	flight.overlay_settings = { preset = "full", units = "metric" }
	root.add_child(flight)
	for i in 30:
		await process_frame
	var overlays: CanvasLayer = flight.get("_overlays")
	var session: Node = flight.get("session")
	_check("pack flight builds the overlays and the pack session", overlays != null and session != null and session.battery_is_pack())
	if overlays == null or session == null:
		flight.queue_free()
		return
	var panel: Control = overlays.frames.battery
	var state: Dictionary = session.electrical_state()
	_check("pack telemetry reaches the overlay", state.get("battery_kind") == "pack_ecm" and panel.visible and panel.detailed,
		"%s %s %s" % [state.get("battery_kind"), panel.visible, panel.detailed])
	var pack: Dictionary = overlays.fpv_pack_reading()
	var fpv: Dictionary = flight._fpv_readings()
	_check("the live FPV instruments use the same observed pack as the battery widget",
		flight._fpv_osd != null and flight._fpv_osd.wants_pack and fpv.has("heading_deg") and fpv.has("climb_mps")
		and pack.get("valid", false) and fpv.get("used_mah") == pack.used_mah
		and fpv.get("pack_power_w") == pack.power_w and fpv.get("pack_current_a") == pack.current_a)
	_check("re-reading a paused observation cannot integrate extra charge",
		flight._fpv_readings().get("used_mah") == fpv.get("used_mah") and is_same(overlays.fpv_pack_reading(), pack))
	_check("pack: cell rows and temperature come from the sensors", panel.values.cell_avg.visible and panel.values.cell_avg.text.ends_with(" V/cell")
		and panel.values.cell_min.visible and panel.values.temperature.visible,
		"%s | %s | %s" % [panel.values.cell_avg.text, panel.values.cell_min.text, panel.values.temperature.text])
	_check("pack: no true SOC in the Full preset", not _texts(overlays).contains("SOC"))
	var snap: Dictionary = flight._overlay_snapshot().duplicate(true)
	var at: float = pack.time_s + 1.0
	snap.battery.time_s = at
	snap.telemetry.time_s = at
	snap.telemetry.ground_speed = 2.0
	snap.battery.bus_voltage_v = 20.0
	snap.battery.pack_current_a = 3.0
	overlays.refresh_numbers(snap, true)
	snap.battery.time_s = at + 0.01
	snap.telemetry.time_s = at + 0.01
	snap.telemetry.ground_speed = 20.0
	snap.battery.bus_voltage_v = 19.0
	snap.battery.pack_current_a = 5.0
	overlays.refresh_numbers(snap, true)
	_check("a held electrical sample keeps the matching horizontal speed on acceleration",
		overlays.fpv_pack_reading().time_s == at and overlays.fpv_pack_reading().get("groundspeed_mps") == 2.0)
	fpv = flight._fpv_readings()
	_check("FPV holds pack voltage, current and power from one radio sample",
		fpv.get("pack_voltage_v") == 20.0 and fpv.get("pack_current_a") == 3.0 and fpv.get("pack_power_w") == 60.0)
	overlays.refresh_numbers(snap)
	_check("leaving the efficiency page releases its optional velocity sample", not overlays.fpv_pack_reading().has("groundspeed_mps"))
	flight.queue_free()
	await process_frame


## --battery=ideal keeps the constant-voltage Lumber: no dynamic battery, so O9 stays hidden.
func _live_ideal_flight() -> void:
	var flight: Node = load("res://main.tscn").instantiate()
	flight.user_args = PackedStringArray(["--aircraft=turbo-lumber-evolution", "--battery=ideal"])
	flight.camera_preferences = FPV_PROFILE.duplicate(true)
	flight.overlays_enabled = true
	flight.overlay_settings = { preset = "full", units = "metric" }
	root.add_child(flight)
	for i in 30:
		await process_frame
	var overlays: CanvasLayer = flight.get("_overlays")
	var session: Node = flight.get("session")
	_check("--battery=ideal flies the fixed bus", session != null and session.is_flyable() and not session.battery_is_dynamic())
	var fpv: Dictionary = flight._fpv_readings()
	_check("optional instruments on an ideal supply cannot expose pack telemetry", flight._fpv_osd != null
		and flight._fpv_osd.wants_pack and not fpv.has("pack_current_a") and not fpv.has("pack_power_w")
		and not fpv.has("used_mah") and not fpv.has("instant_mah_km"))
	_check("ideal: O9 stays hidden", overlays != null and not overlays.frames.battery.visible)
	flight.queue_free()
	await process_frame
