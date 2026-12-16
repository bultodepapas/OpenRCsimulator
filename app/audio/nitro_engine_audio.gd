## Retain the Nitro factory and spatial calibration on the common car player.
extends "res://audio/car_audio.gd"
class_name NitroEngineAudio

const NitroVoice := preload("res://audio/nitro_voice.gd")


func _init() -> void:
	super()
	name = "NitroEngineAudio"
	volume_db = -8.0
	max_distance = 70.0
	unit_size = 6.0
	voice = NitroVoice.new()


static func create(parent: Node) -> NitroEngineAudio:
	if not is_instance_valid(parent):
		return null
	var player := NitroEngineAudio.new()
	parent.add_child(player)
	return player
