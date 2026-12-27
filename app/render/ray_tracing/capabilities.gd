## VQ-RT-F3: ray-tracing device admission (docs/plans/optional-ray-tracing.md §4.6).
## `evaluate` is pure: device facts, policy data and persisted state in, typed reasons out. The policy lives in
## res://data/gpu/ray_tracing_policy.json so the deny list and driver minimums change without code. File helpers
## take their directory as a parameter so tests use a temporary one. Device identity is cached.
## Allocation estimates are sampled at admission.
## Only a matching render record earns the tested label. That label never changes admission.
extends RefCounted

const POLICY_PATH := "res://data/gpu/ray_tracing_policy.json"
const POLICY_FORMAT := 1
## Evidence follows the actual rendering path, including a Full request downgraded to aircraft shadows.
const SCOPE_ENGINE_FULL := "engine_full"
const SCOPE_SCRIPT_SHADOWS := "script_aircraft_shadows"
const SCOPE_INTEGRATED_SHADOWS := "integrated_aircraft_shadows"
const LATCH_FILE := "ray_tracing_crash_latch.json"
const SELF_TEST_FILE := "ray_tracing_self_test.json"
const ADAPTER_TYPES: Array[String] = ["discrete", "integrated", "virtual", "cpu", "other", "unknown"]
## Deny-list coverage every policy must keep (case-insensitive substrings), plus at least one RADV marker.
const REQUIRED_DENY: Array[String] = ["llvmpipe", "lavapipe", "swiftshader"]
const RADV_MARKER_PREFIX := "radv "
## Mesa user-space Vulkan/GL driver names; their version is the Mesa version.
const MESA_DRIVERS: Array[String] = ["radv", "anv", "hasvk", "nvk", "mesa", "radeonsi", "iris", "llvmpipe",
	"lavapipe", "turnip", "venus", "dozen", "honeykrisp", "panvk", "v3dv", "softpipe", "zink"]
## Linux kernel modules: their version is the kernel's, not the user-space driver's, so it is not compared.
const KERNEL_MODULES: Array[String] = ["amdgpu", "radeon", "i915", "xe", "nouveau"]


