## Research observer embedded into the frozen numeric startup driver by prepare_probe.py.
extends RefCounted

const FieldSession := preload("res://sim/flight_session.gd")
const FIELD_WHEEL_SHA := "2b9c5d3ed71af81c29e92168d6953341459b0268e6f56ae6a65c32778857bcc0"
const FIELD_AIRFRAME_SHA := "c1aae85f154158c494e797fd70bffb73d0e7a156139de3dfd36789c986ca9458"
const FIELD_NATIVE_SHA := "e5ddb4416bf299990b243bfc607777fe9f60cdae7ced3d2ecca53e2669d04b33"


static func field_digest(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK or context.update(bytes) != OK:
		return ""
	return context.finish().hex_encode()


static func field_witness(session: Node, field: Dictionary, previous_id: int, folder: String) -> Dictionary:
	var helper: Object = session.get("_native_stage")
	if not is_instance_valid(helper) or helper.get_instance_id() == previous_id:
		return {ok = false, error = "field did not replace the prior native helper"}
	var native: Object = helper.get("_native")
	var identity: Dictionary = session.stage_backend_identity()
	if not is_instance_valid(native) or not helper.is_installed() or not helper.owns_stage(session) \
			or session.sim.model.stage.get_object() != native or not native.has_method("tick_stats") \
			or identity.get("backend") != "native" or identity.get("binary_sha256") != FIELD_NATIVE_SHA:
		return {ok = false, error = "field lost the qualified bound owner"}
	var stored: Dictionary = session.get("_runway_field")
	var wheel: PackedFloat64Array = session.ground_surfaces
	var airframe: PackedFloat64Array = session.airframe_surfaces
	var registry: Dictionary = session.environment.get("_ground_support")
	var hull: Dictionary = session.get("_hull_contact")
	var points: Variant = hull.get("points")
	var hull_surfaces: Variant = hull.get("surfaces")
	var stock_points: PackedFloat64Array = session.aircraft.model.crash_hull
	if not points is PackedFloat64Array or not hull_surfaces is PackedFloat64Array \
			or stock_points.is_empty() or stock_points.size() % 3 != 0 or points.to_byte_array() != stock_points.to_byte_array() \
			or hull_surfaces.to_byte_array() != airframe.to_byte_array():
		return {ok = false, error = "post-field hull geometry or friction table differs from its active source"}
	if not session.get("_field_installed") or session.ground_field_id != field.id or session.sim.tick != 0 \
			or not str(session.surface_error).is_empty() or not str(session.field_update_error).is_empty() \
			or not str(session.stage_backend_error).is_empty() or not registry.get("ok", false) or hull.is_empty() \
			or var_to_bytes(stored) != var_to_bytes(field) or is_same(field, stored) or is_same(field.surfaces, stored.surfaces) \
			or registry.get("surfaces") != wheel or str(registry.get("identity", "")).length() != 64:
		return {ok = false, error = "installed field, provenance, detached copy, hull or error state differs"}
	var rows: Array = registry.get("regions", [])
	var region_ids: Array = []
	var materials: Array = []
	for item: Dictionary in rows:
		region_ids.append(item.get("region_id"))
		materials.append(item.get("material_id"))
	if region_ids != ["field:runway", "field:helicopter-pad-surface", "field:rough", "__outside__"] \
			or materials != ["maintained_turf", "mown_grass", "long_grass", "long_grass"] \
			or wheel.size() != 24 or airframe.size() != 20 \
			or field_digest(wheel.to_byte_array()) != FIELD_WHEEL_SHA or field_digest(airframe.to_byte_array()) != FIELD_AIRFRAME_SHA:
		return {ok = false, error = "stock wheel, airframe or registry semantic witness changed"}
	var bytes := var_to_bytes([session.ground_field_id, stored, wheel, airframe, registry, hull, identity])
	var path := folder.path_join("field.bin")
	if not FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			return {ok = false, error = "cannot open field byte witness"}
		file.store_buffer(bytes)
		var write_ok := file.get_error() == OK
		file.close()
		if not write_ok:
			return {ok = false, error = "cannot write field byte witness"}
	if bytes.is_empty() or FileAccess.get_file_as_bytes(path) != bytes:
		return {ok = false, error = "post-field bytes differ from another entry"}
	return {ok = true, sha256 = field_digest(bytes), bytes = bytes.size(), registry_identity = registry.identity,
		region_ids = region_ids, materials = materials, wheel_sha256 = FIELD_WHEEL_SHA, airframe_sha256 = FIELD_AIRFRAME_SHA,
		hull_points_sha256 = field_digest(stock_points.to_byte_array()), hull_points_values = stock_points.size(),
		hull_surface_sha256 = field_digest(hull_surfaces.to_byte_array()),
		bound_identity = identity, replaced_owner = true, detached_field = true, tick = session.sim.tick}


static func observe_field(session: Node, field: Dictionary, entry: String, block: int, output: String, arm: String) -> Dictionary:
	if arm not in ["plain", "debug", "profile"] or entry not in ["cold", "warm"]:
		return {ok = false, error = "unexpected field experiment arm or entry"}
	var available := EngineDebugger.has_profiler(&"scripts")
	if available != (arm != "plain") or EngineDebugger.is_profiling(&"scripts"):
		return {ok = false, error = "unexpected debugger or initially active profiler"}
	var trim: Dictionary = FieldSession.launch_trim_cache_stats()
	if session.staged_setup_pending() or not session.staged_setup_completed() or FieldSession.menu_trim_busy() \
			or bool(trim.get("staged_worker_active", true)) or str(trim.get("managed_owner", "missing")) != "" \
			or not is_instance_valid(session.get("_native_stage")) or session.sim.tick != 0:
		return {ok = false, error = "field window lacks a settled, native tick-zero session"}
	# Do not retain the old RefCounted through the setter or change its lifetime.
	var before_id: int = session.get("_native_stage").get_instance_id()
	var capture := arm == "profile" and entry == "warm"
	var marker := " block=%d entry=%s" % [block, entry]
	var armed := false
	var before_control := Time.get_ticks_usec()
	if capture:
		print("OPENRC_FIELD_PROFILE_BEGIN" + marker)
		EngineDebugger.profiler_enable(&"scripts", true)
		armed = EngineDebugger.is_profiling(&"scripts")
	# This same already-entered GDScript function enables and disables profiling. Nothing yields or returns while active.
	var field_start := Time.get_ticks_usec()
	var accepted: bool = session.set_field(field)
	var field_end := Time.get_ticks_usec()
	if capture:
		EngineDebugger.profiler_enable(&"scripts", false)
		print("OPENRC_FIELD_PROFILE_END" + marker)
	var after_control := Time.get_ticks_usec()
	if not accepted or capture != armed or EngineDebugger.is_profiling(&"scripts"):
		return {ok = false, error = "public setter or profiler lifecycle refused"}
	var witness := field_witness(session, field, before_id, output.get_base_dir())
	if not witness.get("ok", false):
		return witness
	return {ok = true, arm = arm, debugger_available = available, capture = capture, worker_drained = true,
		public_call_us = field_end - field_start, activation_us = field_start - before_control,
		deactivation_us = after_control - field_end, charged_window_us = after_control - before_control,
		witness = witness}
