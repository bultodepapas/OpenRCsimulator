## SG-06 · Wide first lift. Training aid for the flat engineering field only.
extends RefCounted

const Wind := preload("res://physics/wind_config.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")

const HEIGHT_M := 80.0
# Near best glide, with extra speed for banked lift. Keep the calm and hand starts separate.
const TRAINER_ENTRY_MPS := 8.5
const NORTH_M := 60.0
const EAST_M := -20.0
const DRIFT_MPS := 0.5
const LIFE_S := 600.0
const EPOCH_S := LIFE_S * 0.5
const TAU_S := 0.4
const WARMUP_S := 0.5

var _tick := -1
var _elapsed := 0.0
var _climb := NAN


## Keep the same spatial law, background wind and world clock for the no-cell control.
static func weather(with_cell := true) -> Dictionary:
	var base := Wind.SpatialPresets._steady(0.5, 270.0)
	base.identity.epoch_offset_s = EPOCH_S
	base.domain.half_extent_north_m = 2500.0
	base.domain.half_extent_east_m = 2500.0
	base.domain.max_height_agl_m = 1000.0
	base.domain.time_horizon_s = 3600.0
	var built := Wind.SpatialConfig.thermal_defaults(base)
	if not built.ok: return {}
	var config := Wind.spatial_defaults()
	config.spatial_wind = built.config
	if with_cell:
		config.spatial_wind.thermal_field.cells = [{
			id = "wide_first_lift", birth_s = 0.0, duration_s = LIFE_S,
			center_ne_m = [NORTH_M, EAST_M - DRIFT_MPS * EPOCH_S],
			drift_ne_mps = [0.0, DRIFT_MPS], radius_m = 50.0,
			top_agl_m = 200.0, peak_updraft_mps = 1.8,
		}]
	return config


func reset() -> void:
	_tick = -1
	_elapsed = 0.0
	_climb = NAN


## One-pole low-pass of aircraft climb from accepted ground velocity, sampled at the
## simulation cadence. A missing or invalid sample requires fresh warmup.
func observe(sample: Dictionary) -> void:
	var tick: int = sample.tick
	if tick == _tick: return
	var dt: float = sample.dt
	if not sample.valid or not is_finite(dt) or dt <= 0.0 or not is_finite(sample.velocity_ned[2]):
		reset()
		return
	var up: float = -sample.velocity_ned[2]
	if _tick < 0 or tick != _tick + 1:
		_climb = up
		_elapsed = 0.0
	else:
		_climb += (up - _climb) * (1.0 - M.exp_(-dt / TAU_S))
	_tick = tick
	_elapsed += dt


func climb_mps() -> float:
	return _climb if _elapsed + 1e-12 >= WARMUP_S else NAN


func _bearing(north: float, east: float) -> String:
	var distance := sqrt(north * north + east * east)
	if distance < 1.0: return tr("here")
	return tr("%.0f m at %03d°") % [distance, posmod(roundi(rad_to_deg(M.atan2_(east, north))), 360)]


## Explicitly assisted geometry. The return point is the launch ground track, away from the pilot.
func hud(state: PackedFloat64Array, time_s: float) -> String:
	var attitude := M.q_to_euler(state.slice(RB.ATT, RB.ATT + 4))
	var climb := "%+.2f m/s" % climb_mps() if is_finite(climb_mps()) else tr("warming up")
	var remaining := LIFE_S - EPOCH_S - time_s
	var target := tr("Cell expired  ·  Return to field")
	if remaining > 0.0:
		var core := _bearing(NORTH_M - state[0], EAST_M + DRIFT_MPS * time_s - state[1])
		target = tr("Core %s  ·  %d s left") % [core, ceili(remaining)]
	var home := _bearing(60.0 - state[0], -40.0 - state[1])
	return tr("Filtered climb %s   ·   Heading %03d°   ·   Bank %d°\nAid   ·   %s   ·   Home %s") % [
		climb, posmod(roundi(rad_to_deg(attitude[0])), 360), roundi(rad_to_deg(attitude[2])), target, home]
