## SM-27. Home's smoke card: one press adds show smoke, every choice becomes a valid profile on every airplane that has
## an outlet, the choice survives a restart, and the flight draws it.
## Run: godot --headless --path app --script res://tests/test_home_smoke.gd [-- --part=card|layouts|flight]
extends SceneTree

const Home := preload("res://ui/home.gd")
const Choice := preload("res://app_state/smoke_choice.gd")
const HomeProfile := preload("res://render/smoke/home_profile.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Preferences := preload("res://app_state/preferences.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const UiScale := preload("res://ui/ui_scale.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const STIK := "jensen-das-ugly-stik-60"
const LANGUAGES := ["en", "es", "de", "fr", "it", "ru", "pt_BR", "zh_Hans", "ja"]

var _checks := 0
var _failures := 0
var _saved := {}
var ui: UiDriver


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _frames(count := 6) -> void:
	for frame in count: await process_frame


func _resize(size: Vector2i, text := 1.0) -> void:
	UiTheme.text_scale = text
	root.size = size
	UiScale.apply(root)
	await _frames()


func _run() -> void:
	var part := ""
	for argument: String in OS.get_cmdline_user_args():
		part = argument.trim_prefix("--part=")
	ui = UiDriver.new(self)
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	if part in ["", "card"]:
		_schema()
		_preferences()
		await _with_home(_card)
	if part in ["", "layouts"]:
		await _with_home(_layouts)
	if part in ["", "flight"]:
		_profiles()
		await _flight()
	UiTheme.text_scale = 1.0
	TranslationServer.set_locale(locale)
	print("Home smoke: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _with_home(body: Callable) -> void:
	await _resize(Vector2i(1920, 1080))
	var home := Home.new()
	home.set_aircraft(STIK)
	root.add_child(home)
	home.smoke.saved_choice = func(id: String) -> Dictionary: return _saved.get(id, {})
	home.smoke.choice_changed.connect(func(id: String, choice: Dictionary) -> void: _saved[id] = choice)
	home.smoke.reload()
	await _frames()
	await body.call(home)
	home.free()


func _schema() -> void:
	var choice := Choice.default_choice(Catalog.visual_family(STIK))
	_check("the default is valid", Choice.valid(choice), choice)
	_check("no smoke is not a choice", not Choice.valid({}))
	for key: String in Choice.KEYS:
		var broken := choice.duplicate()
		broken[key] = "nonsense"
		_check("an unknown %s is refused" % key, not Choice.valid(broken))
		broken.erase(key)
		_check("a missing %s is refused" % key, not Choice.valid(broken))
	var extra := choice.merged({"more": "x"})
	_check("an extra key is refused", not Choice.valid(extra))
	_check("a lost outlet becomes one the airplane has", Choice.fitted(choice.merged({"outlet": "exhaust"}, true), "moonrunner-x99").outlet == "all")
	_check("an airplane without outlets has no smoke", Choice.outlets("unknown").is_empty() and Choice.default_choice("unknown").is_empty())
	_check("a flying wing smokes from the motor in the middle", Choice.streams("all", "moonrunner-x99") == 3 and not Choice.outlets("moonrunner-x99").has("tail"))
	_check("two motors give two streams", Choice.streams("motor", "guaro3d-twin-porter") == 2)
	for id: String in Catalog.airplane_flyable_ids():
		_check(id + " can use smoke", Choice.outlets(Catalog.visual_family(id)).has("all"))
	_check("three streams share the three colors", range(3).map(func(i: int) -> Array: return Choice.stream_colors("tricolor", i, 3))
		== [["E54646"], ["FFFFFF"], ["327DE8"]])
	_check("two tips take the outer colors", Choice.stream_colors("tricolor", 0, 2) == ["E54646"] and Choice.stream_colors("tricolor", 1, 2) == ["327DE8"])


func _preferences() -> void:
	var path := "user://test_home_smoke_%d.cfg" % Time.get_ticks_usec()
	var preferences := Preferences.DEFAULTS.duplicate(true)
	var choice := Choice.default_choice(Catalog.visual_family(STIK))
	preferences.smoke = {STIK: choice, "gp-extra-300s-60": {"outlet": "nonsense"}}
	_check("the preferences save", Preferences.save_to(path, preferences) == OK)
	var loaded := Preferences.load_from(path)
	_check("the smoke comes back and a damaged one does not", loaded.smoke == {STIK: choice}, loaded.smoke)
	_check("nothing else is disturbed", loaded.note.is_empty() and loaded.writable, loaded.note)
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with(path.get_file()):
			DirAccess.remove_absolute("user://" + file)


func _card(home: Home) -> void:
	var card := home.smoke
	var toys := home.parachutes
	_check("the card sits under the parachutes, as wide", card.is_visible_in_tree() and card.in_place
		and card.global_position.y >= toys.get_global_rect().end.y and is_equal_approx(card.size.x, toys.size.x), [card.get_global_rect(), toys.get_global_rect()])
	_check("it offers one action", card.row.text == "Add smoke" and not card.row.disabled and not card._options.visible and card.launch_choice().is_empty())
	card.row.pressed.emit()
	await _frames()
	var pad := preload("res://input/controller_profile.gd").defaults()
	card.set_controller(pad, {vendor_id = 0x054c})
	_check("smoke uses the selected pad", card._hint.text.ends_with("R1"))
	pad.actions["smoke_toggle"] = {"type": "unbound"}
	card.set_controller(pad, {})
	_check("cleared smoke offers setup", card._hint.text.ends_with("Assign in Controls"))
	card.set_controller({}, {})
	_check("keyboard smoke returns on disconnect", card._hint.text.ends_with("H"))
	_check("one press adds smoke and opens the options", card.is_open() and card.launch_choice() == Choice.default_choice(Catalog.visual_family(STIK))
		and _saved.get(STIK) == card.launch_choice() and home._field_fold.is_visible_in_tree() and card.buttons.colors.has_focus())
	for key: String in Choice.KEYS:
		var before := card.launch_choice()
		var seen := {}
		var offered: Array = Choice.outlets(Catalog.visual_family(STIK)) if key == "outlet" else Choice.values(key)
		for press in offered.size():
			seen[card.launch_choice()[key]] = true
			var others := card.launch_choice()
			card.buttons[key].pressed.emit()
			others[key] = card.launch_choice()[key]
			_check(key + " changes one thing", others == card.launch_choice() and _saved[STIK] == others)
		_check(key + " cycles through all and returns", seen.size() == offered.size() and card.launch_choice() == before, seen.keys())
	toys.row.pressed.emit()
	await _frames()
	toys.set_controller(pad, {vendor_id = 0x054c})
	_check("parachute card names the keyboard and the pad", toys._hint.text.contains("I / Square"))
	toys.set_controller({}, {})
	_check("opening the parachutes closes the smoke", toys.is_open() and not card.is_open() and card.row.is_visible_in_tree()
		and home._field_fold.visible and card.row.text == "Smoke: Tricolor", card.row.text)
	card.row.pressed.emit()
	await _frames()
	_check("and the other way round", card.is_open() and not toys.is_open() and toys.row.is_visible_in_tree())
	toys.remove()
	home._field_fold.pressed.emit()
	await _frames()
	_check("the field closes the options", not card.is_open() and home.landscape_button.has_focus() and not home._field_fold.visible)
	# Keyboard.
	_check("Down reaches the smoke", await ui.down_to("AddSmoke", 10), ui.focus_name())
	await ui.tap(KEY_ENTER)
	await _frames()
	var reached := {}
	for press in 12:
		reached[ui.focus_name()] = true
		await ui.tap(KEY_DOWN)
	for key: String in Choice.KEYS:
		_check("Down reaches " + key, reached.has("Smoke" + key.capitalize()) or key == "outlet", reached.keys())
	card.buttons.size.grab_focus()
	await ui.tap(KEY_ESCAPE)
	await _frames()
	_check("Back closes the options first", not card.is_open() and card.row.has_focus(), ui.focus_name())
	await ui.tap(KEY_LEFT)
	_check("Left returns to the rail", home.start_button.has_focus(), ui.focus_name())
	card.row.grab_focus()
	await ui.tap(KEY_ESCAPE)
	_check("Back again focuses Fly without launching", home.fly_button.has_focus() and not home._fly_sent)
	# Other airplanes keep their own.
	home.set_aircraft("big-gasser-123")
	await _frames()
	_check("another airplane has its own choice", card.launch_choice().is_empty() and card.row.text == "Add smoke")
	card.row.pressed.emit()
	_check("smoke starts at the wingtips and the tail", card.launch_choice().outlet == "all" and not card.buttons.outlet.disabled)
	card.remove()
	home.set_aircraft("moonrunner-x99")
	await _frames()
	card.row.pressed.emit()
	_check("a flying wing names its motor", card.buttons.outlet.text == "Outlet: Wingtips and motor", card.buttons.outlet.text)
	card.remove()
	home.set_aircraft("xcell-60-research")
	await _frames()
	_check("helicopters have no card", not card.visible and card.launch_choice().is_empty())
	home.set_aircraft(STIK)
	await _frames()
	_check("the first airplane kept its smoke", card.launch_choice() == _saved[STIK] and not card.launch_choice().is_empty())
	card.remove()
	_check("Remove takes it off", card.row.text == "Add smoke" and card.row.has_focus() and _saved[STIK].is_empty())


func _layouts(home: Home) -> void:
	var toys := home.parachutes
	var card := home.smoke
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await _resize(size)
		for language: String in LANGUAGES:
			TranslationServer.set_locale(language)
			await _frames()
			for opened: Control in [null, card, toys]:
				if opened != null:
					opened.row.pressed.emit()
					await _frames()
				var where := "%s %s %s" % [size, language, "closed" if opened == null else str(opened.name)]
				var previous := home._field_card.get_global_rect()
				for each: Control in [toys, card]:
					var bounds: Rect2 = each.get_global_rect()
					_check("%s: %s is on screen and overlaps nothing" % [where, each.name], home.get_global_rect().encloses(bounds)
						and bounds.position.y >= previous.end.y, [previous, bounds])
					for button: Button in each.rows():
						if button.is_visible_in_tree():
							_check("%s: %s is inside" % [where, button.name], bounds.grow(0.5).encloses(button.get_global_rect()), button.get_global_rect())
					previous = bounds
			toys.remove()
			card.remove()
			await _frames()
	TranslationServer.set_locale("en")
	for text: float in [1.0, 1.5, 2.0]:
		await _resize(Vector2i(1280, 720), text)
		TranslationServer.set_locale("de" if text > 1.0 else "en") # Home lays out again on a language change
		await _frames()
		if text == 1.0:
			home.show_update({"version": "1.0", "tag": "v1.0"})
			await _frames()
		_check("text ×%s: a row after the parachutes" % text, not card.in_place and card.get_index() == toys.get_index() + 1
			and toys.get_index() == home._field_rows.get_index() + 1, [home._field_rows.get_index(), toys.get_index(), card.get_index()])
		card.row.pressed.emit()
		await _frames()
		_check("text ×%s: its dialog fits the window" % text, card._dialog.visible and card.buttons.colors.has_focus()
			and Rect2i(Vector2i.ZERO, Vector2i(home.size)).encloses(Rect2i(card._dialog.position, card._dialog.size)), [card._dialog.position, card._dialog.size, home.size])
		card.remove()
		await _frames()
		if text == 1.0:
			home.hide_update()
			await _frames()
	await _resize(Vector2i(1280, 720))
	TranslationServer.set_locale("en")
	await _frames()
	_check("and back beside the airplane", card.in_place and card.get_parent() == home)


func _profiles() -> void:
	var Customization: Script = load("res://render/aircraft_customization.gd")
	var Overlay: Script = load("res://aircraft/customization_overlay.gd")
	var Data: Script = load("res://physics/aircraft_data.gd")
	var Renderer: Script = load("res://render/smoke/smoke_system.gd")
	var drawn := 0
	for id: String in Catalog.airplane_flyable_ids():
		var family := Catalog.visual_family(id)
		var described: Dictionary = (Overlay if FileAccess.file_exists("res://data/aircraft_customization_overlays/%s.json" % family) else Customization).describe(family if FileAccess.file_exists("res://data/aircraft_customization_overlays/%s.json" % family) else id)
		_check(id + " has a companion", described.get("ok", false), described.get("errors"))
		var bindings: Dictionary = described.get("bindings", {})
		var checked: Dictionary = Data.load_file(Catalog.data_for(id, Catalog.default_battery_mode(id)))
		for outlet: String in Choice.OUTLETS:
			for colors: String in ["white", "tricolor", "rainbow"]:
				for duration: String in Choice.DURATIONS:
					for style: String in Choice.STYLES:
						var choice := {"outlet": outlet, "colors": colors, "size": "large", "duration": duration, "style": style}
						var profile := HomeProfile.for_aircraft(bindings, checked.model.propulsion, choice)
						if not Choice.outlets(family).has(outlet):
							_check("%s has no %s" % [id, outlet], profile.is_empty())
							continue
						var renderer: Node3D = Renderer.new()
						_check("%s draws %s" % [id, choice], not profile.is_empty() and renderer.configure(profile, bindings), renderer.get("_fault"))
						var info: Dictionary = renderer.budget_info()
						_check("%s stays within the puffs" % id, info.show_emitters == Choice.streams(outlet, family) and not info.saturated, info)
						renderer.free()
						drawn += 1
	_check("most airplanes were drawn", drawn > 100, drawn)


func _flight() -> void:
	# The outlet, the kind of smoke, its streams, and the engine's own exhaust.
	for case: Array in [["", "stock", 1, 1], ["tips", "profile", 2, 1], ["exhaust", "stock", 1, 1], ["motor", "profile", 1, 0, "stik-electric-6s"],
			["all", "profile", 3, 0, "moonrunner-x99"], ["motor", "profile", 2, 0, "guaro3d-twin-porter"], ["motor", "profile", 2, 0, "mega-stick"]]:
		var flight: Node = load("res://main.tscn").instantiate()
		flight.set_user_args(PackedStringArray(["--quick-flight"]))
		flight.aircraft_id = STIK if case.size() < 5 else case[4]
		if not case[0].is_empty():
			flight.smoke_choice = {"outlet": case[0], "colors": "blue", "size": "medium", "duration": "short", "style": "continuous"}
		root.add_child(flight)
		await _frames(4)
		_check("flight starts", flight.startup_error.is_empty(), flight.startup_error)
		var evidence: Dictionary = flight._smoke_evidence()
		_check("'%s' flies the right smoke" % case[0], evidence.mode == case[1] and evidence.allocation.show_emitters == case[2], evidence)
		_check("'%s' keeps the engine's exhaust and starts off" % case[0], evidence.allocation.source_emitters == case[3] and not evidence.requested, evidence)
		if not case[0].is_empty():
			var shows: Array = flight._profile_smoke._profile.smoke.filter(func(entry: Dictionary) -> bool: return entry.slot.begins_with("show"))
			_check("'%s' in its color" % case[0], shows.all(func(entry: Dictionary) -> bool: return entry.color == "#327DE8FF"), shows)
		flight._smoke_key_on = true
		await _frames(2)
		_check("H turns it on", flight._profile_smoke_request() > 0.0)
		for frame in 60:
			await process_frame
			if flight._profile_smoke._emitters.values().any(func(emitter: GPUParticles3D) -> bool: return emitter.emitting):
				break
		_check("smoke leaves '%s' in flight" % case[0], flight._profile_smoke._fault.is_empty()
			and flight._profile_smoke._emitters.values().any(func(emitter: GPUParticles3D) -> bool: return emitter.emitting), flight._profile_smoke._fault)
		if not case[0].is_empty():
			for frame in 60:
				if not flight._profile_smoke._air.get("nodes", []).is_empty():
					break
				await process_frame
			var air: Dictionary = flight._profile_smoke._air
			_check("SM-29: the wake of the wing reaches '%s'" % case[0], not air.get("nodes", []).is_empty() and air.jet.x > 0.0, air)
			var twin: bool = case.size() == 5 and case[4] == "guaro3d-twin-porter"
			_check("two propellers blow two jets, one blows one", (air.jet.y > 0.1) == twin, air.jet)
			_check("the plume reads the ground under it", air.winds[0].w > -100.0, air.winds)
		flight.queue_free()
		await _frames(3)
