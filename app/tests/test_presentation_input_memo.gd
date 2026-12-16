extends SceneTree
## UI-39-S1: presentation inputs are verified once while they stay unchanged, never reused after an edit,
## and a reused build carries the same identities as a fully verified one.

const Memo := preload("res://render/presentation_input_memo.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const DIRECTORY := "user://test_presentation_input_memo"
const IMPORTED := "f4u-corsair-250"
const PROCEDURAL := "jensen-das-ugly-stik-60"
const OVERLAY := "stik-electric-6s"

var _checks := 0
var _failures := 0
var _calls := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _generic_rules()
	_builder_parity()
	_cleanup()
	print("Presentation input memo: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _compute(ok: bool) -> Dictionary:
	_calls += 1
	return {ok = ok, errors = PackedStringArray(), nested = {value = _calls}}


func _generic_rules() -> void:
	Memo.clear()
	Memo.enabled = true
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var path := DIRECTORY.path_join("input.json")
	_write(path, "{\"a\": 1}")
	var inputs := func(_result: Dictionary) -> Array: return [path]
	var first := Memo._value("test|fresh", _compute.bind(true), inputs)
	var again := Memo._value("test|fresh", _compute.bind(true), inputs)
	_check("a just-written input is verified again", _calls == 2 and first.ok and again.ok)
	# An input is reused only once its modification time predates the check by STABLE_SEC.
	await create_timer(float(Memo.STABLE_SEC) + 1.2).timeout
	_calls = 0
	var stored := Memo._value("test|stable", _compute.bind(true), inputs)
	var reused := Memo._value("test|stable", _compute.bind(true), inputs)
	_check("an unchanged input is verified once", _calls == 1 and reused.nested.value == stored.nested.value)
	reused.nested.value = -7
	var copy := Memo._value("test|stable", _compute.bind(true), inputs)
	_check("callers receive an independent copy", _calls == 1 and copy.nested.value == 1)
	_write(path, "{\"a\": 2}")
	var changed := Memo._value("test|stable", _compute.bind(true), inputs)
	var after := Memo._value("test|stable", _compute.bind(true), inputs)
	_check("an edited input is verified again until it settles", _calls == 3 and changed.nested.value == 2 and after.nested.value == 3)
	_calls = 0
	var missing := DIRECTORY.path_join("missing.json")
	Memo._value("test|absent", _compute.bind(true), func(_result: Dictionary) -> Array: return [missing])
	_write(missing, "x")
	Memo._value("test|absent", _compute.bind(true), func(_result: Dictionary) -> Array: return [missing])
	_check("a file that appears invalidates an absent stamp", _calls == 2)
	_calls = 0
	Memo._value("test|failed", _compute.bind(false), inputs)
	Memo._value("test|failed", _compute.bind(false), inputs)
	_check("failed checks are never reused", _calls == 2)
	_calls = 0
	Memo._value("test|unknown", _compute.bind(true), func(_result: Dictionary) -> Array: return [""])
	Memo._value("test|unknown", _compute.bind(true), func(_result: Dictionary) -> Array: return [""])
	_check("an unresolvable input is never reused", _calls == 2)
	_calls = 0
	Memo.enabled = false
	Memo._value("test|stable", _compute.bind(true), inputs)
	_check("disabled reuse always verifies", _calls == 1)
	Memo.enabled = true
	_check("a traversal path is refused", Memo._filesystem_path("assets/../../etc/passwd").is_empty()
		and Memo._filesystem_path("/etc/passwd").is_empty() and Memo._filesystem_path("C:/x").is_empty())


func _builder_parity() -> void:
	for id: String in [IMPORTED, PROCEDURAL, OVERLAY]:
		Memo.enabled = false
		var reference := AirplaneBuilder.build(id)
		Memo.enabled = true
		Memo.clear()
		var first := AirplaneBuilder.build(id)
		var misses := Memo.misses
		var second := AirplaneBuilder.build(id)
		_check(id + " builds with and without reuse", not reference.is_empty() and not first.is_empty() and not second.is_empty())
		if reference.is_empty() or first.is_empty() or second.is_empty():
			continue
		# A repository checkout older than STABLE_SEC yields hits on the second build; a fresh checkout may not.
		_check(id + " second build reuses verified inputs or verifies them again",
			Memo.hits >= 3 or Memo.misses > misses)
		for key: String in ["model_manifest_sha256", "customization_slots_sha256", "physical_propulsion_id",
				"physical_propulsion_kind", "visual_family"]:
			_check("%s keeps %s" % [id, key], reference.get(key) == second.get(key) and first.get(key) == second.get(key),
				"%s / %s" % [reference.get(key), second.get(key)])
		_check(id + " keeps its customization bindings", reference.customization_bindings == second.customization_bindings)
		_check(id + " keeps its root identity", reference.root.get_meta("asset_sha256", "") == second.root.get_meta("asset_sha256", "")
			and _skin_targets(reference.root) == _skin_targets(second.root))
		var propeller_a: Node3D = reference.get("propeller")
		var propeller_b: Node3D = second.get("propeller")
		_check(id + " keeps the propeller scale", propeller_a == null and propeller_b == null
			or propeller_a.scale.is_equal_approx(propeller_b.scale))
		second.customization_bindings["mutated_by_test"] = true
		var third := AirplaneBuilder.build(id)
		_check(id + " a caller's change does not reach the next build", not third.customization_bindings.has("mutated_by_test"))
		for built: Dictionary in [reference, first, second, third]:
			(built.root as Node).free()


## Lighting skin bindings hold node references; compare them by node path.
func _skin_targets(root: Node) -> Array:
	var result := []
	for zone: Dictionary in root.get_meta("lighting_skin_bindings", []):
		var targets := []
		for target: Dictionary in zone.get("targets", []):
			targets.append([target.get("target_id"), root.get_path_to(target.mesh) if target.get("mesh") is Node else NodePath(), target.get("surface")])
		result.append([zone.get("zone_id"), zone.get("mask_profile_id"), targets])
	return result


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _cleanup() -> void:
	for name in DirAccess.get_files_at(DIRECTORY):
		DirAccess.remove_absolute(DIRECTORY.path_join(name))
	DirAccess.remove_absolute(DIRECTORY)
	Memo.clear()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: " + label + ("" if detail.is_empty() else " — " + detail))
