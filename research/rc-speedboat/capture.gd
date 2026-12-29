## RCB-07. Separate visual inspection run, never use frame timings from this script.
extends SceneTree

const Activity := preload("res://vehicles/boat/boat_scene.gd")
const Pilot := preload("res://../research/performance/godtest/activity_pilot.gd")

var ride := Activity.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_environment("OPENRC_BOAT_CAPTURE")
	if DisplayServer.get_name() == "headless" or not out.is_absolute_path() or DirAccess.dir_exists_absolute(out) \
			or DirAccess.make_dir_recursive_absolute(out) != OK:
		printerr("Expected a rendered session with a fresh absolute OPENRC_BOAT_CAPTURE directory")
		ride.free()
		quit(1)
		return
	ride.enable_audio = false
	var args := OS.get_cmdline_user_args()
	ride.waves = "--waves" in args
	if "--electric" in args:
		ride.vehicle_id = Activity.Manta.Design.ELECTRIC
	elif "--nitro" in args:
		ride.vehicle_id = Activity.Manta.Design.NITRO
	root.add_child(ride)
	ride.set_physics_process(false)
	if ride._ambience != null:
		ride._ambience.stop()
	if not ride.startup_error.is_empty() or not ride.session.launch(true) or not ride.session.arm(0.0, 0.0):
		printerr("Could not start the oval ", ride.startup_error)
		quit(1)
		return
	ride._sync_lake()
	print("Boat captures ", ride.session.sim.model.identity, " waves=", ride.waves)
	for tick in [0, 480, 1200]:
		while ride.session.sim.tick < tick:
			var before := ride.session.sim.tick
			ride._advance(0.88, Pilot.oval_steer(ride.session.sim.state))
			if ride.session.sim.tick != before + 1 or ride.session.paused:
				printerr("Oval stopped at tick ", before)
				quit(1)
				return
		ride.session.set_pause(true)
		for view in 3:
			ride._view = view
			# Allow the shared lake reflections and sky to settle at each angle.
			for draw in 20:
				await process_frame
				await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			var file := out.path_join("%04d-%s.jpg" % [tick, ["shore", "chase", "onboard"][view]])
			if frame == null or frame.save_jpg(file, 0.94) != OK:
				printerr("Cannot save ", file)
				quit(1)
				return
			print(file, " ", frame.get_size())
		ride.session.set_pause(false)
		if not ride.session.arm(0.0, 0.0):
			printerr("Neutral rearm refused")
			quit(1)
			return
	ride.queue_free()
	await create_timer(0.25).timeout
	await process_frame
	await process_frame
	quit(0)
