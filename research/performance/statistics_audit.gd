extends SceneTree
## UI-FS-08. Characterization of 45229b16, including known defects.
## Never open the player store. Use the isolated project in the audit recipe.
const Detector := preload("res://statistics/detector.gd")
const Schema := preload("res://statistics/schema.gd")
const Store := preload("res://statistics/store.gd")
const Service := preload("res://statistics/service.gd")
const Reducer := preload("res://statistics/reducer.gd")
const Rules := preload("res://statistics/rules.gd")
const A := "f4u-corsair-250"
const B := "jensen-das-ugly-stik-60"
const UTC := "2026-12-12T12:00:00"
const DT := 1.0 / 240.0
var prefix := ""
var failures := 0
var checks := 0


func _initialize() -> void:
	if Engine.physics_ticks_per_second != 240 or ProjectSettings.get_setting("application/config/name") != "OpenRC Stats Review" \
			or not OS.get_cmdline_user_args().has("--characterize"):
		printerr("Use the isolated project and --characterize per the review.")
		quit(2)
		return
	prefix = "user://flight_review_" + Schema.new_id() + "_"
	Detector.native_speed_enabled = false
	_flights()
	_recovery()
	_streaks()
	_accounting()
	_truncated()
	_writes()
	_reader()
	_cold_delete()
	_slots()
	if OS.get_cmdline_user_args().has("--cost"):
		for n: int in [0, 1000, 10000]:
			_cost(n)
	print("UI-FS reference observations: %d checks, %d differences from baseline" % [checks, failures])
	quit(1 if failures else 0)


func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	print("OBS ", label, " = ", actual)
	if actual != expected:
		failures += 1
		printerr("CHANGED ", label, " expected baseline ", expected)


func _detector(air := false) -> RefCounted:
	var d := Detector.new()
	d.configure({landing_available=true, aircraft_id=A, generation_id="trial", activity_id="trial"}, air)
	return d


func _feed(d: RefCounted, first: int, last: int, support := false, extra := {}) -> Array:
	var stream := []
	for t in range(first, last + 1):
		var sample := {tick=t, dt=DT, valid=true, supported=support, intended_support=support,
			ground_contact=support, stop_support=support, controlled=true, clearance_ok=not support,
			ground_speed_3d=0.0 if support else 15.0, angular_speed=0.0, terminal=false, incident=false,
			position=[t * DT * 15, 0., 0.], velocity_ned=[0. if support else 15., 0., 0.],
			groundspeed=0. if support else 15., tas=18.}
		sample.merge(extra, true)
		stream.append_array(d.observe(sample))
	return stream


func _types(stream: Array) -> Array:
	var result := []
	for e: Dictionary in stream:
		if e.type == "semantic":
			result.append(e.event.type)
	return result


func _flights() -> void:
	for air in [false, true]:
		var no_edge := _detector(air)
		var start := _feed(no_edge, 1, 240)
		_check("240 clear ticks, air_start=%s" % air, [no_edge.flight.start_kind, _types(start)],
				["air_start" if air else "takeoff", []])
	var d := _detector()
	_feed(d, 1, 1, true)
	_feed(d, 2, 240)
	_check("239 clear intervals", d.flight.is_empty(), true)
	_check("240 after support", _types(_feed(d, 241, 241)), ["TAKEOFF"])
	_feed(d, 242, 841, true)
	_check("600 supported endpoints", d.flight.outcome, "active")
	var close := _feed(d, 842, 842, true)
	_check("601st endpoint", _types(close), ["GROUND_STOP", "LANDING_SUCCESS"])
	var immediate: Array = []
	for e: Dictionary in _feed(d, 843, 1082):
		if e.type == "semantic" and e.event.type == "TAKEOFF":
			immediate.append(e.event.measurements.first_loss_support_tick)
	_check("next loss tick, physical 843", immediate, [2])
	for count: int in [120, 121]:
		d = _detector()
		_feed(d, 1, 240)
		_feed(d, 241, 240 + count, true)
		_feed(d, 241 + count, 719 + count)
		_check("before rearm %d" % count, d.flight.touch_and_go + d.flight.failed_landings, 0)
		var result := _feed(d, 720 + count, 720 + count)
		_check("rearm after %d supports" % count, [d.flight.touch_and_go, d.flight.failed_landings, _types(result)],
			[0, 1, []] if count == 120 else [1, 0, ["LANDING_SUCCESS", "TOUCH_AND_GO"]])
	d = _detector()
	_feed(d, 1, 240)
	_feed(d, 241, 241, false, {incident=true})
	_feed(d, 242, 360)
	var before: float = d.flight.max_tas_mps
	_feed(d, 361, 361)
	_check("post-incident TAS at 360 and 361", [before, d.flight.max_tas_mps], [-1., 18.])


