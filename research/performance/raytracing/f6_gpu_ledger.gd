## VQ-RT-F6 (GPU half): feasibility ledger with a real aircraft.
## Run with the application as project on a Vulkan device with ray queries:
##   <godot> --path app --rendering-method forward_plus --rendering-driver vulkan \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>] [--height=<m>] [--frames=<n>]
## It builds the aircraft's caster scene through the application's registry, rebuilds the TLAS every frame while
## the aircraft and a control surface move, and traces sun visibility in two ways: a ground shadow window and a
## full 1920x1080 screen of ground receivers. GPU times come from RenderingDevice timestamps.
## Timings on a shared GPU are indicative only.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Projected = preload("res://render/projected_shadow.gd")
const Commands = preload("res://input/commands.gd")
const Registry = preload("res://render/ray_tracing/scene_registry.gd")
const SelfTest = preload("res://render/ray_tracing/self_test.gd")

const SUN := Vector3(0.3, 0.91, 0.28)
const SUN_TAN_RADIUS := 0.004625 # half of the 0.53 degree solar disc
const WINDOW := 512
const SCREEN := Vector2i(1920, 1080)
const WARMUP := 20

const TRACE_SRC := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform accelerationStructureEXT tlas;
layout(set = 0, binding = 1, r16f) uniform restrict writeonly image2D result;
layout(push_constant, std430) uniform Params {
	vec4 a;        // window: centre xyz, size | screen: camera position xyz, tan(half fov y)
	vec4 right;    // screen: camera right xyz, aspect
	vec4 up;       // screen: camera up xyz
	vec4 forward;  // screen: camera forward xyz
	vec4 sun;      // direction to the sun xyz, tan(angular radius)
	vec4 sphere;   // bounding sphere of the casters: centre xyz, radius
	uint samples;
	uint adaptive; // 0 every sample, 1 three probe samples first, 2 exact bounding-sphere cone test first
	uint mode;     // 0 window, 1 screen, 2 worst case: a screen of receivers whose rays all cross the aircraft
	uint frame;
} pc;

float hash(uvec2 p) {
	uint h = p.x * 0x9E3779B1u ^ p.y * 0x85EBCA77u;
	h ^= h >> 15; h *= 0x2C1B3C6Du; h ^= h >> 12; h *= 0x297A2D39u; h ^= h >> 15;
	return float(h & 0x00FFFFFFu) / 16777216.0;
}

bool lit(vec3 origin, vec3 direction) {
	rayQueryEXT rq;
	rayQueryInitializeEXT(rq, tlas, gl_RayFlagsOpaqueEXT | gl_RayFlagsTerminateOnFirstHitEXT, 0x01u, origin, 0.002, direction, 4000.0);
	while (rayQueryProceedEXT(rq)) {}
	return rayQueryGetIntersectionTypeEXT(rq, true) == gl_RayQueryCommittedIntersectionNoneEXT;
}

