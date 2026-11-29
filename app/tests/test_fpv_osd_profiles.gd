## CAM-FPV-03a/05a: simulation readout semantics, bounded two-dimensional footprints
## and the real CanvasItem's source-demand lifecycle.
extends SceneTree

const Profiles := preload("res://render/fpv/osd/osd_profiles.gd")
const FlightOsd := preload("res://render/fpv/osd/flight_osd.gd")
const GridFont := preload("res://render/fpv/osd/grid_font.gd")
const VehicleOsd := preload("res://render/fpv/vehicle_osd.gd")

var _failures := 0
var _reads := 0
var _speed := 10.0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		_failures += 1
		printerr("FAIL FPV OSD ", message)


func _text(rows: Array[Dictionary], id: String) -> String:
	for row: Dictionary in rows:
		if row.id == id:
			return row.text
	return ""


func _read() -> Dictionary:
	_reads += 1
	return {tas_mps = _speed}


func _run() -> void:
	_semantics()
	_optional_instruments()
	_footprints()
	await _demand()
	_vehicle_boundary()
	print("FPV OSD profiles: %d failed" % _failures)
	quit(1 if _failures else 0)


func _vehicle_boundary() -> void:
	# Nose up 90 degrees: a 10 m/s forward climb has no horizontal speed.
	# A 6 m/s horizontal wind gives a distinct sqrt(136) m/s true airspeed.
	var h := sqrt(0.5)
	var body := PackedFloat64Array([0.0, 0.0, -12.0, 10.0, 0.0, 0.0, h, 0.0, h, 0.0])
	var sample := VehicleOsd.body_readings(body, PackedFloat64Array([6.0, 0.0, 0.0]))
	_check(absf(float(sample.groundspeed_mps)) < 1e-9 and is_equal_approx(sample.tas_mps, sqrt(136.0))
		and sample.local_alt_m == 12.0 and not VehicleOsd.body_readings(body).has("tas_mps"),
		"body-to-NED rotation separates vertical motion, wind and horizontal speed")
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var osd := VehicleOsd.configure(null, layer, {}, _read)
	_check(osd == null and layer.get_child_count() == 0, "default OSD creates no node")
	var prefs := {camera_osd_profile = "openrc"}
	osd = VehicleOsd.configure(null, layer, prefs, _read)
	osd.present(true, 9, 0.1)
	var reads := _reads
	_check(VehicleOsd.configure(osd, layer, prefs, _read) == osd, "unmodified preferences reuse the same node")
	osd.present(true, 9, 0.1)
	_check(_reads == reads, "unmodified preferences preserve cadence")
	osd = VehicleOsd.configure(osd, layer, {}, _read)
	_check(osd == null and layer.get_child_count() == 0 and _reads == reads, "Off detaches with no sample")
	osd = VehicleOsd.configure(null, layer, prefs, _read)
	_check(osd.name == &"FpvOsd" and layer.get_child_count() == 1, "same-frame re-enable has one live readout")
	layer.free()


func _semantics() -> void:
	_check(Profiles.gimbal_text({mode = "manual", achieved_deg = Vector2(-12, 8), target_deg = Vector2(3, 2), at_limit = [false, true]}) == "PAN -12 TILT 8 LIM",
		"gimbal shows achieved angles and mechanical stops")
	_check(Profiles.gimbal_text({mode = "stabilized_lock", achieved_deg = Vector3(5, -30, 20)}) == "PAN 5 TILT -30 R20"
		and Profiles.gimbal_text({mode = "fixed"}) == "RIGID" and Profiles.gimbal_text(null) == "GIMBAL --",
		"three-axis, rigid and unavailable mounts remain distinct")
	var fields := {tas_mps = 10.0, groundspeed_mps = 0.0, agl_m = -3.048,
		local_alt_m = 30.48, pack_voltage_v = 12.34, throttle_ratio = 0.625}
	var panels := Profiles.compose("ardupilot", 4, "aviation", fields, 3662.0)
	_check(_text(panels, "tas_mps") == "TAS 19 KT" and _text(panels, "eas_mps") == "EAS -- KT",
		"true and equivalent airspeed keep separate sources")
	_check(_text(panels, "groundspeed_mps") == "GS 0 KT", "stationary horizontal speed stays zero")
	_check(_text(panels, "agl_m") == "AGL -10 FT" and _text(panels, "local_alt_m") == "LOC 100 FT",
		"terrain height and local-datum altitude keep their own sign and reference")
	_check(_text(panels, "pack_voltage_v") == "PACK 12.3 V" and _text(panels, "throttle_ratio") == "THR CMD 63%",
		"pack voltage and accepted throttle command retain their quantities")
	_check(_text(panels, "sim_time") == "SIM 61:02" and _text(panels, "source") == "OPENRC SIM",
		"session simulation time and source are identified")
	var invalid := {tas_mps = -1.0, eas_mps = "12", groundspeed_mps = INF, agl_m = NAN,
		pack_voltage_v = false, throttle_ratio = 1.1, local_alt_m = 8e25}
	panels = Profiles.compose("ardupilot", 4, "metric", invalid, 0.0)
	_check(_text(panels, "tas_mps") == "TAS -- KM/H" and _text(panels, "eas_mps") == "EAS -- KM/H"
		and _text(panels, "groundspeed_mps") == "GS -- KM/H", "bad input has no invented speed")
	_check(_text(panels, "agl_m") == "AGL -- M" and _text(panels, "local_alt_m") == "LOC OVR M"
		and _text(panels, "throttle_ratio") == "THR CMD --%" and _text(panels, "pack_voltage_v") == "PACK -- V",
		"unknowns and finite numeric overflow remain distinguishable")
	panels = Profiles.compose("inav", 2, "imperial", fields, 0.0)
	_check(_text(panels, "tas_mps") == "TAS 22 MPH", "imperial speed uses miles per hour")
	_check(_text(Profiles.compose("openrc", 1, "metric", fields, 0.0), "tas_mps") == "TAS 36 KM/H",
		"metric speed uses km/h")


