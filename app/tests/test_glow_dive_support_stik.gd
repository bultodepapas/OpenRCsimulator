# NITRO-2T-R1: the full-throttle dive of test_glow_dive_support.gd for the other two glow Stiks. The MAX-55AX Stik
# faulted at its 17,000 rpm support (FT-06) and now has the 61FX tail; with the measured curve and cambered section of the
# 2026-12-25 trial it peaks near 14,500 rpm. The FS-64V Stik peaks near 13,700 of its
# 15,000 rpm support, so its dive guards that margin without new knots.
# Run: godot --headless --path . --script res://tests/test_glow_dive_support_stik.gd
extends "res://tests/test_glow_dive_support.gd"


func _aircraft() -> Dictionary:
	return {"stik-glow-55ax-2t": 14000.0, "stik-glow-fs64v-4t": 11000.0}
