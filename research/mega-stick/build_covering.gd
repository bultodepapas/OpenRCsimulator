## MGS-04/08. The exploration meshes are already in the flight datum, in metres.
## Batch the covering, timber and mechanical assemblies offline for Home and flight.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const DIR := "res://assets/aircraft/mega-stick/"
const TIMBER := ["XPL_balsa", "XPL_liteply", "XPL_spruce", "XPL_hardwood", "XPL_wood"]


func _initialize() -> void:
	for family in Catalog.variants("mega-stick"):
		if not _build(family):
			printerr("Failed to build ", family)
			quit(1)
			return
	print("Mega Stick coverings complete")
	quit()


func _build(family: String) -> bool:
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/exploration/%s.json" % family))
	var scene := load(pack.asset.path) as PackedScene
	var source := scene.instantiate() as Node3D
	var nodes := {}
	for node: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		nodes[str(node.name)] = node
	var hardware := _hardware(family, pack.parts, nodes)
	var moving := {}
	for mechanism: Dictionary in pack.mechanisms:
		if mechanism.id in ["ailerons", "flaps", "elevator", "rudder"]:
			for id: String in mechanism.parts:
				moving[id] = str(mechanism.id).trim_suffix("s")
	var skins := {}
	var struts := SurfaceTool.new()
	var frames := {}
	var pivots := {}
	var angle := float({"mega-stick-forward-sweep": -5.0, "mega-stick-aft-sweep": 7.5}.get(family, 0.0))
	_panels(skins, nodes, tan(deg_to_rad(angle)), pivots)
	_aft_fuselage(skins, nodes.v32_f_flanco_babor_asiento.position)
	for part: Dictionary in pack.parts:
		var name := str(part.id)
		var brace := name.begins_with("bip_cabana_") or name.begins_with("bip_interplano_")
		if part.system not in ["structure", "covering", "controls"] and not brace:
			continue
		var node: MeshInstance3D = nodes[part.node]
		var group := _group(part, moving)
		for slot in node.mesh.get_surface_count():
			var mat := node.mesh.surface_get_material(slot).resource_name
			var sheet := mat in ["XPL_covering", "XPL_covering_f0f0f8", "XPL_covering_e0d8b0"]
			# The low wing and biplane label the tank covers and firewall plain.
			# The swept packs have only a ply belly. Keep its timber and
			# skin the outside separately, clear of the original surface.
			if name == "fuselaje_fondo" and mat == "XPL_liteply":
				var outer := node.transform.translated(Vector3.DOWN * 0.0003)
				(skins.core as SurfaceTool).append_from(node.mesh, slot, outer)
			elif name in ["fuselaje_fondo", "mamparo_frontal_sin_perforaciones"] or name.begins_with("v32_f_v252_"):
				sheet = true
			# The rudder film has a through-cut for both horn plates. Include
			# their faces in the moving batch so solid finishes close the cut.
			if name in ["placa_horn_timon_direccion_izq", "v39_contraplaca_timon"]:
				sheet = true
			if not sheet and not brace and mat not in TIMBER:
				continue
			var bare := name.trim_prefix("bip_")
			if sheet and group == "core" and _aft_sheet(name):
				continue
			if sheet and (bare.begins_with("ala_fija_") or bare.begins_with("p26_film_") or bare.begins_with("estabilizador_")):
				continue
			if brace:
				struts.append_from(node.mesh, slot, node.transform)
				continue
			var batches := skins if sheet else frames
			if not batches.has(group):
				batches[group] = SurfaceTool.new()
			(batches[group] as SurfaceTool).append_from(node.mesh, slot, node.transform)
	source.free()
	for batch: SurfaceTool in hardware.values(): batch.index()
	if hardware.size() != 4 or not _save(family, "hardware", hardware): return false
	return _save(family, "film", skins, pivots, struts) and _save(family, "frame", frames)


