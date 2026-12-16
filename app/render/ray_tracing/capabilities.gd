## VQ-RT-F3: ray-tracing device admission (docs/plans/optional-ray-tracing.md §4.6, admission steps 3–9).
## `evaluate` is pure: device facts, policy data and persisted state in, typed reasons out. The policy lives in
## res://data/gpu/ray_tracing_policy.json so the deny list and driver minimums change without code. File helpers
## take their directory as a parameter so tests use a temporary one. `device_facts` is the only engine query.
## A GPU name never grants support on its own: `tested` only labels hardware that also passes every check.
extends RefCounted

const POLICY_PATH := "res://data/gpu/ray_tracing_policy.json"
const POLICY_FORMAT := 1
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


## Pure admission. Every failing reason is listed in check order. `tested_hardware` is true only when the adapter
## matches a policy `tested` entry and the driver version could be read and compared. An invalid policy fails closed.
static func evaluate(device: Dictionary, policy: Dictionary, state: Dictionary) -> Dictionary:
	var reasons: Array[String] = []
	var version_known := true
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
	if family.is_empty() or not minimums.has(family) or installed.is_empty():
		version_known = false
	elif compare_versions(installed, version_parts(str(minimums[family]))) < 0:
		reasons.append("driver_too_old")
	var vram := int(device.get("vram_mib", 0))
	if vram > 0 and (vram < int(policy.get("minimum_total_vram_mib", 0))
			or vram < int(device.get("required_mib", 0)) + int(policy.get("memory_margin_mib", 0))):
		reasons.append("memory_insufficient")
	var result: Variant = state.get("self_test", {})
	var expected := str(state.get("expected_self_test_key", ""))
	if not (result is Dictionary) or result.is_empty() or str(result.get("key", "")) != expected or expected.is_empty():
		reasons.append("self_test_pending")
	elif not (result.get("passed") is bool and bool(result.passed)):
		reasons.append("self_test_failed")
	if bool(state.get("crash_latch_open", false)):
		reasons.append("crash_latch_open")
	var tested := false
	if policy_valid and version_known:
		for entry: Variant in policy.tested:
			if entry is Dictionary and adapter_name.to_lower().contains(str(entry.match).to_lower()):
				tested = true
	return {"admitted": reasons.is_empty(), "reasons": reasons, "tested_hardware": tested,
		"self_test_required": reasons == ["self_test_pending"]}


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


## The only engine query. `rd` may be null (no RenderingDevice): everything unsupported or unknown.
## Total VRAM is left 0: this engine exposes Godot's own allocations (get_device_total_memory), not the card's size.
## `required_mib` is the caller's tier figure and starts at 0.
static func device_facts(rd: Object) -> Dictionary:
	var facts := {"supports_ray_query": false, "supports_raytracing_pipeline": false,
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
