## Frozen Club geometry with the installed flight controller. No physics steps.
extends "v2_viewport_probe.gd"


class Flight extends "res://main.gd":
	var timing_ready := false

	func _capture(t: float,c: Dictionary,_path: String) -> void:
		var lake := {}
		if _user_args().get("lake_target","") == "level":
			var water := _field_node.get_node_or_null("Lake/Water") as MeshInstance3D
			var probe := _field_node.get_node_or_null("Lake/Reflection") as ReflectionProbe
			if water == null or probe == null:
				get_tree().quit(2)
				return
			var surface := probe.global_position
			surface.y = water.global_position.y
			lake = VisualEvidence.lake_target("level",surface)
			_visual_pose = lake.pose
		if not _scripted or _visual_pose.is_empty():
			get_tree().quit(2)
			return
		_t = t
		_render_pose(_visual_pose,c,0.0)
		if not lake.is_empty():
			_camera.fov = 50.0
			_camera.look_at_from_position(lake.eye,lake.aim,Vector3.UP)
		World.update(_env,t,_render_wind(t),_visual_pose.pos,_camera,not _trace_carried_lights())
		_update_aircraft_lights(t)
		_present_ambient(true)
		if is_instance_valid(_ray_tracing):
			for draw in 900:
				await RenderingServer.frame_post_draw
				if _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
					break
			if not _ray_tracing.owns_aircraft() or not _ray_tracing.cues_settled():
				printerr("Unsettled RT scene")
				get_tree().quit(2)
				return
		_update_aircraft_shadow(_visual_pose,lighting_config.get("mode","legacy") != "legacy")
		timing_ready = true


var _flight := Flight.new()
var _field_budget := ""
var _output_size := Vector2i(1920,1080)
var _memory := 0
var _peak_us := 0


func _initialize() -> void:
	super._initialize()
	_workload = "club-stik-14m-1080-vulkan-4x"
	_candidate = "--rt=full" in OS.get_cmdline_user_args()
	if "--lake_target=level" in OS.get_cmdline_user_args():
		_output_size = Vector2i(2560,1440)
		_workload = "club-stik-lake-1440-vulkan-4x"
	if "--rt_samples=4" in OS.get_cmdline_user_args() or "--rt_realism=reduced" in OS.get_cmdline_user_args():
		_workload += "-reduced"
		if "--rt_ambient=2" in OS.get_cmdline_user_args():
			_workload += "-ambient2"
		if "--rt_ambient=3" in OS.get_cmdline_user_args():
			_workload += "-ambient3"
	_field_budget = OS.get_environment("OPENRC_RT_FIELD_BUDGET")
	if not _field_budget.is_empty():
		if _field_budget not in ["sun", "both"] or _workload.contains("-reduced"):
			_abort("Field sampling needs a combined High comparison")
			return
		_workload += "-field-" + _field_budget
	_variant = 3389128 if _candidate else 0
	_round = int(OS.get_environment("OPENRC_RT_ROUND"))
	_limit = int(OS.get_environment("OPENRC_RT_FRAMES"))
	root.add_child.call_deferred(_flight)


func _process(_delta: float) -> bool:
	if not _flight.timing_ready:
		return false
	_frame += 1
	if _frame == 1:
		if _limit <= 0 or _round <= 0 or root.size != _output_size or root.msaa_3d != Viewport.MSAA_4X:
			return _abort("Expected workload resolution, MSAA 4x and positive sample counts")
		var rid := root.get_viewport_rid()
		_begin = "vp_begin_" + str(rid.get_id())
		_end = "vp_end_" + str(rid.get_id())
		RenderingServer.viewport_set_measure_render_time(rid,true)
		_report.scene = {"camera":str(_flight._camera.global_transform),"fov":_flight._camera.fov,
				"model":str(_flight._airplane.root.global_transform),"fixed_sample_frame":0,
				"seed":OS.get_environment("OPENRC_CLUB_PITS_SEED"),"msaa":4,"output":[root.size.x,root.size.y],
				"scale":root.scaling_3d_scale,"time":_flight._t}
	if _frame == 60:
		_started = Time.get_ticks_usec()
	_peak_us = maxi(_peak_us,int(_delta*1000000.0))
	_memory = maxi(_memory,int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
	return _sample_frame()


func _valid() -> bool:
	return _check_route(_candidate)


func _check_route(expect_full: bool) -> bool:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var live := is_instance_valid(_flight._ray_tracing)
	if status.get("field_budget", "") != _field_budget or status.get("frame_index", -1) != 0:
		return false
	var data := {"field_budget":_field_budget,"controller":live,"video_memory_estimate_peak":_memory,"max_delta_us":_peak_us}
	for key in ["active","frame_index","debug_flags","tlas_instances","pending_builds","lit_instances","textured_instances",
			"samples","ambient_samples","specular_samples","specular_range","surface_table_bytes"]:
		data[key] = status.get(key)
	_report["before" if _sent == 0 else "after"] = data
	if not expect_full:
		return not live and not bool(status.get("active",false)) and int(status.get("tlas_instances",0)) == 0
	return live and status.active and status.debug_flags == _variant and status.tlas_instances > 0 \
			and status.lit_instances > 0 and status.pending_builds == 0 and status.specular_range == 100.0


func _retire() -> void:
	# The flight owns retirement in _exit_tree, after the last timestamps drain.
	pass
