# Optimization review row 10 (D03/D04): one vehicle selection applies Home's responsive layout once, and the result is
# the layout's fixed point (the extra passes Home used to run change nothing). The memoized wind preset row and the
# default-paint shortcut return exactly what the full computations return.
# Run: godot --headless --path . --script res://tests/test_home_selection_refresh.gd
extends SceneTree

const Roster := preload("res://app_state/vehicle_roster.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Weather := preload("res://physics/wind_config.gd")
const WindPresets := preload("res://ui/wind_presets.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")

const PROPS := ["visible", "text", "tooltip_text", "offset_left", "offset_right", "offset_top", "offset_bottom",
	"anchor_left", "anchor_right", "custom_minimum_size", "autowrap_mode", "focus_mode", "focus_neighbor_top",
	"focus_neighbor_bottom", "focus_neighbor_left", "focus_neighbor_right", "disabled", "button_pressed", "columns",
	"text_overrun_behavior", "alignment"]


class CountingHome extends "res://ui/home.gd":
	var layouts := 0
	var row_updates := 0

	func _update_livery_row() -> void:
		row_updates += 1
		super._update_livery_row()

	func _apply_responsive_layout() -> void:
		layouts += 1
		super._apply_responsive_layout()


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


## Mirrors AppRoot.set_aircraft()/set_vehicle(): the optimistic request, the selection, weather and the stock notice.
func _select(home: Control, id: String) -> void:
	home._request_vehicle(id)
	if Roster.is_activity(id):
		home.set_activity(id)
	else:
		home.set_aircraft(id)
		home.set_weather_config(Weather.defaults())
	home.set_stock_selection_notice("")


func _snapshot(node: Node, out: Dictionary, prefix := "") -> void:
	var key := "%s/%d:%s:%s" % [prefix, node.get_index(), node.get_class(), node.name]
	var record := {parent = str(node.get_parent().name) if node.get_parent() != null else ""}
	for property: String in PROPS:
		if property in node:
			record[property] = node.get(property)
	if node is Control:
		var control := node as Control
		record.font = control.get_theme_font_size("font_size") if control.has_theme_font_size_override("font_size") else -1
	out[key] = record
	for child in node.get_children():
		_snapshot(child, out, key)


func _run() -> void:
	TranslationServer.set_locale("en")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	root.add_child(viewport)
	var home := CountingHome.new()
	viewport.add_child(home)
	for i in 4:
		await process_frame
	var ids: Array = Array(Roster.ids())

	# One selection, one layout; the counter drains so later requests still apply.
	var counts: Array = []
	for id: String in ids:
		home.layouts = 0
		_select(home, id)
		await process_frame
		counts.append(home.layouts)
	_check("each selection applies the responsive layout once", counts.all(func(n: int) -> bool: return n == 1), str(counts))
	_check("no layout request stays pending", home._layout_requests == 0, str(home._layout_requests))
	home.layouts = 0
	home._apply_responsive_layout() # a direct resize/ready pass is not coalesced away
	_check("a direct layout pass still runs", home.layouts == 1)
	_select(home, "jensen-das-ugly-stik-60")
	await process_frame
	home.row_updates = 0
	home.set_livery("silver_ace")
	var caption := home.livery_button.text
	_check("try-on updates the selected paint without rebuilding navigation",
		home.livery_id == "silver_ace" and home.row_updates == 0 and caption.contains("SILVER ACE"))
	home._update_livery_row()
	_check("the paint caption matches a full refresh", home.livery_button.text == caption)
	home.set_livery("")

	# The single pass is the fixed point: a second and third pass (Home's former duplicates) change nothing.
	var unstable: Array = []
	for scale: float in [1.0, 1.5]:
		UiTheme.text_scale = scale
		home.theme = UiTheme.build()
		for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(2560, 1440)]:
			viewport.size = size
			await process_frame
			for page in 3:
				home._select_page(page)
				await process_frame
				for id: String in ["jensen-das-ugly-stik-60", "xcell-60-research", "monster-car-2"]:
					_select(home, id)
					if page == 1:
						home.set_note("Selection could not be saved.")
					await process_frame
					var once := {}
					_snapshot(home, once)
					home._apply_responsive_layout()
					home._apply_responsive_layout()
					var thrice := {}
					_snapshot(home, thrice)
					if once != thrice:
						unstable.append("scale=%s size=%s page=%d id=%s" % [scale, size, page, id])
					home.set_note("")
					await process_frame
	UiTheme.text_scale = 1.0
	home.theme = UiTheme.build()
	_check("one layout pass is the layout's fixed point", unstable.is_empty(), str(unstable.slice(0, 3)))

	# The memoized wind row equals WindPresets.current_id(), including in-place edits and rotorcraft switches.
	var wind_mismatch: Array = []
	var configs: Array = [Weather.defaults()]
	for preset: String in WindPresets.ids():
		configs.append(WindPresets.apply(Weather.defaults(), preset))
	for aircraft: String in ["jensen-das-ugly-stik-60", "xcell-60-research"]:
		home.set_aircraft(aircraft)
		for config: Dictionary in configs:
			home.set_weather_config(config)
			var expected := WindPresets.current_id(home.weather_config, Catalog.is_rotorcraft(home.aircraft_id))
			if home._current_wind_id() != expected:
				wind_mismatch.append([aircraft, expected])
			home.weather_config.speed_mps = float(home.weather_config.speed_mps) + 0.7 # edited in place
			expected = WindPresets.current_id(home.weather_config, Catalog.is_rotorcraft(home.aircraft_id))
			if home._current_wind_id() != expected:
				wind_mismatch.append([aircraft, "in place", expected])
	_check("the memoized wind preset matches the full comparison", wind_mismatch.is_empty(), str(wind_mismatch))

	# D04: the default paint resolves without enumeration to the same identity; named paints keep validation.
	var paint_mismatch: Array = []
	var named_checked := 0
	for id: String in Catalog.ids():
		var choices: Array = AirplaneBuilder.livery_choices(id)
		if AirplaneBuilder.resolve_livery(id, "") != AirplaneBuilder.resolve_livery_choice(choices, ""):
			paint_mismatch.append(id)
		if AirplaneBuilder.resolve_livery(id, "no-such-paint") != "":
			paint_mismatch.append(id + " unknown")
		if choices.size() > 1:
			named_checked += 1
			var named := str(choices[1].id)
			if AirplaneBuilder.resolve_livery(id, named) != named:
				paint_mismatch.append(id + " " + named)
	_check("the default paint shortcut returns the enumerated identity", paint_mismatch.is_empty() and named_checked > 0,
		"%s named=%d" % [str(paint_mismatch), named_checked])

	viewport.queue_free()
	await process_frame
	print("Home selection refresh: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
