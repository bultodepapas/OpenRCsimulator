## Offline scheduling reference for the two-view volume probe.
## One world lattice shares samples between overlapping views and levels.
extends RefCounted

const SIDE := 16
const CELLS := SIDE * SIDE * SIDE
const LIMIT := 512
const CAPACITY := 4 * CELLS
const MAX_AGE_TICKS := 120
const ANCHOR := Vector3(0.25, 0.25, 0.25)

var _resident := {}
var _free := PackedInt32Array()
var _epoch := -1
var _tick := -1


func advance(pilot: Vector3, aircraft: Vector3, tick: int, epoch: int, budget: int,
		changed := AABB(), ground := Vector3.INF) -> Dictionary:
	assert(epoch > 0 and epoch <= 16777216 and tick >= 0 and budget >= 0 and budget <= LIMIT)
	if epoch != _epoch or tick < _tick:
		_resident.clear()
		_free.resize(CAPACITY)
		for i in CAPACITY:
			_free[i] = CAPACITY - 1 - i
		_epoch = epoch
	_tick = tick
	var cells: Array[Vector3i] = []
	var priorities := {}
	var grids := []
	# Reserve no extra slots. The coarse aircraft window can also favour
	# the visible side of the terrain below the focal point.
	var ground_cell := ground - ANCHOR
	var near_ground := ground.is_finite()
	for focus in [pilot, aircraft]:
		for step: int in [1, 2]:
			var origin := (Vector3i(((focus - ANCHOR) / step).floor()) - Vector3i(7, 7, 7)) * step
			grids.append({"first": ANCHOR + Vector3(origin), "step": step, "focus": focus})
			for z in SIDE:
				for y in SIDE:
					for x in SIDE:
						var cell := origin + Vector3i(x, y, z) * step
						cells.append(cell)
						var distance := Vector3(cell).distance_squared_to(focus - ANCHOR)
						if near_ground and focus == aircraft and step == 2 and cell.y >= ground_cell.y:
							distance = minf(distance, Vector3(cell).distance_squared_to(ground_cell))
						priorities[cell] = minf(distance, priorities.get(cell, INF))
	# A moved caster can sweep over a probe even if the two sampled poses
	# miss it. Evict before slot reuse, including on zero-budget frames.
	var invalidated := 0
	var dirty := changed.has_volume()
	for key: Vector3i in _resident.keys():
		var affected := dirty and changed.has_point(ANCHOR + Vector3(key))
		invalidated += int(affected)
		if affected or not priorities.has(key) or tick - _resident[key].tick >= MAX_AGE_TICKS:
			_free.append(_resident[key].slot)
			_resident.erase(key)
	var pending: Array[Vector3i] = []
	for key in priorities:
		if not _resident.has(key):
			pending.append(key)
	# Stable ties follow scan order. Age is a hard deadline in accepted ticks.
	pending.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return priorities[a] < priorities[b])
	var table := PackedInt32Array()
	table.resize(4 * LIMIT + CAPACITY)
	var count := mini(budget, pending.size())
	for i in count:
		var cell := pending[i]
		var slot := _free[_free.size() - 1]
		_free.resize(_free.size() - 1)
		_resident[cell] = {"slot": slot, "tick": tick}
		table[4 * i] = cell.x
		table[4 * i + 1] = cell.y
		table[4 * i + 2] = cell.z
		table[4 * i + 3] = slot
	var oldest := 0
	for i in cells.size():
		var key := cells[i]
		var slot := -1
		if _resident.has(key):
			slot = _resident[key].slot
			oldest = maxi(oldest, tick - _resident[key].tick)
		table[4 * LIMIT + i] = slot
	return {"grids": grids, "table": table.to_byte_array(), "updates": count, "epoch": epoch,
			"invalidated": invalidated, "unique": priorities.size(), "resident": _resident.size(), "age_ticks": oldest}
