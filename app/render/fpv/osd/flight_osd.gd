## Simulation OSD for an activity's existing HUD layer. The camera owner calls present
## with the accepted tick and simulation clock. Numerical telemetry is pulled on demand.
extends Control

const WorldGuides := preload("res://render/fpv/osd/world_guides.gd")
const Profiles := preload("res://render/fpv/osd/osd_profiles.gd")
const GridFont := preload("res://render/fpv/osd/grid_font.gd")
const Painter := preload("res://vehicles/multirotor/osd_painter.gd")
const SAMPLE_PERIOD_S := 0.1

var _profile := "off"
var _screen := 1
var _units := "metric"
var _page := {}
var gimbal_reader: Callable
var _show_gimbal := false
var instrument_fields: Array = []
var wants_pack := false
var quad_page := Profiles.QuadPage.LEGACY
var _reader: Callable
var _custom_rect := false
var _video_rect := Rect2()
var _last_tick := -1
var _last_time := -1.0
var _next_sample := -1.0
var _rows: Array[Dictionary] = []
var _atlas: ImageTexture
var _guides: WorldGuides


func _init() -> void:
	name = "FpvOsd"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()
	resized.connect(_redraw_geometry)
	visibility_changed.connect(_visibility_changed)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## An invalid draft leaves the previous configuration and composed frame intact.
func configure(profile: String, screen: int = 1, units: String = "metric", layouts: Dictionary = {}) -> bool:
	if not Profiles.valid_config(profile, screen, units) or not Profiles.valid_layouts(layouts):
		return false
	return _apply_page(profile, screen, units, Profiles.Layout.page(layouts, profile, screen))


## The isolated editor may show a draft with overlapping or out-of-grid footprints.
func configure_preview(profile: String, screen: int, units: String, page: Dictionary) -> bool:
	if not Profiles.valid_config(profile, screen, units) or not Profiles.Layout.valid_page(profile, page):
		return false
	return _apply_page(profile, screen, units, page)


func _apply_page(profile: String, screen: int, units: String, page: Dictionary) -> bool:
	if profile == _profile and screen == _screen and units == _units and page == _page:
		return true
	_profile = profile
	_screen = screen
	_units = units
	_page = page.duplicate(true)
	var fields := Profiles.Layout.visible_ids(profile, screen, page) if profile != "off" else []
	_show_gimbal = "gimbal" in fields
	instrument_fields = fields
	wants_pack = "pack_current_a" in fields or "pack_power_w" in fields or "used_mah" in fields or "instant_mah_km" in fields
	match profile:
		"inav": quad_page = Profiles.QuadPage.INAV
		"ardupilot": quad_page = Profiles.QuadPage.MANUAL_WITH_SUMMARY if "last_flight_s" in fields else Profiles.QuadPage.MANUAL
		_: quad_page = Profiles.QuadPage.LEGACY
	if profile == "off":
		hide()
	if profile in ["off", "openrc"]:
		_atlas = null
	_invalidate()
	return true


func set_world_guides(enabled: bool) -> void:
	if enabled and _guides == null:
		_guides = WorldGuides.new()
		add_child(_guides)
		_guides.video = _image_area()
	elif not enabled and _guides != null:
		_guides.hide()
		_guides.queue_free()
		_guides = null


func set_source(reader: Callable) -> void:
	# Rebinding also starts a new source generation, including reuse of the same callable.
	_reader = reader
	_invalidate()


## The local image rectangle, including any letterboxing origin. Without an explicit
## rectangle the full control follows its viewport. An explicitly empty image has no OSD.
func set_video_rect(rect: Rect2) -> void:
	if not _custom_rect or rect != _video_rect:
		_custom_rect = true
		_video_rect = rect
		_redraw_geometry()


func use_full_rect() -> void:
	if _custom_rect:
		_custom_rect = false
		_redraw_geometry()


## A reset or rewind takes a fresh sample. A paused clock holds numerical readings;
## changing screens still refreshes immediately. Exterior, hidden and Off skip the reader.
func present(onboard: bool, tick: int, time_s: float) -> void:
	if not onboard or _profile == "off" or tick < 0 or time_s < 0.0 or not is_finite(time_s):
		if visible:
			hide()
		return
	if not visible:
		show()
	if not is_visible_in_tree() or not _image_area().has_area():
		return
	var rewind := tick < _last_tick or time_s < _last_time
	_last_tick = tick
	_last_time = time_s
	if not rewind and time_s + 1.0e-9 < _next_sample:
		return
	_next_sample = time_s + SAMPLE_PERIOD_S
	var sample: Variant = _reader.call() if _reader.is_valid() else null
	var readings: Dictionary = sample if typeof(sample) == TYPE_DICTIONARY else {}
	if _show_gimbal and gimbal_reader.is_valid():
		readings = readings.duplicate()
		readings.gimbal = gimbal_reader.call()
	if _guides != null:
		var home: Variant = readings.get("home_world")
		_guides.target = home if typeof(home) == TYPE_VECTOR3 else Vector3.INF
		_guides.target_name = tr("Home") if _guides.target.is_finite() else ""
	var next := Profiles.compose(_profile, _screen, _units, readings, time_s, _page)
	if next != _rows:
		_rows = next
		queue_redraw()


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		_invalidate()
		_atlas = null


func _invalidate() -> void:
	if _guides != null:
		_guides.target = Vector3.INF
		_guides.target_name = ""
	_last_tick = -1
	_last_time = -1.0
	_next_sample = -1.0
	if not _rows.is_empty():
		_rows.clear()
		queue_redraw()


func _image_area() -> Rect2:
	var full := Rect2(Vector2.ZERO, size)
	if not _custom_rect:
		return full
	if not _video_rect.is_finite() or not _video_rect.has_area():
		return Rect2()
	return full.intersection(_video_rect)


func _redraw_geometry() -> void:
	if _guides != null:
		_guides.video = _image_area()
	if is_visible_in_tree():
		if _image_area().has_area():
			queue_redraw()
		else:
			_invalidate()


func _draw() -> void:
	if _rows.is_empty():
		return
	var area := Profiles.grid_rect(_image_area(), _page.get("margin", Profiles.Layout.DEFAULT_MARGIN))
	if not area.has_area():
		return
	var cell := area.size / Vector2(Profiles.GRID)
	var glyph := cell * (float(_page.get("scale", Profiles.Layout.DEFAULT_SCALE)) / 100.0)
	if _profile == "openrc":
		var font_px := maxi(1, floori(glyph.y * 0.52))
		for row: Dictionary in _rows:
			var at := area.position + Vector2(row.cell) * cell
			var anchor: Vector2i = Profiles.Layout.anchor_for("openrc", row.id)
			var align := -1
			if anchor.x < 0 and not _page.get("items", {}).get(row.id, {}).has("x"):
				at.x += cell.x * ceili(float(_page.get("scale", Profiles.Layout.DEFAULT_SCALE)) * 0.01 * str(row.text).length())
				align = 1
			Painter.text(self, at + Vector2(0.0, glyph.y * 0.5), row.text, font_px, Painter.TEXT, align)
		return
	if _atlas == null:
		_atlas = GridFont.create_atlas()
	for row: Dictionary in _rows:
		var at := area.position + Vector2(row.cell) * cell
		var line: String = row.text
		for index: int in line.length():
			if line.unicode_at(index) != 32:
				draw_texture_rect_region(_atlas, Rect2(at, glyph), GridFont.region(line.unicode_at(index)))
			at.x += glyph.x
