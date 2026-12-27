## HELI-06d. Hold the hover collective through one lateral gust and roll pulse.
## Compare the same card across revisions. No input smoothing or pilot correction.
extends SceneTree
const Session = preload("res://sim/helicopter_flight_session.gd")
const Weather = preload("res://physics/wind_config.gd")
const M = preload("res://physics/math3d.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for angle: float in [90.0, 270.0]:
		for trainer: bool in [true, false]:
			var session := Session.new()
			session.input_enabled = false
			session.physics_enabled = false
			root.add_child(session)
			var wind := Weather.preset("calm")
			wind.from_deg = angle
			wind.gust_mps = 4.0
			wind.gust_delay_s = 0.25
			wind.gust_duration_s = 2.0
			if not session.setup_weather(wind) or not session.reset():
				print(session.start_error, session.weather_error)
				quit(1)
				return
			session.trainer_enabled = trainer
			var east_start: float = session.sim.state[1]
			var roll0: float = M.q_to_euler(session.sim.state.slice(6, 10))[2]
			var max_roll := 0.0
			var max_yaw := 0.0
			for i: int in 960:
				session.sim.inputs[0] = 0.12 if i >= 120 and i < 180 else 0.0
				session.sim.step()
				if not session.is_flyable() or session.sim.tick != i + 1:
					print("refusal ", i, session.pause_reason)
					quit(1)
					return
				var attitude := M.q_to_euler(session.sim.state.slice(6, 10))
				max_roll = maxf(max_roll, absf(rad_to_deg(attitude[2] - roll0)))
				max_yaw = maxf(max_yaw, absf(rad_to_deg(attitude[0])))
			print(JSON.stringify({
				"backend": session.stage_backend_identity().backend,
				"wind_from_deg": angle, "trainer": trainer, "peak_wind_ned_m_s": session.wind_at(1.25),
				"max_roll_change_deg": max_roll, "max_abs_yaw_deg": max_yaw,
				"east_change_m": session.sim.state[1] - east_start, "height_m": -session.sim.state[2],
			}, "", false, true))
			session.free()
	quit(0)
