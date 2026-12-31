## VQ-RTL-H4b. Inspect the Club tower at east 890, north 50 on the crossing draw.
extends "res://tests/capture_rt_pass.gd".TopView

# Keep TopView's dispatch and readback size. Each of the first 64 x 64
# threads writes one 64-byte hit instead of sixteen 4-byte IDs.
const CONTACT := """
#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform accelerationStructureEXT scene;
struct Hit { int row; int primitive; int geometry; float travel; mat3 basis; };
layout(set=0,binding=1,std430) writeonly buffer Hits { Hit hits[]; };
layout(push_constant,std430) uniform Params { vec4 centre; } pc;
void main() {
	uvec2 p = gl_GlobalInvocationID.xy;
	if (p.x >= 64u || p.y >= 64u) { return; }
	vec2 offset = (vec2(p) + 0.5 - 32.0) * (12.0 / 64.0);
	vec3 o = pc.centre.xyz + vec3(offset.x,1.25,offset.y);
	rayQueryEXT q;
	rayQueryInitializeEXT(q,scene,gl_RayFlagsOpaqueEXT,uint(pc.centre.w),o,0.001,vec3(0,-1,0),2.5);
	while (rayQueryProceedEXT(q)) {}
	Hit h = Hit(-1,-1,-1,0.0,mat3(0.0));
	if (rayQueryGetIntersectionTypeEXT(q,true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		h.row = rayQueryGetIntersectionInstanceIdEXT(q,true);
		h.primitive = rayQueryGetIntersectionPrimitiveIndexEXT(q,true);
		h.geometry = rayQueryGetIntersectionGeometryIndexEXT(q,true);
		h.travel = rayQueryGetIntersectionTEXT(q,true);
		h.basis = mat3(rayQueryGetIntersectionObjectToWorldEXT(q,true));
	}
	hits[p.y*64u+p.x] = h;
}
"""
var _samples := {}


func prepare(point: Vector3, mask := 0x05) -> void:
	centre = PackedFloat32Array([point.x,point.y,point.z,float(mask)]).to_byte_array()
	rd = RenderingServer.get_rendering_device()
	var src := RDShaderSource.new()
	src.source_compute = CONTACT
	var spirv := rd.shader_compile_spirv_from_source(src,false)
	if not spirv.compile_error_compute.is_empty():
		failure = spirv.compile_error_compute
		return
	shader = rd.shader_create_from_spirv(spirv,"H4b footing")
	if shader.is_valid():
		pipeline = rd.compute_pipeline_create(shader)
	output = rd.storage_buffer_create(64*64*64)
	if not pipeline.is_valid() or not output.is_valid():
		failure = "Cannot allocate H4b contact scan"


# The nearest row is unknown until readback. Snapshot each distinct source
# stream once, on just the selected draws, before the atlas can be reused.
func capture(kind: int, data: RenderData, status: Dictionary, key: String) -> void:
	if not failure.is_empty():
		return
	var streams: Array = status.material_probe_edges
	var attributes: Array = status.get("material_probe_attributes",[])
	var sample := {"table":PackedByteArray(),"edges":{},"streams":streams,
			"attributes":attributes,"terrain":status.get("material_probe_terrain_ready",PackedByteArray())}
	_samples[key] = sample
	if rd.buffer_get_data_async(status.material_probe_table,_store.bind(sample,"table"),0,48*streams.size()+8) != OK:
		failure = "Missing material readback"
		return
	for rid: RID in streams:
		if rid.is_valid() and not sample.edges.has(rid):
			sample.edges[rid] = PackedByteArray()
			if rd.buffer_get_data_async(rid,_store.bind(sample.edges,rid)) != OK:
				failure = "Missing edge readback"
				return
	arm(key)
	_render_callback(kind,data)


func _store(bytes: PackedByteArray, target: Dictionary, key: Variant) -> void:
	target[key] = bytes


func _vec(bytes: PackedByteArray, start: int) -> Vector3:
	return Vector3(bytes.decode_float(start),bytes.decode_float(start+4),bytes.decode_float(start+8))


