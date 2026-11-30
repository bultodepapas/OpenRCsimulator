extends SceneTree

const Baseline = preload("res://scenery/scenery_loader.gd")
const Candidate = preload("res://scenery/scenery_loader_candidate.gd")
const Field = preload("res://data/field_loader.gd")
const Chunks = preload("res://probe/tree_chunks.gd")
const WARMUP := 10
const SAMPLES := 60

var failures: Array[String] = []
var checks := 0
var rng_state := 230117
var output_dir := ""


func _init() -> void:
	call_deferred("_run")


func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error("SCENERY_COMPONENT " + label)


func _hash(value: Variant) -> String:
	return _bytes_hash(var_to_bytes(value))


func _bytes_hash(value: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(value)
	return ctx.finish().hex_encode()


func _save_bytes(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "write " + path)
	if file != null:
		file.store_buffer(bytes)
		file.close()


func _save_json(path: String, value: Variant) -> void:
	_save_bytes(path, (JSON.stringify(value, "\t", true, true) + "\n").to_utf8_buffer())


func _next() -> int:
	rng_state = (1664525 * rng_state + 1013904223) & 0xFFFFFFFF
	return rng_state


func _shuffled(field: Dictionary) -> Dictionary:
	var value: Dictionary = field.duplicate(true)
	var rows: Array = value.objects[0].positions
	var state := 230117
	for i: int in range(rows.size() - 1, 0, -1):
		state = (1664525 * state + 1013904223) & 0xFFFFFFFF
		var j := int(floor(float(state) / 4294967296.0 * float(i + 1)))
		var swap: Variant = rows[i]
		rows[i] = rows[j]
		rows[j] = swap
	return value


func _queries(raw: Dictionary, field: Dictionary) -> Array:
	var normalized: Dictionary = Baseline.validate(raw, field)
	_check(normalized.ok, "stock normalized scenery accepted")
	var result: Array = []
	for group: Dictionary in normalized.scenery.groups:
		if group.type != "instances":
			continue
		for placement: Dictionary in group.placements:
			result.append([placement.north, placement.east, Baseline._prefab_radius(placement.prefab),
				normalized.scenery.profile.tree_clearance_m])
	return result


func _counts(trees: PackedVector2Array, queries: Array) -> Dictionary:
	var bounds := Chunks.build(trees)
	var linear_tests := 0
	var bounds_tests := 0
	var leaf_tests := 0
	var linear_hits := 0
	var chunk_hits := 0
	for query: Array in queries:
		var p := Vector2(query[0], query[1])
		var r: float = query[2] + query[3]
		for t: Vector2 in trees:
			linear_tests += 1
			if p.distance_squared_to(t) < r * r:
				linear_hits += 1
				break
		for block: int in range((bounds.lower as PackedVector2Array).size()):
			bounds_tests += 1
			if p.distance_squared_to(p.clamp(bounds.lower[block], bounds.upper[block])) >= r * r:
				continue
			var hit := false
			for i: int in range(block * Chunks.BLOCK, mini((block + 1) * Chunks.BLOCK, trees.size())):
				leaf_tests += 1
				if p.distance_squared_to(trees[i]) < r * r:
					chunk_hits += 1
					hit = true
					break
			if hit:
				break
	_check(linear_hits == chunk_hits, "counted hits agree")
	return {trees = trees.size(), queries = queries.size(), blocks = bounds.lower.size(),
		linear_tests = linear_tests, bounds_tests = bounds_tests, exact_leaf_tests = leaf_tests,
		linear_hits = linear_hits, chunk_hits = chunk_hits}


func _compare_result(label: String, raw: Variant, field: Dictionary, rows: Array) -> void:
	var a: Dictionary = Baseline.validate(raw, field)
	var b: Dictionary = Candidate.validate(raw, field)
	var bytes_a := var_to_bytes(a)
	var bytes_b := var_to_bytes(b)
	_check(bytes_a == bytes_b, "exact typed public result " + label)
	_save_bytes(output_dir.path_join("oracles/" + label + ".A.bin"), bytes_a)
	_save_bytes(output_dir.path_join("oracles/" + label + ".B.bin"), bytes_b)
	rows.append({label = label, equal = bytes_a == bytes_b, ok = a.ok,
		errors = a.errors, bytes = bytes_a.size(), sha256 = _bytes_hash(bytes_a)})


func _predicate_cases(field: Dictionary) -> Dictionary:
	var named: Array = []
	var cases: Array = [
		["strict-equality", 3.0, 4.0, 5.0, Vector2.ZERO, false],
		["radius-double-above", 3.0, 4.0, 5.0 + pow(2.0, -30), Vector2.ZERO, true],
		["radius-double-below", 3.0, 4.0, 5.0 - pow(2.0, -30), Vector2.ZERO, false],
		["projected-query", 16777217.0, 0.0, 0.5, Vector2(16777216.0, 0.0), true],
		["rounded-subtraction", 16777216.0, 0.0, 16777216.25, Vector2(-1.0, 0.0), true],
		["admitted-tree-double-bound-trap", -pow(2.0, -17), 400.0, 256.0 + pow(2.0, -18), Vector2(256.0, 400.0), true],
		["zero-radius", 0.0, 0.0, 0.0, Vector2.ZERO, false],
		["negative-coordinate", -32.01, -64.0, 0.25, Vector2(-32.0, -64.0), true],
		["huge-radius", 0.0, 0.0, 1e300, Vector2(1500.0, 0.0), true],
		["infinite-query-fallback", INF, 0.0, 1.0, Vector2.ZERO, false],
		["nan-query-fallback", NAN, 0.0, 1.0, Vector2.ZERO, false],
		["nan-radius-fallback", 0.0, 0.0, NAN, Vector2.ZERO, false],
		["infinite-radius-fallback", 0.0, 0.0, INF, Vector2.ZERO, true]]
	for entry: Array in cases:
		var points := PackedVector2Array()
		points.resize(65)
		points.fill(Vector2(-100000000.0, -100000000.0))
		points[64] = entry[4]
		var bounds := Chunks.build(points)
		_check(bounds.eligible and bounds.lower.size() == 3, "indexed partial final chunk " + str(entry[0]))
		var a: bool = Baseline._tree_clash(entry[1], entry[2], entry[3], points, 0.0)
		var b: bool = Chunks.clash(entry[1], entry[2], entry[3], points, 0.0, bounds)
		_check(a == entry[5] and b == a, "predicate " + str(entry[0]))
		named.append({label = entry[0], expected = entry[5], baseline = a, candidate = b})
	var sets: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array([Vector2(1, 2)])]
	for count: int in [31, 32, 33, 63, 64, 65, 97]:
		var points := PackedVector2Array()
		for i: int in range(count):
			points.append(Vector2(float(i) * -0.25, float(i) * 0.5))
		sets.append(points)
	sets.append(Baseline._tree_points(field))
	sets.append(Baseline._tree_points(_shuffled(field)))
	sets.append(PackedVector2Array([Vector2(INF, 0), Vector2(NAN, 0), Vector2.ZERO]))
	var nonfinite := PackedVector2Array()
	nonfinite.resize(65)
	nonfinite.fill(Vector2(64, 64))
	nonfinite[32] = Vector2(INF, NAN)
	sets.append(nonfinite)
	var results_a := PackedByteArray()
	var results_b := PackedByteArray()
	var query_records: Array = []
	var hits := 0
	for index: int in range(sets.size()):
		var points: PackedVector2Array = sets[index]
		var bounds := Chunks.build(points)
		for j: int in range(320):
			var n := (float(_next() % 360000) - 180000.0) / 100.0
			var e := (float(_next() % 360000) - 180000.0) / 100.0
			if not points.is_empty() and j % 4 == 0:
				var chosen: Vector2 = points[_next() % points.size()]
				n = chosen.x
				e = chosen.y
			var radius := float(_next() % 256000) / 1000.0
			var a: bool = Baseline._tree_clash(n, e, radius, points, 0.0)
			var b: bool = Chunks.clash(n, e, radius, points, 0.0, bounds)
			_check(a == b, "generated predicate %d/%d" % [index, j])
			results_a.append(1 if a else 0)
			results_b.append(1 if b else 0)
			query_records.append([index, n, e, radius])
			hits += 1 if a else 0
	_save_bytes(output_dir.path_join("oracles/predicate-inputs.bin"), var_to_bytes({sets = sets, queries = query_records}))
	_save_bytes(output_dir.path_join("oracles/predicate.A.bin"), results_a)
	_save_bytes(output_dir.path_join("oracles/predicate.B.bin"), results_b)
	# These deliberately wrong predicates must disagree with the pinned baseline.
	var delta: float = 256.0 + pow(2.0, -17)
	var threshold: float = 256.0 + pow(2.0, -18)
	var scalar_mutant := delta * delta < threshold * threshold
	var equality_mutant := Vector2(3, 4).distance_squared_to(Vector2.ZERO) <= 25.0
	_check(not scalar_mutant and equality_mutant, "both precision/strictness mutants caught")
	return {named = named, generated = results_a.size(), hits = hits, misses = results_a.size() - hits,
		equal = results_a == results_b, sha256 = _bytes_hash(results_a),
		negative_controls = {raw_double_bound_caught = not scalar_mutant, inclusive_cutoff_caught = equality_mutant}}


