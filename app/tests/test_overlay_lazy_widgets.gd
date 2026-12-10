# Optimization review row 9 (PERF-05): player instruments are built when first shown. A first reveal must show the
# same readings as an instrument that was visible all flight, keep saved position and appearance, and preserve the
# original draw order; hidden instruments cost no nodes.
# Run: godot --headless --path . --script res://tests/test_overlay_lazy_widgets.gd
extends SceneTree

const Manager := preload("res://render/overlays/overlay_manager.gd")
const Settings := preload("res://render/overlays/overlay_settings.gd")

const REVEALED := ["speed", "height", "maneuver", "glide", "flight_summary", "airspeed_dial", "attitude"]

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _snapshot(time_s: float) -> Dictionary:
	return {telemetry = {time_s = time_s, airspeed = 20.0 + 15.0 * sin(time_s), ground_speed = 18.0, height_agl = 40.0 + time_s,
		height_datum = 40.0 + time_s, load_factor = 1.0 + 0.3 * sin(time_s * 2.0), bank_deg = 10.0, pitch_deg = 3.0,
		alpha_deg = 4.0, vertical_speed = -2.0, throttle = 0.6, heading_deg = 90.0, distance_pilot = 80.0}}


func _texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if node is Label:
		out.append((node as Label).text)
	for child: Node in node.get_children():
		out.append_array(_texts(child))
	return out


func _count(node: Node) -> int:
	var total := 1
	for child: Node in node.get_children():
		total += _count(child)
	return total


func _run() -> void:
	TranslationServer.set_locale("en")
	await process_frame
	root.size = Vector2i(1920, 1080)

	var hidden_preset := {preset = "pilot", units = "metric"}
	var lean: CanvasLayer = Manager.new(hidden_preset, "en")
	root.add_child(lean)
	await process_frame
	var built := Settings.PLAYER_IDS.filter(func(id: String) -> bool: return lean.frames.has(id))
	var shown := Settings.PLAYER_IDS.filter(func(id: String) -> bool: return lean.settings.visible.has(id))
	_check("only shown player instruments are built", built == shown, "built=%s shown=%s" % [built, shown])
	print("overlay nodes with the pilot preset: ", _count(lean))

	# Reference: instruments visible all flight. Candidate: hidden all flight, revealed at the end.
	var reference: CanvasLayer = Manager.new(Settings.with_visible(Settings.validate(hidden_preset), REVEALED), "en")
	root.add_child(reference)
	await process_frame
	var candidate: CanvasLayer = Manager.new(Settings.with_visible(Settings.validate(hidden_preset), []), "en")
	root.add_child(candidate)
	await process_frame
	_check("the candidate starts with no player instrument", Settings.PLAYER_IDS.all(
		func(id: String) -> bool: return not candidate.frames.has(id)))
	for frame in 90:
		var snap := _snapshot(1.0 + float(frame) * 0.1)
		reference.refresh_numbers(snap)
		candidate.refresh_numbers(snap)
	var shared: Dictionary = Settings.with_visible(candidate.settings, REVEALED)
	candidate.apply(shared)
	var last := _snapshot(1.0 + 90.0 * 0.1)
	reference.refresh_numbers(last)
	candidate.refresh_numbers(last)
	await process_frame
	var mismatched: Array = []
	for id: String in REVEALED:
		if not candidate.frames.has(id) or _texts(candidate.frames[id]) != _texts(reference.frames[id]):
			mismatched.append(id)
	_check("a first reveal shows the readings of an instrument visible all flight", mismatched.is_empty(),
		"mismatched=%s" % str(mismatched))
	var expected_peak := 20.0 + 15.0
	_check("the shared peak survived while the instruments were hidden", is_finite(candidate.peak_airspeed)
		and absf(candidate.peak_airspeed - reference.peak_airspeed) < 1e-9 and candidate.peak_airspeed <= expected_peak + 1e-9)

	# Appearance, lock and saved position reach an instrument built later.
	var styled: CanvasLayer = Manager.new(Settings.with_visible(Settings.validate(hidden_preset), []), "en")
	root.add_child(styled)
	await process_frame
	var options: Dictionary = styled.settings.duplicate(true)
	options.widget_opacity = 0.6
	options.widget_size = "large"
	options.layout_locked = true
	options.positions = {"height": [0.3, 0.4]}
	styled.apply(options)
	var styled_reference: CanvasLayer = Manager.new(Settings.with_visible(options, ["height"]), "en")
	root.add_child(styled_reference)
	styled.set_overlay_visible("height", true)
	await process_frame
	await process_frame
	var late: Control = styled.frames.height
	var early: Control = styled_reference.frames.height
	_check("a late instrument uses the saved position", late.normalized_position().distance_to(Vector2(0.3, 0.4)) < 0.001,
		str(late.normalized_position()))
	_check("a late instrument matches the appearance and size of one built at start",
		late.size == early.size and late.get("layout_locked") == early.get("layout_locked") and bool(late.get("layout_locked")) and late.modulate == early.modulate,
		"%s vs %s" % [late.size, early.size])

	# Hiding keeps the instrument; showing it again reuses it.
	styled.set_overlay_visible("height", false)
	_check("hiding keeps the built instrument", styled.frames.has("height") and not late.visible)
	styled.set_overlay_visible("height", true)
	_check("showing again reuses the same instrument", styled.frames.height == late and late.visible)

	# Draw and focus order follow PLAYER_POSITIONS whatever the reveal order.
	var ordered: CanvasLayer = Manager.new(Settings.with_visible(Settings.validate(hidden_preset), []), "en")
	root.add_child(ordered)
	for id: String in ["glide", "speed", "session_stats", "attitude"]:
		ordered.set_overlay_visible(id, true)
	var indices: Array = ["speed", "attitude", "glide", "session_stats"].map(
		func(id: String) -> int: return (ordered.frames[id] as Control).get_index())
	var sorted_indices := indices.duplicate()
	sorted_indices.sort()
	_check("instruments keep the original draw order", indices == sorted_indices, str(indices))

	# A flight reset with unbuilt instruments is safe.
	ordered.reset_flight()
	_check("a flight reset tolerates unbuilt instruments", ordered.frames.has("speed") and not ordered.frames.has("height"))

	for manager: CanvasLayer in [lean, reference, candidate, styled, styled_reference, ordered]:
		manager.queue_free()
	await process_frame
	print("Overlay lazy widgets: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
