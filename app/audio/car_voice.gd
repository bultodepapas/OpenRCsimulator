## One detached rolling, tire scrub and impact mix for both car powertrains.
extends RefCounted

const Body := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const RATE := 22050.0
const MAX_BLOCK_FRAMES := 4096
const MAX_OUTPUT_PEAK := 0.82
const FADE_STEP := 1.0 / (RATE * 0.006)

var last_skid_level := 0.0
var road_kind := "hard"
var roll_speed := 0.0
var roll_level := 0.0
var slip_level := 0.0
var mud_fraction := 0.0
# Peaks survive until the spatial players consume them, even across short contacts.
var wall_hit := 0.0
var shell_hit := 0.0
var landing := 0.0
var takeoff := false
var touchdown := false
var _air_ticks := -1
var _touchdown_ticks := 0
var _wall_held := false
var _bump_held := false
var _spin := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var _radius := 0.0
var _last_energy := -1.0
var _surface_types := {}
var _muted := false
var _roll := 0.0
var _scrub := 0.0
var _roll_gain := 0.0
var _scrub_gain := 0.0
var _brightness := 0.1
var _road_seed := 1234567
var _rumble := 0.0
var _grit := 0.0
var _impact_peak := 0.0
var _impact := 0.0
var _impact_phase := 0.0


func set_surfaces(rows: Array) -> void:
	_surface_types.clear()
	for row: Dictionary in rows:
		_surface_types[row.id] = row.type


func set_wheels(state: PackedFloat64Array, model: Dictionary) -> void:
	_radius = _number(model.get("tire_radius_m"))
	for i in Body.CORNER_COUNT:
		var index := Body.WHEEL_SPIN + i
		_spin[i] = _number(state[index]) if index < state.size() else 0.0


func clear_events() -> void:
	wall_hit = 0.0
	shell_hit = 0.0
	landing = 0.0
	takeoff = false
	touchdown = false


## Call every accepted tick. True only on a new wall strike, when the scene should resolve the material.
func capture_contact(telemetry: Dictionary, weight_n: float) -> bool:
	if not is_finite(weight_n) or weight_n <= 0.0:
		return false
	# Shell contacts have no wheel load. Damage keeps the last energy after
	# separation, so only a new observation can contribute a hit.
	var damage: Variant = telemetry.get("damage")
	if damage is Dictionary:
		var energy := _number(damage.get("last_impact_energy_j"))
		if _last_energy >= 0.0 and energy != _last_energy:
			var hull: Variant = telemetry.get("hull_in_contact")
			if hull is PackedByteArray and hull.has(1):
				shell_hit = maxf(shell_hit, clampf((energy - 0.15) / 5.0, 0.0, 1.0))
				_impact = maxf(_impact, clampf((energy - 0.15) * 0.055, 0.0, 0.32))
		_last_energy = energy
	var support := 0.0
	var loads: Variant = telemetry.get("wheel_load_n")
	if loads is PackedFloat64Array:
		for load: float in loads:
			if is_finite(load):
				support += maxf(0.0, load)
	var load_ratio := support / weight_n
	var wall_ratio := _number(telemetry.get("wall_normal_load_n")) / weight_n
	var strike := not _wall_held and wall_ratio >= 0.35
	if strike:
		_wall_held = true
	elif wall_ratio < 0.05:
		_wall_held = false
	if strike or wall_hit > 0.0:
		wall_hit = maxf(wall_hit, minf(wall_ratio / 6.0, 1.0))

	# At 240 Hz ignore single-wheel skips and initial spawns in mid-air.
	if not telemetry.get("airborne", load_ratio <= 0.02):
		if _air_ticks >= 12:
			_touchdown_ticks = 18
		_air_ticks = 0
	elif _air_ticks >= 0:
		_air_ticks += 1
		if _air_ticks == 12:
			takeoff = true
	if _touchdown_ticks > 0:
		_touchdown_ticks -= 1
		if load_ratio > 1.15:
			touchdown = true
			landing = maxf(landing, 0.15)
			_touchdown_ticks = 0
	if load_ratio < 1.4:
		_bump_held = false
	elif load_ratio > 2.6 and not _bump_held:
		_bump_held = true
		landing = maxf(landing, 0.12)
	if landing > 0.0:
		landing = maxf(landing, minf((load_ratio - 1.0) / 6.0, 1.0))

	var shock := maxf(load_ratio, wall_ratio)
	if shock < 1.6:
		_impact_peak = 0.0
	elif shock > 2.6:
		var level := minf((shock - 2.6) * 0.08, 0.32)
		if level <= _impact_peak:
			return strike
		if _impact < 0.001:
			_impact_phase = 0.0
		_impact = minf(0.32, _impact + level - _impact_peak)
		_impact_peak = level
	return strike