func _row(i: int, aircraft := A, duration := 60.) -> Dictionary:
	return {kind="flight", id="f%d" % i, seq=2*i+1, end_seq=2*i+2, aircraft_id=aircraft,
		aircraft_name=aircraft, utc=UTC, session_id="s", account_epoch=0, aircraft_epoch=0,
		airborne_seconds=duration, outcome="completed", start_kind="takeoff", full_stops=1,
		touch_and_go=0, failed_landings=0, unknown_landings=0, max_tas_mps=-1., max_groundspeed_mps=-1.,
		complete_observation=true, config_hash="", rules_version=Rules.VERSION, ended_utc=UTC}


func _base(pilot: String) -> Dictionary:
	var data := Schema.create(pilot, UTC)
	data.sessions.append({id="s", opened_utc=UTC, status="open", closed_utc=""})
	data.current_session = "s"
	return data


func _seed(label: String, closed := false) -> RefCounted:
	var store := Store.new()
	_check(label + " open", store.open(prefix + label), true)
	var data := _base(store.data.pilot_id)
	data.generation = store.data.generation
	data.records = [_row(0), _row(1, B)]
	data.sequence = 4
	if closed:
		data.clean_exit = true
		data.sessions[0].status = "closed"
		data.sessions[0].closed_utc = UTC
	_check(label + " commit", store.commit(data), true)
	return store


func _service(label: String, writable := true) -> Node:
	var s := Service.new()
	_check(label + " writable", s.setup(prefix + label), writable)
	return s


func _release(s: Node) -> void:
	s.close()
	s.free()


func _pending(matched: bool) -> void:
	var label := "pending" if matched else "mismatched"
	var s := _service(label)
	s._ensure_session()
	s._aircraft_id = A
	s._aircraft_name = A
	s._generation = "trial"
	var d := _detector()
	s.detector = d
	s._ingest(_feed(d, 1, 240))
	s._ingest(_feed(d, 241, 361, true))
	s._ingest(_feed(d, 362, 841))
	s._ingest(_feed(d, 842, 842, true))
	s._update_active()
	s.data.active_context = {generation_id="trial" if matched else "stale", aircraft_id=A,
		tick=842, detector=d.snapshot(), suspended=false}
	var ctx: Dictionary = s.data.active_context
	_check(label + " [same generation,episode open,tick]",
		[ctx.generation_id == ctx.detector.profile.generation_id, ctx.detector.episode_open,
			ctx.detector.episode_tick], [matched, true, 842])
	_check(label + " checkpoint", s.store.commit(s._write_snapshot()), true)
	s._ingest(d.end("interrupted"))
	var normal: Dictionary = s.query(A, "lifetime")
	_check(label + " orderly [success,unknown]", [normal.landings, normal.unknown_landings], [1, 1])
	s.detector = null
	_release(s)
	for i in 2:
		s = _service(label)
		var cold: Dictionary = s.query(A, "lifetime")
		_check(label + " cold [success,unknown,partial] %d" % i, [cold.landings, cold.unknown_landings, cold.partial], [1, 0, 1])
		_release(s)


func _recovery() -> void:
	_pending(true)
	_pending(false)
	var store := _seed("closed", true)
	store.close()
	var s := _service("closed")
	_check("before deleting A", s.query(B, "session").started, 0)
	_check("delete A after clean exit", s.delete_history(A), true)
	s._ensure_session()
	_check("B in session / pointer status", [s.query(B, "session").started, s.data.sessions.back().status], [1, "closed"])
	_release(s)
	store = _seed("ground")
	var original: Dictionary = store.data.duplicate(true)
	original.active_context = {generation_id="trial", aircraft_id=A, detector=_detector().snapshot(), tick=0, suspended=false}
	_check("ground context", store.commit(original), true)
	store.close()
	s = _service("ground")
	var enabled: bool = s.can_manage()
	_check("ground [enabled,deleted]", [enabled, s.delete_history(A)], [true, false])
	_release(s)


