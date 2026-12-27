# L0d: the shader clock wraps simulation time to [0, 1024) s in 64-bit before shaders see it.
# The wiring (main feeds the session's simulation time every frame) is checked end to end in test_e2e_input.gd.
# Run: godot --headless --path . --script res://tests/test_shader_clock.gd
extends SceneTree

const ShaderClock := preload("res://render/shader_clock.gd")

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_check("t = 0 → 0", ShaderClock.value(0.0) == 0.0)
	_check("t = 1000.25 s → 1000.25", ShaderClock.value(1000.25) == 1000.25)
	_check("t = 2049.5 s → 1.5 (wrapped twice)", ShaderClock.value(2049.5) == 1.5)
	_check("a frequency of k/1024 Hz is seamless across the wrap", is_equal_approx(sin(TAU * 3.0 / 1024.0 * ShaderClock.value(1024.0 + 0.1)), sin(TAU * 3.0 / 1024.0 * 0.1)))
	_check("wrapping happens in float64: a 10-day flight keeps millisecond resolution",
		absf(ShaderClock.value(864000.0 + 0.001) - (fposmod(864000.0, 1024.0) + 0.001)) < 1e-9)
	ShaderClock.register()
	ShaderClock.register() # idempotent (adding twice would be an engine error)
	var have := RenderingServer.global_shader_parameter_get_list() # fine headless; editor-only under a real renderer
	_check("sim_clock and wind_vec registered once", have.count(&"sim_clock") == 1 and have.count(&"wind_vec") == 1, str(have))
	_check("gust travel registered once", have.count(&"gust_travel") == 1)
	_check("rotor wash registered once", have.count(&"openrc_rotor_wash") == 1)
	_check("propeller axis registered once", have.count(&"openrc_prop_axis") == 1)
	ShaderClock.update(2049.5)
	_check("update remembers the value it sent", ShaderClock.last_clock == 1.5 and ShaderClock.last_wind == Vector3.ZERO)
	_test_travel()
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


## Gusts drift with the wind (gusts.gdshaderinc): steadily, across both wraps, and without a leap at a restart.
func _test_travel() -> void:
	var start := ShaderClock.last_travel
	ShaderClock.update(3.0)
	_check("calm air carries nothing", ShaderClock.last_travel == start)
	ShaderClock.update(3.5, Vector3(4.0, 0.0, -2.0))
	_check("half a second of wind", (ShaderClock.last_travel - Vector2(fposmod(start.x + 2.0, 1024.0), fposmod(start.y - 1.0, 1024.0))).length() < 1e-3)
	var before := ShaderClock.last_travel
	ShaderClock.update(3.5, Vector3(4.0, 0.0, -2.0))
	_check("a paused clock stands still", ShaderClock.last_travel == before)
	ShaderClock.update(900.0, Vector3(4.0, 0.0, -2.0))
	ShaderClock.update(2.0, Vector3(4.0, 0.0, -2.0))
	_check("a jump in time moves nothing", ShaderClock.last_travel == before)
	var way := PackedFloat64Array([1023.5, 0.5])
	way = ShaderClock.travelled(way, Vector3(8.0, 0.0, -8.0), 0.125)
	_check("it wraps with the pattern, both ways", way[0] == 0.5 and way[1] == 1023.5, str(way))
	_check("a broken wind sample changes nothing", ShaderClock.travelled(way, Vector3(NAN, 0.0, 0.0), 0.1) == way)
	ShaderClock.update(1023.9, Vector3(1.0, 0.0, 0.0))
	before = ShaderClock.last_travel
	ShaderClock.update(1024.1, Vector3(1.0, 0.0, 0.0))
	_check("the clock's own wrap is an ordinary step", absf(fposmod(ShaderClock.last_travel.x - before.x, 1024.0) - 0.2) < 1e-3)
	# Every wave must fit a whole number of times into the 1,024 m after which the travel wraps.
	var source := FileAccess.get_file_as_string("res://render/gusts.gdshaderinc")
	var waves := RegEx.create_from_string("([0-9.]+) \\* \\(?p\\.").search_all(source)
	_check("gust waves are whole per wrap", waves.size() >= 12 and source.contains("/ 1024.0")
		and waves.all(func(wave: RegExMatch) -> bool: return wave.get_string(1).to_float() == roundf(wave.get_string(1).to_float())), str(waves.size()))
