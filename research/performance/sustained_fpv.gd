## CAM-FPV-07c presentation roles for the sustained production-flight collector.
extends RefCounted

signal failed(reason: String)

const AXES := ["roll", "pitch", "yaw", "throttle"]
const BYTES_PER_TICK := 32
const MAX_TICKS := 520000 # Covers the collector's 1800 s sample plus 300 s warm-up.
const SOURCE := "benchmark-camera"

## Attached only to the active flight camera after the timed frame stream is sealed.
## Read texture metadata on the render thread without requesting a resolve or readback.
class ColorSizeProbe extends CompositorEffect:
	var deliver: Callable
	var queried := false

	func _render_callback(_callback_type: int, data: RenderData) -> void:
		if queried: return
		queried = true
		var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
		var rd := RenderingServer.get_rendering_device()
		if buffers == null or rd == null: return
		var msaa := buffers.get_msaa_3d() != RenderingServer.VIEWPORT_MSAA_DISABLED
		var color := buffers.get_color_texture(msaa)
		if not color.is_valid() or not rd.texture_is_valid(color): return
		var format := rd.texture_get_format(color)
		if format != null and format.width > 0 and format.height > 0:
			deliver.call_deferred([format.width, format.height], msaa)

var role := ""
var optics := ""
var pilot: RefCounted
var receipt := {}
var _path := ""
var _sha := ""
var _tape := PackedFloat64Array()
var _offset := 0
var _sealed := false
var _moved := false
var _camera: Camera3D
var _previous_compositor: Compositor
var _probe_compositor: Compositor


func configure(options: Dictionary, health_path: String) -> String:
	role = str(options.get("fpv", ""))
	optics = str(options.get("fpv-optics", "gdscript_reference"))
	if role not in ["record", "exterior", "fixed", "manual", "osd"] \
			or optics not in ["gdscript_reference", "native_gdextension"]:
		return "choose record/exterior/fixed/manual/osd and reference or native FPV optics"
	if DisplayServer.get_name() == "headless" or not RenderingServer.get_video_adapter_name().to_lower().begins_with("apple m"):
		return "CAM-FPV-07c requires a drawable native Apple Silicon GPU session"
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return "macOS Compatibility cannot report measured viewport GPU time; select Metal Mobile or Forward+"
	receipt = {role = role, requested_optics = optics, physics_admission = "automatic stock Mac source-editor",
		tape_format = "four float64 raw keyboard axes per 240 Hz tick: roll, pitch, yaw, throttle"}
	if role == "record":
		if options.has("fpv-tape") or options.has("fpv-sha256") or optics != "gdscript_reference":
			return "record derives a fresh tape beside the receipt and uses exterior reference"
		_path = health_path + ".fpv-input.f64"
	else:
		_path = str(options.get("fpv-tape", ""))
		_sha = str(options.get("fpv-sha256", "")).to_lower()
		if not _path.is_absolute_path() or _sha.length() != 64 or not _sha.is_valid_hex_number(false):
			return "measured roles require an absolute --sustained-fpv-tape and its --sustained-fpv-sha256"
		var file := FileAccess.open(_path, FileAccess.READ)
		if file == null: return "cannot open the frozen FPV command tape"
		var size := file.get_length()
		if size < BYTES_PER_TICK or size > MAX_TICKS * BYTES_PER_TICK or size % BYTES_PER_TICK != 0:
			return "invalid FPV command tape length"
		var bytes := file.get_buffer(size)
		file.close()
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		if bytes.size() != size or hash.finish().hex_encode() != _sha: return "FPV command tape SHA-256 mismatch"
		_tape = bytes.to_float64_array()
	return ""


func preferences() -> Dictionary:
	return {camera_view = "pilot" if role in ["record", "exterior"] else "fpv", camera_auto_zoom = false,
		camera_gimbal_mode = "manual" if role in ["manual", "osd"] else "fixed", camera_gimbal_axis_mode = "angle",
		camera_osd_profile = "openrc" if role == "osd" else "off", camera_osd_screen = 4}


func observe_surface(endpoint: String) -> void:
	var deliver := _surface_delivered.bind(endpoint)
	RenderingServer.call_on_render_thread(func() -> void:
		var rd := RenderingServer.get_rendering_device()
		if rd != null:
			var size := Vector2i(rd.screen_get_width(DisplayServer.MAIN_WINDOW_ID), rd.screen_get_height(DisplayServer.MAIN_WINDOW_ID))
			if size.x > 0 and size.y > 0: deliver.call_deferred([size.x, size.y]))


func _surface_delivered(size: Array, endpoint: String) -> void:
	receipt["main_window_surface_" + endpoint] = size


func _color_delivered(size: Array, msaa: bool) -> void:
	receipt["post_seal_color_texture_px"] = size
	receipt["post_seal_color_texture_msaa"] = msaa


func _observe_color_after_seal(scene: Node) -> void:
	_camera = scene.get_viewport().get_camera_3d()
	if _camera == null or _camera != scene._camera: return
	_previous_compositor = _camera.compositor
	var existing := _previous_compositor
	if existing == null and is_instance_valid(scene._world_environment):
		existing = scene._world_environment.compositor
	_probe_compositor = Compositor.new()
	var effects: Array[CompositorEffect] = []
	if existing != null: effects.assign(existing.compositor_effects)
	var probe := ColorSizeProbe.new()
	probe.effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	probe.deliver = _color_delivered
	effects.append(probe)
	_probe_compositor.compositor_effects = effects
	_camera.compositor = _probe_compositor


