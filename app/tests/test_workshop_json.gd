extends SceneTree
const Strict := preload("res://workshop/strict_json.gd")
var failures := 0
func _initialize() -> void:
	for valid: String in ['{}', '[]', '{"a":[true,false,null,-1.25e+2,"\\uD834\\uDD1E"]}', '{"á":"雪"}']:
		check("valid " + valid, Strict.parse(valid.to_utf8_buffer()).ok)
	for invalid: String in ['{"a":1,"a":2}', '{"a":1,"\\u0061":2}', '[1,]', '{"a":1,}', '01', '+1', '.1', '1.', '1e', '1e999', 'NaN', 'true false', '"bad\nline"', '"\\x22"', '"\\uD800"', '"\\uDC00"', '{/*x*/}', '[', '{']:
		check("reject " + invalid, not Strict.parse(invalid.to_utf8_buffer()).ok)
	for content: String in ["", "plain base64+/==", "á雪", "a\\nb", "a\\\"b", "\\\\", "\\u0041\\uD834\\uDD1E"]:
		var source := "[\"%s\",\"next\"]" % content
		var parsed := Strict.parse(source.to_utf8_buffer())
		check("string content " + source, parsed.ok and parsed.data == JSON.parse_string(source))
	check("control character after a plain prefix", not Strict.parse("{\"a\":\"plain\tx\"}".to_utf8_buffer()).ok)
	check("unterminated after an escape", not Strict.parse('["a\\"]'.to_utf8_buffer()).ok)
	# Documents large enough to be remembered: acceptance never leaks to other bytes or to tighter limits.
	var large := ("[\"" + "x".repeat(5000) + "\",[1]]").to_utf8_buffer()
	for i in 2:
		check("large document %d" % i, Strict.parse(large).ok)
	check("remembered document keeps the depth cap", not Strict.parse(large, 100000, 1).ok)
	check("remembered document keeps the node cap", not Strict.parse(large, 100000, 32, 2).ok)
	var damaged := large.duplicate()
	damaged[damaged.size() - 1] = 44
	for i in 2:
		check("damaged large document %d" % i, not Strict.parse(damaged).ok)
	check("byte cap", not Strict.parse('{}'.to_utf8_buffer(), 1).ok)
	check("depth cap", not Strict.parse('[[[0]]]'.to_utf8_buffer(), 100, 2).ok)
	check("node cap", not Strict.parse('[1,2,3]'.to_utf8_buffer(), 100, 10, 3).ok)
	check("bad UTF8", not Strict.parse(PackedByteArray([34,255,34])).ok)
	print("Workshop strict JSON: %d failures" % failures)
	quit(1 if failures else 0)
func check(label: String, passed: bool) -> void:
	if not passed:
		failures += 1
		printerr("FAIL: " + label)