func _streaks() -> void:
	var data := _base("fixture")
	var marker := {kind="restart", id="r", seq=3, session_id="s", aircraft_id=A, aircraft_name=A,
		utc=UTC, account_epoch=0, aircraft_epoch=0}
	data.records = [_row(0), marker, _row(2)]
	data.sequence = 6
	var q := Reducer.query(data, A, "lifetime")
	_check("ground restart [valid,current,best]", [q.ok, q.current_streak, q.best_streak], [true, 1, 1])
	var last := _row(1, A, 40.)
	last.outcome = "crashed"
	last.full_stops = 0
	last.end_seq = 5
	marker.kind = "crash"
	marker.seq = 4
	data.records = [_row(0), last, marker]
	data.sequence = 5
	q = Reducer.query(data, A, "lifetime")
	_check("best clean seconds [60,40,terminal]", [q.ok, q.best_clean_seconds], [true, 60.])
	data.records[0].full_stops = 10
	q = Reducer.query(data, A, "lifetime")
	_check("malformed stop aggregate [valid,landings]", [q.ok, q.landings], [true, 10])


func _accounting() -> void:
	# Controlled two-contact flight, then a terminal incident away from the runway.
	var s := Service.new()
	s.setup("", false)
	s._ensure_session()
	s._aircraft_id = A
	s._aircraft_name = A
	s._generation = "trial"
	var d := _detector()
	s.detector = d
	s._ingest(_feed(d, 1, 240))
	var t := 241
	for i in 2:
		s._ingest(_feed(d, t, t + 120, true))
		t += 121
		s._ingest(_feed(d, t, t + 479))
		t += 480
	s._ingest(_feed(d, t, t, false, {terminal=true, incident=true}))
	var q: Dictionary = s.query(A, "lifetime")
	_check("two passes then crash [ok,starts,M3,M5,M6,M7,M10,failed]", [q.ok,q.started,q.completed,
		q.landings,q.touch_and_go,q.crashes,q.landing_rate,q.failed_landings], [true,1,0,2,2,1,1.,0])
	s.detector = null
	_release(s)
	# The raw crash marker count and the richer accident stream have different scopes.
	d = _detector()
	_feed(d, 1, 240)
	var stream := _feed(d, 241, 241, true, {gear_up_contact=true, incident=true})
	stream.append_array(_feed(d, 242, 721))
	stream.append_array(_feed(d, 722, 722, true, {gear_up_contact=true, incident=true}))
	var markers := 0
	for e: Dictionary in stream:
		if e.type == "crash": markers += 1
	_check("two accidents [semantic,M7,outcome]", [_types(stream).count("CRASH"),markers,d.flight.outcome],
			[2,1,"active"])


func _truncated() -> void:
	# Force detail omission without estimating how many individual events fit.
	var s := _service("long")
	s._ensure_session()
	s._aircraft_id = A
	s._aircraft_name = A
	s._generation = "trial"
	var d := _detector()
	s.detector = d
	s._ingest(_feed(d, 1, 240))
	var t := 241
	for i in 65:
		s._ingest(_feed(d, t, t + 120, true))
		s._ingest(_feed(d, t + 121, t + 600))
		t += 601
	s._ingest(_feed(d, t, t + 600, true))
	_check("long write", s.store.commit(s._write_snapshot()), true)
	s.detector = null
	_release(s)
	s = _service("long")
	var q: Dictionary = s.query(A, "lifetime")
	var meta: Dictionary = s.data.records[0].metadata
	var retained := 0
	for event: Dictionary in meta.events:
		if event.type == "LANDING_SUCCESS":
			retained += 1
	print("DETAIL [stored,omitted,success tags] ", [meta.events.size(), meta.get("events_omitted", 0), retained])
	_check("long flight [valid,flights,completed,stops,passes,landings,incomplete detail]",
		[q.ok, q.started, q.completed, q.full_stops, q.touch_and_go, q.landings,
			meta.events.size() <= 128 and meta.get("events_omitted", 0) > 0 and retained < q.landings],
		[true, 1, 1, 1, 65, 66, true])
	_release(s)


