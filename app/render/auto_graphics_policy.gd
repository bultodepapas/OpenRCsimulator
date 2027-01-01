extends RefCounted
## VQ-07h-A1 (docs/plans/automatic-graphics.md): the one automatic graphics policy. Every threshold and every
## automatic decision lives here; the older entry points (RendererPreference.auto_profile, SceneDetail.recommend,
## first-launch values) delegate to it. Data and geometry stay in render/gpu_capability.gd, which this file reads
## and never the other way round. The A0 decision snapshot (tests/test_auto_graphics_snapshot.gd) pins the output:
## this consolidation must reproduce it exactly; a policy change regenerates it and is reviewed as a diff.

const GpuCapability := preload("res://render/gpu_capability.gd")
const FlightResolutionPolicy := preload("res://render/flight_resolution_policy.gd")

# --- Renderer: Automatic High (Forward+) ---------------------------------------------------------------------
## Estimated High GPU time in ground views at the screen's resolution (at least 1080p) must stay within this budget:
## rel 0.25 at 1080p and 0.63 at 4K. It leaves 1.7x headroom inside a 60 Hz frame for heavier scenes and the
## estimate's error: docs/research/god-test/2026-12-23-graphics-options.md.
const HIGH_BUDGET_MS := 9.6
const MIN_HIGH_VRAM_GB := 4
const MIN_PIXELS := 1920 * 1080
## Frozen when Home opens so the renderer and scene use the same planned output.
static var startup_output_pixels := 0
const AUTO_HIGH_OSES: Array[String] = ["Windows", "Linux"]

# --- Scene detail Automatic -------------------------------------------------------------------------------------
## Estimated throughput tiers (x RTX 3090): below LOW Low, below MEDIUM Medium, else High; Extreme only via extreme().
const SCENE_LOW_BELOW := 0.04
const SCENE_MEDIUM_BELOW := 0.15
const SCENE_FALLBACK := "low"
## A4 Ultra, step 1: Automatic Extreme (the whole 3D tree ring; Lens effects Automatic follows to Ultra) where
## Automatic also picks High and the worst-case scene still fits the High budget. The worst-case protocol (night
## lights, storm, lens rain, planar lake, Extreme) measured up to 1.25x the base High GPU time on the RTX 3090
## (docs/research/visual-quality-implementation/VQ-07/worst-case-2026-11-18). Extreme's own GPU cost was not
## measurable there; it adds instances and draws, so a CPU-thread floor applies. Both floors are provisional.
const EXTREME_WORST_CASE_FACTOR := 1.25
const EXTREME_MIN_VRAM_GB := 8
const EXTREME_MIN_CPU_THREADS := 8
## Leave the full tree ring and expensive shadow filters for desktop cards with headroom. The RTX 3060 Ti (rel 0.60,
## 8 GB) held the flight target at Extreme with a 60 FPS cap: docs/research/god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md.
const EXTREME_MIN_REL := 0.60
const MAX_QUALITY_MIN_REL := 1.50
## Dedicated GPUs below this keep reduced first-launch effects, except those that pass Extreme's gate, which get
## ENHANCED_SETTINGS: one step under the product defaults that stronger cards keep (4x MSAA, standard shadows).
const REDUCED_EFFECTS_BELOW := 0.75
const ENHANCED_SETTINGS := {"msaa_3d": Viewport.MSAA_4X, "shadow_quality": "high"}
## Every card that passes Extreme's gate also gets these. On an RTX 3060 Ti, the slowest such card, both stayed within
## run-to-run noise by day, at sunset, at night and at 1440p: docs/research/god-test/2026-12-23-graphics-options.md.
const EXTREME_EXTRAS := {"aircraft_lighting_quality": "high", "birds": "many"}
## Exact desktop rows only. Extreme also covers slower cards and varies with CPU and output size.
const RUNWAY_GRASS_GPUS: Array[String] = [
	"rtx_3080", "rtx_3080_ti", "rtx_3090", "rtx_3090_ti",
	"rtx_4080", "rtx_4080_super", "rtx_4090", "rtx_5080", "rtx_5090",
	"rx_6800", "rx_6800_xt", "rx_6900_xt", "rx_6950_xt", "rx_7800_xt",
	"rx_7900_gre", "rx_7900_xt", "rx_7900_xtx", "rx_9070_gre", "rx_9070", "rx_9070_xt",
]
const BASIC_SETTINGS := {
	"msaa_3d": Viewport.MSAA_DISABLED, "shadow_quality": "low", "shadow_technique": "projected",
	"shadow_cloud": "off", "runway_meadow": "off", "birds": "few",
}

