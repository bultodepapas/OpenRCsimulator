extends SceneTree
## VQ-RT-F3: ray-tracing admission with synthetic devices, policy validation, crash latch and self-test cache.
## Headless and deterministic; no GPU. File helpers use a unique temporary user:// directory removed at the end.

const Capabilities := preload("res://render/ray_tracing/capabilities.gd")
const KEY := "self-test-key"
var checks := 0
var failures := 0
var policy: Dictionary = {}


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func rtx() -> Dictionary:
	return {"supports_ray_query": true, "supports_raytracing_pipeline": true, "needs_pipeline_workaround": true,
		"adapter_name": "NVIDIA GeForce RTX 3060 Ti", "adapter_vendor": "NVIDIA", "adapter_type": "discrete",
		"driver_name": "NVIDIA", "driver_version": "620.70.10", "vram_mib": 8192, "required_mib": 32}


func ready_state() -> Dictionary:
	return {"self_test": {"key": KEY, "passed": true}, "expected_self_test_key": KEY, "crash_latch_open": false}


func merged(base: Dictionary, changes: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	result.merge(changes, true)
	return result


func reasons(device: Dictionary, state := ready_state()) -> Array:
	return Capabilities.evaluate(device, policy, state).reasons


func run() -> void:
	policy = Capabilities.load_policy()
	check("shipped policy loads", not policy.is_empty())
	check("shipped policy validates", Capabilities.validate_policy(policy).is_empty())
	# data/*.json does not match the gpu/ subfolder: an export without the policy fails closed (policy_invalid).
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	check("every export preset ships the policy", presets.count("data/gpu/ray_tracing_policy.json") == presets.count("include_filter=")
		and presets.count("include_filter=") >= 3)
	_test_good_path()
	_test_devices()
	_test_versions()
	_test_memory()
	_test_state()
	_test_policy_validation()
	_test_files()
	_test_device_facts()
	print("RT capabilities: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _test_good_path() -> void:
	var result := Capabilities.evaluate(rtx(), policy, ready_state())
	check("RTX 3060 Ti with a passed self-test is admitted and tested", result == {"admitted": true, "reasons": [],
		"tested_hardware": true, "self_test_required": false})
	var other := merged(rtx(), {"adapter_name": "NVIDIA GeForce RTX 4070"})
	var untested := Capabilities.evaluate(other, policy, ready_state())
	check("an unlisted RTX is admitted but untested", untested.admitted and not untested.tested_hardware)
	check("no pipeline needed once the workaround is gone", reasons(merged(rtx(), {"supports_raytracing_pipeline": false,
		"needs_pipeline_workaround": false})).is_empty())
	var missing_workaround := rtx()
	missing_workaround.erase("needs_pipeline_workaround")
	missing_workaround.supports_raytracing_pipeline = false
	check("the pipeline workaround is assumed when unspecified", reasons(missing_workaround) == ["pipeline_unsupported"])


func _test_devices() -> void:
	check("no ray query", reasons(merged(rtx(), {"supports_ray_query": false})) == ["ray_query_unsupported"])
	check("no pipeline while the workaround is in use", reasons(merged(rtx(), {"supports_raytracing_pipeline": false}))
		== ["pipeline_unsupported"])
	var llvmpipe := {"supports_ray_query": false, "supports_raytracing_pipeline": false,
		"adapter_name": "llvmpipe (LLVM 15.0.7, 256 bits)", "adapter_vendor": "Mesa", "adapter_type": "cpu",
		"driver_name": "llvmpipe", "driver_version": "Mesa 24.0.5", "vram_mib": 0, "required_mib": 32}
	check("llvmpipe is software and every failing reason is listed", reasons(llvmpipe, {}) == ["ray_query_unsupported",
		"pipeline_unsupported", "software_adapter", "adapter_type_unsupported", "self_test_pending"])
	var lavapipe := merged(rtx(), {"adapter_name": "Lavapipe software device", "adapter_vendor": "Mesa",
		"adapter_type": "other", "driver_name": "lavapipe", "driver_version": "24.0.5"})
	check("lavapipe claiming ray query is software", reasons(lavapipe) == ["software_adapter", "adapter_type_unsupported"])
	var swiftshader := merged(rtx(), {"adapter_name": "SwiftShader Device (Subzero)", "adapter_vendor": "Google",
		"adapter_type": "discrete", "driver_name": "SwiftShader", "driver_version": "5.0.0"})
	check("SwiftShader is software even when typed discrete", reasons(swiftshader).has("software_adapter"))
	var integrated := merged(rtx(), {"adapter_name": "Intel(R) Arc(tm) Graphics (MTL)", "adapter_vendor": "Intel",
		"adapter_type": "integrated", "driver_name": "anv", "driver_version": "24.2.0"})
	check("integrated GPUs are refused", reasons(integrated) == ["adapter_type_unsupported"])
	var allowing := policy.duplicate(true)
	allowing.allowed_adapter_types = ["discrete", "integrated"]
	check("a policy can qualify an adapter type", Capabilities.evaluate(integrated, allowing, ready_state()).admitted)
	var emulated := merged(rtx(), {"adapter_name": "AMD Radeon RX 5700 XT (RADV NAVI10)", "adapter_vendor": "AMD",
		"driver_name": "radv", "driver_version": "24.0.5"})
	check("RADV ray-tracing emulation is software", reasons(emulated) == ["software_adapter"])
	check("newer RADV naming is matched too", reasons(merged(emulated, {"adapter_name": "AMD Radeon RX 5700 XT (RADV GFX1010)"}))
		== ["software_adapter"])
	var hardware_radv := merged(emulated, {"adapter_name": "AMD Radeon RX 6700 XT (RADV NAVI22)"})
	check("hardware RADV is admitted", reasons(hardware_radv).is_empty())
	check("hardware RADV uses the Mesa minimum", reasons(merged(hardware_radv, {"driver_version": "22.3.6"})) == ["driver_too_old"])
	check("unknown adapter type is refused", reasons(merged(rtx(), {"adapter_type": "unknown"})) == ["adapter_type_unsupported"])
	check("virtual adapter is refused", reasons(merged(rtx(), {"adapter_type": "virtual"})) == ["adapter_type_unsupported"])


func _test_versions() -> void:
	check("old NVIDIA driver 535.129", reasons(merged(rtx(), {"driver_version": "535.129"})) == ["driver_too_old"])
	check("NVIDIA at the minimum", reasons(merged(rtx(), {"driver_version": "550.0"})).is_empty())
	check("NVIDIA 550.54.14 passes", reasons(merged(rtx(), {"driver_version": "550.54.14"})).is_empty())
	var unparsable := Capabilities.evaluate(merged(rtx(), {"driver_version": "unknown"}), policy, ready_state())
	check("an unparsable version is not a failure", unparsable.admitted and unparsable.reasons.is_empty())
	check("an unparsable version is untested", not unparsable.tested_hardware)
	var empty := Capabilities.evaluate(merged(rtx(), {"driver_version": ""}), policy, ready_state())
	check("an empty version is not a failure but untested", empty.admitted and not empty.tested_hardware)
	var windows := merged(rtx(), {"driver_name": "nvlddmkm"})
	check("Windows NVIDIA 32.0.15.6094 is driver 560.94", reasons(merged(windows, {"driver_version": "32.0.15.6094"})).is_empty())
	check("Windows NVIDIA 31.0.15.3667 is driver 536.67", reasons(merged(windows, {"driver_version": "31.0.15.3667"}))
		== ["driver_too_old"])
	var amd := merged(rtx(), {"adapter_name": "AMD Radeon RX 7800 XT", "adapter_vendor": "AMD", "driver_name": "amdkmdag"})
	check("AMD Windows family", Capabilities.driver_family(amd) == "amd_windows")
	check("AMD Windows below minimum", reasons(merged(amd, {"driver_version": "31.0.12027.9001"})) == ["driver_too_old"])
	check("AMD Windows above minimum", reasons(merged(amd, {"driver_version": "31.0.24027.1012"})).is_empty())
	var kernel := merged(amd, {"adapter_name": "AMD Radeon RX 6700 XT", "driver_name": "amdgpu", "driver_version": "6.8.0"})
	var kernel_result := Capabilities.evaluate(kernel, policy, ready_state())
	check("a kernel-module version is not compared", kernel_result.admitted and not kernel_result.tested_hardware)
	check("Mesa version inside text", Capabilities.version_parts("Mesa 23.2.1-1ubuntu3") == PackedInt64Array([23, 2, 1]))
	check("version comparison pads zeros", Capabilities.compare_versions(PackedInt64Array([550]), PackedInt64Array([550, 0])) == 0
		and Capabilities.compare_versions(PackedInt64Array([535, 129]), PackedInt64Array([550, 0])) < 0
		and Capabilities.compare_versions(PackedInt64Array([620, 70, 10]), PackedInt64Array([550, 0])) > 0)
	check("no digits is unparsable", Capabilities.version_parts("n/a").is_empty())
	check("unknown vendor has no minimum and is untested", not Capabilities.evaluate(merged(rtx(), {"adapter_vendor": "Imagination",
		"driver_name": "pvr", "adapter_name": "PowerVR RTX 3060 Ti clone"}), policy, ready_state()).tested_hardware)


func _test_memory() -> void:
	check("low total VRAM", reasons(merged(rtx(), {"vram_mib": 4096})) == ["memory_insufficient"])
	check("tier need above the margin", reasons(merged(rtx(), {"vram_mib": 8192, "required_mib": 7500})) == ["memory_insufficient"])
	check("unknown VRAM is not a failure", reasons(merged(rtx(), {"vram_mib": 0})).is_empty())
	var unknown := rtx()
	unknown.erase("vram_mib")
	check("missing VRAM is unknown", reasons(unknown).is_empty())


func _test_state() -> void:
	var pending := Capabilities.evaluate(rtx(), policy, {"expected_self_test_key": KEY})
	check("no self-test result is pending and required", pending.reasons == ["self_test_pending"] and pending.self_test_required
		and not pending.admitted)
	var stale := Capabilities.evaluate(rtx(), policy, merged(ready_state(), {"self_test": {"key": "old", "passed": true}}))
	check("a stale key is pending", stale.reasons == ["self_test_pending"] and stale.self_test_required)
	var no_expected := Capabilities.evaluate(rtx(), policy, merged(ready_state(), {"expected_self_test_key": ""}))
	check("no expected key is pending", no_expected.reasons == ["self_test_pending"])
	var failed := Capabilities.evaluate(rtx(), policy, merged(ready_state(), {"self_test": {"key": KEY, "passed": false}}))
	check("a failed self-test", failed.reasons == ["self_test_failed"] and not failed.self_test_required)
	check("a malformed passed flag fails", reasons(rtx(), merged(ready_state(), {"self_test": {"key": KEY, "passed": "yes"}}))
		== ["self_test_failed"])
	check("crash latch open", reasons(rtx(), merged(ready_state(), {"crash_latch_open": true})) == ["crash_latch_open"])
	var both := Capabilities.evaluate(merged(rtx(), {"supports_ray_query": false}), policy, {"expected_self_test_key": KEY})
	check("pending with another failure does not ask for a self-test", not both.self_test_required
		and both.reasons == ["ray_query_unsupported", "self_test_pending"])
	var key := Capabilities.self_test_key("RTX 3060 Ti", "620.70.10", "build-a")
	check("self-test key is stable", key == Capabilities.self_test_key("RTX 3060 Ti", "620.70.10", "build-a"))
	check("self-test key changes with GPU, driver and build", key != Capabilities.self_test_key("RTX 3060", "620.70.10", "build-a")
		and key != Capabilities.self_test_key("RTX 3060 Ti", "620.70.11", "build-a")
		and key != Capabilities.self_test_key("RTX 3060 Ti", "620.70.10", "build-b"))
	check("self-test key fields cannot run together", Capabilities.self_test_key("a|b", "c", "d") != Capabilities.self_test_key("a", "b|c", "d"))


func _test_policy_validation() -> void:
	check("empty policy fails closed", Capabilities.evaluate(rtx(), {}, ready_state()).reasons.has("policy_invalid"))
	check("empty policy is never tested", not Capabilities.evaluate(rtx(), {}, ready_state()).tested_hardware)
	check("empty policy reports errors", Capabilities.validate_policy({}).size() >= 7)
	var cases := {
		"format must be 1": {"format": 2},
		"provenance must be a non-empty string": {"provenance": " "},
		"deny_patterns must include llvmpipe": {"deny_patterns": ["lavapipe", "swiftshader", "radv navi10"]},
		"deny_patterns must include lavapipe": {"deny_patterns": ["llvmpipe", "swiftshader", "radv navi10"]},
		"deny_patterns must include swiftshader": {"deny_patterns": ["llvmpipe", "lavapipe", "radv navi10"]},
		"deny_patterns must include a RADV emulation marker": {"deny_patterns": ["llvmpipe", "lavapipe", "swiftshader"]},
		"deny_patterns entries must be non-empty strings": {"deny_patterns": ["llvmpipe", "lavapipe", "swiftshader",
			"radv navi10", ""]},
		"allowed_adapter_types has an unknown type: gpu": {"allowed_adapter_types": ["gpu"]},
		"driver_minimums.nvidia must be a dotted version string": {"driver_minimums": {"nvidia": "latest"}},
		"driver_minimums must be an object": {"driver_minimums": []},
		"minimum_total_vram_mib must be a non-negative integer": {"minimum_total_vram_mib": 6000.5},
		"memory_margin_mib must be a non-negative integer": {"memory_margin_mib": -1},
		"tested entries need a non-empty match": {"tested": [{"match": ""}]},
		"tested must be an array": {"tested": {}},
	}
	for expected: String in cases:
		var errors := Capabilities.validate_policy(merged(policy, cases[expected]))
		check("validation: " + expected, errors == [expected])
		check("invalid policy refuses: " + expected,
			Capabilities.evaluate(rtx(), merged(policy, cases[expected]), ready_state()).reasons == ["policy_invalid"])
	check("integral JSON floats are accepted", Capabilities.validate_policy(merged(policy, {"format": 1.0,
		"minimum_total_vram_mib": 6000.0})).is_empty())
	check("missing policy file loads empty", Capabilities.load_policy("res://data/gpu/missing_rt_policy.json").is_empty())


func _test_files() -> void:
	var dir := "user://test_rt_capabilities_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check("temporary directory is new", not DirAccess.dir_exists_absolute(dir))
	check("latch path is inside the directory", Capabilities.latch_path(dir).begins_with(dir + "/"))
	check("no latch initially", not Capabilities.latch_open(dir))
	check("clearing an absent latch is OK", Capabilities.clear_latch(dir) == OK)
	check("set latch", Capabilities.set_latch(dir, {"mode": "aircraft_shadows", "build": "b"}) == OK)
	check("latch is open", Capabilities.latch_open(dir))
	check("no temporary file remains", not FileAccess.file_exists(Capabilities.latch_path(dir) + ".tmp"))
	var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(Capabilities.latch_path(dir)))
	check("latch records its info", stored is Dictionary and stored.get("mode") == "aircraft_shadows")
	check("latch can be rewritten", Capabilities.set_latch(dir, {"mode": "aircraft_shadows", "build": "c"}) == OK)
	check("clear latch", Capabilities.clear_latch(dir) == OK and not Capabilities.latch_open(dir))
	check("no self-test cached initially", Capabilities.load_self_test(dir).is_empty())
	var result := {"key": KEY, "passed": true, "duration_ms": 12.5}
	check("save self-test", Capabilities.save_self_test(dir, result) == OK)
	check("self-test round trip", Capabilities.load_self_test(dir) == result)
	check("overwrite self-test", Capabilities.save_self_test(dir, {"key": "k2", "passed": false}) == OK
		and Capabilities.load_self_test(dir) == {"key": "k2", "passed": false})
	check("malformed self-test result is rejected", Capabilities.save_self_test(dir, {"key": 3, "passed": true})
		== ERR_INVALID_PARAMETER and Capabilities.load_self_test(dir).key == "k2")
	var corrupt := FileAccess.open(Capabilities.self_test_path(dir), FileAccess.WRITE)
	corrupt.store_string("{\"key\": \"k3\"")
	corrupt.close()
	check("corrupt cache loads empty", Capabilities.load_self_test(dir).is_empty())
	var cached := Capabilities.load_self_test(dir)
	check("cache feeds evaluate as pending", Capabilities.evaluate(rtx(), policy, {"self_test": cached,
		"expected_self_test_key": KEY}).reasons == ["self_test_pending"])
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	check("temporary directory removed", not DirAccess.dir_exists_absolute(dir))


func _test_device_facts() -> void:
	var facts := Capabilities.device_facts(null)
	check("null device has every key", facts.keys().size() == 10)
	check("null device is unsupported and unknown", not facts.supports_ray_query and not facts.supports_raytracing_pipeline
		and facts.needs_pipeline_workaround and facts.adapter_type == "unknown" and facts.vram_mib == 0
		and facts.adapter_name == "" and facts.driver_version == "")
	check("null device is refused", Capabilities.evaluate(facts, policy, {}).reasons == ["ray_query_unsupported",
		"pipeline_unsupported", "adapter_type_unsupported", "self_test_pending"])
	var object := RefCounted.new()
	var tolerant := Capabilities.device_facts(object)
	check("a non-device object is tolerated", not tolerant.supports_ray_query and tolerant.adapter_name == "")