func _correctness(raw: Dictionary, field: Dictionary) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(output_dir.path_join("oracles"))
	var rows: Array = []
	_compare_result("stock-valid", raw, field, rows)
	var shuffled := _shuffled(field)
	_compare_result("shuffled-valid", raw, shuffled, rows)
	var off_origin: Dictionary = field.duplicate(true)
	off_origin.pilot.north += 100.0
	off_origin.pilot.east -= 100.0
	_compare_result("pilot-offset-baseline-semantics", raw, off_origin, rows)
	var no_trees: Dictionary = field.duplicate(true)
	no_trees.objects = []
	_compare_result("no-trees", raw, no_trees, rows)
	_compare_result("wrong-root", [], field, rows)
	var bad: Dictionary = raw.duplicate(true)
	bad.format = "wrong"
	_compare_result("wrong-format", bad, field, rows)
	bad = raw.duplicate(true)
	bad.profile.tree_clearance_m.erase("source")
	_compare_result("missing-metadata", bad, field, rows)
	bad = raw.duplicate(true)
	bad.profile.tree_clearance_m.value = -1.0
	_compare_result("negative-clearance", bad, field, rows)
	bad = raw.duplicate(true)
	bad.groups[0].id = ""
	bad.groups[1].id = ""
	_compare_result("ordered-group-refusals", bad, field, rows)
	var ordinary: Dictionary = {}
	for group: Dictionary in raw.groups:
		if group.type == "instances":
			ordinary = group.duplicate(true)
			break
	ordinary.id = "controlled-tree-placement"
	ordinary.zone = "countryside"
	ordinary.erase("prefabs")
	ordinary.prefab = "round_bale"
	var point: Vector2 = Baseline._tree_points(field)[0]
	ordinary.placements.value = [[point.x, point.y, 0.0], [point.x + 100.0, point.y + 100.0, 0.0]]
	bad = raw.duplicate(true)
	bad.groups = [ordinary]
	_compare_result("actual-tree-refusal-first-placement", bad, field, rows)
	_check(not rows[-1].ok and "treeline" in str(rows[-1].errors), "tree refusal exercised")
	var runway: Dictionary = Baseline._field_geometry(field)
	ordinary = ordinary.duplicate(true)
	ordinary.placements.value = [[runway.centre_north, runway.runway_centre_east, 0.0]]
	bad = raw.duplicate(true)
	bad.groups = [ordinary]
	var competition: Dictionary = field.duplicate(true)
	competition.objects[0].positions = [[runway.centre_north, runway.runway_centre_east]]
	_compare_result("runway-before-tree-refusal", bad, competition, rows)
	_check(not rows[-1].ok and "runway" in str(rows[-1].errors), "runway precedence exercised")
	bad = raw.duplicate(true)
	ordinary = ordinary.duplicate(true)
	ordinary.placements.value = [[0.0, 0.0]]
	bad.groups = [ordinary]
	_compare_result("malformed-placement-width", bad, field, rows)
	bad = raw.duplicate(true)
	for group: Dictionary in bad.groups:
		if group.type == "fleet":
			group.aircraft = ["not-an-admitted-snapshot"]
			break
	_compare_result("unknown-fleet-metadata", bad, field, rows)
	# Same-process valid -> invalid -> distinct-field -> original-valid sequence.
	_compare_result("valid-after-refusals", raw, field, rows)
	for path: String in ["res://probe/missing.json", "res://probe/invalid.json"]:
		var a: Dictionary = Baseline.load_from(path, field)
		var b: Dictionary = Candidate.load_from(path, field)
		_check(not a.ok and var_to_bytes(a) == var_to_bytes(b), "file refusal " + path)
		rows.append({label = path, ok = a.ok, errors = a.errors, equal = var_to_bytes(a) == var_to_bytes(b)})
	var queries := _queries(raw, field)
	return {public_cases = rows, predicates = _predicate_cases(field),
		input_identities = {raw_sha256 = _hash(raw), stock_field_sha256 = _hash(field), shuffled_field_sha256 = _hash(shuffled)},
		stock_counts = _counts(Baseline._tree_points(field), queries),
		shuffled_counts = _counts(Baseline._tree_points(shuffled), queries)}


