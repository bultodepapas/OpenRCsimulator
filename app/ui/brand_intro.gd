extends Control
## UI-28-R4: presentation only. Every moving piece comes from the refined vector master.

const Segments := preload("res://assets/branding/logo_segments.gd")
const ATLAS := preload("res://assets/branding/logo-segments.svg")
const ATMOSPHERE := preload("res://ui/shaders/brand_atmosphere.gdshader")
const INK := preload("res://ui/shaders/brand_segments.gdshader")
const EDGE_LIGHT := preload("res://assets/branding/edge-light.svg")
const LoadingBar := preload("res://ui/loading_bar.gd")
const DURATION := 4.8
const LOGO_CENTER := Vector2(847.5, 456.5)

signal skip_requested

var elapsed := 0.0
var playing := true
var _last_frame_usec := 0
var text_scale := 1.0:
	set(value):
		text_scale = value
		_layout_footer()
		queue_redraw()
var status_text := "Loading…":
	set(value):
		status_text = value
		_update_status()
## UI-28-R5: truthful preparation progress in [0, 1], set by the startup owner from completed stages.
## Monotonic, like the bar that draws it.
var progress := 0.0:
	set(value):
		if is_finite(value):
			progress = clampf(maxf(progress, value), 0.0, 1.0)
		if is_instance_valid(progress_bar):
			progress_bar.value = progress
## The current construction stage (an English source phrase, translated when drawn).
var detail_text := "":
	set(value):
		if detail_text == value:
			return
		detail_text = value
		queue_redraw()
## UI-28-R5b: the current sub-stage, drawn smaller and dimmer under the stable stage line.
var subdetail_text := "":
	set(value):
		if subdetail_text == value:
			return
		subdetail_text = value
		queue_redraw()
var status_label: Label
var skip_button: Button
var progress_bar: Control
var _footer: HBoxContainer
var _background: ColorRect
var _mark: Node2D
var _atmosphere: ShaderMaterial
var _ink: ShaderMaterial
var _flyby: AudioStreamPlayer
var _flyby_playback: WeakRef
var _flyby_gain := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.show_behind_parent = true
	_atmosphere = ShaderMaterial.new()
	_atmosphere.shader = ATMOSPHERE
	_background.material = _atmosphere
	add_child(_background)
	_mark = Node2D.new()
	_mark.name = "VectorSegments"
	_ink = ShaderMaterial.new()
	_ink.shader = INK
	_mark.material = _ink
	_mark.draw.connect(_draw_mark)
	add_child(_mark)
	progress_bar = LoadingBar.new()
	progress_bar.name = "StartupProgress"
	progress_bar.value = progress
	add_child(progress_bar)
	_build_footer()
	resized.connect(_on_resized)
	_layout_footer()
	_refresh()
	_focus_initial.call_deferred()


func _focus_initial() -> void:
	if not is_inside_tree():
		return
	if skip_button.disabled:
		if status_label.focus_mode != Control.FOCUS_NONE:
			status_label.grab_focus()
	else:
		skip_button.grab_focus()


func _process(delta: float) -> void:
	var revealing := playing and elapsed < DURATION
	if playing:
		var now := Time.get_ticks_usec()
		# Keep the reveal in sync with the flyby. After it, engine delta can
		# be clamped during uploads. Resume the live shader at wall time.
		if revealing or _last_frame_usec == 0:
			elapsed += minf(delta, 0.1)
		else:
			elapsed += (now - _last_frame_usec) * 0.000001
		_last_frame_usec = now
		if _flyby != null:
			# The mixer keeps running through a slow draw. Catch up on the next visible frame.
			var cue_time := _flyby.get_playback_position() if _flyby.playing else _flyby.stream.get_length()
			elapsed = maxf(elapsed, cue_time)
			if modulate.a < 1.0:
				_flyby.volume_linear = _flyby_gain * modulate.a
	_refresh(revealing)


## Deterministic presentation seam for the existing debug bridge and visual review.
func seek(seconds: float) -> void:
	stop_flyby()
	playing = false
	elapsed = maxf(0.0, seconds)
	_refresh()


## UI-28-R5: resolve the lockup while Home is prepared, but keep the atmosphere and bar alive.
## Reduced motion and review stills keep their frozen seek() frame.
func settle() -> void:
	stop_flyby()
	elapsed = maxf(elapsed, DURATION)
	_refresh()