## Keep pilot and health-observation costs identical in every measured role. Feed
## the frozen tape through normal keyboard conditioning and reject a diverging pilot.
func read_raw() -> Dictionary:
	var raw: Dictionary = pilot.read_raw()
	if _sealed: return raw
	if role == "record":
		if _offset >= MAX_TICKS * AXES.size():
			failed.emit("FPV recording exceeded its bounded length")
			return raw
		for axis: String in AXES: _tape.append(raw[axis])
	else:
		if _offset + AXES.size() > _tape.size():
			failed.emit("FPV tape ended before the frame collector sealed")
			return raw
		for i in AXES.size():
			var value := _tape[_offset + i]
			if not is_finite(value) or absf(value) > 1.0 or value != raw[AXES[i]]:
				failed.emit("FPV pilot/tape mismatch at tick %d, axis %s" % [pilot.last_read_tick, AXES[i]])
				return raw
			raw[AXES[i]] = value
	_offset += AXES.size()
	return raw


func aim(rig: RefCounted, tick: int) -> void:
	if role not in ["manual", "osd"]: return
	var status: Dictionary = rig.fpv_gimbal_status()
	if status.get("source") == SOURCE and status.get("achieved_deg", Vector2.ZERO) != Vector2.ZERO: _moved = true
	var axes := Vector2(0.7, -0.5) if tick % 480 == 1 else Vector2(-0.7, 0.5)
	if not rig.submit_fpv_axes(axes, SOURCE, "angle"):
		failed.emit("production front mount refused the benchmark pan/tilt command")
		return
	rig.seal_fpv_input_after(tick)


func seal(scene: Node) -> void:
	_sealed = true
	observe_surface("at_seal")
	_observe_color_after_seal(scene)
	var rig: RefCounted = scene._rig
	var osd: Control = scene._fpv_osd
	receipt.merge({camera = rig.evidence(), mount = scene.fpv_mount_context().selected,
		mode = rig.fpv_gimbal_status().mode, servo_motion_observed = _moved,
		physics_binary_sha256 = scene.session.stage_backend_identity().get("binary_sha256", ""),
		native_optics_loaded = rig._native_optics != null, osd_allocated = osd != null,
		osd_rows = osd._rows.size() if osd != null and osd.is_visible_in_tree() else 0,
		osd_profile = osd._profile if osd != null else "off", osd_screen = osd._screen if osd != null else 0})


func finish(frame: Dictionary, ticks: int) -> String:
	if is_instance_valid(_camera) and _probe_compositor != null and _camera.compositor == _probe_compositor:
		_camera.compositor = _previous_compositor
	var diagnostics: Dictionary = frame.get("frame_diagnostics", {})
	if frame.get("render_progress", {}).get("status") != "observed" or not diagnostics.get("render_timing_available", false) \
			or int(diagnostics.get("gpu_positive_polls", 0)) <= 0:
		return "missing rendered frames or positive root-viewport GPU observations"
	if ticks < 6000 or _offset != ticks * AXES.size(): return "FPV requires at least one full 6000-tick state/input window with consecutive tape coverage"
	var camera: Dictionary = receipt.camera
	if receipt.mount != "front" or camera.view != preferences().camera_view or receipt.mode != preferences().camera_gimbal_mode:
		return "the actual mount, view or mode differs from the requested case"
	if role == "osd":
		if receipt.osd_profile != "openrc" or receipt.osd_screen != 4 or receipt.osd_rows == 0: return "the active OpenRC OSD page has no rendered rows"
	elif receipt.osd_allocated: return "OSD allocated in the off case"
	var joints: Dictionary = camera.get("fpv_joints", {})
	if camera.view == "fpv":
		if camera.get("fpv_optics_backend") != optics: return "requested FPV optics did not compose the displayed frame"
		if optics == "native_gdextension":
			var native: Dictionary = camera.get("fpv_native", {})
			if native.get("native_calls", 0) <= 0 or str(native.get("binary_sha256", "")).length() != 64 \
					or native.binary_sha256 != receipt.physics_binary_sha256 \
					or not str(native.get("fallback_reason", "")).is_empty(): return "native FPV composition has no verified calls/identity"
		elif receipt.native_optics_loaded: return "reference optics unexpectedly loaded a native FPV evaluator"
	elif receipt.native_optics_loaded: return "exterior control unexpectedly loaded an FPV evaluator"
	if role in ["manual", "osd"]:
		if not _moved or joints.get("backend") != optics: return "requested servo backend or achieved motion missing"
		var counter := "native_calls" if optics == "native_gdextension" else "reference_calls"
		if joints.get(counter, 0) <= 0: return "no servo calls from the requested backend"
	elif joints.get("native_calls", 0) != 0 or joints.get("reference_calls", 0) != 0:
		return "inactive gimbal evaluated a joint step"
	if role == "record":
		var parent := DirAccess.open(_path.get_base_dir())
		if parent == null or parent.is_link(_path.get_file()) or FileAccess.file_exists(_path) or DirAccess.dir_exists_absolute(_path):
			return "FPV tape destination exists; refusing overwrite"
		var file := FileAccess.open(_path, FileAccess.WRITE)
		if file == null: return "cannot create FPV command tape"
		file.store_buffer(_tape.to_byte_array())
		file.flush()
		var error := file.get_error()
		file.close()
		if error != OK: return "cannot finish writing FPV command tape"
		_sha = FileAccess.get_sha256(_path)
	if _sha.length() != 64 or FileAccess.get_sha256(_path) != _sha: return "invalid or changed command tape at seal"
	receipt.merge({tape = _path, tape_sha256 = _sha, consumed_ticks = ticks, tape_ticks = int(_tape.size() / AXES.size())})
	return ""
