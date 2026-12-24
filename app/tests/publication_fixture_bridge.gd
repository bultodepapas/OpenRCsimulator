## Replays historical and current typed checkpoints for the shaft and weather publication tests.
extends RefCounted

const FIXTURE_PATH := "res://tests/fixtures/publication_fixture_bridge.json"
const FIXTURE_SHA256 := "6331ce45c0357419c021af1b958abf3a8e93aeaeecc97b41633d75429b6cf1f3"
const FWU_PATH := "res://tests/fixtures/publication_fwu.json"
const FWU_SHA256 := "59e02c3bda3d57c013131901417df4121ce82b7acd4acb6142688f8e80b95681"
const CURRENT_ENGINE := "cafc17a192acf67903910a68aeb3c076c0907a4b"
const OLD_AERO := "section-plane-source-weighted-wake-velocity-v2"
const CURRENT_AERO := "section-plane-source-weighted-wake-velocity-v4"
const CASES := {"shaft": ["coupled-rk4", "split"],
	"weather": ["calm", "cool-dense", "gusty", "turbulent"]}
const MAX_UNPACKED_BYTES := 1048576


static func _error(message: String) -> Dictionary:
	return {ok = false, error = message}


static func _sha256(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()


static func _hex256(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and value.length() == 64 and value.is_valid_hex_number()


static func _sources_match(pins: Variant) -> bool:
	if not pins is Dictionary or pins.size() != 19:
		return false
	for path: String in pins:
		var pin: Variant = pins[path]
		var full := "res://" + path
		if not pin is Dictionary or not _hex256(pin.get("sha256")) or not FileAccess.file_exists(full):
			return false
		var bytes := FileAccess.get_file_as_bytes(full)
		if pin.get("mode") == "script-lf":
			var source := bytes.get_string_from_utf8()
			if source.to_utf8_buffer() != bytes:
				return false
			bytes = source.replace("\r\n", "\n").to_utf8_buffer()
		elif pin.get("mode") != "exact":
			return false
		if _sha256(bytes) != pin.sha256:
			return false
	return true


static func _overlays_match(overlays: Variant, pins: Variant) -> bool:
	if not overlays is Dictionary or not pins is Dictionary or overlays.size() != 2:
		return false
	for path: String in ["sim/flight_session.gd", "sim/electric_contact_step.gd"]:
		if not _hex256(overlays.get(path)) or not pins.get(path) is Dictionary \
				or pins[path].get("mode") != "script-lf" or pins[path].get("sha256") != overlays[path]:
			return false
	return true


# All three tapes use the same length-prefixed Godot Variant encoding.
static func _decode(encoded: Variant, expected_hash: String, kind: int) -> Array:
	if not encoded is String or encoded.is_empty() or encoded.length() > MAX_UNPACKED_BYTES:
		return []
	var compressed := Marshalls.base64_to_raw(encoded)
	if Marshalls.raw_to_base64(compressed) != encoded:
		return []
	var bytes := compressed.decompress_dynamic(MAX_UNPACKED_BYTES, FileAccess.COMPRESSION_GZIP)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var offset := 0
	var tape := []
	for tick: int in 25:
		if offset + 4 > bytes.size():
			return []
		var length := bytes.decode_u32(offset)
		offset += 4
		if length <= 0 or offset + length > bytes.size():
			return []
		var frame := bytes.slice(offset, offset + length)
		offset += length
		var value: Variant = bytes_to_var(frame)
		if typeof(value) != kind or var_to_bytes(value) != frame:
			return []
		digest.update(frame)
		tape.append(value)
	if offset != bytes.size() or digest.finish().hex_encode() != expected_hash:
		return []
	return tape


static func load_family(family: String) -> Dictionary:
	if not CASES.has(family) or Engine.get_version_info().get("hash") != CURRENT_ENGINE:
		return _error("unsupported fixture family or engine")
	if not FileAccess.file_exists(FIXTURE_PATH):
		return _error("missing typed fixture")
	var text := FileAccess.get_file_as_string(FIXTURE_PATH).replace("\r\n", "\n")
	if text.sha256_text() != FIXTURE_SHA256:
		return _error("typed fixture identity differs")
	var manifest: Variant = JSON.parse_string(text)
	if not manifest is Dictionary or manifest.get("format") != "openrc-publication-bridge-v1" \
			or manifest.get("current_engine") != CURRENT_ENGINE \
			or not _overlays_match(manifest.get("candidate_overlays"), manifest.get("source_pins")) \
			or not FileAccess.file_exists(FWU_PATH):
		return _error("invalid historical manifest or missing FWU fixture")
	var current_text := FileAccess.get_file_as_string(FWU_PATH).replace("\r\n", "\n")
	if current_text.sha256_text() != FWU_SHA256:
		return _error("FWU fixture identity differs")
	var fwu: Variant = JSON.parse_string(current_text)
	if not fwu is Dictionary or fwu.get("format") != "openrc-publication-fwu-v1" \
			or fwu.get("prior_fixture_sha256") != FIXTURE_SHA256 or fwu.get("current_engine") != CURRENT_ENGINE \
			or not _overlays_match(fwu.get("candidate_overlays"), fwu.get("source_pins")) \
			or not _sources_match(fwu.get("source_pins")):
		return _error("fixture manifest or source identity differs")
	var families: Variant = manifest.get("families")
	if not families is Dictionary or not families.has(family) or not families[family] is Dictionary \
			or not families[family].has(OS.get_name()) or not families[family][OS.get_name()] is Dictionary:
		return _error("no fixture for this platform")
	var encoded_cases: Dictionary = families[family][OS.get_name()]
	var active: Dictionary = fwu.families[family][OS.get_name()]
	if encoded_cases.size() != CASES[family].size() or active.size() != encoded_cases.size():
		return _error("fixture case count differs")
	var result := {}
	for name: String in CASES[family]:
		if not encoded_cases.has(name) or not encoded_cases[name] is Dictionary:
			return _error("fixture case missing: " + name)
		var row: Dictionary = encoded_cases[name]
		for field: String in ["original_sha256", "reference_sha256", "current_sha256", "events_sha256",
				"original_configuration", "reference_configuration", "current_configuration"]:
			if not _hex256(row.get(field)):
				return _error("invalid " + name + " " + field)
		var latest: Dictionary = active.get(name, {})
		if latest.get("events_sha256") != row.events_sha256 or not _hex256(latest.get("current_sha256")) \
				or not _hex256(latest.get("current_configuration")):
			return _error("invalid FWU case: " + name)
		var historical := _decode(row.frames_gzip_base64, row.original_sha256, TYPE_DICTIONARY)
		var snapshots := _decode(latest.frames_gzip_base64, latest.current_sha256, TYPE_DICTIONARY)
		var events := _decode(row.events_gzip_base64, row.events_sha256, TYPE_ARRAY)
		if historical.is_empty() or snapshots.is_empty() or events.is_empty():
			return _error("invalid typed tape: " + name)
		var reference_hash := HashingContext.new()
		reference_hash.start(HashingContext.HASH_SHA256)
		for tick: int in 25:
			var reference: Dictionary = historical[tick]
			if reference.get("configuration") != row.original_configuration or reference.get("aero_loads_law") != OLD_AERO \
					or snapshots[tick].get("configuration") != latest.current_configuration \
					or snapshots[tick].get("aero_loads_law") != CURRENT_AERO:
				return _error("unexpected checkpoint identity: " + name)
			reference.configuration = row.reference_configuration
			reference_hash.update(var_to_bytes(reference))
		if reference_hash.finish().hex_encode() != row.reference_sha256:
			return _error("same-engine reference digest differs: " + name)
		result[name] = {snapshots = snapshots, events = events, original_sha256 = row.original_sha256,
			reference_sha256 = row.reference_sha256, current_sha256 = latest.current_sha256,
			original_configuration = row.original_configuration, current_configuration = latest.current_configuration}
	return {ok = true, cases = result}


static func matches(row: Dictionary, tick: int, current: Dictionary, events: Array) -> bool:
	if tick < 0 or tick >= 25 or not row.get("snapshots") is Array or row.snapshots.size() != 25 \
			or not row.get("events") is Array or row.events.size() != 25 \
			or current.get("configuration") != row.get("current_configuration") \
			or current.get("aero_loads_law") != CURRENT_AERO:
		return false
	return var_to_bytes(row.snapshots[tick]) == var_to_bytes(current) and var_to_bytes(row.events[tick]) == var_to_bytes(events)
