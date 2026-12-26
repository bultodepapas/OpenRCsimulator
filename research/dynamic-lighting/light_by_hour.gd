## Print what the exposure meter does at every sun height and under every sky card. Calculation only: it draws nothing.
## The game's own SkyState and Atmosphere supply every number, so the tables follow the code.
##
##   "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/dynamic-lighting/light_by_hour.gd"
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
const LUX := 100000.0
const CD_M2 := LUX / PI
const GREY := 0.18
const HOURS: Array[float] = [60.0, 45.0, 30.0, 20.0, 10.0, 6.0, 3.0, 1.0, 0.0, -2.0, -4.0, -6.0, -8.0, -10.0, -12.0, -14.0, -18.0]
const CARD_HOURS: Array[float] = [45.0, 6.0, 1.0, -4.0]
const DUSK_HOURS: Array[float] = [60.0, 45.0, 20.0, 10.0, 6.0, 3.0, 0.0, -2.0, -4.0, -6.0]


func _init() -> void:
	print("Classic sky, no moon. Grey card and sky are linear values on screen, before the tone curve.")
	print("sun deg | direct lx | fill lx | exposure | grey card | lit:shade | sunward horizon cd/m2 | fill r:g:b")
	for sun: float in HOURS:
		var s := _state(sun)
		var direct := float(s.meter_direct)
		var fill := float(s.meter_fill)
		var tint: Vector3 = s.ambient_lin
		tint /= maxf(tint.x, maxf(tint.y, tint.z))
		print(" | ".join([_n(sun), _n(direct * LUX), _n(fill * LUX), _n(s.exposure), "%.4f" % (GREY * (direct + fill) * float(s.exposure)),
			"%.2f" % ((direct + fill) / fill), _n(((s.haze_lin as Vector3) + (s.lobe_lin as Vector3)).dot(LUMA) * CD_M2),
			"%.2f:%.2f:%.2f" % [tint.x, tint.y, tint.z]]))
	print("\nEvery card. The meter keeps the metered sky under %.1f. The drawn sky agrees with it, except between 24 and 2 degrees,\nwhere the scattered sky draws the glow around the sun and this band gets darker." % (SkyState.METER_SKY_MAX_NATURAL if SkyState.SkyLight.enabled else SkyState.METER_SKY_MAX))
	print("card | sun deg | grey card | lit:shade | metered sky | drawn sky")
	for id: String in SkyConfig.EXPECTED_PRESET_IDS:
		Atmosphere.configure_appearance(SkyConfig.for_preset(id))
		for sun: float in CARD_HOURS:
			var s := _state(sun)
			var card := Atmosphere.card_light(s)
			Atmosphere.state = s
			var direct := float(s.meter_direct) * float(card.sun)
			var fill := float(s.meter_fill) * float(card.fill)
			var exposure := 0.6 * SkyState.adapted_gain(s, card, 0.0)
			var drawn := (Atmosphere.visual_haze_linear() + Atmosphere._visual_lobe_linear()).dot(LUMA)
			print(" | ".join([id, _n(sun), "%.4f" % (GREY * (direct + fill) * exposure), "%.2f" % ((direct + fill) / fill),
				"%.2f" % (float(s.meter_sky) * float(card.sky) * exposure), "%.2f" % (drawn * exposure)]))
		Atmosphere.state = {}
	print("\nLight on level ground, lx / exposure, by card and sun height (the choice of when lamps come on).")
	print("card | " + " | ".join(DUSK_HOURS.map(func(sun: float) -> String: return _n(sun) + " deg")))
	for id: String in SkyConfig.EXPECTED_PRESET_IDS:
		Atmosphere.configure_appearance(SkyConfig.for_preset(id))
		var cells: Array[String] = [id]
		for sun: float in DUSK_HOURS:
			var s := _state(sun)
			var card := Atmosphere.card_light(s)
			Atmosphere.state = s
			var lux := (float(s.meter_direct) * float(card.sun) + float(s.meter_fill) * float(card.fill)) * LUX
			cells.append(_n(lux) + " / " + _n(0.6 * SkyState.adapted_gain(s, card, 0.0)))
		print(" | ".join(cells))
		Atmosphere.state = {}
	Atmosphere.configure_appearance(SkyConfig.for_preset("classic"))
	quit()


func _state(sun_deg: float) -> Dictionary:
	return SkyState.state({sun = {azimuth_deg = 270.0, elevation_deg = sun_deg}, lst_deg = 0.0,
		moon = {azimuth_deg = 90.0, elevation_deg = -40.0, phase_angle_deg = 90.0, illuminated = 0.5}})


## Three significant digits.
func _n(value: float) -> String:
	return "0" if value == 0.0 else str(snappedf(value, pow(10.0, floorf(log(absf(value)) / log(10.0)) - 2.0)))
