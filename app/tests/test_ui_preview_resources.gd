# UI-05-R3: the actual ResourceLoader broker, bounded ownership and supersession.
extends SceneTree
const Costs := preload("res://ui/home_preview_costs.gd")
const Dependencies := preload("res://ui/home_preview_dependencies.gd")
const Paint := preload("res://render/vehicle_paint.gd")

# Tiny temporary scenes exercise the real engine token lifecycle. This seam
# gives them deterministic admission on every CI host and an exact two-item budget.
class SizedInputs extends Dependencies:
	var price := 4096
	var capacity := 2
	func _estimate(_path: String, _seen: Dictionary) -> int: return price
	func _available_budget() -> int: return capacity * price

var checks := 0
var failures := 0
var completions: Array[String] = []
func _initialize() -> void: _run.call_deferred()
func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("ok   " if ok else "FAIL ", label)
func _complete(ok: bool, id: String) -> void:
	completions.append(id if ok else "failed:" + id)
func _drain(broker: Node) -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while not broker._active_path.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check("broker finishes without blocking get", broker._active_path.is_empty())
func _run() -> void:
	var paths: Array[String] = []
	for id: String in ["a", "b", "c", "d"]:
		var node := Node3D.new()
		node.name = id
		var scene := PackedScene.new()
		scene.pack(node)
		var path := "user://ui05_preview_" + id + ".tscn"
		ResourceSaver.save(scene, path)
		node.free()
		paths.append(path)
	var broker: Node = load("res://ui/home_preview_resources.gd").new()
	root.add_child(broker)
	broker.request(paths[0], _complete.bind("a"))
	broker.request(paths[1], _complete.bind("b"))
	broker.request(paths[2], _complete.bind("c"))
	_check("only one active resource and latest queued intent", broker._active_path == paths[0] and broker._queued_path == paths[2])
	await _drain(broker)
	_check("obsolete requests never call completion", completions == ["c"])
	_check("obsolete active resource is not retained", not broker._resources.has(paths[0]))
	broker.request(paths[0], _complete.bind("a"))
	await _drain(broker)
	broker.request(paths[3], _complete.bind("d"))
	await _drain(broker)
	_check("resource cache is bounded to two", broker._resources.size() == 2 and not broker._resources.has(paths[2]))
	broker.retain_loaded(paths[2], load(paths[2]) as PackedScene)
	_check("foreground scene shares the two-resource bound", broker._resources.size() == 2
		and broker._resources.has(paths[2]) and not broker._resources.has(paths[0]))
	_check("retained accessor returns only an owned scene", broker.retained(paths[2]) is PackedScene
		and broker.retained(paths[0]) == null and broker._resources.size() == 2)
	broker.request(paths[2], _complete.bind("foreground-cached"))
	_check("foreground scene is reusable without a worker request", completions[-1] == "foreground-cached"
		and broker._active_path.is_empty())
	broker.request(paths[1], _complete.bind("obsolete-before-cache-hit"))
	broker.request(paths[3], _complete.bind("cached-while-busy"))
	_check("cached completion preserves active drain ownership", completions[-1] == "cached-while-busy" and broker.is_busy())
	await _drain(broker)
	_check("cached intent suppresses obsolete callback", not completions.has("obsolete-before-cache-hit"))
	broker.request(paths[3], _complete.bind("cached"))
	_check("cached resource completes synchronously", completions[-1] == "cached" and broker._active_path.is_empty())
	broker.request(paths[1], _complete.bind("cancelled"))
	broker.cancel_for(self)
	await _drain(broker)
	_check("Home exit drains without applying or retaining", not completions.has("cancelled") and broker._resources.is_empty())
	broker.request(paths[0], _complete.bind("procedural-obsolete"))
	broker.request("", _complete.bind("procedural"))
	_check("procedural completion preserves active drain ownership", broker.is_busy())
	await _drain(broker)
	_check("procedural request supersedes older completion", completions[-1] == "procedural" and not completions.has("procedural-obsolete"))
	broker.request(paths[1], _complete.bind("shutdown"))
	broker.free()
	_check("shutdown drains without callback", not completions.has("shutdown"))
	await _warm_resources(paths)
	await _paint_resources(paths)
	await _parallel_idle(paths)
	await _burst_builds()
	_check_costs()
	_check_idle_budget()
	await _check_scene_scan()
	for path in paths: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Preview resources: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)

