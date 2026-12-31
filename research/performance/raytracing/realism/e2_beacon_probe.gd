## E.2. Follow both Club beacon beams across the standard 12 m sampling change.
## Freeze the clock, eye and heading. Only the Stik moves, as in n1_club_probe.gd.
extends SceneTree


class Crossing extends "res://main.gd":
	func _fail_capture(message: String) -> void:
		printerr("E.2 beacon: ", message)
		get_tree().quit(2)

	func _observe(distance: float, previous: Dictionary) -> Dictionary:
		var status := _ray_tracing_status()
		var engine: Dictionary = status.engine_status
		var lights: Dictionary = status.lights
		var sources: PackedInt64Array = engine.light_buffer_sources
		var selected: Array = _ray_tracing._lamps
		var failures := []
		var lamps := []
		var misses := []
		var membership := {}
		var landing := 0
		var beacons := 0
		if session.sim.tick != 0 or not engine.active or not engine.engine_scene or engine.tlas_instances <= 0 \
				or _ray_tracing.engine_builds_pending() or not lights.native_light_sources or not lights.light_apertures \
				or engine.light_count != selected.size() or lights.list.size() != selected.size():
			failures.append("Invalid scene or light submission")
		for slot in mini(selected.size(), lights.list.size()):
			var lamp: Dictionary = selected[slot]
			var entry: Dictionary = lights.list[slot].duplicate()
			var fixture := str(entry.fixture_id)
			var present := sources.has(lamp.base_id)
			# Preserve the full 64-bit RID even in JSON readers using doubles.
			entry.source = str(lamp.base_id)
			entry.slot = slot
			entry.present = present
			entry.origin_in_frustum = _camera.is_position_in_frustum(lamp.position)
			lamps.append(entry)
			if membership.has(entry.source) or entry.get("in_light_buffer") != present or lamp.stop <= 0.0:
				failures.append("Invalid source or stop: " + fixture)
			membership[entry.source] = present
			# A field source can be selected outside this view. Test its origin
			# only, without attributing the miss to a particular culling test.
			if not present:
				misses.append(fixture)
				if entry.origin_in_frustum or entry.role != "field":
					failures.append("Missing carried or in-view source: " + fixture)
			if entry.role == "landing":
				landing += 1
				if slot != 0 or not entry.reserved or entry.get("rays") != 4 or not present \
						or lamp.stop < 0.10 or lamp.stop > 1.5:
					failures.append("Landing priority, stop or aperture")
			if fixture.contains("/BeaconBeam"):
				beacons += 1
				# Use the actual unrounded distance at the 12 m boundary.
				var expected := 4 if lamp.distance <= 12.0 else 1
				if absf(lamp.distance - distance) > 0.01 or not present or entry.get("rays") != expected \
						or not is_equal_approx(entry.get("radius_m", 0.0), 0.15) or not is_equal_approx(lamp.stop, 0.20):
					failures.append("Beacon distance, membership, stop or aperture: " + fixture)
				entry.measured_m = lamp.distance
		if beacons != 2 or landing != 1:
			failures.append("Missing beacon pair or landing beam")
		if selected.size() - misses.size() != engine.lights_matched:
			failures.append("Source intersection disagrees with native match count")
		# Rank changes within the list are harmless. With this fixed view and
		# light phase flag even a single draw of changed membership for review.
		if not previous.is_empty() and previous != membership:
			failures.append("Selection or native membership changed")
		var buffer_ids := []
		for source in sources:
			buffer_ids.append(str(source))
		return {"distance_m": distance, "lamps": lamps, "buffer_ids": buffer_ids, "selected": selected.size(),
			"matched": engine.lights_matched, "misses": misses, "membership": membership,
			"state": status.state, "reason": status.reason, "instances": engine.tlas_instances,
			"debug_flags": engine.debug_flags, "failures": failures}

	func _capture(t: float, commands: Dictionary, path: String) -> void:
		var beacon := get_node_or_null("RunwayLamps/BeaconBeam0") as SpotLight3D
		if beacon == null or not _scripted or _ray_tracing == null or t != 1.5 or not _visual_pose.has("pos") \
				or _user_args().get("time-of-day") != "21:00" or FileAccess.file_exists(path) \
				or get_viewport().size != Vector2i(1920, 1080) or get_viewport().msaa_3d != Viewport.MSAA_4X:
			_fail_capture("Expected a fresh 1080p 4x MSAA Club night capture")
			return
		_t = t
		var direction := beacon.global_position.direction_to(_visual_pose.pos)
		var eye := beacon.global_position + direction * 18.0
		var rows := []
		var previous := {}
		var ok := true
		for index in 17:
			var distance := 13.0 - 0.25 * absi(8 - index)
			_visual_pose.pos = beacon.global_position + direction * distance
			_render_pose(_visual_pose, commands, TAU * Commands.prop_rev_per_sec(commands) * t)
			_camera.fov = 50.0
			_camera.look_at_from_position(eye, _visual_pose.pos, Vector3.UP)
			World.update(_env, t, _render_wind(t), _visual_pose.pos, _camera, not _trace_carried_lights())
			_update_aircraft_lights(t)
			_present_ambient(true)
			if index == 0:
				for frame in 900:
					await RenderingServer.frame_post_draw
					if frame >= 60 and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
						var status := _ray_tracing_status()
						if status.engine_status.active and status.lights.matched > 0:
							break
					if frame == 899:
						_fail_capture("Native positional lights did not settle")
						return
			_update_aircraft_shadow(_visual_pose, lighting_config.get("mode", "legacy") != "legacy")
			await RenderingServer.frame_post_draw
			if not _ray_tracing_status().engine_status.has("light_buffer_sources"):
				_fail_capture("Requires OPENRC_RT_LIGHT_REPORT=1 and nonzero debug flags")
				return
			var row := _observe(distance, previous)
			previous = row.membership
			row.erase("membership")
			row.draw = index
			if index % 4 == 0:
				row.image = "beacon_%02d.png" % index
				var png := path.get_base_dir().path_join(row.image)
				var image := get_viewport().get_texture().get_image()
				if image == null or image.get_size() != Vector2i(1920, 1080) or FileAccess.file_exists(png) or image.save_png(png) != OK:
					_fail_capture("Cannot save " + png)
					return
				row.image_sha256 = FileAccess.get_sha256(png)
				if index > 8 and rows[16 - index].image_sha256 != row.image_sha256:
					row.failures.append("Return image changed")
			rows.append(row)
			ok = ok and row.failures.is_empty()
		var report := {"step": "E.2", "frames": rows, "ok": ok, "arguments": OS.get_cmdline_user_args(),
			"seed": OS.get_environment("OPENRC_CLUB_PITS_SEED"), "tick": session.sim.tick}
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null or not output.store_string(JSON.stringify(report, "  ", false, true) + "\n"):
			_fail_capture("Cannot save " + path)
			return
		output.close()
		print("E.2 beacon complete ok=", ok)
		get_tree().quit(0 if ok else 1)


func _initialize() -> void:
	root.add_child.call_deferred(Crossing.new())
