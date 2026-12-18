## LU-RT: real lamps around the runway, so the ray-tracing lane traces their light (and the normal renderer lights
## the turf with them too). Built from the field-lights data (app/data/fields/lights.json):
## - every runway-edge stake gets its own small omni light (steady warm white); every threshold stake two half-space
##   spots, green toward the approach and red toward the runway, as a real threshold/end light (and as the stake optics);
## - four runway end identifier lights (REIL) beside the thresholds flash white, synchronised, 60 per minute;
## - an aerodrome beacon on the field mast turns two opposed spots, white and green, at 15 rpm (30 flashes per
##   minute): its beams sweep the field and the trees, and its lens flashes as a beam crosses the eye.
## Colours and rates follow FAA AIM 2-1 / AC 150/5345-12C and ICAO Annex 14 as summarised in
## docs/research/scenery-investigations/SC-FIREFLY-RT/README.md#runway-lamps. The lamps switch with the club's
## night factor (AirfieldLighting meta "night_factor": its profile, activation and dusk curve). Low lighting
## quality keeps the painted pools instead. Reduced flashes: no REIL, a steady dim beacon lens, no sweeping beams.
## Presentation only. Per frame it sets about 24 light energies and two rotations: GDScript, measured trivial;
## native code would add no value here (ray-traced realism plan, design decision 9).
extends Node3D

