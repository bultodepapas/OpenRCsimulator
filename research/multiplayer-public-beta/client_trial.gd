## Run only from the isolated build directory made by test_echo.sh --client.
extends "club_pass.gd"

const GOLDEN := "01010100000000000000000100000001000000010000000100000002000003e8000000f0000003e8fffff830fffff4487fff000000000000177002fe03001f00"


func _load_tape() -> bool:
	var descriptor: String = get_script().resource_path.get_base_dir().path_join("codec.gdextension")
	if not FileAccess.file_exists(descriptor) or ClassDB.class_exists("OpenRCFlightCodec"):
		return false
	var started := Time.get_ticks_usec()
	if GDExtensionManager.load_extension(descriptor) != GDExtensionManager.LOAD_STATUS_OK:
		return false
	var codec: RefCounted = ClassDB.instantiate("OpenRCFlightCodec")
	var elapsed := Time.get_ticks_usec() - started
	if not codec or codec.transport_version() != "0.30.2" or not super._load_tape():
		return false
	var header := PackedInt64Array([1, 1, 1, 1, 2, 1000, 240])
	var values := PackedFloat64Array([1, -2, -3, 1, 0, 0, 0, 6000, 1, -1, 1.5, 0])
	var packet: PackedByteArray = codec.encode_pose(header, values, 64)
	if packet.hex_encode() != GOLDEN or not codec.decode_group(packet, 63).is_empty():
		return false
	packet[3] = 1
	header[6] = 4294967296
	if not codec.decode_group(packet, 64).is_empty() or not codec.encode_pose(header, values, 64).is_empty():
		return false
	var viewer := FileAccess.open(descriptor.get_base_dir().path_join("viewer.bin"), FileAccess.READ)
	if not viewer or viewer.get_length() != (ROWS - 1) * 64:
		return false
	var states := FileAccess.open(descriptor.get_base_dir().path_join("states.bin"), FileAccess.READ)
	if not states or states.get_length() != 6 * 76 + 24:
		return false
	var held_packet := states.get_buffer(76)
	var held: Dictionary = codec.replay_control(held_packet, 1000)
	if held.get("status") != "held" or held.epoch != 1 or held.tick != 0 or held.revision != 2 \
			or not codec.replay_control(held_packet, 1000).is_empty():
		return false
	for i in _tape.size():
		var sample := _tape[i]
		header = PackedInt64Array([-1, i + 1, 1, 1, i + 1, i * 50, sample.tick])
		values = sample.position + sample.attitude
		values.append(sample.rpm)
		for role in Replica.ROLES:
			values.append(sample.surfaces[role])
		packet = codec.encode_pose(header, values, 64)
		var group: Dictionary = codec.decode_group(packet, 64)
		if group.get("room") != -1 or group.direction != 1 or group.group != i + 1 or group.rows.size() != 1:
			return false
		var row: Dictionary = group.rows[0]
		if row.subject != 1 or row.epoch != 1 or row.tick != sample.tick or row.capture_ms != i * 50 \
				or row.sequence != i + 1 or row.tier != 0:
			return false
		# Replay the exact control and movement bytes read on the viewer connection.
		if i == 0:
			row = codec.replay_control(states.get_buffer(76), 2000)
			if row.get("revision") != 3:
				return false
		else:
			row = codec.replay_motion(viewer.get_buffer(64), 2000 + i * 50)
			if row.get("group") != i:
				return false
		if row.get("status") != "active" or row.subject != 1 or row.epoch != 2 or row.tick != sample.tick \
				or row.capture_ms != 2000 + i * 50 or row.sequence != i + 1 or row.tier != 0:
			return false
		for axis in 3:
			if absf(row.position[axis] - sample.position[axis]) > 0.000501:
				return false
		for axis in 4:
			if absf(row.attitude[axis] - sample.attitude[axis]) > 0.0001:
				return false
		if absf(row.rpm - sample.rpm) > 0.5:
			return false
		for role in Replica.ROLES:
			if absf(row.surfaces[role] - sample.surfaces[role]) > 0.25:
				return false
		_tape[i] = row
	var terminal: Dictionary = codec.replay_control(states.get_buffer(76), 6000)
	if terminal.get("status") != "held" or terminal.tick != 960 or terminal.epoch != 2:
		return false
	var resumed: Dictionary = codec.replay_control(states.get_buffer(76), 15050)
	if resumed.get("status") != "active" or resumed.tick != 960 or resumed.epoch != 3:
		return false
	var crash: Dictionary = codec.replay_control(states.get_buffer(76), 15050)
	if crash.get("status") != "crashed" or crash.tick != 960 or crash.epoch != 3:
		return false
	var reset: Dictionary = codec.replay_control(states.get_buffer(76), 15100)
	if reset.get("status") != "held" or reset.tick != 0 or reset.epoch != 4:
		return false
	if codec.replay_control(states.get_buffer(24), 15100).get("status") != "removed":
		return false
	print("MP-PUB native client samples=", _tape.size(), " quiche=", codec.transport_version(),
		" load_and_instantiate_usec=", elapsed)
	return true
