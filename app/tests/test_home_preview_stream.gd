extends SceneTree

const Stream := preload("res://ui/home_preview_stream.gd")
const Paints := preload("res://app_state/home_paints.gd")
var failed := 0

class Broker extends Node:
	var calls: Array = []
	var delivery := Callable()
	var idle_calls: Array = []
	var trims := 0
	func trim_warm(_suspended := false) -> void:
		trims += 1
	func warm_vehicle(vehicle: String, paint: String, callback: Callable, known: bool, idle: bool, _part: StringName) -> bool:
		calls.append([vehicle, paint, known])
		if idle: idle_calls.append(vehicle)
		delivery = callback
		return true
	func cancel_warm(_release: bool) -> void:
		delivery = Callable()

func expect(pass_check: bool, message: String) -> void:
	if not pass_check:
		failed += 1
		printerr(message)

func _initialize() -> void:
	var stream := Stream.new()
	var broker := Broker.new()
	var targets := func(cursor: Dictionary) -> Dictionary:
		var index := int(cursor.get("index", 0))
		cursor.index = index + 1
		if index == 0: return {vehicle = "A", paint = "", known = false}
		if index == 1: return {vehicle = "B", paint = "red", known = true}
		return {}
	stream.tick(broker, "forward", targets, 0)
	stream.tick(broker, "forward", targets, Stream.DWELL_MSEC - 1)
	expect(broker.calls.is_empty(), "Focus must settle before any I/O")
	stream.tick(broker, "forward", targets, Stream.DWELL_MSEC)
	var stale := broker.delivery
	expect(broker.calls == [["A", "", false]], "First offer must preserve unknown paint")
	stream.tick(broker, "reverse", targets, 500)
	stream.tick(broker, "reverse", targets, 700)
	stale.call(true)
	stream.tick(broker, "reverse", targets, 800)
	expect(broker.calls.size() == 2, "Stale work cannot advance a new direction")
	broker.delivery.call(true)
	stream.tick(broker, "reverse", targets, 900)
	expect(broker.calls.back() == ["B", "red", true], "Advance one neighbor at a time")
	broker.delivery.call(true)
	stream.tick(broker, "reverse", targets, 1000)
	expect(broker.calls.size() == 3, "An exhausted plan must stop scheduling")
	expect(stream.ready.size() == 1 and stream.ready[0].vehicle == "B", "Only resolved targets become candidates for construction")
	stream.stop(broker, true)
	expect(stream.ready.is_empty(), "Stopping drops all construction candidates")
	stream.tick(broker, "startup", targets, 1500, 0)
	broker.delivery.call(true)
	stream.tick(broker, "startup", targets, 1510, 0)
	stream.enter_home("forward", 1520)
	broker.delivery.call(true)
	stream.tick(broker, "forward", targets, 1521)
	expect(stream.ready.size() == 1 and stream.ready[0].vehicle == "B", "An in-flight startup prediction survives handoff")
	stream.tick(broker, "reverse", targets, 1522)
	expect(stream.ready.is_empty(), "A direction change drops the inherited job")
	_check_idle()
	_check_variants()
	var paints := Paints.new("", false)
	var choices := [{id = "factory"}, {id = "red"}]
	var state: int = paints._rng.state
	expect(paints.peek_stock("plane", choices, null, false) == null, "Random paint stays unknown")
	expect(paints.peek_stock("plane", choices, "", false) == "", "Named factory card resolves to an empty ID")
	expect(paints.peek_stock("plane", [], null, true) == null, "Unscanned user inventory stays unknown")
	expect(paints._current.is_empty() and state == paints._rng.state, "Prediction cannot change history or RNG")
	var copy: RandomNumberGenerator = paints.lookahead_rng()
	var first: Variant = paints.peek_stock("first", choices, null, false, copy)
	var second: Variant = paints.peek_stock("second", choices, null, false, copy)
	expect(paints._rng.state == state and paints._current.is_empty(), "Previewing two complete stock inventories has no side effects")
	expect(first == paints.choose("first", choices, null) and second == paints.choose("second", choices, null), "Rolling stock prediction agrees with real selection order")
	paints.remember("plane", "red")
	expect(paints.peek_stock("plane", choices, "", false) == "red", "Session paint precedes the saved favorite")
	var cfg := "user://stream-peek-%d" % OS.get_process_id()
	var disk := Paints.new(cfg, true)
	disk.remember("plane", "red")
	var history := cfg + ".last-paint-plane"
	var next_session := Paints.new(cfg, true)
	expect(next_session.peek_stock("plane", choices, null, false, next_session.lookahead_rng()) == "", "Speculation respects last visit on disk")
	expect(FileAccess.get_file_as_string(history) == "red" and next_session._current.is_empty(), "A wrong prediction leaves disk and session choices untouched")
	expect(next_session.choose("plane", choices, null) == "", "The actual visit may write the new choice")
	DirAccess.remove_absolute(history)
	broker.free()
	print("Home preview stream: %d failed" % failed)
	quit(1 if failed else 0)