## MGS-17. Keep the socket, cross pin, actuator and service plate square to
## the wing. The fixed flight leg leaves the plate vertically, then bends
## forward to the existing contact. Everything below the guide moves rigidly.
func _leg(nodes: Dictionary, side: String, axle: Vector3) -> Dictionary:
	var pin: Vector3 = nodes["r168_pasador_pasante_" + side].position
	var tire: Vector3 = nodes["r168_neumatico_radial_" + side].position
	var socket: MeshInstance3D = nodes["r168_trunnion_boca_de_pata_" + side]
	var mouth := socket.position.y + socket.get_aabb().position.y
	var knee := pin + Vector3.DOWN * 0.016
	var from := tire - pin
	var to := axle - knee
	from.x = 0.0
	to.x = 0.0
	var extension := sqrt(to.length_squared() - from.z * from.z) + from.y
	var angle := (from + Vector3.DOWN * extension).signed_angle_to(to, Vector3.RIGHT)
	var rotation := Basis(Vector3.RIGHT, angle)
	var bend := Transform3D(rotation, knee - rotation * pin)
	var leg := bend.translated_local(Vector3.DOWN * extension)
	var error := (leg * tire - axle).length()
	var cover: MeshInstance3D = nodes["v176_tapa_fija_de_servicio_sobre_el_pivote_" + side]
	var cover_bottom := cover.position.y + cover.get_aabb().position.y
	if not is_finite(error) or error > 0.0005 or angle <= 0 or knee.y + 0.0045 >= cover_bottom:
		printerr("Invalid deployed geometry for ", side)
		return {}
	print(side, " rake ", rad_to_deg(angle), " deg, axle error (mm) ", 1000.0 * error)
	return {pose = leg, pin = pin, mouth = mouth, angle = angle, knee = knee}


## Flight-only fixed 5.56 mm shank. The two tangents meet 16 mm below the
## pivot. Start the bend 4.5 mm before that intersection, clear of the cover.
## Its lower end enters the guide by the same 16 mm as the deployed model.
func _shank(batch: SurfaceTool, leg: Dictionary, color: Color) -> void:
	const SEGMENTS := 20
	const TANGENT := 0.0045
	var knee: Vector3 = leg.knee
	var start := knee + Vector3.UP * TANGENT
	var radius := TANGENT / tan(leg.angle * 0.5)
	var rings := [Transform3D(Basis.IDENTITY, Vector3(knee.x, leg.mouth, knee.z))]
	for i in 9:
		var turn := Basis(Vector3.RIGHT, leg.angle * i / 8.0)
		rings.append(Transform3D(turn, start + (turn.z - Vector3.BACK) * radius))
	var pose: Transform3D = leg.pose
	rings.append(Transform3D(pose.basis, pose * (leg.pin + Vector3.DOWN * 0.124)))
	for i in range(1, rings.size()):
		for j in SEGMENTS:
			for corner: int in [0, 2, 1, 1, 2, 3]:
				var phi := TAU * (j + (corner & 1)) / SEGMENTS
				var ring: Transform3D = rings[i - 1 + (corner >> 1)]
				var normal := ring.basis * Vector3(cos(phi), 0.0, sin(phi))
				batch.set_color(color)
				batch.set_normal(normal)
				batch.add_vertex(ring.origin + normal * 0.00278)


func _hardware(family: String, parts: Array, nodes: Dictionary) -> Dictionary:
	var batches := {}
	var rig := (load(DIR + family + ".glb") as PackedScene).instantiate()
	var legs := {}
	for side: String in ["babor", "estribor"]:
		if not nodes.has("r168_pasador_pasante_" + side): continue
		var key := "wheel_right_axle" if side == "babor" else "wheel_left_axle"
		var axle := rig.find_child(key, true, false) as Node3D
		legs[side] = _leg(nodes, side, axle.position)
		if legs[side].is_empty():
			rig.free()
			return {}
	rig.free()
	for part: Dictionary in parts:
		if part.system not in ["engine", "gear"]: continue
		var id := str(part.id)
		if part.system == "gear" and "cola" in id: continue # the separate steering rig stays in the flight GLB
		var node: MeshInstance3D = nodes[id]
		var group := str(part.system)
		var pose := node.transform
		if id.begins_with("rueda_principal_") or id.begins_with("mgs_casquillo_de_rueda_") \
				or id.begins_with("r168_neumatico_radial_") or id.begins_with("r168_rin_torneado_"):
			group = "wheel_left" if node.position.x < 0 else "wheel_right"
		if not batches.has(group):
			var batch := SurfaceTool.new()
			batch.begin(Mesh.PRIMITIVE_TRIANGLES)
			batches[group] = batch
		if part.get("gear_slide", false) or id.begins_with("mgs_tubo_interior_"):
			var leg: Dictionary = legs["babor" if node.position.x > 0 else "estribor"]
			if id.begins_with("mgs_tubo_interior_"):
				var metal := node.mesh.surface_get_material(0) as StandardMaterial3D
				_shank(batches[group], leg, metal.albedo_color.srgb_to_linear())
				continue
			pose = leg.pose * pose
		_append_part(batches[group], node, pose)
	return batches


