## DT-MAC-12. Portable controller and projection counterexamples, no GPU or product changes.
## Inherit the existing fixtures so receipt semantics stay aligned with the adapter tests.
extends "res://tests/test_frame_generation.gd"

const CameraLaw := preload("res://render/pilot_camera.gd")
const POLLS := 240


func _run() -> void:
	for mode: String in ["stable", "producer", "composition", "both", "external", "cap30", "paused", "pending", "ahead"]:
		for before in [true, false]:
			_exercise(mode, before)
	for size in [Vector2i(2560, 1600), Vector2i(1280, 720), Vector2i(1024, 1024)]:
		_zoom(size)
	print("frame readiness: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _exercise(mode: String, reply_before_change: bool) -> void:
	var backend := FakeBackend.new()
	var controller := Controller.new()
	test_usec = 1_000_000
	dispatches.clear()
	controller.configure(root, backend, _clock, _facts, _dispatch)
	var simulation := Simulation.new()
	if mode == "paused":
		controller.bind_simulation(simulation)
	var link := 1
	var starts := 0
	var retirements := 0
	var run := 0
	var longest := 0
	var enabled_polls := 0
	var external_retired := false
	var recovered_at := -1
	var pause_disabled := false
	var pending_reason := ""
	var fps := 30 if mode == "cap30" else 60
	var step := int(fps / 10.0)
	var previous_producer := false
	var previous_composition := false
	# Each poll occurs after six (or three) real completions. The existing fake
	# supplies ideal receipts. A link change here is injected, never inferred.
	for i in POLLS:
		for j in step:
			if backend.real:
				backend.add_real(START + float(i * step + j) / fps)
		test_usec += 100_000
		if mode == "paused" and i == 120:
			simulation.set_paused(true)
			pause_disabled = not backend.producer and not backend.composition
		backend.frame_pending = mode == "pending" and i == 120
		facts_owner_active = controller._present_active(test_usec)
		var captured := link
		# "pending" has the current completion plus one newer encode. "ahead"
		# gives the SDK a complete frame whose real callback is still absent.
		var real_id := backend.frame
		var was_observing := backend.gpu
		if mode == "ahead" and i == 120:
			backend.frame += 1
		controller._poll(test_usec, root, true)
		backend.frame = real_id
		if not was_observing and backend.gpu:
			backend.observation_generation += 1
		var producer_change := previous_producer != backend.producer
		var composition_change := previous_composition != backend.composition
		if producer_change and backend.producer:
			starts += 1
		if (producer_change and mode in ["producer", "both"]) or (composition_change and mode in ["composition", "both"]):
			link += 1
		previous_producer = backend.producer
		previous_composition = backend.composition
		if mode == "external" and i == 120:
			link += 1
		if not controller._present_pending or dispatches.size() != i + 1:
			_check("one presenter request per synchronous poll", false)
			break
		var request: Dictionary = dispatches.back()
		var receipt := _presenter(captured if reply_before_change else link)
		controller._present_status_delivered(request.sequence, request.epoch, request.rid, request.source, receipt)
		var state: Dictionary = root.get_meta(Controller.STATUS_META, {})
		if mode in ["pending", "ahead"] and i == 120:
			pending_reason = str(state.get("reason", ""))
		if simulation.paused and backend.composition and recovered_at == -1:
			recovered_at = i
		if state.get("reason") == "presenter_generation_changed":
			retirements += 1
			if mode == "external" and i in [120, 121]:
				external_retired = not backend.producer and not backend.composition
		if backend.composition:
			enabled_polls += 1
			run += 1
			longest = maxi(longest, run)
		else:
			run = 0
		# Delivery can also switch off the producer and composition. Model that
		# cancellation as a single new source by the next poll.
		if (previous_producer != backend.producer and mode in ["producer", "both"]) or (previous_composition != backend.composition and mode in ["composition", "both"]):
			link += 1
		previous_producer = backend.producer
		previous_composition = backend.composition
	var label := mode + ("/before" if reply_before_change else "/after")
	print("FG_CONTROL ", JSON.stringify({"mode": label, "producer_starts": starts,
		"first_paused_candidate": recovered_at, "pending_reason": pending_reason,
		"generation_resets": retirements, "composition_polls": enabled_polls, "longest_run": longest}))
	match mode:
		"stable":
			_check(label + " stable control", starts == 1 and retirements == 0 and run >= 190)
		"external":
			_check(label + " genuine change retires and recovers", external_retired and starts == 2 and retirements == 1 and run > 50)
		"paused":
			_check(label + " pause immediately disables, then re-enters given real completions",
					pause_disabled and recovered_at > 120 and simulation.paused and simulation.tick == 0)
		"pending":
			_check(label + " current completion survives an extra pending encode",
					pending_reason == "renderer_gated_candidate_not_presented" and starts == 1 and run >= 190)
		"ahead":
			_check(label + " unmatched scaler completion breaks the streak",
					pending_reason == "temporal_gpu_unavailable" and starts == 2 and run > 30)
		"cap30":
			_check(label + " cold 30 stays off", starts == 0 and enabled_polls == 0)
		_:
			_check(label + " injected loop reproduced", starts >= 3 and retirements >= 3 and longest <= 1)
	controller.shutdown()
	controller.free()
	simulation.free()


func _zoom(size: Vector2i) -> void:
	var previous := -1.0
	var prior_fov := -1.0
	var resets := 0
	var fov_resets := 0
	var streak := 0
	var warm := 0
	for i in 600:
		var distance := 100.0 + 20.0 * i / 60.0
		var fov := CameraLaw.projection_value(CameraLaw.auto_fov(1.5, distance))
		var projection := Projection.create_perspective(fov, float(size.x) / size.y, 0.1, 21000.0)
		var aspect := projection.get_aspect()
		if fov != prior_fov:
			fov_resets += 1
		if aspect != previous:
			resets += 1
			streak = 0
		streak += 1
		if streak >= 5:
			warm += 1
		prior_fov = fov
		previous = aspect
	print("FG_PROJECTION ", JSON.stringify({"width": size.x, "height": size.y,
		"fov_runs": fov_resets, "aspect_runs": resets, "eligible_by_aspect_only": warm}))
	_check("changing camera law", fov_resets == 600)
	_check("a square viewport has stable aspect", size.x != size.y or (resets == 1 and warm == 596))
