## TPD-19b. The hatch servo and a short rustle when a canopy opens or lands near the pilot. Recorded sounds only, placed in
## the world; a paused, restored or replayed flight sends no events, so it stays silent.
extends RefCounted

const HATCH := preload("res://assets/audio/mechanical/servo_standard_start.wav")
const RUSTLE := preload("res://assets/audio/field-recordings/fabric/nylon-flag-2-bsb-1788.ogg")
const RANGE_M := 90.0

var _soundscape: Node
var _hatch: AudioStreamPlayer3D
var _cloth: Array[AudioStreamPlayer3D] = []
var _all: Array[AudioStreamPlayer3D] = []
var _held := false


func _init(owner: Node3D, soundscape: Node, toys: int) -> void:
	_soundscape = soundscape
	_hatch = _player(owner, "ToyHatchSound", HATCH, -10.0)
	for slot in toys:
		var player := _player(owner, "ToyClothSound%d" % (slot + 1), RUSTLE, -5.0)
		player.pitch_scale = 0.92 + 0.06 * (slot % 4) # four voices that repeat, so none sounds shrill
		_cloth.append(player)
	_all.append(_hatch)
	_all.append_array(_cloth)


func _player(owner: Node3D, title: String, stream: AudioStream, level_db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = title
	player.stream = stream
	player.volume_db = level_db
	player.unit_size = 6.0
	player.max_distance = RANGE_M
	owner.add_child(player)
	return player


func hatch(at: Vector3) -> void:
	_play(_hatch, at)


func rustle(slot: int, at: Vector3) -> void:
	_play(_cloth[slot], at)


func _play(player: AudioStreamPlayer3D, at: Vector3) -> void:
	if not is_instance_valid(_soundscape) or not player.is_inside_tree():
		return
	player.bus = _soundscape.output_bus() # rebuilt when the flight returns from the Workshop
	player.global_position = at
	player.play()


## A menu freezes a sound that is already playing.
func pause(on: bool) -> void:
	if on == _held:
		return
	_held = on
	# Every player, because a paused one says that it is not playing.
	for player in _all:
		player.stream_paused = on


func silence() -> void:
	for player in _all:
		player.stop()


func dispose() -> void:
	for player in _all:
		if is_instance_valid(player):
			player.queue_free()