func _warm_resources(paths: Array[String]) -> void:
	var broker: Node = load("res://ui/home_preview_resources.gd").new()
	root.add_child(broker)
	var inputs := SizedInputs.new()
	broker._dependencies = inputs
	completions.clear()
	inputs.begin(PackedStringArray([paths[0]]), _complete.bind("prediction"), false)
	var started: int = inputs.stats().started
	_check("one engine token for a prediction", started == 1 and broker.is_busy() and not broker.foreground_busy())
	broker.request(paths[0], _complete.bind("promoted"))
	_check("demand takes the same engine token", broker._active_path == paths[0]
		and broker.foreground_busy() and inputs.stats().promotions == 1 and inputs.stats().active_jobs == 0)
	await _drain(broker)
	_check("foreground alone consumes the promoted result", completions == ["promoted"]
		and broker.retained(paths[0]) != null)

	inputs.begin(PackedStringArray([paths[1], paths[2], paths[3]]), _complete.bind("optional"), false)
	broker.set_process(true)
	var deadline := Time.get_ticks_msec() + 10000
	while broker.is_busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	var stats := inputs.stats()
	_check("admission accounts for resident and in-flight bytes", stats.retained_items == 2
		and stats.retained_bytes == 8192 and stats.reserved_bytes == 0 and stats.skipped == 1)
	_check("limited warming leaves demand and its scene intact", completions == ["promoted", "failed:optional"]
		and broker.retained(paths[0]) != null and broker._resources.size() == 1)
	inputs.begin(PackedStringArray([paths[3]]), _complete.bind("far"), false)
	_check("second neighbour cannot evict the nearer one", completions[-1] == "failed:far"
		and inputs._resources.has_all([paths[1], paths[2]]) and not inputs.busy())
	broker.cancel_warm()
	_check("changing focus removes priority without dropping references", inputs._nearby.is_empty()
		and inputs.stats().retained_items == 2)
	broker.request(paths[1], _complete.bind("held"))
	_check("prepared scene promotion does not issue an engine request", completions[-1] == "held"
		and not broker.is_busy() and inputs.stats().promotions == 2)

	inputs.begin(PackedStringArray([paths[3]]), _complete.bind("stale"), false)
	broker.set_process(true)
	broker.cancel_warm(true)
	_check("draining an abandoned prediction does not gate Fly", broker.is_busy() and not broker.foreground_busy())
	deadline = Time.get_ticks_msec() + 10000
	while broker.is_busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check("abandoned background token drains without callback or retention", not completions.has("stale")
		and not broker.is_busy() and inputs.stats().reserved_bytes == 0 and inputs.stats().retained_items == 0)
	broker.set_admissions_paused(true)
	_check("flight scene admission prevents starting a prediction",
		not broker.warm_vehicle("mt8-bisonte", "", _complete.bind("blocked")))
	broker.set_admissions_paused(false)
	_check("an unknown paint only warms a scene shared by every skin",
		broker.path_for("f4u-corsair-250", "", true).is_empty()
		and broker.path_for("rc-blimp-5m", "", true).is_empty()
		and broker.path_for("mt8-bisonte", "", true) == broker.path_for("mt8-bisonte", "azul_glaciar"))
	var maps := Paint.resource_paths("jensen-das-ugly-stik-60", "silver_ace")
	_check("shared visual families use the actual selected stock map", maps.has(
		"res://assets/vehicle-paints/ugly-stik/silver_ace_albedo.png")
		and maps == Paint.resource_paths("stik-electric-6s", "silver_ace"))
	_check("an unknown skin excludes the first paint's private map",
		not Paint.common_resource_paths("stik-electric-6s").has("res://assets/vehicle-paints/ugly-stik/silver_ace_albedo.png"))
	_check("procedural coverings are eligible even without an imported scene",
		Paint.resource_paths("gp-extra-300s-60", "jumper_t15").has("res://assets/vehicle-paints/extra-300s-60/jumper_t15.tres"))
	var before: int = inputs.stats().started
	inputs.begin(PackedStringArray([paths[2], paths[3]]), _complete.bind("cold paint"), true)
	_check("tiny cold inputs reach the builder without a worker or a polling frame",
		completions[-1] == "cold paint" and inputs.stats().started == before and not inputs.busy())
	var covering := "res://assets/vehicle-paints/mega-stick/original.tres"
	var shader := "res://assets/vehicle-paints/mega-stick/prop.gdshader"
	inputs.begin(PackedStringArray([covering, shader, paths[3]]), _complete.bind("mixed"), false, true)
	_check("a prediction leaves cold shaders to the builder and starts the independent scene",
		inputs._tokens.keys() == [paths[3]] and inputs.stats().started == before + 1)
	broker.set_process(true)
	deadline = Time.get_ticks_msec() + 10000
	while broker.is_busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check("a partial prediction cannot publish a ready model",
		completions[-1] == "failed:mixed" and inputs._resources.has(paths[3]))
	var material := load(covering)
	inputs.begin(PackedStringArray([covering]), _complete.bind("shared"), false)
	_check("an already loaded material is reusable without a worker",
		completions[-1] == "shared" and inputs._resources.get(covering) == material and inputs.stats().started == before + 1)
	broker.free()

