# BG-14: the Big Gasser's wing past the stall from a whole wing measured to 90 degrees.
# NACA Report 317, table IV (Knight and Wenzinger 1929): rectangular Clark Y, aspect ratio 6, Re 149,000, upright side.
# The attached rows sit on this airplane's own strip line and the peak stays at its 13 deg strip angle; from 22 deg the
# lift and drag are the measured ones, with this airplane's CD0 in place of the test wing's 0.022. The section is
# symmetric, so both sides share the table. Writes research/big-gasser/wing_polar.json, which build_aircraft.py embeds.
#   godot --headless --path app --script "$PWD/research/big-gasser/measured_polar.gd" [-- --check]
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const DATA := "res://data/aircraft/big_gasser_123.json"
const OUT := "res://../research/big-gasser/wing_polar.json"
const TEST_CD0 := 0.022
const CD90 := 1.367
# angle [deg], CD, CL
const MEASURED := [[22.0, 0.362, 0.805], [26.0, 0.441, 0.812], [30.0, 0.552, 0.870], [34.0, 0.630, 0.886], [40.0, 0.749, 0.842],
	[45.0, 0.811, 0.780], [50.0, 0.894, 0.733], [60.0, 1.065, 0.614], [70.0, 1.260, 0.431], [80.0, 1.345, 0.203]]


func _initialize() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	raw.aero.erase("wing_polar")
	var base := AD.validate_and_derive(raw)
	if not base.ok:
		printerr(base.errors)
		quit(1)
		return
	var env: Dictionary = base.model.envelope
	var slope: float = float(env.strip_slope) * AD._row_mean(env.induced_map, env.station_ys.size())
	var cd0: float = base.model.aero.CD0
	var peak := slope * deg_to_rad(13.0)
	# Stall onset between the peak and the first measured row: the D8b-R2d recipe's attached fractions (make_v2.gd).
	var rows := [8.0, slope * deg_to_rad(8.0), cd0, 1.0, 10.0, slope * deg_to_rad(10.0), cd0, 1.0,
		14.0, peak, cd0 + 0.04, 0.85, 17.0, 0.93 * peak, 0.20, 0.3]
	for row: Array in MEASURED:
		rows.append_array([row[0], row[2], cd0 - TEST_CD0 + float(row[1]), 0.0])
	rows.append_array([90.0, 0.0, cd0 + CD90, 0.0])
	var content := JSON.stringify({generator = "research/big-gasser/measured_polar.gd", cd90 = CD90, rows = rows}, "  ", true, true) + "\n"
	var path := ProjectSettings.globalize_path(OUT)
	if "--check" in OS.get_cmdline_user_args():
		var same := FileAccess.get_file_as_string(path) == content
		print("big gasser polar ", "ok" if same else "STALE")
		quit(0 if same else 1)
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()
	print("wrote ", path)
	quit(0)
