## L5b / L7. Compare cached sky transport with inline queries on an accepted
## Stik tape. The observer has no authority over flight or primary shading.
extends SceneTree


class Irradiance extends RefCounted:
	const Schedule = preload("l5b_schedule.gd")
	const RECORDS := 8+8*64
	var rd: RenderingDevice
	var shader: RID
	var pipeline: RID
	var volume: RID
	var queue: RID
	var readings: RID
	var failure := ""
	var generation := 0

	func setup() -> void:
		rd = RenderingServer.get_rendering_device()
		if rd == null:
			failure = "Missing device"
			return
		var base := FileAccess.get_file_as_string("res://realism/l5a_volume.glslinc")
		var appended := FileAccess.get_file_as_string("res://realism/l5_flight.glslinc")
		var source := RDShaderSource.new()
		source.source_compute = base.get_slice("// PROBE_KERNEL_END",0).replace("#version 460","#version 460\n#define SCROLL_VOLUME\n#define PREVIOUS_BOUNCE") + appended
		var spirv := rd.shader_compile_spirv_from_source(source,false)
		if not spirv.compile_error_compute.is_empty():
			failure = spirv.compile_error_compute
			return
		shader = rd.shader_create_from_spirv(spirv,"L5 flight")
		if shader.is_valid():
			pipeline = rd.compute_pipeline_create(shader)
		volume = rd.storage_buffer_create(Schedule.CAPACITY*208)
		queue = rd.storage_buffer_create(4*(Schedule.LIMIT*4+Schedule.CAPACITY))
		readings = rd.storage_buffer_create(RECORDS*64)
		if not pipeline.is_valid() or not volume.is_valid() or not queue.is_valid() or not readings.is_valid():
			failure = "Missing cascade resources"

	func release() -> void:
		for rid: RID in [readings,queue,volume,pipeline,shader]:
			if rid.is_valid():
				rd.free_rid(rid)

	func observe(plan: Dictionary, sunlight: Vector3, row: Dictionary) -> void:
		if rd == null:
			setup()
		if not failure.is_empty():
			return
		var state: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var tlas: RID = state.get("material_probe_tlas",RID())
		if not tlas.is_valid() or state.material_probe_generation != state.material_probe_attempt \
				or state.material_probe_generation <= generation or state.material_probe_count != state.tlas_instances \
				or state.lit_reflection_only < 1 or not state.active or state.pending_builds or state.lit_instances == 0:
			failure = "Missing current flight geometry " + str([state.get("material_probe_count"),state.get("material_probe_generation"),
				state.get("material_probe_attempt"),state.tlas_instances,state.pending_builds])
			return
		generation = state.material_probe_generation
		row.generation = generation
		row.instances = state.tlas_instances
		row.reflection_only = state.lit_reflection_only
		var cards := PackedFloat32Array()
		for grid: Dictionary in plan.grids:
			for normal: Vector3 in [Vector3.UP,Vector3.DOWN]:
				var point: Vector3 = grid.focus+normal*0.45
				cards.append_array(PackedFloat32Array([point.x,point.y,point.z,0,0,normal.y,0,0,0,0,0,0,0,0,0,0]))
		if rd.buffer_update(queue,0,plan.table.size(),plan.table) != OK or rd.buffer_update(readings,0,cards.size()*4,cards.to_byte_array()) != OK:
			failure = "Flight probe upload failed"
			return
		var uniforms: Array[RDUniform] = []
		for rid: RID in [tlas,volume,readings,queue]:
			var item := RDUniform.new()
			item.binding = uniforms.size()
			item.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE if uniforms.is_empty() else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			item.add_id(rid)
			uniforms.append(item)
		var bindings := rd.uniform_set_create(uniforms,shader,0)
		if not bindings.is_valid():
			failure = "Cannot bind flight geometry"
			return
		var list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list,pipeline)
		rd.compute_list_bind_uniform_set(list,bindings,0)
		for stage in 5:
			if stage == 0 and plan.updates == 0:
				continue
			var grid: Dictionary = plan.grids[maxi(0,stage-1)]
			var p: Vector3 = Schedule.ANCHOR if stage == 0 else grid.first
			var step := 1.0 if stage == 0 else float(grid.step)
			var params := PackedFloat32Array([p.x,p.y,p.z,step,sunlight.x,sunlight.y,sunlight.z,1.0]).to_byte_array()
			params.append_array(PackedInt32Array([16,16,16,plan.epoch,stage,plan.epoch,row.tick+1,2]).to_byte_array())
			rd.compute_list_set_push_constant(list,params,64)
			rd.compute_list_dispatch(list,plan.updates if stage == 0 else 2,1,1)
			if stage == 0:
				rd.compute_list_add_barrier(list)
		rd.compute_list_end()
		var data := rd.buffer_get_data(readings).to_float32_array()
		rd.free_rid(bindings)
		if data.size() != RECORDS*16:
			failure = "Incomplete irradiance readback"
			return
		for card in 8:
			var contact := data.slice(card*16+8,card*16+16)
			row.contacts.append(Array(contact))
			var sums := PackedFloat64Array()
			sums.resize(16)
			for lane in 64:
				for k in 16:
					sums[k] += data[(8+64*card+lane)*16+k]
			if sums[3] <= 0.0:
				if card >= 4 and contact[3] == 0.0:
					row.cards.append([])
					continue
				failure = "Empty primary hemisphere"
				return
			for k in 16:
				if not is_finite(sums[k]):
					failure = "Invalid light sample"
					return
				if k != 3 and (k < 13 or k == 15):
					sums[k] /= sums[3]
			row.cards.append(Array(sums))


