## UI-39-S2: how many built Home models a device keeps.
## Home kept three models on every device. The roster has 15 vehicles, so arrow navigation never
## returned to a kept model: 0 hits in 30 steps on a 64 GB / 24 GB desktop. Keeping all 15 default
## models there cost about 0.9 GB of video and 0.45 GB of system memory, and every later step drew in
## 15–42 ms (docs/research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md).
## The tier raises the limit only where memory is plentiful. Under memory pressure Home returns to the
## base limit. Headless runs and unknown devices keep the base limit.
extends RefCounted

const GpuCapability := preload("res://render/gpu_capability.gd")
const GIB := 1024 * 1024 * 1024
const BASE := 3
const MEDIUM := 8
## All default vehicles plus a few recent paints.
const HIGH := 20
## Keeping more than BASE stops when free system memory or graphics headroom falls below these.
const RAM_FLOOR := 2 * GIB
const VIDEO_FLOOR := 3 * GIB / 2

## Tests set a limit; OPENRC_HOME_PREVIEW_MODELS=<n> does the same at launch for A/B measurements.
static var override := -1
## Tests replace the pressure reading.
static var pressure_probe := Callable()
static var _limit := -1
static var _gpu := {}


static func limit() -> int:
	if override > 0:
		return override
	if _limit < 0:
		var requested := OS.get_environment("OPENRC_HOME_PREVIEW_MODELS")
		if requested.is_valid_int() and int(requested) >= 1:
			_limit = clampi(int(requested), 1, 64)
		elif DisplayServer.get_name() == "headless":
			_limit = BASE
		else:
			_limit = tier_limit(OS.get_memory_info(), _device_gpu())
	return _limit


## The retained-model limit for a device. Unified-memory Macs report an integrated GPU.
static func tier_limit(memory: Dictionary, gpu: Dictionary) -> int:
	var physical := int(memory.get("physical", 0))
	if physical <= 0 or not gpu.get("matched", false) or gpu.get("family_only", false):
		return BASE
	var vram := int(gpu.get("vram_gb", 0))
	match str(gpu.get("class", "")):
		"discrete", "laptop":
			if vram >= 8 and physical >= 16 * GIB:
				return HIGH
			if vram >= 4 and physical >= 12 * GIB:
				return MEDIUM
		"integrated":
			if physical >= 16 * GIB:
				return MEDIUM
	return BASE


static func pressure() -> bool:
	if pressure_probe.is_valid():
		return bool(pressure_probe.call())
	if DisplayServer.get_name() == "headless":
		return false
	return under_pressure(OS.get_memory_info(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		_device_gpu())


## True when retaining models beyond BASE would leave too little memory. Integrated graphics share
## system memory, so the system floor covers them.
static func under_pressure(memory: Dictionary, video_used: int, gpu: Dictionary) -> bool:
	var available := int(memory.get("available", -1))
	if available < 0:
		available = int(memory.get("free", -1))
	if available >= 0 and available < RAM_FLOOR:
		return true
	var vram := int(gpu.get("vram_gb", 0)) * GIB
	return str(gpu.get("class", "")) in ["discrete", "laptop"] and vram > 0 and video_used > 0 and vram - video_used < VIDEO_FLOOR


static func _device_gpu() -> Dictionary:
	if _gpu.is_empty():
		_gpu = GpuCapability.lookup(RenderingServer.get_video_adapter_name())
	return _gpu
