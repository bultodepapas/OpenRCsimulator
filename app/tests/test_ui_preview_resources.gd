# UI-05-R3: the actual ResourceLoader broker, bounded ownership and supersession.
extends SceneTree
const Costs := preload("res://ui/home_preview_costs.gd")
const Dependencies := preload("res://ui/home_preview_dependencies.gd")
const Paint := preload("res://render/vehicle_paint.gd")

# Tiny temporary scenes exercise the real engine token lifecycle. This seam
# gives them deterministic admission on every CI host and an exact two-item budget.
class SizedInputs extends Dependencies:
	func _estimate(_path: String, _seen: Dictionary) -> int: return 4096
	func _available_budget() -> int: return 8192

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
	await _burst_builds()
	_check_costs()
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
	_check("cold paint demand reaches its builder without scheduling an optional read",
		completions[-1] == "cold paint" and inputs.stats().started == before and not inputs.busy())
	broker.free()

func _burst_builds() -> void:
	var broker: Node = load("res://ui/home_preview_resources.gd").new()
	root.add_child(broker)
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
	broker.free()


func _check_costs() -> void:
	var costs := Costs.new()
	costs._read = true
	var absent := "res://ui05_packed_without_source.glb"
	costs._entries = {absent: 131072}
	_check("exported admission prices work without source files or import sidecars",
		costs.charge(absent) == 131072 and costs.charge("res://unknown.glb") < 0)
	var path := "user://ui05_embedded_cost_%d.glb" % OS.get_process_id()
	_write_test_glb(path, "image/png")
	_check("embedded texture expansion is reserved even in a tiny geometry buffer",
		Costs._glb_charge(path) >= 32 * 4096 * 4096)
	_write_test_glb(path, "image/jpeg")
	_check("GLB with unknown image expansion cannot be predicted", Costs._glb_charge(path) < 0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write_test_glb(path: String, mime: String) -> void:
	var doc := {
		"asset": {"version": "2.0"}, "buffers": [{"byteLength": 36}],
		"bufferViews": [{"buffer": 0, "byteLength": 33}],
		"images": [{"bufferView": 0, "mimeType": mime}], "textures": [{"source": 0}],
	}
	var payload := JSON.stringify(doc).to_utf8_buffer()
	while payload.size() % 4 != 0:
		payload.append(32)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_32(0x46546c67)
	f.store_32(2)
	f.store_32(28 + payload.size() + 36)
	f.store_32(payload.size())
	f.store_32(0x4e4f534a)
	f.store_buffer(payload)
	f.store_32(36)
	f.store_32(0x004e4942)
	f.big_endian = true
	for word: int in [0x89504e47, 0x0d0a1a0a, 13, 0x49484452, 4096, 4096, 0, 0, 0]:
		f.store_32(word)