func _bench(arm: String, raw: Dictionary, field: Dictionary) -> Array:
	var loader: GDScript = Candidate if arm == "B" else Baseline
	var rows: Array = []
	for layout: String in ["stock", "shuffled"]:
		var current: Dictionary = field if layout == "stock" else _shuffled(field)
		var before_field := _hash(current)
		var before_raw := _hash(raw)
		var expected := _hash(Baseline.validate(raw, current))
		for mode: String in ["validate", "load_from"]:
			var samples: Array[int] = []
			var last_result: Dictionary = {}
			var static_before := Performance.get_monitor(Performance.MEMORY_STATIC)
			for i: int in range(WARMUP + SAMPLES):
				var started := Time.get_ticks_usec()
				if mode == "validate":
					last_result = loader.validate(raw, current)
				else:
					last_result = loader.load_from("res://data/scenery/default.json", current)
				var elapsed := Time.get_ticks_usec() - started
				if i >= WARMUP:
					samples.append(elapsed)
				# Outside the measurement; retained observer cost is in process wall/CPU.
				_check(last_result.ok and _hash(last_result) == expected, "timed typed result " + layout + "/" + mode)
			var static_after := Performance.get_monitor(Performance.MEMORY_STATIC)
			_check(_hash(current) == before_field and _hash(raw) == before_raw, "inputs remain detached " + layout + "/" + mode)
			rows.append({layout = layout, mode = mode, warmup = WARMUP, samples = SAMPLES,
				durations_us = samples, output_sha256 = _hash(last_result), field_sha256 = before_field,
				raw_sha256 = before_raw, static_memory_before = static_before, static_memory_after = static_after})
	return rows


