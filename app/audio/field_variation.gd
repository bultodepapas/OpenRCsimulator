## Event-time shuffle bags for field ambience. The caller owns the RNG and supplies
## unique recording IDs in stable order. Independent keys can share the same bank.
extends RefCounted

class Bag:
	var eligible := PackedStringArray()
	var remaining := PackedStringArray()
	var count := 0
	var previous := ""

var _bags: Dictionary[String, Bag] = {}


func clear() -> void:
	_bags.clear()


func pick(key: String, candidates: PackedStringArray, rng: RandomNumberGenerator) -> String:
	if candidates.is_empty():
		return ""
	if not _bags.has(key):
		_bags[key] = Bag.new()
	var bag: Bag = _bags[key]
	var excluded := -1
	if bag.count == 0 or candidates != bag.eligible:
		bag.eligible = candidates.duplicate()
		bag.remaining = candidates.duplicate()
		bag.count = candidates.size()
		if bag.count > 1:
			excluded = candidates.find(bag.previous)
	var last := bag.count - 1
	var index: int
	if excluded >= 0:
		index = rng.randi_range(0, last - 1)
		if index >= excluded:
			index += 1
	else:
		index = rng.randi_range(0, last) if last > 0 else 0
	bag.previous = bag.remaining[index]
	bag.remaining[index] = bag.remaining[last]
	bag.count = last
	return bag.previous