class Replay extends "v1_flight_probe.gd".Flight:
	const Schedule = preload("l5b_schedule.gd")
	const Casters = preload("res://render/ray_tracing/engine_scene.gd")
	var schedule := Schedule.new()
	var previous := AABB()
	var last_sun := Vector3.ZERO
	var epoch := 0
	var observer: Irradiance

	func _observe_draw(tick: int, report: Dictionary) -> String:
		if not report.full or report.backend.identity.backend != "native" or _ticks not in [480,960]:
			return "Expected native Full replay"
		if tick == 0:
			report.volume = []
			observer = Irradiance.new()
		var pilot := Frames.ned_to_render([field.pilot.north,field.pilot.east,float(field.pilot.down)-float(field.pilot.eye_height)])
		var plane: Vector3 = _airplane.root.global_position
		var sun := _sun.global_basis.z.normalized()
		var model: Node3D = _airplane.root
		var bounds: AABB = model.global_transform * Casters.caster_bounds(model,Casters.aircraft_casters(model))
		if not bounds.has_volume():
			return "No aircraft bounds"
		if last_sun != sun:
			epoch += 1
			last_sun = sun
		# Include the previous pose and leave room for the probe relocation.
		var dirty := previous.merge(bounds).grow(0.3) if previous.has_volume() else AABB()
		previous = bounds
		var guard := OS.get_environment("OPENRC_RT_REUSE_MOVED") != "1"
		var ground := Vector3.INF
		if OS.get_environment("OPENRC_RT_FOCUS_GROUND") == "1":
			ground = Vector3(plane.x,_ground_height(plane.x,plane.z),plane.z)
			if not ground.is_finite():
				return "Missing terrain elevation"
		var plan := schedule.advance(pilot,plane,tick,epoch,512 if tick == 0 else 128,dirty if guard else AABB(),ground)
		var row := {"tick":tick,"cards":[],"updates":plan.updates,"age":plan.age_ticks,
			"resident":plan.resident,"invalidated":plan.invalidated,"epoch":epoch,"guard":guard,"ground_focus":ground.is_finite(),"contacts":[],
			"pilot":[pilot.x,pilot.y,pilot.z],"plane":[plane.x,plane.y,plane.z],"sun":[sun.x,sun.y,sun.z]}
		RenderingServer.call_on_render_thread(observer.observe.bind(plan,sun,row))
		RenderingServer.force_sync()
		if not observer.failure.is_empty():
			return observer.failure
		for i in range(4,8):
			var hit: Array = row.contacts[i]
			if hit[3] > 0 and not bounds.grow(0.02).has_point(Vector3(hit[0],hit[1],hit[2])):
				return "Unexpected receiver outside aircraft bounds"
		report.volume.append(row)
		return ""

	func _exit_tree() -> void:
		if observer != null:
			RenderingServer.call_on_render_thread(observer.release)
			RenderingServer.force_sync()
		super._exit_tree()


func _initialize() -> void:
	root.add_child.call_deferred(Replay.new())