func _paint_resources(paths: Array[String]) -> void:
	var inputs := SizedInputs.new()
	inputs.price = Dependencies.PAINT_MIN_BYTES
	completions.clear()
	inputs.begin(PackedStringArray([paths[0], paths[1]]), _complete.bind("guess"), false)
	_check("predictions still start only one read", inputs.stats().active_jobs == 1)
	inputs.begin(PackedStringArray([paths[0], paths[2]]), _complete.bind("selected"), true)
	var stats := inputs.stats()
	_check("demand promotes a matching prediction and starts the missing map immediately",
		stats.promotions == 1 and stats.paint_started == 1 and stats.started == 2
		and stats.retained_bytes + stats.reserved_bytes == stats.byte_limit)
	var deadline := Time.get_ticks_msec() + 10000
	while inputs.busy() and Time.get_ticks_msec() < deadline:
		await process_frame
		inputs.poll()
	_check("only demand completes and owns the selected maps", completions == ["selected"]
		and inputs.stats().retained_items == 2 and inputs.stats().reserved_bytes == 0)
	inputs.begin(PackedStringArray([paths[1], paths[3]]), _complete.bind("abandoned"), true)
	stats = inputs.stats()
	_check("cold maps start together under the same byte cap", stats.active_jobs == 2
		and stats.paint_started == 3 and stats.reserved_bytes == stats.byte_limit)
	inputs.clear(true)
	inputs.begin(PackedStringArray(), _complete.bind("replacement"), true)
	_check("a replacement never waits for obsolete maps", completions == ["selected", "replacement"])
	inputs.drain_on_exit()
	_check("abandoned paint releases every reservation without retention or delivery",
		not inputs.busy() and inputs.stats().reserved_bytes == 0 and inputs.stats().retained_items == 0
		and completions == ["selected", "replacement"])


func _parallel_idle(paths: Array[String]) -> void:
	var inputs := SizedInputs.new()
	inputs.capacity = 4
	inputs.price = 64 * Dependencies.MIB
	inputs._worker_slots = 3
	completions.clear()
	inputs.begin(PackedStringArray(paths), _complete.bind("wide"), false, true)
	_check("stable idle starts three reads and reserves their combined cost",
		inputs.stats().active_jobs == 3 and inputs.stats().reserved_bytes == 3 * inputs.price)
	inputs.cancel_warm(false)
	inputs.begin(PackedStringArray([paths[0], paths[3]]), _complete.bind("click"), true)
	_check("a click takes one matching token and the free slot",
		inputs.stats().promotions == 1 and inputs.stats().started == 4
		and inputs.stats().retained_bytes + inputs.stats().reserved_bytes == 4 * inputs.price)
	var deadline := Time.get_ticks_msec() + 10000
	while inputs.busy() and Time.get_ticks_msec() < deadline:
		await process_frame
		inputs.poll()
	_check("paid inputs survive navigation without delivering obsolete callbacks",
		completions == ["click"] and inputs.stats().retained_items == 4 and inputs.stats().reserved_bytes == 0)
	inputs.clear(true)
	inputs.begin(PackedStringArray(paths), _complete.bind("closing"), false, true)
	inputs.cancel_warm(true)
	inputs.drain_on_exit()
	_check("teardown discards all parallel work", inputs.stats().retained_items == 0
		and inputs.stats().reserved_bytes == 0 and completions == ["click"])
	inputs._worker_slots = 1
	inputs.begin(PackedStringArray(paths), _complete.bind("small"), false, true)
	_check("small worker pools keep serial predictions", inputs.stats().active_jobs == 1)
	inputs.drain_on_exit()


