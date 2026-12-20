# UI-05 / UI-39. Rendered Home selection through the production buttons, gallery and preview owner.
extends RefCounted

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const Prefs := preload("res://app_state/preferences.gd")
const MAX_ROWS := 512
const TIMEOUT_USEC := 60_000_000
var tree: SceneTree
var app: Node
var scene: Node3D
var output := ""
var cases := ""
var interval := "settled"
var prefetch := "scene_trim"
var delay_ms := 350
var capture := false
var staged := false
var close_variants := false
var galleries: Array[Dictionary] = []
var session_paint_seed := -1
var dwell_msec := 0
var first_home_usec := 0
var rows: Array[Dictionary] = []
var samples: Array[Dictionary] = []
var active := {}
var events: Array[Dictionary] = []
var last_draw_usec := 0
var before_draw_root := 0
var before_draw_feedback := false
var error := ""
var settings_dir := ""


func run(host: SceneTree, args: PackedStringArray) -> String:
	tree = host
	var seen := {}
	for option in args:
		var name := option.get_slice("=", 0)
		if seen.has(name):
			return "Duplicate switch probe option: " + name
		seen[name] = true
		var value := option.trim_prefix(name + "=")
		match name:
			"--switch-cases": cases = value
			"--output": output = value
			"--switch-interval-ms": interval = value
			"--switch-session-paint-seed":
				if not value.is_valid_int() or int(value) < 0: return "Invalid session paint seed"
				session_paint_seed = int(value)
			"--switch-close-variants":
				if name != option: return "Use --switch-close-variants without a value"
				close_variants = true
			"--switch-staged":
				if name != option: return "Use --switch-staged without a value"
				staged = true
			"--switch-dwell-ms":
				if not value.is_valid_int() or int(value) < 0 or int(value) > 10000: return "Invalid switch dwell"
				dwell_msec = int(value)
			"--switch-capture":
				if name != option: return "Use --switch-capture without a value"
				capture = true
			"--prefetch": prefetch = value
			"--prefetch-delay-ms":
				if not value.is_valid_int(): return "Invalid prefetch delay"
				delay_ms = int(value)
			_: return "Unknown switch probe option: " + option
	if interval not in ["settled", "50", "100"] or prefetch not in ["scene_trim", "scene", "trim", "off"] or delay_ms < 0 or delay_ms > 10000:
		return "Invalid switch interval, prefetch mode or delay"
	if not cases.is_absolute_path() or not output.is_absolute_path() or cases.begins_with("res://") or output.contains("://"):
		return "Supply absolute filesystem paths for --switch-cases and --output"
	output = output.simplify_path()
	error = read_cases(cases)
	if not error.is_empty(): return error
	var user_dir := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/")
	var expected := (output + ".profile/").replace("\\", "/")
	if OS.get_name() == "Windows":
		user_dir = user_dir.to_lower()
		expected = expected.to_lower()
	var private_profile := user_dir.begins_with(expected)
	if OS.get_name() == "macOS":
		# On the disposable Mac project set this name in override.cfg before launch.
		var profile_name := "openrc-switch-" + output.sha256_text()
		private_profile = ProjectSettings.get_setting("application/config/name") == profile_name and user_dir.trim_suffix("/").get_file() == profile_name
	if not private_profile:
		if DisplayServer.get_name() == "headless": return "Home switch measurements require a rendered viewport"
		return "Refusing switch run outside its private profile"
	if FileAccess.file_exists(output) or DirAccess.dir_exists_absolute(output):
		return "Refusing to overwrite existing switch report"
	if DirAccess.dir_exists_absolute(user_dir.path_join("skins")):
		return "Stock switch cases require a fresh private skin inventory"
	error = _validate_stock()
	if not error.is_empty(): return error
	if DisplayServer.get_name() == "headless": return "Home switch measurements require a rendered viewport"
	# Atomically claim a new settings directory. Never recover or delete a pre-existing backup.
	settings_dir = user_dir.path_join("switch-session")
	if DirAccess.make_dir_absolute(settings_dir) != OK:
		return "Use a fresh private switch profile"
	if capture and DirAccess.make_dir_absolute(output + ".frames") != OK:
		DirAccess.remove_absolute(settings_dir)
		return "Cannot claim a fresh switch image directory"
	var cfg := settings_dir.path_join("settings.cfg")
	var prefs: Dictionary = Prefs.DEFAULTS.duplicate(true)
	prefs.language = "en"
	prefs.check_updates = false
	prefs.first_flight_hint_seen = true
	prefs.random_sky_on_start = false
	prefs.time_of_day = "day"
	prefs.lighting_config.mode = "legacy"
	var initial: Dictionary = rows[0]
	if Roster.is_activity(initial.vehicle):
		prefs.home_vehicle = initial.vehicle
	else:
		prefs.aircraft = initial.vehicle
	for row in rows:
		if session_paint_seed < 0 and not prefs.paint_favorites.has(row.vehicle) and Roster.family(row.vehicle) != Roster.MULTIROTOR:
			prefs.paint_favorites[row.vehicle] = row.skin
	if Prefs.save_to(cfg, prefs) != OK:
		error = "Could not initialize private switch settings"
	else:
		host.set("_settings_path", cfg)
		var packed := load("res://app_root.tscn") as PackedScene
		app = packed.instantiate()
		host.set("_app", app)
		app.user_args = PackedStringArray()
		app.preferences_path = cfg
		if session_paint_seed >= 0:
			app.child_entered_tree.connect(_seed_session_paints)
		app.home_flight_prefetch_mode = prefetch
		app.home_flight_prefetch_delay_msec = delay_ms
		var cover: CanvasLayer
		if staged:
			cover = CanvasLayer.new()
			cover.layer = 100
			var curtain := ColorRect.new()
			curtain.color = Color.BLACK
			cover.add_child(curtain)
			tree.root.add_child(cover)
			curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			app.startup_progress = func(_stage: String) -> void: pass
		var start := Time.get_ticks_usec()
		tree.root.add_child(app)
		if staged:
			# Branded startup disables AppRoot input until the loading surface leaves.
			app.process_mode = Node.PROCESS_MODE_DISABLED
			while app.home_build_pending and Time.get_ticks_usec() - start < TIMEOUT_USEC:
				await tree.process_frame
			app.process_mode = Node.PROCESS_MODE_INHERIT
			cover.free()
			await RenderingServer.frame_post_draw
		first_home_usec = Time.get_ticks_usec() - start
		scene = app.home_scene
		if scene == null or app.home == null:
			error = "Home did not open"
		else:
			await _measure()
	_summarize_operations()
	var report := {format = "openrc-home-switch v1", complete = error.is_empty(), error = error,
		close_variants = close_variants, galleries = galleries,
		staged = staged, dwell_msec = dwell_msec, first_home_usec = first_home_usec,
		session_paint_seed = session_paint_seed, interval = interval, diagnostic_capture = capture, cases_sha256 = FileAccess.get_sha256(cases),
		engine = Engine.get_version_info(), adapter = RenderingServer.get_video_adapter_name(),
		renderer = RenderingServer.get_current_rendering_method(), display_server = DisplayServer.get_name(),
		window_pixels = [tree.root.size.x, tree.root.size.y], viewport_id = tree.root.get_instance_id(),
		max_fps = Engine.max_fps, prefetch_mode = prefetch, prefetch_delay_ms = delay_ms,
		presented_pixels_verified = false, scope = "GUI dispatch to matching root on engine pre/post-draw. PNG readback is diagnostic; verify model crop independently.",
		scheduled_inputs = rows.size() - 1, samples = samples, events = events}
	if is_instance_valid(scene):
		if is_instance_valid(app.home) and error.is_empty():
			var launch_id: String = app.home.activity_id if not app.home.activity_id.is_empty() else app.home.aircraft_id
			var paint: String = app.home.livery_id if Roster.is_activity(launch_id) else app._launch_paint(launch_id, app.home)
			report.launch_selection = {vehicle = launch_id, skin = paint}
			if launch_id != active.vehicle or paint != active.skin:
				error = "Final launch selection differs from requested vehicle or paint"
		report.stage_trace_available = scene.has_signal("preview_stage")
		report.home_id = scene.get_instance_id()
		report.landscape = app.landscape_id
		report.lighting = scene.lighting_config
		report.sky = app.preferences.get("sky_config")
		if "_home_preview_startup" in app:
			report.startup_warmup = app._home_preview_startup
			report.lookahead = {offers = app._preview_stream.offered, completions = app._preview_stream.completed,
				resources = app._home_preview_resources.warm_stats()}
	var counts := {}
	for sample in samples:
		if sample.action != "setup":
			counts[sample.outcome] = int(counts.get(sample.outcome, 0)) + 1
	report.outcomes = counts
	report.shutdown = await host.call("_cleanup")
	for name in DirAccess.get_files_at(settings_dir):
		if DirAccess.remove_absolute(settings_dir.path_join(name)) != OK: error = "Cannot remove private settings file"
	if DirAccess.remove_absolute(settings_dir) != OK: error = "Cannot release private settings directory"
	if not report.shutdown.audio_released or not report.shutdown.preparation_drained or not report.shutdown.settings_removed:
		error = "Switch probe cleanup incomplete: " + str(report.shutdown)
	report.complete = error.is_empty()
	report.error = error
	if FileAccess.file_exists(output): return "Switch report already exists"
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(report, "\t") + "\n"): return "Cannot write switch report"
	file.close()
	print("Home switch probe: %d inputs; %s -> %s" % [rows.size() - 1, counts, output])
	return error


