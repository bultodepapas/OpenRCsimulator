extends SceneTree
## Native connected-component labels must match the existing strict AABB reference.
## OPENRC_REQUIRE_NATIVE=1 or --require-native makes an unavailable method fail.

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool, detail: String = "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, ": ", detail)


func _run() -> void:
	var required := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1" \
		or "--require-native" in OS.get_cmdline_user_args()
	var status: Dictionary = load("res://sim/native_stage.gd").library_status()
	if not status.get("ok", false) or not ClassDB.class_exists(&"OpenRCNativeKernel") \
			or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"wreck_cluster_labels"):
		if required:
			printerr("FAIL native wreck clustering is required but unavailable: ", status)
			quit(1)
		else:
			print("NATIVE_WRECK_CLUSTERS_SKIP no verified native method")
			quit(0)
		return
	var kernel: Object = ClassDB.instantiate(&"OpenRCNativeKernel")
	_check("native kernel instantiates", kernel != null)
	if kernel == null:
		quit(1)
		return
	var a := AABB(Vector3.ZERO, Vector3.ONE)
	var far := AABB(Vector3(8, 0, 0), Vector3.ONE)
	_check_case(kernel, "empty", [], PackedInt32Array())
	_check_case(kernel, "nulls", [null, null], PackedInt32Array([-1, -1]))
	_check_case(kernel, "one box", [a], PackedInt32Array([0]))
	_check_case(kernel, "disconnected and null", [a, null, far], PackedInt32Array([0, -1, 2]))
	_check_case(kernel, "face contact is strict", [a, AABB(Vector3(1, 0, 0), Vector3.ONE)], PackedInt32Array([0, 1]))
	_check_case(kernel, "edge contact is strict", [a, AABB(Vector3(1, 1, 0), Vector3.ONE)], PackedInt32Array([0, 1]))
	_check_case(kernel, "corner contact is strict", [a, AABB(Vector3.ONE, Vector3.ONE)], PackedInt32Array([0, 1]))
	_check_case(kernel, "positive overlap connects", [a, AABB(Vector3(0.999, 0, 0), Vector3.ONE)], PackedInt32Array([0, 0]))
	_check_case(kernel, "late bridge merges lowest indices", [a, AABB(Vector3(1.8, 0, 0), Vector3.ONE), null,
		AABB(Vector3(0.9, 0, 0), Vector3.ONE), far], PackedInt32Array([0, 0, -1, 0, 4]))
	_check_case(kernel, "nulls do not become component roots", [null, a, a, null], PackedInt32Array([-1, 1, 1, -1]))
	var grown: Array = [a.grow(0.02), AABB(Vector3(1.03, 0, 0), Vector3.ONE).grow(0.02)]
	_check_case(kernel, "pre-grown boxes are used directly", grown, PackedInt32Array([0, 0]))
	for bad: Variant in [false, 3, 1.5, "box", Vector3.ZERO, {}, []]:
		var result: Variant = kernel.call(&"wreck_cluster_labels", [a, bad])
		_check("unsupported member refuses entire input", typeof(result) == TYPE_PACKED_INT32_ARRAY and result.is_empty(), str(bad))
	var edge_cases: Array = [AABB(Vector3(0.5, 0.5, 0.5), Vector3.ZERO), a,
		AABB(Vector3(-0.5, -0.5, -0.5), Vector3(3, 3, 3)), null]
	_check_case(kernel, "degenerate and contained boxes use Godot semantics", edge_cases, _reference(edge_cases))
	var first: Variant = kernel.call(&"wreck_cluster_labels", [null, a, a, far])
	kernel.call(&"wreck_cluster_labels", [a, "unsupported"])
	var second: Variant = kernel.call(&"wreck_cluster_labels", [null, a, a, far])
	_check("repeated calls are deterministic and independent", first == second and first == PackedInt32Array([-1, 1, 1, 3]))
	var dense: Array = []
	var dense_expected := PackedInt32Array()
	for i: int in 200:
		dense.append(null if i % 13 == 0 else a)
		dense_expected.append(-1 if i % 13 == 0 else 1)
	_check_case(kernel, "dense component with null gaps", dense, dense_expected)
	_randomized(kernel)
	print("native wreck clusters: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 or checks == 0 else 0)


func _check_case(kernel: Object, label: String, boxes: Array, expected: PackedInt32Array) -> void:
	var original := var_to_bytes(boxes)
	var result: Variant = kernel.call(&"wreck_cluster_labels", boxes)
	_check(label, typeof(result) == TYPE_PACKED_INT32_ARRAY and result == expected,
		"expected %s, got %s" % [expected, result])
	_check(label + " preserves input", var_to_bytes(boxes) == original)


# A breadth-first search independent of the native union/find implementation.
func _reference(boxes: Array) -> PackedInt32Array:
	var labels := PackedInt32Array()
	labels.resize(boxes.size())
	labels.fill(-1)
	for i: int in boxes.size():
		if boxes[i] == null or labels[i] >= 0:
			continue
		labels[i] = i
		var queue: Array[int] = [i]
		while not queue.is_empty():
			var current: int = queue.pop_back()
			for j: int in boxes.size():
				if boxes[j] != null and labels[j] < 0 and (boxes[current] as AABB).intersects(boxes[j]):
					labels[j] = i
					queue.append(j)
	return labels


func _randomized(kernel: Object) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 876201
	var mismatches := 0
	var first := ""
	for trial: int in 350:
		var boxes: Array = []
		for i: int in rng.randi_range(0, 48):
			if rng.randi_range(0, 6) == 0:
				boxes.append(null)
			else:
				var pos := Vector3(rng.randi_range(-8, 8), rng.randi_range(-4, 4), rng.randi_range(-8, 8)) * 0.25
				var size := Vector3(rng.randi_range(0, 8), rng.randi_range(0, 8), rng.randi_range(0, 8)) * 0.25
				boxes.append(AABB(pos, size))
		var expected := _reference(boxes)
		var actual: Variant = kernel.call(&"wreck_cluster_labels", boxes)
		if typeof(actual) != TYPE_PACKED_INT32_ARRAY or actual != expected:
			mismatches += 1
			if first.is_empty():
				first = "trial %d expected %s got %s" % [trial, expected, actual]
	_check("350 deterministic random rosters match breadth-first reference", mismatches == 0, first)