void main() {
	ivec2 size = imageSize(result);
	ivec2 texel = ivec2(gl_GlobalInvocationID.xy);
	if (texel.x >= size.x || texel.y >= size.y) { return; }
	vec2 uv = (vec2(texel) + 0.5) / vec2(size);
	vec3 receiver;
	if (pc.mode == 2u) {
		vec3 sun_dir = normalize(pc.sun.xyz);
		vec3 side = normalize(cross(abs(sun_dir.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), sun_dir));
		vec3 lift = cross(sun_dir, side);
		receiver = pc.a.xyz + side * (uv.x - 0.5) * pc.a.w + lift * (uv.y - 0.5) * pc.a.w * 0.5625;
	} else if (pc.mode == 0u) {
		receiver = vec3(pc.a.x + (uv.x - 0.5) * pc.a.w, 0.0, pc.a.z + (uv.y - 0.5) * pc.a.w);
	} else {
		vec2 ndc = uv * 2.0 - 1.0;
		vec3 view = normalize(pc.forward.xyz + pc.right.xyz * ndc.x * pc.a.w * pc.right.w - pc.up.xyz * ndc.y * pc.a.w);
		// Every pixel becomes a ground receiver so that the whole screen traces.
		view.y = -max(abs(view.y), 0.02);
		receiver = pc.a.xyz + view * (pc.a.y / -view.y);
	}
	vec3 origin = receiver + (pc.mode == 2u ? vec3(0.0) : vec3(0.0, 0.002, 0.0));
	vec3 l = normalize(pc.sun.xyz);
	vec3 t = normalize(cross(abs(l.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), l));
	vec3 b = cross(l, t);
	float rotation = 6.2831853 * hash(uvec2(texel) + uvec2(pc.frame * 7919u, pc.frame * 104729u));
	uint count = max(pc.samples, 1u);
	float visible = 0.0;
	if (pc.adaptive == 2u) {
		// The cone of directions to the solar disc cannot reach the casters: fully lit, no ray.
		vec3 to_centre = pc.sphere.xyz - origin;
		float along = dot(to_centre, l);
		float off_axis = length(to_centre - l * along);
		if (along < -pc.sphere.w || off_axis > pc.sphere.w + max(along, 0.0) * pc.sun.w * 1.01 + 0.01) {
			imageStore(result, texel, vec4(1.0));
			return;
		}
	}
	if (count == 1u) {
		visible = lit(origin, l) ? 1.0 : 0.0;
	} else {
		// Vogel spiral on the solar disc; the three outermost samples are the probes.
		uint first = 0u;
		if (pc.adaptive == 1u && count > 3u) {
			float probes = 0.0;
			for (uint i = count - 3u; i < count; i++) {
				float r = sqrt((float(i) + 0.5) / float(count)) * pc.sun.w;
				float angle = float(i) * 2.3999632 + rotation;
				probes += lit(origin, normalize(l + (t * cos(angle) + b * sin(angle)) * r)) ? 1.0 : 0.0;
			}
			if (probes == 0.0 || probes == 3.0) {
				imageStore(result, texel, vec4(probes / 3.0));
				return;
			}
			visible = probes;
			count -= 3u;
			first = 0u;
			for (uint i = first; i < count; i++) {
				float r = sqrt((float(i) + 0.5) / float(count + 3u)) * pc.sun.w;
				float angle = float(i) * 2.3999632 + rotation;
				visible += lit(origin, normalize(l + (t * cos(angle) + b * sin(angle)) * r)) ? 1.0 : 0.0;
			}
			imageStore(result, texel, vec4(visible / float(count + 3u)));
			return;
		}
		for (uint i = 0u; i < count; i++) {
			float r = sqrt((float(i) + 0.5) / float(count)) * pc.sun.w;
			float angle = float(i) * 2.3999632 + rotation;
			visible += lit(origin, normalize(l + (t * cos(angle) + b * sin(angle)) * r)) ? 1.0 : 0.0;
		}
		visible /= float(count);
	}
	imageStore(result, texel, vec4(visible));
}
"""

## name, mode (0 window, 1 screen), samples, adaptive
const CONFIGS := [
	["tlas_only", -1, 0, 0],
	["window_16_full", 0, 16, 0],
	["window_64_adaptive", 0, 64, 1],
	["screen_1", 1, 1, 0],
	["screen_16_full", 1, 16, 0],
	["screen_16_adaptive", 1, 16, 1],
	["screen_8_adaptive", 1, 8, 1],
	["through_aircraft_1", 2, 1, 0],
	["through_aircraft_16_full", 2, 16, 0],
	["through_aircraft_16_adaptive", 2, 16, 1],
	["window_64_bounded", 0, 64, 2],
	["screen_16_bounded", 1, 16, 2],
	["screen_64_bounded", 1, 64, 2],
	["through_aircraft_16_bounded", 2, 16, 2],
]

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _height := 10.0
var _frames_per_config := 40
var _rd: RenderingDevice
var _registry: RefCounted
var _model: Node3D
var _airplane: Dictionary
var _frame := 0
var _stage := 0
var _report := {"step": "VQ-RT-F6 GPU ledger", "format": 1, "configs": {}, "notes": []}
var _samples := {} # config name -> {gpu_ms: [], tlas_ms: []}
var _snapshot_usec: Array = []
var _commit_usec: Array = []
var _shader: RID
var _pipeline: RID
var _window_image: RID
var _screen_image: RID
var _window_set: RID
var _screen_set: RID
var _failed := ""
var _saved_window := false
var _bounds := AABB()
## Slack for articulated parts that leave the bind-time bounds.
var _reach := 0.25


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir() # the guarded runner passes a result file path
		elif argument.begins_with("--aircraft="):
			_aircraft = argument.trim_prefix("--aircraft=")
		elif argument.begins_with("--height="):
			_height = float(argument.trim_prefix("--height="))
		elif argument.begins_with("--frames="):
			_frames_per_config = clampi(int(argument.trim_prefix("--frames=")), 10, 400)
	for config: Array in CONFIGS:
		_samples[config[0]] = {"gpu_ms": [], "tlas_ms": []}


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame < 3:
		return false
	if _stage == 0:
		_stage = 1
		_build_scene()
		if _failed == "":
			RenderingServer.call_on_render_thread(_setup_gpu)
		return false
	var index := _frame - 4
	var total := CONFIGS.size() * (_frames_per_config + WARMUP)
	if index >= total + 6:
		RenderingServer.call_on_render_thread(_collect.bind(true))
		return _finish()
	_animate(index)
	var start := Time.get_ticks_usec()
	_registry.snapshot()
	_snapshot_usec.append(Time.get_ticks_usec() - start)
	var config_index := mini(index / (_frames_per_config + WARMUP), CONFIGS.size() - 1)
	var measured := index < total and index % (_frames_per_config + WARMUP) >= WARMUP
	RenderingServer.call_on_render_thread(_render_step.bind(config_index, measured, index))
	return false


func _build_scene() -> void:
	_airplane = Airplane.build(_aircraft)
	_model = _airplane.get("root") as Node3D
	if _model == null:
		_failed = "aircraft did not build: " + _aircraft
		return
	root.add_child(_model)
	_model.position = Vector3(0, _height, 0)
	Projected.tag_articulation(_airplane)


func _animate(index: int) -> void:
	# A slow pass with roll and a moving control surface, so every frame has new instance transforms.
	var phase := float(index) * 0.05
	_model.transform = Transform3D(Basis.from_euler(Vector3(0.1 * sin(phase), phase * 0.3, 0.35 * sin(phase * 0.7))),
		Vector3(2.0 * sin(phase * 0.2), _height, 1.5 * cos(phase * 0.2)))
	var command := Commands.neutral_commands()
	command.roll = sin(phase * 1.3)
	command.pitch = sin(phase * 2.0)
	command.yaw = cos(phase)
	Airplane.apply_surfaces(_airplane, Commands.hinge_rotations(command))


func _setup_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_failed = "no RenderingDevice"
		return
	var self_test := SelfTest.run(_rd)
	_report["self_test"] = self_test
	if not self_test.passed:
		_failed = "self-test failed: " + str(self_test.reason)
		return
	var memory_before := _rd.get_memory_usage(RenderingDevice.MEMORY_TOTAL)
	_registry = Registry.new()
	if not _registry.setup(_rd):
		_failed = "registry setup: " + _registry.error
		return
	var collect_start := Time.get_ticks_usec()
	var shape := Projected.collect(_model)
	var collect_usec := Time.get_ticks_usec() - collect_start
	var bind_start := Time.get_ticks_usec()
	_bounds = shape.bounds
	var added: int = _registry.bind_aircraft(_model, shape)
	var bind_usec := Time.get_ticks_usec() - bind_start
	if added < 0:
		_failed = "bind_aircraft: " + _registry.error
		return
	# A tiny readback makes the device execute the uploads and builds, so the wall time includes them.
	var probe := _rd.storage_buffer_create(16, PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
	_rd.buffer_get_data(probe)
	_rd.free_rid(probe)
	var flushed_usec := Time.get_ticks_usec() - bind_start
	_report["bind"] = {"aircraft": _aircraft, "casters": added, "triangles": _registry.triangles,
		"stream_bytes": _registry.device.stream_bytes, "collect_cpu_ms": collect_usec / 1000.0,
		"bind_call_ms": bind_usec / 1000.0, "bind_with_flush_ms": flushed_usec / 1000.0,
		"engine_memory_delta_bytes": _rd.get_memory_usage(RenderingDevice.MEMORY_TOTAL) - memory_before}
	_shader = _registry.device.compile({RenderingDevice.SHADER_STAGE_COMPUTE: TRACE_SRC}, "openrc_rt_f6_trace")
	if not _shader.is_valid():
		_failed = "trace shader: " + _registry.device.error
		return
	_pipeline = _registry.device.compute_pipeline(_shader)
	_window_image = _image(Vector2i(WINDOW, WINDOW))
	_screen_image = _image(SCREEN)
	_window_set = _uniform_set(_window_image)
	_screen_set = _uniform_set(_screen_image)
	if not _window_set.is_valid() or not _screen_set.is_valid():
		_failed = "uniform sets could not be created"


func _image(size: Vector2i) -> RID:
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R16_SFLOAT
	format.width = size.x
	format.height = size.y
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT \
			| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	return _rd.texture_create(format, RDTextureView.new())


func _uniform_set(image: RID) -> RID:
	var target := RDUniform.new()
	target.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	target.binding = 1
	target.add_id(image)
	return _rd.uniform_set_create([_registry.device.tlas_uniform(_registry.tlas, 0), target], _shader, 0)


func _push(mode: int, samples: int, adaptive: int, index: int) -> PackedByteArray:
	var origin := _model.global_transform.origin
	var sun := SUN.normalized()
	var centre := origin - sun * (origin.y / sun.y)
	var floats := PackedFloat32Array()
	if mode == 2:
		# A 4 m wide sheet of receivers 3 m behind the aircraft as seen from the sun.
		var behind := origin - sun * 3.0
		floats.append_array([behind.x, behind.y, behind.z, 4.0])
		floats.append_array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	elif mode == 0:
		floats.append_array([centre.x, 0.0, centre.z, 6.0])
		floats.append_array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	else:
		var eye := Vector3(-40.0, 1.7, 30.0)
		var forward := (centre - eye).normalized()
		var right := forward.cross(Vector3.UP).normalized()
		var up := right.cross(forward)
		floats.append_array([eye.x, eye.y, eye.z, tan(deg_to_rad(30.0))])
		floats.append_array([right.x, right.y, right.z, float(SCREEN.x) / float(SCREEN.y)])
		floats.append_array([up.x, up.y, up.z, 0.0])
		floats.append_array([forward.x, forward.y, forward.z, 0.0])
	floats.append_array([sun.x, sun.y, sun.z, SUN_TAN_RADIUS])
	var sphere_centre := _model.global_transform * _bounds.get_center()
	var sphere_radius := 0.5 * _bounds.size.length() * _model.global_transform.basis.get_scale().length() / sqrt(3.0) + _reach
	floats.append_array([sphere_centre.x, sphere_centre.y, sphere_centre.z, sphere_radius])
	var bytes := floats.to_byte_array()
	var tail := StreamPeerBuffer.new()
	tail.put_u32(samples)
	tail.put_u32(adaptive)
	tail.put_u32(mode)
	tail.put_u32(index)
	bytes.append_array(tail.data_array)
	return bytes


func _render_step(config_index: int, measured: bool, index: int) -> void:
	if _failed != "" or _registry == null or not _window_set.is_valid():
		return
	_collect(false)
	var config: Array = CONFIGS[config_index]
	var tag := "%s|%d" % [config[0], 1 if measured else 0]
	_rd.capture_timestamp("rt0|" + tag)
	var start := Time.get_ticks_usec()
	if not _registry.commit():
		_failed = "commit: " + _registry.error
		return
	_commit_usec.append(Time.get_ticks_usec() - start)
	_rd.capture_timestamp("rt1|" + tag)
	if int(config[1]) >= 0:
		var mode := int(config[1])
		var size := Vector2i(WINDOW, WINDOW) if mode == 0 else SCREEN
		var push := _push(mode, int(config[2]), int(config[3]), index)
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, _window_set if mode == 0 else _screen_set, 0)
		_rd.compute_list_set_push_constant(list, push, push.size())
		_rd.compute_list_dispatch(list, int(ceil(size.x / 8.0)), int(ceil(size.y / 8.0)), 1)
		_rd.compute_list_end()
	_rd.capture_timestamp("rt2|" + tag)
	if not _saved_window and measured and config[0] == "window_64_adaptive" and _out != "":
		_saved_window = true
		_save_image(_window_image, Vector2i(WINDOW, WINDOW), "window_64_adaptive.png")
	if measured and config[0] == "window_64_bounded" and not _report.has("window_bounded_coverage") and _out != "":
		_report["window_bounded_coverage"] = _coverage(_window_image, Vector2i(WINDOW, WINDOW))
		_save_image(_window_image, Vector2i(WINDOW, WINDOW), "window_64_bounded.png")
	if measured and config[0] == "through_aircraft_16_full" and not _report.has("through_aircraft_coverage"):
		_report["through_aircraft_coverage"] = _coverage(_screen_image, SCREEN)
		if _out != "":
			_save_image(_screen_image, SCREEN, "through_aircraft_16_full.png")
	if measured and config[0] == "screen_16_full" and not _report.has("screen_coverage"):
		_report["screen_coverage"] = _coverage(_screen_image, SCREEN)
		if _out != "":
			_save_image(_screen_image, SCREEN, "screen_16_full.png")


## Reads the GPU timestamps of the most recently completed frame.
func _collect(_final: bool) -> void:
	if _rd == null:
		return
	var count := _rd.get_captured_timestamps_count()
	var times := {}
	for i in count:
		var name := _rd.get_captured_timestamp_name(i)
		if name.begins_with("rt"):
			times[name] = _rd.get_captured_timestamp_gpu_time(i)
	for name: String in times:
		if not name.begins_with("rt0|"):
			continue
		var tag := name.substr(4)
		if not tag.ends_with("|1") or not times.has("rt1|" + tag) or not times.has("rt2|" + tag):
			continue
		var key := tag.substr(0, tag.length() - 2)
		var frame_id := _rd.get_captured_timestamps_frame()
		var bucket: Dictionary = _samples[key]
		if bucket.has("last_frame") and bucket.last_frame == frame_id:
			continue
		bucket["last_frame"] = frame_id
		bucket.tlas_ms.append(float(times["rt1|" + tag] - times[name]) / 1.0e6)
		bucket.gpu_ms.append(float(times["rt2|" + tag] - times["rt1|" + tag]) / 1.0e6)


func _half_to_float(data: PackedByteArray) -> PackedFloat32Array:
	var peer := StreamPeerBuffer.new()
	peer.data_array = data
	var out := PackedFloat32Array()
	out.resize(data.size() / 2)
	for i in out.size():
		out[i] = peer.get_half()
	return out


func _coverage(image: RID, size: Vector2i) -> Dictionary:
	var pixels := _half_to_float(_rd.texture_get_data(image, 0))
	var lit := 0
	var dark := 0
	var partial := 0
	for value in pixels:
		if value >= 0.999:
			lit += 1
		elif value <= 0.001:
			dark += 1
		else:
			partial += 1
	return {"pixels": size.x * size.y, "lit": lit, "umbra": dark, "penumbra": partial}


func _save_image(image: RID, size: Vector2i, file_name: String) -> void:
	var data := _rd.texture_get_data(image, 0)
	var picture := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RH, data)
	picture.convert(Image.FORMAT_L8)
	picture.save_png(_out.path_join(file_name))
	if file_name == "window_64_adaptive.png":
		_report["window_coverage"] = _coverage(image, size)


func _stats(values: Array) -> Dictionary:
	if values.is_empty():
		return {"n": 0}
	var sorted := values.duplicate()
	sorted.sort()
	return {"n": sorted.size(), "median": sorted[sorted.size() / 2], "p95": sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))],
		"min": sorted[0], "max": sorted[-1]}


func _finish() -> bool:
	for config: Array in CONFIGS:
		var bucket: Dictionary = _samples[config[0]]
		_report["configs"][config[0]] = {"mode": "window %d^2" % WINDOW if config[1] == 0 else ("screen %dx%d" % [SCREEN.x, SCREEN.y] if config[1] == 1 else ("sheet %dx%d through the aircraft" % [SCREEN.x, SCREEN.y] if config[1] == 2 else "none")),
			"samples": config[2], "adaptive": ["none", "probes", "bounds"][config[3]], "trace_gpu_ms": _stats(bucket.gpu_ms), "tlas_gpu_ms": _stats(bucket.tlas_ms)}
	var snapshot_ms := []
	for value in _snapshot_usec:
		snapshot_ms.append(value / 1000.0)
	var commit_ms := []
	for value in _commit_usec:
		commit_ms.append(value / 1000.0)
	_report["cpu"] = {"snapshot_ms": _stats(snapshot_ms), "commit_call_ms": _stats(commit_ms)}
	if _registry != null:
		_report["registry"] = _registry.describe()
	_report["failed"] = _failed
	_report["engine"] = Engine.get_version_info().string
	_report["adapter"] = RenderingServer.get_video_adapter_name()
	_report["height_m"] = _height
	_report["frames_per_config"] = _frames_per_config
	if _out != "":
		var file := FileAccess.open(_out.path_join("ledger.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t"))
			file.close()
	print("F6-RESULT ", "FAILED: " + _failed if _failed != "" else "ok", " ", JSON.stringify(_report.get("bind", {})))
	for name: String in _report["configs"]:
		print("F6-CONFIG ", name, " ", JSON.stringify(_report["configs"][name]))
	print("F6-CPU ", JSON.stringify(_report.get("cpu", {})))
	RenderingServer.call_on_render_thread(_release_gpu)
	quit(0 if _failed == "" else 1)
	return true


func _release_gpu() -> void:
	if _rd == null:
		return
	for rid: RID in [_window_set, _screen_set, _window_image, _screen_image]:
		if rid.is_valid():
			_rd.free_rid(rid)
	if _registry != null:
		_registry.release()
