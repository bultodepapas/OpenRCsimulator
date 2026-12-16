extends RefCounted
## GOD-13: a complete policy recommendation, with explicit benchmark-owned exceptions.

const Preferences := preload("res://app_state/display_preferences.gd")
const FORMAT := "openrc-godtest-graphics-v2"
const OWNED_KEYS := ["window_mode", "window_resolution", "scene_detail", "max_fps", "vsync_mode",
	"reconstruction", "dynamic_resolution_fps", "master_volume"]


static func prepare(path: String, manifest: Dictionary, recommendation: Dictionary, inputs: Dictionary) -> Dictionary:
	var candidate := Preferences.load_from(path)
	if not candidate.get("writable", false) or not str(candidate.get("note", "")).is_empty():
		return {ok = false, reason = "automatic graphics baseline is not a clean writable profile"}
	candidate.erase("writable")
	candidate.erase("note")
	var overrides := {}
	for key: String in OWNED_KEYS:
		overrides[key] = candidate[key]
	for key: String in Preferences.CAMERA_FILE_KEYS:
		overrides[key] = candidate[key]
	for key: String in Preferences.SHADOW_FILE_KEYS:
		if manifest.has(key): overrides[key] = manifest[key]
	# Stock Compatibility adaptation has a separate qualification route. Never enable it implicitly.
	overrides.dynamic_resolution_fps = int(manifest.get("dynamic_resolution_fps", 0))
	if manifest.has("render_scale"): overrides.render_scale = int(manifest.render_scale)
	var applied := {}
	var skipped := {}
	var expected := {}
	for key: String in recommendation:
		if not Preferences.DEFAULTS.has(key):
			return {ok = false, reason = "automatic graphics policy returned an unsupported preference: " + key}
		if overrides.has(key):
			skipped[key] = overrides[key]
		else:
			candidate[key] = recommendation[key]
			applied[key] = recommendation[key]
			expected[key] = recommendation[key]
	for key: String in overrides:
		candidate[key] = overrides[key]
		expected[key] = overrides[key]
	if Preferences.save_to(path, candidate) != OK:
		return {ok = false, reason = "cannot persist the complete automatic graphics recommendation"}
	var loaded := Preferences.load_from(path)
	var problem := mismatch(expected, loaded)
	if not str(loaded.get("note", "")).is_empty() or not problem.is_empty():
		return {ok = false, reason = "automatic graphics readback differs: " + problem}
	return {ok = true, receipt = {format = FORMAT, mode = "automatic", inputs = inputs.duplicate(true),
		recommendation = recommendation.duplicate(true), overrides = overrides, applied = applied,
		skipped = skipped, expected = expected, readback = select(expected, loaded)}}


static func select(expected: Dictionary, actual: Dictionary) -> Dictionary:
	var selected := {}
	for key: String in expected:
		if actual.has(key): selected[key] = actual[key]
	return selected


static func mismatch(expected: Dictionary, actual: Dictionary) -> String:
	for key: String in expected:
		if not actual.has(key): return "missing " + key
		var a: Variant = actual[key]
		var b: Variant = expected[key]
		if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
			if not is_finite(float(a)) or not is_equal_approx(float(a), float(b)): return key
		elif typeof(a) != typeof(b) or a != b:
			return key
	return ""