func observe(telemetry: Dictionary, controls: Dictionary, paused: bool, enabled: bool) -> void:
	roll_speed = 0.0
	roll_level = 0.0
	slip_level = 0.0
	mud_fraction = 0.0
	_muted = paused or not enabled
	if _muted:
		reset_output_fade()
		clear_events()
		_air_ticks = -1
		_touchdown_ticks = 0
		_wall_held = _number(telemetry.get("wall_normal_load_n")) > 0.0
		_bump_held = false
		_impact = 0.0
		_impact_peak = 0.0
		# A resumed tick may arrive before the first unpaused render.
		var damage: Variant = telemetry.get("damage")
		_last_energy = _number(damage.get("last_impact_energy_j")) if damage is Dictionary else -1.0
		return
	_observe_motor(telemetry, controls)
	_roll = 0.0
	# Dissipated wall power remains available even with all wheels unloaded.
	var scrape := clampf(-_number(telemetry.get("wall_friction_power_w")) / 130.0, 0.0, 1.0)
	_scrub = 0.085 * sqrt(scrape)
	var contacts: Variant = telemetry.get("wheel_in_contact")
	if not contacts is PackedByteArray:
		return
	var loads: Variant = telemetry.get("wheel_load_n")
	var speeds: Variant = telemetry.get("wheel_slip_speed_m_per_s")
	var ratios: Variant = telemetry.get("wheel_slip_ratio")
	var env: Variant = telemetry.get("environment")
	var mud: Variant = env.get("wheel_mud") if env is Dictionary else null
	var loaded := 0
	var rolling_speed := 0.0
	for i in mini(Body.CORNER_COUNT, contacts.size()):
		if not contacts[i] or (loads is PackedFloat64Array and (i >= loads.size() or _number(loads[i]) <= 0.0)):
			continue
		loaded += 1
		if mud is PackedFloat64Array and i < mud.size():
			mud_fraction += clampf(_number(mud[i]), 0.0, 1.0)
		rolling_speed += absf(_spin[i]) * _radius
		# A large slip ratio near standstill need not imply appreciable sliding.
		if speeds is PackedFloat64Array and i < speeds.size():
			slip_level = maxf(slip_level, (absf(_number(speeds[i])) - 0.35) / 4.0)
		elif ratios is PackedFloat64Array and i < ratios.size():
			slip_level = maxf(slip_level, (absf(_number(ratios[i])) - 0.12) / 0.8)
	if loaded == 0:
		return
	var id := str(telemetry.get("surface_id", ""))
	var surface := str(_surface_types.get(id, id)).to_lower()
	var loose := surface.contains("gravel") or surface.contains("dirt")
	# The airfield runway and rotor pad both use grass materials.
	var turf := surface in ["runway", "rotorpad", "mud"] or surface.contains("grass") or surface.contains("mown") or surface.contains("rough")
	rolling_speed = rolling_speed / loaded if _radius > 0.0 else absf(_number(telemetry.get("forward_speed_m_per_s")))
	var speed := clampf((rolling_speed - 0.08) / 10.0, 0.0, 1.0)
	_brightness = (0.19 if loose else (0.07 if turf else 0.045)) + speed * 0.065
	road_kind = "dirt" if loose else ("grass" if turf else "hard")
	mud_fraction /= loaded
	if surface == "mud" and not mud is PackedFloat64Array:
		mud_fraction = 1.0
	roll_speed = rolling_speed
	roll_level = sqrt(speed * loaded * 0.25)
	slip_level = minf(1.0, slip_level)
	_roll = roll_level * (0.075 if loose else (0.06 if turf else 0.045))
	_scrub = maxf(_scrub, slip_level * (0.06 if loose or turf else 0.105))


func reset_output_fade() -> void:
	_roll_gain = 0.0
	_scrub_gain = 0.0
	_rumble = 0.0
	_grit = 0.0


func render(frames: int) -> PackedVector2Array:
	var output := PackedVector2Array()
	output.resize(clampi(frames, 0, MAX_BLOCK_FRAMES))
	last_skid_level = 0.0
	if _muted or output.is_empty():
		return output
	_render_motor(output)
	if _roll + _scrub + _roll_gain + _scrub_gain + _impact < 0.00001:
		return output
	var decay := exp(-1.0 / (RATE * 0.035))
	var rumble := _rumble
	var grit := _grit
	var roll_gain := _roll_gain
	var scrub_gain := _scrub_gain
	var seed := _road_seed
	var skid_peak := 0.0
	for i in output.size():
		roll_gain = move_toward(roll_gain, _roll, FADE_STEP * 0.15)
		scrub_gain = move_toward(scrub_gain, _scrub, FADE_STEP * 0.15)
		seed = (seed * 1103515245 + 12345) & 0x7fffffff
		var noise := float(seed) / 1073741823.5 - 1.0
		rumble += _brightness * (noise - rumble)
		grit += 0.63 * (noise - grit)
		var skid := scrub_gain * (grit - rumble)
		skid_peak = maxf(skid_peak, absf(skid))
		var sample := output[i].x + roll_gain * rumble + skid
		if _impact > 0.00001:
			sample += _impact * (sin(_impact_phase) + 0.28 * grit)
			_impact_phase += TAU * (82.0 + 180.0 * _impact) / RATE
			_impact *= decay
		sample = clampf(sample, -MAX_OUTPUT_PEAK, MAX_OUTPUT_PEAK)
		output[i] = Vector2(sample, sample)
	_rumble = rumble
	_grit = grit
	_roll_gain = roll_gain
	_scrub_gain = scrub_gain
	_road_seed = seed
	last_skid_level = skid_peak
	return output


func _observe_motor(_telemetry: Dictionary, _controls: Dictionary) -> void:
	pass


func _render_motor(_output: PackedVector2Array) -> void:
	pass


static func _number(value: Variant) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else 0.0
