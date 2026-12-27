## One imported model and control map for the Hangar and all soaring lessons.
extends RefCounted

const ID := "glider_trainer"
const DATA_PATH := "res://data/aircraft/glider/glider_trainer.json"
const MODEL_PATH := "res://assets/aircraft/glider-trainer/trainer.glb"
const GEOMETRY := "res://data/aircraft/glider/model-geometry.json"


static func build() -> Dictionary:
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(GEOMETRY))
	if not receipt is Dictionary or not receipt.get("controls") is Dictionary or receipt.get("span_m") != 1.8:
		return {}
	var scene := load(MODEL_PATH) as PackedScene
	if scene == null: return {}
	var root := scene.instantiate() as Node3D
	if root == null: return {}
	var bindings := {}
	for role: String in ["aileron_right", "aileron_left", "elevator", "rudder"]:
		var control: Variant = receipt.controls.get(role)
		if not control is Dictionary or control.get("app_sign") not in [-1.0, 1.0]:
			root.free()
			return {}
		var pivot := root.find_child(str(control.get("node", "")), true, false) as Node3D
		if pivot == null or str(pivot.get_parent().name) != control.get("parent"):
			root.free()
			return {}
		bindings[role] = {pivot = pivot, rest = pivot.basis, sign = control.app_sign}
	return {root = root, bindings = bindings, span = receipt.span_m}
