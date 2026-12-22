extends SceneTree

const Wash := preload("res://render/rotor/propeller_wash.gd")
const Session := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")

var failures := 0
var checks := 0


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wash := Wash.new()
	var hub := Vector3(-7, 0.23, 4)
	wash.project(hub, 0.15, hub.y, Vector3(8, 0, 6))
	check("world-space axis and origin", wash.axis.is_equal_approx(Vector2(0.8, 0.6))
		and Vector2(wash.footprint.x, wash.footprint.y) == Vector2(-7, 4))
	var parked := wash.footprint.w
	wash.project(hub, 0.15, 0.43, Vector3(8, 0, 6))
	check("lift progressively releases the turf", parked > wash.footprint.w and wash.footprint.w > 0.0)
	wash.project(hub, 0.15, 0.6, Vector3(8, 0, 6))
	check("clear at four radii", wash.footprint == Vector4.ZERO and wash.axis == Vector2.ZERO)
	for jet: Vector3 in [Vector3.ZERO, Vector3.UP, Vector3(4, 12, 0), Vector3.INF]:
		wash.project(hub, 0.15, hub.y, jet)
		check("stopped, steep and invalid jets clear both uniforms", wash.footprint == Vector4.ZERO and wash.axis == Vector2.ZERO)
	var field: Dictionary = Field.load_from().field
	for spec in [["jensen_ugly_stik_60", "jensen-das-ugly-stik-60"],
			["p51d_mustang_120", "p51d-mustang-120"], ["stik_glow_61fx_2t", "stik-glow-61fx-2t"]]:
		var session := Session.new()
		session.input_enabled = false
		session.setup("res://data/aircraft/%s.json" % spec[0], spec[1])
		session.set_field(field)
		session.reset()
		if session.glow_is_active():
			session.glow_start()
		session.sim.inputs[3] = 0.95
		for i in 45:
			session.sim.step()
		var before := var_to_bytes([session.sim.state, session.sim.aux, session.sim.tick, session.sim.continuous])
		var shaft := Transform3D(Basis(Vector3.UP, -PI * 0.5), hub)
		wash.update(session, shaft)
		check(spec[1] + " loaded propeller", wash.footprint.w > 0.0 and wash.axis.is_equal_approx(Vector2.LEFT))
		var original := wash.footprint
		wash.update(session, shaft)
		check("held frame is stable", wash.footprint == original)
		wash.update(session, shaft.translated(Vector3.RIGHT))
		check("displayed hub can move within a tick", is_equal_approx(wash.footprint.x, hub.x + 1.0))
		check("read-only accepted state", before == var_to_bytes([session.sim.state, session.sim.aux,
			session.sim.tick, session.sim.continuous]))
		wash.update(session, shaft.translated(Vector3.UP * 10))
		check("no residual mark at altitude", wash.footprint == Vector4.ZERO and wash.axis == Vector2.ZERO)
		if session.glow_is_active():
			check("ignition cuts", session.glow_cut())
			wash.update(session, shaft)
			check("windmilling after a cut leaves no jet", wash.footprint == Vector4.ZERO and wash.axis == Vector2.ZERO)
		session.free()
	print("Propeller wash: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