const Airfield := preload("res://render/landscape_upgrade/airfield_lighting.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const Exposure := preload("res://render/world/exposure.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const POINT_SHADER := preload("res://render/landscape_upgrade/runway_lamp_point.gdshader")

const NODE_NAME := "RunwayLamps"
const EDGE_ROLE := "runway_edge"
const THRESHOLD_ROLE := "runway_threshold"
## Stake lamps: their pool on the turf (5 cd at 0.12 m lights about 1.5 m around).
const STAKE_RANGE_M := 1.6
## Threshold faces: as airfield_lighting.gd's near-threshold marker (83 deg half-angle, its green and red).
const THRESHOLD_GREEN := Color("#22e66d")
const THRESHOLD_RED := Color("#ff453c")
const THRESHOLD_FACE_DEG := 83.0
## REIL: small LED units, 40 cd peak, 0.35 m up, 1.2 m outboard of the edge line and 1.5 m before the threshold.
const REIL_INTENSITY_CD := 40.0
const REIL_HEIGHT_M := 0.35
const REIL_OUTBOARD_M := 1.2
const REIL_BEFORE_M := 1.5
const REIL_RANGE_M := 5.0
const REIL_LENS_M := 0.08
const REIL_PERIOD_S := 1.0
const REIL_RISE_S := 0.06
const REIL_HOLD_S := 0.06
const REIL_FALL_S := 0.22
## Beacon: two opposed heads, 15 rpm; a small aerodrome beacon of 15,000 cd per beam, 5 deg half-angle, aimed 5 deg
## up like real beacons (their beam sits above the horizon), so it sweeps tree crowns and hills, not the turf.
const BEACON_INTENSITY_CD := 15000.0
const BEACON_RPM := 15.0
const BEACON_SPOT_DEG := 5.0
const BEACON_ELEVATION_DEG := 5.0
const BEACON_RANGE_M := 420.0
const BEACON_ABOVE_MAST_M := 0.35
const BEACON_LENS_M := 0.30
## Apparent width of the flash as a beam sweeps past the eye (Gaussian sigma in azimuth).
const BEACON_LOBE_SIGMA_DEG := 7.0
const BEACON_REDUCED_LEVEL := 0.12
const WHITE := Color(1.0, 0.95, 0.88)
const GREEN := Color(0.15, 1.0, 0.35)
## Display ceiling for a lamp's light after exposure, so a lamp keeps its hue at night (as club_fixtures.gd).
const LIGHT_DISPLAY_CAP := 0.6

var stake_lights: Array[Light3D] = []
var reil_lights: Array[OmniLight3D] = []
var beacon_spots: Array[SpotLight3D] = []
var beacon_at := Vector3(INF, INF, INF)
var _conversion := 100000.0
var _stake_energy: Array[float] = []
var _airfield: Node
var _points: MultiMeshInstance3D
var _point_material: ShaderMaterial
var _beacon_material: ShaderMaterial
var _beacon_point: MultiMeshInstance3D
var active := false
## The beacon lens as last presented: output 0-1 (with the night factor) and colour.
var lens_level := 0.0
var lens_tint := WHITE


static func supported() -> bool:
	return LightingPolicy.quality != "low"


## Builds the lamps under `parent` (the world, beside FieldLights and AirfieldLighting, which the ray-tracing
## controller reads as field lamp owners). Returns null when the data has no stake rows.
static func install(parent: Node, lights_data: Dictionary = {}) -> Node3D:
	if not supported() or parent == null:
		return null
	var data := lights_data if not lights_data.is_empty() else FieldLights.load_from()
	if not data.get("ok", false):
		return null
	var node: Node3D = load("res://render/landscape_upgrade/runway_lamps.gd").new()
	node.name = NODE_NAME
	parent.add_child(node)
	if not node.build(data.lights, parent.get_node_or_null("AirfieldLighting")):
		node.queue_free()
		return null
	return node


func build(lights: Dictionary, airfield: Node) -> bool:
	_conversion = maxf(float(lights.get("conversion", 100000.0)), 1.0)
	var edge_rows: Array = []
	var threshold_rows: Array = []
	for fx: Dictionary in lights.get("fixtures", []):
		if str(fx.get("type", "")) != "stake_row" or not (fx.get("points", null) is Array):
			continue
		var role := str(fx.get("role", ""))
		if role == EDGE_ROLE:
			edge_rows.append(fx)
		elif role == THRESHOLD_ROLE:
			threshold_rows.append(fx)
	for fx: Dictionary in edge_rows + threshold_rows:
		var color := Color(fx.color) if fx.has("color") else FieldLights.kelvin_color(float(fx.get("color_temperature", 4000.0)))
		for point: Array in fx.points:
			_stake(FieldLights._render(float(point[0]), float(point[1]), float(fx.get("height", 0.12))), color,
				float(fx.get("intensity", 5.0)), str(fx.role))
	if stake_lights.is_empty():
		return false
	_bind_airfield(airfield)
	_build_reil(edge_rows, threshold_rows)
	for installation: Dictionary in lights.get("installations", []):
		if str(installation.get("type", "")) == "mast":
			_build_beacon(FieldLights._render(float(installation.get("north", 0.0)), float(installation.get("east", 0.0)),
				float(installation.get("height", 0.0)) + BEACON_ABOVE_MAST_M))
			break
	return true


func _bind_airfield(helper: Node) -> void:
	_airfield = helper
	if helper is Airfield:
		helper.edge_color_changed.connect(_set_edge_color)
		_set_edge_color(helper.edge_color())


func _set_edge_color(color: Color) -> void:
	for lamp in stake_lights:
		if lamp is OmniLight3D:
			lamp.light_color = color


func _stake(at: Vector3, color: Color, intensity_cd: float, role: String) -> void:
	if role == THRESHOLD_ROLE:
		# Two faces: green toward the approach (outward along the runway), red toward the runway.
		var outward := Vector3.RIGHT if at.x >= 0.0 else Vector3.LEFT
		for face in [[THRESHOLD_GREEN, outward], [THRESHOLD_RED, -outward]]:
			var spot := SpotLight3D.new()
			spot.spot_angle = THRESHOLD_FACE_DEG
			spot.spot_attenuation = 2.0
			spot.spot_range = STAKE_RANGE_M
			spot.basis = Basis.looking_at(face[1])
			_add_stake_light(spot, at, face[0], intensity_cd, role)
		return
	var light := OmniLight3D.new()
	light.omni_range = STAKE_RANGE_M
	light.omni_attenuation = 1.0
	_add_stake_light(light, at, color, intensity_cd, role)


func _add_stake_light(light: Light3D, at: Vector3, color: Color, intensity_cd: float, role: String) -> void:
	light.name = "%s_%d" % [role, stake_lights.size()]
	light.position = at
	light.light_color = color
	light.light_size = 0.05
	light.shadow_enabled = false # the ray-tracing lane traces it; raster keeps it shadowless and cheap
	light.set_meta("role", "runway_lamp")
	light.visible = false
	add_child(light)
	stake_lights.append(light)
	_stake_energy.append(intensity_cd / _conversion)


## REIL beside both thresholds: outboard of each edge row, just before the threshold row, facing along the runway.
func _build_reil(edge_rows: Array, threshold_rows: Array) -> void:
	if edge_rows.is_empty() or threshold_rows.is_empty():
		return
	var lateral: Array[float] = []
	for fx: Dictionary in edge_rows:
		for point: Array in fx.points:
			if not lateral.has(float(point[0])):
				lateral.append(float(point[0]))
	lateral.sort()
	var ends: Array[float] = []
	for fx: Dictionary in threshold_rows:
		for point: Array in fx.points:
			if not ends.has(float(point[1])):
				ends.append(float(point[1]))
	if lateral.size() < 2 or ends.is_empty():
		return
	var mid: float = 0.5 * (float(ends.min()) + float(ends.max()))
	var heads: Array[Vector3] = []
	for along: float in ends:
		var outward := signf(along - mid) if absf(along - mid) > 0.01 else 1.0
		for side in [lateral[0] - REIL_OUTBOARD_M, lateral[-1] + REIL_OUTBOARD_M]:
			heads.append(FieldLights._render(side, along + outward * REIL_BEFORE_M, REIL_HEIGHT_M))
	for at in heads:
		var light := OmniLight3D.new()
		light.name = "REIL_%d" % reil_lights.size()
		light.position = at
		light.light_color = WHITE
		light.omni_range = REIL_RANGE_M
		light.light_size = REIL_LENS_M
		light.set_meta("lamp_diameter_m", REIL_LENS_M)
		light.shadow_enabled = false
		light.set_meta("role", "reil")
		light.visible = false
		add_child(light)
		reil_lights.append(light)
	_points = _point_batch("REILHeads", heads, REIL_LENS_M, REIL_INTENSITY_CD)
	_point_material = _points.material_override as ShaderMaterial


func _build_beacon(at: Vector3) -> void:
	beacon_at = at
	for i in 2:
		var spot := SpotLight3D.new()
		spot.name = "BeaconBeam%d" % i
		spot.position = at
		spot.light_color = WHITE if i == 0 else GREEN
		spot.spot_angle = BEACON_SPOT_DEG
		spot.spot_angle_attenuation = 1.0
		spot.spot_range = BEACON_RANGE_M
		spot.light_size = BEACON_LENS_M
		spot.set_meta("lamp_diameter_m", BEACON_LENS_M)
		spot.shadow_enabled = false
		spot.set_meta("role", "beacon")
		spot.visible = false
		add_child(spot)
		beacon_spots.append(spot)
	_beacon_point = _point_batch("BeaconLens", [at], BEACON_LENS_M, BEACON_INTENSITY_CD)
	_beacon_material = _beacon_point.material_override as ShaderMaterial


func _point_batch(label: String, heads: Array, lens_m: float, intensity_cd: float) -> MultiMeshInstance3D:
	Exposure.register()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = heads.size()
	for i in heads.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, heads[i]))
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var material := ShaderMaterial.new()
	material.shader = POINT_SHADER
	material.set_shader_parameter(&"radiance", intensity_cd / (pow(lens_m * 0.5, 2.0) * _conversion))
	material.set_shader_parameter(&"size_m", lens_m)
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 1.0
	node.visible = false
	add_child(node)
	return node


