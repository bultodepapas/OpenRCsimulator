## DR-31/35/37: FPV quad OSD and pause menu. Laid out around the edges like an FPV goggle OSD so the centre stays clear:
## flight mode and arm state top-left, the flight timer top-right, the pack bottom-left, throttle bar bottom-right,
## speed and height bottom centre, a small craft symbol at the centre and, in the FPV view only, an artificial horizon
## line from the activity's one interpolated attitude through the camera actually in use. It shows only what the
## session publishes: battery values only when the configuration has a pack (none are invented), the controller's arm
## refusal in words, the crash or depletion cause, the lab-fixture notice and a short EXPERIMENTAL tag. English
## source strings through _tr(). Presentation only: nothing here writes simulation state.
## DR-31b: a Betaflight/INAV-style OSD on top: monospaced goggle text, heading tape, scrolling speed and altitude
## sidebars with vario, pitch ladder, battery gauge with charge, home arrow and distance (home = where the quad was
## armed), attitude angles, motor outputs, stick overlay, blinking pack warnings and a post-flight statistics screen.
## Four layouts (Off, Race, Freestyle, Full: O or the pause menu) and metric/imperial units; the choice is saved only
## on the interactive route (osd_model.gd).
## DR-31c: firmware conventions (research/drone-racing/DR-31c): one warning slot by priority with 2 Hz blink and HD
## severity colours, ACRO/ANGL, alarms, G-force, ON and remaining time, efficiency, RPM, up/down, craft name, the next
## race gate, Betaflight-style statistics, and an OSD settings panel (Custom layout, HD/analog style, crosshairs).
extends CanvasLayer

const UiTheme = preload("res://ui/ui_theme.gd")
const FC = preload("res://physics/multirotor/flight_controller.gd")
const Cam = preload("res://vehicles/multirotor/multirotor_camera.gd")
const Osd = preload("res://vehicles/multirotor/osd_model.gd")
const Profiles := preload("res://render/fpv/osd/osd_profiles.gd")
const Paint = preload("res://vehicles/multirotor/osd_painter.gd")
const SettingsPanel = preload("res://vehicles/multirotor/osd_settings_panel.gd")
const Frames = preload("res://render/frames.gd")
const Catalog = preload("res://vehicles/multirotor/multirotor_catalog.gd")

signal action_requested(action: String)

const BLOCK_REASONS := {
	FC.BLOCK_THROTTLE: "Lower the throttle",
	FC.BLOCK_SWITCH: "Cycle the arm switch",
	FC.BLOCK_SOURCE: "No controller",
	FC.BLOCK_TERMINAL: "Reset to the pad",
}
## A connected controller that is not ready yet (a gamepad awaiting live evidence, a radio without calibration).
const NOT_READY_REASON := "Controller not ready"
const NOT_READY_TEXT := "Controller not ready: move both sticks, then centre them, or calibrate it in Controls."
const CAMERA_NAMES := {"fpv": "FPV", "chase": "Chase", "pilot": "Pilot"}
## Audit A18: the controls part of the help (header, sticks, arm, flight mode) follows the active source and its
## effective bindings (controls_help_lines); HELP_LINES is the part every source shares.
const KEYBOARD_HELP := [
	"FPV QUAD CONTROLS (Mode 2)",
	"Throttle: left stick up/down (W/S)",
	"Yaw: left stick sides (A/D)",
	"Roll: right stick sides (Left/Right arrows)",
	"Pitch: right stick forward = nose down (Up/Down arrows)",
]
## SDL standard gamepad axes 0-5 as the help names them.
const GAMEPAD_AXIS_NAMES := ["left stick sides", "left stick up/down", "right stick sides", "right stick up/down",
	"left trigger", "right trigger"]
const HELP_LINES := [
	"Gamepad stick and keyboard throttle: hold up to add power, down to reduce it.",
	"Throttle limit (pause menu): full stick reaches only that share of the motor range. 45% for gamepad and keyboard, 100% for a radio at start.",
	"C: camera (FPV, chase, pilot)   [ and ]: camera tilt   - and =: field of view",
	"O: OSD layout (Off, Race, Freestyle, Full, Custom). Pause menu > OSD settings: elements, units, style, crosshair.",
	"P or Esc: pause   R: restart on the pad   H: this help",
	"RACE: arm on the pad, press G, keep the throttle low until GO, then fly the gates in order for three laps.",
	"G: race (anywhere else it first returns you to the pad); during a race G cancels it. Best times and medals are kept.",
	"T: next race course (back on the pad).",
	"F10: start/stop the flight log   F11: log marker",
	"Estimated, unvalidated physics: not a model of a real quad.",
]
## Audit A17: an OSD change that could not be written to the settings file.
const OSD_UNSAVED_TEXT := "OSD settings not saved: they apply until you leave. The next change tries again."
## Pack display conventions of FPV OSDs (pilot warnings, not physics and not the ESC cutoff): average resting/loaded
## cell voltage below 3.6 V is shown amber, below 3.4 V red with a LAND NOW warning.
const CELL_CAUTION_V := 3.6
const CELL_LAND_V := 3.4
const OSD_TEXT := Paint.TEXT
const OSD_OUTLINE := Paint.OUTLINE
const OSD_DANGER := Paint.DANGER
const OSD_ARMED := Paint.ARMED
const OSD_CAUTION := Paint.CAUTION
## Seconds the centre ARMED notice stays after arming (a flight controller's arm confirmation).
const ARMED_NOTICE_S := 1.5
## Sidebar placement (logical px at 1080p): distance of each bar from the centre and its half height.
const SIDEBAR_X := 270.0
const SIDEBAR_HALF := 110.0
## Closer than this (m) the home arrow is hidden and only the distance shows.
const HOME_ARROW_MIN_M := 2.0
## A pitch-forward stick beyond this share (or a high throttle) dismisses the statistics screen.
const STATS_DISMISS_STICK := 0.5
## Analog style refresh period (s): a flight controller's character OSD draws at about 12 Hz.
const ANALOG_REFRESH_S := 1.0 / 12.0
## Edge margin of the OSD (logical px at 1080p, scaled with the UI text scale).
const MARGIN := 36.0
## Artificial horizon: half-length and centre gap in half-picture-height units, end ticks toward the ground in px.
## The wide gap keeps the craft symbol and the bottom-centre speed/height readout clear when the line passes them
## (on the pad with 40° uptilt the horizon sits near the bottom edge).
const HORIZON_HALF := 0.95
const HORIZON_GAP := 0.42
const HORIZON_TICK := 16.0
const THROTTLE_BAR := Vector2(16.0, 150.0)
## Half width of the heading tape (px at 1080p: ±60° of heading) and the fixed-place values' redraw period.
const COMPASS_HALF_WIDTH := 300.0
const SLOW_REDRAW_S := 1.0 / 30.0

var root_control: Control
var osd: Control
## DR-31d: the heading tape and the fixed-place values on their own canvas items (_redraw_layers).
var osd_compass: Control
var osd_slow: Control
var _compass_key := -1
## DR-31e: recorded tapes (canvas item RIDs: compass, compass_clip, left, left_clip, right, right_clip) and the
## screen size and UI scale they were recorded for.
var _tapes := {}
var _tape_key := Vector3.ZERO
## Last visibility and offset sent to each tape RID (unchanged values send nothing).
var _tape_state := {}
var _slow_due := 0.0
## Elements of the active layout as a set (shows() runs dozens of times per frame).
var _shown := {}
var _shared_readout := false
var _warning_cycle: Osd.WarningCycle
var _quad_page := Profiles.QuadPage.LEGACY
var _critical_active := false
var _clock_s := -1.0
var _rearmed := false
var _arm_panel_cached := false
var last_flight_s := NAN
var _shared_units := "metric"
## _tr() results by source string for the current locale (cleared when the language changes).
var _tr_cache := {}
## The controls the help currently describes (set_controls_help; audit A18).
var _controls_help := {}
## Audit A17: the shown OSD configuration differs from the saved one (the last save failed).
var osd_unsaved := false
var tag: Label
var fixture_label: Label
var mode_label: Label
var arm_label: Label
var timer_label: Label
var race_label: Label
## The race countdown seconds and GO, large in the upper centre (a pilot reads it at a glance, like a start light).
var countdown_label: Label
var battery_label: Label
var throttle_label: Label
var warning_label: Label
## Post-flight statistics screen (centre, after a disarm).
var stats_panel: PanelContainer
## DR-37/40: the race results card (centre, after a finish or an abort until the next start or pad reset): title, medal,
## times against the pilot's best, the next medal target and how to race again.
var race_card: PanelContainer
var race_card_title: Label
var race_card_body: Label
## DR-40: under the Course button, the prepared course's best total and medal or its first target.
var race_note: Label
## {best_total_s, best_lap_s, medal, targets {gold, silver, bronze}} of the prepared course (set_race_info).
var _race_info := {}
## The last terminal attempt (show_race_result): the record-book summary plus the result record.
var _race_result := {}
var stats_label: Label
## DR-31c: the pause menu's "OSD settings" button and the panel it opens beside the menu (layout_button and
## units_button are the panel's).
var osd_button: Button
var settings_panel: PanelContainer
var layout_button: Button
var units_button: Button
## Elements of the active layout (osd_config), cached for shows().
var _elements: Array = []
var gforce := Osd.GForce.new()
## Pack capacity of the configuration (mAh; 0 = unknown: no remaining-time estimate) and the craft name element.
var capacity_mah := 0.0
var craft_name := ""
var _ever_armed := false
var _stats_since := -1.0
var _stats_sticks_seen_low := false
## Analog style: the next wall-clock second the character OSD refreshes (12 Hz like a flight controller).
var _next_refresh := 0.0
## DR-28 course choice (hidden on a field with fewer than two courses); the activity cycles it ("course" action).
var course_button: Button
var _course_name := ""
## {layout, units} (osd_model.gd); saved to `prefs_path` when it is set (the interactive route only).
var osd_config := Osd.DEFAULTS.duplicate()
var prefs_path := ""
var stats := Osd.Stats.new()
## Both displays share the same accepted arm position. The legacy planar
## readout uses north/east, while conformal projection uses the full 3D point.
var home_world := Vector3.INF
var home: Vector2:
	get:
		return Vector2(-home_world.z, home_world.x) if home_world.is_finite() else Vector2.INF
var _motor_tick := -1
var _was_armed := false
var _arm_clock_s := 0.0
var _armed_notice_until := -1.0
var _stats_ready := false
var _racing := false
var hint_label: Label
var message: Label
var help_panel: PanelContainer
var help: Label
var menu: PanelContainer
var menu_title: Label
var menu_variant: Label
var menu_reason: Label
var camera_settings_available := false
var camera_settings_button: Button
var resume_button: Button
var restart_button: Button
var limit_button: Button
var limit_note: Label
var home_button: Button
## Variant shown in the menu and help (the OSD tag stays short).
var variant_text := ""
## Pack cells of the configuration (0 = no per-cell display).
var cells := 0
var _message_until := 0.0
var _rate_reset_resume := false
var _terminal := ""
## Throttle limit {active: the flight's, pending: the next prepare's}.
var _limit := {active = 1.0, pending = 1.0}
## DR-19c: the crash law of the prepared flight and the one the next Restart on pad applies ("graded" or "strict").
var _crash_model := {active = "graded", pending = "graded"}
var crash_button: Button
## Last drawn OSD geometry state (horizon, throttle) for the draw callback.
var _draw_state := {}
## Colours last applied per label: a theme override notifies a theme change (text re-layout), so it is set only when
## the colour actually changes, not on every frame.
var _label_colors := {}