func _writes() -> void:
	var store := _seed("writes")
	var old: Dictionary = store.data.duplicate(true)
	var reset := Reducer.reset(old, "pilot")
	_check("reset", store.commit(reset), true)
	var accepted: bool = store.commit(old)
	_check("stale [accepted, epoch]", [accepted, store.data.epochs.account], [true, 0])
	var relabel: Dictionary = store.data.duplicate(true)
	relabel.records[1].aircraft_id = A
	_check("relabel closed B as A", store.commit(relabel), true)
	store.close()
	store = _seed("after")
	old = store.data.duplicate(true)
	store.interruption_hook = func(where: String) -> bool: return where == "after_snapshot_publish"
	var acknowledged: bool = store.commit(Reducer.reset(old, "pilot"))
	_check("uncertain [ack,writable,successor]", [acknowledged, store.writable, store.commit(old)], [false, false, false])
	store.close()
	var fresh := Store.new()
	_check("reopen after publish", fresh.open(prefix+"after"), true)
	_check("verified epoch", fresh.data.epochs.account, 1)
	fresh.close()


func _reader() -> void:
	var store := _seed("reader")
	var reader := _service("reader", false)
	var live: Dictionary = reader.summary(A)
	_check("unattached reader [available,landings]", [live.available, live.landings], [true, 1])
	_check("delete while reader open", store.delete_history(A), true)
	_check("stored [ledger slots,visible]", [store.data.records.size(), Reducer.query(store.data).history_count], [2, 1])
	_check("reader [warm A,fresh A,picker size]", [reader.summary(A).landings,
		reader.query(A, "lifetime").landings, reader.aircraft_choices().size()], [1, 1, 2])
	_release(reader)
	reader = _service("reader", false)
	_check("reader reopened A", reader.summary(A).landings, 0)
	_release(reader)
	store.close()


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failures += 1
		return
	file.store_buffer(bytes)
	file.close()
	if FileAccess.get_file_as_bytes(path) != bytes:
		failures += 1


func _cold_delete() -> void:
	# A completed fence, B refused before its own fence. Simulate stale slots.
	var s := _seed("lineage")
	var path := prefix+"lineage/"
	var first := FileAccess.get_file_as_bytes(path+Store.SLOT_A)
	var second := FileAccess.get_file_as_bytes(path+Store.SLOT_B)
	_check("stored both original slots", not first.is_empty() and not second.is_empty(), true)
	_check("A deletion", s.delete_history(A), true)
	s.interruption_hook = func(where: String) -> bool: return where == "after_delete_prepare_write"
	var removed: bool = s.delete_history(B)
	_check("B deletion [ok,status]", [removed, s.last_delete_outcome.status], [false, "refused"])
	s.close()
	_write(path+Store.SLOT_A, first)
	_write(path+Store.SLOT_B, second)
	for i in 2:
		var fresh := Store.new()
		_check("stale slots reopen %d" % i, fresh.open(prefix+"lineage"), true)
		_check("stale slots writable %d" % i, fresh.writable, true)
		var q := Reducer.query(fresh.data, B, "lifetime")
		_check("B after cold recovery %d [valid,flights]" % i, [q.ok, q.started], [true, 0])
		fresh.close()


func _slots() -> void:
	for label in ["future", "extended", "foreign", "tie"]:
		var s := _seed(label)
		var candidate: Dictionary = s.data.duplicate(true)
		if label == "foreign": candidate.pilot_id = Schema.new_id()
		if label == "tie": candidate.records[0].airborne_seconds = 72.0
		else: candidate.generation += 1
		var canonical: Dictionary = Schema.canonicalize(candidate)
		var wrapper := {format=Store.STORE_FORMAT, data=canonical,
			codec_version=2 if label in ["future","extended"] else 1,
			checksum_sha256=s._sha256(var_to_bytes(canonical))}
		if label == "extended": wrapper.extra = true
		var framed: PackedByteArray = s._frame(Store.SNAPSHOT_MAGIC, var_to_bytes(wrapper))
		var slot: String = Store.SLOT_B if s._current_slot == Store.SLOT_A else Store.SLOT_A
		var location: String = prefix+label+"/"+slot
		s.close()
		_write(location, framed)
		var reader := _service(label, label != "future")
		var q: Dictionary = reader.query(A, "lifetime")
		_check(label+" visible", [q.available, q.landings], [true, 1])
		if label == "foreign": _check("other pilot selected", reader.data.pilot_id == candidate.pilot_id, true)
		if label == "extended":
			_check("next write", reader.store.commit(reader.data), true)
			_check("extended frame remains in slot", FileAccess.get_file_as_bytes(location) == framed, false)
		_release(reader)


