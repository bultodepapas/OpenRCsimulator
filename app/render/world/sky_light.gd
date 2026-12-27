## LGT-22, LGT-21: the light that the drawn sky sends to surfaces, and the sun in proportion to it ("natural light").
## The old fill mixes 60% horizon into light that comes from the whole sky, which makes it more than twice too strong
## and equal from every side. Here the fill is the drawn sky weighted by the cosine: gradient, sunset glow and clouds.
## High and Mobile read it by direction from the sky's own cubemap, whose lower half holds the light that the field
## returns. Compatibility keeps one flat colour, because it would apply exposure to the cubemap twice.
## All values are irradiance / PI in scene units, so 1.0 = 100,000 lx on level ground.
extends RefCounted

## The default light since LGT-26. OPENRC_NATURAL_LIGHT=off brings the old balance back for one release, for comparison and
## in case a player's graphics driver has trouble with it. Read once at startup.
static var enabled := OS.get_environment("OPENRC_NATURAL_LIGHT") != "off"
## VQ-RTL D.1. Compare the same natural fill on the patched Forward+ renderer.
## Read once before constructing the sky. Keep exactly the same policy for Off and Full.
static var rt_directional_fill := OS.get_environment("OPENRC_RT_DIRECTIONAL_FILL") == "1"

## The sun and moon on surfaces, against the old balance. It keeps the total on level ground at 45° under the calibrated
## sky: (1.177 total - 0.247 fill) / 0.597 sun. test_sky_light.gd derives it again.
const SUN_GAIN := 1.557
## How much deeper a projected shadow is than under the old balance: the sun's share of the light, 0.79 against 0.51.
const SHADE_DEPTH := 1.55
## Share of zenith in the cosine-weighted gradient, 1 - 2 B(2, 3.6): sky.gdshader mixes toward it with 1 - (1 - y)^2.6.
const ZENITH_SHARE := 0.8792
const GRADIENT := 2.6
## The calibrated sky's own deck: Spec coverage 0.35, clusters 0.35.
const CLASSIC_COVERAGE := 0.35
const CLASSIC_TONE := 0.88 # drawn cloud brightness / cloud_lin (sky.gdshader: 1 to 0.82 with density)
## Mean density of cloud_field.gdshaderinc cloud_density() at coverage 0, 0.1 ... 1 (500 points, five seeds).
const DECK_BODY: PackedFloat32Array = [0.0, 0.0, 0.007, 0.034, 0.102, 0.245, 0.459, 0.667, 0.831, 0.942, 0.989]
## Mean brightness / cloud_lin of a layered deck by shape (SkyAppearance.shape_code): directional light 0.84, dark body
## 0.85, then each shape's own shading. Stratus: set between the noon and evening skies drawn on two GPUs.
const DECK_TONE: PackedFloat32Array = [0.71, 0.71, 0.71, 0.77, 0.54, 0.67]
## Cover at which decks begin to block the sun everywhere, and at which only DECK_LEAK of it is left (estimates). The
## cards: Fair cumulus 0.4, Broken 0.6, Building Storm 0.9, Overcast and Electrical Storm above 0.9.
const DECK_OPENS := 0.62
const DECK_CLOSES := 0.90
const DECK_LEAK := 0.02
## Share of the direct light that a solid cloud keeps from the ground (estimate). LGT-24.
const CLOUD_BLOCKS := 0.9
## The stars together, about 0.001 lx (estimate: starlight and unresolved stars without airglow, which the drawn night sky
## already has). They are drawn as points, so no fill contains them. By day it is ten million times below the sky.
const STARLIGHT := Vector3(0.9, 1.0, 1.15) * 1.0e-8
## Light that level ground sends back up. Spec.GRASS, half way to grey for soil, dry grass and runway (estimate).
const FIELD_ALBEDO := Vector3(0.145, 0.169, 0.109)


## Light on level ground from a sky without clouds. Each glow is [colour, exponent k, height in radians].
static func clear_sky(zenith: Vector3, haze: Vector3, glows: Array = []) -> Vector3:
	var out := haze.lerp(zenith, ZENITH_SHARE)
	for glow: Array in glows:
		var colour: Vector3 = glow[0]
		if colour != Vector3.ZERO:
			out += colour * _around(glow[1]) * _upward(glow[2])
	return out