## One surface per existing carrier. Vertex colors retain the contrast between
## the aluminium case, black leads, plug boots and bronze fittings.
func _append_part(batch: SurfaceTool, node: MeshInstance3D, pose: Transform3D) -> void:
	for slot in node.mesh.get_surface_count():
		var arrays := node.mesh.surface_get_arrays(slot)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var material := node.mesh.surface_get_material(slot) as StandardMaterial3D
		var color := material.albedo_color.srgb_to_linear()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in indices:
			var p := vertices[i]
			batch.set_color(color)
			batch.set_normal(pose.basis * normals[i])
			batch.add_vertex(pose * p)


func _aft_sheet(id: String) -> bool:
	return id.begins_with("v32_f_flanco_") or id in ["v32_f_techo_translucido", "v32_f_fondo_anterior"] \
		or id.begins_with("v258_film_retorno_") or id.begins_with("v237_film_inferior_") \
		or id.begins_with("v243_film_de_retorno_") or id.begins_with("v211_film_de_canto_") \
		or id.begins_with("v224_film_superior_asiento_")


## Decimation leaves holes in both flanks and reduces the belly to one triangle.
## The six packs share a tapered box behind the wing. Locate the deck break
## from the tail seat, which moves with the wing installation and sweep.
func _aft_fuselage(skins: Dictionary, seat: Vector3) -> void:
	var deck := Vector3(0, seat.y + 0.0616, seat.z - 0.5738)
	# The seat lies below the wing datum on the high and extended wings.
	var low_wing := seat.y > 0.0
	# Distance aft, half beam and belly depth in metres, measured over the
	# timber and edge returns. Leave clearance for the low wing's trailing edge.
	var stations := [
		Vector3(0, 0.0708, 0.124 if low_wing else 0.147),
		Vector3(0.033, 0.0685, 0.124 if low_wing else 0.144),
		Vector3(0.055, 0.0668, 0.1395 if low_wing else 0.142),
		Vector3(0.421, 0.039, 0.105),
		Vector3(0.489, 0.035, 0.099),
		Vector3(0.675, 0.0267, 0.082),
		Vector3(0.735, 0.0132, 0.0765),
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in stations.size():
		var s: Vector3 = stations[i]
		var top := 0.0008 - 0.073 * s.x
		for corner: Vector2 in [Vector2(-s.y, top), Vector2(s.y, top), Vector2(s.y, -s.z), Vector2(-s.y, -s.z)]:
			st.add_vertex(deck + Vector3(corner.x, corner.y, s.x))
		if i == 0: continue
		for j in 4:
			var a := (i - 1) * 4 + j
			var b := (i - 1) * 4 + (j + 1) % 4
			for index: int in [a, b, a+4, b, b+4, a+4]: st.add_index(index)
	# The front joins the existing fuselage. Close only the tail post.
	var post := (stations.size() - 1) * 4
	for index: int in [0, 1, 2, 0, 2, 3]: st.add_index(post + index)
	st.generate_normals()
	skins.core = SurfaceTool.new()
	(skins.core as SurfaceTool).append_from(st.commit(), 0, Transform3D.IDENTITY)


## The decimated broad panels sometimes lose half a face or fold across a bay.
## These wings are constant-chord. Recover the section from the full-chord tip
## film in the unswept frame, then stretch it between the measured bay ends.
func _loft(skins: Dictionary, group: String, node: MeshInstance3D, slope: float,
		left: float, right: float, start: float, end: float) -> void:
	var cloud := PackedVector2Array()
	for point: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var v := node.transform * point
		cloud.append(Vector2(v.z - slope * v.x, v.y))
	var profile := Geometry2D.convex_hull(cloud)
	profile.resize(profile.size() - 1)
	for cut: float in [start, end]:
		var clipped := PackedVector2Array()
		for i in profile.size():
			var a := profile[i - 1]
			var b := profile[i]
			if (a.x < cut) != (b.x < cut):
				clipped.append(a.lerp(b, (cut - a.x) / (b.x - a.x)))
			if (b.x >= cut) == (cut == start): clipped.append(b)
		profile = clipped
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	for x: float in [left, right]:
		for p in profile:
			st.add_vertex(Vector3(x, p.y, p.x + x * slope))
	for i in n:
		var j := (i + 1) % n
		for index: int in [i, j, i+n, j, j+n, i+n]: st.add_index(index)
		if i > 0 and i < n-1:
			for index: int in [0, j, i, n, n+i, n+j]: st.add_index(index)
	st.generate_normals()
	if not skins.has(group): skins[group] = SurfaceTool.new()
	(skins[group] as SurfaceTool).append_from(st.commit(), 0, Transform3D.IDENTITY)


func _panels(skins: Dictionary, nodes: Dictionary, slope: float, pivots: Dictionary) -> void:
	for side: String in ["left", "right"]:
		var suffix := "_der" if side == "left" else "_izq"
		var sign_x := -1.0 if side == "left" else 1.0
		var sweep := slope * sign_x
		for prefix: String in ["", "bip_"]:
			if not nodes.has(prefix + "ala_fija" + suffix): continue
			var upper := not prefix.is_empty()
			var wing := "wing_upper" if upper else "wing_" + side
			var tip: MeshInstance3D = nodes[prefix + "p26_film_superior_fijo" + suffix]
			var tip_x := tip.position.x + sign_x * tip.get_aabb().size.x * 0.5
			var outer: MeshInstance3D = nodes[prefix + "p25_film_superior_aleron" + suffix]
			var end := outer.position.x + sign_x * outer.get_aabb().size.x * 0.5
			var front := INF
			var panel: MeshInstance3D = nodes[prefix + "aleron" + suffix]
			for v: Vector3 in panel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var point := panel.transform * v
				front = minf(front, point.z - point.x * sweep)
			_loft(skins, wing, tip, sweep, minf(0, end), maxf(0, end), -INF, front - 0.001)
			_loft(skins, wing, tip, sweep, minf(end, tip_x), maxf(end, tip_x), -INF, INF)
			if sweep != 0.0 and not upper:
				# The source pivot stays spanwise on both swept masters. Rotate the
				# visual about the actual leading edge. Flaps are positive down.
				for role: String in ["aileron", "flap"]:
					var axis := Vector3(1, 0, sweep).normalized()
					if role == "aileron": axis = -axis
					pivots[role + "_" + side] = Transform3D(Basis(axis, Vector3.UP, axis.cross(Vector3.UP)), Vector3(0, 0, front))
	var stab: MeshInstance3D = nodes["estabilizador_der"]
	var reach := absf(stab.position.x) + stab.get_aabb().size.x * 0.5
	_loft(skins, "horizontal_tail", stab, 0.0, -reach, reach, -INF, INF)


func _group(part: Dictionary, moving: Dictionary) -> String:
	var name := str(part.id)
	var upper := name.begins_with("bip_")
	var bare := name.trim_prefix("bip_")
	var role: String = moving.get(bare, "")
	# Some ribs and perimeter strips have no independent animation track in the pack.
	if bare.begins_with("costilla_") or bare.begins_with("liston_") or bare.begins_with("p25_"):
		if "_aleron_" in bare: role = "aileron"
		if "_flap_" in bare: role = "flap"
	if role in ["aileron", "flap"]:
		return role + ("_upper" if upper else "") + ("_left" if part.seat[0] < 0 else "_right")
	if not role.is_empty(): return role
	return "wing_upper" if upper else str(part.assembly)


func _save(family: String, kind: String, batches: Dictionary, pivots: Dictionary = {}, struts: SurfaceTool = null) -> bool:
	var path := DIR + family + "-" + kind + ".res"
	var library := MeshLibrary.new()
	var triangles := 0
	var check := "--check" in OS.get_cmdline_user_args()
	var existing := load(path) as MeshLibrary if check else null
	if check:
		if existing == null or existing.get_meta("pivots", {}) != pivots: return false
	elif not pivots.is_empty():
		library.set_meta("pivots", pivots)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([family, kind, pivots]))
	var id := 0
	for group: String in batches:
		var st: SurfaceTool = batches[group]
		var mesh := st.commit()
		# Keep the braces on the same crash section, with an opaque surface
		# so the native and projected shadows both retain them under clear film.
		if group == "wing_upper" and struts != null:
			struts.commit(mesh)
			if mesh.get_surface_count() != 2: return false
		if check:
			if existing == null or existing.get_item_name(id) != group \
					or existing.get_item_mesh(id).get_surface_count() != mesh.get_surface_count():
				printerr("Stale ", path, " ", group)
				return false
		else:
			library.create_item(id)
			library.set_item_name(id, group)
			library.set_item_mesh(id, mesh)
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			digest.update(var_to_bytes([group, arrays]))
			triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			if check and existing.get_item_mesh(id).surface_get_arrays(surface) != arrays:
				printerr("Stale ", path, " ", group, " surface ", surface)
				return false
		id += 1
	print(family, " ", kind, ": ", id, " batches, ", triangles, " triangles")
	var identity := digest.finish().hex_encode()
	if check:
		return existing.get_item_list().size() == id and existing.get_meta("geometry_sha256", "") == identity
	library.set_meta("geometry_sha256", identity)
	library.set_meta("rig", "mega-stick-v1/" + family + "/" + kind)
	return ResourceSaver.save(library, path, ResourceSaver.FLAG_COMPRESS) == OK