# Use the lowest detail that retains physical obstacle silhouettes and essential flight cues. Few birds (BASIC_SETTINGS)
# and Automatic flags (Basic at Low detail) stay: on a UHD 630 at 1080p each costs less than the 1 ms a bracketed
# ladder resolves, in flight and in Home (docs/research/god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md).
const LIGHTWEIGHT_SETTINGS := {
	"scene_detail": "low", "tree_detail": "simple", "ground_detail": "simple", "mountain_rainbow": false,
	"advanced_glass": false,
	"shadow_distance": "near", "shadow_softness": "hard",
	"aircraft_lighting_quality": "low", "aircraft_lighting_show_vfx": false,
	"lens_effects": "off", "lens_rain": "off", "lens_grime": "off", "impact_effects": "off",
}

static func is_lightweight(gpu: Dictionary) -> bool:
	if needs_fallback(gpu):
		return false
	var kind := str(gpu.get("class", ""))
	var rel := float(gpu.get("rel", INF))
	return kind == "software" or rel < SCENE_LOW_BELOW \
		or (kind == "integrated" and not str(gpu.get("id", "")).begins_with("apple_") and rel < MSAA_OFF_BELOW)


## Manual Compatibility controls are available on identified hardware GPUs.
## first_run() separately limits automatic enrollment to lightweight devices.
static func compatibility_adaptation(gpu: Dictionary) -> bool:
	return not needs_fallback(gpu) and gpu.get("class", "") in ["integrated", "discrete", "laptop"]


static func basic_settings_active(recommended: Dictionary, current: Dictionary) -> bool:
	if str(current.get("scene_detail", "auto")) not in ["auto", "low"]:
		return false
	var uses_basic_setting := false
	for key: String in BASIC_SETTINGS:
		if recommended.get(key) != BASIC_SETTINGS[key]:
			return false
		if current.get(key) == BASIC_SETTINGS[key]:
			uses_basic_setting = true
	return uses_basic_setting


static func needs_fallback(gpu: Dictionary) -> bool:
	return not bool(gpu.get("matched", false)) or bool(gpu.get("family_only", false))


# --- First-launch display values ---------------------------------------------------------------------------------
## Shared-memory integrated GPUs below this start without MSAA.
const MSAA_OFF_BELOW := 0.10
## Apple GPUs below this (the base M1 and the A18 Pro) start with 2x MSAA; faster ones keep the product 4x. On an M1 at
## native Retina, 2x saved 1.2-1.3 ms of a 15.0-15.4 ms GPU frame: docs/research/god-test/2026-12-23-graphics-options.md.
const APPLE_MSAA_2X_BELOW := 0.06
## GFX-IGPU-01: recognized integrated or software GPUs below SCENE_LOW_BELOW start at this 3D render scale (percent,
## Native reconstruction). On a UHD 630 (0.03x) the basic settings gave 25 flight FPS at 100 % and 39 at 75 %, above
## the 20 FPS real-time floor of the 240 Hz simulation (docs/research/god-test/2026-11-22-linux-uhd630-comparison.md).
const LOW_GPU_RENDER_SCALE := 75
const LOW_GPU_DYNAMIC_TARGET := 30
const LOW_GPU_DYNAMIC_CEILING := 85
## Apple GPUs from about M4 Pro class keep 120 Hz on ProMotion panels; slower chips start capped at 60 fps.
const MAC_120HZ_MIN_REL := 0.18