func _cost(n: int) -> void:
	# Empty current session plus n historical rows. Ten small entries per row.
	var s := Service.new()
	s.setup("", false)
	s.data = _base("cost")
	s.data.sessions[0].status = "closed"
	s.data.sessions[0].closed_utc = UTC
	s.data.sessions.append({id="now", opened_utc=UTC, status="open", closed_utc=""})
	s.data.current_session = "now"
	for i in n:
		var row := _row(i, A if i%2 == 0 else B)
		row.metadata = {events=[]}
		for j in 10:
			row.metadata.events.append({type="BOUNCE", tick=1000+j*2})
		s.data.records.append(row)
	s.data.sequence = 2*n
	_check("cost ledger %d" % n, Schema.validate(s.data).ok, true)
	var micros := {miss=[], hit=[], history=[], copied=[], page_only=[]}
	for i in 5:
		s._mark_dirty()
		var t0 := Time.get_ticks_usec()
		var cold: Dictionary = s.summary()
		var t1 := Time.get_ticks_usec()
		var warm: Dictionary = s.summary()
		var t2 := Time.get_ticks_usec()
		var full: Dictionary = s.query("", "lifetime")
		var t3 := Time.get_ticks_usec()
		var again: Dictionary = s.query("", "lifetime")
		var t4 := Time.get_ticks_usec()
		var page: Array = s.data.records.slice(maxi(n-50,0),n,1,true)
		page.reverse()
		var t5 := Time.get_ticks_usec()
		if page.size() != mini(n,50) or (n > 0 and page[0].id != full.history.back().id): failures += 1
		if not cold.available or cold.started != 0 or warm != cold or full.history.size() != n or again.history.size() != n:
			failures += 1
		micros.miss.append(t1-t0)
		micros.hit.append(t2-t1)
		micros.history.append(t3-t2)
		micros.copied.append(t4-t3)
		micros.page_only.append(t5-t4)
	print("COST_US ", n, " ", JSON.stringify(micros))
	# Now one active flight, no prior records this session. Feed actual detector
	# events before each cache miss. The comparator is specific to this fixture.
	s._aircraft_id = A
	s._aircraft_name = A
	s._generation = "trial"
	var d := _detector()
	s.detector = d
	s._ingest(_feed(d,1,240))
	s._ingest(_feed(d,241,361,true))
	s._ingest(_feed(d,362,841))
	var valid := true
	var measures := {bounce=[], session_only=[]}
	for j in 5:
		var tick := 842 + 2*j
		if j == 0: s._ingest(_feed(d,tick,tick,true))
		s._ingest(_feed(d,tick+1,tick+1))
		var batch := _feed(d,tick+2,tick+2,true)
		valid = valid and _types(batch) == ["BOUNCE"]
		s._ingest(batch)
		var t0 := Time.get_ticks_usec()
		var result: Dictionary = s.summary()
		var t1 := Time.get_ticks_usec()
		# n is the known first index of the new session for this fixture.
		# Mirror a miss with private copies and full validation of the slice.
		s._update_active()
		var current: Dictionary = s.data.duplicate(false)
		current.records = s.data.records.slice(n,s.data.records.size(),1,true)
		current.sessions = s.data.sessions.slice(1,2,1,true)
		current.epochs = s.data.epochs.duplicate(true)
		current.active_context = s.data.active_context.duplicate(true)
		var projected := Reducer.query(current, "", "session", "", false).duplicate(true)
		projected.revision = s.revision
		var t2 := Time.get_ticks_usec()
		valid = valid and result.ok and result.started == 1 and projected == result \
				and [result.landings,result.crashes,result.restarts] == [1,0,0]
		measures.bounce.append(t1-t0)
		measures.session_only.append(t2-t1)
	_check("five bounces and three HUD values %d" % n, valid, true)
	print("BOUNCE_US ", n, " ", JSON.stringify(measures))
	s.detector = null
	_release(s)
