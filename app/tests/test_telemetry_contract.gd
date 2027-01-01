# TELEM-02/04: the client wire contract, hardware classification and frame windows against the canonical schema
# and synthetic fixture generated in research/telemetry (generate_contracts.py, generate_examples.py).
# Run: godot --headless --path . --script res://tests/test_telemetry_contract.gd
extends SceneTree

const Contract := preload("res://telemetry/telemetry_contract.gd")
const Hardware := preload("res://telemetry/telemetry_hardware.gd")
const FrameWindow := preload("res://telemetry/telemetry_frame_window.gd")
const VehicleRoster := preload("res://app_state/vehicle_roster.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")

var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	var research := ProjectSettings.globalize_path("res://").path_join("../research/telemetry").simplify_path()
	var schema: Variant = JSON.parse_string(FileAccess.get_file_as_string(research.path_join("contracts/batch.schema.json")))
	var example: Variant = JSON.parse_string(FileAccess.get_file_as_string(research.path_join("examples/batch.json")))
	_check("canonical schema and example are readable", schema is Dictionary and example is Dictionary)
	if schema is Dictionary and example is Dictionary:
		_schema_parity(schema)
		_golden(_integers(example))
	_rejections()
	_audience()
	_releases()
	_hardware()
	_details()
	_windows()
	print("all telemetry contract checks passed" if _failures == 0 else "%d failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _schema_parity(schema: Dictionary) -> void:
	var properties: Dictionary = schema["properties"]
	var build: Dictionary = properties["build"]["properties"]
	# The receiver accepts older releases. The client sends only the current version.
	var versions: Array = properties["schema_version"]["enum"]
	var current: Dictionary = schema["allOf"][0]
	_check("schema and notice versions match", versions.max() == Contract.SCHEMA_VERSION
		and int(current["if"]["properties"]["schema_version"]["const"]) == Contract.SCHEMA_VERSION
		and current["then"]["properties"]["notice_version"]["const"] == Contract.NOTICE_VERSION
		and Contract.NOTICE_VERSION in properties["notice_version"]["enum"]
		and build["engine_minor"]["const"] == Contract.ENGINE_MINOR, str(versions))
	_check("the current version requires physics_backend in activity summaries",
		current["then"]["properties"]["events"]["items"]["then"]["required"] == ["physics_backend"])
	var pattern := str(build["release_id"]["pattern"])
	_check("release pattern is the schema pattern", pattern == Contract.RELEASE_PATTERN, pattern)
	var context: Dictionary = properties["context"]["properties"]
	_check("context keys match in order", Array(context.keys()) == Array(Contract.CONTEXT_KEYS) + ["workload"], str(context.keys()))
	for key: String in Contract.CONTEXT_KEYS:
		_check("context %s values match" % key, Array(context[key]["enum"]) == Array(Contract.CONTEXT_VALUES[key]))
	var events: Array = properties["events"]["items"]["oneOf"]
	_categories(context.workload.properties, Contract.Categories.WORKLOAD)
	_categories(events[0].properties.hardware.properties, Contract.Categories.HARDWARE)
	var audience: Dictionary = events[0]["properties"]["audience"]["properties"]
	_check("audience keys match", Array(audience.keys()) == Array(Contract.AUDIENCE_KEYS))
	_check("language catalogues match", Array(audience["ui_language"]["enum"]) == Array(Contract.LANGUAGES)
		and Array(audience["system_language"]["enum"]) == Array(Contract.LANGUAGES))
	var performance: Dictionary = events[1]["properties"]
	var activity: Dictionary = events[2]["properties"]
	var vehicles: Array = performance["vehicle_id"]["enum"]
	_check("stock vehicle list matches the schema", vehicles.slice(3) == Array(Contract.STOCK_VEHICLES)
		and vehicles.slice(0, 3) == ["none", "custom", "unknown"], str(vehicles))
	_check("performance keys match", Array(performance.keys()) == Array(Contract.PERFORMANCE_KEYS))
	_check("activity keys match", Array(activity.keys()) == Array(Contract.ACTIVITY_KEYS))
	_check("physics backends match", Array(activity["physics_backend"]["enum"]) == Array(Contract.PHYSICS_BACKENDS))
	var accepted: Array = events[2]["allOf"][0]["else"]["properties"]["vehicle_id"]["enum"]
	_check("fixed-wing classifier list matches", accepted == Array(Contract.FIXED_WING_VEHICLES))
	_check("error categories match", Array(events[3]["properties"]["category"]["enum"]) == Array(Contract.ERROR_CATEGORIES))
	var pilot: Dictionary = events[4]["properties"]
	_check("pilot progress matches the closed schema", pilot["name"]["const"] == "pilot_progress"
		and Array(pilot.keys()) == Array(Contract.PILOT_KEYS)
		and Array(pilot["vehicle_id"]["enum"]) == Array(Contract.FIXED_WING_VEHICLES)
		and Array(pilot["milestone"]["enum"]) == Array(Contract.PILOT_MILESTONES))
	_check("modes, phases, outcomes match", Array(performance["mode"]["enum"]) == Array(Contract.MODES)
		and Array(performance["phase"]["enum"]) == Array(Contract.PHASES) and Array(activity["outcome"]["enum"]) == Array(Contract.OUTCOMES))
	# A new stock vehicle must reach the schema (and the receiver) before players can fly it with telemetry on.
	var missing := PackedStringArray()
	for id: String in VehicleRoster.ids():
		if not Catalog.canonical_id(id) in Contract.STOCK_VEHICLES:
			missing.append(id)
	_check("every Home-selectable vehicle is a schema stock vehicle", missing.is_empty(), str(missing))


func _categories(properties: Dictionary, values: Dictionary) -> void:
	_check("closed technical fields", properties.keys() == values.keys())
	for key: String in values:
		_check("closed values for " + key, properties[key].enum == values[key])


## The fixture rebuilt from the client's own builders must equal the generated example byte for byte (compactly).
func _golden(example: Dictionary) -> void:
	_check("generated example passes the client check", Contract.check_batch(example) == "", Contract.check_batch(example))
	var window := FrameWindow.new()
	for i: int in 1800:
		window.record(16667 if i < 1200 else 16666, 1)
	var event := window.event(1, "flight", Contract.vehicle_id("f4u-corsair-250"), "steady", true)
	var batch := {"schema_version": Contract.SCHEMA_VERSION, "notice_version": Contract.NOTICE_VERSION,
		"session_id": "a".repeat(32), "batch_id": "b".repeat(32),
		"build": {"release_id": "v0.2.7", "channel": "stable", "engine_minor": "4.8"},
		"context": Hardware.context({"os": "Windows", "architecture": "x86_64", "cpu": "Intel(R) Core(TM) i7-9700K",
			"threads": 12, "memory_bytes": 17179869184, "gpu": "NVIDIA GeForce RTX 3090", "renderer": "gl_compatibility",
			"driver": "opengl3", "window_size": Vector2i(1920, 1080), "vsync": DisplayServer.VSYNC_ENABLED, "max_fps": 60,
			"graphics_profile": "custom", "input_class": "rc"}),
		"events": [event]}
	_check("client-built batch encodes exactly like the generated example",
		Contract.encode(batch) == Contract.encode(example), Contract.encode(batch).get_string_from_utf8())


func _audience() -> void:
	var batch := _valid()
	var start: Dictionary = batch.events[0]
	start.audience = {"ui_language": "es", "system_language": "en"}
	_check("closed audience on a session start", Contract.check_batch(batch) == "")
	for field: String in Contract.AUDIENCE_KEYS:
		var missing := start.duplicate(true)
		missing.audience.erase(field)
		_check("rejects missing " + field, Contract.check_event(missing) != "")
	for change: Dictionary in [{"country": "co"}, {"country": "unknown"}, {"country": null},
			{"ui_language": "es_CO"}, {"system_language": "en-US"}, {"locale": "en_CA"}]:
		var invalid := start.duplicate(true)
		invalid.audience.merge(change, true)
		_check("rejects invalid audience " + str(change), Contract.check_event(invalid) != "")
	start.audience = {"ui_language": "other", "system_language": "unknown"}
	_check("audience fallbacks", Contract.check_batch(batch) == "")
	start.audience = null
	_check("rejects null audience", Contract.check_batch(batch) != "")


func _rejections() -> void:
	var base := _valid()
	var checked := Contract.checked_encoding(base)
	_check("sealed bytes match the validated wire encoding", checked.error == "" and checked.body == Contract.encode(base))
	_check("invalid batches expose no wire bytes", not Contract.checked_encoding({}).has("body"))
	_check("valid base batch", Contract.check_batch(base) == "", Contract.check_batch(base))
	var cases := {
		"missing workload": func(b: Dictionary) -> void: b.context.erase("workload"),
		"missing hardware": func(b: Dictionary) -> void: b.events[0].erase("hardware"),
		"adapter name": func(b: Dictionary) -> void: b.context.workload.gpu_model = "NVIDIA GeForce RTX 3090",
		"unapproved hardware": func(b: Dictionary) -> void: b.events[0].hardware.serial = "private",
		"extra top-level key": func(b: Dictionary) -> void: b["extra"] = 1,
		"missing context key": func(b: Dictionary) -> void: b.context.erase("vsync"),
		"unknown enum": func(b: Dictionary) -> void: b.context.gpu_family = "nvidia_rtx_4090",
		"float seq": func(b: Dictionary) -> void: b.events[0].seq = 1.0,
		"uppercase session id": func(b: Dictionary) -> void: b.session_id = "A".repeat(32),
		"wrong engine": func(b: Dictionary) -> void: b.build.engine_minor = "4.9",
		"no events": func(b: Dictionary) -> void: b.events = [],
		"seventeen events": _seventeen_events,
		"sequence not increasing": func(b: Dictionary) -> void: b.events = [Contract.session_started(2), Contract.session_started(2)],
		"histogram count mismatch": func(b: Dictionary) -> void: b.events[1].interval_histogram[0] += 1,
		"histogram duration impossible": func(b: Dictionary) -> void: b.events[1].interval_sum_us = 1,
		"complete window under 30 s": _short_complete_window,
		"rendered frames with unavailable counter": func(b: Dictionary) -> void: b.events[1].draw_counter_status = "unavailable",
		"gpu value while not measured": func(b: Dictionary) -> void: b.events[1].gpu_ms = 1.5,
		"fixed-wing counts on unsupported": func(b: Dictionary) -> void: b.events[2].classification = "unsupported",
		"fixed-wing classifier on a car": func(b: Dictionary) -> void: b.events[2].vehicle_id = "mt8-bisonte",
		"null counts on accepted fixed wing": func(b: Dictionary) -> void: b.events[2].takeoffs = null,
		"active seconds over the slice": func(b: Dictionary) -> void: b.events[2].active_seconds = 1801,
		"unknown error category": func(b: Dictionary) -> void: b.events[3].category = "segfault",
		"none vehicle in an activity": func(b: Dictionary) -> void: b.events[2].vehicle_id = "none",
		"activity without physics_backend": func(b: Dictionary) -> void: b.events[2].erase("physics_backend"),
		"refusal text as physics_backend": func(b: Dictionary) -> void:
			b.events[2].physics_backend = "mirrored source differs: app/sim/simulation.gd",
		"v1 batch from the client": func(b: Dictionary) -> void: b.schema_version = 1,
		"v2 batch from the client": func(b: Dictionary) -> void:
			b.schema_version = 2
			b.notice_version = "2026-11-20",
		"pilot event with raw time": func(b: Dictionary) -> void: b.events[4].time_s = 1,
		"unknown milestone": func(b: Dictionary) -> void: b.events[4].milestone = "other",
		"missing milestone": func(b: Dictionary) -> void: b.events[4].erase("milestone"),
		"pilot event on a helicopter": func(b: Dictionary) -> void: b.events[4].vehicle_id = "xcell-60-research",
		"pilot event on a custom model": func(b: Dictionary) -> void: b.events[4].vehicle_id = "custom",
	}
	for label: String in cases:
		var candidate := base.duplicate(true)
		(cases[label] as Callable).call(candidate)
		_check("rejects " + label, Contract.check_batch(candidate) != "")
	var unsupported := base.duplicate(true)
	unsupported.events[2].vehicle_id = "mt8-bisonte"
	unsupported.events[2].classification = "unsupported"
	for key: String in ["takeoffs", "landings", "aircraft_crashes"]:
		unsupported.events[2][key] = null
	_check("accepts an unsupported activity with null counts", Contract.check_batch(unsupported) == "")
	var gasser := base.duplicate(true)
	gasser.events[1].vehicle_id = Contract.vehicle_id("big-gasser-123")
	gasser.events[2].vehicle_id = Contract.vehicle_id("big-gasser-123")
	_check("Big Gasser keeps its own identity in performance and fixed-wing activity",
		gasser.events[1].vehicle_id == "big-gasser-123" and Contract.check_batch(gasser) == "")
	var big := base.duplicate(true)
	big.events = []
	for i: int in 16:
		var w: Dictionary = base.events[1].duplicate(true)
		w.seq = i + 1
		big.events.append(w)
	_check("sixteen windows stay under 32 KiB", Contract.check_batch(big) == "" and Contract.encode(big).size() < Contract.MAX_BODY_BYTES)
	_check("vehicle ids: custom wins, unknown for unlisted", Contract.vehicle_id("f4u-corsair-250", true) == "custom"
		and Contract.vehicle_id("my-own-plane") == "unknown" and Contract.vehicle_id("mt8-bisonte") == "mt8-bisonte")
	var id := Contract.random_id()
	_check("random ids are 32 lowercase hex", RegEx.create_from_string(Contract.ID_PATTERN).search(id) != null and id != Contract.random_id())


func _releases() -> void:
	for tag: String in ["v0.2.8", "v0.1.0-rc2", "v0.1.9-beta.1", "v0.2.0-rc.10", "v12.0.3-alpha7"]:
		_check("release %s accepted" % tag, Contract.valid_release(tag))
	for tag: String in ["0.2.8", "v0.2.8+3.gabc1234", "v0.2.8-dirty", "v0.2", "export-manual", "v0.2.8-rc", "v0.2.8\n", "v0.2.8-preview1"]:
		_check("release %s refused" % tag.c_escape(), not Contract.valid_release(tag))


func _details() -> void:
	var discrete := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var integrated := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	var gpu := Hardware.gpu_codes("NVIDIA GeForce RTX 3060 Laptop GPU", discrete)
	_check("mobile model stays separate", gpu.gpu_model == "rtx_3060_laptop" and gpu.gpu_type == "laptop_discrete", str(gpu))
	_check("rare variants keep only generation", Hardware.gpu_codes("GeForce RTX 4070 Ti SUPER", discrete)
		== {"gpu_model": "unknown", "gpu_type": "discrete", "gpu_generation": "rtx_40"})
	_check("Radeon generations", Hardware.gpu_codes("AMD Radeon RX 6600", discrete).gpu_generation == "rx_6000"
		and Hardware.gpu_codes("AMD Radeon RX 580", discrete).gpu_generation == "rx_500")
	var facts := {"gpu": "NVIDIA GeForce RTX 3060", "adapter_type": discrete, "os": "Windows",
		"version": "10.0.22631", "cores": 6, "cpu": "Intel(R) Core(TM) i5-12400", "memory_bytes": 24 * 1073741824}
	var info := Hardware.hardware(facts)
	_check("catalogue memory never becomes capacity", info.vram_capacity == "unknown" and info.ram_detail == "17_24")
	_check("CPU and OS stay grouped", info.cpu_series == "intel_core_11_12" and info.physical_cores == "5_6"
		and info.os_series == "windows_11", str(info))
	facts.vram_bytes = 12 * 1073741824
	_check("measured dedicated VRAM", Hardware.hardware(facts).vram_capacity == "9_12")
	facts.merge({"gpu": "Intel(R) UHD Graphics 630", "adapter_type": integrated}, true)
	_check("integrated memory is shared", Hardware.hardware(facts).vram_capacity == "shared")
	facts.merge({"gpu": "Apple M1 Pro", "os": "macOS", "model": "MacBookPro18,3", "cpu": "Apple M1 Pro", "version": "27.0.1"}, true)
	info = Hardware.hardware(facts)
	_check("unified memory and Mac form factor", info.vram_capacity == "unified" and info.form_factor == "laptop"
		and info.cpu_series == "apple_m1" and info.os_series == "macos_27" and not str(info).contains("MacBook"), str(info))
	var workload := Hardware.workload({"window_size": Vector2i(1815, 1000), "screen_size": Vector2i(3840, 2160),
		"viewport_size": Vector2i(2560, 1440), "scale_3d": 0.75, "refresh": 143.98,
		"scaling_mode": Viewport.SCALING_3D_MODE_FSR2, "msaa": Viewport.MSAA_4X,
		"window_mode": Window.MODE_FULLSCREEN, "shadows": "private", "scene_detail": "extreme"}, gpu)
	_check("display, window and internal estimate are independent", workload.window_size == "other"
		and workload.display_class == "2160p" and workload.render_class == "1080p" and workload.render_scale == "68_75"
		and workload.refresh_hz == "121_144" and workload.scaling == "fsr2" and workload.msaa == "4x"
		and workload.window_mode == "fullscreen" and workload.shadows == "unknown" and workload.scene_detail == "extreme",
		str(workload))
	_check("dynamic bands change independently", Hardware.scale_bands(Vector2i(2560, 1440), 0.7, 0.8)
		== {"render_scale": "mixed", "render_class": "1080p"})


func _hardware() -> void:
	var cases := [
		["cpu", "Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz", "intel_core"],
		["cpu", "AMD Ryzen 9 5950X 16-Core Processor", "amd_ryzen"],
		["cpu", "Apple M1", "apple_silicon"],
		["cpu", "Intel(R) Xeon(R) W-2295", "other"],
		["cpu", "", "unknown"],
		["gpu", "NVIDIA GeForce RTX 3090", "nvidia_rtx"],
		["gpu", "NVIDIA GeForce GTX 1060 6GB", "nvidia_gtx"],
		["gpu", "AMD Radeon RX 6800 XT", "amd_radeon"],
		["gpu", "Intel(R) Arc(TM) A770 Graphics", "intel_arc"],
		["gpu", "Intel(R) UHD Graphics 630", "intel_integrated"],
		["gpu", "Intel(R) Graphics", "intel_integrated"],
		["gpu", "Mesa Intel(R) Xe Graphics (TGL GT2)", "intel_integrated"],
		["gpu", "Intel(R) Arc(TM) Graphics", "intel_arc"],
		["gpu", "AMD Custom GPU 0405 (RADV VANGOGH)", "amd_radeon"],
		["gpu", "AMD Radeon RX 7800 XT (RADV NAVI32)", "amd_radeon"],
		["gpu", "Intel UHD Graphics / NVIDIA GeForce RTX 3060", "other"],
		["gpu", "Apple M2 Pro", "apple_silicon"],
		["gpu", "llvmpipe (LLVM 15.0.7, 256 bits)", "software"],
		["gpu", "NVIDIA GeForce RTX GTX hybrid", "other"],
		["gpu", "Microsoft Basic Render Driver", "other"],
	]
	for c: Array in cases:
		var got := Hardware.family(c[1], c[0])
		_check("%s %s -> %s" % [c[0], c[1], c[2]], got == c[2], got)
	_check("threads buckets", Hardware.threads_bucket(4) == "le4" and Hardware.threads_bucket(8) == "5_8"
		and Hardware.threads_bucket(16) == "9_16" and Hardware.threads_bucket(32) == "17_plus" and Hardware.threads_bucket(0) == "unknown")
	var gib := 1073741824
	_check("memory buckets use usable bytes", Hardware.ram_bucket(16 * gib) == "9_16" and Hardware.ram_bucket(int(15.7 * gib)) == "9_16"
		and Hardware.ram_bucket(int(7.8 * gib)) == "5_8" and Hardware.ram_bucket(32 * gib) == "17_32"
		and Hardware.ram_bucket(4 * gib) == "le4" and Hardware.ram_bucket(128 * gib) == "65_plus" and Hardware.ram_bucket(-1) == "unknown")
	var bands := {Vector2i(1920, 1080): "1080p", Vector2i(2560, 1440): "1440p", Vector2i(3840, 2160): "2160p",
		Vector2i(1280, 720): "below1080p", Vector2i(1366, 768): "below1080p", Vector2i(5120, 2880): "above2160p",
		Vector2i(1920, 1200): "1080p", Vector2i(1920, 1009): "1080p", Vector2i(2560, 1080): "1080p",
		Vector2i(2560, 1600): "1440p", Vector2i(2880, 1864): "1440p", Vector2i(3440, 1440): "1440p",
		Vector2i(3024, 1964): "2160p", Vector2i(3456, 2234): "2160p", Vector2i(3200, 1800): "2160p",
		Vector2i.ZERO: "unknown", Vector2i(0, 1080): "unknown"}
	var wrong := []
	for size: Vector2i in bands:
		if Hardware.resolution_class(size) != bands[size]:
			wrong.append("%s -> %s" % [size, Hardware.resolution_class(size)])
	_check("resolution classes are pixel-count bands (16:10, MacBook panels, ultrawide, windowed)", wrong.is_empty(),
		str(wrong))
	_check("vsync and frame cap", Hardware.vsync(DisplayServer.VSYNC_MAILBOX) == "mailbox" and Hardware.vsync(-1) == "unknown"
		and Hardware.fps_cap(0) == "unlimited" and Hardware.fps_cap(30) == "le30" and Hardware.fps_cap(144) == "121_plus")
	_check("platform names map explicitly", Hardware.os_family("macOS") == "macos" and Hardware.os_family("FreeBSD") == "other"
		and Hardware.architecture("arm64") == "arm64" and Hardware.architecture("x86_32") == "other"
		and Hardware.driver("d3d12") == "d3d12" and Hardware.renderer("dummy") == "unknown")
	var live := Hardware.context()
	_check("the engine context is closed and valid", Contract.check_context(live) == "", str(live))


func _windows() -> void:
	var w := FrameWindow.new()
	_check("10 ms and 50 ms draws", w.record(10000, 1) == FrameWindow.RECORDED and w.record(50000, 1) == FrameWindow.RECORDED
		and w.interval_sum_us == 60000 and w.rendered_frames == 2 and w.histogram == [0, 1, 0, 1, 0, 0, 0, 0])
	_check("an interval over five seconds is excluded, never clamped", w.record(5000001, 1) == FrameWindow.EXCLUDED
		and w.excluded == 1 and w.interval_count == 2)
	_check("exactly five seconds is a hitch, not a gap", w.record(5000000, 1) == FrameWindow.RECORDED and w.histogram[7] == 1)
	_check("bad input is refused", w.record(0, 1) == FrameWindow.INVALID and w.record(10, -2) == FrameWindow.INVALID)
	var full := FrameWindow.new()
	for i: int in 12:
		full.record(5000000, 1)
	var before := full.interval_sum_us
	_check("the 60 s hard bound refuses without changing counters", full.record(1, 1) == FrameWindow.FULL and full.interval_sum_us == before)
	var unknown := FrameWindow.new()
	unknown.record(16000, -1)
	var event := unknown.event(4, "home", "none", "warmup", true)
	_check("an unavailable draw counter sends null, and short windows are never complete", event.rendered_frames == null
		and event.draw_counter_status == "unavailable" and event.window_complete == false and event.seq == 4)
	_check("an empty window has no event", FrameWindow.new().event(1, "home", "none", "steady", false).is_empty())


func _valid() -> Dictionary:
	var window := FrameWindow.new()
	for i: int in 1800:
		window.record(16667 if i < 1200 else 16666, 1)
	return {"schema_version": Contract.SCHEMA_VERSION, "notice_version": Contract.NOTICE_VERSION, "session_id": "a".repeat(32),
		"batch_id": "b".repeat(32), "build": {"release_id": "v0.2.8", "channel": "stable", "engine_minor": "4.8"},
		"context": Hardware.context({"os": "Linux", "architecture": "x86_64", "cpu": "AMD Ryzen 7", "threads": 16,
			"memory_bytes": 34359738368, "gpu": "AMD Radeon RX 7800", "renderer": "forward_plus", "driver": "vulkan",
			"window_size": Vector2i(2560, 1440), "vsync": 0, "max_fps": 0}),
		"events": [Contract.session_started(1), window.event(2, "flight", "p51d-mustang-120", "steady", true),
			{"name": "activity_summary", "seq": 3, "vehicle_id": "p51d-mustang-120", "active_seconds": 600,
				"simulated_seconds": 590, "outcome": "returned_home", "complete_observation": true,
				"classification": "accepted_fixed_wing", "takeoffs": 2, "landings": 1, "aircraft_crashes": 1,
				"physics_backend": "native"},
			Contract.error_count(4, "asset_load_failed", 2),
			{"name": "pilot_progress", "seq": 5, "vehicle_id": "p51d-mustang-120", "milestone": "ready"}]}


func _seventeen_events(b: Dictionary) -> void:
	b.events = []
	for i: int in 17:
		b.events.append(Contract.session_started(i + 1))


func _short_complete_window(b: Dictionary) -> void:
	b.events[1].interval_sum_us = 29000000
	b.events[1].interval_histogram = [0, 0, 870, 0, 0, 0, 0, 0]
	b.events[1].interval_count = 870


## JSON.parse_string returns floats; the wire uses integers.
func _integers(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _integers(value[key])
		return out
	if value is Array:
		var out := []
		for item: Variant in value:
			out.append(_integers(item))
		return out
	if typeof(value) == TYPE_FLOAT and value == floorf(value) and absf(value) < 9007199254740992.0:
		return int(value)
	return value