func _check_idle() -> void:
	var stream := Stream.new()
	var broker := Broker.new()
	var visited := []
	var targets := func(cursor: Dictionary) -> Dictionary:
		var names := ["A", "B", "C", "D", "E"]
		var index := int(cursor.get("index", 0))
		if index >= names.size(): return {}
		cursor.index = index + 1
		visited.append(names[index])
		return {vehicle = names[index], paint = "", known = true}
	for time in [0, 60]:
		stream.tick(broker, "startup", targets, time, 0)
		broker.delivery.call(true)
	stream.tick(broker, "startup", targets, 3000, 0)
	expect(stream.settled() and broker.calls.size() == 2 and visited == ["A", "B"], "The cover keeps its two neighbours")
	var early := Stream.new()
	var spare := Broker.new()
	for time in [0, 60]:
		early.tick(spare, "startup", targets, time, 0, true)
		spare.delivery.call(true)
	early.tick(spare, "startup", targets, Stream.IDLE_MSEC - 1, 0, true)
	expect(spare.calls.size() == 2, "No extra startup offer before the idle window")
	early.tick(spare, "startup", targets, Stream.IDLE_MSEC, 0, true)
	expect(spare.idle_calls == ["C"], "The third offer uses idle admission")
	spare.delivery.call(true)
	early.tick(spare, "startup", targets, 3000, 0, true)
	expect(early.settled() and spare.calls.size() == 3, "Startup is bounded even during long loads")
	early.enter_home("forward", 3100)
	early.tick(spare, "forward", targets, 3100 + Stream.IDLE_MSEC)
	expect(spare.idle_calls == ["C", "D"], "Home continues the same roster cursor")
	spare.free()
	visited.resize(2)
	stream.tick(broker, "roster", targets, 4000)
	stream.tick(broker, "roster", targets, 4200)
	broker.delivery.call(false)
	stream.tick(broker, "roster", targets, 4300)
	broker.delivery.call(true)
	var idle := 4000 + Stream.IDLE_MSEC
	stream.tick(broker, "roster", targets, idle - 1)
	expect(broker.calls.size() == 4 and visited.size() == 4 and not stream.settled(), "Do not scan ahead during brief focus")
	stream.tick(broker, "roster", targets, idle)
	broker.delivery.call(true)
	stream.tick(broker, "roster", targets, idle + Stream.IDLE_STEP_MSEC - 1)
	expect(broker.idle_calls == ["A"], "Retry only incomplete neighbours and pace the idle pass")
	for step in range(1, 4):
		stream.tick(broker, "roster", targets, idle + Stream.IDLE_STEP_MSEC * step)
		broker.delivery.call(true)
	stream.tick(broker, "roster", targets, 6000)
	stream.tick(broker, "roster", targets, 20000)
	expect(stream.settled() and broker.idle_calls == ["A", "C", "D", "E"] and broker.trims == 1,
		"One ordered pass then only low frequency memory checks")
	stream.tick(broker, "gallery", targets, 21000, 0)
	broker.delivery.call(true)
	stream.tick(broker, "gallery", targets, 21100)
	broker.delivery.call(true)
	stream.tick(broker, "gallery", targets, 22000)
	var late := broker.delivery
	stream.tick(broker, "reverse", targets, 22100)
	late.call(true)
	expect(stream.ready.is_empty() and broker.idle_calls.back() == "C", "A late gallery completion cannot disturb a reversal")
	stream.suspend(broker, 22200)
	stream.suspend(broker, 22220)
	expect(broker.trims == 2, "Suspension trims promptly and avoids per-frame pressure checks")
	broker.free()


func _check_variants() -> void:
	var stock := [{id = "stock"}, {id = "red"}, {id = "blue"}]
	var queue := []
	Stream.queue_variants(queue, "plane", "", stock, false)
	Stream.queue_variants(queue, "airship", "red", stock, true)
	Stream.queue_variants(queue, "current", "red", stock, false, true)
	var visits := []
	while not queue.is_empty():
		var variant := Stream.next_variant(queue)
		if not variant.is_empty():
			visits.append(variant.vehicle + "/" + variant.paint)
	expect(visits == ["current/", "plane/red", "airship/stock", "current/blue", "plane/blue", "airship/blue"],
		"Rotate through stock variants without repeating the predicted paint or conflating activity defaults")
	Stream.queue_variants(queue, "unknown", null, stock, false)
	expect(Stream.next_variant(queue).paint == "" and Stream.next_variant(queue).paint == "red"
		and Stream.next_variant(queue).paint == "blue" and queue.is_empty(), "An unknown selection still allows the final stock sweep")
	var stream := Stream.new()
	var broker := Broker.new()
	var target := func(cursor: Dictionary) -> Dictionary:
		var index := int(cursor.get("index", 0))
		cursor.index = index + 1
		return {vehicle = str(index), paint = "", known = true} if index < 52 else {}
	for i in 55:
		stream.tick(broker, "large", target, 500 * i, 0)
		if not stream.settled(): broker.delivery.call(true)
	expect(stream.settled() and broker.calls.size() == 52, "The producer can finish a gallery larger than 32 choices")
	stream.stop(broker, true)
	broker.free()
