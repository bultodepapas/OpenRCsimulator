## One exhaust pulse per crank turn. The aircraft two-stroke spectrum is the
## starting point. Intake, case rattle and clutch levels are authored for the car.
extends "res://audio/car_voice.gd"

const Glow := preload("res://audio/glow_voice.gd")
const Oscillator := preload("res://render/engine_voice.gd")
const MAX_ENGINE_RPM := 45000.0
static var _exhaust := PackedFloat32Array()

var phase_cycles := 0.0
var current_rpm := 0.0
var last_clutch_level := 0.0
var last_transient_level := 0.0
var _target_rpm := 0.0
var _target_load := 0.0
var _target_clutch := 0.0
var _load := 0.0
var _clutch := 0.0
var _running := false
var _gate := 0.0
var _noise_state := 2463534242
var _intake := 0.0
var _cycle_gain := 1.0
var _pipe := 0.0
var _pipe_prev := 0.0
var _spark := 0.0


func _init() -> void:
	# Seven orders at 45,000 RPM stay below Nyquist. Bake once, as in EngineVoice.
	if not _exhaust.is_empty():
		return
	_exhaust.resize(Oscillator.TABLE_SIZE + 1)
	for i in Oscillator.TABLE_SIZE:
		var angle := TAU * i / Oscillator.TABLE_SIZE
		var pulse := 0.0
		for k in Glow.HARMONICS_2T.size():
			pulse += Glow.HARMONICS_2T[k] * sin(angle * (k + 1))
		_exhaust[i] = pulse
	_exhaust[Oscillator.TABLE_SIZE] = _exhaust[0]


func _observe_motor(telemetry: Dictionary, controls: Dictionary) -> void:
	var nested: Variant = telemetry.get("nitro")
	var engine: Dictionary = nested if nested is Dictionary else telemetry
	_target_rpm = clampf(_number(engine.get("engine_rpm")), 0.0, MAX_ENGINE_RPM)
	_running = engine.get("engine_running") == true and _number(engine.get("fuel_kg")) > 0.0 and _target_rpm > 0.0
	var throttle := _number(engine.get("throttle_fraction", controls.get("throttle_fraction", controls.get("throttle"))))
	var flow := clampf(_number(engine.get("fuel_flow_kg_per_s")) / 0.0005, 0.0, 1.0)
	var torque := clampf(_number(engine.get("engine_torque_nm")) / 0.65, 0.0, 1.0)
	_target_load = clampf(0.52 * throttle + 0.18 * flow + 0.30 * torque, 0.0, 1.0)
	var slip := minf(1.0, absf(_number(engine.get("clutch_slip"))))
	var engagement := clampf(_number(engine.get("clutch_engagement")), 0.0, 1.0)
	var transmitted := maxf(absf(_number(engine.get("clutch_torque_nm"))), 0.1 * absf(_number(engine.get("wheel_drive_torque_nm"))))
	_target_clutch = 0.0
	if slip > 0.02 and (engagement > 0.0 or transmitted > 0.0):
		_target_clutch = slip * maxf(0.12, engagement) * (0.012 + 0.024 * minf(1.0, transmitted))


func is_sound_eligible() -> bool:
	return _running and not _muted


func reset_output_fade() -> void:
	super()
	_gate = 0.0
	_intake = 0.0
	_pipe = 0.0
	_pipe_prev = 0.0
	_spark = 0.0


func _render_motor(output: PackedVector2Array) -> void:
	last_clutch_level = 0.0
	last_transient_level = 0.0
	if not _running and _gate == 0.0:
		return
	if _gate == 0.0:
		# A first observation (including resume) is not an acceleration from zero.
		current_rpm = _target_rpm
		_load = _target_load
		_clutch = _target_clutch
	# An exhaust pulse rings the pipe at a fixed frequency between firings.
	var pole := exp(-1.0 / (RATE * 0.00085))
	var resonance := 2.0 * pole * cos(TAU * 1170.0 / RATE)
	var rpm_alpha := 1.0 - exp(-1.0 / (RATE * 0.012))
	var load_alpha := 1.0 - exp(-1.0 / (RATE * 0.018))
	for i in output.size():
		_gate = move_toward(_gate, 1.0 if _running else 0.0, FADE_STEP)
		if _gate == 0.0:
			break
		var transient := minf(1.0, absf(_target_rpm - current_rpm) / 3500.0) if _running else 0.0
		if _running:
			current_rpm += (_target_rpm - current_rpm) * rpm_alpha
		_load += (_target_load - _load) * load_alpha
		_clutch += (_target_clutch - _clutch) * rpm_alpha
		var pulse := Oscillator.sample(_exhaust, phase_cycles)
		var angle := TAU * phase_cycles
		_noise_state = (_noise_state * 1103515245 + 12345) & 0x7fffffff
		var noise := float(_noise_state) / 1073741823.5 - 1.0
		_intake += 0.47 * (noise - _intake)
		var ring := resonance * _pipe - pole * pole * _pipe_prev + _spark
		_pipe_prev = _pipe
		_pipe = ring
		_spark = 0.0
		var exhaust := pulse * _cycle_gain * (0.056 + 0.058 * _load + 0.018 * current_rpm / MAX_ENGINE_RPM)
		var rattle := (0.022 + 0.028 * _load) * sin(2.0 * angle)
		var clutch := _clutch * sin(11.0 * angle)
		var burst := transient * 0.055 * _intake
		var breath := (0.022 + 0.068 * _load) * (0.32 + absf(pulse)) * _intake
		var sample := clampf(_gate * (exhaust + rattle + clutch + breath + burst + ring), -MAX_OUTPUT_PEAK, MAX_OUTPUT_PEAK)
		output[i] = Vector2(sample, sample)
		last_clutch_level = maxf(last_clutch_level, absf(_gate * clutch))
		last_transient_level = maxf(last_transient_level, absf(_gate * burst))
		phase_cycles += current_rpm / (60.0 * RATE)
		if phase_cycles >= 1.0:
			phase_cycles -= 1.0
			# Cycle-to-cycle variation is strongest at idle. Never jitter crank timing.
			_cycle_gain = 1.0 + noise * (0.30 - 0.22 * _load)
			_spark = (0.035 + 0.014 * _load) * _cycle_gain