func _burst_builds() -> void:
	var broker: Node = load("res://ui/home_preview_resources.gd").new()
	root.add_child(broker)
	broker._dependencies = SizedInputs.new()
	completions.clear()
	broker.request_vehicle("gp-extra-300s-60", "", _complete.bind("first"))
	_check("a single miss starts its procedural build immediately", completions == ["first"])
	broker.request_vehicle("stik-electric-6s", "", _complete.bind("superseded"))
	_check("rapid different misses can replace a ready build", broker.is_busy() and completions == ["first"])
	broker.request_vehicle("gp-extra-300s-60", "", _complete.bind("last"))
	var deadline := Time.get_ticks_msec() + 3000
	while broker.is_busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check("only the final rapid miss reaches construction", completions == ["first", "last"])
	broker.request_vehicle("gp-extra-300s-60", "jumper_t15", _complete.bind("paint"))
	_check("same-vehicle paint is independent of arrow pacing", completions[-1] == "paint")
	broker.request_vehicle("stik-electric-6s", "", _complete.bind("cancelled"))
	broker.cancel_for(self)
	_check("launch cancels pending construction without holding Fly", not broker.is_busy() and not broker.foreground_busy())
	broker.request_repaint("gp-extra-300s-60", "", _complete.bind("repaint"))
	_check("repainting a compatible model bypasses the cold build delay", completions[-1] == "repaint")
	broker.set_admissions_paused(true)
	broker.request_repaint("gp-extra-300s-60", "", _complete.bind("paused"))
	_check("repaints respect the flight admission gate", broker.foreground_busy() and completions[-1] == "repaint")
	broker.cancel_for(self)
	broker.set_admissions_paused(false)
	_check("cancelled repaint cannot resume after launch", not broker.foreground_busy() and not completions.has("paused"))
	broker.free()


func _check_scene_scan() -> void:
	var costs := Costs.new()
	if not costs._uses_source():
		return
	const Broker := preload("res://ui/home_preview_resources.gd")
	var path := Broker.home_path_for("mt8-bisonte")
	var inputs := Dependencies.new()
	completions.clear()
	inputs.begin(PackedStringArray([path]), _complete.bind("speculation"), false, true)
	_check("source scene estimates run before a loader token", inputs._scan != null
		and inputs.busy() and inputs.stats().active_jobs == 0)
	inputs.cancel_warm(true)
	inputs.begin([], _complete.bind("selection"), true)
	_check("demand bypasses the outstanding scan", completions == ["selection"])
	inputs.drain_on_exit()
	_check("an abandoned scan drains without admission", not inputs.busy()
		and inputs.stats().started == 0 and completions == ["selection"])
	var job := costs.scan_scene(path)
	while not WorkerThreadPool.is_task_completed(job.task):
		await process_frame
	WorkerThreadPool.wait_for_task_completion(job.task)
	var expected := costs.charge(path)
	_check("the worker and the export estimator agree", expected > 0 and Costs.finish_scene(job) == expected)


func _check_idle_budget() -> void:
	const MIB := Dependencies.MIB
	var memory := {physical = 8192 * MIB, available = 4096 * MIB}
	var integrated := {"matched": true, "class": "integrated"}
	var discrete := {"matched": true, "class": "discrete", "vram_gb": 4}
	_check("unreported GPU usage and unknown adapters keep the near limit",
		Dependencies.budget(memory, integrated, 0) == Dependencies.BYTE_LIMIT
		and Dependencies.budget(memory, {}, MIB) == Dependencies.BYTE_LIMIT)
	_check("idle capacity is bounded by shared memory and graphics headroom",
		Dependencies.budget(memory, integrated, 1024 * MIB) == 1536 * MIB
		and Dependencies.budget(memory, integrated, 4096 * MIB) == 0
		and Dependencies.budget(memory, discrete, 3072 * MIB) == 256 * MIB)
	_check("large adapters cannot spend all of system memory",
		Dependencies.budget({available = 24000 * MIB, physical = 32768 * MIB},
			{"matched": true, "class": "discrete", "vram_gb": 16}, MIB) == Dependencies.IDLE_LIMIT)
	memory.available = 200 * MIB
	_check("system pressure suspends new work", Dependencies.budget(memory, integrated, MIB) == 0)
	var inputs := SizedInputs.new()
	inputs.price = 128 * MIB
	inputs.capacity = 3
	inputs.begin([], _complete.bind("near"), false)
	_check("near work cannot grow to the idle limit", inputs.stats().byte_limit == Dependencies.BYTE_LIMIT)
	inputs.begin([], _complete.bind("idle"), false, true)
	_check("idle opens extra headroom", inputs.stats().byte_limit == 384 * MIB)
	for path: String in ["near", "far", "unrelated"]:
		inputs._hold(path, inputs.price, Resource.new())
	inputs._nearby = {"near": true, "far": true}
	inputs.begin([], _complete.bind("reuse"), false)
	_check("returning focus keeps the already paid set", inputs.stats().retained_items == 3)
	inputs.cancel_warm(false)
	inputs.begin([], _complete.bind("hover"), false)
	_check("a short hover cannot trade the idle set for a new large scene",
		not inputs._make_room(320 * MIB) and inputs.stats().retained_items == 3)
	inputs._nearby = {"near": true, "far": true}
	inputs.trim(true)
	_check("suspending returns to the near allowance", inputs.stats().retained_bytes <= Dependencies.BYTE_LIMIT)
	inputs.capacity = 1
	inputs.trim()
	_check("shrinking capacity protects the nearest target", inputs._resources.keys() == ["near"])
	inputs.clear(true)