func read_cases(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 512 * 1024: return "Missing or oversized switch schedule"
	var ids := Roster.ids()
	while file.get_position() < file.get_length():
		var line := file.get_line()
		var parser := JSON.new()
		if parser.parse(line) != OK: return "Invalid switch schedule row %d" % rows.size()
		var row: Variant = parser.data
		if not row is Dictionary or typeof(row.get("seq")) not in [TYPE_INT, TYPE_FLOAT] or row.seq != rows.size() \
				or not row.get("action") is String or not row.get("skin") is String \
				or not row.get("vehicle") is String or rows.size() >= MAX_ROWS:
			return "Invalid switch schedule row %d" % rows.size()
		var action: String = row.action
		if not ids.has(row.vehicle) and (action not in ["variant", "paint"] or not Catalog.is_player_selectable(row.vehicle)):
			return "Invalid switch schedule row %d" % rows.size()
		if rows.is_empty():
			if action != "setup": return "First switch case must be setup"
		else:
			var previous: Dictionary = rows.back()
			match action:
				"next", "previous":
					if row.vehicle != Roster.step(previous.vehicle, 1 if action == "next" else -1):
						return "Arrow target does not match roster order"
				"variant":
					if row.vehicle == previous.vehicle or not Catalog.variants(previous.vehicle).has(row.vehicle):
						return "Invalid variant transition"
				"row":
					if row.vehicle == previous.vehicle: return "Row must switch vehicles"
				"paint":
					if row.vehicle != previous.vehicle or row.skin == previous.skin: return "Invalid paint transition"
				_: return "Unknown switch action: " + action
		rows.append(row)
	return "" if rows.size() >= 2 else "Switch schedule needs setup and at least one input"


## UI inventory includes installed paints. Access it only after verifying the isolated, stock-only profile.
func _seed_session_paints(_child: Node) -> void:
	if app._home_paints != null:
		app._home_paints._rng.seed = session_paint_seed
		app.child_entered_tree.disconnect(_seed_session_paints)


func _validate_stock() -> String:
	var verifier := preload("res://app_state/home_paints.gd").new("", false)
	verifier._rng.seed = session_paint_seed
	var by_vehicle := {}
	var last_paint := {}
	var stock_choices := {}
	for row in rows:
		var id: String = row.vehicle
		if not by_vehicle.has(id):
			var choices := Roster.skin_choices(id) if Roster.is_activity(id) else AirplaneBuilder.livery_choices(id)
			var ids := PackedStringArray()
			for index in choices.size():
				ids.append("" if index == 0 and not Roster.is_activity(id) else str(choices[index].id))
			if ids.is_empty(): ids.append("")
			by_vehicle[id] = ids
			stock_choices[id] = choices
		if session_paint_seed >= 0:
			if row.action == "paint":
				return "Session paint route must use vehicle navigation only"
			row.skin = verifier.choose(id, stock_choices[id], null)
		if not by_vehicle[id].has(row.skin):
			return "Unknown effective stock paint at row %d" % row.seq
		if row.action != "paint" and last_paint.has(id) and last_paint[id] != row.skin:
			return "Revisited vehicle does not retain its last paint at row %d" % row.seq
		last_paint[id] = row.skin
	return ""


func _measure() -> void:
	scene.preview_state_changed.connect(_on_state)
	if scene.has_signal("preview_stage"): scene.connect("preview_stage", _on_stage)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)
	var previous_dispatch := 0
	for row in rows:
		var button: Button
		var nav_begin := Time.get_ticks_usec()
		if row.action != "setup":
			button = await _target(row)
			if button == null or not _focus(button):
				error = "Cannot reach %s for case %d" % [row.action, row.seq]
				break
			if dwell_msec > 0:
				# A newly opened picker defers its initial focus until after layout.
				await tree.process_frame
				if not _focus(button):
					error = "Lost target focus for case %d" % row.seq
					break
				var until := Time.get_ticks_msec() + dwell_msec
				while Time.get_ticks_msec() < until:
					await tree.process_frame
			if interval != "settled" and previous_dispatch > 0:
				while Time.get_ticks_usec() < previous_dispatch + int(interval) * 1000 and error.is_empty():
					await tree.process_frame
		if not error.is_empty(): break
		if not active.is_empty() and active.outcome == "pending":
			active.outcome = "superseded"
		var key: String = scene._preview_key(row.vehicle, row.skin)
		active = {seq = row.seq, action = row.action, vehicle = row.vehicle, skin = row.skin, key = key,
			dispatch_us = Time.get_ticks_usec(), navigation_started_us = nav_begin, outcome = "pending",
			generation = int(scene._preview_generation), shown_before = scene._shown_key,
			model_cache_hit = scene._preview_models.has(key), max_draw_gap_us = 0, following_draw_gaps_us = []}
		active.pipelines_at_dispatch = _pipeline_counts()
		samples.append(active)
		if row.action != "setup":
			if app.screens.is_top("liveries") or app.screens.is_top("variants"):
				active.thumbnails_pending = app.screens.top()._pending.size()
			if previous_dispatch > 0: active.dispatch_interval_us = active.dispatch_us - previous_dispatch
			previous_dispatch = active.dispatch_us
			_activate(button)
		active.dispatch_return_us = Time.get_ticks_usec()
		active.generation = int(scene._preview_generation)
		if not _selected() or (row.action != "setup" and scene.requested_aircraft != row.vehicle) or scene.requested_livery != row.skin:
			active.outcome = "refused"
			error = "Switch input did not select its expected vehicle and paint at row %d" % row.seq
			break
		if row.action == "variant":
			if not app.screens.is_top("variants") or not _feedback_matches():
				active.outcome = "failed"
				error = "Variant card was not marked at row %d" % row.seq
				break
			active.card_marked_us = Time.get_ticks_usec()
			if close_variants:
				active.closed_while_pending = scene.preview_pending
				if not _navigate(app.screens.top().done_button) or not app.screens.is_top("home"):
					error = "Cannot dismiss variants at row %d" % row.seq
					break
		if row.action == "setup" or interval == "settled" or row.seq == rows.size() - 1:
			while active.outcome == "pending" and error.is_empty() and Time.get_ticks_usec() < int(active.dispatch_us) + TIMEOUT_USEC:
				await tree.process_frame
			if active.outcome == "pending" and error.is_empty():
				active.outcome = "timeout"
				error = "No matching model draw for row %d" % row.seq
			if active.outcome == "drawn" and (interval == "settled" or row.seq == rows.size() - 1):
				while active.following_draw_gaps_us.size() < 2 and error.is_empty() and Time.get_ticks_usec() < int(active.draw_us) + TIMEOUT_USEC:
					await tree.process_frame
				if active.following_draw_gaps_us.size() < 2 and error.is_empty(): error = "Missing following draws for row %d" % row.seq
		if not error.is_empty(): break
	if not active.is_empty() and active.outcome == "pending" and not error.is_empty(): active.outcome = "failed"
	RenderingServer.frame_pre_draw.disconnect(_before_draw)
	RenderingServer.frame_post_draw.disconnect(_after_draw)
	scene.preview_state_changed.disconnect(_on_state)
	if scene.has_signal("preview_stage"): scene.disconnect("preview_stage", _on_stage)


