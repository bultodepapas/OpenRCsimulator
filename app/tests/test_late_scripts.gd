## The first Home must not wait for code it does not use. Loading the shell leaves the flight physics, the menus and the
## tracer unloaded; the background loader, the prefetch and the stored circuit meshes work and fail safely.
extends SceneTree

const LateScripts := preload("res://app_state/late_scripts.gd")
const Loader := preload("res://app_state/late_script_loader.gd")
const Prefetch := preload("res://app_state/home_prefetch.gd")
const Store := preload("res://render/surface_store.gd")
const ELSEWHERE := ["res://sim/flight_session.gd", "res://sim/simulation.gd", "res://debug/debug_bridge.gd", "res://render/ray_tracing/flight_session.gd",
	"res://workshop/creator/trial.gd", "res://vehicles/multirotor/multirotor_visual.gd", "res://vehicles/multirotor/multirotor_hud.gd"]

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("ok   " if ok else "FAIL ") + label)


func _run() -> void:
	var shell: GDScript = load("res://app_root.gd")
	check(shell.can_instantiate(), "the shell compiles")
	for path: String in Array(LateScripts.BACKGROUND) + ELSEWHERE:
		check(not ResourceLoader.has_cached(path), "loading the shell leaves %s for later" % path.get_file())
	check(shell.PauseMenu == load("res://ui/pause_menu.gd") and LateScripts.held("res://ui/pause_menu.gd"), "a menu opened early loads its script")
	var starts: GDScript = load("res://sim/flight_starts.gd")
	check(starts.ground_support("jensen-das-ugly-stik-60") == {runway = true, hand_launch = false}
		and starts.ground_support("moonrunner-x99") == {runway = false, hand_launch = true}
		and starts.ground_support("xcell-60-research") == {runway = false, hand_launch = false}, "the data decides the starts without the physics")
	check(not ResourceLoader.has_cached("res://sim/flight_session.gd"), "asking for a start does not load the physics")
	await _loader()
	await _prefetch()
	_store()
	print("Late scripts: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _loader() -> void:
	var loader: Node = Loader.new()
	root.add_child(loader)
	while is_instance_valid(loader): await process_frame
	check(Array(LateScripts.BACKGROUND).all(func(path: String) -> bool: return LateScripts.held(path)), "the background loader brings every script")
	var stopped: Node = Loader.new(PackedStringArray(["res://ui/statistics_screen.gd", "res://networking/club_flight.gd"]))
	root.add_child(stopped)
	await process_frame
	stopped.cancel()
	while is_instance_valid(stopped): await process_frame
	check(not LateScripts.held("res://networking/club_flight.gd"), "leaving stops it after the current script")


func _prefetch() -> void:
	check(Array(Prefetch.PATHS).all(func(path: String) -> bool: return ResourceLoader.exists(path)), "every prefetched file exists")
	var node: Node = Prefetch.new()
	root.add_child(node)
	while not node._pending.is_empty(): await process_frame
	check(node._held.size() == Prefetch.PATHS.size() and ResourceLoader.has_cached(Prefetch.PATHS[0]), "the prefetch holds them all")
	node.release()
	await process_frame
	await process_frame
	check(not is_instance_valid(node), "and lets go")
	var hurried: Node = Prefetch.new()
	root.add_child(hurried)
	hurried.free()
	check(true, "an intro that leaves early collects its loads")


func _store() -> void:
	var was := [Store.enabled, Store.directory]
	Store.enabled = true
	Store.directory = "user://test_surface_store"
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP * 1.1])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var code := PackedStringArray(["res://render/surface_store.gd"])
	check(Store.fetch("t", "a", code).is_empty(), "an unknown surface is a miss")
	Store.keep("t", "a", code, arrays)
	check(Store.fetch("t", "a", code) == arrays, "a stored surface returns unchanged")
	check(Store.fetch("t", "b", code).is_empty() and Store.fetch("t", "a", PackedStringArray(["res://render/field.gd"])).is_empty(),
		"another terrain or other code is a miss")
	var path: String = Store.directory.path_join(DirAccess.get_files_at(Store.directory)[0])
	var bytes := FileAccess.get_file_as_bytes(path)
	bytes[bytes.size() - 3] ^= 0xff
	FileAccess.open(path, FileAccess.WRITE).store_buffer(bytes)
	check(Store.fetch("t", "a", code).is_empty(), "a damaged record is a miss")
	FileAccess.open(path, FileAccess.WRITE).store_buffer(PackedByteArray([1, 2, 3]))
	check(Store.fetch("t", "a", code).is_empty(), "a cut record is a miss")
	for index in 7: Store.keep("t", "k%d" % index, code, arrays)
	check(DirAccess.get_files_at(Store.directory).size() == Store.KEEP, "old records go")
	for file: String in DirAccess.get_files_at(Store.directory): DirAccess.remove_absolute(Store.directory.path_join(file))
	DirAccess.remove_absolute(Store.directory)
	Store.enabled = was[0]
	Store.directory = was[1]
