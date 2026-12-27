## TELEM-04: coarse hardware and display context for telemetry batches. Engine strings (CPU and GPU names) are read
## only after consent, classified here into fixed categories and dropped; an ambiguous or unknown string becomes
## "other"/"unknown", never the string itself. The classifiers mirror research/telemetry/reference.py.
extends RefCounted

const Categories := preload("res://telemetry/telemetry_categories.gd")
const GpuCapability := preload("res://render/gpu_capability.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const WINDOW_MODES := {Window.MODE_WINDOWED: "windowed", Window.MODE_MAXIMIZED: "maximized",
	Window.MODE_FULLSCREEN: "fullscreen", Window.MODE_EXCLUSIVE_FULLSCREEN: "exclusive"}
const MSAA := {Viewport.MSAA_DISABLED: "off", Viewport.MSAA_2X: "2x", Viewport.MSAA_4X: "4x", Viewport.MSAA_8X: "8x"}
const GIB := 1073741824.0
## Usable physical memory is at or a little below the installed size (firmware and integrated-GPU reservations),
## so upper-inclusive power-of-two buckets classify it directly; this only absorbs rounding just above a boundary.
const RAM_ROUNDING_GIB := 0.01


## The batch context. `facts` (all optional, for tests) override what the engine reports.
static func context(facts: Dictionary = {}) -> Dictionary:
	var size: Vector2i = facts.get("window_size", Vector2i.ZERO)
	return {
		"os_family": os_family(str(facts.get("os", OS.get_name()))),
		"architecture": architecture(str(facts.get("architecture", Engine.get_architecture_name()))),
		"cpu_family": family(str(facts.get("cpu", OS.get_processor_name())), "cpu"),
		"logical_threads_bucket": threads_bucket(int(facts.get("threads", OS.get_processor_count()))),
		"ram_gib_bucket": ram_bucket(int(facts.get("memory_bytes", int(OS.get_memory_info().get("physical", -1))))),
		"gpu_family": family(str(facts.get("gpu", RenderingServer.get_video_adapter_name())), "gpu"),
		"renderer": renderer(str(facts.get("renderer", RenderingServer.get_current_rendering_method()))),
		"driver": driver(str(facts.get("driver", RenderingServer.get_current_rendering_driver_name()))),
		"resolution_class": resolution_class(size),
		"resolution_basis": "viewport_coordinates" if size != Vector2i.ZERO else "unknown",
		"vsync": vsync(int(facts.get("vsync", -1))),
		"fps_cap_bucket": fps_cap(int(facts.get("max_fps", Engine.max_fps))),
		"graphics_profile": str(facts.get("graphics_profile", "unknown")),
		"input_class": str(facts.get("input_class", "unknown")),
		"workload": workload(facts, gpu_codes(str(facts.get("gpu", RenderingServer.get_video_adapter_name())),
			int(facts.get("adapter_type", RenderingServer.get_video_adapter_type())))),
	}


static func os_family(name: String) -> String:
	match name:
		"Windows": return "windows"
		"macOS": return "macos"
		"Linux": return "linux"
		"": return "unknown"
	return "other"


static func architecture(name: String) -> String:
	match name:
		"x86_64": return "x86_64"
		"arm64": return "arm64"
		"": return "unknown"
	return "other"


## Word-based classification; exactly one recognized family or "other" ("unknown" for an empty string).
static func family(raw: String, kind: String) -> String:
	var value := raw.to_lower()
	if value.strip_edges() == "":
		return "unknown"
	var words := {}
	for word: String in RegEx.create_from_string("[^a-z0-9]+").sub(value, " ", true).split(" ", false):
		words[word] = true
	var matches: Array[String] = []
	if kind == "cpu":
		if words.has("intel") and words.has("core"): matches.append("intel_core")
		if words.has("amd") and words.has("ryzen"): matches.append("amd_ryzen")
		if words.has("apple"): matches.append("apple_silicon")
	elif kind == "gpu":
		if words.has("llvmpipe") or words.has("swiftshader"): matches.append("software")
		if words.has("apple"): matches.append("apple_silicon")
		if words.has("geforce") and words.has("rtx"): matches.append("nvidia_rtx")
		if words.has("geforce") and words.has("gtx"): matches.append("nvidia_gtx")
		# Mesa's RADV names some AMD GPUs without "Radeon" (Steam Deck: "AMD Custom GPU 0405 (RADV VANGOGH)").
		if words.has("radeon") or (words.has("amd") and words.has("radv")): matches.append("amd_radeon")
		if words.has("intel") and words.has("arc"): matches.append("intel_arc")
		# Newer integrated names: "Intel(R) Graphics", "Mesa Intel(R) Xe Graphics (TGL GT2)".
		if words.has("intel") and not words.has("arc") and (words.has("iris") or words.has("uhd") or words.has("hd")
				or words.has("xe") or words.has("graphics")):
			matches.append("intel_integrated")
	return matches[0] if matches.size() == 1 else "other"


