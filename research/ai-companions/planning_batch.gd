## Fixed-roster research trial. Workers own private pilots and disjoint outputs.
## Only the caller reads live pilot memory or installs a proposed decision.
extends RefCounted

const Pilot := preload("res://ai/companions/pilot.gd")

class SlotAdapter extends RefCounted:
	var batch: RefCounted
	var slot: int
	var owner_pilot: RefCounted

	func command(_observation: Dictionary, tick: int, traffic: Array) -> Dictionary:
		return batch.take(slot, tick, traffic)


var _owners: Array[RefCounted] = []
var _pilots: Array[RefCounted] = []
var _packets: Array[Dictionary] = []
var _inputs: Array = []
var _tick := -1
var _arm := ""
var batches := 0


func install(agents: Array, seed_value: int, field: Dictionary, arm: String) -> bool:
	if agents.is_empty() or agents.size() > 3 or arm not in ["batch-inline", "one-worker", "two-workers"]:
		return false
	_arm = arm
	for index in agents.size():
		var agent: Node = agents[index]
		var private_pilot := Pilot.new()
		if agent.slot_id != index or not private_pilot.configure(index, agents.size(), seed_value,
				agent._accepted_trim, field):
			return false
		_pilots.append(private_pilot)
		_owners.append(agent.pilot)
		_packets.append({})
	for index in agents.size():
		var adapter := SlotAdapter.new()
		adapter.batch = self
		adapter.slot = index
		adapter.owner_pilot = _owners[index]
		agents[index].pilot = adapter
	return true


func take(slot: int, tick: int, traffic: Array) -> Dictionary:
	if tick != _tick:
		if slot != 0 or traffic.size() != _pilots.size() + 1:
			return {ok = false, reason = "Fixed planning roster changed"}
		for index in _pilots.size():
			var restored: Dictionary = _pilots[index].restore_state(_owners[index].snapshot_state())
			if not restored.ok:
				return restored
		_inputs = traffic.duplicate(true)
		_tick = tick
		var count := _pilots.size()
		var helpers := 0
		if _arm == "one-worker":
			helpers = mini(1, count - 1)
		elif _arm == "two-workers":
			helpers = mini(2, count - 1)
		var group := -1
		if helpers > 0:
			group = WorkerThreadPool.add_group_task(_plan, helpers, helpers)
		for index in range(helpers, count):
			_plan(index)
		if group >= 0:
			WorkerThreadPool.wait_for_group_task_completion(group)
		_inputs = []
		batches += 1
	var installed: Dictionary = _owners[slot].restore_state(_pilots[slot].snapshot_state())
	if not installed.ok:
		return installed
	return _packets[slot]


func _plan(index: int) -> void:
	_packets[index] = _pilots[index].command(_inputs[index + 1], _tick, _inputs)