## Only compare synchronous calls with known boundaries. Never count a resource wait
## or the time from committing a model to drawing it as uninterrupted main-thread work.
func _summarize_operations() -> void:
	for sample in samples:
		if sample.action != "setup":
			sample.longest_operation = {stage = "dispatch", usec = sample.dispatch_return_us - sample.dispatch_us}
	var previous := {}
	for event in events:
		var sample: Dictionary = samples[int(event.seq_at_delivery)]
		if not previous.is_empty() and sample.has("longest_operation") and previous.seq_at_delivery == event.seq_at_delivery \
				and previous.generation == event.generation and event.generation == sample.generation \
				and previous.frame == event.frame and previous.stage in ["build", "pose", "geometry", "repaint"]:
			var elapsed := int(event.usec) - int(previous.usec)
			if elapsed > sample.longest_operation.usec:
				sample.longest_operation = {stage = previous.stage, usec = elapsed}
		previous = event


func _target(row: Dictionary) -> Button:
	var home: Control = app.home
	if row.action != "variant" and app.screens.is_top("variants"):
		if not _navigate(app.screens.top().done_button): return null
		await tree.process_frame
	if row.action != "paint" and app.screens.is_top("liveries"):
		if not _navigate(app.screens.top().cancel_button): return null
		await tree.process_frame
	if row.action == "variant":
		if not app.screens.is_top("variants"):
			if not app.screens.is_top("home"): return null
			if not home._pages[0].visible:
				if not _navigate(home._page_buttons[0]): return null
				await tree.process_frame
			if not _open_gallery(home.variants_button, "variants", row.seq): return null
			await tree.process_frame
		if not app.screens.is_top("variants"): return null
		for button: Button in app.screens.top().buttons:
			if button.get_meta("variant_id") == row.vehicle: return button
		return null
	if row.action == "paint":
		if not app.screens.is_top("liveries"):
			if not app.screens.is_top("home") or not _open_gallery(home.livery_button, "liveries", row.seq): return null
			await tree.process_frame
		if not app.screens.is_top("liveries"): return null
		var picker: Node = app.screens.top()
		for index in picker.buttons.size():
			var card: Button = picker.buttons[index]
			if card.get_meta("livery_id") == row.skin or (index == 0 and row.skin.is_empty()):
				return card
		return null
	if not app.screens.is_top("home"): return null
	var page := 1 if row.action == "row" else 0
	if not home._pages[page].visible:
		if not _navigate(home._page_buttons[page]): return null
		await tree.process_frame
	if row.action == "row":
		var index: int = home._catalog_ids.find(row.vehicle)
		return home._catalog_buttons[index] if index >= 0 else null
	return home.next_button if row.action == "next" else home.previous_button


