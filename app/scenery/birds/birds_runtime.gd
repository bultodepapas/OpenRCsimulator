## SC-BIRD-08: the Birds node's only per-frame work (poll()):
## - settles finished arrivals and departures, so a transition never replays when sim_clock wraps at 1024 s; when the
##   clock stands still (Home's fixed picture, a paused flight) for STILL_SECONDS of real time, pending transitions
##   settle at once,
##   so a Settings change shows there and then;
## - follows flowing time: World.flow_to/flow_frame update Atmosphere.state without committing lighting, so when the
##   sun moves by FLOW_SUN_STEP_DEG or crosses noon the director runs again on that state;
## - follows the weather: when the rendered cloud cover changes by CLOUD_STEP the director runs again;
## - follows Settings → Graphics → Birds: a new preference applies at once (birds fly away or arrive).
## Presentation only: reads ShaderClock, Atmosphere.state and cloud cover; writes the birds' own MultiMeshes.
extends Node3D

const Atmosphere = preload("res://render/atmosphere.gd")
const BirdDirector = preload("res://scenery/birds/bird_director.gd")
const ShaderClock = preload("res://render/shader_clock.gd")
const STILL_SECONDS := 0.25
const FLOW_SUN_STEP_DEG := 0.1
const CLOUD_STEP := 0.05
const CLOUD_POLL_FRAMES := 30

# Only groups with moving birds have entries. Buffer publication updates the
# per-start durations, so a settled layer never needs to visit the groups.
var transitions: Dictionary[MultiMeshInstance3D, Dictionary] = {}

var _birds: Script = null
var _last_clock := NAN
var _still := 0.0
var _lighting := {}
var _preference_serial := -1
var _flow_sun := NAN
var _afternoon := false
var _cloud := NAN
var _frames := 0


func _ready() -> void:
	_birds = load("res://scenery/birds.gd") # not preloaded: birds.gd preloads this script


func _process(delta: float) -> void:
	poll(delta)


## A staged build or an external lighting commit can happen between polls. Start
## the next comparison from the sky at that commit, including a fixed-time edit.
func record_lighting(lighting: Dictionary, conditions: Dictionary, explicit_clouds: bool) -> void:
	set_meta("conditions", conditions)
	if not is_same(lighting, _lighting):
		_lighting = lighting.duplicate(true)
		# World also passes {} for legacy daylight, with no active sky. Keep
		# these two inputs local when a temporary world installs its own sky.
		if lighting.is_empty() and Atmosphere.state.is_empty():
			_lighting = {sun_elevation_deg = conditions.sun_deg, sun_azimuth_deg = Atmosphere.parameters().sun_azimuth_deg}
		set_meta("lighting", _lighting)
	if _preference_serial != BirdDirector.preference_serial:
		_preference_serial = BirdDirector.preference_serial
		set_meta("preference_serial", _preference_serial)
	_cloud = BirdDirector.cloud_cover() if explicit_clouds else conditions.clouds
	_flow_sun = float(Atmosphere.state.get("sun_elevation_deg", NAN)) if lighting.is_empty() else NAN
	_afternoon = conditions.afternoon


## One frame's work (delta = real seconds since the last frame); returns true when the birds changed. Public so tests
## can drive it without a frame loop.
func poll(delta: float = 1.0 / 60.0) -> bool:
	if _birds == null:
		_birds = load("res://scenery/birds.gd")
	var clock: float = ShaderClock.last_clock
	_still = _still + delta if clock == _last_clock else 0.0
	_last_clock = clock
	var flow_changed := false
	if _lighting.is_empty() and Atmosphere.state.has("sun_elevation_deg"):
		var sun := float(Atmosphere.state.sun_elevation_deg)
		flow_changed = is_nan(_flow_sun) or absf(sun - _flow_sun) >= FLOW_SUN_STEP_DEG \
			or BirdDirector.afternoon(Atmosphere.state) != _afternoon
	elif not is_nan(_flow_sun):
		flow_changed = true
	_frames += 1
	var changed := flow_changed or _preference_serial != BirdDirector.preference_serial \
		or (_frames % CLOUD_POLL_FRAMES == 1 and absf(BirdDirector.cloud_cover() - _cloud) >= CLOUD_STEP)
	if changed:
		_birds.apply_lighting(self, _lighting)
	if transitions.is_empty():
		return changed
	return _birds.settle(self, clock, _still >= STILL_SECONDS) or changed
