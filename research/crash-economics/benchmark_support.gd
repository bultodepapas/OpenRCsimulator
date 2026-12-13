extends SceneTree
## CR-40/F1. Only ledger ingestion and release. Outside timing, build detached wheel samples.
const Incident = preload("res://economy/incident.gd")
const Catalog = preload("res://economy/catalog.gd")
const Events = preload("res://sim/aircraft_contact_events.gd")
const Aircraft = preload("res://physics/aircraft_data.gd")
const Contract = preload("res://physics/aircraft_contact_contract.gd")
const TICKS := 120
const WARM := 5
const SAMPLES := 40
const STIK := "jensen-das-ugly-stik-60"


func _initialize() -> void:
	var loaded := Catalog.load_for(STIK)
	var aircraft := Aircraft.load_file("res://data/aircraft/jensen_ugly_stik_60.json")
	var bindings := Contract.describe(aircraft.model, true)
	if not loaded.ok or not bindings.ok or bindings.support_points.size() != 3:
		quit(1)
		return
	print(Engine.get_version_info().string, " ", OS.get_name(), " ", OS.get_processor_name())
	for cadence: int in [1, 2, 4]:
		var ledger := Incident.new()
		ledger.begin_with_catalog(loaded, STIK, loaded.dossier.source_sha256)
		var times: Array[float] = []
		for batch in WARM + SAMPLES:
			var snapshots := []
			for i in TICKS:
				var tick := batch * TICKS + i + 1
				var events := []
				for wheel in 3:
					events.append(Events.support_event(wheel, 0.02, 0.0 if tick == 1 else 0.02, 0.1, tick, bindings))
				snapshots.append({tick = tick, events = events})
			var start := Time.get_ticks_usec()
			for snapshot: Dictionary in snapshots:
				if not ledger.observe(snapshot, bindings, false).ok:
					quit(1)
					return
				if snapshot.tick % cadence == 0:
					ledger.release_held_samples()
			var elapsed := Time.get_ticks_usec() - start
			if ledger.has_damage() or not ledger._held.is_empty() or not ledger._held_refusal.is_empty():
				quit(1)
				return
			if batch >= WARM:
				times.append(float(elapsed) / TICKS)
		times.sort()
		print("release every %d ticks, us/tick over %d-tick batches, p50 %.2f p95 %.2f" %
			[cadence, TICKS, times[ceili(0.50 * SAMPLES) - 1], times[ceili(0.95 * SAMPLES) - 1]])
	print("CR-40 rolling checks passed")
	quit(0)