## Only the interactive startup owner calls this, after presenting the first frame.
func play_flyby(gain: float) -> void:
	if not playing or gain <= 0.0 or _flyby != null:
		return
	var stream: AudioStream = load("res://assets/branding/flyby.wav")
	if stream == null or elapsed >= stream.get_length():
		return
	_flyby = AudioStreamPlayer.new()
	_flyby.stream = stream
	_flyby_gain = gain
	_flyby.volume_linear = gain
	add_child(_flyby)
	_flyby.play(elapsed)
	if _flyby.has_stream_playback():
		_flyby_playback = weakref(_flyby.get_stream_playback())


## AppRoot has applied the player's volume to Master. Keep the combined cue level
## through the rest of the reveal without applying that gain a second time.
func adopt_master_gain() -> void:
	if _flyby == null:
		return
	var master := AudioServer.get_bus_index(&"Master")
	_flyby.volume_db = minf(0.0, _flyby.volume_db - AudioServer.get_bus_volume_db(master))
	_flyby_gain = _flyby.volume_linear


func stop_flyby() -> WeakRef:
	if is_instance_valid(_flyby):
		_flyby.stop()
		_flyby.stream = null
		_flyby.queue_free()
		_flyby = null
	return _flyby_playback


func _refresh(redraw := true) -> void:
	if _mark == null:
		return
	_atmosphere.set_shader_parameter("clock", elapsed)
	_ink.set_shader_parameter("clock", elapsed)
	_ink.set_shader_parameter("idle_clock", elapsed - DURATION if playing and elapsed > DURATION else -1.0)
	if is_instance_valid(progress_bar):
		if progress_bar.reduced_motion == playing:
			progress_bar.reduced_motion = not playing
		progress_bar.modulate = Color(1.0, 1.0, 1.0, self_modulate.a * _loading_opacity())
	# The trailer hides this control's caption/footer with self_modulate while retaining the logo.
	if _footer != null and _footer.modulate != self_modulate:
		_footer.modulate = self_modulate
	# Canvas retains the settled vector commands and caption. Only the
	# shader clocks and the small loading bar need to move between stages.
	if redraw:
		_atmosphere.set_shader_parameter("viewport_size", size)
		_atmosphere.set_shader_parameter("live", 1.0 if playing else 0.0)
		_mark.queue_redraw()
		queue_redraw()


func _loading_opacity() -> float:
	# A fast shell may be reporting actual progress before the decorative fade-in.
	return 1.0 if detail_text != "" or progress >= 1.0 else smoothstep(0.5, 1.2, elapsed)


func _on_resized() -> void:
	_layout_footer()
	_refresh()


func _build_footer() -> void:
	_footer = HBoxContainer.new()
	_footer.name = "StartupFooter"
	_footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer.add_theme_constant_override("separation", 24)
	add_child(_footer)
	status_label = Label.new()
	status_label.name = "StartupStatus"
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", Color(0.85, 0.92, 0.95))
	_footer.add_child(status_label)
	skip_button = Button.new()
	skip_button.name = "SkipIntro"
	skip_button.focus_mode = Control.FOCUS_ALL
	skip_button.pressed.connect(func() -> void: skip_requested.emit())
	_footer.add_child(skip_button)
	_update_status()
	_update_skip_text()


func _update_status() -> void:
	if not is_instance_valid(status_label):
		return
	status_label.text = tr(status_text)
	status_label.accessibility_name = status_label.text
	# Control.accessibility_live is Off, Polite, Assertive in this order.
	var failed := status_text == "Unable to load. Please restart."
	if failed:
		stop_flyby()
	status_label.accessibility_live = 2 if failed else 1
	status_label.focus_mode = Control.FOCUS_ALL if failed else Control.FOCUS_NONE
	if is_instance_valid(skip_button):
		skip_button.disabled = failed
		if failed and is_inside_tree():
			status_label.grab_focus()


func _update_skip_text() -> void:
	if not is_instance_valid(skip_button):
		return
	skip_button.text = tr("Skip intro") + "  /  ESC"
	skip_button.accessibility_name = tr("Skip intro")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_update_status()
		_update_skip_text()
		queue_redraw()