static func threads_bucket(threads: int) -> String:
	if threads <= 0: return "unknown"
	if threads <= 4: return "le4"
	if threads <= 8: return "5_8"
	if threads <= 16: return "9_16"
	return "17_plus"


static func ram_bucket(physical_bytes: int) -> String:
	if physical_bytes <= 0:
		return "unknown"
	var gib := physical_bytes / GIB - RAM_ROUNDING_GIB
	if gib <= 4.0: return "le4"
	if gib <= 8.0: return "5_8"
	if gib <= 16.0: return "9_16"
	if gib <= 32.0: return "17_32"
	if gib <= 64.0: return "33_64"
	return "65_plus"


static func renderer(method: String) -> String:
	return method if method in ["gl_compatibility", "mobile", "forward_plus"] else "unknown"


static func driver(name: String) -> String:
	return name if name in ["opengl3", "opengl3_es", "opengl3_angle", "metal", "vulkan", "d3d12"] else "unknown"


## TELEM-18: pixel-count bands named after their 16:9 reference, so 16:10 laptops, MacBook panels, ultrawides and
## windowed sizes are classified instead of becoming "other" (still in the schema, no longer produced):
## below1080p < 1.6 MP <= 1080p (1920x1080, 1920x1200, 2560x1080) < 2.9 MP <= 1440p (2560x1440, 2560x1600,
## 3440x1440, 2880x1864) < 5.5 MP <= 2160p (3024x1964, 3456x2234, 3840x2160) < 10 MP <= above2160p.
static func resolution_class(size: Vector2i) -> String:
	if size.x <= 0 or size.y <= 0:
		return "unknown"
	var pixels := size.x * size.y
	if pixels < 1600000: return "below1080p"
	if pixels < 2900000: return "1080p"
	if pixels < 5500000: return "1440p"
	if pixels < 10000000: return "2160p"
	return "above2160p"


static func vsync(mode: int) -> String:
	match mode:
		DisplayServer.VSYNC_DISABLED: return "off"
		DisplayServer.VSYNC_ENABLED: return "on"
		DisplayServer.VSYNC_ADAPTIVE: return "adaptive"
		DisplayServer.VSYNC_MAILBOX: return "mailbox"
	return "unknown"


static func fps_cap(max_fps: int) -> String:
	if max_fps < 0: return "unknown"
	if max_fps == 0: return "unlimited"
	if max_fps <= 30: return "le30"
	if max_fps <= 60: return "31_60"
	if max_fps <= 120: return "61_120"
	return "121_plus"


## TELEM-29. Only the reviewed projection of the existing graphics catalogue leaves this file.
static func gpu_codes(name: String, adapter_type: int) -> Dictionary:
	var row := GpuCapability.lookup(name)
	var id := str(row.id)
	var generation := "unknown"
	var kind := "unknown"
	if adapter_type == RenderingDevice.DEVICE_TYPE_CPU or id == "software":
		kind = "software"
		generation = "software"
	elif id.begins_with("apple_m"):
		kind = "unified"
	elif adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		kind = "integrated"
	elif row["class"] == "laptop":
		kind = "laptop_discrete"
	elif adapter_type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU or row["class"] == "discrete":
		kind = "discrete"
	elif row["class"] == "integrated":
		kind = "integrated"
	for series: String in Categories.WORKLOAD.gpu_generation:
		if id.begins_with(series) and series != "rx_500":
			generation = series
			break
	if id.begins_with("rx_"):
		var number := id.get_slice("_", 1).to_int()
		if number >= 500 and number < 600:
			generation = "rx_500"
		elif number >= 5000:
			generation = "rx_%d000" % int(number / 1000.0)
	elif id.begins_with("arc_") and kind != "integrated":
		generation = "intel_arc_" + id.substr(4, 1)
	elif kind == "integrated":
		match family(name, "gpu"):
			"intel_integrated", "intel_arc": generation = "intel_integrated"
			"amd_radeon": generation = "radeon_integrated"
	return {"gpu_type": kind,
		"gpu_generation": generation if generation in Categories.WORKLOAD.gpu_generation else "unknown",
		"gpu_model": id if not row.get("family_only", false) and id in Categories.WORKLOAD.gpu_model else "unknown"}