func _run() -> void:
	var options := {}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--") and argument.contains("="):
			var pair := argument.trim_prefix("--").split("=", true, 1)
			options[pair[0]] = pair[1]
	output_dir = str(options.get("out", ""))
	if output_dir.is_empty():
		push_error("--out is required")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	var mode := str(options.get("mode", "correctness"))
	var arm := str(options.get("arm", "A1"))
	if mode not in ["correctness", "timing"] or arm not in ["A1", "A2", "B"]:
		push_error("unexpected mode or arm")
		quit(2)
		return
	var field_result := Field.load_from("res://data/fields/default.json")
	_check(field_result.ok, "stock field loader accepts")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenery/default.json"))
	var result := {schema = "openrc-scenery-component-result-v1", engine = Engine.get_version_info(),
		pid = OS.get_process_id(), mode = mode, arm = arm,
		scope = "Isolated headless scenery component; no native simulation or rendered/package claim"}
	if mode == "correctness":
		result.correctness = _correctness(raw, field_result.field)
	else:
		result.measurements = _bench(arm, raw, field_result.field)
	result.checks = checks
	result.failures = failures
	result.ok = failures.is_empty()
	_save_json(output_dir.path_join("result.json"), result)
	print("SCENERY_COMPONENT_COMPLETE mode=%s arm=%s checks=%d failures=%d" % [mode, arm, checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
