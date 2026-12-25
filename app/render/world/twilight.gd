## LGT-34: what the last sunlight still reaches after it has left the field: mountain tops, clouds by their height, and the
## air opposite the sun, where the shadow of the Earth rises under a pink band (the Belt of Venus).
##
## The sun stands higher for a high point, because its horizon lies lower: 1.2 degrees at 1500 m, 3 degrees at 9000 m.
## Colours are the direct sunlight of the sky table (SkyState.row().cloud, 1500 m up) at the sun height that gives a point
## the same light. research/dynamic-lighting/twilight_arch.py prints the atmosphere model that these numbers were fitted to.
extends RefCounted

const SkyLight := preload("res://render/world/sky_light.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const Spec := preload("res://spec.gd")

const TABLE_HEIGHT_M := 1500.0 # CLOUD_DECK_M in tools/world/sky_table.py
const HORIZON_DIP := 0.03213 # degrees per square root of a metre: sqrt(2 / 6360 km)
## Sunlight at another height is that of the table with the sun higher by dip * (x + y * sun height), the factor held
## between z and w. Fitted to the model from 3 to 9 km with the sun between +5 and -2 degrees: transmittance within 0.06.
const HEIGHT_FIT := Vector4(1.3, 0.17, 0.9, 2.0)
## Sunlight at field height with the horizon out of the way, against that at TABLE_HEIGHT_M (the model at sunset).
const FIELD_SHARE := 0.45
const SUN_RADIUS_DEG := 0.27
## Sun heights over which mountains and clouds go over to the light of the day, which has no height in it.
const DAY := Vector2(6.0, 12.0)
## No cloud of a sky card, up to 20 km, has sunlight below this sun height.
const NIGHT_DEG := -6.0

## Sunlight at TABLE_HEIGHT_M for a sun from LIGHT_LOW up, one texel for each half degree.
const LIGHT_LOW := -2.0
const LIGHT_TEXELS := 41

## Off only for a comparison (tests/capture_lighting.gd --dusk=0). Set it before a world is built.
static var enabled := true
static var _light: ImageTexture


static func on() -> bool:
	return enabled and SkyLight.enabled


static func light_texture() -> ImageTexture:
	if _light == null:
		var image := Image.create_empty(LIGHT_TEXELS, 1, false, Image.FORMAT_RGBAH)
		for i in LIGHT_TEXELS:
			var light: Vector3 = SkyState.row(LIGHT_LOW + 0.5 * i).cloud
			image.set_pixel(i, 0, Color(light.x, light.y, light.z))
		_light = ImageTexture.create_from_image(image)
	return _light


static func _elevation(state: Dictionary) -> float:
	return rad_to_deg(asin(clampf((state.sun_dir as Vector3).y, -1.0, 1.0)))


static func _evening(elevation: float) -> float:
	return 1.0 - smoothstep(DAY.x, DAY.y, elevation)


## Height in degrees of the edge of the Earth's shadow, opposite a sun at `elevation`. The model's red light rises to half
## its strength there: 2, 4, 7, 10 and 14 degrees up with the sun 1 to 5 degrees down.
static func shadow_edge_deg(elevation: float) -> float:
	var down := maxf(-elevation, 0.0)
	return 1.9 * down + 0.2 * down * down


## For `dusk` in clear_sky.gdshaderinc: toward the sun on the ground plane, height of the edge (radians), and how much of
## it shows. `cover`: closed clouds hide it.
static func shadow(state: Dictionary, cover: float) -> Vector4:
	if state.is_empty() or not on():
		return Vector4(0.0, 0.0, 0.0, 0.0)
	var elevation := _elevation(state)
	var toward := Vector2(state.sun_dir.x, state.sun_dir.z).normalized()
	var shown := (1.0 - smoothstep(-1.5, 1.0, elevation)) * smoothstep(-6.5, -4.0, elevation) * (1.0 - cover)
	return Vector4(toward.x, toward.y, deg_to_rad(shadow_edge_deg(elevation)), shown)


## For the clouds in sky.gdshader: sun height (degrees), how much the height of a cloud counts, the light of a cloud at
## TABLE_HEIGHT_M that is not direct sun, and all of its light.
static func clouds(state: Dictionary, cover: float) -> Dictionary:
	if state.is_empty() or not state.has("cloud_rest") or not on():
		return {sun = Vector2.ZERO, rest = Vector3.ONE, whole = Vector3.ONE}
	var elevation := _elevation(state)
	return {sun = Vector2(elevation, _evening(elevation) * (1.0 - cover) if elevation > NIGHT_DEG else 0.0), rest = state.cloud_rest,
		whole = SkyState.row(elevation).cloud + state.cloud_rest}


## Light of a cloud overhead at `height_m` against one at TABLE_HEIGHT_M. The shader does the same along each ray.
static func cloud_gain(clouds_now: Dictionary, height_m: float) -> Vector3:
	var sun: Vector2 = clouds_now.sun
	if sun.y <= 0.0:
		return Vector3.ONE
	var lift := clampf(HEIGHT_FIT.x + HEIGHT_FIT.y * sun.x, HEIGHT_FIT.z, HEIGHT_FIT.w) * HORIZON_DIP * (sqrt(maxf(height_m, 0.0)) - sqrt(TABLE_HEIGHT_M))
	var light: Vector3 = SkyState.row(clampf(sun.x + lift, LIGHT_LOW, LIGHT_LOW + 0.5 * (LIGHT_TEXELS - 1))).cloud + clouds_now.rest
	return Vector3.ONE.lerp(light / clouds_now.whole, sun.y)


## LGT-37, for the storm tower (weather/storm_bank.gd): how the light of a cloud at TABLE_HEIGHT_M is shared out between the
## sun, the moon and everything that has no direction, at the tower's foot and at its top. {} leaves its light flat.
static func tower(state: Dictionary, cover: float, base_m: float, top_m: float) -> Dictionary:
	if state.is_empty() or not state.has("cloud_rest") or not on():
		return {}
	var now := clouds(state, cover)
	var rest: Vector3 = now.rest / now.whole
	var open := 1.0 - cover
	var by_moon: bool = state.light_source == "moon"
	var moon := open * float(state.cloud_light1_weight if by_moon else state.cloud_light2_weight)
	var out := {storm_sun = state.sun_dir, storm_moon = state.moon_dir, moon_share = moon}
	for end: Array in [["low", base_m], ["high", top_m]]:
		var whole := cloud_gain(now, end[1])
		var sun := (whole - rest).max(Vector3.ZERO) * open
		out["sun_" + end[0]] = sun
		out["fill_" + end[0]] = (whole - sun - Vector3.ONE * moon).max(whole * 0.05)
	return out


## For ridge_haze.gdshader, in the units of the directional light: the sun at field height as if no horizon hid it (its w is
## the sun height in degrees), the sun at TABLE_HEIGHT_M, and what the directional light already gives. `card`: the sky
## card's factor on the sun.
static func summits(state: Dictionary, card: float) -> Dictionary:
	var off := {low = Vector4.ZERO, high = Vector3.ZERO, main = Vector3.ZERO, toward = Vector3.UP}
	if state.is_empty() or not on():
		return off
	var elevation := _elevation(state)
	var shown := _evening(elevation) * card * SkyLight.SUN_GAIN
	if shown <= 0.0 or elevation < -2.0:
		return off
	var now := SkyState.row(elevation)
	var day := SkyState.row(SkyState.ANCHOR_ELEVATION_DEG)
	var colour: Color = (Spec.ATMOSPHERE.sun_color as Color).srgb_to_linear()
	var scale := Vector3(colour.r, colour.g, colour.b) * float(Spec.ATMOSPHERE.sun_energy) * shown / (day.sun as Vector3)
	var high: Vector3 = now.cloud * scale
	var main: Vector3 = now.sun * scale
	var low := main.max(high * FIELD_SHARE)
	return {low = Vector4(low.x, low.y, low.z, elevation), high = high, main = main, toward = state.sun_dir}