func _check_costs() -> void:
	var costs := Costs.new()
	costs._read = true
	var absent := "res://ui05_packed_without_source.glb"
	costs._entries = {absent: 131072}
	_check("exported admission prices work without source files or import sidecars",
		costs.charge(absent) == 131072 and costs.charge("res://unknown.glb") < 0)
	var path := "user://ui05_embedded_cost_%d.glb" % OS.get_process_id()
	var png := "89504e470d0a1a0a0000000d494844520000100000001000000000000000000000".hex_decode()
	_write_test_glb(path, "image/png", png)
	_check("embedded texture expansion is reserved even in a tiny geometry buffer",
		Costs._glb_charge(path) >= 32 * 4096 * 4096)
	_check("an imported Basis texture pays for mip storage and transcode scratch",
		Costs._glb_charge(path, true) == 2 * ((png.size() + 3) & ~3) + 16 * 4096 * 4096)
	var morph := {type = "VEC3", count = 100, componentType = 5126,
		sparse = {count = 2, indices = {bufferView = 0, componentType = 5123}, values = {bufferView = 1}}}
	var views := [{buffer = 0, byteLength = 4}, {buffer = 0, byteOffset = 4, byteLength = 24}]
	_check("bounded sparse positions require complete index and value ranges",
		Costs._bounded_morph(morph, views, 28) and not Costs._bounded_morph(morph, views, 27))
	morph.sparse.count = 3
	_check("truncated sparse views fail closed", not Costs._bounded_morph(morph, views, 28))
	_write_test_glb(path, "image/jpeg", png)
	_check("a mismatched embedded MIME type fails closed", Costs._glb_charge(path) < 0 and Costs._glb_charge(path, true) < 0)
	var jpeg := Image.create(32, 64, false, Image.FORMAT_RGB8).save_jpg_to_buffer()
	# Include a false frame marker in an APP segment before the real frame.
	var embedded := "ffd8ffe1000dffc0000b08000100010100".hex_decode() + jpeg.slice(2)
	_write_test_glb(path, "image/jpeg", embedded)
	_check("JPEG pricing skips metadata and charges decoded pixels plus texture use",
		Costs._glb_charge(path) == 2 * ((embedded.size() + 3) & ~3) + 48 * 32 * 64)
	embedded[4] = 0xff
	_write_test_glb(path, "image/jpeg", embedded)
	_check("a JPEG segment cannot run past its buffer view", Costs._glb_charge(path) < 0)
	_write_test_glb(path, "image/jpeg", jpeg.slice(0, -2))
	_check("a truncated JPEG cannot be predicted", Costs._glb_charge(path) < 0)
	_write_test_glb(path, "image/webp", jpeg)
	_check("unpriced embedded codecs cannot be predicted", Costs._glb_charge(path) < 0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write_test_glb(path: String, mime: String, image: PackedByteArray) -> void:
	var bin_size := (image.size() + 3) & ~3
	var doc := {
		"asset": {"version": "2.0"}, "buffers": [{"byteLength": image.size()}],
		"bufferViews": [{"buffer": 0, "byteLength": image.size()}],
		"images": [{"bufferView": 0, "mimeType": mime}], "textures": [{"source": 0}],
	}
	var payload := JSON.stringify(doc).to_utf8_buffer()
	while payload.size() % 4 != 0:
		payload.append(32)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_32(0x46546c67)
	f.store_32(2)
	f.store_32(28 + payload.size() + bin_size)
	f.store_32(payload.size())
	f.store_32(0x4e4f534a)
	f.store_buffer(payload)
	f.store_32(bin_size)
	f.store_32(0x004e4942)
	f.store_buffer(image)
	for pad in bin_size - image.size():
		f.store_8(0)