# --- First-flight measured calibration (render/auto_calibration.gd) --------------------------------------------
const CALIBRATION_FRAME_BUDGET_MS := 1000.0 / 60.0
const CALIBRATION_DOWN_ABOVE := 0.85
const CALIBRATION_UP_BELOW := 0.30
const CALIBRATION_HIGH_REJECT_ABOVE := 1.0
## A5: CPU-bound frames never move Scene detail up, because more detail adds draw calls and instances. A frame is
## CPU-bound when the renderer's CPU p95 (root viewport render CPU + frame setup) exceeds this share of the 60 Hz
## budget, or when the real frame interval p95 exceeds CALIBRATION_INTERVAL_MISS × its floor (60 Hz, or a slower
## VSync display or frame cap), and at least CALIBRATION_INTERVAL_MARGIN_MS over it, while the GPU is below the down
## threshold. Provisional: only the Ryzen 9 5900X + RTX 3090 host has measured render CPU so far.
const CALIBRATION_CPU_BLOCK_UP_ABOVE := 0.4
const CALIBRATION_INTERVAL_MISS := 1.1
const CALIBRATION_INTERVAL_MARGIN_MS := 2.0


## Automatic High. facts: {os, arm64, adapter, pixels}. Returns {profile, reason, gpu, predicted_ms}.
static func renderer(facts: Dictionary) -> Dictionary:
	var os_name := str(facts.get("os", ""))
	if os_name not in AUTO_HIGH_OSES or bool(facts.get("arm64", false)):
		return {profile = "standard", reason = "High is chosen automatically only on Windows and Linux x86_64"}
	var gpu := GpuCapability.lookup(str(facts.get("adapter", "")))
	if needs_fallback(gpu):
		return {profile = "standard", reason = "GPU model could not be identified", gpu = gpu}
	if str(gpu["class"]) in ["integrated", "software"]:
		return {profile = "standard", reason = "%s GPU" % gpu["class"], gpu = gpu}
	# Linux: desktop GPUs only. Hybrid laptops usually present their integrated GPU to OpenGL anyway, and
	# Forward+ driver reports on Linux are thinner, so laptop parts keep Standard there.
	if os_name == "Linux" and str(gpu["class"]) != "discrete":
		return {profile = "standard", reason = "Linux laptop GPU", gpu = gpu}
	if int(gpu.vram_gb) < MIN_HIGH_VRAM_GB:
		return {profile = "standard", reason = "less than %d GB of video memory" % MIN_HIGH_VRAM_GB, gpu = gpu}
	var pixels := maxi(int(facts.get("pixels", 0)), MIN_PIXELS)
	var predicted := GpuCapability.predicted_high_ms(float(gpu.rel), pixels)
	var within := predicted <= HIGH_BUDGET_MS
	return {profile = "high" if within else "standard", gpu = gpu, predicted_ms = predicted,
		reason = "%s: estimated High GPU %.1f ms at %.1f MP (budget %.1f ms)" % [gpu.id, predicted,
			float(pixels) / 1.0e6, HIGH_BUDGET_MS]}