func _optional_instruments() -> void:
	var ids := Profiles.Layout.OPTIONAL_POSITIONS.keys()
	var h := sqrt(0.5)
	var vertical := PackedFloat64Array([0, 0, 0, 10, 0, 0, h, 0, h, 0])
	var sample := VehicleOsd.body_readings(vertical, PackedFloat64Array(), ids)
	_check(not sample.has("heading_deg") and not sample.has("course_deg") and is_equal_approx(sample.climb_mps, 10.0),
		"a vertical nose and vertical travel have no horizontal direction")
	var reverse := PackedFloat64Array([0, 0, 0, -2, 0, 1, 1, 0, 0, 0])
	sample = VehicleOsd.body_readings(reverse, PackedFloat64Array(), ids)
	VehicleOsd.add_pack_readings(sample, 7.2, 108.0, 0.0, sample.groundspeed_mps, ids)
	var expected := {heading_deg = "HDG 000 DEG", course_deg = "TRK 180 DEG", climb_mps = "VSI -1.0 M/S",
		pack_current_a = "CUR 7.2 A", pack_power_w = "PWR 108 W", used_mah = "USED 0 MAH", instant_mah_km = "EFF 1000 MAH/KM"}
	for profile: String in Profiles.Layout.SCREENS:
		for id: String in ids:
			var items := {}
			for other: String in Profiles.Layout.SCREENS[profile][0]:
				items[other] = {visible = false}
			items[id] = {visible = true, x = 0, y = 0}
			var page := {items = items}
			var rows := Profiles.compose(profile, 1, "metric", sample, 0.0, page)
			_check(Profiles.Layout.valid(Profiles.Layout.with_page({}, profile, 1, page)) and rows.size() == 1
				and _text(rows, id) == expected[id], "%s/%s works alone" % [profile, id])
			var missing := _text(Profiles.compose(profile, 1, "metric", {}, 0.0, page), id)
			_check(missing.contains("--"), "%s/%s marks absent sources" % [profile, id])
			for glyph: String in str(expected[id]):
				_check(glyph == " " or GridFont.MASKS.has(glyph), "optional readout glyph " + glyph)
	_check(Profiles._field_text("heading_deg", {heading_deg = 359.9}, 0, "metric") == "HDG 000 DEG"
		and Profiles._field_text("climb_mps", {climb_mps = 0.3048}, 0, "aviation") == "VSI +60 FT/MIN"
		and Profiles._field_text("instant_mah_km", sample, 0, "aviation") == "EFF 1852 MAH/NM"
		and Profiles._field_text("instant_mah_km", sample, 0, "imperial") == "EFF 1609 MAH/MI",
		"wraparound, sign and all three distance references retain their units")
	reverse[3] = 0.0
	var hover := VehicleOsd.body_readings(reverse, PackedFloat64Array(), ["course_deg"])
	_check(not hover.has("heading_deg") and not hover.has("course_deg") and not hover.has("climb_mps"),
		"no horizontal motion, no course or unrequested navigation fields")
	for speed: Variant in [0.0, 0.999, NAN, "1"]:
		var stopped := {}
		VehicleOsd.add_pack_readings(stopped, 7.2, 108.0, 0.0, speed, ["instant_mah_km"])
		_check(stopped.is_empty(), "efficiency requires measured motion of at least 1 m/s")
	var zero := {}
	VehicleOsd.add_pack_readings(zero, 0.0, 0.0, 0.0, 1.0, ["instant_mah_km"])
	_check(zero == {"instant_mah_km": 0.0}, "zero current on a moving vehicle gives zero charge per distance")
	for amps: Variant in [null, NAN, INF, "0", false]:
		var absent := {}
		VehicleOsd.add_pack_readings(absent, amps, null, null, 2.0, ["instant_mah_km"])
		_check(absent.is_empty(), "a missing current source cannot supply efficiency")