func _layout_footer() -> void:
	if _footer == null:
		return
	var fit := minf(size.x / 1920.0, size.y / 1080.0)
	var scale := clampf(text_scale, 1.0, 2.0) if is_finite(text_scale) else 1.0
	var font_size := roundi(maxf(16.0, 18.0 * fit) * scale)
	var margin := maxf(24.0, 64.0 * fit)
	status_label.add_theme_font_size_override("font_size", font_size)
	skip_button.add_theme_font_size_override("font_size", font_size)
	skip_button.custom_minimum_size.y = maxf(44.0, font_size * 1.5)
	_footer.offset_left = margin
	_footer.offset_right = -margin
	_footer.offset_bottom = -margin
	_footer.offset_top = -margin - maxf(56.0, font_size * 3.0)
	if is_instance_valid(progress_bar):
		var bar_size := Vector2(minf(size.x - margin * 2.0, 560.0 * fit), maxf(5.0, roundf(8.0 * fit)))
		progress_bar.size = bar_size
		progress_bar.position = Vector2((size.x - bar_size.x) * 0.5, size.y * 0.765)


func _draw_mark() -> void:
	var fit := minf(size.x / 1920.0, size.y / 1080.0)
	var zoom := 0.85 + 0.045 * (1.0 - smoothstep(0.4, 4.3, elapsed))
	var center := Vector2(size.x * 0.5, size.y * 0.46)
	for index in Segments.PIECES.size():
		var piece: Dictionary = Segments.PIECES[index]
		var rect: Array = piece.rect
		var atlas: Array = piece.atlas
		var target := Vector2(float(rect[0]), float(rect[1])) - LOGO_CENTER
		var extent := Vector2(float(rect[2]), float(rect[3]))
		var delay := 0.32 + (target.x + 740.0) / 1465.0 * 0.7
		if piece.group == "SIMULATOR":
			delay += 0.62
		elif piece.group == "BETA":
			delay += 0.45
		var phase := clampf((elapsed - delay) / 1.5, 0.0, 1.0)
		var ease := 1.0 - pow(1.0 - phase, 4.0)
		var side := -1.0 if index % 2 == 0 else 1.0
		var drift := Vector2(target.x * 0.2, side * (65.0 + float(index % 5) * 18.0)) * (1.0 - ease)
		var location := center + (target + drift) * fit * zoom
		var opacity := smoothstep(0.0, 0.4, phase)
		_mark.draw_set_transform(location + extent * fit * zoom * 0.5, side * (1.0 - ease) * 0.08,
			Vector2.ONE * fit * zoom)
		_mark.draw_texture_rect_region(ATLAS, Rect2(-extent * 0.5, extent),
			Rect2(float(atlas[0]) * 2.0, float(atlas[1]) * 2.0, float(atlas[2]) * 2.0, float(atlas[3]) * 2.0),
			Color(1.0, 1.0, 1.0, opacity))
	_mark.draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	var fit := minf(size.x / 1920.0, size.y / 1080.0)
	if playing and elapsed < 4.0 and fit > 0.0:
		draw_set_transform(Vector2(size.x * 0.5, size.y * 0.46), 0.0, Vector2.ONE * fit)
		_draw_flyby(fit)
		draw_set_transform(Vector2.ZERO)
	var font := ThemeDB.fallback_font
	var caption_alpha := smoothstep(2.7, 3.7, elapsed)
	var muted := Color(0.40, 0.58, 0.66, caption_alpha)
	var small := maxi(12, roundi(14.0 * fit))
	var caption := "R A D I O   C O N T R O L   /   F L I G H T   S I M U L A T O R"
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	draw_string(font, Vector2((size.x - width) * 0.5, size.y * 0.70), caption,
		HORIZONTAL_ALIGNMENT_LEFT, -1, small, muted)
	# UI-28-R5: the current stage sits under the bar; the footer keeps the accessible status.
	if detail_text != "" and is_instance_valid(progress_bar):
		var detail := tr(detail_text)
		var detail_size := maxi(13, roundi(15.0 * fit * clampf(text_scale, 1.0, 2.0)))
		var detail_width := font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size).x
		var top := progress_bar.position.y + progress_bar.size.y + 18.0 * fit + detail_size
		draw_string(font, Vector2((size.x - detail_width) * 0.5, top), detail, HORIZONTAL_ALIGNMENT_LEFT, -1,
			detail_size, Color(0.55, 0.70, 0.76, _loading_opacity()))
		if subdetail_text != "":
			var sub := tr(subdetail_text)
			var sub_size := maxi(12, roundi(detail_size * 0.82))
			var sub_width := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size).x
			draw_string(font, Vector2((size.x - sub_width) * 0.5, top + detail_size * 0.4 + sub_size), sub,
				HORIZONTAL_ALIGNMENT_LEFT, -1, sub_size, Color(0.42, 0.55, 0.61, 0.85 * _loading_opacity()))