## Automatic Extreme. facts: {os, arm64, adapter, pixels, cpu_threads, forward_plus}; `forward_plus` (default
## true) is false at runtime when High is not actually running. Returns {extreme, reason}.
static func extreme(facts: Dictionary) -> Dictionary:
	var high := renderer(facts)
	if str(high.profile) != "high":
		return {extreme = false, reason = "Automatic does not choose High here"}
	if not bool(facts.get("forward_plus", true)):
		return {extreme = false, reason = "High is not running"}
	var gpu: Dictionary = high.gpu
	if str(gpu["class"]) != "discrete" or float(gpu.rel) < EXTREME_MIN_REL:
		return {extreme = false, reason = "insufficient estimated desktop GPU headroom for Extreme"}
	if int(gpu.vram_gb) < EXTREME_MIN_VRAM_GB:
		return {extreme = false, reason = "less than %d GB of video memory" % EXTREME_MIN_VRAM_GB}
	var threads := int(facts.get("cpu_threads", 0))
	if threads < EXTREME_MIN_CPU_THREADS:
		return {extreme = false, reason = "%d CPU threads (Extreme needs %d)" % [threads, EXTREME_MIN_CPU_THREADS]}
	var worst := float(high.predicted_ms) * EXTREME_WORST_CASE_FACTOR
	return {extreme = worst <= HIGH_BUDGET_MS,
		reason = "estimated worst-case High GPU %.1f ms (budget %.1f ms)" % [worst, HIGH_BUDGET_MS]}


## Scene detail from the capability table only; unknown GPUs return level "" (see scene_detail()).
## `render_pixels` > 1080p (Macs: the native panel after MetalFX) scales the estimate by the extra pixel load.
static func scene_detail_from_capability(adapter: String, render_pixels: int = 0) -> Dictionary:
	var gpu := GpuCapability.lookup(adapter)
	if needs_fallback(gpu):
		return {"level": "", "reason": "", "gpu": gpu}
	var reference := GpuCapability.REFERENCE_PIXELS
	var rel := float(gpu.rel) * minf(1.0, float(reference) / float(maxi(render_pixels, reference)))
	var kind := str(gpu["class"])
	var level := "low" if kind == "software" or rel < SCENE_LOW_BELOW else (
		"medium" if rel < SCENE_MEDIUM_BELOW else "high")
	# `reason` reuses Settings' translated categories; `detail` carries the table entry for logs and tools.
	var reason := "software renderer" if kind == "software" else ("integrated GPU" if kind == "integrated" else (
		"entry-level GPU" if level != "high" else "dedicated GPU"))
	return {"level": level, "reason": reason, "detail": "%s (estimated %.2f× RTX 3090)" % [gpu.id, rel], "gpu": gpu}


## Unknown models always start at Low, including family-only matches.
static func scene_detail(adapter: String, _vendor: String, render_pixels: int = 0,
		extreme_facts: Dictionary = {}) -> Dictionary:
	var capable := scene_detail_from_capability(adapter, render_pixels)
	if str(capable.level).is_empty():
		return {level = SCENE_FALLBACK, reason = "no GPU reported" if adapter.is_empty() else "unrecognized GPU"}
	if str(capable.level) == "high" and not extreme_facts.is_empty():
		var facts := extreme_facts.duplicate()
		facts["adapter"] = adapter
		var top := extreme(facts)
		if bool(top.extreme):
			return {level = "extreme", reason = capable.reason, detail = "%s; Extreme: %s" % [capable.detail, top.reason]}
	return {level = capable.level, reason = capable.reason, detail = capable.detail}


## A native fullscreen fits small panels. Larger desktops get a 1080p window, leaving space
## for window chrome. Apple Silicon Retina presents at native resolution.
static func first_display(screen: Vector2i, native_retina: bool, usable: Vector2i = Vector2i.ZERO) -> Dictionary:
	if native_retina:
		return {"window_mode": "borderless"}
	if screen.x <= 0 or screen.y <= 0:
		return {}
	var available := usable if usable.x > 0 and usable.y > 0 else screen
	# Match the title-bar and recovery-control margins applied to windowed resolutions by AppRoot.
	if available.x >= 1920 + 32 and available.y >= 1080 + 64:
		return {"window_resolution": "1920x1080"}
	return {"window_mode": "borderless"}


