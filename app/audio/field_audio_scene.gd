## Shares the field's accepted scenery, listener and solar context between flight rigs.
extends "res://audio/field_site_audio.gd"

const LakeWorld = preload("res://render/lake/lake_world.gd")
const SceneWorld = preload("res://render/world/world.gd")
const Property = preload("res://scenery/club_property.gd")
var _flags: Array[WeakRef] = []
var _sock: WeakRef
var _soundscape: WeakRef

func bind_field(field_node: Node3D, soundscape: Node, audio_seed: int) -> void:
	_soundscape = weakref(soundscape)
	var scenery := field_node.get_node_or_null("Scenery")
	if scenery != null:
		var bed := scenery.get_node_or_null("Ambience") as AudioStreamPlayer
		if bed != null:
			bed.process_mode = Node.PROCESS_MODE_DISABLED
			bed.stop()
	var definition: Dictionary = scenery.get_meta("source_definition", {}) if scenery else {}
	configure(Recordings.rows(), definition.get("groups", []) + Property.sound_groups(definition.get("property", {})), field_node.get_meta("lake_context", {}),
		soundscape.environment_bus(), audio_seed)
	soundscape.buses_releasing.connect(reset)
	# Fields supplied by another builder can already be playing a standalone lake loop.
	var lake_player := LakeWorld.ambience_player(field_node)
	if lake_player != null:
		lake_player.autoplay = false
		lake_player.stop()
		lake_player.bus = soundscape.environment_bus()
		soundscape.buses_releasing.connect(lake_player.stop)
	for cue: Node3D in field_node.get_meta("wind_cues", []):
		if cue.get_meta("wind_cue_kind", "") == "flag":
			_flags.append(weakref(cue))
		elif _sock == null:
			_sock = weakref(cue)

func _enter_tree() -> void:
	if _soundscape != null:
		var mixer := _soundscape.get_ref() as Node
		if is_instance_valid(mixer):
			rebind(mixer.environment_bus())

func observe(sound: Dictionary, camera: Camera3D, lighting: Dictionary, location: Variant) -> void:
	var sky := SceneWorld.Atmosphere.state
	var azimuth := float(sky.get("sun_azimuth_deg", lighting.get("sun_azimuth_deg", 90.0)))
	sound.morning = sin(deg_to_rad(azimuth)) > 0.0
	if location is Dictionary and location.get("mode", "legacy") != "legacy":
		sound.latitude_deg = location.latitude_deg
		sound.longitude_deg = location.longitude_deg
	if is_instance_valid(camera):
		sound.listener_right = camera.global_transform.basis.x
	var sock := _sock.get_ref() as Node3D if _sock else null
	if sock != null:
		sound.field_wind_speed = sock.get_meta("field_audio_wind_mps", 0.0)
		if not sound.has("fabric_source"):
			var dims: Dictionary = sock.get_meta("windsock_dimensions", {})
			sound.fabric_source = sock.global_transform * (Vector3.UP * float(dims.get("height_m", 0.0)))
	var nearest := INF
	for reference: WeakRef in _flags:
		var flag := reference.get_ref() as Node3D
		if flag == null or not flag.is_visible_in_tree() or not flag.needs_wind(): continue
		var anchor: Vector3 = flag.global_transform * Vector3(flag.get_meta("wind_sample_offset", Vector3.ZERO))
		var distance := anchor.distance_squared_to(sound.listener)
		if distance < nearest:
			nearest = distance
			sound.flag_source = anchor
			sound.flag_wind_speed = flag.get_meta("field_audio_wind_mps", 0.0)

func present(sound: Dictionary, environment: Environment, gain: float) -> void:
	var bank := SceneWorld.storm_bank_node(environment)
	var rain: float = bank.rain_at(sound.listener) if bank else 0.0
	update_at(sound.time, sound.listener, smoothstep(-6.0, 8.0, sound.sun_elevation), rain, gain, sound.paused)