static func load_policy(path := POLICY_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = _parse_quietly(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## A torn or hand-edited file is an expected input here, so parse without the engine error JSON.parse_string logs.
static func _parse_quietly(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


## Errors as short English lines; empty means valid.
static func validate_policy(policy: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if not _is_integral(policy.get("format")) or int(policy.get("format")) != POLICY_FORMAT:
		errors.append("format must be %d" % POLICY_FORMAT)
	if not (policy.get("provenance") is String) or str(policy.get("provenance")).strip_edges().is_empty():
		errors.append("provenance must be a non-empty string")
	var deny: Variant = policy.get("deny_patterns")
	if not (deny is Array):
		errors.append("deny_patterns must be an array")
	else:
		var lowered: Array[String] = []
		for pattern: Variant in deny:
			if not (pattern is String) or str(pattern).strip_edges().is_empty():
				errors.append("deny_patterns entries must be non-empty strings")
			else:
				lowered.append(str(pattern).to_lower())
		for required: String in REQUIRED_DENY:
			if not lowered.has(required):
				errors.append("deny_patterns must include %s" % required)
		var radv := false
		for pattern: String in lowered:
			radv = radv or pattern.begins_with(RADV_MARKER_PREFIX)
		if not radv:
			errors.append("deny_patterns must include a RADV emulation marker")
	var allowed: Variant = policy.get("allowed_adapter_types")
	if not (allowed is Array):
		errors.append("allowed_adapter_types must be an array")
	else:
		for kind: Variant in allowed:
			if not (kind is String) or not ADAPTER_TYPES.has(kind):
				errors.append("allowed_adapter_types has an unknown type: %s" % str(kind))
	var minimums: Variant = policy.get("driver_minimums")
	if not (minimums is Dictionary):
		errors.append("driver_minimums must be an object")
	else:
		for family: Variant in minimums:
			var minimum: Variant = minimums[family]
			if not (minimum is String) or version_parts(minimum).is_empty():
				errors.append("driver_minimums.%s must be a dotted version string" % str(family))
	for key: String in ["minimum_total_vram_mib", "memory_margin_mib"]:
		if not _is_integral(policy.get(key)) or int(policy.get(key)) < 0:
			errors.append("%s must be a non-negative integer" % key)
	var tested: Variant = policy.get("tested")
	if not (tested is Array):
		errors.append("tested must be an array")
	else:
		for entry: Variant in tested:
			if not (entry is Dictionary) or not (entry.get("match") is String) \
					or str(entry.get("match")).strip_edges().is_empty():
				errors.append("tested entries need a non-empty match")
	return errors


static func _is_integral(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and is_finite(value) and value == floorf(value)


## Pure admission. Every failing reason is listed in check order. An invalid policy fails closed.
## Missing state.render_scope means there is no render evidence to report.
static func evaluate(device: Dictionary, policy: Dictionary, state: Dictionary) -> Dictionary:
	var reasons: Array[String] = []
	var policy_valid := validate_policy(policy).is_empty()
	if not policy_valid:
		reasons.append("policy_invalid")
	if not bool(device.get("supports_ray_query", false)):
		reasons.append("ray_query_unsupported")
	if bool(device.get("needs_pipeline_workaround", true)) and not bool(device.get("supports_raytracing_pipeline", false)):
		reasons.append("pipeline_unsupported")
	var adapter_name := str(device.get("adapter_name", ""))
	var adapter_type := str(device.get("adapter_type", "unknown"))
	var driver_name := str(device.get("driver_name", ""))
	var deny: Array = policy.get("deny_patterns", []) if policy.get("deny_patterns") is Array else []
	var software := adapter_type == "cpu"
	for pattern: Variant in deny:
		var needle := str(pattern).to_lower()
		if not needle.is_empty() and (adapter_name.to_lower().contains(needle) or driver_name.to_lower().contains(needle)):
			software = true
	if software:
		reasons.append("software_adapter")
	var allowed: Array = policy.get("allowed_adapter_types", []) if policy.get("allowed_adapter_types") is Array else []
	if adapter_type != "discrete" and not allowed.has(adapter_type):
		reasons.append("adapter_type_unsupported")
	var family := driver_family(device)
	var minimums: Dictionary = policy.get("driver_minimums", {}) if policy.get("driver_minimums") is Dictionary else {}
	var installed := comparable_driver_version(device, family)
	if not installed.is_empty() and minimums.has(family) \
			and compare_versions(installed, version_parts(str(minimums[family]))) < 0:
		reasons.append("driver_too_old")
	var memory := memory_status(device, policy)
	if memory == "insufficient":
		reasons.append("memory_insufficient")
	var result: Variant = state.get("self_test", {})
	var expected := str(state.get("expected_self_test_key", ""))
	if not (result is Dictionary) or result.is_empty() or str(result.get("key", "")) != expected or expected.is_empty():
		reasons.append("self_test_pending")
	elif not (result.get("passed") is bool and bool(result.passed)):
		reasons.append("self_test_failed")
	if bool(state.get("crash_latch_open", false)):
		reasons.append("crash_latch_open")
	var tested := policy_valid and _has_render_evidence(device, policy.tested, state.get("render_scope"), family, installed)
	return {"memory_status": memory, "admitted": reasons.is_empty(), "reasons": reasons, "tested_hardware": tested,
		"self_test_required": reasons == ["self_test_pending"]}


## Match the full RenderingDevice name, never a model substring or a probe. Ignore incomplete evidence.
static func _has_render_evidence(device: Dictionary, records: Array, scope: Variant, family: String,
		installed: PackedInt64Array) -> bool:
	if scope not in [SCOPE_ENGINE_FULL, SCOPE_SCRIPT_SHADOWS, SCOPE_INTEGRATED_SHADOWS] or installed.size() < 2:
		return false
	var adapter := str(device.get("adapter_name", "")).strip_edges().to_lower()
	var os := str(device.get("os", "")).strip_edges().to_lower()
	# A minimum can use the first number in driver text. A tested label needs one exact release.
	var dotted := RegEx.create_from_string("^\\d+(?:\\.\\d+)+$")
	if adapter.is_empty() or os.is_empty() or dotted.search(str(device.get("driver_version", "")).strip_edges()) == null:
		return false
	for entry: Dictionary in records:
		if not entry.get("scope") is String or entry.scope != scope or entry.match.strip_edges().to_lower() != adapter:
			continue
		if not entry.get("os") is String or entry.os.strip_edges().to_lower() != os:
			continue
		if not entry.get("driver") is String or dotted.search(entry.driver.strip_edges()) == null:
			continue
		var recorded := comparable_driver_version({"driver_version": entry.driver}, family)
		if not recorded.is_empty() and compare_versions(installed, recorded) == 0:
			return true
	return false


## Policy `driver_minimums` key for this device, or "" when no minimum family applies.
static func driver_family(device: Dictionary) -> String:
	var driver := str(device.get("driver_name", "")).to_lower()
	var vendor := str(device.get("adapter_vendor", "")).to_lower()
	var adapter := str(device.get("adapter_name", "")).to_lower()
	if MESA_DRIVERS.has(driver) or adapter.contains("(radv") or adapter.contains("mesa") or adapter.contains("llvmpipe"):
		return "mesa"
	if driver.contains("nvidia") or driver == "nvlddmkm" or (vendor.contains("nvidia") and not KERNEL_MODULES.has(driver)):
		return "nvidia"
	var amd_vendor := vendor == "amd" or vendor.begins_with("amd ") or vendor.begins_with("advanced micro devices") \
		or vendor == "ati" or vendor.begins_with("ati ")
	if amd_vendor and not KERNEL_MODULES.has(driver):
		return "amd_windows"
	return ""


## Installed version as integers in the policy's format for `family`, or empty when unknown or unparsable.
## NVIDIA's Windows driver store reports 32.0.15.6094 for driver 560.94: the last five digits are the release.
static func comparable_driver_version(device: Dictionary, family: String) -> PackedInt64Array:
	var driver := str(device.get("driver_name", "")).to_lower()
	if family.is_empty() or KERNEL_MODULES.has(driver):
		return PackedInt64Array()
	var parts := version_parts(str(device.get("driver_version", "")))
	if family == "nvidia" and parts.size() == 4 and parts[0] < 100:
		var digits := str(parts[2] % 10) + ("%04d" % parts[3])
		return PackedInt64Array([int(digits.substr(0, 3)), int(digits.substr(3, 2))])
	return parts


## Tolerant dotted-number parse: the first run like 550.54.14 in the text ("Mesa 23.2.1-1ubuntu" → 23.2.1).
static func version_parts(text: String) -> PackedInt64Array:
	var parts := PackedInt64Array()
	var regex := RegEx.create_from_string("\\d+(?:\\.\\d+)*")
	var found := regex.search(text)
	if found == null:
		return parts
	for piece: String in found.get_string().split("."):
		if piece.length() > 12:
			return PackedInt64Array()
		parts.append(int(piece))
	return parts


## Negative, zero or positive; missing trailing components count as zero.
static func compare_versions(a: PackedInt64Array, b: PackedInt64Array) -> int:
	for index in maxi(a.size(), b.size()):
		var left: int = a[index] if index < a.size() else 0
		var right: int = b[index] if index < b.size() else 0
		if left != right:
			return -1 if left < right else 1
	return 0


## The self-test runs again when the GPU, driver or build changes.
static func self_test_key(adapter_name: String, driver_version: String, build_id: String) -> String:
	return JSON.stringify([adapter_name, driver_version, build_id]).sha256_text()


static func latch_path(dir: String) -> String:
	return dir.path_join(LATCH_FILE)


static func latch_open(dir: String) -> bool:
	return FileAccess.file_exists(latch_path(dir))


## Durable marker written before activation; cleared on clean deactivation or exit.
static func set_latch(dir: String, info: Dictionary) -> Error:
	return _write_atomic(latch_path(dir), info)


static func clear_latch(dir: String) -> Error:
	var path := latch_path(dir)
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(path)


static func self_test_path(dir: String) -> String:
	return dir.path_join(SELF_TEST_FILE)


## Cached result {"key": String, "passed": bool, ...}, or {} when absent or malformed.
static func load_self_test(dir: String) -> Dictionary:
	var path := self_test_path(dir)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = _parse_quietly(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and parsed.get("key") is String and parsed.get("passed") is bool:
		return parsed
	return {}


static func save_self_test(dir: String, result: Dictionary) -> Error:
	if not (result.get("key") is String) or not (result.get("passed") is bool):
		return ERR_INVALID_PARAMETER
	return _write_atomic(self_test_path(dir), result)


## Write a sibling temporary file, then rename it over the target, so a crash never leaves a torn file.
static func _write_atomic(path: String, data: Dictionary) -> Error:
	var made := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if made != OK and made != ERR_ALREADY_EXISTS:
		return made
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var encoded := JSON.stringify(data)
	file.store_string(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK and FileAccess.get_file_as_string(temporary) != encoded:
		error = ERR_FILE_CANT_WRITE
	if error != OK:
		DirAccess.remove_absolute(temporary)
		return error
	error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error


## A known floor violation is enough to refuse, even without an allocation estimate.
## "within_budget" compares the estimate with the policy. It cannot guarantee a future allocation.
static func memory_status(device: Dictionary, policy: Dictionary) -> String:
	var capacity := int(device.get("vram_mib", 0))
	if capacity <= 0:
		return "unknown"
	if capacity < int(policy.get("minimum_total_vram_mib", 0)):
		return "insufficient"
	var required := int(device.get("required_mib", 0))
	if required <= 0:
		return "unknown"
	return "insufficient" if capacity - required < int(policy.get("memory_margin_mib", 0)) else "within_budget"


## Patch 0021 reports only the active Vulkan device's local heaps. Official and older editors
## have no equivalent. Godot's general counters also include host memory.
static func dedicated_mib(rd: Object) -> int:
	if rd == null or not rd.has_method(&"openrc_rt_get_dedicated_vram_mib"):
		return 0
	var mib: Variant = rd.call(&"openrc_rt_get_dedicated_vram_mib")
	return mib if mib is int and mib > 0 else 0


## Sample close to bind, including the loaded world. Add the relevant RT budget to current
## device-local allocations. Zero means we lack a baseline, never that the scene costs nothing.
static func required_mib(rd: Object, reserve_mib: int) -> int:
	if rd == null or reserve_mib <= 0 or not rd.has_method(&"openrc_rt_get_local_allocations_mib"):
		return 0
	var mib: Variant = rd.call(&"openrc_rt_get_local_allocations_mib")
	return int(mib) + reserve_mib if mib is int and mib > 0 else 0


## Cached device facts. `rd` may be null. The current footprint belongs to the requested profile.
static func device_facts(rd: Object) -> Dictionary:
	var facts := {"os": OS.get_name().to_lower(), "supports_ray_query": false, "supports_raytracing_pipeline": false,
		"needs_pipeline_workaround": true, "adapter_name": "", "adapter_vendor": "", "adapter_type": "unknown",
		"driver_name": "", "driver_version": "", "vram_mib": 0, "required_mib": 0}
	if rd == null:
		return facts
	if rd.has_method("has_feature"):
		facts.supports_ray_query = bool(rd.call("has_feature", RenderingDevice.SUPPORTS_RAY_QUERY))
		facts.supports_raytracing_pipeline = bool(rd.call("has_feature", RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE))
	if rd.has_method("get_device_name"):
		facts.adapter_name = str(rd.call("get_device_name"))
	if rd.has_method("get_device_vendor_name"):
		facts.adapter_vendor = str(rd.call("get_device_vendor_name"))
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			facts.adapter_type = "discrete"
			facts.vram_mib = dedicated_mib(rd)
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			facts.adapter_type = "integrated"
		RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
			facts.adapter_type = "virtual"
		RenderingDevice.DEVICE_TYPE_CPU:
			facts.adapter_type = "cpu"
		RenderingDevice.DEVICE_TYPE_OTHER:
			facts.adapter_type = "other"
	# RenderingServer.get_video_adapter_api_version() is the Vulkan API version (1.4.x), not a driver version, so
	# it is deliberately not used: comparing it with a driver minimum would refuse every device.
	var driver_info := OS.get_video_adapter_driver_info()
	if driver_info.size() >= 1:
		facts.driver_name = driver_info[0]
	if driver_info.size() >= 2:
		facts.driver_version = driver_info[1]
	return facts