static func output_pixels(screen: Vector2i, config: Dictionary, window: Vector2i) -> int:
	var size := window
	if str(config.get("window_mode", "")) == "borderless":
		size = screen
	else:
		var dimensions := str(config.get("window_resolution", "auto")).split("x")
		if dimensions.size() == 2:
			size = Vector2i(int(dimensions[0]), int(dimensions[1]))
	return maxi(size.x, 0) * maxi(size.y, 0)


## First install and Restore share this bundle. Manual values are persisted by DisplayPreferences.
static func first_run(adapter: String, os_name: String = "", screen_scale: float = 1.0, refresh_hz: float = 60.0,
		facts: Dictionary = {}) -> Dictionary:
	var screen: Vector2i = facts.get("screen", Vector2i.ZERO)
	var arm64 := bool(facts.get("arm64", false))
	var gpu := GpuCapability.lookup(adapter)
	var apple := str(gpu.id).begins_with("apple_")
	var retina := (arm64 or apple) and GpuCapability.mac_native_target(os_name, screen_scale)
	var settings := first_display(screen, retina, facts.get("usable", Vector2i.ZERO))
	var target_pixels := int(facts.get("output_pixels", output_pixels(screen, settings, screen)))
	if retina and refresh_hz > 61.0 and float(gpu.rel) < MAC_120HZ_MIN_REL:
		settings["max_fps"] = 60
	var gpu_class := str(gpu["class"])
	var low_end_discrete := gpu_class in ["discrete", "laptop"] and not needs_fallback(gpu) \
		and float(gpu.rel) < SCENE_MEDIUM_BELOW
	var uses_retina_metalfx := retina and bool(facts.get("metalfx_spatial_available", false))
	# Fresh profiles and Restore use VSync. Do not suggest a target the menu blocks.
	var target_available := FlightResolutionPolicy.pacing_reason(
		LOW_GPU_DYNAMIC_TARGET, int(settings.get("max_fps", 0)), true, refresh_hz).is_empty()
	if is_lightweight(gpu) and not retina:
		settings.merge(BASIC_SETTINGS, true)
		settings.merge(LIGHTWEIGHT_SETTINGS, true)
		settings["render_scale"] = LOW_GPU_RENDER_SCALE
		if not target_available or not compatibility_adaptation(gpu):
			return settings
		if bool(facts.get("dynamic_resolution_supported", false)):
			settings["dynamic_resolution_fps"] = LOW_GPU_DYNAMIC_TARGET
			settings["render_scale"] = LOW_GPU_DYNAMIC_CEILING
		elif bool(facts.get("compatibility_adaptation_supported", false)):
			settings["dynamic_resolution_fps"] = LOW_GPU_DYNAMIC_TARGET
		return settings
	if target_available and bool(facts.get("dynamic_resolution_supported", false)) and not uses_retina_metalfx \
			and (gpu_class == "integrated" or low_end_discrete):
		settings.merge({"dynamic_resolution_fps": LOW_GPU_DYNAMIC_TARGET, "render_scale": LOW_GPU_DYNAMIC_CEILING})
	if needs_fallback(gpu) or gpu_class == "software" or float(gpu.rel) < SCENE_LOW_BELOW:
		settings.merge(BASIC_SETTINGS)
		# A recognized shared-memory GPU this slow is pixel-bound; an unknown GPU keeps full resolution.
		if not settings.has("render_scale") and not needs_fallback(gpu) and gpu_class in ["integrated", "software"]:
			settings["render_scale"] = LOW_GPU_RENDER_SCALE
		return settings
	if apple or str(gpu.id).begins_with("adreno_"):
		if apple and float(gpu.rel) < APPLE_MSAA_2X_BELOW:
			settings["msaa_3d"] = Viewport.MSAA_2X
		return settings
	if gpu_class == "integrated":
		settings["msaa_3d"] = Viewport.MSAA_DISABLED if float(gpu.rel) < MSAA_OFF_BELOW else Viewport.MSAA_2X
		settings["shadow_quality"] = "low"
		return settings
	# The requested preference survives renderer restarts. Flight still requires desktop Forward+.
	if os_name in AUTO_HIGH_OSES and not arm64 and gpu_class == "discrete" and gpu.id in RUNWAY_GRASS_GPUS:
		settings["ground_detail"] = "ultra"
		settings["interactive_grass"] = "high"
	var passes_extreme := bool(extreme({adapter = adapter, os = os_name, pixels = target_pixels, arm64 = arm64,
		cpu_threads = int(facts.get("cpu_threads", 0)), forward_plus = bool(facts.get("forward_plus", false))}).extreme)
	if passes_extreme:
		settings.merge(EXTREME_EXTRAS)
	if float(gpu.rel) < REDUCED_EFFECTS_BELOW:
		if passes_extreme:
			settings.merge(ENHANCED_SETTINGS)
		else:
			settings["msaa_3d"] = Viewport.MSAA_DISABLED if float(gpu.rel) < SCENE_MEDIUM_BELOW else Viewport.MSAA_2X
			settings["shadow_quality"] = "low" if float(gpu.rel) < SCENE_MEDIUM_BELOW else "medium"
	elif float(gpu.rel) >= MAX_QUALITY_MIN_REL and passes_extreme:
		settings.merge({"msaa_3d": Viewport.MSAA_8X, "shadow_quality": "ultra", "shadow_distance": "far"})
	return settings


