## Focused research comparison. The full native installer has separate qualification gates.
extends "../../../../research/native-kernel/electric_stage_oracle.gd"

const ID := "impulso-xl"


func _source_hashes() -> Dictionary:
	var hashes := super._source_hashes()
	for path: String in [Catalog.data_for(ID, "ideal"), Catalog.data_for(ID, "pack"),
			"res://data/ground/impulso_xl/wheel_profiles.json",
			"res://data/batteries/packs/lipo-6s1p-2600-30c-class.json"]:
		hashes[path] = FileAccess.get_sha256(path)
	return hashes


func _checks() -> void:
	_report.format = "openrc-impulso-electric-comparison v1"
	_report.electric_stage = {cases = [], trajectories = [], events = [], event_not_applicable = []}
	var ticks := int(_options.get("ticks", "64"))
	if _states < 1 or ticks < 8:
		_failures.append("Need positive states and at least eight ticks")
		return
	for supply: String in ["ideal", "pack"]:
		for weather: String in ["calm", "gusty", "hot-high"]:
			var config := ElectricWeather.preset(weather)
			if weather == "gusty": config.gust_delay_s = 0.0
			var scenario := {id = weather, config = config}
			_check_electric_stage(ID, supply, scenario, _states)
			if weather == "gusty":
				_check_electric_trajectory(ID, supply, scenario, ticks)
		_check_electric_event(ID, supply, "rotor-stop-restart", ticks)
	_check_electric_event(ID, "pack", "battery-exhaustion", ticks)
	_check_electric_event(ID, "pack", "esc-soft-cut", ticks)
