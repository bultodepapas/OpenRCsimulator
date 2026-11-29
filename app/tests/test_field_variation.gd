extends SceneTree

const Picker = preload("res://audio/field_variation.gd")


func _initialize() -> void:
	var ids := PackedStringArray(["a", "b", "c", "d"])
	var rng := RandomNumberGenerator.new()
	var picker := Picker.new()
	var sequence := PackedStringArray()
	for run: int in 2:
		rng.seed = 47
		picker.clear()
		var previous := ""
		for cycle: int in 20:
			var seen := PackedStringArray()
			for draw: int in ids.size():
				var id := picker.pick("road", ids, rng)
				if id == previous or not ids.has(id) or seen.has(id):
					push_error("Repeated or ineligible recording")
					quit(1)
					return
				if run == 0:
					sequence.append(id)
				elif sequence[cycle * ids.size() + draw] != id:
					push_error("Seeded field choices changed")
					quit(1)
					return
				seen.append(id)
				previous = id
	var one := PackedStringArray(["only"])
	if picker.pick("road", one, rng) != "only" or picker.pick("road", one, rng) != "only":
		push_error("Changed single-recording bank was not respected")
		quit(1)
		return
	if picker.pick("road", PackedStringArray(), rng) != "":
		push_error("Empty bank returned a recording")
		quit(1)
		return
	print("Field variation checks passed")
	quit(0)