func _ready() -> void:
	layer = 10
	root_control = Control.new()
	root_control.name = "MultirotorHud"
	root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.theme = UiTheme.build()
	add_child(root_control)
	var s := UiTheme.text_scale
	osd = Control.new()
	osd.name = "OsdGraphics"
	osd.set_anchors_preset(Control.PRESET_FULL_RECT)
	osd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	osd.draw.connect(_draw_osd)
	root_control.add_child(osd)
	osd_compass = _layer("OsdCompass", _draw_compass)
	osd_slow = _layer("OsdValues", _draw_slow)
	var m := MARGIN * s
	tag = _label("ExperimentalTag", 15.0, Control.PRESET_CENTER_TOP, HORIZONTAL_ALIGNMENT_CENTER, Rect2(-300, m * 0.25, 600, 24 * s))
	tag.add_theme_color_override("font_color", Color(1.0, 0.78, 0.25))
	# The heading tape sits under the tag (top_band() .. +80 px); the fixture notice and the race line below it.
	fixture_label = _label("FixtureNotice", 18.0, Control.PRESET_CENTER_TOP, HORIZONTAL_ALIGNMENT_CENTER,
		Rect2(-300, top_band(s) + 84 * s, 600, 30 * s))
	fixture_label.add_theme_color_override("font_color", OSD_DANGER)
	fixture_label.visible = false
	# DR-26/32: local race line under the tape (countdown, lap and gate, lap clock, finish or abort).
	race_label = _label("Race", 30.0, Control.PRESET_CENTER_TOP, HORIZONTAL_ALIGNMENT_CENTER,
		Rect2(-520, top_band(s) + 112 * s, 1040, 44 * s))
	race_label.visible = false
	countdown_label = _label("Countdown", 110.0, Control.PRESET_CENTER, HORIZONTAL_ALIGNMENT_CENTER,
		Rect2(-300, -330 * s, 600, 150 * s))
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.visible = false
	mode_label = _label("FlightMode", 32.0, Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT, Rect2(m, m * 0.6, 700, 44))
	arm_label = _label("ArmState", 22.0, Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT, Rect2(m, m * 0.6 + 44 * s, 760, 34))
	timer_label = _label("Timer", 32.0, Control.PRESET_TOP_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT, Rect2(-m - 300, m * 0.6, 300, 44))
	# The battery text leaves room on its left for the drawn gauge.
	battery_label = _label("Battery", 24.0, Control.PRESET_BOTTOM_LEFT, HORIZONTAL_ALIGNMENT_LEFT,
		Rect2(m + 36 * s, -m - 100 * s, 620, 100 * s))
	battery_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var bar_w := (THROTTLE_BAR.x + 14.0) * s
	throttle_label = _label("Throttle", 24.0, Control.PRESET_BOTTOM_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT,
		Rect2(-m - bar_w - 300, -m - 70 * s, 300, 70 * s))
	throttle_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	warning_label = _label("Warning", 40.0, Control.PRESET_CENTER, HORIZONTAL_ALIGNMENT_CENTER,
		Rect2(-360, 64 * s, 720, 56 * s))
	warning_label.add_theme_color_override("font_color", OSD_DANGER)
	_build_stats(s)
	_build_race_card(s)
	hint_label = _label("Hint", 26.0, Control.PRESET_CENTER_BOTTOM, HORIZONTAL_ALIGNMENT_CENTER,
		Rect2(-560, -m - 150 * s, 1120, 96 * s))
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	message = _label("Message", 22.0, Control.PRESET_CENTER_BOTTOM, HORIZONTAL_ALIGNMENT_CENTER,
		Rect2(-560, -m - 200 * s, 1120, 44 * s))
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	help_panel = PanelContainer.new()
	help_panel.name = "HelpPanel"
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_panel.offset_right = -m
	help_panel.offset_top = m * 0.6 + 56 * s
	help_panel.visible = false
	root_control.add_child(help_panel)
	help = Label.new()
	help.name = "Help"
	help.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 560 * s
	help.add_theme_font_size_override("font_size", int(round(17.0 * s)))
	help_panel.add_child(help)
	_build_menu(s)
	_update_texts()


## A full-screen OSD canvas item drawn by `callback` (osd_compass, osd_slow).
func _layer(node_name: String, callback: Callable) -> Control:
	var layer_control := Control.new()
	layer_control.name = node_name
	layer_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer_control.draw.connect(callback)
	root_control.add_child(layer_control)
	return layer_control


## An OSD text: white with a dark outline so it reads against bright sky and dark ground alike.
func _label(node_name: String, font_size: float, preset: int, align: int, box: Rect2) -> Label:
	var s := UiTheme.text_scale
	var label := Label.new()
	label.name = node_name
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Paint.font())
	label.add_theme_font_size_override("font_size", int(round(font_size * s)))
	label.add_theme_color_override("font_color", OSD_TEXT)
	label.add_theme_color_override("font_outline_color", OSD_OUTLINE)
	label.add_theme_constant_override("outline_size", maxi(4, int(round(font_size * s * 0.22))))
	label.horizontal_alignment = align
	label.set_anchors_preset(preset)
	label.offset_left = box.position.x
	label.offset_top = box.position.y
	label.offset_right = box.position.x + box.size.x
	label.offset_bottom = box.position.y + box.size.y
	root_control.add_child(label)
	return label


## Top of the heading tape (px): just under the EXPERIMENTAL tag.
static func top_band(s: float) -> float:
	return MARGIN * s * 0.25 + 26.0 * s


## The post-flight statistics screen: a translucent goggle-style panel in the centre with monospaced rows.
func _build_stats(s: float) -> void:
	stats_panel = PanelContainer.new()
	stats_panel.name = "FlightStats"
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.set_anchors_preset(Control.PRESET_CENTER)
	stats_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stats_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.72)
	style.border_color = Color(1.0, 1.0, 1.0, 0.75)
	style.set_border_width_all(maxi(1, int(round(1.5 * s))))
	style.set_corner_radius_all(int(round(4.0 * s)))
	style.set_content_margin_all(18.0 * s)
	stats_panel.add_theme_stylebox_override("panel", style)
	stats_panel.visible = false
	root_control.add_child(stats_panel)
	stats_label = Label.new()
	stats_label.name = "Stats"
	stats_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	stats_label.add_theme_font_override("font", Paint.font())
	stats_label.add_theme_font_size_override("font_size", int(round(21.0 * s)))
	stats_label.add_theme_color_override("font_color", OSD_TEXT)
	stats_label.add_theme_color_override("font_outline_color", OSD_OUTLINE)
	stats_label.add_theme_constant_override("outline_size", maxi(3, int(round(4.0 * s))))
	stats_panel.add_child(stats_label)