func _open_gallery(button: Button, screen: String, seq: int) -> bool:
	if not _focus(button): return false
	var started := Time.get_ticks_usec()
	_activate(button)
	if not app.screens.is_top(screen): return false
	galleries.append({screen = screen, seq = seq, opened_us = started})
	return true


func _observe_gallery(stamp: int) -> void:
	if galleries.is_empty(): return
	var opening: Dictionary = galleries.back()
	if not app.screens.is_top(opening.screen): return
	var picker: Node = app.screens.top()
	if not opening.has("focus_draw_us"):
		var focus := tree.root.gui_get_focus_owner()
		if focus is Button and picker.buttons.has(focus) and focus.is_visible_in_tree() and not focus.disabled:
			opening.focus_draw_us = stamp
	if not opening.has("thumbnails_draw_us") and picker._pending.is_empty():
		opening.thumbnails_draw_us = stamp


func _focus(button: Button) -> bool:
	if not is_instance_valid(button) or button.disabled or not button.is_visible_in_tree(): return false
	button.grab_focus()
	var parent := button.get_parent()
	while parent != null:
		if parent is ScrollContainer: (parent as ScrollContainer).ensure_control_visible(button)
		parent = parent.get_parent()
	return button.has_focus()


func _navigate(button: Button) -> bool:
	if not _focus(button): return false
	_activate(button)
	return true