## Three illuminated filaments follow a banked pass behind the contours. Only a short
## stretch is lit at once. All positions come from the intro clock, including the tracers.
func _draw_flyby(fit: float) -> void:
	if elapsed < 2.55:
		var head := lerpf(-0.015, 1.4, lerpf(elapsed / 2.55, smoothstep(0.0, 2.55, elapsed), 0.76))
		for lane in 3:
			var front := clampf(head - lane * 0.017, 0.0, 1.0)
			var back := clampf(head - 0.37 - lane * 0.025, 0.0, 1.0)
			if front <= back:
				continue
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			var mist := PackedColorArray()
			var tint := Color("#77e6f4") if lane == 0 else Color("#448fbf")
			for sample in 36:
				var u := lerpf(back, front, sample / 35.0)
				var along := (u - head + 0.45) / 0.45
				var light := smoothstep(0.05, 0.83, along) * (1.0 - smoothstep(0.88, 1.0, along))
				light *= smoothstep(0.0, 0.09, u) * (1.0 - smoothstep(0.83, 1.0, u))
				points.append(_wake_point(u, lane))
				colors.append(Color(tint, light * 0.72))
				mist.append(Color(tint, light * 0.08))
			draw_polyline_colors(points, mist, 7.0, true)
			draw_polyline_colors(points, colors, 1.6, true)
			for speck in 7:
				var lag := 0.028 + fmod(speck * 0.618 + lane * 0.14, 1.0) * 0.30
				var u := head - lag
				if u <= 0.0 or u >= 1.0:
					continue
				var dust := _wake_point(u, lane)
				dust.y += sin(speck * 7.3 + lane * 2.0 + u * 8.0) * (5.0 + 70.0 * lag)
				var light := smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.80, 1.0, u))
				draw_line(dust - Vector2(4.0 + 12.0 * lag, -0.8), dust, Color(tint, light * (0.75 - lag)), 1.6, true)
		if head > 0.0 and head < 1.0:
			var light := smoothstep(0.0, 0.055, head) * (1.0 - smoothstep(0.75, 1.0, head))
			var extent := Vector2(64.0, 23.0) * (0.5 + 0.5 * light)
			draw_texture_rect(EDGE_LIGHT, Rect2(_wake_point(head, 0) - extent * 0.5, extent),
				false, Color(0.66, 0.94, 1.0, light))
	elif elapsed > 2.9:
		# Catch the upper bevel of the official C just as the existing ink sweep crosses it.
		var zoom := 0.85 + 0.045 * (1.0 - smoothstep(0.4, 4.3, elapsed))
		var corner := (Vector2(1159, 313) - LOGO_CENTER) * zoom
		var uv := Vector2(0.5, 0.46) + corner * fit / size
		var contact := 2.4 + uv.x + uv.y * 0.14 + 0.2
		var intensity := 1.0 - smoothstep(0.0, 0.23, absf(elapsed - contact))
		if intensity > 0.0:
			var extent := Vector2(152, 64) * lerpf(0.60, 1.0, intensity)
			draw_texture_rect(EDGE_LIGHT, Rect2(corner - extent * 0.5, extent), false, Color(Color.WHITE, intensity))


func _wake_point(u: float, lane: int) -> Vector2:
	var arc := sin(PI * u)
	var twist := u * TAU * 1.6 + lane * TAU / 3.0
	var radius := 5.0 + arc * arc * 25.0
	return Vector2(lerpf(-920.0, 900.0, u) + cos(twist) * radius,
		lerpf(58.0, -40.0, u) - 158.0 * arc + sin(twist) * radius)
