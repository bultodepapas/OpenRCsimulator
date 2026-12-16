## One spatial generator per car. Only detached observations reach the voice.
extends AudioStreamPlayer3D

const Voice := preload("res://audio/car_voice.gd")
const EngineAudio := preload("res://render/engine_audio.gd")
const TARGET_SECONDS := EngineAudio.TARGET_SECONDS
const BUFFER_SECONDS := EngineAudio.BUFFER_SECONDS

var voice: Voice
var capacity_frames: int = 0
var queued_frames: int = 0
var pushed_frames: int = 0
var _generator: AudioStreamGenerator
var _paused_or_disabled: bool = false
var _playback_id: int = 0
var _mix_period := 0.0
var _last_refill_usec := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Feed one accepted telemetry snapshot. Callers may also invoke refill() explicitly.
func observe(telemetry: Dictionary, controls: Dictionary, paused: bool, enabled: bool) -> void:
	if voice == null:
		return
	voice.observe(telemetry, controls, paused, enabled)
	if paused or not enabled:
		if not _paused_or_disabled:
			stop()
			_playback_id = 0
			capacity_frames = 0
			queued_frames = 0
		_paused_or_disabled = true
		return
	# A stall or an empty tank only closes the motor gate. Keep the road
	# and impact tails in the generator until an actual pause or reset.
	if _paused_or_disabled:
		_paused_or_disabled = false
		_restart_playback()
		voice.reset_output_fade()


## Bounded target-fill operation. Returns the frames that may safely be pushed now.
static func bounded_refill_frames(capacity: int, available: int, target: int, max_block: int = Voice.MAX_BLOCK_FRAMES) -> int:
	if capacity <= 0 or available <= 0 or target <= 0 or max_block <= 0:
		return 0
	var free_frames: int = mini(capacity, available)
	var queued: int = maxi(0, capacity - free_frames)
	return clampi(target - queued, 0, mini(free_frames, max_block))


## A long driver period can consume 2,048 source frames in one mix. Spread
## synthesis over fast draws only while a full normal buffer of time remains.
## Prime empty queues immediately and catch up in one pass after a slow draw.
static func refill_limit(queued: int, gap: float, until_mix: float) -> int:
	if queued < 128 or gap > 0.018 or until_mix <= TARGET_SECONDS:
		return Voice.MAX_BLOCK_FRAMES
	return maxi(512, ceili(2.0 * gap * Voice.RATE))


func refill() -> int:
	if voice == null or _paused_or_disabled or not playing:
		return 0
	var playback := get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return 0
	if playback.get_instance_id() != _playback_id:
		_playback_id = playback.get_instance_id()
		capacity_frames = playback.get_frames_available()
		_mix_period = maxf(0.0, AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix())
		_last_refill_usec = 0
		queued_frames = 0
	var available: int = playback.get_frames_available()
	queued_frames = maxi(0, capacity_frames - available)
	var now := Time.get_ticks_usec()
	var gap := (now - _last_refill_usec) * 0.000001 if _last_refill_usec > 0 else TARGET_SECONDS
	_last_refill_usec = now
	var target_frames := EngineAudio.refill_target(capacity_frames, _mix_period, gap, Voice.RATE)
	var limit := Voice.MAX_BLOCK_FRAMES
	if _mix_period > TARGET_SECONDS and queued_frames < target_frames:
		limit = refill_limit(queued_frames, gap, AudioServer.get_time_to_next_mix())
	var frame_count: int = bounded_refill_frames(capacity_frames, available, target_frames, limit)
	if frame_count <= 0:
		return 0
	var pcm: PackedVector2Array = voice.render(frame_count)
	if playback.push_buffer(pcm):
		pushed_frames += frame_count
		queued_frames += frame_count
		return frame_count
	return 0


func _ready() -> void:
	if voice == null:
		return
	if _generator == null:
		_generator = AudioStreamGenerator.new()
		_generator.mix_rate = Voice.RATE
		_generator.buffer_length = BUFFER_SECONDS
		stream = _generator
	if not playing:
		_begin_playback()


func _exit_tree() -> void:
	stop()


func _begin_playback() -> void:
	play()
	_pin_generator_to_playback()


func _restart_playback() -> void:
	stop()
	play()
	_playback_id = 0
	capacity_frames = 0
	queued_frames = 0
	_pin_generator_to_playback()


func _pin_generator_to_playback() -> void:
	var playback := get_stream_playback() as AudioStreamGeneratorPlayback
	if playback != null:
		# Godot generator playback can outlive this node during a fade. Keep its source alive,
		# matching the lifetime protection used by the existing shared generator adapters.
		playback.set_meta("openrc_generator_source", stream)
