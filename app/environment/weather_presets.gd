## Weather choices for player flights. All configurations are validated by the simulation on use.
extends RefCounted

const WindConfig := preload("res://physics/wind_config.gd")

## Player default at Club field. FROM 070° gives the eastbound start 1.41 m/s headwind
## and 0.51 m/s crosswind from the left. Gust peaks are increments above the steady wind.
const NORMAL := {
	"format": WindConfig.TURBULENCE_FORMAT,
	"speed_mps": 1.5,
	"from_deg": 70.0,
	"gust_mps": 0.6,
	"gust_up_mps": 0.15,
	"gust_duration_s": 4.5,
	"gust_period_s": 12.0,
	"gust_delay_s": 2.0,
	"turbulence_rms_mps": [0.15, 0.15, 0.08],
	"turbulence_tau_s": 1.7,
	"turbulence_seed": 20261011,
}


static func entries() -> Array[Dictionary]:
	var presets := WindConfig.presets()
	presets.append({id = "normal", label = "Normal", config = NORMAL.duplicate(true)})
	return presets


static func entry(id: String) -> Dictionary:
	for choice: Dictionary in entries():
		if choice.id == id:
			return choice
	return {}


static func preset(id: String) -> Dictionary:
	return entry(id).get("config", {})