func _activate(button: Button) -> void:
	if not button.has_focus(): return
	# Deliver keyboard events through the viewport's normal input and GUI phases.
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_SPACE
		event.physical_keycode = KEY_SPACE
		event.pressed = down
		tree.root.push_input(event, true)


func _selected() -> bool:
	return is_instance_valid(app.home) and app.home.selected_id() == active.vehicle and app.home.livery_id == active.skin


func _feedback_matches() -> bool:
	if not _selected(): return false
	if app.screens.is_top("variants"):
		for button: Button in app.screens.top().buttons:
			if button.get_meta("variant_id") == active.vehicle:
				return button.is_visible_in_tree() and button.theme_type_variation == &"PrimaryButton"
		return false
	if app.screens.is_top("liveries"):
		var picker: Node = app.screens.top()
		var card: Button = picker.buttons[picker._selected_index]
		return card.is_visible_in_tree() and card.get_meta("livery_id") == picker._card_id(active.skin) \
			and card.theme_type_variation == &"PrimaryButton"
	if not app.screens.is_top("home") or not app.home.is_visible_in_tree(): return false
	if active.action == "row":
		var index: int = app.home._catalog_ids.find(active.vehicle)
		return index >= 0 and app.home._catalog_buttons[index].is_visible_in_tree() and app.home._catalog_buttons[index].button_pressed
	return app.home.aircraft_name_label.text == app.home.tr(Roster.short_name(active.vehicle))


