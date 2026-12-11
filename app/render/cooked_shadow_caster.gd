## Bind offline position/index meshes to exact, already-filtered triangle streams in carrier space.
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")
const STIK := "jensen-das-ugly-stik-60"
const FPV5 := "openrc-fpv5-x1"


static func stock_id(model: Node3D, context: Dictionary) -> String:
	if not is_instance_valid(model) or not is_same(context.get("stock_session"), true):
		return ""
	if context.get("stock_vehicle_id", "") == FPV5:
		return FPV5
	if model.get_meta("aircraft_id", "") == STIK and not model.has_meta("skin_base_sha256"):
		return STIK
	return ""


static func collect(model: Node3D, vehicle_id: String) -> Dictionary:
	var path := "res://assets/shadows/%s.res" % vehicle_id
	if vehicle_id not in [STIK, FPV5] or not ResourceLoader.exists(path):
		return Projected.collect(model)
	var pack := load(path) as Resource
	if pack == null or not pack.has_meta("casters") or not pack.get_meta("casters") is Dictionary:
		return Projected.collect(model)
	return Projected.collect(model, -INF, _lookup.bind(pack.get_meta("casters")))


static func _lookup(vertices: PackedVector3Array, casters: Dictionary) -> ArrayMesh:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(vertices.to_byte_array())
	var mesh := casters.get(hash.finish().hex_encode()) as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 1 or mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return null
	var indices := mesh.surface_get_array_index_len(0)
	if indices < 3 or indices % 3 != 0 or indices > vertices.size():
		return null
	if not mesh.has_meta("source_bounds"):
		return null
	var bounds: Variant = mesh.get_meta("source_bounds")
	if not bounds is AABB or not (bounds as AABB).is_finite() or bounds.size != bounds.size.abs():
		return null
	return mesh
