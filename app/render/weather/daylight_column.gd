## VQ-RTL-S3. Static sea-level daylight trial in kilometres. Single scattering
## plus two isotropic orders using up/down streams. No simulation state.
extends RefCounted

const LAYERS := 24
const VIEWS := 48
const EARTH_KM := 6371.0
const RAYLEIGH := Vector3(0.0058, 0.0135, 0.0331)
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
const STREAM_COSINE := 0.577350269
const G := 0.76

var sun_transmission := Vector3.ONE
var horizon := Vector3.ZERO
var zenith := Vector3.ZERO
var ambient := Vector3.ZERO
var sky_view: Image
var aerial := PackedVector3Array()
var solar := PackedVector3Array()
var multiple := PackedVector3Array()
var _rayleigh := PackedVector3Array()
var _aerosol := PackedVector3Array()
var _extinction := PackedVector3Array()


static func _exp_neg(v: Vector3) -> Vector3:
	return Vector3(exp(-v.x), exp(-v.y), exp(-v.z))


static func _height(i: int) -> float:
	var fraction := float(i) / LAYERS
	return 64.0 * fraction * fraction


## Distance along a ray to the top of a spherical shell. The rational form
## avoids subtracting nearly equal radii near zenith.
static func _distance(h: float, mu: float) -> float:
	var a := EARTH_KM * mu
	var b := h * (2.0 * EARTH_KM + h)
	return b / (sqrt(a * a + b) + a) if h > 0.0 else 0.0


func _init(mu: float, beta_per_m: float) -> void:
	mu = clampf(mu, 0.035, 1.0)
	# Bound the clear-sky aerosol term. Weather still owns local fog.
	var mie := clampf(1000.0 * beta_per_m - RAYLEIGH.y, 0.001, 0.08)
	for i in LAYERS:
		var h := 0.5 * (_height(i) + _height(i + 1))
		_rayleigh.append(RAYLEIGH * exp(-h / 8.0))
		_aerosol.append(Vector3.ONE * (mie * exp(-h / 1.2)))
		_extinction.append(_rayleigh[i] + _aerosol[i])
		solar.append(Vector3.ZERO)
		multiple.append(Vector3.ZERO)
	for i in range(LAYERS - 1, -1, -1):
		var distance := _distance(_height(i + 1), mu) - _distance(_height(i), mu)
		var half_step := _exp_neg(_extinction[i] * (distance * 0.5))
		solar[i] = sun_transmission * half_step
		sun_transmission = solar[i] * half_step
	var incoming := solar.duplicate()
	for order in 2:
		incoming = _scatter_order(incoming)
		for i in LAYERS:
			multiple[i] += incoming[i]
	# Each row contains the Rayleigh, Mie and isotropic terms. Phase varies
	# with azimuth and is evaluated by the sky shader after interpolation.
	# Half floats: some drivers cannot filter 32-bit ones.
	sky_view = Image.create(3, VIEWS, false, Image.FORMAT_RGBAH)
	var weight_sum := 0.0
	for j in VIEWS:
		var y := float(j) / (VIEWS - 1)
		var parts := _view(y)
		for k in 3:
			var v := parts[k]
			sky_view.set_pixel(k, j, Color(v.x, v.y, v.z))
		var mean := Vector3.ZERO
		for angle in 12:
			var cosine := y * mu + sqrt(maxf(0.0, (1.0 - y*y) * (1.0 - mu*mu))) * cos(TAU * (angle + 0.5) / 12.0)
			mean += radiance(parts, cosine) / 12.0
		var weight := y * (0.5 if j == VIEWS - 1 else 1.0)
		ambient += mean * weight
		weight_sum += weight
		if j == 0:
			horizon = mean
		if j == VIEWS - 1:
			zenith = mean
	ambient /= weight_sum
	for i in 33:
		# Low flight paths, 0–8 km. Store in-scattered radiance separately
		# from surface colour. The native fog approximation is achromatic.
		aerial.append(horizon * (1.0 - exp(-beta_per_m * 250.0 * i)))


func _scatter_order(incident: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(LAYERS)
	for direction in [1, -1]:
		var flux := Vector3.ZERO
		for j in LAYERS:
			var i: int = j if direction > 0 else LAYERS - 1 - j
			var extinction := _extinction[i]
			var albedo := (_rayleigh[i] + _aerosol[i] * 0.9) / extinction
			var step := _exp_neg(extinction * (0.5 * (_height(i + 1) - _height(i)) / STREAM_COSINE))
			var source := albedo * incident[i] * (Vector3.ONE - step)
			var center := flux * step + source
			result[i] += center * 0.5
			flux = center * step + source
	return result


func _view(y: float) -> PackedVector3Array:
	var transmission := Vector3.ONE
	var r := Vector3.ZERO
	var m := Vector3.ZERO
	var bounce := Vector3.ZERO
	for i in LAYERS:
		var ds := _distance(_height(i + 1), y) - _distance(_height(i), y)
		var step := _exp_neg(_extinction[i] * ds)
		var integral := transmission * (Vector3.ONE - step) / _extinction[i]
		r += integral * _rayleigh[i] * solar[i]
		m += integral * _aerosol[i] * 0.9 * solar[i]
		bounce += integral * (_rayleigh[i] + _aerosol[i] * 0.9) * multiple[i]
		transmission *= step
	return PackedVector3Array([r, m, bounce])


static func radiance(parts: PackedVector3Array, cosine: float) -> Vector3:
	var rayleigh := 0.75 * (1.0 + cosine * cosine)
	var mie := (1.0 - G * G) / pow(1.0 + G * G - 2.0 * G * clampf(cosine, -1.0, 1.0), 1.5)
	return (parts[0] * rayleigh + parts[1] * mie + parts[2]) / (4.0 * PI)