func _pipeline_counts() -> Dictionary:
	return {mesh = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)),
		surface = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)),
		draw = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)),
		specialization = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))}


func _visible_root_id() -> int:
	if scene.preview_pending or scene.presentation_pending or scene._preview_failed or scene._shown_key != active.key:
		return 0
	if scene._preview_generation != active.generation or not _selected(): return 0
	var model: Node3D = scene.airplane.get("root")
	var cached: Dictionary = scene._preview_models.get(active.key, {})
	if not is_instance_valid(model) or cached.get("root") != model or model.get_parent() != scene \
			or not model.is_visible_in_tree() or model.get_meta("aircraft_id", "") != active.vehicle \
			or tree.root.get_camera_3d() != scene.camera:
		return 0
	return model.get_instance_id()


func _before_draw() -> void:
	before_draw_root = 0
	before_draw_feedback = false
	if active.is_empty(): return
	if active.outcome != "pending" and not _following_draw(): return
	before_draw_feedback = _feedback_matches()
	before_draw_root = _visible_root_id()


func _following_draw() -> bool:
	return active.outcome == "drawn" and active.following_draw_gaps_us.size() < 2 \
		and (interval == "settled" or active.seq == rows.size() - 1)


func _after_draw() -> void:
	var stamp := Time.get_ticks_usec()
	var previous := last_draw_usec
	last_draw_usec = stamp
	_observe_gallery(stamp)
	if active.is_empty(): return
	if _following_draw():
		if not before_draw_feedback or not _feedback_matches() or before_draw_root != active.root_id or _visible_root_id() != active.root_id:
			error = "Selection changed after matched draw at row %d" % active.seq
			active.outcome = "failed"
			return
		var gap := stamp - previous
		active.following_draw_gaps_us.append(gap)
		active.max_draw_gap_us = maxi(active.max_draw_gap_us, gap)
		if capture and active.following_draw_gaps_us.size() == 2:
			active.settled_image = _capture_image("%03d-settled.png" % active.seq)
		return
	if active.outcome != "pending": return
	if previous > 0: active.max_draw_gap_us = maxi(active.max_draw_gap_us, stamp - previous)
	if before_draw_feedback and _feedback_matches() and not active.has("feedback_draw_us"): active.feedback_draw_us = stamp
	if scene._shown_key != active.shown_before and scene._shown_key != active.key:
		error = "Obsolete model became visible during row %d" % active.seq
		active.outcome = "failed"
		return
	if not active.has("feedback_draw_us") or before_draw_root == 0 or before_draw_root != _visible_root_id(): return
	active.outcome = "drawn"
	active.draw_us = stamp
	if active.action == "variant":
		active.position = app.home.aircraft_count_label.text
		active.marked = app.home._pressed_catalog_row != null
		var base := Catalog.variant_base(active.vehicle)
		var index: int = app.home._catalog_ids.find(base)
		var ids := Roster.ids()
		if index < 0 or app.home._pressed_catalog_row != app.home._catalog_buttons[index] \
				or not app.home._catalog_buttons[index].button_pressed \
				or active.position != "%d / %d" % [ids.find(base) + 1, ids.size()]:
			error = "Wrong variant roster position at row %d" % active.seq
			active.outcome = "failed"
			return
	active.pipelines_at_draw = _pipeline_counts()
	active.cached_roots = scene._preview_models.size()
	active.static_bytes = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	active.video_bytes = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	if "_home_preview_startup" in app:
		active.resource_cache = app._home_preview_resources.warm_stats()
	active.root_id = before_draw_root
	active.frame = Engine.get_frames_drawn()
	var root: Node3D = scene.airplane.root
	var identity := {}
	for key in ["asset_sha256", "livery", "vehicle_paint", "airship_skin", "visual_revision"]:
		if root.has_meta(key): identity[key] = root.get_meta(key)
	active.model_identity = identity
	var stock_paint: String = active.skin
	var manifest: Dictionary = scene.airplane.get("model_manifest", {})
	var liveries: Array = manifest.get("liveries", [])
	if identity.has("livery"):
		var expected_livery := str(liveries[0].id) if not liveries.is_empty() else ""
		var expected_hash := str(manifest.get("asset", {}).get("sha256", ""))
		for record: Dictionary in liveries:
			if record.id == active.skin:
				expected_livery = str(record.id)
				expected_hash = str(record.sha256)
				stock_paint = ""
				break
		if identity.livery != expected_livery or identity.get("asset_sha256") != expected_hash:
			error = "Drawn livery asset differs from the requested one at row %d" % active.seq
	if identity.has("vehicle_paint") and identity.vehicle_paint != stock_paint:
		error = "Drawn stock paint differs from the requested one at row %d" % active.seq
	if not error.is_empty():
		active.outcome = "failed"
		return
	var shadow: Node = scene._shadow.get_node_or_null("ProjectedShadow")
	if shadow != null and shadow.get("source") != root:
		error = "Projected shadow belongs to another vehicle at row %d" % active.seq
		active.outcome = "failed"
		return
	active.projector_present = shadow != null
	var geometry: Dictionary = scene._preview_geometry.get(scene._shown_key, {})
	active.descriptor_route = str(geometry.get("descriptor_route", "live"))
	active.geometry_lookup_us = int(geometry.get("descriptor_lookup_usec", 0))
	if active.model_cache_hit: active.geometry_lookup_us = 0
	var model_bounds: AABB = scene._presentation.bounds
	if not model_bounds.is_finite() or not model_bounds.has_volume():
		error = "Missing model geometry for row %d" % active.seq
		active.outcome = "failed"
		return
	active.model_bounds = str(model_bounds)
	active.scaling_3d_scale = tree.root.scaling_3d_scale
	active.viewport_pixels = [tree.root.size.x, tree.root.size.y]
	if capture:
		active.image = _capture_image("%03d.png" % active.seq)