## The complete automatic bundle for given hardware inputs: {adapter, os, arm64, screen: Vector2i, scale, refresh,
## cpu_threads, forward_plus, dynamic_resolution_supported, metalfx_spatial_available}. Returns {renderer,
## scene_detail, first_run, reasons}. Measured calibration is applied by its consumers.
## Without cpu_threads, Extreme is never chosen; `forward_plus` false (High not running, e.g. a
## saved Standard mode) keeps it at High.
static func decide(inputs: Dictionary) -> Dictionary:
	var adapter := str(inputs.get("adapter", ""))
	var os_name := str(inputs.get("os", ""))
	var screen: Vector2i = inputs.get("screen", Vector2i.ZERO)
	var scale := float(inputs.get("scale", 1.0))
	var arm64 := bool(inputs.get("arm64", false))
	var display := first_display(screen, GpuCapability.mac_native_target(os_name, scale) and arm64, inputs.get("usable", Vector2i.ZERO))
	var pixels := int(inputs.get("output_pixels", output_pixels(screen, display, screen)))
	var facts := {os = os_name, arm64 = arm64, adapter = adapter, pixels = pixels,
		cpu_threads = int(inputs.get("cpu_threads", 0)), forward_plus = bool(inputs.get("forward_plus", true))}
	var chosen_renderer := renderer(facts)
	# Retina Macs judge Scene detail at the pixels rendered under Automatic MetalFX (AGENTS display exception).
	var spatial_available := bool(inputs.get("metalfx_spatial_available", false))
	var render_pixels := GpuCapability.mac_render_pixels(screen, -1.0 if spatial_available else 1.0) \
		if GpuCapability.mac_native_target(os_name, scale) and arm64 else pixels
	var scene := scene_detail(adapter, "", render_pixels, facts)
	return {"renderer": str(chosen_renderer.profile), "scene_detail": str(scene.level),
		"first_run": first_run(adapter, os_name, scale, float(inputs.get("refresh", 60.0)),
			{screen = screen, usable = inputs.get("usable", Vector2i.ZERO), cpu_threads = facts.cpu_threads,
			forward_plus = facts.forward_plus, output_pixels = pixels, arm64 = arm64,
			dynamic_resolution_supported = bool(inputs.get("dynamic_resolution_supported", false)),
			compatibility_adaptation_supported = bool(inputs.get("compatibility_adaptation_supported", false)),
			metalfx_spatial_available = spatial_available}),
		"reasons": {"renderer": str(chosen_renderer.reason), "scene_detail": str(scene.get("detail", scene.reason))}}
