## RCB-07. Record the actual 3D mix using Movie Maker, 60 fps and four accepted ticks per frame.
extends SceneTree

const Activity := preload("res://vehicles/boat/boat_scene.gd")
const Design := preload("res://data/boats/manta_720.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id in [Design.SPRINT, Design.ELECTRIC, Design.NITRO]:
		var ride := Activity.new()
		ride.vehicle_id = id
		ride.enable_world = false
		ride.enable_effects = false
		ride.waves = true
		root.add_child(ride)
		ride.set_process(false)
		ride.set_physics_process(false)
		var s := ride.session
		if not ride.startup_error.is_empty() or not s.arm(0.0, 0.0):
			quit(1)
			return
		print("RUN ", id, " frame=", Engine.get_process_frames(), " hull=", s.sim.model.identity.hull)
		for frame in 360:
			var power := clampf((frame - 60) / 60.0, 0.0, 0.89) if frame < 212 else 0.0
			var helm := 0.52 if frame in range(16, 32) or frame in range(142, 192) else 0.0
			for step in 4:
				ride._advance(power, helm)
			ride._process(1.0 / 60.0)
			if frame % 60 == 59:
				print("SECOND ", (frame + 1) / 60, " rpm=", roundi(s.sim.continuous[0]*60.0/TAU), " mode=", s.sim.modes[0])
			await process_frame
		if s.sim.tick != 1440:
			quit(1)
			return
		if id == Design.SPRINT:
			for buoy in [true, false]:
				if not s.launch(true):
					quit(1)
					return
				ride._sync_lake()
				var body := s.sim.state.duplicate()
				body[0] = 105.0 if buoy else 110.0
				body[1] = 138.53 if buoy else 169.85
				body[3] = 5.0
				if not s.sim.reset(body) or not s.arm(0.0, 0.0):
					quit(1)
					return
				print("CONTACT buoy=", buoy, " frame=", Engine.get_process_frames())
				for frame in 90:
					for step in 4:
						ride._advance(1.0, 0.0)
					ride._process(1.0 / 60.0)
					await process_frame
				if s.sim.modes[0] != (Activity.Impact.BUOY if buoy else Activity.Impact.BANK):
					quit(1)
					return
		ride.free()
		for frame in 30:
			await process_frame
	print("Boat audio bench complete")
	quit()