## DR-37/40: the race results card, the statistics screen's goggle style: a large title line (coloured by the medal)
## and monospaced rows.
func _build_race_card(s: float) -> void:
	race_card = PanelContainer.new()
	race_card.name = "RaceResults"
	race_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	race_card.set_anchors_preset(Control.PRESET_CENTER)
	race_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	race_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	# Over the OSD layers (the crosshair and horizon cross the centre) on a darker panel than the statistics.
	var style := (stats_panel.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	style.bg_color.a = 0.94
	race_card.add_theme_stylebox_override("panel", style)
	race_card.z_index = 10
	race_card.visible = false
	root_control.add_child(race_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(round(10.0 * s)))
	race_card.add_child(box)
	for index in 2:
		var label := Label.new()
		label.name = "RaceTitle" if index == 0 else "RaceBody"
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if index == 0 else HORIZONTAL_ALIGNMENT_LEFT
		label.add_theme_font_override("font", Paint.font())
		label.add_theme_font_size_override("font_size", int(round((40.0 if index == 0 else 21.0) * s)))
		label.add_theme_color_override("font_color", OSD_TEXT)
		label.add_theme_color_override("font_outline_color", OSD_OUTLINE)
		label.add_theme_constant_override("outline_size", maxi(3, int(round(4.0 * s))))
		box.add_child(label)
		if index == 0:
			race_card_title = label
		else:
			race_card_body = label


## Medal colours of the results card and the menu note.
const MEDAL_COLORS := {"gold": Color(1.0, 0.82, 0.25), "silver": Color(0.84, 0.88, 0.94), "bronze": Color(0.9, 0.58, 0.32)}
const MEDAL_NAMES := {"gold": "Gold", "silver": "Silver", "bronze": "Bronze"}


## The prepared course's record-book facts: {best_total_s, best_lap_s, medal, targets {gold, silver, bronze}} ({} in
## free flight). Shown under the Course button and on the race line.
func set_race_info(info: Dictionary) -> void:
	_race_info = info.duplicate(true)
	_update_race_note()


## The last terminal attempt: the record book's summary (race_records.gd apply()) merged with the result record. The
## card shows while the race telemetry stays FINISHED or ABORTED.
func show_race_result(summary: Dictionary) -> void:
	_race_result = summary.duplicate(true)
	_refresh_race_card()


func _update_race_note() -> void:
	if race_note == null:
		return
	race_note.visible = not _race_info.is_empty() and not _course_name.is_empty()
	var best := float(_race_info.get("best_total_s", 0.0))
	var goals: Dictionary = _race_info.get("targets", {})
	if best > 0.0:
		var medal := str(_race_info.get("medal", ""))
		race_note.text = _tr("Best %s") % format_lap(best) + ("   " + _tr(MEDAL_NAMES[medal]) if MEDAL_NAMES.has(medal) else "")
		for next: String in ["bronze", "silver", "gold"]:
			if goals.has(next) and ["", "bronze", "silver", "gold"].find(next) > ["", "bronze", "silver", "gold"].find(medal):
				race_note.text += "   " + _tr("%s target %s") % [_tr(MEDAL_NAMES[next]), format_lap(float(goals[next]))]
				break
	elif goals.has("bronze"):
		race_note.text = _tr("No finish yet. Bronze target %s") % format_lap(float(goals.bronze))
	else:
		race_note.text = ""


## The card's title and rows for the last attempt ("" title: nothing to show).
func race_card_text() -> Dictionary:
	if _race_result.is_empty():
		return {title = "", body = "", medal = ""}
	var rows := PackedStringArray()
	var title: String
	var medal := str(_race_result.get("medal", ""))
	var laps: Array = _race_result.get("laps", [])
	if bool(_race_result.get("finished", false)):
		var previous := float(_race_result.get("previous_total_s", 0.0))
		var total := float(_race_result.get("total_s", 0.0))
		if bool(_race_result.get("new_best_total", false)):
			title = _tr("NEW RECORD!") if previous > 0.0 else _tr("FIRST FINISH!")
		else:
			title = _tr("FINISHED")
		rows.append(_tr("Total %s") % format_lap(total))
		if previous > 0.0:
			var delta := total - previous
			rows.append(_tr("Previous best %s (%s)") % [format_lap(previous), ("+" if delta >= 0.0 else "-") + format_lap(absf(delta))])
		if MEDAL_NAMES.has(medal):
			rows.append(_tr("Medal: %s") % _tr(MEDAL_NAMES[medal]).to_upper())
	else:
		title = _tr("ATTEMPT OVER")
		rows.append(_tr(abort_reason_text(str(_race_result.get("reason", "")))))
	for i in laps.size():
		var mark := "  < " + _tr("best lap") if i == int(_race_result.get("best_lap_index", -1)) and laps.size() > 1 else ""
		rows.append(_tr("Lap %d  %s") % [i + 1, format_lap(float((laps[i] as Dictionary).get("duration_s", 0.0)))] + mark)
	var next: Dictionary = _race_result.get("next_medal", {})
	if not next.is_empty():
		rows.append(_tr("%s target %s") % [_tr(MEDAL_NAMES.get(str(next.medal), "")), format_lap(float(next.total_s))])
	elif bool(_race_result.get("finished", false)) and medal == "gold":
		rows.append(_tr("Top medal: beat your best time"))
	rows.append("")
	rows.append(_tr("G: race again   R: back to the pad"))
	return {title = title, body = "\n".join(rows), medal = medal}


## Why an attempt ended, for the card (source strings: translated by the caller).
static func abort_reason_text(reason: String) -> String:
	match reason:
		"crash":
			return "Crashed: the attempt ends."
		"pack_depleted":
			return "Battery empty: the attempt ends."
		"cancelled":
			return "Race cancelled (G)."
	return "The attempt ended."


func _refresh_race_card() -> void:
	if race_card == null:
		return
	var text := race_card_text()
	race_card_title.text = str(text.title)
	race_card_body.text = str(text.body)
	_set_color(race_card_title, MEDAL_COLORS.get(str(text.medal), OSD_TEXT))


## The statistics screen text like a flight controller's: a "--- … ---" title, then label : value rows with the colons
## aligned (labels translated and upper case, values in OSD units) and how to leave it.
func stats_text() -> String:
	var rows: Array = stats.rows(str(osd_config.units) if _quad_page == Profiles.QuadPage.LEGACY else _shared_units, cells)
	var width := 0
	for row: Array in rows:
		width = maxi(width, _tr(str(row[0])).to_upper().length())
	var lines := PackedStringArray(["--- %s ---" % _tr("FLIGHT STATISTICS"), ""])
	for row: Array in rows:
		lines.append(_tr(str(row[0])).to_upper().rpad(width + 1, " ") + ": " + str(row[1]))
	lines.append("")
	lines.append(_tr("Throttle or pitch forward to close"))
	return "\n".join(lines)


func _build_menu(s: float) -> void:
	menu = PanelContainer.new()
	menu.name = "PauseMenu"
	menu.set_anchors_preset(Control.PRESET_CENTER)
	# Grow from the centre anchor in both directions so the panel is truly centred at any size.
	menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	menu.custom_minimum_size = Vector2(580 * s, 0)
	root_control.add_child(menu)
	var box := VBoxContainer.new()
	box.name = "Items"
	box.add_theme_constant_override("separation", 8)
	menu.add_child(box)
	menu_title = Label.new()
	menu_title.name = "Title"
	menu_title.text = Catalog.DISPLAY_NAME
	menu_title.add_theme_font_size_override("font_size", int(round(26.0 * s)))
	box.add_child(menu_title)
	menu_variant = Label.new()
	menu_variant.name = "Variant"
	menu_variant.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	menu_variant.add_theme_font_size_override("font_size", int(round(16.0 * s)))
	menu_variant.add_theme_color_override("font_color", UiTheme.TEXT_2)
	box.add_child(menu_variant)
	menu_reason = Label.new()
	menu_reason.name = "Reason"
	menu_reason.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	menu_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_reason.custom_minimum_size.x = 540 * s
	box.add_child(menu_reason)
	resume_button = _button(box, "Resume flight", "resume")
	resume_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	restart_button = _button(box, "Restart on pad", "restart")
	limit_button = _button(box, "", "throttle_limit")
	limit_button.name = "ThrottleLimit"
	limit_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	limit_note = Label.new()
	limit_note.name = "LimitNote"
	limit_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	limit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	limit_note.add_theme_font_size_override("font_size", int(round(17.0 * s)))
	limit_note.add_theme_color_override("font_color", UiTheme.CAUTION)
	limit_note.visible = false
	box.add_child(limit_note)
	crash_button = _button(box, "", "crash_model")
	crash_button.name = "CrashModel"
	crash_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var settings_buttons: Container = box
	if camera_settings_available:
		settings_buttons = HBoxContainer.new()
		box.add_child(settings_buttons)
	osd_button = _local_button(settings_buttons, "OsdSettingsButton", toggle_osd_settings)
	if camera_settings_available:
		camera_settings_button = _button(settings_buttons, "Camera settings", "camera_settings")
		camera_settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		osd_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	course_button = _button(box, "", "course")
	course_button.name = "Course"
	course_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	course_button.visible = false
	race_note = Label.new()
	race_note.name = "RaceNote"
	race_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	race_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	race_note.add_theme_font_size_override("font_size", int(round(17.0 * s)))
	race_note.add_theme_color_override("font_color", UiTheme.TEXT_2)
	race_note.visible = false
	box.add_child(race_note)
	_button(box, "Controls help", "help")
	home_button = _button(box, "Back to Home", "home")
	# The OSD settings open to the right of the menu (the menu stays, so pausing and resuming work as before).
	settings_panel = SettingsPanel.new()
	settings_panel.build(s)
	settings_panel.grow_horizontal = Control.GROW_DIRECTION_END
	settings_panel.offset_left = 300.0 * s
	settings_panel.offset_right = 300.0 * s
	settings_panel.visible = false
	settings_panel.config_changed.connect(func(next: Dictionary) -> void:
		_apply_config(next, true)
		if osd_unsaved:
			flash(_tr(OSD_UNSAVED_TEXT), 4.0))
	settings_panel.closed.connect(func() -> void:
		settings_panel.visible = false
		osd_button.grab_focus())
	root_control.add_child(settings_panel)
	layout_button = settings_panel.layout_button
	units_button = settings_panel.units_button
	_elements = Osd.elements_of(osd_config)
	for element: String in _elements:
		_shown[element] = true


func _button(parent: Container, text: String, action: String) -> Button:
	var button := Button.new()
	button.text = text
	button.name = action.capitalize().replace(" ", "")
	button.custom_minimum_size.y = 44
	button.pressed.connect(func() -> void: action_requested.emit(action))
	parent.add_child(button)
	return button


## A menu button the HUD handles itself (OSD choices are presentation, not a flight action of the activity).
func _local_button(parent: Container, node_name: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.custom_minimum_size.y = 44
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


## Load the saved OSD choice from `path` and save later changes there ("" = in memory only).
func set_prefs_path(path: String) -> void:
	prefs_path = path
	_apply_config(Osd.load_config(path), false)


func shows(element: String) -> bool:
	return _shown.has(element) and (not _shared_readout or element in ["gate", "stats", "mode"])


## Keep the quad's pilot, race and postflight UI on its owning HUD. The optional
## onboard profile replaces the legacy instrument drawing without altering its config.
func set_shared_readout(active: bool, units := "metric", page := Profiles.QuadPage.LEGACY) -> void:
	var next_page := page if active else Profiles.QuadPage.LEGACY
	var next_units := units if units in Profiles.UNIT_SYSTEMS else "metric"
	if _quad_page != next_page or _shared_units != next_units:
		_quad_page = next_page
		_shared_units = next_units
		if _stats_ready:
			stats_label.text = stats_text()
		_next_refresh = 0.0
	if active != _shared_readout:
		_shared_readout = active
		_warning_cycle = Osd.WarningCycle.new() if active else null
		osd_compass.visible = not active
		osd_slow.visible = not active
		# Use the vacated heading-tape band for the shared warning line. The
		# centre stays available for countdown, results and postflight stats.
		var s := UiTheme.text_scale
		warning_label.set_anchors_preset(Control.PRESET_CENTER_TOP if active else Control.PRESET_CENTER)
		warning_label.offset_left = -360.0
		warning_label.offset_right = 360.0
		warning_label.offset_top = top_band(s) if active else 64.0 * s
		warning_label.offset_bottom = warning_label.offset_top + (40.0 if active else 56.0) * s
		warning_label.add_theme_font_size_override("font_size", roundi((24.0 if active else 40.0) * s))
		warning_label.add_theme_constant_override("outline_size", maxi(4, roundi((24.0 if active else 40.0) * s * 0.22)))
		_next_refresh = 0.0
		_redraw_layers(true)


## _tr() remembered per source string until the language changes (tr costs about 2 µs; the OSD asks every frame).
func _tr(source: String) -> String:
	var hit: Variant = _tr_cache.get(source)
	if hit == null:
		hit = tr(source)
		_tr_cache[source] = hit
	return hit


## Adopt an OSD configuration (validated), save it when asked and a path is set, and show it everywhere. Audit A17: a
## failed save keeps the change for this session and says so (osd_unsaved); every later change saves the whole
## configuration again, so a repaired storage takes the current choice. The direct route (no path) is in memory by design.
func _apply_config(next: Dictionary, save: bool) -> void:
	osd_config = Osd.sanitize(next)
	_elements = Osd.elements_of(osd_config)
	_shown = {}
	for element: String in _elements:
		_shown[element] = true
	if save and not prefs_path.is_empty():
		osd_unsaved = not Osd.save_config(prefs_path, osd_config)
	if settings_panel != null:
		settings_panel.show_config(osd_config)
	_next_refresh = 0.0
	_update_texts()
	_redraw_layers(true)


func cycle_layout() -> void:
	var next := osd_config.duplicate(true)
	next.layout = Osd.next_in(Osd.LAYOUTS, str(osd_config.layout))
	_apply_config(next, true)
	var shown := _tr("OSD layout: %s") % _tr(str(Osd.LAYOUT_NAMES[osd_config.layout]))
	flash(shown + "\n" + _tr(OSD_UNSAVED_TEXT) if osd_unsaved else shown, 4.0 if osd_unsaved else 1.5)


func cycle_units() -> void:
	var next := osd_config.duplicate(true)
	next.units = Osd.next_in(Osd.UNITS, str(osd_config.units))
	_apply_config(next, true)
	if osd_unsaved:
		flash(_tr(OSD_UNSAVED_TEXT), 4.0)


## Open or close the OSD settings beside the pause menu.
func toggle_osd_settings() -> void:
	settings_panel.visible = not settings_panel.visible and menu_visible
	if settings_panel.visible:
		_place_settings()
		settings_panel.layout_button.grab_focus()


## Beside the menu when the screen has room (1080p at the default scale); otherwise centred over it, inside the
## screen (larger UI scales, 720p).
func _place_settings() -> void:
	var view := root_control.size
	var width := settings_panel.get_combined_minimum_size().x
	var gap := 16.0 * UiTheme.text_scale
	var beside := menu.get_global_rect().end.x + gap
	settings_panel.grow_horizontal = Control.GROW_DIRECTION_END
	var left := beside if beside + width <= view.x - gap else maxf(gap, 0.5 * (view.x - width))
	settings_panel.offset_left = left - 0.5 * view.x
	settings_panel.offset_right = settings_panel.offset_left


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_O:
		cycle_layout()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_ESCAPE and settings_panel.visible:
		# Esc backs out of the OSD settings to the pause menu (it resumes the flight only from the menu itself).
		settings_panel.visible = false
		osd_button.grab_focus()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_tapes()
	if what == NOTIFICATION_TRANSLATION_CHANGED and help != null:
		_tr_cache.clear()
		_arm_panel_cached = false
		_update_texts()


## The active source's controls for the help (bindings from the activity: source, axes, arm_button, arm_aux,
## arm_control, mode_button, mode_switch, mode_control). Updates the help only when they change.
func set_controls_help(bindings: Dictionary) -> void:
	var key := {}
	for field: String in ["source", "axes", "arm_button", "arm_aux", "arm_control", "mode_button", "mode_switch",
			"mode_control", "pause_button", "restart_control", "turtle", "turtle_button"]:
		key[field] = bindings.get(field)
	if key == _controls_help:
		return
	_controls_help = key
	if help != null:
		_update_texts()


## Translated controls lines for `bindings` (see set_controls_help); the keyboard and an unknown source keep the
## Mode 2 keyboard layout. A switch-bound arm or mode names that switch only: its key and button toggles are off.
func controls_help_lines(bindings: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var source := str(bindings.get("source", "keyboard"))
	match source:
		"gamepad":
			var axes: Dictionary = bindings.get("axes", {}) if typeof(bindings.get("axes")) == TYPE_DICTIONARY else {}
			lines.append(_tr("FPV QUAD CONTROLS (gamepad)"))
			lines.append(_tr("Throttle: %s (keyboard W/S)") % _axis_text(axes.get("throttle", -1)))
			lines.append(_tr("Yaw: %s (keyboard A/D)") % _axis_text(axes.get("yaw", -1)))
			lines.append(_tr("Roll: %s (keyboard Left/Right arrows)") % _axis_text(axes.get("roll", -1)))
			lines.append(_tr("Pitch: %s, forward = nose down (keyboard Up/Down arrows)") % _axis_text(axes.get("pitch", -1)))
		"radio":
			lines.append(_tr("FPV QUAD CONTROLS (radio)"))
			lines.append(_tr("Sticks: throttle, yaw, roll and pitch as calibrated for your radio in Controls."))
		_:
			for line: String in KEYBOARD_HELP:
				lines.append(_tr(line))
	var arm_aux := str(bindings.get("arm_aux", ""))
	if arm_aux == "arm":
		lines.append(_tr("Arm or disarm: the Arm switch (%s). Arm with the throttle low.") % str(bindings.get("arm_control", "")))
	elif arm_aux == "gear":
		lines.append(_tr("Arm or disarm: the radio switch set as Landing gear (%s). Arm with the throttle low.") \
			% str(bindings.get("arm_control", "")))
	elif not str(bindings.get("arm_button", "")).is_empty():
		lines.append(_tr("Arm or disarm: E or gamepad LB. Arm with the throttle low."))
	else:
		lines.append(_tr("Arm or disarm: E. Arm with the throttle low."))
	if bindings.get("mode_switch") == true:
		lines.append(_tr("Flight mode: the Flight mode switch (%s), OFF Angle, ON Acro.") % str(bindings.get("mode_control", "")))
	elif not str(bindings.get("mode_button", "")).is_empty():
		lines.append(_tr("Flight mode Acro/Angle: M or gamepad RB. Acro on a radio, Angle on a gamepad or keyboard at start."))
	else:
		lines.append(_tr("Flight mode Acro/Angle: M. Acro on a radio, Angle on a gamepad or keyboard at start."))
	var restart := str(bindings.get("restart_control", "")) if bindings.get("restart_control") != null else ""
	if not restart.is_empty():
		lines.append(_tr("Restart on the pad: R or %s on the controller.") % restart)
	lines.append(_tr("Turtle mode (flip over after a crash): %s while disarmed, arm and push the stick toward the side to flip to, then disarm to fly on.")
		% turtle_controls(bindings))
	return lines


## DR-19e: the turtle-mode toggle(s) of the active source ("F", or "F / Y" with a gamepad).
static func turtle_controls(bindings: Dictionary) -> String:
	var key := str(bindings.get("turtle", "F")) if bindings.get("turtle") != null else "F"
	var button := str(bindings.get("turtle_button", "")) if bindings.get("turtle_button") != null else ""
	return key if button.is_empty() else "%s / %s" % [key, button]


func _axis_text(axis: Variant) -> String:
	var index := int(axis) if typeof(axis) in [TYPE_INT, TYPE_FLOAT] else -1
	if index >= 0 and index < GAMEPAD_AXIS_NAMES.size():
		return _tr(str(GAMEPAD_AXIS_NAMES[index]))
	return _tr("axis %d") % index if index >= 0 else _tr("Unbound")


func _update_texts() -> void:
	var lines := controls_help_lines(_controls_help)
	for line: String in HELP_LINES:
		lines.append(_tr(line))
	if not variant_text.is_empty():
		lines.append(variant_text)
	help.text = "\n".join(lines)
	tag.text = _tr("EXPERIMENTAL")
	fixture_label.text = _tr("LAB FIXTURE VISUAL")
	menu_variant.text = variant_text
	if _terminal == "depleted_air":
		resume_button.text = _tr("Resume to watch the fall")
	else:
		resume_button.text = _tr("Resume with throttle reset to zero") if _rate_reset_resume else _tr("Resume flight")
	limit_button.text = _tr("Throttle limit: %d%%") % int(round(100.0 * float(_limit.pending)))
	limit_note.text = _tr("Throttle limit %d%% applies after Restart on pad.") % int(round(100.0 * float(_limit.pending)))
	limit_note.visible = absf(float(_limit.pending) - float(_limit.active)) > 1.0e-6
	if crash_button != null:
		crash_button.text = _tr("Crashes: graded (impacts can damage props)") if str(_crash_model.pending) == "graded" 			else _tr("Crashes: every crash ends the flight")
		if str(_crash_model.pending) != str(_crash_model.active):
			limit_note.text = (limit_note.text + "\n" if limit_note.visible else "") + _tr("The crash setting applies after Restart on pad.")
			limit_note.visible = true
	osd_button.text = _tr("OSD settings")
	course_button.text = _tr("Course: %s") % _tr(_course_name)
	_update_race_note()
	_refresh_race_card()
	if _stats_ready:
		stats_label.text = stats_text()


## The prepared course's name and whether the field offers another one (the Course button cycles them).
func set_course(course_name: String, choice: bool) -> void:
	_course_name = course_name
	course_button.visible = choice and not course_name.is_empty()
	_update_texts()
	_update_race_note()


## The vehicle and variant id, shown in the menu and the help (the OSD tag stays short).
func set_variant(text: String) -> void:
	variant_text = text
	craft_name = Catalog.DISPLAY_NAME.to_upper()
	_update_texts()


func set_fixture(shown: bool) -> void:
	fixture_label.visible = shown


func toggle_help() -> void:
	help_panel.visible = not help_panel.visible


## DR-19c: active: the prepared flight's crash law; pending: the one the next Restart on pad uses.
func set_crash_model(active: String, pending: String) -> void:
	_crash_model = {active = active, pending = pending}
	_update_texts()


## active: the prepared flight's throttle limit; pending: the value the next prepare (Restart on pad) uses.
func set_throttle_limit(active: float, pending: float) -> void:
	_limit = {active = active, pending = pending}
	_update_texts()


var menu_visible: bool:
	get:
		return menu != null and menu.visible


## reason: already-translated text. rate_reset: the resume action zeroes a centred-stick throttle first.
## terminal: "" (resumable flight), "crash" or "depleted_ground" (only a restart helps) or "depleted_air" (restart is
## the default; resuming only watches the unpowered fall).
func show_menu(reason: String, can_resume: bool, rate_reset: bool = false, terminal: String = "") -> void:
	_rate_reset_resume = rate_reset
	_terminal = terminal
	_update_texts()
	menu.visible = true
	set_menu_reason(reason)
	var box := resume_button.get_parent()
	var resumable := can_resume and terminal in ["", "depleted_air"]
	resume_button.visible = terminal == "" or terminal == "depleted_air"
	resume_button.disabled = not resumable
	# After a crash or depletion the restart comes first and is focused; otherwise resume leads.
	if terminal != "" and restart_button.get_index() > resume_button.get_index():
		box.move_child(restart_button, resume_button.get_index())
	elif terminal == "" and resume_button.get_index() > restart_button.get_index():
		box.move_child(resume_button, restart_button.get_index())
	if visible:
		(resume_button if resumable and terminal == "" else restart_button).grab_focus.call_deferred()
	_refresh_visibility()


## The open menu's reason text, without moving focus (an update while the pilot uses the menu).
func set_menu_reason(reason: String) -> void:
	menu_reason.text = reason
	# DR-37: a menu over a finished or ended attempt (the crash aftermath) keeps its outcome and the way back.
	var outcome := race_card_text()
	if not str(outcome.title).is_empty():
		menu_reason.text = reason + "\n" + str(outcome.title) + "   " + _tr("G: race again   R: back to the pad")


func hide_menu() -> void:
	menu.visible = false
	settings_panel.visible = false
	var focus := root_control.get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	_refresh_visibility()


## The centre OSD texts would sit under the menu: the menu reason carries them while it is open. The lower-centre
## hint and flash stay when the menu leaves them clear (1080p), and hide where it would cover them (720p).
func _refresh_visibility(force := true) -> void:
	var open := menu_visible
	var menu_rect := menu.get_global_rect().grow(8.0)
	hint_label.visible = not open or (not menu_rect.intersects(_text_rect(hint_label)) and hint_label.text != menu_reason.text)
	message.visible = not open or not menu_rect.intersects(_text_rect(message))
	warning_label.visible = not open
	var arm_screen := _arm_screen_visible()
	if arm_screen and not _arm_panel_cached:
		stats_label.text = "%s\n%s  %s" % [_tr("Rearmed") if _rearmed else _tr("Armed"),
			_tr("Simulation time"), Osd.clock_text(_arm_clock_s)]
		_arm_panel_cached = true
		# The previous postflight table may have been much taller than this notice.
		stats_panel.set_anchors_and_offsets_preset.call_deferred(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	stats_panel.visible = arm_screen or _stats_visible()
	_redraw_layers(force)


## The part of a bottom-aligned label its text occupies.
static func _text_rect(label: Label) -> Rect2:
	var rect := label.get_global_rect()
	var lines := maxi(label.get_line_count(), 1) if not label.text.is_empty() else 0
	var height := minf(rect.size.y, float(lines) * (label.get_line_height() + 2.0))
	return Rect2(rect.position + Vector2(0.0, rect.size.y - height), Vector2(rect.size.x, height))


## text: already-translated.
func flash(text: String, seconds := 4.0) -> void:
	message.text = text
	_message_until = Time.get_ticks_msec() / 1000.0 + seconds


static func format_timer(seconds: float) -> String:
	var tenths := int(floor(maxf(seconds, 0.0) * 10.0))
	return "%02d:%02d.%d" % [tenths / 600, (tenths / 10) % 60, tenths % 10]


## Race clock as m:ss.cc (hundredths; crossing times are interpolated inside ticks).
static func format_lap(seconds: float) -> String:
	var hundredths := int(floor(maxf(seconds, 0.0) * 100.0))
	return "%d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]


## The race line from the session's race telemetry ("" in free flight without a course). facts: {armed, on_pad,
## arm_key} of the frame. On the pad it says what to do next (arm, then G; or G to return to the pad) with the course
## best; during the countdown what the start needs (armed, throttle low until GO); while racing the lap and gate with
## the lap clock and the best lap; after the attempt the finish total or why it ended (the results card has the rest).
func race_text(race: Variant, facts: Dictionary = {}) -> String:
	if typeof(race) != TYPE_DICTIONARY or race.is_empty():
		return ""
	var best_lap := float(_race_info.get("best_lap_s", 0.0))
	match str(race.get("phase", "")):
		"COUNTDOWN":
			if not bool(facts.get("armed", true)):
				return _tr("ARM NOW (%s)") % str(facts.get("arm_key", "E"))
			return _tr("THROTTLE LOW UNTIL GO")
		"RACING":
			var line: String = _tr("Lap %d/%d   Gate %d/%d   %s") % [mini(int(race.get("valid_laps", 0)) + 1, int(race.get("laps", []).size())),
				int(race.get("laps", []).size()), int(race.get("next_gate", 0)) + 1, int(race.get("gate_count", 0)),
				format_lap(float(race.get("elapsed_lap_s", 0.0)))]
			return line + ("   " + _tr("PB lap %s") % format_lap(best_lap) if best_lap > 0.0 else "")
		"FINISHED":
			return _tr("Finished in %s") % format_lap(float(race.get("elapsed_total_s", 0.0)))
		"ABORTED":
			return _tr("Race aborted")
	var hint: String
	if not bool(facts.get("on_pad", true)):
		hint = _tr("Race: press G to return to the pad")
	elif not bool(facts.get("armed", false)):
		hint = _tr("Race: arm (%s), then press G") % str(facts.get("arm_key", "E"))
	else:
		hint = _tr("Race: press G to start, throttle low until GO")
	var best := float(_race_info.get("best_total_s", 0.0))
	return hint + ("   " + _tr("PB %s") % format_lap(best) if best > 0.0 else "")


## Whether the quad sits on the ground (the race start hint is offered only there).
static func on_ground(t: Dictionary) -> bool:
	return float(t.get("altitude_agl_m", 0.0)) < 0.3 and float(t.get("speed_mps", 0.0)) < 0.5


## The large start count: the countdown second, then GO for the first second of the race; "" otherwise.
func countdown_text(race: Variant) -> String:
	match race_phase(race):
		"COUNTDOWN":
			return str(maxi(1, int(ceil(float((race as Dictionary).get("countdown_s_left", 0.0))))))
		"RACING":
			var r: Dictionary = race
			if int(r.get("valid_laps", 0)) == 0 and int(r.get("next_gate", 0)) == 0 and float(r.get("elapsed_lap_s", 0.0)) < 1.0:
				return _tr("GO")
	return ""


static func race_phase(race: Variant) -> String:
	return str((race as Dictionary).get("phase", "")) if typeof(race) == TYPE_DICTIONARY else ""


func _set_color(label: Label, color: Color) -> void:
	if _label_colors.get(label.name) == color:
		return
	_label_colors[label.name] = color
	label.add_theme_color_override("font_color", color)


## DR-19c: the weakest prop's health in telemetry (1 when the law reports none).
static func prop_health(t: Dictionary) -> float:
	var health: Variant = t.get("rotor_health", PackedFloat64Array())
	var weakest := 1.0
	if typeof(health) == TYPE_PACKED_FLOAT64_ARRAY:
		for value: float in health:
			weakest = minf(weakest, value)
	return weakest


## The arm line: MOTORS ARMED, or MOTORS DISARMED with the controller's reason when an arm request is being refused.
## A connected controller whose live sample is not ready (bindings from the activity: source, ready).
static func controller_not_ready(bindings: Dictionary) -> bool:
	return str(bindings.get("source", "keyboard")) != "keyboard" and not bool(bindings.get("ready", true))


## controller: a connected controller that is not ready yet (named instead of the arm block).
func arm_text(t: Dictionary, arm_requested: bool, controller := false) -> String:
	if bool(t.get("armed", false)):
		return _tr("MOTORS ARMED")
	var block := int(t.get("arm_block", FC.BLOCK_NONE))
	var reason := ""
	if bool(t.get("crashed", false)) or bool(t.get("depleted", false)) or block == FC.BLOCK_TERMINAL:
		reason = BLOCK_REASONS[FC.BLOCK_TERMINAL]
	elif controller:
		reason = NOT_READY_REASON
	elif block == FC.BLOCK_SOURCE or block == FC.BLOCK_THROTTLE:
		reason = BLOCK_REASONS[block]
	elif block == FC.BLOCK_SWITCH and arm_requested:
		reason = BLOCK_REASONS[block]
	return _tr("MOTORS DISARMED") if reason.is_empty() else "%s — %s" % [_tr("MOTORS DISARMED"), _tr(reason)]


## The next step for the pilot, in words, with the active source's binding (bindings: {arm, arm_switch,
## throttle_up}); "" while flying.
func hint_text(t: Dictionary, arm_requested: bool, bindings: Dictionary, crash_reason: String) -> String:
	if bool(t.get("crashed", false)) or not crash_reason.is_empty():
		return _tr("Crashed: %s. Press R to reset.") % (_tr(crash_reason) if not crash_reason.is_empty() else "—")
	if bool(t.get("depleted", false)):
		return _tr("The battery is depleted. Restart on the pad to fly again.")
	var arm := str(bindings.get("arm", "E"))
	var use_switch := bool(bindings.get("arm_switch", false))
	if not bool(t.get("armed", false)) and controller_not_ready(bindings):
		return _tr(NOT_READY_TEXT)
	if not bool(t.get("armed", false)):
		var block := int(t.get("arm_block", FC.BLOCK_NONE))
		if block == FC.BLOCK_SOURCE:
			if str(bindings.get("source", "keyboard")) != "keyboard":
				return _tr(NOT_READY_TEXT)
			return _tr("No controller: connect or check the controller.")
		if block == FC.BLOCK_THROTTLE:
			return _tr("Arming refused: lower the throttle fully, then arm again.")
		if block == FC.BLOCK_SWITCH and arm_requested:
			return _tr("Arming refused: set the arm switch OFF, then ON again.") if use_switch \
				else _tr("Arming refused: press %s to switch arming OFF, then press it again.") % arm
		return _tr("Set the arm switch ON to arm the motors (throttle low).") if use_switch \
			else _tr("Press %s to arm the motors (throttle low).") % arm
	if float(t.get("altitude_agl_m", 0.0)) < 0.15 and float(t.get("collective", 0.0)) < 0.03:
		var up := str(bindings.get("throttle_up", ""))
		return _tr("Armed. Raise the throttle gently to take off.") if up.is_empty() \
			else _tr("Armed. Hold %s briefly to add throttle; release it to hold the throttle.") % up
	return ""


## Average cell voltage colour: OSD_TEXT, OSD_CAUTION below CELL_CAUTION_V, OSD_DANGER below CELL_LAND_V.
static func cell_color(cell_v: float) -> Color:
	if cell_v < CELL_LAND_V:
		return OSD_DANGER
	return OSD_CAUTION if cell_v < CELL_CAUTION_V else OSD_TEXT


## t: session telemetry (evaluated once this frame). osd_state: {camera, tilt_deg, hfov_deg, vfov_deg, aspect,
## attitude (the frame's interpolated [w, x, y, z]), body (the drawn rigid-body state), accepted (the accepted tick's
## state, for the G value), tick_dt, sticks (the input's raw sticks), stick_policy, gate (render-space centre of the
## next race gate), gate_number, flight_s, arm_requested, crash_reason, pilot_mode (-1 = the flight's), bindings,
## throttle_limit}. Every key is optional: an element without its source is not drawn.
func update(t: Dictionary, osd_state: Dictionary) -> void:
	if t.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var accepted: Variant = osd_state.get("accepted")
	if typeof(accepted) == TYPE_PACKED_FLOAT64_ARRAY:
		gforce.sample(int(t.get("tick", 0)), accepted, float(osd_state.get("tick_dt", 1.0 / 240.0)))
	var armed := bool(t.get("armed", false))
	var flight_s := float(osd_state.get("flight_s", 0.0))
	var body: Variant = osd_state.get("body")
	var flight := Osd.flight_values(body) if typeof(body) == TYPE_PACKED_FLOAT64_ARRAY else {}
	var sticks: Variant = osd_state.get("sticks")
	_clock_s = float(t.get("time_s", flight_s))
	_sample_stats(t, flight, armed, _clock_s, sticks, str(osd_state.get("stick_policy", "")))
	# DR-37: the results card follows the race phase every frame (also between the analog OSD's refreshes); a new
	# start forgets the last attempt.
	var phase := race_phase(t.get("race", {}))
	if phase in ["COUNTDOWN", "RACING"] and not _race_result.is_empty():
		_race_result = {}
		_refresh_race_card()
	# Never over the picture in flight (a finish gate is crossed at speed): once landed or disarmed.
	var card: bool = not _race_result.is_empty() and phase in ["FINISHED", "ABORTED"] and not menu_visible \
		and (on_ground(t) or not armed)
	if race_card.visible != card:
		race_card.visible = card
		stats_panel.visible = _stats_visible()
	# Analog style: a flight controller's character OSD refreshes at about 12 Hz; frames in between keep the picture.
	if not _shared_readout and str(osd_config.style) == "analog" and _quad_page == Profiles.QuadPage.LEGACY:
		if now < _next_refresh:
			return
		_next_refresh = now + ANALOG_REFRESH_S
	var mode := int(osd_state.get("pilot_mode", -1))
	if mode < 0:
		mode = int(t.get("flight_mode", FC.FLIGHT_ACRO))
	# The four-letter mode names of Betaflight and INAV.
	mode_label.text = "TRTL" if mode == FC.FLIGHT_TURTLE else ("ANGL" if mode == FC.FLIGHT_ANGLE else "ACRO")
	mode_label.visible = shows("mode")
	var arm_requested := bool(osd_state.get("arm_requested", false))
	var bindings: Dictionary = osd_state.get("bindings", {})
	set_controls_help(bindings)
	arm_label.text = arm_text(t, arm_requested, controller_not_ready(bindings))
	_set_color(arm_label, _tone(Osd.INFO) if armed else _tone(Osd.WARNING))
	timer_label.text = format_timer(flight_s)
	timer_label.visible = shows("timer")
	var timer_alarm := flight_s >= Osd.TIMER_ALARM_S
	_set_color(timer_label, _tone(Osd.CRITICAL) if timer_alarm else OSD_TEXT)
	timer_label.modulate.a = 0.0 if timer_alarm and not Osd.blink_on(now) else 1.0
	var race_line := race_text(t.get("race", {}), {armed = armed, on_pad = bool(osd_state.get("race_on_pad", true)),
		arm_key = str(bindings.get("arm", "E"))})
	var big := countdown_text(t.get("race", {}))
	countdown_label.visible = not big.is_empty() and not menu_visible
	countdown_label.text = big
	if not race_line.is_empty() and not on_ground(t) and race_phase(t.get("race", {})) in ["", "IDLE", "READY"]:
		# The start hint is for the pad: in flight it would only clutter the top of the picture.
		race_line = ""
	race_label.visible = not race_line.is_empty()
	race_label.text = race_line
	_racing = race_phase(t.get("race", {})) in ["COUNTDOWN", "RACING"]
	var collective := clampf(float(t.get("collective", 0.0)), 0.0, 1.0)
	var limit := float(osd_state.get("throttle_limit", 1.0))
	var throttle_text := _tr("THR %d%%") % int(round(100.0 * collective))
	if limit < 1.0 - 1.0e-6:
		throttle_text += "\n" + _tr("LIMIT %d%%") % int(round(100.0 * limit))
	throttle_label.text = throttle_text
	throttle_label.visible = shows("throttle")
	var units := str(osd_config.units)
	var home_info := {}
	if not flight.is_empty() and home.is_finite():
		# Legacy HOME is bearing relative to vehicle heading. A pan of the
		# optical axis affects the horizon and projected gate, while HOME
		# continues to report steering direction relative to the nose.
		home_info = Osd.home_vector(float(flight.north), float(flight.east), float(flight.heading_deg), home)
	# Pack warnings are not layout: they follow the cells in every layout, Off included.
	var has_pack := bool(t.get("has_battery", false))
	var cell_v := float(t.bus_voltage_v) / float(cells) if has_pack and cells > 0 else INF
	var soc := clampf(float(t.get("soc", -1.0)), -1.0, 1.0) if has_pack else -1.0
	var amps := float(t.get("pack_current_a", 0.0))
	if has_pack and shows("battery"):
		var volts := float(t.bus_voltage_v)
		var lines := PackedStringArray()
		var first := "%d%%  " % int(round(100.0 * soc)) if soc >= 0.0 else ""
		if cells > 0:
			lines.append(first + "%.1f V  %s" % [volts, _tr("%.2f V/cell") % cell_v])
		else:
			lines.append(first + "%.1f V" % volts)
		if shows("battery_detail"):
			lines.append("%.1f A  %d mAh" % [amps, int(round(float(t.consumed_mah)))])
		var extra := PackedStringArray()
		if shows("power"):
			extra.append("%d W" % int(round(volts * amps)))
		if shows("efficiency") and not flight.is_empty():
			extra.append(Osd.efficiency_text(amps, float(flight.ground_mps), units))
		if not extra.is_empty():
			lines.append("  ".join(extra))
		battery_label.text = "\n".join(lines)
		var band := Osd.CRITICAL if cell_v < CELL_LAND_V else (Osd.WARNING if cell_v < CELL_CAUTION_V else Osd.NORMAL)
		_set_color(battery_label, _tone(band))
		battery_label.visible = true
	else:
		battery_label.text = ""
		battery_label.visible = false
	var crashed := bool(t.get("crashed", false)) or not str(osd_state.get("crash_reason", "")).is_empty()
	var armed_notice := now < _armed_notice_until
	if _shared_readout:
		armed_notice = _ever_armed and _was_armed and _clock_s >= _arm_clock_s and _clock_s < _arm_clock_s + ARMED_NOTICE_S
	var notice := Osd.warning({armed = armed, arm_requested = arm_requested, block = int(t.get("arm_block", FC.BLOCK_NONE)),
		not_ready = controller_not_ready(bindings), crashed = crashed, depleted = bool(t.get("depleted", false)),
		cell_v = cell_v, ever_armed = _ever_armed, armed_notice = armed_notice and _quad_page != Profiles.QuadPage.INAV, prop_health = prop_health(t)},
		_warning_cycle, _clock_s)
	var blink_clock := now
	if _warning_cycle != null:
		# A crash can pause the session while its HUD stays visible.
		blink_clock = 0.0 if bool(osd_state.get("paused", false)) else _warning_cycle.time_shown()
	_show_warning(notice, blink_clock,
		gforce.value if typeof(accepted) == TYPE_PACKED_FLOAT64_ARRAY and accepted.size() >= 10 else NAN,
		float(t.get("altitude_agl_m", NAN)) if armed else NAN)
	if bool(osd_state.get("upside_down", false)) and str(osd_state.get("crash_reason", "")).is_empty():
		# DR-19c/19e: a graded crash can leave the quad upside down on the ground: the crash flip first; R (or the
		# controller's restart) returns to the pad.
		hint_label.text = _tr("Upside down: turtle mode (%s), arm and push the stick to flip over, or R for the pad.") 			% turtle_controls(osd_state.get("bindings", {}))
	else:
		hint_label.text = hint_text(t, arm_requested, osd_state.get("bindings", {}), str(osd_state.get("crash_reason", "")))
	if now > _message_until:
		message.text = ""
	var horizon := {}
	var vfov_deg := float(osd_state.get("vfov_deg", 90.0))
	var fpv := str(osd_state.get("camera", "fpv")) == "fpv" and typeof(osd_state.get("attitude")) == TYPE_PACKED_FLOAT64_ARRAY
	var tilt_rad := deg_to_rad(float(osd_state.get("tilt_deg", 0.0)))
	var lens: Variant = osd_state.get("optical_basis")
	if fpv and (shows("horizon") or shows("crosshair")):
		var aspect := float(osd_state.get("aspect", 16.0 / 9.0))
		horizon = Cam.optical_horizon(lens, deg_to_rad(vfov_deg), aspect) if lens is Basis \
			else Cam.horizon_line(osd_state.attitude, tilt_rad, deg_to_rad(vfov_deg), aspect)
	var updown := ""
	if fpv:
		if lens is Basis:
			# The indicator enters a 25 degree cone around straight up or down.
			var forward_down: float = lens.z.y
			if absf(forward_down) >= cos(deg_to_rad(25.0)):
				updown = "D" if forward_down > 0.0 else "U"
		else:
			updown = Osd.updown(osd_state.attitude, tilt_rad)
	# Only a sample that carries the four sticks is drawn (the scripted pilot reports none).
	var has_sticks := typeof(sticks) == TYPE_DICTIONARY and (sticks as Dictionary).has_all(["roll", "pitch", "yaw", "throttle"])
	var rotors: Variant = t.get("rotor_speed_rad_s")
	var rpm_mean := 0.0
	if typeof(rotors) == TYPE_PACKED_FLOAT64_ARRAY and not (rotors as PackedFloat64Array).is_empty():
		for w: float in rotors:
			rpm_mean += absf(w)
		rpm_mean /= float((rotors as PackedFloat64Array).size())
	var gate: Variant = osd_state.get("gate")
	_draw_state = {horizon = horizon, throttle = collective, vfov_deg = vfov_deg, flight = flight, home = home_info,
		units = units, soc = soc, speed_mps = float(t.get("speed_mps", 0.0)), altitude_m = float(t.get("altitude_agl_m", 0.0)),
		commands = t.get("commands", PackedFloat64Array()), sticks = sticks if has_sticks else {},
		stick_policy = str(osd_state.get("stick_policy", "absolute")), armed = armed,
		g = gforce.value if typeof(accepted) == TYPE_PACKED_FLOAT64_ARRAY else NAN, rotor_rad_s = rpm_mean,
		on_s = float(t.get("time_s", 0.0)),
		remaining_s = Osd.remaining_s(soc, capacity_mah, stats.used_mah, stats.flight_s) if armed else -1.0,
		updown = updown,
		gate = gate if typeof(gate) == TYPE_VECTOR3 else null, gate_number = int(osd_state.get("gate_number", 0)),
		quad = Frames.ned_to_render([body[0], body[1], body[2]]) if typeof(body) == TYPE_PACKED_FLOAT64_ARRAY \
			and (body as PackedFloat64Array).size() >= 3 else null,
		blink = Osd.blink_on(now)}
	_refresh_visibility(false)


## A severity's colour in the configured style: HD goggles colour it, an analog character OSD is all white.
func _tone(severity: int) -> Color:
	return OSD_TEXT if str(osd_config.style) == "analog" else Paint.SEVERITY[severity]


## Audit: a pad restart starts a new flight, so the last flight's statistics leave the screen.
func dismiss_stats() -> void:
	_stats_ready = false


func reset_motor_observation() -> void:
	if _shared_readout:
		_warning_cycle = Osd.WarningCycle.new()
	_motor_tick = -1
	_clock_s = -1.0
	_rearmed = false
	_arm_panel_cached = false
	_critical_active = false
	last_flight_s = NAN
	_was_armed = false
	_ever_armed = false
	home_world = Vector3.INF
	_arm_clock_s = 0.0
	_armed_notice_until = -1.0
	_stats_ready = false
	stats.reset()
	gforce.reset()


## The first sample seeds the motor level. A restored, already-armed vehicle
## has no known arm position until a subsequent observed disarm/arm pair.
func observe_motor(tick: int, clock_s: float, armed: bool, state: PackedFloat64Array, sticks: Variant = null, policy := "") -> void:
	if tick < 0 or tick <= _motor_tick or not is_finite(clock_s) or clock_s < 0.0:
		return
	if _motor_tick >= 0 and tick != _motor_tick + 1:
		reset_motor_observation()
	var edge := _motor_tick >= 0 and armed != _was_armed
	_motor_tick = tick
	_was_armed = armed
	if not edge:
		return
	if armed:
		home_world = Vector3.INF
		if state.size() >= 3 and is_finite(state[0]) and is_finite(state[1]) and is_finite(state[2]):
			var point := Frames.ned_to_render([state[0], state[1], state[2]])
			if point.is_finite():
				home_world = point
		stats.reset()
		_stats_ready = false
		_rearmed = _ever_armed
		_arm_panel_cached = false
		_ever_armed = true
		_arm_clock_s = clock_s
		_armed_notice_until = Time.get_ticks_msec() / 1000.0 + ARMED_NOTICE_S
	elif stats.was_flight():
		last_flight_s = stats.flight_s
		_stats_ready = true
		_stats_since = clock_s
		_stats_sticks_seen_low = not stats_stick_high(sticks, policy)
		stats_label.text = stats_text()


## Readout estimates retain their displayed sample cadence. The accepted motor
## observer owns trip boundaries independently of these frames.
func _sample_stats(t: Dictionary, flight: Dictionary, armed: bool, clock_s: float, sticks: Variant, policy: String) -> void:
	if _stats_ready and not armed:
		# The timeout counts simulation seconds (a pause does not use it up); a pad restart rewinds the clock.
		if clock_s < _stats_since:
			_stats_since = clock_s
		var high := stats_stick_high(sticks, policy)
		if not high:
			_stats_sticks_seen_low = true
		elif _stats_sticks_seen_low:
			_stats_ready = false
		if clock_s - _stats_since > Osd.STATS_TIMEOUT_S:
			_stats_ready = false
	var position := Vector2(float(flight.north), float(flight.east)) if not flight.is_empty() else Vector2.INF
	if armed and _ever_armed:
		var home_m := position.distance_to(home) if position.is_finite() and home.is_finite() else INF
		stats.sample(t, position, home_m, cells, maxf(0.0, clock_s - _arm_clock_s), gforce.value)


## A throttle-high or pitch-forward stick (the sticks that leave Betaflight's statistics screen).
static func stats_stick_high(sticks: Variant, policy: String) -> bool:
	if typeof(sticks) != TYPE_DICTIONARY:
		return false
	var throttle := float((sticks as Dictionary).get("throttle", 0.0))
	var throttle_high := throttle > (0.5 if policy == "rate" else 0.75)
	return throttle_high or float((sticks as Dictionary).get("pitch", 0.0)) < -STATS_DISMISS_STICK


## The warning slot: one text by priority (osd_model.gd warning()), coloured by severity in the HD style and blinking
## at 2 Hz when the warning blinks. The statistics own the centre after a flight.
func _show_warning(warn: Dictionary, now: float, measured_g: float, armed_agl_m: float) -> void:
	var text := str(warn.text)
	var high_g := _shared_readout and is_finite(measured_g) and measured_g > Osd.GFORCE_ALARM
	var high_agl := _shared_readout and is_finite(armed_agl_m) and armed_agl_m > Osd.ALTITUDE_ALARM_M
	_critical_active = int(warn.severity) == Osd.CRITICAL or high_g or high_agl
	if _stats_visible() and (not _shared_readout or int(warn.severity) < Osd.WARNING):
		text = ""
	text = _tr("Armed").to_upper() if text == "ARMED" else _tr(text) if not text.is_empty() else ""
	var severity := int(warn.severity)
	var blink := bool(warn.blink)
	if high_g or high_agl:
		var alarms := PackedStringArray()
		if not text.is_empty():
			alarms.append(text)
		if high_g:
			alarms.append("%.2f G" % measured_g)
		if high_agl:
			alarms.append("AGL " + Osd.altitude_text(armed_agl_m, _shared_units))
		text = "  ·  ".join(alarms)
		severity = Osd.CRITICAL
		blink = false
	warning_label.text = text
	_set_color(warning_label, _tone(severity))
	warning_label.modulate.a = 0.0 if blink and not Osd.blink_on(now) else 1.0


## The statistics screen shows after a flight until the next arm, never over the menu, a start count or a race.
func _stats_visible() -> bool:
	if not _stats_ready or not _centre_available():
		return false
	match _quad_page:
		Profiles.QuadPage.INAV, Profiles.QuadPage.MANUAL_WITH_SUMMARY: return not _critical_active
		Profiles.QuadPage.MANUAL: return false
	return shows("stats")


func _centre_available() -> bool:
	return not menu_visible and not countdown_label.visible and not _racing and not race_card.visible


func _arm_screen_visible() -> bool:
	return _quad_page == Profiles.QuadPage.INAV and _was_armed and _ever_armed and not _critical_active \
		and _clock_s >= _arm_clock_s and _clock_s < _arm_clock_s + ARMED_NOTICE_S and _centre_available()


## The style's temporary page borrows the quad's own status/statistics panel.
func profile_panel_visible() -> bool:
	return _quad_page != Profiles.QuadPage.LEGACY and stats_panel.visible


## DR-31d: the OSD draws on three canvas items so each is re-recorded only as often as its content moves (a canvas
## item keeps its last drawing until it is queued again):
## - osd (every frame): what moves with the picture - horizon, ladder, crosshair, up/down, gate guide;
## - osd_compass: the boxed heading, when the whole degree changes (its tape is a recorded, moved RID: DR-31e);
## - osd_slow (SLOW_REDRAW_S, like a flight controller's OSD refresh): values at fixed places - readouts, battery,
##   timers, home, angles, G, motors, RPM, sticks, craft name, throttle bar.
## Measured per frame against the single-layer OSD (research/drone-racing/DR-31c, "DR-31d performance"): drawing
## Race 88-105 -> 22-37 µs, Freestyle 304-377 -> 171-304 µs, Full 503-756 -> 231-333 µs.
## DR-31e: the heading tape and the sidebar ticks are not redrawn at all while flying: they are recorded once
## (_ensure_tapes) and moved with one transform per frame (_place_tapes); only the boxed heading number is redrawn,
## when the whole degree changes.
func _redraw_layers(force: bool) -> void:
	if force:
		_compass_key = -1
		_slow_due = 0.0
	osd.queue_redraw()
	_place_tapes()
	if _shared_readout:
		return
	var flight: Dictionary = _draw_state.get("flight", {})
	var key := -2
	if shows("compass") and not flight.is_empty() and not menu_visible:
		key = posmod(int(round(float(flight.heading_deg))), 360)
	if key != _compass_key:
		_compass_key = key
		osd_compass.queue_redraw()
	var now := Time.get_ticks_msec() / 1000.0
	if now >= _slow_due:
		_slow_due = now + SLOW_REDRAW_S
		osd_slow.queue_redraw()


func _draw_compass() -> void:
	if _compass_key < 0:
		return
	var s := UiTheme.text_scale
	Paint.compass_box(osd_compass, osd_compass.size.x * 0.5, top_band(s) + 20.0 * s, _compass_key, s)


## Record the heading tape and the two sidebar strips into their own canvas item RIDs, under clipping parents: once,
## and again only when the screen size or the UI scale changes.
func _ensure_tapes() -> void:
	var size := osd.size
	var s := UiTheme.text_scale
	var key := Vector3(size.x, size.y, s)
	if size.x <= 0.0 or size.y <= 0.0 or key == _tape_key:
		return
	_tape_key = key
	var rs := RenderingServer
	if _tapes.is_empty():
		_tapes.compass_clip = rs.canvas_item_create()
		rs.canvas_item_set_parent(_tapes.compass_clip, osd_compass.get_canvas_item())
		_tapes.compass = rs.canvas_item_create()
		rs.canvas_item_set_parent(_tapes.compass, _tapes.compass_clip)
		for side: String in ["left", "right"]:
			_tapes[side + "_clip"] = rs.canvas_item_create()
			rs.canvas_item_set_parent(_tapes[side + "_clip"], osd.get_canvas_item())
			_tapes[side] = rs.canvas_item_create()
			rs.canvas_item_set_parent(_tapes[side], _tapes[side + "_clip"])
	for rid: RID in _tapes.values():
		rs.canvas_item_clear(rid)
	var half_width := COMPASS_HALF_WIDTH * s
	var top := top_band(s)
	rs.canvas_item_set_custom_rect(_tapes.compass_clip, true, Rect2(size.x * 0.5 - half_width, top - 4.0 * s,
		2.0 * half_width, 40.0 * s))
	rs.canvas_item_set_clip(_tapes.compass_clip, true)
	Paint.record_compass_tape(_tapes.compass, top + 20.0 * s, half_width / Paint.COMPASS_SPAN_DEG, s)
	var half := SIDEBAR_HALF * s
	var count := int(ceilf(half / (Paint.SIDEBAR_SPACING * s))) + 6
	for pair: Array in [["left", -1.0], ["right", 1.0]]:
		var x := size.x * 0.5 + float(pair[1]) * SIDEBAR_X * s
		var clip: RID = _tapes[pair[0] + "_clip"]
		rs.canvas_item_set_custom_rect(clip, true, Rect2(x - 40.0 * s, size.y * 0.5 - half, 80.0 * s, 2.0 * half))
		rs.canvas_item_set_clip(clip, true)
		Paint.record_sidebar_frame(clip, x, size.y * 0.5, half, float(pair[1]), s)
		Paint.record_sidebar_strip(_tapes[pair[0]], x, count, float(pair[1]), s)


## Show, hide and move the recorded tapes for this frame (a few RenderingServer calls, no drawing).
func _place_tapes() -> void:
	_ensure_tapes()
	if _tapes.is_empty():
		return
	var s := UiTheme.text_scale
	var flight: Dictionary = _draw_state.get("flight", {})
	var compass := shows("compass") and not flight.is_empty() and not menu_visible
	var sidebars := shows("sidebars") and not menu_visible
	_tape_visible("compass_clip", compass)
	_tape_visible("left_clip", sidebars)
	_tape_visible("right_clip", sidebars)
	if compass:
		var per_deg := COMPASS_HALF_WIDTH * s / Paint.COMPASS_SPAN_DEG
		_tape_offset("compass", Vector2(osd.size.x * 0.5 - fposmod(float(flight.heading_deg), 360.0) * per_deg, 0.0))
	if sidebars:
		# One tick per 5 km/h (mph) of speed and per metre (5 ft) of height; the ticks scroll with the value.
		var imperial := str(_draw_state.get("units", "metric")) == "imperial"
		var speed_ticks := float(_draw_state.get("speed_mps", 0.0)) * (Osd.MPS_TO_MPH if imperial else Osd.MPS_TO_KMH) / 5.0
		var alt_ticks := float(_draw_state.get("altitude_m", 0.0)) * (Osd.M_TO_FT / 5.0 if imperial else 1.0)
		var centre_y := osd.size.y * 0.5
		_tape_offset("left", Vector2(0.0, centre_y + Paint.sidebar_offset(speed_ticks, s)))
		_tape_offset("right", Vector2(0.0, centre_y + Paint.sidebar_offset(alt_ticks, s)))


## Change a tape's visibility or position on the rendering server only when it differs from the last frame.
func _tape_visible(name: String, shown: bool) -> void:
	if _tape_state.get(name) != shown:
		_tape_state[name] = shown
		RenderingServer.canvas_item_set_visible(_tapes[name], shown)


func _tape_offset(name: String, offset: Vector2) -> void:
	if _tape_state.get(name) != offset:
		_tape_state[name] = offset
		RenderingServer.canvas_item_set_transform(_tapes[name], Transform2D(0.0, offset))


func _free_tapes() -> void:
	for rid: RID in _tapes.values():
		RenderingServer.free_rid(rid)
	_tapes.clear()
	_tape_state.clear()


func _draw_slow() -> void:
	var ci := osd_slow
	var size := ci.size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var s := UiTheme.text_scale
	var centre := size * 0.5
	var m := MARGIN * s
	var units := str(_draw_state.get("units", "metric"))
	# Throttle bar (bottom right): the stick share of the limited range.
	if shows("throttle"):
		var bar := Rect2(Vector2(size.x - m - THROTTLE_BAR.x * s, size.y - m - THROTTLE_BAR.y * s), THROTTLE_BAR * s)
		ci.draw_rect(bar.grow(2.0), Color(0, 0, 0, 0.45), true)
		var fill := clampf(float(_draw_state.get("throttle", 0.0)), 0.0, 1.0)
		if fill > 0.0:
			ci.draw_rect(Rect2(bar.position + Vector2(0.0, bar.size.y * (1.0 - fill)), Vector2(bar.size.x, bar.size.y * fill)), OSD_TEXT, true)
		ci.draw_rect(bar, OSD_TEXT, false, 2.0)
	var commands: Variant = _draw_state.get("commands")
	if shows("motors") and typeof(commands) == TYPE_PACKED_FLOAT64_ARRAY and not (commands as PackedFloat64Array).is_empty():
		var bar_w := (THROTTLE_BAR.x + 14.0) * s
		var area := Rect2(Vector2(size.x - m - bar_w - 96.0 * s, size.y - m - 166.0 * s), Vector2(84.0 * s, 60.0 * s))
		Paint.motors(ci, area, commands, s)
	var rpm := float(_draw_state.get("rotor_rad_s", 0.0))
	if shows("rpm") and rpm > 0.0:
		var bar_w := (THROTTLE_BAR.x + 14.0) * s
		Paint.text(ci, Vector2(size.x - m - bar_w - 12.0 * s, size.y - m - 186.0 * s), "RPM " + Osd.rpm_text(rpm),
			int(round(20.0 * s)), OSD_TEXT, 1)
	var soc := float(_draw_state.get("soc", -1.0))
	if battery_label.visible and soc >= 0.0:
		var gauge := Rect2(Vector2(m, size.y - m - 62.0 * s), Vector2(24.0 * s, 58.0 * s))
		Paint.battery_icon(ci, gauge, soc, _tone([Osd.CRITICAL, Osd.WARNING, Osd.INFO][Osd.charge_band(soc)]), s)
	if timer_label.visible and timer_label.modulate.a > 0.0:
		var size_px := timer_label.get_theme_font_size("font_size")
		var width := Paint.text_width(timer_label.text, size_px)
		Paint.icon_clock(ci, Vector2(size.x - m - width - 20.0 * s, m * 0.6 + 22.0 * s), 9.0 * s,
			timer_label.get_theme_color("font_color"))
	if shows("craft") and not craft_name.is_empty():
		Paint.text(ci, Vector2(centre.x, size.y - m * 0.5), craft_name, int(round(20.0 * s)), OSD_TEXT, 0)
	if menu_visible:
		return
	_draw_top_right(ci, size, m, s, units)
	var sticks: Dictionary = _draw_state.get("sticks", {})
	if shows("sticks") and not sticks.is_empty():
		var throttle := float(sticks.get("throttle", 0.0))
		# Absolute throttle sticks rest at the bottom; a rate (self-centring) throttle rests at the centre.
		var thr_y := -throttle if str(_draw_state.get("stick_policy", "")) == "rate" else 1.0 - 2.0 * throttle
		var box := 68.0 * s
		var y := size.y - m - 112.0 * s - box
		Paint.gimbal(ci, Rect2(Vector2(m, y), Vector2(box, box)), Vector2(float(sticks.get("yaw", 0.0)), thr_y), s)
		# Pitch > 0 is stick back (toward the pilot), drawn down.
		Paint.gimbal(ci, Rect2(Vector2(m + box + 12.0 * s, y), Vector2(box, box)),
			Vector2(float(sticks.get("roll", 0.0)), float(sticks.get("pitch", 0.0))), s)
	var flight: Dictionary = _draw_state.get("flight", {})
	if shows("angles") and not flight.is_empty():
		var size_px := int(round(20.0 * s))
		var y0 := m * 0.6 + 96.0 * s
		Paint.text(ci, Vector2(m, y0), _tr("PITCH %+d°") % int(round(float(flight.pitch_deg))), size_px)
		Paint.text(ci, Vector2(m, y0 + 26.0 * s), _tr("ROLL %+d°") % int(round(float(flight.roll_deg))), size_px)
	var side_x := SIDEBAR_X * s
	var speed := float(_draw_state.get("speed_mps", 0.0))
	var altitude := float(_draw_state.get("altitude_m", 0.0))
	var blink := Osd.blink_on(Time.get_ticks_msec() / 1000.0)
	if shows("speed"):
		Paint.readout(ci, Vector2(centre.x - side_x - 22.0 * s, centre.y), Osd.speed_text(speed, units), -1.0, s)
	var g := float(_draw_state.get("g", NAN))
	if shows("gforce") and is_finite(g):
		# INAV's G element: two decimals, blinking past the 5 g alarm.
		var alarm := g > Osd.GFORCE_ALARM
		if not alarm or blink:
			Paint.text(ci, Vector2(centre.x - side_x - 22.0 * s, centre.y + 36.0 * s), "%.2f G" % g, int(round(18.0 * s)),
				_tone(Osd.CRITICAL) if alarm else OSD_TEXT, 1)
	if shows("altitude"):
		var climb := float(flight.get("climb_mps", 0.0))
		var vario := shows("vario") and not flight.is_empty()
		var at := Vector2(centre.x + side_x + 22.0 * s, centre.y)
		var value := Osd.altitude_text(altitude, units)
		# The altitude alarm of Betaflight and INAV: armed above 100 m the value blinks.
		var high := bool(_draw_state.get("armed", false)) and altitude > Osd.ALTITUDE_ALARM_M
		Paint.readout(ci, at, value if not high or blink else "", 1.0, s, _tone(Osd.CRITICAL) if high else OSD_TEXT,
			Osd.climb_text(climb, units) if vario else "")
		if vario:
			var width := Paint.text_width(value, int(round(26.0 * s))) + 16.0 * s
			Paint.vario(ci, at + Vector2(width + 14.0 * s, 0.0), Osd.vario_steps(climb), s)


func _draw_osd() -> void:
	var size := osd.size
	if size.x <= 0.0 or size.y <= 0.0 or menu_visible:
		return
	var s := UiTheme.text_scale
	var centre := size * 0.5
	var half_h := size.y * 0.5
	var m := MARGIN * s
	var units := str(_draw_state.get("units", "metric"))
	var side_x := SIDEBAR_X * s
	var gate: Variant = _draw_state.get("gate")
	if shows("gate") and typeof(gate) == TYPE_VECTOR3:
		var camera := osd.get_viewport().get_camera_3d()
		if camera != null:
			# The quad's distance to the gate (in the pilot or chase view the camera is elsewhere).
			var quad: Variant = _draw_state.get("quad")
			var distance := (quad as Vector3).distance_to(gate) if typeof(quad) == TYPE_VECTOR3 \
				else camera.global_position.distance_to(gate)
			var label := "%s %d  %s" % [_tr("GATE"), int(_draw_state.get("gate_number", 0)), Osd.distance_text(distance, units)]
			Paint.gate_marker(osd, size, camera.unproject_position(gate), camera.is_position_behind(gate), label,
				m * 2.2, s, _tone(Osd.WARNING))
	var horizon: Dictionary = _draw_state.get("horizon", {})
	# The craft symbol and the horizon belong to the FPV view only (an empty horizon = another view).
	if horizon.is_empty():
		return
	if shows("crosshair"):
		Paint.crosshair(osd, centre, str(osd_config.crosshair), s)
	var updown := str(_draw_state.get("updown", ""))
	if shows("updown") and not updown.is_empty():
		Paint.text(osd, centre + Vector2(0.0, -52.0 * s), updown, int(round(30.0 * s)), OSD_TEXT, 0)
	if not bool(horizon.valid) or not shows("horizon"):
		return
	var point: Vector2 = horizon.point
	var p := centre + Vector2(point.x, -point.y) * half_h
	var visible_rect := Rect2(Vector2.ZERO, size)
	var angle := float(horizon.angle)
	# Pixel axes (y down): the line direction, and the ground side (the sky lies to the left of the direction in
	# the b-up frame, so the ground normal there is (sin α, -cos α)).
	var along := Vector2(cos(angle), -sin(angle))
	var ground := Vector2(sin(angle), cos(angle))
	if shows("ladder") and not stats_panel.visible:
		var focal := half_h / tan(deg_to_rad(float(_draw_state.get("vfov_deg", 90.0))) * 0.5)
		Paint.ladder(osd, centre, p, along, ground, focal, Vector2(side_x - 40.0 * s, half_h * 0.62), s)
	if not bool(horizon.visible) or not visible_rect.has_point(p):
		# Off the picture: a chevron at the edge toward the horizon.
		var toward := Vector2(point.x, -point.y).normalized()
		if toward.length() < 0.5:
			return
		var reach := minf((size.x * 0.5 - m) / maxf(absf(toward.x), 1.0e-6), (half_h - m * 1.6) / maxf(absf(toward.y), 1.0e-6))
		var tip := centre + toward * reach
		var across := Vector2(-toward.y, toward.x) * 14.0 * s
		var back := tip - toward * 16.0 * s
		_stroke(back + across, tip, 3.0 * s)
		_stroke(back - across, tip, 3.0 * s)
		return
	var outer := HORIZON_HALF * half_h
	# Widen the centre gap where the line runs through the pilot hint (on the pad the horizon sits low, at the hint).
	var inner := maxf(HORIZON_GAP * half_h, hint_clearance(p, s))
	if inner >= outer:
		return
	for side: float in [-1.0, 1.0]:
		var a := p + along * side * inner
		var b := p + along * side * outer
		_stroke(a, b, 3.0 * s)
		_stroke(b, b + ground * HORIZON_TICK * s, 3.0 * s)


## The column under the flight timer: home arrow and distance, the on-time and the remaining-time estimate, each
## row only when its element is shown (rows close up).
func _draw_top_right(ci: CanvasItem, size: Vector2, m: float, s: float, units: String) -> void:
	var size_px := int(round(22.0 * s))
	var right := size.x - m
	var y := m * 0.6 + 66.0 * s
	var home_info: Dictionary = _draw_state.get("home", {})
	if shows("home") and not home_info.is_empty():
		var at := Vector2(right - 14.0 * s, y)
		# Within a couple of metres of home its direction is meaningless; only the distance is shown there.
		if float(home_info.distance_m) >= HOME_ARROW_MIN_M:
			Paint.home_arrow(ci, at, float(home_info.relative_deg), 12.0 * s)
		var text := Osd.distance_text(float(home_info.distance_m), units)
		Paint.text(ci, at - Vector2(24.0 * s, 0.0), text, size_px, OSD_TEXT, 1)
		Paint.icon_home(ci, at - Vector2(36.0 * s + Paint.text_width(text, size_px), 0.0), 16.0 * s)
		y += 30.0 * s
	if shows("on_timer"):
		Paint.text(ci, Vector2(right, y), "ON " + Osd.clock_text(float(_draw_state.get("on_s", 0.0))), size_px, OSD_TEXT, 1)
		y += 30.0 * s
	if shows("remaining") and capacity_mah > 0.0:
		Paint.text(ci, Vector2(right, y), _tr("LEFT %s") % Osd.clock_text(float(_draw_state.get("remaining_s", -1.0))),
			size_px, OSD_TEXT, 1)


## Half-width (px) the horizon's centre gap needs to stay clear of the visible hint text when the line passes
## through its band; 0 otherwise.
func hint_clearance(point: Vector2, s: float) -> float:
	if hint_label == null or not hint_label.visible or hint_label.text.is_empty():
		return 0.0
	var band := _text_rect(hint_label)
	var pad := 10.0 * s
	if point.y < band.position.y - pad or point.y > band.end.y + pad:
		return 0.0
	var font := hint_label.get_theme_font("font")
	var size := hint_label.get_theme_font_size("font_size")
	var width := minf(font.get_multiline_string_size(hint_label.text, HORIZONTAL_ALIGNMENT_CENTER, band.size.x, size).x, band.size.x)
	return 0.5 * width + 2.0 * pad


## A white OSD stroke with a dark outline (readable against sky and ground).
func _stroke(a: Vector2, b: Vector2, width: float) -> void:
	Paint.stroke(osd, a, b, width)
