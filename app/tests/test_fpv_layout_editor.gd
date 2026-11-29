## CAM-FPV-05d: native editor, footprint envelope and the same presentation as flight.
extends SceneTree

const Editor := preload("res://ui/fpv_layout_editor.gd")
const FlightOsd := preload("res://render/fpv/osd/flight_osd.gd")
const Profiles := preload("res://render/fpv/osd/osd_profiles.gd")
const Layout := Profiles.Layout
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	if not ok:
		_failures += 1
		printerr("FAIL FPV layout ", label)
	return ok


func _schema_and_geometry() -> void:
	for profile: String in Layout.SCREENS:
		for screen in range(1, 5):
			_check(Layout.problems(profile, screen, {}).is_empty(), "%s/%d default footprints fit" % [profile, screen])
	var page := {margin = 4, scale = 75, items = {"source": {x = 0, y = 5, visible = true}}}
	var stored := Layout.with_page({}, "ardupilot", 1, page)
	_check(Profiles.valid_layouts({"version": 1, "pages": {"inav/1": {"margin": 4}}}) and
		Profiles.valid_layouts({&"version": 1, &"pages": {&"inav/1": {&"margin": 4}}}),
		"plain String and StringName layout keys admit the same schema")
	page.items.source.x = 20
	_check(Profiles.valid_layouts(stored) and Layout.page(stored, "ardupilot", 1).items.source.x == 0,
		"stored overrides own their data")
	var p := Layout.page(stored, "ardupilot", 1)
	_check(Layout.footprint("ardupilot", "source", p, 10) == Rect2i(0, 5, 8, 1), "fractional width rounds outwards")
	var video := Rect2(20, 30, 800, 600)
	var normal := Profiles.grid_rect(video)
	var inset := Profiles.grid_rect(video, 8)
	_check(normal.encloses(inset) and inset.get_center().is_equal_approx(video.get_center()), "margin follows the local video rectangle")
	var new_page := {items = {course_deg = {visible = false}}}
	var extended := Layout.with_page(stored, "openrc", 3, new_page)
	_check(stored.version == 1 and extended.version == 2 and Profiles.valid_layouts(extended)
		and Layout.with_page(extended, "openrc", 3, {}) == stored, "only new instruments require version 2")
	var bad := [{version = 1, pages = {"openrc/3": new_page}}, {version = 2.0, pages = {}}, {version = 3, pages = {}}, {version = 1, pages = {"inav/5": {}}},
		{version = 1, pages = {"inav/1": {items = {"new_field": {visible = false}}}}},
		{version = 1, pages = {"ardupilot/1": {scale = 126}}}, {version = 1, pages = {"openrc/2": {margin = -1}}},
		{version = 1, pages = {"openrc/2": {items = {"source": {future = true}}}}}]
	for value: Dictionary in bad:
		var before := value.duplicate(true)
		_check(not Profiles.valid_layouts(value) and value == before, "future/malformed data is rejected unchanged")
	var edge := {items = {"source": {x = 21, y = 15}}}
	_check(not Layout.problems("inav", 1, edge).is_empty(), "row overflow is reported without wrapping")
	edge.items.source.x = 20
	_check(Layout.problems("inav", 1, edge).is_empty(), "exact fit includes the last column and row")
	edge.scale = 125
	_check(not Layout.problems("inav", 1, edge).is_empty(), "enlarged glyphs check the bottom and right boundaries")
	for units: String in Profiles.UNIT_SYSTEMS:
		for v: float in [NAN, -999.0, 0.0, 999.9, 9999.0, 11000.0]:
			for id: String in Layout.WIDTHS:
				var fields := {id: v}
				fields["throttle_ratio"] = 1.0
				var line := Profiles._field_text(id, fields, 599999.0, units)
				_check(line.length() <= int(Layout.WIDTHS[id]), "%s/%s fits its admitted text envelope" % [id, units])


