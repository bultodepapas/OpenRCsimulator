## SG-08/10. Pass the optional research extension descriptor to require exact parity.
extends SceneTree

const Line := preload("res://vehicles/glider/tow_line.gd")
const M := preload("res://physics/math3d.gd")
var native: Object
var failures := 0
var cases := 0


func _check(ok: bool, label: String) -> void:
	if ok: return
	if failures < 5: printerr("FAIL flight line, case ", cases, " ", label)
	failures += 1


func _case(t: PackedFloat64Array, g: PackedFloat64Array, a: PackedFloat64Array, b: PackedFloat64Array,
		length_m: float, k: float, c: float, attached: bool, valid := true) -> Dictionary:
	cases += 1
	var result := Line.evaluate(t, g, a, b, length_m, k, c, attached)
	_check(result.is_empty() != valid, "reference admission")
	if native != null:
		var actual: Dictionary = native.evaluate(t, g, a, b, length_m, k, c, attached)
		_check(actual.size() == result.size(), "native shape")
		for key: String in result:
			_check(actual.has(key) and var_to_bytes(actual[key]) == var_to_bytes(result[key]), "native " + key)
	return result


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() != 1 or GDExtensionManager.load_extension(args[0]) != OK \
				or not ClassDB.class_exists("OpenRCTowLine"):
			printerr("Unable to load OpenRCTowLine")
			quit(1)
			return
		native = ClassDB.instantiate("OpenRCTowLine")
		if native == null:
			quit(1)
			return

	var t := PackedFloat64Array([21, -1, -80, 13, 0, 0, 1, 0, 0, 0, 0, 0, -2])
	var g := PackedFloat64Array([0, 0, -81, 13, 0, 0, 1, 0, 0, 0, 0, 0.5, 0])
	var a := M.v3(0, 1, 0)
	var b := M.v3(0, 0, 1)
	var line := _case(t, g, a, b, 20, 30, 2, true)
	_check(line.rate == 1.5 and line.tension == 33 and line.energy == 15, "rotational work")
	_check(Array(line.tug) == [-33.0, 0.0, 0.0, 0.0, 0.0, 33.0], "tug wrench")
	_check(Array(line.glider) == [33.0, 0.0, 0.0, 0.0, 33.0, 0.0], "glider wrench")
	_check(_case(t, g, a, b, 20, 30, 2, false).energy == 0, "release")
	_check(_case(t, g, a, b, 21, 30, 2, true).tension == 0, "no force at zero extension")
	_check(_case(g, g, b, b, 20, 30, 2, true).rate == 0, "coincident hooks")
	t[12] = 20
	line = _case(t, g, a, b, 20, 30, 2, true)
	_check(line.energy == 15 and line.tension == 0, "clipped shortening")

	# Trial attitudes include non-unit quaternions. No stage may mutate either body.
	for i in 64:
		var q := M.q_from_euler(i * 0.31, -i * 0.02, i * 0.07)
		for j in 4:
			t[6 + j] = q[j] * 1.0001
			g[6 + j] = q[3 - j] * 0.9999
		t[0] = 19.0 + i * 0.06
		t[12] = (i - 32) * 0.035
		var before := (t + g).to_byte_array()
		_case(t, g, a, b, 20, 72.5, 3.25, true)
		_case(t, g, a, b, 20, 72.5, 3.25, false)
		_check(before == (t + g).to_byte_array(), "mutation")

	_case(t.slice(0, 12), g, a, b, 20, 30, 2, true, false)
	_case(t, g, a, b.slice(0, 2), 20, 30, 2, true, false)
	_case(t, g, M.v3(NAN, 0, 0), b, 20, 30, 2, true, false)
	_case(t, g, a, b, 0, 30, 2, true, false)
	_case(t, g, a, b, 20, -1, 2, false, false)
	_case(t, g, a, b, 20, 30, INF, false, false)
	for j in 4: g[6 + j] = 0
	_case(t, g, a, b, 20, 30, 2, true, false)
	print("Flight line cases ", cases, " native ", native != null, " failures ", failures)
	quit(int(failures > 0))
