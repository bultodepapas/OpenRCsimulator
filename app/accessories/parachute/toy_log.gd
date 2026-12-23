## TPD-15. Toy events in a flight log. They travel as ordinary log events with encoded bytes in their text, because
## decimal text does not return the same number in this engine. `Recorder` writes them; `Replay` repeats them and compares
## the toys' own digest, so a toy mismatch is reported apart from an airplane mismatch.
extends RefCounted

const Drop := preload("res://accessories/parachute/toy_drop.gd")
const PREFIX := "toy_"
const ACTS := ["press", "release", "stop", "broken"] # what replay must repeat; the rest is only compared
const DIGESTED := ["press", "release", "stop", "landed", "lost", "slipped", "digest"]
const MAX_TEXT := 65536


class Recorder extends RefCounted:
	var _log: RefCounted
	var _drop: RefCounted
	var _session: Node
	var _open := false

	func _init(flight_log: RefCounted, drop: RefCounted, session: Node) -> void:
		_log = flight_log
		_drop = drop
		_session = session
		drop.happened.connect(_write)
		session.sim.before_step.connect(_begin) # after the toys' own handler, so the first record holds this tick's press

	func _begin(_tick: int) -> void:
		if _log.recording == _open:
			return
		_open = _log.recording
		if _open and _drop.fault.is_empty():
			_put("config", _drop.recording().merged({tick = _drop.current_tick()}))

	func _write(kind: String, detail: Dictionary) -> void:
		if not _open or not _log.recording or kind in ["denied", "opened"]:
			return
		_put(kind, detail.merged({digest = _drop.digest()}) if kind in DIGESTED else detail)

	func _put(kind: String, detail: Dictionary) -> void:
		_log._event(PREFIX + kind, Marshalls.variant_to_base64(detail))


class Replay extends RefCounted:
	## Why the toys could not be repeated, "" if they were. The airplane's own comparison is separate.
	var error := ""
	var compared := 0
	var _drop: RefCounted
	var _at := {}

	## Picks the toy events out of a checked log. Without any there is nothing to do and nothing is loaded.
	func _init(events: Array, omitted: int) -> void:
		for event: Dictionary in events:
			if not event.kind.begins_with(PREFIX):
				continue
			var detail: Variant = Marshalls.base64_to_variant(event.detail) if _encoded(event.detail) else null
			if not detail is Dictionary or not detail.get("tick") is int:
				error = "a toy event is damaged"
				return
			_at.get_or_add(detail.tick, []).append([event.kind.trim_prefix(PREFIX), detail])
		if not _at.is_empty() and omitted > 0:
			error = "the log holds too many events to repeat the toys"

	## Checked first: the engine prints an error of its own for text that is not base64.
	func _encoded(text: String) -> bool:
		return text.length() <= MAX_TEXT and text.length() % 4 == 0 and RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$").search(text) != null

	func present() -> bool:
		return not _at.is_empty() or not error.is_empty()

	## Realism: the toys pull on the airplane, so an exact replay needs them.
	func needed() -> bool:
		for tick: int in _at:
			for entry: Array in _at[tick]:
				if entry[0] == "config":
					return entry[1].get("load") is Dictionary and entry[1].load.get("realism", false)
		return false

	## Call with the replayed flight standing at `tick`, before its next step.
	func at(flight: Node, tick: int) -> void:
		if not error.is_empty() or not _at.has(tick):
			return
		for entry: Array in _at[tick]:
			var kind: String = entry[0]
			var detail: Dictionary = entry[1]
			if kind == "config":
				_drop = Drop.new()
				error = _drop.install_recorded(flight, detail)
			elif _drop == null:
				error = "the log has no starting state for the toys"
			elif kind in ACTS and not _drop.repeat(kind, detail):
				error = "the toys refused the recorded %s" % kind
			elif kind == "fault":
				error = "the toys had stopped in the recorded flight: %s" % detail.get("reason", "")
			elif not _drop.fault.is_empty():
				error = _drop.fault
			elif detail.has("digest"):
				compared += 1
				if detail.digest != _drop.digest():
					error = "the toys differ from the recording"
			if not error.is_empty():
				error += " (tick %d)" % tick
				return

	func report() -> Dictionary:
		return {ok = error.is_empty(), error = error, digests_compared = compared,
			backend = _drop.backend if _drop != null else ""}