func _run() -> void:
	_schema_and_geometry()
	if _failures:
		_finish()
		return
	var editor := Editor.new()
	var previous := Layout.with_page({}, "inav", 3, {margin = 5})
	if not _check(editor.configure("ardupilot", 1, "aviation", previous), "draft can be supplied before tree entry"):
		editor.free()
		_finish()
		return
	root.add_child(editor)
	editor.size = Vector2(680, 500)
	var live := FlightOsd.new()
	root.add_child(live)
	live.set_source(func() -> Dictionary: return Editor.READINGS)
	var submitted: Array[Dictionary] = []
	editor.layout_changed.connect(func(value: Dictionary) -> void: submitted.append(value))
	await process_frame
	var source_index: int = Layout.POSITIONS.ardupilot.keys().find("source")
	if not _check(source_index >= 0 and source_index < editor._elements.item_count, "source selector contains the element"):
		_finish()
		return
	editor._elements.item_selected.emit(source_index)
	editor._x.value = 28
	var overflow := TranslationServer.translate("%s exceeds grid") % TranslationServer.translate("Source")
	_check(editor._apply.disabled and editor._problems.text.contains(overflow), "overflow has text feedback and cannot be applied")
	editor.apply_layout()
	_check(submitted.is_empty(), "invalid draft emits no player preferences")
	editor._x.value = 16
	var overlap := TranslationServer.translate("%s overlaps %s") % [TranslationServer.translate("Pack voltage"), TranslationServer.translate("Source")]
	_check(editor._apply.disabled and editor._problems.text.contains(overlap), "overlap uses the largest footprint, including right anchors")
	editor._y.value = 4
	editor._x.value = 3
	editor._margin.value = 4
	_check(not editor._apply.disabled and previous.pages.size() == 1, "fixing the draft affects only preview")
	editor._apply.pressed.emit()
	editor._apply.pressed.emit()
	if not _check(submitted.size() == 2, "an unacknowledged write can be retried"):
		_finish()
		return
	_check(submitted[0] == submitted[1] and Layout.page(submitted[0], "inav", 3) == {margin = 5}, "other screens survive retry")
	var accepted := submitted[0]
	_check(live.configure("ardupilot", 1, "aviation", accepted), "flight accepts the saved editor layout")
	live.present(true, 0, Editor.PREVIEW_TIME_S)
	_check(not live._rows.is_empty() and editor._preview._rows == live._rows, "live and isolated preview share formatting, placement and visibility")
	editor.configure("inav", 3, "metric", previous)
	editor.configure("ardupilot", 1, "aviation", previous)
	_check(not editor._apply.disabled and int(editor._x.value) == 3, "switching screens preserves an unsaved draft")
	editor.configure("ardupilot", 1, "aviation", accepted)
	_check(editor._apply.disabled, "acknowledging the saved value clears dirty state")
	editor._visible_item.button_pressed = false
	editor.apply_layout()
	var hidden: Dictionary = submitted.back()
	_check(not "source" in Layout.visible_ids("ardupilot", 1, Layout.page(hidden, "ardupilot", 1)), "visibility applies to the selected element")
	_check(editor.configure("ardupilot", 1, "aviation", hidden), "hidden element remains editable")
	editor.reset_screen()
	editor.apply_layout()
	_check(submitted.back() == previous, "reset restores only the current screen")
	editor.configure("ardupilot", 1, "aviation", previous)
	editor._elements.item_selected.emit(Layout.element_ids("ardupilot").find("instant_mah_km"))
	editor._visible_item.button_pressed = true
	editor.apply_layout()
	var with_efficiency: Dictionary = submitted.back()
	_check(with_efficiency.get("version") == 2 and live.configure("ardupilot", 1, "aviation", with_efficiency),
		"selecting charge per distance saves a usable layout")
	live.present(true, 0, Editor.PREVIEW_TIME_S)
	_check(editor._preview._rows == live._rows and editor._preview._rows.any(
		func(row: Dictionary) -> bool: return row.id == "instant_mah_km" and row.text == "EFF 257 MAH/NM"),
		"the optional instrument uses the editor's observed sample on the live renderer")
	_check(not editor.configure("inav", 1, "metric", {version = 8, pages = {}}) and editor._profile == "ardupilot",
		"an unsupported store leaves the current draft intact")
	editor.configure("off", 1, "metric", previous)
	_check(not editor.visible, "off removes the editor from focus navigation")
	live.free()
	editor.free()
	_finish()


func _finish() -> void:
	print("FPV layout editor: %d failed" % _failures)
	quit(1 if _failures else 0)
