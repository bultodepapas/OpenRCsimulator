## Script-only entry for rendered test hosts that accept no user arguments.
extends "res://tests/check_club_pit_tiers.gd"

func _initialize() -> void:
	_args.benchmark = "on"
	super()
