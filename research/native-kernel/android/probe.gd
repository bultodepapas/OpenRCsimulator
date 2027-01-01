## AND-02. Installed-engine component checks only. Never select a flight backend here.
extends Node

const AircraftData := preload("res://physics/aircraft_data.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const LakeSurface := preload("res://physics/lake_surface.gd")
const Terrain := preload("res://physics/ground_terrain.gd")
const GroundEffect := preload("res://physics/ground_effect.gd")
const M := preload("res://physics/math3d.gd")
const EXTENSION := "res://openrc_native_kernel.gdextension"
const PLANES := ["jensen_ugly_stik_60", "extra_300_electric"]
const SEED := 20261027

var _native: Object
var _rng := RandomNumberGenerator.new()
var _report := {counts = {}, mismatches = {}, examples = [], aircraft = {}, seed = SEED}


func _ready() -> void:
	_rng.seed = SEED
	_report.os = OS.get_name()
	_report.arch = Engine.get_architecture_name()
	_report.engine = Engine.get_version_info().string
	_report.revision = Engine.get_version_info().hash
	_report.tick_hz = Engine.physics_ticks_per_second
	_report.descriptor = FileAccess.get_sha256(EXTENSION)
	_report.token = ProjectSettings.get_setting("application/config/probe_token")
	_report.preloaded = ClassDB.class_exists("OpenRCNativeKernel")
	if _report.preloaded or GDExtensionManager.load_extension(EXTENSION) != GDExtensionManager.LOAD_STATUS_OK \
			or not ClassDB.class_exists("OpenRCNativeKernel"):
		push_error("Expected a fresh kernel extension")
		return
	_native = ClassDB.instantiate("OpenRCNativeKernel")
	_report.identity = _native.backend_identity()
	_report.before = _native.math_control_state()
	_boundary()
	_math()
	for plane: String in PLANES:
		_aircraft(plane)
	_report.after = _native.math_control_state()
	# Android's Godot logger truncated a single large message at 1023 bytes.
	var payload := JSON.stringify(_report)
	var encoded := Marshalls.raw_to_base64(payload.to_utf8_buffer())
	for offset in range(0, encoded.length(), 800):
		print("OPENRC_ANDROID_KERNEL_PART %d %s" % [offset, encoded.substr(offset, 800)])
	print("OPENRC_ANDROID_KERNEL_END ", payload.sha256_text())


func _compare(group: String, expected: PackedFloat64Array, actual: PackedFloat64Array) -> void:
	var index: int = _report.counts.get(group, 0)
	_report.counts[group] = index + 1
	var left := expected.to_byte_array()
	var right := actual.to_byte_array()
	if left == right:
		return
	var failures: int = _report.mismatches.get(group, 0)
	_report.mismatches[group] = failures + 1
	if failures == 0 and _report.examples.size() < 5:
		_report.examples.append([group, index, left.hex_encode(), right.hex_encode()])


func _boundary() -> void:
	var bits := PackedInt64Array([0, -9223372036854775808, 1, -9223372036854775807,
		0x000fffffffffffff, 0x0010000000000000, 0x7ff8000000000000, 0x7ff8000000000001,
		-2251799813685247, 0x3ff0000000000001, -4616189618054758399, 0x7ff0000000000000, -4503599627370496])
	var original := bits.to_byte_array()
	var values := original.to_float64_array()
	for i in bits.size():
		var row: Dictionary = _native.float64_transport(values[i], values)
		_compare("scalar", original.slice(i * 8, i * 8 + 8).to_float64_array(), PackedFloat64Array([row.scalar]))
		_compare("packed", original.to_float64_array(), row.values)
	var table: Dictionary = _native.literal_table()
	var script := GDScript.new()
	script.source_code = "extends RefCounted\nstatic func values() -> Array:\n\treturn [%s]\n" % ", ".join(table.keys())
	if script.reload() != OK:
		push_error("Cannot compile literal table")
		return
	var parsed: Array = script.values()
	var keys := table.keys()
	for i in keys.size():
		_compare("literals", PackedFloat64Array([parsed[i]]), PackedFloat64Array([table[keys[i]]]))
	var surface := PackedFloat64Array([-INF, INF, -INF, INF, 0.6, 2.5])
	for i in surface.size():
		for x: float in values:
			var edited := surface.duplicate()
			edited[i] = x
			_compare("surface", PackedFloat64Array([int(Terrain.is_valid_surface_table(edited))]),
				PackedFloat64Array([int(_native.surface_table_is_valid(edited))]))


# Match the desktop oracle's 14 operations, with a fixed grid and deterministic finite samples.
func _math() -> void:
	var pool := PackedInt64Array([0, -9223372036854775808, 0x7ff8000000000000, -2251799813685248,
		0x7ff8000000000001, 0x7ff0000000000000, -4503599627370496, 1, -9223372036854775807,
		0x7fefffffffffffff, -4503599627370497]).to_byte_array().to_float64_array()
	pool.append_array(PackedFloat64Array([PI, -PI, TAU, -TAU, 3.0 * PI, PI - 1e-12, -PI + 1e-12, PI + 1e-6,
		1e-5, -1e-5, 0.5, 1.0, -1.0, 2.0, 1e22, -1e22]))
	var a := PackedFloat64Array()
	var b := PackedFloat64Array()
	var c := PackedFloat64Array()
	for x: float in pool:
		for y: float in pool:
			a.append(x)
			b.append(y)
			c.append(pool[_rng.randi_range(0, pool.size() - 1)])
	for i in 2048:
		a.append(_rng.randf_range(-20, 20))
		b.append(_rng.randf_range(-5, 5))
		c.append(_rng.randf_range(-5, 5))
	for fn in 14:
		var results: PackedFloat64Array = _native.math_probe(fn, a, b, c)
		for i in a.size():
			var x := a[i]
			var y := b[i]
			var z := c[i]
			var ref: float
			match fn:
				0: ref = wrapf(x, y, z)
				1: ref = clampf(x, y, z)
				2: ref = maxf(x, y)
				3: ref = minf(x, y)
				4: ref = absf(x)
				5: ref = lerpf(x, y, z)
				6: ref = pow(x, y)
				7: ref = atan2(x, y)
				8: ref = sin(x)
				9: ref = cos(x)
				10: ref = sqrt(x)
				11: ref = Aero._smoothstep(x)
				12: ref = LakeSurface._smoothstep(x)
				13: ref = M.pow_(x, 2)
			_compare("math_%d" % fn, PackedFloat64Array([ref]), PackedFloat64Array([results[i]]))


func _aircraft(plane: String) -> void:
	var loaded := AircraftData.load_file("res://data/aircraft/%s.json" % plane)
	if not loaded.ok:
		push_error(str(loaded.errors))
		return
	var model: Dictionary = loaded.model
	var prepared: Dictionary = _native.prepare_aero(model)
	if not prepared.ok:
		push_error(str(prepared))
		return
	_report.aircraft[plane] = loaded.input_identity.sha256
	for i in 256:
		var s := PackedFloat64Array([0, 0, -0.1 if i % 2 else -100, _rng.randf_range(0, 55),
			_rng.randf_range(-5, 5), _rng.randf_range(-10, 10)])
		s.append_array(M.q_from_euler(0.2, _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)))
		s.append_array(PackedFloat64Array([0.1, -0.2, 0.3]))
		var wind := M.v3(2.0, -3.0, 0.25)
		var air := Air.compute(s, wind, 1.225)
		var aileron := _rng.randf_range(-0.35, 0.35)
		var d := {elevator = 0.12, aileron_right = aileron, aileron_left = -aileron, rudder = -0.1, flap = 0.0}
		var da := PackedFloat64Array([d.elevator, d.aileron_right, d.aileron_left, d.rudder, d.flap])
		var ref := PackedFloat64Array([air.v_air[0], air.v_air[1], air.v_air[2], air.V, air.alpha, air.beta, air.qbar])
		_compare(plane + "_air", ref, _native.aero_component(1, s, wind, 1.225, da, 0.37, 0.0))
		var ge := GroundEffect.factors(s, model, 0.0)
		_compare(plane + "_global", Aero._global_loads(s, air, d, model, 1.225, 0.37, ge),
			_native.aero_component(4, s, wind, 1.225, da, 0.37, 0.0))
		_compare(plane + "_loads", Aero.loads(s, air, d, model, 1.225, 0.37, 0.0),
			_native.aero_loads(s, wind, 1.225, da, 0.37, 0.0))
