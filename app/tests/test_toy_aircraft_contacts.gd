## Swept display contacts, independent of the pilot, vehicle damage and network transport.
extends SceneTree

const Kit := preload("res://render/toy_fireworks.gd")
const Contacts := preload("res://render/toy_aircraft_contacts.gd")
const Replica := preload("res://render/multiplayer/replica.gd")
const RADIUS := 0.024
var checks := 0
var failures := 0


class Session extends Node:
	# Place the model origin at the test CG to make the crossing solvable by hand.
	var aircraft := {model = {cg_le = PackedFloat64Array([0.115, 0, 0.005])}}
	var sim := {state = PackedFloat64Array([0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])}
	var crash := {}


class Companion extends Node3D:
	var session := Session.new()
	var view := {root = Node3D.new(), aircraft_id = Contacts.STIK_ID}
	var failure := ""
	var slot_id: int

	func _init(slot: int) -> void:
		slot_id = slot
		add_child(session)
		add_child(view.root)
		# The manager draws after Main. This stale pose must not influence a contact.
		view.root.position = Vector3(100, 0, 0)


class Fleet extends Node:
	var agents: Array[Node] = []

	func add_plane(slot: int) -> Companion:
		var plane := Companion.new(slot)
		agents.append(plane)
		add_child(plane)
		return plane