## Mean of max(cos azimuth, 0)^k over the full circle. Within 2% of the gamma-function form for every k >= 0.
static func _around(k: float) -> float:
	return 1.0 / sqrt(TAU * maxf(k, 0.0) + 4.0)


## Cosine-weighted mean over height of a horizon glow: exp(-elevation / height), inside the sky's own gradient.
static func _upward(height: float) -> float:
	var sum := 0.0
	for i in 8:
		var y := (i + 0.5) / 8.0
		sum += exp(-asin(y) / maxf(height, 1.0e-3)) * pow(1.0 - y, GRADIENT) * 2.0 * y
	return sum / 8.0


## The calibrated sky's fixed glow around the sun, cos^8 of the angle, as a share of its colour. Used by fixed Day.
static func scatter_share(sun: Vector3) -> float:
	var sum := 0.0
	for i in 6:
		var y := (i + 0.5) / 6.0
		var ring := sqrt(1.0 - y * y)
		for j in 12:
			var az := TAU * j / 12.0
			sum += pow(maxf(Vector3(ring * cos(az), y, ring * sin(az)).dot(sun), 0.0), 8.0) * pow(1.0 - y, GRADIENT) * 2.0 * y
	return sum / 72.0


static func deck_body(coverage: float) -> float:
	var at := clampf(coverage, 0.0, 1.0) * 10.0
	var low := mini(int(at), 9)
	return lerpf(DECK_BODY[low], DECK_BODY[low + 1], at - low)


## The same sky behind the calibrated deck.
static func classic_deck(clear: Vector3, cloud: Vector3) -> Vector3:
	return clear.lerp(cloud * CLASSIC_TONE, deck_body(CLASSIC_COVERAGE))


## The same sky behind a card's decks, upper first, as sky.gdshader paints them. `arrays`: SkyAppearance.shader_arrays().
## `by_height`: factor on the light of a cloud at a height in metres (twilight.gd).
static func decks(clear: Vector3, cloud: Vector3, arrays: Dictionary, by_height := Callable()) -> Vector3:
	var out := clear
	for index in range(int(arrays.layer_count) - 1, -1, -1):
		var layer: Vector4 = arrays.layer_parameters[index]
		var shape := clampi(roundi((arrays.layer_motion[index] as Vector4).w), 0, DECK_TONE.size() - 1)
		var body := deck_body(layer.z)
		if shape == 3: # stratus closes with its coverage
			body = maxf(body, 0.90 * smoothstep(0.52, 0.94, layer.z))
		var light := cloud * (by_height.call(layer.x) as Vector3) if by_height.is_valid() else cloud
		out = out.lerp(light * DECK_TONE[shape], minf(body * layer.w * float(arrays.cloud_density), 0.98))
	return out


## Share of the sun or moon that comes through a card's decks (LGT-23). Scattered clouds leave it whole between their
## shadows, and the ground draws those shadows itself. As the decks close over the field, only a trace is left.
static func through(arrays: Dictionary) -> float:
	var open := 1.0
	for index in int(arrays.layer_count):
		var layer: Vector4 = arrays.layer_parameters[index]
		var body := deck_body(layer.z)
		if roundi((arrays.layer_motion[index] as Vector4).w) == 3:
			body = maxf(body, 0.90 * smoothstep(0.52, 0.94, layer.z))
		open *= 1.0 - minf(body * layer.w * float(arrays.cloud_density), 0.98)
	return lerpf(1.0, DECK_LEAK, smoothstep(DECK_OPENS, DECK_CLOSES, 1.0 - open))


## The patched renderer normally takes the flat estimate. Patch 0010 can also
## sample the natural sky in reflected hit lighting when this trial is enabled.
static func by_direction() -> bool:
	return _directional(RenderingServer.get_rendering_device() != null, RenderingServer.has_method(&"openrc_rt_get_status"),
		RenderingServer.get_current_rendering_method(), rt_directional_fill)


static func _directional(has_device: bool, patched: bool, renderer: String, trial: bool) -> bool:
	return has_device and (not patched or (trial and renderer == "forward_plus"))