## REIL output at a clock time (0 dark, 1 full): a short LED strobe, all units in step.
static func reil_pulse(clock_s: float) -> float:
	var t := fposmod(clock_s, REIL_PERIOD_S)
	if t < REIL_RISE_S:
		return smoothstep(0.0, REIL_RISE_S, t)
	if t < REIL_RISE_S + REIL_HOLD_S:
		return 1.0
	return 1.0 - smoothstep(REIL_RISE_S + REIL_HOLD_S, REIL_RISE_S + REIL_HOLD_S + REIL_FALL_S, t)


## Beacon head azimuth (rad, about +Y) at a clock time; head 1 points the opposite way.
static func beacon_azimuth(clock_s: float) -> float:
	return fposmod(clock_s * BEACON_RPM / 60.0, 1.0) * TAU


## How strongly a beam at `beam_azimuth` is seen from `direction` (horizontal angle, rad): a Gaussian lobe.
static func beacon_lobe(beam_azimuth: float, view_azimuth: float) -> float:
	var difference := wrapf(beam_azimuth - view_azimuth, -PI, PI)
	var sigma := deg_to_rad(BEACON_LOBE_SIGMA_DEG)
	return exp(-0.5 * (difference * difference) / (sigma * sigma))


## Per presented frame, with the presented simulation clock and the camera.
func present(camera: Camera3D, clock_s: float) -> void:
	if not is_instance_valid(_airfield) and get_parent() != null:
		# Night options rebuild the club lighting: follow the new helper and hand it the stake pools again.
		_bind_airfield(get_parent().get_node_or_null("AirfieldLighting"))
		active = false
	var factor := float(_airfield.get_meta("night_factor", 0.0)) if is_instance_valid(_airfield) else 0.0
	var on := factor > 0.0 and is_finite(clock_s)
	if on != active:
		active = on
		if is_instance_valid(_airfield) and _airfield.has_method("set_real_stake_lamps"):
			_airfield.set_real_stake_lamps(on)
	var exposure := maxf(Exposure.last, 1e-6)
	var cap := LIGHT_DISPLAY_CAP / exposure
	var edge_cap := Airfield.EDGE_SPILL_DISPLAY_CAP / exposure
	for i in stake_lights.size():
		stake_lights[i].visible = on
		var limit := edge_cap if stake_lights[i] is OmniLight3D else cap
		stake_lights[i].light_energy = minf(_stake_energy[i], limit) * factor if on else 0.0
	var reduced := LightingPolicy.reduced_flashes
	var reil := reil_pulse(clock_s) if on and not reduced else 0.0
	for light in reil_lights:
		light.visible = reil > 0.0
		light.light_energy = minf(REIL_INTENSITY_CD / _conversion, cap) * factor * reil
	if _points != null:
		_points.visible = reil > 0.0
		for i in _points.multimesh.instance_count:
			_points.multimesh.set_instance_custom_data(i, Color(WHITE.r, WHITE.g, WHITE.b, reil * factor))
	if beacon_spots.is_empty():
		return
	var azimuth := beacon_azimuth(clock_s)
	var sweep := on and not reduced
	for i in beacon_spots.size():
		var spot := beacon_spots[i]
		var heading := azimuth + PI * float(i)
		spot.basis = Basis.from_euler(Vector3(deg_to_rad(BEACON_ELEVATION_DEG), heading, 0.0))
		spot.visible = sweep
		spot.light_energy = BEACON_INTENSITY_CD / _conversion * factor if sweep else 0.0
	var lens := 0.0
	var tint := WHITE
	if on and is_instance_valid(camera) and beacon_at.is_finite():
		var to_eye := camera.global_position - beacon_at
		# Spots shine along -Z: heading h aims along (-sin h, 0, -cos h); the eye lies at the same heading `view`.
		var view := atan2(-to_eye.x, -to_eye.z)
		var white := beacon_lobe(azimuth, view)
		var green := beacon_lobe(azimuth + PI, view)
		lens = BEACON_REDUCED_LEVEL if reduced else maxf(white, green)
		tint = WHITE if reduced or white >= green else GREEN
	lens_level = lens * factor
	lens_tint = tint
	_beacon_point.visible = lens_level > 0.0
	_beacon_point.multimesh.set_instance_custom_data(0, Color(tint.r, tint.g, tint.b, lens_level))
