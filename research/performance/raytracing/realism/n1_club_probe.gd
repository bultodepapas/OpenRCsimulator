## N1. Fly a scripted Stik across the real Club beacon selection band.
extends SceneTree


class Crossing extends "res://main.gd":
	func _capture(t: float, commands: Dictionary, path: String) -> void:
		var beacon := get_node_or_null("RunwayLamps/BeaconBeam0") as SpotLight3D
		if beacon == null or not _scripted or _ray_tracing == null or t != 1.5 or not _visual_pose.has("pos") \
				or get_viewport().size != Vector2i(1920,1080) or get_viewport().msaa_3d != Viewport.MSAA_4X:
			printerr("Missing 1080p Club beacon fixture")
			get_tree().quit(2)
			return
		_t = t
		var direction := beacon.global_position.direction_to(_visual_pose.pos)
		var eye := beacon.global_position + direction * 18.0
		var rows := []
		for index in 9:
			var distance := 11.0 + 0.25*index
			_visual_pose.pos = beacon.global_position + direction*distance
			_render_pose(_visual_pose,commands,TAU*Commands.prop_rev_per_sec(commands)*t)
			_camera.fov = 50.0
			_camera.look_at_from_position(eye,_visual_pose.pos,Vector3.UP)
			World.update(_env,t,_render_wind(t),_visual_pose.pos,_camera,not _trace_carried_lights())
			_update_aircraft_lights(t)
			_present_ambient(true)
			if index == 0:
				for frame in 900:
					await RenderingServer.frame_post_draw
					# At night the sun owner is suspended. Positional light
					# matching has its own lifetime in the native renderer.
					if frame >= 60 and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
						var status: Dictionary = _ray_tracing_status()
						if not status.engine_status.active or status.lights.matched == 0:
							continue
						break
			_update_aircraft_shadow(_visual_pose,lighting_config.get("mode","legacy") != "legacy")
			await RenderingServer.frame_post_draw
			var state: Dictionary = _ray_tracing_status()
			var lamps: Array = state.lights.list
			var confirmed := 0
			var landing := 0
			for lamp: Dictionary in lamps:
				if lamp.role == "landing" and lamp.rays == 4:
					landing += 1
				if not str(lamp.fixture_id).contains("/BeaconBeam"):
					continue
				var rays := 4 if index == 0 else (1 if index == 8 else 5)
				var weight := 0.0 if rays != 5 else index/8.0
				if absf(lamp.distance_m-distance) <= 0.01 and lamp.rays == rays and lamp.get("disc_far_weight",0.0) == weight:
					confirmed += 1
			if session.sim.tick != 0 or state.state != "SUSPENDED" or state.reason != "native_shadows_inactive" \
					or not state.engine_status.active or _ray_tracing.engine_builds_pending() or state.lights.matched == 0 \
					or state.engine_status.debug_flags != 3389128 or confirmed != 2 or landing != 1:
				printerr("Invalid beacon crossing ",[index,session.sim.tick,state.state,state.reason,
						state.engine_status.active,state.engine_status.debug_flags,confirmed,landing]," ",lamps)
				get_tree().quit(2)
				return
			rows.append({"distance":distance,"landing":landing,"beacons":confirmed,"selected":lamps.size(),"matched":state.lights.matched})
		var output := FileAccess.open(path,FileAccess.WRITE)
		if output == null:
			get_tree().quit(2)
			return
		output.store_string(JSON.stringify({"frames":rows,"arguments":OS.get_cmdline_user_args()})+"\n")
		output.close()
		get_tree().quit()


func _initialize() -> void:
	root.add_child.call_deferred(Crossing.new())