class Flight extends Node3D:
	var companions := Fleet.new()
	var _airplane := {root = Node3D.new()}

	func _init() -> void:
		add_child(companions)
		add_child(_airplane.root)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var flight := Flight.new()
	root.add_child(flight)
	var plane := flight.companions.add_plane(2)
	for rate: int in [20, 30, 60, 120, 240]:
		_crossing(flight, plane, rate)
	_parts(flight, plane)
	_history(flight, plane)
	_display_crossing()
	flight.free()
	_replica()
	print("Toy aircraft contacts: %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))


func _crossing(flight: Flight, plane: Companion, rate: int) -> void:
	var contacts := Contacts.new()
	var center := 0.323
	var first := INF
	var miss := true
	for i in range(rate + 1):
		var time := float(i) / rate
		plane.session.sim.state[1] = (time - center) * 12.0
		contacts.sample(flight, time)
		if i == 0:
			continue
		var previous := float(i - 1) / rate
		var a := Vector3.BACK * (center - previous) * 34.0
		var b := Vector3.BACK * (center - time) * 34.0
		var hit := contacts.sweep(a, b, RADIUS, previous, time)
		if hit.has("proxy") and first == INF:
			first = lerpf(previous, time, hit.fraction)
			_check(hit.proxy.id == "companion-2" and hit.proxy.kind == "moving_aircraft", "stable proxy")
		miss = miss and not contacts.sweep(a + Vector3.UP, b + Vector3.UP, RADIUS, previous, time).has("proxy")
	_check(absf(first - (center - (0.053 + RADIUS) / 12.0)) < 0.00001, "12 m/s crossing at %d Hz" % rate)
	_check(miss, "one metre above at %d Hz" % rate)


func _parts(flight: Flight, plane: Companion) -> void:
	var contacts := Contacts.new()
	plane.session.sim.state[1] = 0.0
	contacts.sample(flight, 0.0)
	contacts.sample(flight, 0.05)
	var wing := Vector3(0.6, 0.07, 0)
	var hit := contacts.sweep(wing + Vector3.BACK, wing + Vector3.FORWARD, RADIUS, 0.0, 0.05)
	_check(hit.has("proxy") and absf(hit.fraction - (1.0 - 0.1898 - RADIUS) / 2.0) < 0.00001, "wing edge")
	_check(not contacts.sweep(Vector3(0.5, 0.3, 0.5), Vector3(0.5, -0.3, 0.5), RADIUS, 0.0, 0.05).has("proxy"),
		"open space behind wing inside broad bound")
	plane.session.sim.state[6] = cos(PI / 4.0)
	plane.session.sim.state[7] = sin(PI / 4.0)
	contacts.sample(flight, 0.10)
	var midway := Basis(Vector3.FORWARD, PI / 4.0) * wing
	_check(contacts.sweep(midway, midway, RADIUS, 0.05, 0.10).has("proxy"), "wing sweeps through stationary toy")
	contacts.sample(flight, 0.15)
	var banked := Basis(Vector3.FORWARD, PI / 2.0) * wing
	_check(contacts.sweep(banked, banked, RADIUS, 0.10, 0.15).has("proxy"), "banked wing")
	_check(not contacts.sweep(wing, wing, RADIUS, 0.10, 0.15).has("proxy"), "no level ghost wing")
	plane.session.sim.state[6] = 1.0
	plane.session.sim.state[7] = 0.0


func _history(flight: Flight, plane: Companion) -> void:
	var contacts := Contacts.new()
	var point := Vector3(0, 0, 0.3)
	plane.session.sim.state[1] = -0.3
	contacts.sample(flight, 4.0)
	plane.session.sim.state[1] = 0.3
	contacts.sample(flight, 4.05)
	contacts.sample(flight, 4.05)
	_check(not contacts.sweep(point, point, RADIUS, 4.0, 4.01).has("proxy"), "no future position on early chord")
	_check(contacts.sweep(point, point, RADIUS, 4.01, 4.025).has("proxy"), "same tick keeps the shared interval")
	plane.hide()
	contacts.sample(flight, 4.06)
	plane.show()
	plane.session.sim.state[1] = -0.3
	contacts.sample(flight, 4.07)
	_check(not contacts.sweep(point, point, RADIUS, 4.06, 4.07).has("proxy"), "no bridge across invisibility")
	plane.session.sim.state[1] = 5.0
	contacts.sample(flight, 4.08)
	_check(not contacts.sweep(point, point, RADIUS, 4.07, 4.08).has("proxy"), "reject teleport")
	plane.session.sim.state[1] = 0.0
	contacts.sample(flight, 1.0)
	_check(not contacts.sweep(point, point, RADIUS, 0.99, 1.0).has("proxy"), "rewind drops the old interval")
	var closer := flight.companions.add_plane(0)
	closer.session.sim.state[0] = -1.0
	contacts.sample(flight, 1.01)
	contacts.sample(flight, 1.02)
	var hit := contacts.sweep(Vector3.BACK * 2.0, Vector3.ZERO, RADIUS, 1.01, 1.02)
	_check(hit.get("proxy", {}).get("id") == "companion-0", "earliest contact wins independently of roster order")
	flight._airplane.root = closer.view.root
	plane.session.crash = {stopped = true}
	contacts.sample(flight, 1.03)
	_check(not contacts.sweep(Vector3.BACK * 2.0, Vector3.ZERO, RADIUS, 1.02, 1.03).has("proxy"),
		"ignore the carrier and crashed companions")
	contacts.clear()
	_check(not contacts.sweep(point, point, RADIUS, 1.02, 1.03).has("proxy"), "idle history cleared")


func _replica() -> void:
	var flight := Flight.new()
	root.add_child(flight)
	var contacts := Contacts.new()
	var plane := Replica.new()
	flight.add_child(plane)
	var model := Node3D.new()
	plane.add_child(model)
	plane.view = {root = model, aircraft_id = "extra-300-electric"}
	for epoch in [1, 2]:
		_check(plane.baseline({epoch = epoch, tick = 0, capture_usec = epoch * 1000000, status = "active",
			position = PackedFloat64Array([0, 0, 0]), attitude = PackedFloat64Array([1, 0, 0, 0]),
			rpm = 0.0, surfaces = {aileron_right = 0.0, aileron_left = 0.0, elevator = 0.0, rudder = 0.0}}),
			"accepted playback baseline")
		plane.display_usec = plane.latest_usec()
		plane.show()
		model.position.x = -0.3 if epoch == 1 else 0.3
		contacts.sample(flight, 0.05 * epoch)
	var point := Vector3(0, 0, 0.3)
	_check(not contacts.sweep(point, point, RADIUS, 0.05, 0.10).has("proxy"), "no contact across replica baselines")
	model.position.x = -0.3
	contacts.sample(flight, 0.15)
	_check(contacts.sweep(point, point, RADIUS, 0.10, 0.15).has("proxy"), "live Extra replica crossing")
	plane.stale = true
	model.position.x = 0.3
	contacts.sample(flight, 0.20)
	_check(not contacts.sweep(point, point, RADIUS, 0.15, 0.20).has("proxy"), "stale playback ignored")
	flight.free()


## The complete presenter must choose a moving hit before the field and ignore
## a near miss. The target crosses between frames in the 20 Hz trial.
func _display_crossing() -> void:
	var flight := Flight.new()
	root.add_child(flight)
	var rack := Node3D.new()
	flight.add_child(rack)
	rack.position.y = 7.0
	var plane := flight.companions.add_plane(3)
	var kit := Kit.new()
	kit.traffic_source = flight
	kit.setup(Contacts.STIK_ID, "rockets", rack)
	var floor_y := func(_x: float, _z: float, _t: float) -> float: return 0.0
	var first := INF
	for miss: bool in [false, true]:
		for rate: int in [20, 30, 60, 120, 240]:
			var t := 0.325
			var f := (1.0 - exp(-0.14 * t)) / 0.14
			var q := (t - f) / 0.14
			var center := kit._toys[0].global_position + Vector3(0, -1.5 * f - 9.81 * q, -19 * f - 37.5 * q)
			var state := PackedFloat64Array([-center.z, center.x - 12.0 * t, -center.y - float(miss),
				12, 0, 0, cos(PI / 4), 0, 0, sin(PI / 4), 0, 0, 0])
			plane.session.sim.state = state
			kit.release(flight, true, 0, Vector3.FORWARD * 15.0)
			var display := kit._active[0]
			for i in range(1, rate * 2):
				plane.session.sim.state[1] = center.x + 12.0 * (float(i) / rate - t)
				kit.present(float(i) / rate, floor_y, {}, false, 0.0)
				if not display.body.visible:
					break
			if miss:
				_check(display.contact_proxy.is_empty() and display.impact_position.y == 0.0, "miss reaches the field")
			else:
				_check(display.contact_proxy.get("id") == "companion-3" and display.impact_position.y > 5.0,
					"presenter recognises moving contact at %d Hz" % rate)
				if is_inf(first):
					first = display.burst_s
				_check(absf(display.burst_s - first) < 0.00005, "consistent first aerial contact")
			_check(plane.session.crash.is_empty() and plane.session.sim.state[3] == 12.0, "no carrier feedback")
			kit.reset()
	flight.free()
