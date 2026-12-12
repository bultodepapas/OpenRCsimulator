## Disposable observer contract check. No flight, archive or pricing.
extends SceneTree

const Incident := preload("res://economy/incident.gd")
const Events := preload("res://sim/aircraft_contact_events.gd")
var ledger := Incident.new()
var checks := 0
var failures := 0


func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", name)


func expect(snapshot: Dictionary, status: String, cursor: int, crash := false, restored := false) -> void:
	var result := ledger.observe(snapshot, {}, crash, restored)
	var success := status in ["held", "duplicate"]
	check(result == {ok = success, status = status} and ledger._last_tick == cursor,
		"%s at %d, got %s at %d" % [status, cursor, result, ledger._last_tick])


func hold_invalid(tick: int) -> void:
	# Enough shape to hold, missing event ID and evidence required at release.
	expect({tick = tick, events = [{format = Events.SUPPORT_FORMAT, lifecycle = "persistent",
		tick = tick, point_index = 0, measure = {compression_m = 0.01}}]}, "held", ledger._last_tick)
	ledger.release_held_samples()
	check(ledger._held_refusal == {ok = false, status = "invalid_events"}, "queued refusal")


func _initialize() -> void:
	ledger._recipe_cache_loaded = true # Skip optional recipe file in this minimal project.
	ledger.begin_with_catalog({}, "fixture", "")
	expect({tick = 1, events = []}, "duplicate", 1)
	expect({tick = 2}, "duplicate", 2)
	expect({tick = 1, events = []}, "stale_unverifiable", 2)
	expect({tick = 2.5, events = []}, "invalid_tick", 2)
	hold_invalid(3)
	expect({tick = 4, events = []}, "invalid_events", 4)
	expect({tick = 5, events = []}, "duplicate", 5)
	hold_invalid(6)
	expect({tick = -1, events = []}, "invalid_tick", 5)
	expect({tick = 7, events = []}, "duplicate", 7)
	expect({tick = 7, events = []}, "duplicate", 7, true)
	check(ledger.terminal and ledger._revision == 1, "same-tick crash escalation")
	ledger.begin_with_catalog({}, "fixture", "")
	expect({tick = 8, events = []}, "duplicate", 8, false, true)
	check(ledger._prior_history_unknown and ledger._revision == 0, "restore without evidence")
	ledger._queue_assessment(8) # Seed a nonzero revision without a valuation or a full flight.
	expect({tick = 9, events = []}, "duplicate", 9)
	check(ledger._revision == 2 and ledger._assessment_tick == 9 and ledger._assessment.unresolved ==
		["Session restored or aircraft reloaded: earlier damage history is unavailable."], "history tail")
	expect({tick = 10, events = []}, "duplicate", 10)
	check(ledger._revision == 2 and ledger._assessment_tick == 9, "history idempotence")
	if failures == 0:
		print("INCIDENT_PASS ", checks)
	quit(int(failures > 0))
