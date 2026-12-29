## Ground activities have their own identity and visuals, separate from aircraft.
extends RefCounted

const DEFAULT_ID := "mt8-bisonte"
const IDS := [DEFAULT_ID, "monster-car-2", "sendero-318", "neve-360"]
const ENTRIES := {
	"mt8-bisonte": {
		"name": "Bisonte MT8", "nitro": false,
		"model_path": "res://vehicles/ground/mt8_model.gd",
	},
	"monster-car-2": {
		"name": "MONSTER CAR 2", "nitro": true,
		"model_path": "res://vehicles/ground/monster_car_2_model.gd",
	},
	"sendero-318": {
		"name": "Sendero 318", "nitro": false, "crawler": true, "camera_scale": 0.42,
		"garage_yaw": PI - 0.75, "garage_pitch": 0.38,
		"model_path": "res://vehicles/ground/sendero_318_model.gd",
	},
	"neve-360": {
		"name": "Névé 360 Trail", "nitro": false, "tracked": true, "camera_scale": 0.52,
		"garage_yaw": PI - 0.75, "garage_pitch": 0.38,
		"model_path": "res://vehicles/ground/neve_360_model.gd",
	},
}

static func contains(id: String) -> bool:
	return ENTRIES.has(id)

static func entry(id: String) -> Dictionary:
	return ENTRIES.get(id, {}).duplicate(true)
