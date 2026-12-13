## SC-SKY-01. Exercise the actual flight, commit/restore and presentation paths.
## Requires an installed qualified native package. Never accept a fallback pass.
extends SceneTree

const MainScene := preload("res://main.tscn")
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL ", description)

func run() -> void:
	var flight: Node = MainScene.instantiate()
	flight.interactive_start = true
	flight.set_user_args(PackedStringArray(["--ambient-study=witness", "--quick-flight", "--start=runway",
		"--physics-backend=native", "--soundscape=off", "--crash-effects=off"]))
	root.add_child(flight)
	for _frame in 1200:
		if flight.startup_complete or not flight.startup_error.is_empty():
			break
		await process_frame
	var owner: Node3D = flight.get_node_or_null("AmbientSky")
	check(flight.startup_complete and owner != null, "stock Club native witness admission")
	if owner != null:
		check(flight.session.stage_backend_identity().get("backend") == "native", "selected native backend")
		check(owner.submitted_draws == 1, "initial prime submits one triangle")
		var allowance: int = owner._spare
		owner._spare = 0
		flight._present_ambient()
		check(owner.submitted_draws == 0 and not owner.visible, "zero allowance withdraws the primary witness")
		owner._spare = allowance
		flight._present_ambient()
		check(owner.submitted_draws == 1 and owner.visible, "restoring the allowance redraws the held tick")
		flight.session.sim.set_process(false)
		flight.session.sim.set_physics_process(false)
		flight.session.input_enabled = false
		var saved: Dictionary = flight.checkpoint()
		var tick: int = flight.session.sim.tick
		for i in 12:
			flight.session.sim.step()
		flight._present_ambient()
		check(owner._committed == tick + 12 and owner.submitted_draws == 1, "accepted batch and live witness")
		var held_fraction: float = owner._fraction
		flight.session.hold("ambient_witness")
		owner.invalidate_view()
		flight._present_ambient()
		check(owner._fraction == held_fraction and owner.submitted_draws == 1,
			"view edit during a hold preserves the accepted picture")
		flight.session.release("ambient_witness")
		var stamp: int = owner._generation
		var rejected: Dictionary = flight.restore_checkpoint({})
		check(not rejected.ok and stamp == owner._generation, "rejected restore retains epoch")
		var restored: Dictionary = flight.restore_checkpoint(saved)
		check(restored.ok and owner._generation > stamp and owner._committed == tick, "accepted restore on held tick")
		check(owner.submitted_draws == 1, "restore publishes current witness")
		var saved_native: RefCounted = owner._native
		var stale: PackedInt64Array = owner._ticket.duplicate()
		stale[2] = stamp
		check(saved_native.evaluate(stale, owner._view).is_empty(), "native rejects stale generation")
		var serial: int = owner._serial
		root.remove_child(flight)
		check(not owner.visible, "detach hides the witness")
		root.add_child(flight)
		flight._present_ambient()
		check(owner.submitted_draws == 1 and owner._serial > serial, "reattach reissues request")
		print("SC-SKY native witness ", JSON.stringify({calls=owner.evaluations,
			batches=owner.accepted_batches, backend=flight.session.stage_backend_identity(), first_test_tick=tick}))
	flight.free()
	await process_frame
	print("SC-SKY flight witness failures=", failed)
	quit(int(failed != 0))