func _capture_image(filename: String) -> Dictionary:
	var path := (output + ".frames").path_join(filename)
	var image := tree.root.get_texture().get_image()
	if image == null or image.is_empty() or FileAccess.file_exists(path) or image.save_png(path) != OK:
		error = "Could not capture matched draw %d" % active.seq
		active.outcome = "failed"
		return {}
	var bounds: AABB = scene._presentation.bounds
	var model: Node3D = scene.airplane.root
	var crop := Rect2(scene.camera.unproject_position(model.to_global(bounds.get_endpoint(0))), Vector2.ZERO)
	for corner in range(1, 8):
		crop = crop.expand(scene.camera.unproject_position(model.to_global(bounds.get_endpoint(corner))))
	var scale := Vector2(image.get_size()) / tree.root.get_visible_rect().size
	crop = Rect2(crop.position * scale, crop.size * scale).intersection(Rect2(Vector2.ZERO, image.get_size()))
	return {file = path.get_file(), frame = Engine.get_frames_drawn(), root_id = active.root_id, sha256 = FileAccess.get_sha256(path), width = image.get_width(),
		height = image.get_height(), projected_model_rect_px = [crop.position.x, crop.position.y, crop.size.x, crop.size.y]}


func _on_stage(generation: int, stage: String) -> void:
	if active.is_empty(): return
	if events.size() >= 64 * MAX_ROWS:
		error = "Switch trace capacity exceeded"
		return
	events.append({seq_at_delivery = active.seq, generation = generation, stage = stage,
		usec = Time.get_ticks_usec(), frame = Engine.get_process_frames()})


func _on_state(id: String, state: String) -> void:
	_on_stage(scene._preview_generation, "preview_" + state)
	if active.is_empty() or active.outcome != "pending" or active.vehicle != id or active.skin != scene.requested_livery: return
	if state == "failed":
		error = "Preview failed for row %d" % active.seq
		active.outcome = "failed"
	elif state == "ready":
		active.ready_us = Time.get_ticks_usec()
