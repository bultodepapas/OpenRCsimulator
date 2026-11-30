extends SceneTree
## GTP-05: the actual Home/Quick Flight half-power preparation, for both sources.
const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Field := preload("res://data/field_loader.gd")
var failures := 0
var checks := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL GTP launch: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var field := Field.load_from()
	for mode: String in ["ideal", "pack"]:
		for route: String in [Flight.START_RUNWAY, Flight.START_AIRBORNE]:
			var session := Flight.new()
			session.input_enabled = false
			session.crash_auto_restart = false
			session.trim_throttle = Flight.CRUISE_TRIM_THROTTLE
			session.setup(Catalog.data_for("guaro3d-twin-porter", mode), "guaro3d-twin-porter")
			var label := mode + "/" + route
			var ready: bool = session.is_flyable() and session.start_error.is_empty()
			check(label + " product trim solves", ready)
			if ready:
				check(label + " uses the requested half-power attached equilibrium", absf(session.start.throttle-.5) < 1e-7
					and session.start.V >= 13.0 and absf(session.start.alpha) <= deg_to_rad(8.0))
				check(label + " actual field is accepted", field.ok and session.set_field(field.field))
				session.start_choice = route
				session.reset()
				check(label + " field reset remains valid", session.start_error.is_empty() and session.crash.is_empty())
				print("GTP_PRODUCT_TRIM ", label, " speed=",session.start.V," throttle=",session.start.throttle)
			session.free()
	print("GTP_LAUNCH_%s: %d checks, %d failed" % ["OK" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures else 0)
