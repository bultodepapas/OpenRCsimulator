## A chosen clock time (Natural Random, a paused time edit, View at night) as one scene-local lighting snapshot.
## LGT-14: World shows its `when` through the Field World sky (sky_state.gd): moon, stars, lamps and exposure included.
## The other values are that sky's sun and colours, in the form of Spec.ATMOSPHERE, for readers without a world.
extends RefCounted

const Spec = preload("res://spec.gd")
const Solar = preload("res://environment/solar_position.gd")
const Ephemeris = preload("res://render/world/ephemeris.gd")
const SkyState = preload("res://render/world/sky_state.gd")
const PROFILE: String = "openrc-lighting-curves v1" # part of the saved format


## Input is validated by the UI/CLI boundary. Legacy returns the original parameters exactly.
static func snapshot(config: Dictionary) -> Dictionary:
	var result: Dictionary = Spec.ATMOSPHERE.duplicate(true)
	if config.get("mode", "legacy") == "legacy":
		return result
	var when := moment(config)
	var sky := Ephemeris.sky(when)
	var state := SkyState.state(sky)
	var sunlit: bool = state.light_source == "sun"
	result.when = when
	result.solar = Solar.evaluate(config)
	result.zenith = _colour(state.zenith_lin)
	result.haze = _colour(state.haze_lin)
	result.haze_energy = 1.0
	result.cloud_color = _colour(state.cloud_lin)
	result.exposure = state.exposure
	result.tonemapper = state.tonemapper
	result.sun_azimuth_deg = sky.sun.azimuth_deg
	result.disc_elevation_deg = sky.sun.elevation_deg
	result.sun_elevation_deg = maxf(sky.sun.elevation_deg, 0.05)
	result.sun_energy = state.light_energy if sunlit else 0.0
	if sunlit:
		result.sun_color = state.light_color
	result.cloud_silver_strength = Spec.ATMOSPHERE.cloud_silver_strength * smoothstep(-0.8333, 6.0, sky.sun.elevation_deg)
	result.shadow_strength = SkyState.sun_shadow_strength(sky.sun.elevation_deg)
	result.disc_cloud_occlusion = true
	return result


## The validated configuration's clock and place as Ephemeris.sky() input.
static func moment(config: Dictionary) -> Dictionary:
	var date: PackedStringArray = str(config.date).split("-")
	return {year = int(date[0]), month = int(date[1]), day = int(date[2]), hour = float(config.local_seconds) / 3600.0,
		utc_offset_h = float(config.utc_offset_minutes) / 60.0, latitude_deg = float(config.latitude_deg),
		longitude_deg = float(config.longitude_deg)}


static func _colour(linear: Vector3) -> Color:
	return Color(linear.x, linear.y, linear.z).linear_to_srgb()


static func context(config: Dictionary, lighting: Dictionary) -> Dictionary:
	var encoded: String = JSON.stringify(config, "", true, true)
	return {
		format = "openrc-visual-context v1", mode = "fixed", config = config.duplicate(true),
		config_sha256 = encoded.sha256_text(), profile = "legacy-spec" if config.mode == "legacy" else PROFILE,
		solar = lighting.get("solar", {}).duplicate(true),
		exposure = lighting.exposure, moon = "not-modelled" if config.mode == "legacy" else "field-world", illumination_kind = "estimated",
	}