func summarize(key: String, generation: int, owners: Array, require_edges: bool) -> Dictionary:
	if not frames.has(key) or frames[key].generation != generation:
		failure = "Missing current contact scan " + key
		return {}
	var sample: Dictionary = _samples[key]
	var table: PackedByteArray = sample.table
	var count: int = frames[key].instances
	if table.size() != count*48+8 or table.decode_u64(count*48) != generation or sample.streams.size() != count:
		failure = "Stale contact table " + key
		return {}
	var rows := []
	for i in count:
		var pos := i*48
		var rid: RID = sample.streams[i]
		var primitives := table.decode_u32(pos+12)
		var stride := 0
		if rid.is_valid():
			stride = 80 if not sample.attributes.is_empty() and sample.attributes[i] else 32
			if sample.edges[rid].size() < primitives*32:
				failure = "Truncated contact stream " + key
				return {}
		rows.append({"instance":table.decode_u64(pos+16),"item":table.decode_u32(pos+24),
				"surface":table.decode_u32(pos+8),"primitives":primitives,"stride":stride,
				"material":"%016x" % table.decode_u64(pos),"color":"%08x" % table.decode_u32(pos+28),
				"terrain":not sample.terrain.is_empty() and sample.terrain[i] == 1})
	var hits: PackedByteArray = frames[key].ids
	var nearest := {}
	var missing := 0
	for i in 4096:
		var pos := i*64
		var index := hits.decode_s32(pos)
		if index == -1:
			missing += 1
			continue
		var prim := hits.decode_s32(pos+4)
		if index < 0 or index >= count or prim < 0 or prim >= rows[index].primitives or hits.decode_s32(pos+8) != 0:
			failure = "Invalid contact hit " + key
			return {}
		var travel := hits.decode_float(pos+12)
		if not nearest.has(index):
			nearest[index] = {"hits":0,"min_t":travel,"max_t":travel,"normals":0,"min_abs_y":null}
		var row: Dictionary = nearest[index]
		row.hits += 1
		row.min_t = minf(row.min_t,travel)
		row.max_t = maxf(row.max_t,travel)
		var stream: RID = sample.streams[index]
		if not stream.is_valid():
			continue
		var edges: PackedByteArray = sample.edges[stream]
		var basis := Basis(_vec(hits,pos+16),_vec(hits,pos+32),_vec(hits,pos+48))
		var n := (basis*_vec(edges,prim*32)).cross(basis*_vec(edges,prim*32+16)).normalized()
		if n.is_finite() and n.is_normalized():
			if row.normals == 0:
				row.normal = [n.x,n.y,n.z]
				row.min_abs_y = absf(n.y)
			row.normals += 1
			row.min_abs_y = minf(row.min_abs_y,absf(n.y))
	if missing != 0:
		failure = "Unexpected hole at the tower " + key
	for index: int in nearest:
		var reason := check_hit(rows[index],nearest[index],owners,require_edges)
		if not reason.is_empty():
			failure = reason + " " + key
			break
	_samples.erase(key)
	return {"rows":rows,"nearest":nearest,"missing":missing,"generation":generation}


# The tower lies outside the seam grid. Check its ground binding separately
# while accepting an opaque mesh as the nearest surface if it has valid edges.
static func check_hit(row: Dictionary, hit: Dictionary, owners: Array, require_edges: bool) -> String:
	hit.candidates = []
	var ground := false
	for owner: Dictionary in owners:
		if owner.material == row.material and owner.surface == row.surface:
			hit.candidates.append(owner.path)
			ground = ground or owner.shader == "res://render/ground.gdshader"
	if hit.candidates.is_empty():
		return "Unidentified contact material"
	if (require_edges or row.stride > 0) and hit.normals != hit.hits:
		return "Missing or invalid contact normal"
	if ground and require_edges and not row.terrain:
		return "Missing current terrain binding at the tower"
	return ""


# The renderer resolves whole-instance overrides before writing the H1 key.
# Shared materials can identify more than one candidate in the patch.
static func candidates(root: Node) -> Array:
	var result := []
	var patch := AABB(Vector3(884,-1.25,-56),Vector3(12,2.5,12))
	for node: GeometryInstance3D in root.find_children("*","GeometryInstance3D",true,false):
		var mesh: Mesh
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh:
			mesh = node.multimesh.mesh
		if not mesh or not (node.global_transform * node.get_aabb()).intersects(patch):
			continue
		for surface in mesh.get_surface_count():
			var material := node.material_override
			if not material and node is MeshInstance3D:
				material = node.get_surface_override_material(surface)
			if not material:
				material = mesh.surface_get_material(surface)
			result.append({"path":str(node.get_path()),"surface":surface,
					"material":"%016x" % (material.get_rid().get_id() if material else 0),
					"resolved":material.get_class() if material else "",
					"shader":material.shader.resource_path if material is ShaderMaterial and material.shader else ""})
	return result
