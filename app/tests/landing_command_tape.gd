## Records the 240 Hz landing commands and verifies accepted inputs during playback.
extends "res://tests/crosswind_landing_card.gd"

var commands_240: Array[Dictionary] = []
var accepted_inputs: Array[PackedFloat64Array] = []
var replay_stride := 0
var same_inputs := true


func commands(session: Node, pilot: RefCounted, clearance: float) -> Dictionary:
	if replay_stride > 0:
		return commands_240[floori(float(session.sim.tick) / replay_stride)]
	var command := super.commands(session, pilot, clearance)
	commands_240.append(command.duplicate())
	return command


func accepted_tick(session: Node, pilot: RefCounted) -> void:
	if replay_stride > 0:
		var index := floori(float(session.sim.tick - 1) / replay_stride)
		same_inputs = same_inputs and session.sim.inputs == accepted_inputs[index]
	else:
		accepted_inputs.append(session.sim.inputs.duplicate())
	super.accepted_tick(session, pilot)
