extends RefCounted
## Bounded RFC 8259 grammar guard before Godot's deliberately permissive JSON decoder.
## External data never becomes a Resource, script, object or filesystem path here.

static func parse(bytes: PackedByteArray, max_bytes := 1048576, max_depth := 32, max_nodes := 20000) -> Dictionary:
	if bytes.is_empty() or bytes.size() > max_bytes:
		return {ok = false, errors = ["JSON is empty or exceeds its byte limit."]}
	var source := bytes.get_string_from_utf8()
	if source.to_utf8_buffer() != bytes:
		return {ok = false, errors = ["JSON must be valid UTF-8."]}
	# The verdict depends only on the bytes and the two limits. One Workshop save checks the same base snapshot several
	# times, so documents already accepted are recognized by their hash instead of being walked again.
	var identity := "" if bytes.size() < REMEMBERED_MIN_BYTES else "%s/%d/%d" % [_sha256(bytes), max_depth, max_nodes]
	if identity.is_empty() or not _is_accepted(identity):
		var scan := Grammar.new(source, max_depth, max_nodes)
		scan.value(0)
		scan.whitespace()
		if scan.error.is_empty() and scan.offset != source.length(): scan.fail("Unexpected trailing data")
		if not scan.error.is_empty(): return {ok = false, errors = [scan.error]}
		if not identity.is_empty(): _remember(identity)
	var decoder := JSON.new()
	if decoder.parse(source) != OK: return {ok = false, errors = ["JSON decoding failed."]}
	return {ok = true, errors = [], data = decoder.data}


const REMEMBERED_MIN_BYTES := 4096
const REMEMBERED_DOCUMENTS := 8
static var _accepted := PackedStringArray()
static var _accepted_mutex := Mutex.new() # Creator and companion documents are also parsed on worker threads


static func _is_accepted(identity: String) -> bool:
	_accepted_mutex.lock()
	var found := _accepted.has(identity)
	_accepted_mutex.unlock()
	return found


static func _remember(identity: String) -> void:
	_accepted_mutex.lock()
	if _accepted.size() >= REMEMBERED_DOCUMENTS: _accepted.remove_at(0)
	_accepted.append(identity)
	_accepted_mutex.unlock()


static func _sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


class Grammar extends RefCounted:
	var source: String
	var offset := 0
	var error := ""
	var depth_limit: int
	var node_limit: int
	var nodes := 0
	func _init(text: String, depth: int, count: int) -> void:
		source = text
		depth_limit = depth
		node_limit = count
	func fail(reason: String) -> void:
		if error.is_empty(): error = "%s at character %d." % [reason, offset]
	func peek() -> String:
		return source.substr(offset, 1)
	func whitespace() -> void:
		while offset < source.length() and peek() in [" ", "\t", "\r", "\n"]: offset += 1
	func consume(token: String) -> bool:
		whitespace()
		if source.substr(offset, token.length()) != token: return false
		offset += token.length()
		return true
	func value(depth: int) -> void:
		if not error.is_empty(): return
		nodes += 1
		if depth > depth_limit or nodes > node_limit:
			fail("JSON nesting or node limit exceeded")
			return
		whitespace()
		match peek():
			"{": object(depth)
			"[": array(depth)
			"\"": string_token()
			"t":
				if not consume("true"): fail("Invalid literal")
			"f":
				if not consume("false"): fail("Invalid literal")
			"n":
				if not consume("null"): fail("Invalid literal")
			_: number()
	func object(depth: int) -> void:
		offset += 1
		var keys := {}
		if consume("}"): return
		while error.is_empty():
			whitespace()
			if peek() != "\"":
				fail("Expected object key")
				return
			var key := string_token()
			if keys.has(key): fail("Duplicate object key")
			keys[key] = true
			if not consume(":"): fail("Expected colon")
			value(depth + 1)
			if consume("}"): return
			if not consume(","): fail("Expected comma or object end")
	func array(depth: int) -> void:
		offset += 1
		if consume("]"): return
		while error.is_empty():
			value(depth + 1)
			if consume("]"): return
			if not consume(","): fail("Expected comma or array end")
	func string_token() -> String:
		var begin := offset
		# A plain token (no escape, no control character) needs no walk through its characters: recovery and bundle
		# records carry whole files as base64 strings. Everything else, errors included, takes the exact walk below.
		var end := source.find("\"", begin + 1)
		if end > 0:
			var plain := source.substr(begin + 1, end - begin - 1)
			if not plain.contains("\\") and plain.strip_escapes().length() == plain.length():
				offset = end + 1
				return plain
		offset += 1
		while offset < source.length() and error.is_empty():
			var code := source.unicode_at(offset)
			offset += 1
			if code == 34: return str(JSON.parse_string(source.substr(begin, offset - begin)))
			if code < 32:
				fail("Unescaped control character")
				return ""
			if code != 92: continue
			var escape := peek()
			offset += 1
			if escape in ["\"", "\\", "/", "b", "f", "n", "r", "t"]: continue
			if escape != "u":
				fail("Invalid string escape")
				return ""
			var first := hex4()
			if first >= 0xD800 and first <= 0xDBFF:
				if source.substr(offset, 2) != "\\u":
					fail("Unpaired high surrogate")
					return ""
				offset += 2
				var second := hex4()
				if second < 0xDC00 or second > 0xDFFF: fail("Invalid surrogate pair")
			elif first >= 0xDC00 and first <= 0xDFFF: fail("Unpaired low surrogate")
		fail("Unterminated string")
		return ""
	func hex4() -> int:
		var token := source.substr(offset, 4)
		if token.length() != 4:
			fail("Incomplete Unicode escape")
			return -1
		for character in token:
			if character not in "0123456789abcdefABCDEF":
				fail("Invalid Unicode escape")
				return -1
		offset += 4
		return token.hex_to_int()
	func digit() -> bool:
		return offset < source.length() and peek() in "0123456789"
	func number() -> void:
		var begin := offset
		if peek() == "-": offset += 1
		if peek() == "0": offset += 1
		elif offset < source.length() and peek() in "123456789":
			while digit(): offset += 1
		else:
			fail("Expected JSON value")
			return
		if peek() == ".":
			offset += 1
			if not digit(): fail("Expected fractional digit")
			while digit(): offset += 1
		if peek() in ["e", "E"]:
			offset += 1
			if peek() in ["+", "-"]: offset += 1
			if not digit(): fail("Expected exponent digit")
			while digit(): offset += 1
		if not is_finite(source.substr(begin, offset - begin).to_float()): fail("Non-finite number")