func _footprints() -> void:
	_check(Profiles.fits(Vector2i(29, 15), 1) and not Profiles.fits(Vector2i(29, 15), 2)
		and not Profiles.fits(Vector2i(-1, 0), 2) and not Profiles.fits(Vector2i(0, 16), 1),
		"last row and column clip without horizontal wrap")
	var video := Rect2(121.0, 45.0, 1440.0, 700.0)
	var grid := Profiles.grid_rect(video)
	_check(video.encloses(grid) and grid.get_center().is_equal_approx(video.get_center())
		and is_equal_approx(grid.size.aspect(), (30.0 * 12.0) / (16.0 * 18.0)),
		"letterboxing, safe area and 12 by 18 pixel glyph aspect are honored")
	_check(not Profiles.grid_rect(Rect2(0, 0, 100, 0)).has_area(), "empty image skips layout")
	var fields := {tas_mps = 2777.0, eas_mps = 2777.0, groundspeed_mps = 2777.0, agl_m = -300.0,
		local_alt_m = 3000.0, pack_voltage_v = 9999.0, throttle_ratio = 1.0}
	for profile: String in ["openrc", "inav", "ardupilot"]:
		var pages: Array = []
		for screen in range(1, 5):
			var ids: Array[String] = []
			for units: String in Profiles.UNIT_SYSTEMS:
				for sample: Dictionary in [{}, fields]:
					var rows := Profiles.compose(profile, screen, units, sample, 599999.0)
					var occupied := {}
					ids.clear()
					for row: Dictionary in rows:
						ids.append(row.id)
						var origin: Vector2i = row.cell
						var line: String = row.text
						for i in line.length():
							var cell := origin + Vector2i(i, 0)
							_check(Rect2i(0, 0, 30, 16).has_point(cell) and not occupied.has(cell),
								"%s screen %d, %s cell %s" % [profile, screen, row.id, cell])
							occupied[cell] = true
							_check(line[i] == " " or GridFont.MASKS.has(line[i]), "every emitted character has artwork")
					_check(rows.size() == Profiles.SCREENS[profile][screen - 1].size(), "no configured field was dropped")
			_check(ids not in pages, "%s screen %d has its own instrument set" % [profile, screen])
			pages.append(ids.duplicate())
	var input := {pack_voltage_v = 12.0}
	var inav := Profiles.compose("inav", 1, "metric", input, 0.0)
	var ardupilot := Profiles.compose("ardupilot", 1, "metric", input, 0.0)
	_check(_cell(inav, "pack_voltage_v") == Vector2i(13, 0) and _cell(ardupilot, "pack_voltage_v").y == 1
		and _cell(ardupilot, "groundspeed_mps").y == 14, "the two firmware-style defaults have distinct published panel positions")


func _cell(rows: Array[Dictionary], id: String) -> Vector2i:
	for row: Dictionary in rows:
		if row.id == id:
			return row.cell
	return Vector2i(-1, -1)


func _demand() -> void:
	var hud := Control.new()
	root.add_child(hud)
	hud.size = Vector2(966, 540)
	var osd := FlightOsd.new()
	hud.add_child(osd)
	await process_frame
	osd.set_source(_read)
	osd.present(true, 0, 0.0)
	_check(_reads == 0 and not osd.visible, "off at startup takes no readings")
	_check(osd.configure("openrc") and not osd.configure("unknown") and not osd.configure("openrc", 5),
		"invalid selection preserves an accepted draft")
	osd.present(false, 0, 0.0)
	_check(_reads == 0 and not osd.visible, "exterior view takes no readings")
	osd.present(true, 0, 0.0)
	_check(_reads == 1 and osd.visible and _text(osd._rows, "tas_mps") == "TAS 36 KM/H",
		"first onboard frame has current data")
	_speed = 20.0
	osd.present(true, 23, 23.0 / 240.0)
	_check(_reads == 1 and _text(osd._rows, "tas_mps") == "TAS 36 KM/H", "numerical updates are bounded")
	osd.present(true, 24, 0.1)
	osd.present(true, 24, 0.1)
	_check(_reads == 2 and _text(osd._rows, "tas_mps") == "TAS 72 KM/H", "paused time repeats no sample")
	osd.present(true, 0, 0.0)
	_check(_reads == 3, "rewind requests a fresh value")
	osd.configure("inav", 3)
	osd.present(true, 0, 0.0)
	_check(_reads == 4 and _text(osd._rows, "pack_voltage_v") == "PACK -- V"
		and _text(osd._rows, "tas_mps").is_empty(), "a new page clears old fields during pause")
	hud.hide()
	osd.present(true, 50, 0.20)
	_check(_reads == 4, "a hidden HUD stops telemetry demand")
	hud.show()
	osd.present(true, 50, 0.20)
	_check(_reads == 5, "reopening a parent requests fresh data")
	osd.set_video_rect(Rect2())
	osd.present(true, 120, 0.5)
	_check(_reads == 5 and osd._rows.is_empty(), "zero-size viewport clears the result")
	osd.use_full_rect()
	osd.present(true, 120, 0.5)
	_check(_reads == 6, "restored rectangle repaints during pause")
	osd.configure("off")
	osd.present(true, 240, 1.0)
	_check(_reads == 6 and osd._rows.is_empty() and not osd.visible, "off releases the displayed frame")
	hud.free()
