extends SceneTree
## VQ-RTL-S3. Energy, optical depth and angular limits independent of the GPU.
const Atmosphere := preload("res://render/atmosphere.gd")
const Daylight := preload("res://render/weather/daylight_column.gd")
var checks := 0
var failed := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		printerr(label)
		failed += 1


func _initialize() -> void:
	var previous := Atmosphere.state
	for elevation in [-6.0, 0.0, 2.0, 2.001, 4.0, 5.999, 6.0, 60.0]:
		var snapshot := {"sun_elevation_deg": elevation}
		Atmosphere.state = {"sun_elevation_deg": 1.95, "light_source": "sun", "light_elevation_deg": elevation}
		var weight := Atmosphere._column_weight({})
		_check(weight == Atmosphere._column_weight(snapshot), "snapshot and flow agree")
		if elevation <= 2.001:
			_check(weight < 0.000001, "no low-sun jump at the handoff")
		elif elevation == 4.0:
			_check(weight == 0.5, "halfway through the handoff")
		else:
			_check(weight > 0.999999, "full daylight")
		_check(Atmosphere._column_weight({"sun_elevation_deg": 4.0}) == 0.5, "snapshot overrides flow")
	Atmosphere.state = {"sun_elevation_deg": -5.0, "light_source": "moon", "light_elevation_deg": 50.0}
	_check(Atmosphere._column_weight({}) == 0.0, "moon cannot activate daylight")
	Atmosphere.state = previous
	var noon := Daylight.new(1.0, 0.00004)
	var low := Daylight.new(0.10, 0.00004)
	var hazy := Daylight.new(1.0, 0.0001)
	_check(noon.sun_transmission.x > noon.sun_transmission.z, "blue extinction")
	_check(low.sun_transmission.z < noon.sun_transmission.z, "low solar path")
	_check(hazy.sun_transmission.y < noon.sun_transmission.y, "aerosol extinction")
	_check(absf(Daylight._distance(64.0, 1.0) - 64.0) < 0.0001, "vertical shell")
	_check(Daylight._distance(64, 0.0) > 900.0, "finite tangent path")
	for column in [noon, low, hazy]:
		_check(column.aerial[0] == Vector3.ZERO, "no path")
		_check(column.aerial[32].x > column.aerial[4].x, "aerial growth")
		_check(column.zenith.is_finite() and column.ambient.is_finite(), "finite sky")
		_check(column.multiple[0].is_finite() and column.multiple[0].length() > 0.0, "indirect energy")
		for i in range(1, Daylight.LAYERS):
			var lower: Vector3 = column.solar[i - 1]
			var upper: Vector3 = column.solar[i]
			_check(lower.min(upper) == lower and upper.max(Vector3.ONE) == Vector3.ONE, "solar transmission bounds")
		for row in Daylight.VIEWS:
			for x in 3:
				var texel: Color = column.sky_view.get_pixel(x, row)
				_check(texel.r >= 0 and texel.g >= 0 and texel.b >= 0 and is_finite(texel.r + texel.b + texel.g), "sky texture")
	print("RT daylight: %s passed, %s failed" % [checks - failed, failed])
	quit(1 if failed else 0)
