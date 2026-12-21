# Keyboard adapter: keys -> raw targets (Mode 2 layout). The only input file that reads the keyboard.
extends RefCounted


static func _axis(minus: Key, plus: Key) -> float:
	return float(Input.is_physical_key_pressed(plus)) - float(Input.is_physical_key_pressed(minus))


static func read_raw() -> Dictionary:
	return {
		roll = _axis(KEY_LEFT, KEY_RIGHT),
		pitch = _axis(KEY_UP, KEY_DOWN), # Down = stick back = nose up
		yaw = _axis(KEY_A, KEY_D),
		throttle = _axis(KEY_S, KEY_W),
	}


## Only player-flown airplanes use the softer response. Scripted pilots replace
## this reader and can send the same axis values without being keyboard input.
static func read_airplane() -> Dictionary:
	var sample := read_raw()
	sample.airplane_keys = true
	return sample


## Only axes can be held across a menu transition. Ignore the input source.
static func held_axes(sample: Dictionary) -> Dictionary:
	var held := {}
	for axis in ["roll", "pitch", "yaw", "throttle"]:
		if sample.get(axis, 0.0) != 0.0:
			held[axis] = true
	return held
