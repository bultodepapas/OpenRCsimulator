## Point samples for checking the independent SPLASH mode reconstruction.
extends SceneTree

const Config := preload("res://physics/wind_spatial_config.gd")
const Field := preload("res://physics/wind_spatial_field.gd")

func _initialize() -> void:
	var raw := Config.defaults()
	raw.profile.reference_speed_mps = 3.0
	raw.profile.reference_from_deg = 225.0
	raw.identity.seed_u32 = 107
	raw.turbulence.merge({mode_count = 64, rms_mps = 1.0, min_wavelength_m = 2.0,
		max_wavelength_m = 100.0, coherence_time_s = 4.0}, true)
	var wind := Field.build(raw)
	raw.turbulence.rms_mps = 0.0
	var control := Field.build(raw)
	if not wind.ok or not control.ok:
		quit(1)
		return
	var p := PackedFloat64Array([0.0, 0.0, -4.62])
	var samples := []
	for t: float in [0.0, 0.1, 7.3, 119.9, 1800.0, 3599.9]:
		var a: Dictionary = wind.field.sample_world(p, t)
		var b: Dictionary = control.field.sample_world(p, t)
		if not a.ok or not b.ok:
			quit(1)
			return
		var gust := []
		for i in 3:
			gust.append(a.wind_ned_mps[i] - b.wind_ned_mps[i])
		samples.append([t, gust])
	print("Production sonic fixture ", JSON.stringify(samples, "", false, true))
	quit(0)