static func cpu_series(name: String) -> String:
	var text := name.to_lower().replace("(r)", "").replace("(tm)", "")
	match family(name, "cpu"):
		"apple_silicon":
			var code := text.replace("apple ", "apple_").get_slice(" ", 0)
			return code if code in Categories.HARDWARE.cpu_series else "unknown"
		"intel_core":
			if text.contains("core ultra"):
				return "intel_ultra"
			var model := RegEx.create_from_string("core i[3579][- ]([0-9]{4,5})").search(text)
			if model != null:
				var digits := model.get_string(1)
				var gen := int(digits.left(2 if digits.length() == 5 or digits.left(2) in ["10", "11", "12"] else 1))
				if gen >= 2 and gen <= 7: return "intel_core_2_7"
				if gen >= 8 and gen <= 10: return "intel_core_8_10"
				if gen in [11, 12]: return "intel_core_11_12"
				if gen in [13, 14]: return "intel_core_13_14"
		"amd_ryzen":
			if text.contains("ryzen ai"):
				return "ryzen_ai"
			var model := RegEx.create_from_string("ryzen [3579] (?:pro )?([1-9])[0-9]{3}").search(text)
			if model != null:
				return _band(int(model.get_string(1)), [3, 5, 7],
					["ryzen_1000_3000", "ryzen_4000_5000", "ryzen_6000_7000", "ryzen_8000_9000"])
	return "unknown"


static func _band(value: float, bounds: Array, labels: Array) -> String:
	if value <= 0 or not is_finite(value):
		return "unknown"
	for index: int in bounds.size():
		if value <= bounds[index]:
			return labels[index]
	return labels[bounds.size()]


static func _os_series(os: String, version: String) -> String:
	var major := version.get_slice(".", 0).to_int()
	if os == "windows" and major == 11:
		return "windows_11"
	if os == "windows" and major == 10:
		var build := version.get_slice(".", 2).to_int() if version.count(".") >= 2 else 0
		if build >= 22000: return "windows_11"
		if build >= 10240: return "windows_10"
	if os == "macos" and major in [12, 13, 14]:
		return "macos_12_14"
	var code := os + "_" + str(major)
	return code if code in Categories.HARDWARE.os_series and os != "windows" else "unknown"


