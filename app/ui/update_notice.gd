# Update notice (MENU-PLAN UI-16): a small card at Home's top right, over the backdrop and outside the column, when
# a newer release is published: the version, Download (the release page in the browser: the ZIPs, their checksums
# and the first-launch notes live there), Later (this session only) and Skip this version (remembered). It never
# takes the focus by itself; the buttons are reachable with the keyboard like any other. English source strings;
# the sentences with the version and size are built with tr() and rebuilt when the language changes.
# DT-UPD-04a (docs/plans/github-updates.md): the second line states this platform's download size when the
# release advertises an exact package for it. Downloading and installing stay with the browser and the player.
extends PanelContainer

const Widgets := preload("res://ui/widgets.gd")
const UpdateCheck := preload("res://app_state/update_check.gd")
const UiTheme := preload("res://ui/ui_theme.gd")

## Download was pressed: `url` is the trusted release page (app_state/update_check.gd notice).
signal download_requested(url: String)
## Skip this version was pressed for the release tagged `tag`; the card is hidden. (`hidden` is CanvasItem's own
## signal.)
signal hide_requested(tag: String)
## Later was pressed: the card is hidden for this session; nothing is remembered.
signal later_requested(tag: String)

var info := {}
var label: Label
## The download size line; hidden when the release has no known package size for this platform.
var detail: Label
var download_button: Button
var later_button: Button
var hide_button: Button
var _row := HFlowContainer.new()
var _texts := VBoxContainer.new()


func _init() -> void:
	name = "UpdateNotice"
	theme_type_variation = "Notice"
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_row.add_theme_constant_override("h_separation", 10)
	_row.add_theme_constant_override("v_separation", 6)
	add_child(_row)
	_texts.add_theme_constant_override("separation", 2)
	_texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(_texts)
	label = Widgets.label("", "SecondaryLabel", false, false) # built with tr()
	label.name = "Text"
	label.mouse_filter = Control.MOUSE_FILTER_PASS # the full version is available in the tooltip
	detail = Widgets.label("", "SecondaryLabel", false, false)
	detail.name = "Size"
	detail.visible = false
	for line: Label in [label, detail]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.max_lines_visible = 3
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_texts.add_child(line)
	download_button = Widgets.button("Download", "", "Download")
	download_button.pressed.connect(func() -> void: download_requested.emit(str(info.get("url", ""))))
	later_button = Widgets.button("Later", "", "Later")
	later_button.pressed.connect(_on_later)
	hide_button = Widgets.button("Skip this version", "", "SkipVersion")
	hide_button.pressed.connect(_on_hide)
	var buttons: Array[Button] = [download_button, later_button, hide_button]
	for index in buttons.size():
		buttons[index].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_row.add_child(buttons[index])
	for index in buttons.size():
		if index > 0:
			buttons[index].focus_neighbor_left = buttons[index].get_path_to(buttons[index - 1])
		if index < buttons.size() - 1:
			buttons[index].focus_neighbor_right = buttons[index].get_path_to(buttons[index + 1])


## Shows `info` ({ tag, version, url, published, size? }); calling it again with another release replaces the
## text.
func show_release(release: Dictionary) -> void:
	info = release.duplicate()
	_update_texts()
	visible = true


## Let the actions wrap next to the active page. Return the width Home must reserve for the card.
func fit_into(available_width: float, right_margin: float, top: float) -> float:
	var padding := get_theme_stylebox("panel").get_minimum_size().x
	var text_width := 0.0
	for line: Label in [label, detail]:
		if line.visible:
			var font := line.get_theme_font("font")
			text_width = maxf(text_width, ceilf(font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				line.get_theme_font_size("font_size")).x))
	var actions_width := 0.0
	var button_font_size := UiTheme._font_size(16)
	for button: Button in [download_button, later_button, hide_button]:
		if button.get_theme_font_size("font_size") != button_font_size:
			button.add_theme_font_size_override("font_size", button_font_size)
		var button_width := button.get_combined_minimum_size().x
		available_width = maxf(available_width, button_width + padding)
		actions_width += button_width + _row.get_theme_constant("h_separation")
	_texts.custom_minimum_size.x = minf(text_width, available_width - padding)
	var width := minf(available_width, _texts.custom_minimum_size.x + actions_width + padding)
	offset_left = -right_margin - width
	offset_right = -right_margin
	offset_top = top
	offset_bottom = top
	return width


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and label != null:
		_update_texts()


func _update_texts() -> void:
	label.text = tr("Update available: %s") % str(info.get("version", ""))
	label.tooltip_text = label.text
	var size := int(info.get("size", 0))
	detail.visible = size > 0
	detail.text = tr("Download: %s") % UpdateCheck.format_bytes(size) if size > 0 else ""
	download_button.tooltip_text = tr("Opens the release page in your browser.")
	later_button.tooltip_text = tr("Hides this notice until you open the game again.")
	hide_button.tooltip_text = tr("Hides this notice until a newer version is published.")


func _on_hide() -> void:
	visible = false
	hide_requested.emit(str(info.get("tag", "")))


func _on_later() -> void:
	visible = false
	later_requested.emit(str(info.get("tag", "")))