## Linux exposes these values through read-only kernel attributes. Never read serials or shell out.
static func _attribute(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_line().strip_edges() if file != null else ""


static func _linux_facts(kind: String, gpu: String) -> Dictionary:
	var out := {"version": _attribute("/proc/sys/kernel/osrelease")}
	var chassis := _attribute("/sys/class/dmi/id/chassis_type").to_int()
	if chassis in [3, 4, 5, 6, 7, 13, 15, 16, 35, 36]:
		out.form_factor = "desktop"
	elif chassis in [8, 9, 10, 14]:
		out.form_factor = "laptop"
	var topology := "/sys/devices/system/cpu/"
	var siblings := {}
	for cpu: String in DirAccess.get_directories_at(topology):
		if not cpu.begins_with("cpu") or not cpu.substr(3).is_valid_int():
			continue
		var group := _attribute(topology + cpu + "/topology/thread_siblings_list")
		if group.is_empty():
			siblings.clear()
			break
		siblings[group] = true
	out.cores = siblings.size()
	# amdgpu reports dedicated memory. Refuse ambiguous multi-adapter hosts.
	if kind in ["discrete", "laptop_discrete"] and family(gpu, "gpu") == "amd_radeon":
		if not DirAccess.dir_exists_absolute("/sys/class/drm"):
			return out
		var cards := Array(DirAccess.get_directories_at("/sys/class/drm")).filter(
			func(entry: String) -> bool: return entry.begins_with("card") and entry.substr(4).is_valid_int())
		if cards.size() == 1:
			var device := "/sys/class/drm/%s/device/" % cards[0]
			if _attribute(device + "vendor") == "0x1002":
				out.vram_bytes = _attribute(device + "mem_info_vram_total").to_int()
	return out


static func hardware(facts: Dictionary = {}) -> Dictionary:
	var gpu := str(facts.get("gpu", RenderingServer.get_video_adapter_name()))
	var kind := str(gpu_codes(gpu, int(facts.get("adapter_type", RenderingServer.get_video_adapter_type()))).gpu_type)
	var os := os_family(str(facts.get("os", OS.get_name())))
	var data := _linux_facts(kind, gpu) if facts.is_empty() and os == "linux" else facts
	var form := str(data.get("form_factor", "unknown"))
	if os == "macos":
		var model := str(facts.model) if facts.has("model") else OS.get_model_name() if facts.is_empty() else ""
		if model.begins_with("MacBook"):
			form = "laptop"
		elif model.begins_with("iMac") or model.begins_with("Macmini") or model.begins_with("MacPro"):
			form = "desktop"
	if GpuCapability.lookup(gpu).id == "steam_deck":
		form = "handheld"
	var capacity := "unknown"
	if kind in ["integrated", "unified"]:
		capacity = "unified" if kind == "unified" else "shared"
	elif kind in ["discrete", "laptop_discrete"]:
		capacity = _band(float(data.get("vram_bytes", 0)) / GIB, [2, 4, 6, 8, 12, 16, 24], Categories.HARDWARE.vram_capacity)
	var ram := float(facts.get("memory_bytes", OS.get_memory_info().get("physical", -1))) / GIB
	return {"cpu_series": cpu_series(str(facts.get("cpu", OS.get_processor_name()))),
		"physical_cores": _band(int(data.get("cores", 0)), [2, 4, 6, 8, 12, 16], Categories.HARDWARE.physical_cores),
		"ram_detail": _band(ram - RAM_ROUNDING_GIB, [4, 8, 12, 16, 24, 32, 48, 64], Categories.HARDWARE.ram_detail),
		"gpu_type": kind, "vram_capacity": capacity,
		"os_series": _os_series(os, str(data.get("version", OS.get_version()))),
		"form_factor": form if form in Categories.HARDWARE.form_factor else "unknown"}


## A dynamic window can vary within one band. Only mark mixed if a class boundary was crossed.
static func scale_bands(target: Vector2i, low: float, high: float) -> Dictionary:
	var scale := "unknown"
	var render := "unknown"
	if low > 0.0 and high >= low and is_finite(high):
		var bounds := [0.5, 0.67, 0.75, 0.99999, 1.0]
		scale = _band(low, bounds, Categories.WORKLOAD.render_scale)
		if scale != _band(high, bounds, Categories.WORKLOAD.render_scale):
			scale = "mixed"
		render = resolution_class(Reconstruction.nominal_input_size(target, low))
		if render != resolution_class(Reconstruction.nominal_input_size(target, high)):
			render = "mixed"
	return {"render_class": render, "render_scale": scale}


static func workload(ctx: Dictionary, gpu: Dictionary) -> Dictionary:
	var size: Vector2i = ctx.get("window_size", Vector2i.ZERO)
	var dimensions := "%dx%d" % [size.x, size.y]
	if size.x <= 0 or size.y <= 0:
		dimensions = "unknown"
	var scale := float(ctx.get("scale_3d", 0.0))
	var bands := scale_bands(ctx.get("viewport_size", Vector2i.ZERO), scale, scale)
	var screen := int(ctx.get("screen", -1))
	var display: Vector2i = ctx.get("screen_size", Vector2i.ZERO)
	var refresh := float(ctx.get("refresh", 0))
	if screen >= 0 and DisplayServer.get_name() != "headless" and screen < DisplayServer.get_screen_count():
		display = DisplayServer.screen_get_size(screen)
		refresh = DisplayServer.screen_get_refresh_rate(screen)
	var out := {"gpu_generation": gpu.gpu_generation, "gpu_model": gpu.gpu_model,
		"window_size": dimensions if dimensions in Categories.WORKLOAD.window_size else "other",
		"display_class": resolution_class(display), "render_class": bands.render_class,
		"refresh_hz": _band(roundf(refresh), [60, 90, 120, 144, 165, 240], Categories.WORKLOAD.refresh_hz),
		"window_mode": WINDOW_MODES.get(ctx.get("window_mode", -1), "unknown"), "scaling": "unknown",
		"render_scale": bands.render_scale, "scene_detail": "unknown", "shadows": "unknown",
		"msaa": MSAA.get(ctx.get("msaa", -1), "unknown"), "graphics_selection": "unknown"}
	for key: String in ["scene_detail", "shadows", "graphics_selection"]:
		if ctx.get(key) in Categories.WORKLOAD[key]:
			out[key] = ctx[key]
	if ctx.has("scaling_mode"):
		for code: String in Categories.WORKLOAD.scaling:
			var constant := "SCALING_3D_MODE_" + code.to_upper()
			if ClassDB.class_has_integer_constant("Viewport", constant) and ClassDB.class_get_integer_constant(
					"Viewport", constant) == ctx.scaling_mode:
				out.scaling = code
				break
	return out
