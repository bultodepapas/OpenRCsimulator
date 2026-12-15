extends SceneTree

## Compare an accepted pair of states, never supply a pose to the producer.
const Aircraft := preload("res://physics/aircraft_data.gd")
const Scenarios := preload("res://sim/scenarios.gd")
const Field := preload("res://data/field_loader.gd")
const GroundSurfaces := preload("res://physics/ground_surfaces.gd")
const Linkages := preload("res://aircraft/ugly_stik_controls.gd")
const Snapshot := preload("res://physics/impact_snapshot.gd")
const Effective := preload("res://physics/effective_mass.gd")
const Hull := preload("res://physics/hull_contact.gd")
const M := preload("res://physics/math3d.gd")
const Severity := preload("res://render/crash/severity.gd")
const Director := preload("res://render/crash/director.gd")
const Frames := preload("res://render/frames.gd")
const Model := preload("res://aircraft/ugly_stik_model.gd")
const Wreck := preload("res://render/crash/wreck.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var data := Aircraft.load_file(Scenarios.AIRCRAFT)
	var club := Field.load_from()
	var moving := args.size() == 5 and args[4] == "motion"
	if (args.size() != 4 and not moving) or not data.ok or not club.ok \
			or not await _compare(data.model, club.field, args[0], args[1], args[2], args[3], moving):
		quit(1)
		return
	quit()


func _compare(m: Dictionary, field: Dictionary, log_path: String, wire_path: String, receipt_path: String, bounds_path: String, moving: bool) -> bool:
	var line := ""
	for row in FileAccess.get_file_as_string(log_path).split("\n"):
		if row.begins_with("STIKSTATE1 ") and row.split(" ")[3] in ["4", "5"]:
			line = row
			break
	var packets := PackedStringArray()
	for row in FileAccess.get_file_as_string(wire_path).split("\n"):
		if row.begins_with("STIKD") or row.begins_with("STIKV"):
			packets.append(row)
	if line.is_empty() or packets.size() not in [1, 43]:
		return false
	var fields := line.split(" ")
	var wire := packets[0].split(" ")
	if fields.size() != 8 or fields[7].length() != 896 or wire.size() not in [10, 11] or not wire[9].begins_with("@"):
		return false
	var displayed := wire[0] in ["STIKD7", "STIKD8", "STIKD9"]
	if displayed != (wire.size() == 11):
		return false
	var club := wire[0] in ["STIKD6", "STIKD9"]
	if (not displayed and wire[0] not in ["STIKD4", "STIKD5", "STIKD6"]) or fields[1] != wire[4] or fields[2] != wire[5] or wire[6] != "step":
		return false
	var buffer := StreamPeerBuffer.new()
	buffer.big_endian = true
	buffer.data_array = fields[7].hex_decode()
	var previous := PackedFloat64Array()
	var s := PackedFloat64Array()
	for i in 13:
		previous.append(buffer.get_double())
	for i in 13:
		s.append(buffer.get_double())
	var tick := int(fields[2])
	var hit
	var rule := 0
	if fields[3] == "5":
		var surfaces := PackedFloat64Array()
		if club:
			var table := GroundSurfaces.load_table(GroundSurfaces.DEFAULT_PATH)
			var built := GroundSurfaces.build(table.table, field) if table.ok else table
			if not built.ok:
				return false
			surfaces = built.rects
		hit = Snapshot.gear_limit(s, tick, m.landing_gear, surfaces)
	elif wire[0] in ["STIKD4", "STIKD7"]:
		hit = Snapshot.hull_contact(s, tick, m.crash_hull, previous)
	else:
		var prepared := Hull.prepare(m.crash_hull, m.mass_kg, m.inertia, {}, PackedFloat64Array(), m.get("crash_tolerance", {}))
		var guard := Hull.terminal(previous, s, prepared)
		rule = 2 if guard.rule == "depth" else 1
		hit = Snapshot.hull_point(s, tick, m.crash_hull, guard.index, previous, guard.rule)
	if hit == null or hit.point_index < 0 or hit.point_index != int(fields[4]):
		return false
	var q := s.slice(6, 10)
	var cg := M.q_rotate(q, s.slice(3, 6))
	var v: PackedFloat64Array = hit.velocity_ned if hit.has_kinematics else cg
	var point: PackedFloat64Array = hit.point_ned if hit.has_kinematics else s.slice(0, 3)
	var crossing := 0
	if hit.crossing != null and hit.crossing.available:
		crossing = hit.crossing.point_index + 1
		point = hit.crossing.point_ned
	var surface := Director.surface_at(field, point[0], point[1])
	var named := Director.component_for(hit.trigger, hit.point_index, hit.body_point, m.crash_hull_components, m.reference.b, m.reference.c)
	var effective := Effective.at_point(q, hit.body_point, PackedFloat64Array([0,0,-1]), m.mass_kg, m.inertia)
	var normal := maxf(0, v[2])
	var slide := sqrt(maxf(0, M.dot(v, v) - v[2]*v[2]))
	var report := Severity.estimate(m.mass_kg, normal, slide, rad_to_deg(atan2(normal, slide)),
		surface, named.component, effective, 1.0, cg[2])
	if not report.valid:
		return false
	if rule:
		report["class"] = maxi(2, report["class"])
	var code := int(wire[7])
	buffer.data_array = Marshalls.base64_to_raw(wire[9].substr(1))
	var offset := 1 if displayed else 0
	if buffer.get_size() != (288 if club else 272) - 8*offset:
		return false
	# Main._current_pose chooses the first crossing when available. The
	# director still rotates velocity and spin with the detected attitude.
	var position := s.slice(0, 3)
	var attitude := q
	var fraction := 1.0
	var phase := 0.0
	if displayed:
		if crossing:
			position = hit.crossing.position_ned
			attitude = hit.crossing.attitude
			fraction = hit.crossing.fraction
		for expected in [s.slice(0, 3), q, position, attitude, PackedFloat64Array([fraction])]:
			for value: float in expected:
				var received := buffer.get_double()
				if not is_finite(received) or absf(received-value) > 1e-10:
					printerr("Display mismatch ", received, " expected ", value)
					return false
		phase = buffer.get_double()
		if not is_finite(phase) or phase < 0.0 or phase >= TAU:
			return false
		print("Crossing fraction=", fraction, " displacement_m=", Vector3(position[0]-s[0], position[1]-s[1], position[2]-s[2]).length())
	if fields[3] == "5":
		buffer.seek(8*(20-offset+hit.point_index))
		if not hit.has_compression or absf(buffer.get_double()-hit.compression_m) > 1e-10:
			return false
	buffer.seek(buffer.get_size()-32)
	var error := maxf(absf(buffer.get_double()-point[0]), absf(buffer.get_double()-point[1]))
	var mass := buffer.get_double()
	var energy := buffer.get_double()
	if mass != m.mass_kg or not is_finite(energy) or absf(energy-report.normal_energy_j)>1e-9:
		printerr("Invalid mass or energy ", mass, " ", energy, " expected ", report.normal_energy_j)
		return false
	if not is_finite(error) or error > 1e-10 or (code&31) != hit.point_index + (26 if fields[3]=="5" else 0) \
			or ((code>>7)&7) != report["class"] or ((code>>10)&31) != crossing \
			or ((code>>15)&3) != ["rough","runway","mown"].find(surface) or code>>17 != rule:
		printerr("Contact mismatch ", code, " ", report, " error=", error, " crossing=", crossing)
		return false
	var visual: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/aircraft_models/jensen-das-ugly-stik-60.json"))
	var center := Vector3(m.cg_le[1], visual.datum.model_y_thrust + m.cg_le[2], visual.datum.model_z_le + m.cg_le[0])
	var pose := Frames.root_transform(Frames.quat_to_render(attitude), Vector3(0, -position[2], 0), center)
	var model := Model.build()
	Linkages.set_throttle(model.controls, 0.5)
	var plane: Node3D = model.root
	root.add_child(plane)
	var wreck := Wreck.new()
	root.add_child(wreck)
	wreck.set_process(false)
	if not wreck.prepare(plane):
		return false
	# Challenge the stock twin with a moving source after preparation.
	# Only premium installations opt into copying live transforms.
	var prepared := []
	if displayed:
		if not wreck._pose_sources.is_empty():
			return false
		for part: Node3D in [model.propeller, model.hinges.elevator, model.gear.steering, model.gear.left]:
			var twin := wreck._twin.get_node(plane.get_path_to(part)) as Node3D
			prepared.append([twin, pose.basis * twin.global_basis])
		model.propeller.rotation.z = phase
		model.hinges.elevator.rotate_x(0.17)
		model.gear.steering.rotate_y(-0.21)
		model.gear.left.rotate_x(0.38)
	report.contact_point_world = Vector3(point[1]-position[1], 0.025, position[0]-point[0])
	report.prop_broken = int(fields[5]) != 0
	report.mass_kg = m.mass_kg
	report.cg_model = center
	var stock: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Scenarios.AIRCRAFT))
	var datum := Vector2(visual.datum.model_z_le, visual.datum.model_y_thrust)
	report.inventory_boxes = []
	for item: Dictionary in stock.inventory:
		report.inventory_boxes.append(Director.inventory_box(item, datum))
	# Bracket equal phases. Each later physics_frame observes one
	# completed solver step since the preceding signal.
	if moving:
		await physics_frame
	wreck.start(pose, Frames.ned_to_render(Array(cg)), Frames.ned_to_render(Array(M.q_rotate(q,s.slice(10,13)))), report)
	for pair in prepared:
		if not pair[0].global_basis.is_equal_approx(pair[1]):
			printerr("Prepared articulation changed ", pair[0].name)
			return false
	var matched := await _releases(wreck, packets, receipt_path, bounds_path, report["class"], crossing-1, moving)
	wreck.free()
	plane.free()
	if matched:
		print("OBSERVED motion " if moving else "PASS contact ", named.component, " C", report["class"], " ", surface, " point=", hit.point_index,
			" crossing=", crossing-1, " samples=", packets.size(), " error_m=", error)
	return matched


## The launch control runs synchronously. Motion samples two solver ticks per release interval.
func _releases(wreck, packets: PackedStringArray, receipt_path: String, bounds_path: String, level: int, crossing: int, moving: bool) -> bool:
	var wire := packets[0].split(" ")
	var key := " input=%s run=%s branch=%s operation=%s tick=%s " % [wire[1], wire[2], wire[3], wire[4], wire[5]]
	var draws := PackedStringArray()
	for row in FileAccess.get_file_as_string(receipt_path).split("\n"):
		if (row.begins_with("verified=") or (moving and row.begins_with("rendered="))) and row.contains(key):
			if wire[0] in ["STIKD7", "STIKD8", "STIKD9"] and not row.contains(" articulation=prepared"):
				return false
			draws.append(row)
	var samples := FileAccess.get_file_as_string(bounds_path).split("verified=", false)
	if draws.size() != packets.size() or samples.size() != packets.size():
		return false
	var scheduled := 0
	for i in range(1, wreck._groups.size()):
		if wreck._groups[i].detached:
			scheduled |= 1<<i
	if moving and (packets.size() != 43 or Engine.physics_ticks_per_second != 240):
		return false
	var owners := {}
	if moving:
		# Four contacts with another box can fill the stock report and
		# hide the ground hit. Reserve four per pair plus a spare slot.
		owners[wreck._ground.get_rid()] = wreck._groups.size()
		for i in wreck._groups.size():
			var body: RigidBody3D = wreck._bodies[i]
			owners[body.get_rid()] = i
			body.max_contacts_reported = 4 * wreck._groups.size() + 1
	var metrics := {"samples": 0, "core_m": 0.0, "max_m": 0.0, "sum_m": 0.0, "max_deg": 0.0,
		"max_mps": 0.0, "max_rad_s": 0.0, "different_body_ticks": 0,
		"app_ground": 0, "native_ground": 0, "app_pair": 0, "native_pair": 0}
	var start_tick := Engine.get_physics_frames()
	var active := 0
	for frame in packets.size():
		var contacts := ContactWindow.new(active, wreck._groups.size())
		if frame > 0:
			if packets[frame] != packets[0].replace("STIKD", "STIKV").replace(" step ", " s%d " % frame):
				return false
			if moving:
				for tick in 2:
					await physics_frame
					if Engine.get_physics_frames() != start_tick+2*(frame-1)+tick+1:
						return false
					if not contacts.observe(wreck, owners, tick, metrics):
						return false
			elif frame == 3:
				wreck.set_paused(true)
				wreck._process(1.0)
				wreck.set_paused(false)
			wreck._process(1.0 / 120.0)
		var released := 0
		for i in range(1, wreck._groups.size()):
			if wreck._bodies[i].visible:
				released |= 1<<i
		var masks := " severity=C%d crossing=%d scheduled=%d released=%d visual_frame=%d" % [level, crossing, scheduled, released, frame]
		if not (draws[frame] + " ").contains(masks + " ") or not _placed(wreck, samples[frame], key, masks, metrics if moving else {}, frame, contacts):
			printerr("Release mismatch ", key, masks)
			return false
		active = released | 1
	if moving:
		print("Motion observations ", metrics, " mean_m=", metrics.sum_m/metrics.samples)
	return true


## Only bodies active before the release can have participated in these two ticks.
class ContactWindow:
	var active: int
	var plane: int
	var app := {}
	var native := {}

	func _init(previous: int, count: int) -> void:
		active = previous
		plane = 1<<count

	func observe(wreck, owners: Dictionary, tick: int, metrics: Dictionary) -> bool:
		for i in wreck._groups.size():
			if not (active & (1<<i)):
				continue
			var body: RigidBody3D = wreck._bodies[i]
			var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
			if state == null or state.get_contact_count() >= body.max_contacts_reported:
				printerr("Missing or saturated contact report ", i)
				return false
			if tick == 0:
				app[i] = [0, 0]
			for j in state.get_contact_count():
				var partner: int = owners.get(state.get_contact_collider(j), -1)
				if partner == wreck._groups.size():
					metrics.app_ground |= 1<<i
				elif partner < 0 or partner == i or not (active & (1<<partner)):
					return false
				else:
					metrics.app_pair |= 1<<i
				app[i][tick] |= 1<<partner
		return true

	func read_probe(fields: PackedStringArray, i: int, metrics: Dictionary) -> bool:
		var actual := [0, 0]
		var observed: Array = app.get(i, [0, 0])
		for tick in 2:
			var mask := int(fields[34+tick])
			if str(mask) != fields[34+tick] or mask < 0 or mask & ~(active | plane) or mask & (1<<i):
				return false
			if mask and not app.has(i):
				return false
			actual[tick] = mask
			if mask & plane:
				metrics.native_ground |= 1<<i
			if mask & (plane-1):
				metrics.native_pair |= 1<<i
			if mask != observed[tick]:
				metrics.different_body_ticks += 1
		if int(fields[32]) != ((metrics.native_pair>>i)&1) or int(fields[33]) != ((metrics.native_ground>>i)&1):
			return false
		native[i] = actual
		return true

	func reciprocal() -> bool:
		for i: int in native:
			for j: int in native:
				if j >= i:
					continue
				for tick in 2:
					if ((native[i][tick]>>j)&1) != ((native[j][tick]>>i)&1):
						return false
		return true


## Report trajectory differences separately. They cannot pass the static placement gate.
func _motion(body: RigidBody3D, fields: PackedStringArray, i: int, frame: int, origin: Vector3, metrics: Dictionary, contacts: ContactWindow) -> bool:
	var p := Vector3(float(fields[25]), float(fields[26]), float(fields[27]))
	var q := Quaternion(float(fields[29]), float(fields[30]), float(fields[31]), float(fields[28]))
	if absf(q.length_squared()-1.0) > 1e-5 or fields[32] not in ["0","1"] or fields[33] not in ["0","1"]:
		return false
	if not contacts.read_probe(fields, i, metrics):
		return false
	var error := body.global_position.distance_to(p + q.normalized()*origin)
	var angle := rad_to_deg(q.normalized().angle_to(body.global_basis.get_rotation_quaternion()))
	if not is_finite(error) or not is_finite(angle) or (frame == 0 and (error > 2e-6 or angle > 0.1)):
		return false
	var velocity := Vector3(float(fields[12]), float(fields[13]), float(fields[14]))
	var spin := Vector3(float(fields[15]), float(fields[16]), float(fields[17]))
	var speed_error := body.linear_velocity.distance_to(velocity)
	var spin_error := body.angular_velocity.distance_to(spin)
	if not is_finite(speed_error) or not is_finite(spin_error):
		return false
	print("Motion frame=", frame, " group=", i, " release=", not contacts.app.has(i),
		" app_reports=", contacts.app.get(i, [0, 0]), " native_overlaps=", contacts.native[i], " error_m=", error, " angle_deg=", angle,
		" error_mps=", speed_error, " error_rad_s=", spin_error)
	# The first free interval isolates gravity and damping from contact impulses.
	if frame == 1 and i == 0 and metrics.app_pair == 0 and metrics.app_ground == 0 \
			and fields[32] == "0" and fields[33] == "0":
		if speed_error > 2e-5:
			printerr("Free velocity mismatch ", velocity, " expected ", body.linear_velocity)
			return false
	metrics.samples += 1
	metrics.sum_m += error
	metrics.max_m = maxf(metrics.max_m, error)
	metrics.max_deg = maxf(metrics.max_deg, angle)
	metrics.max_mps = maxf(metrics.max_mps, speed_error)
	metrics.max_rad_s = maxf(metrics.max_rad_s, spin_error)
	if i == 0:
		metrics.core_m = error
	return true


func _placed(wreck, sample: String, key: String, masks: String, metrics: Dictionary, frame: int, contacts: ContactWindow) -> bool:
	var rows := sample.split("\n", false)
	if rows.is_empty() or not rows[0].contains(key) or not (rows[0] + " ").contains(masks + " "):
		return false
	var next := 1
	var worst := 0.0
	for i in wreck._groups.size():
		var body: RigidBody3D = wreck._bodies[i]
		if not body.visible:
			continue
		if next >= rows.size():
			return false
		var fields := rows[next].split(" ")
		next += 1
		var moving := not metrics.is_empty()
		if fields.size() != (26 if i==0 else 25) + (11 if moving else 0) or int(fields[0]) != i:
			if moving:
				printerr("Expected --contacts row for group ", i)
			return false
		for value in fields:
			if not value.is_valid_float() or not is_finite(float(value)):
				return false
		if absf(float(fields[24])-wreck._groups[i].scatter_energy_j) > 1e-6:
			printerr("Scatter share mismatch ", i, " ", fields[24], " expected ", wreck._groups[i].scatter_energy_j)
			return false
		if not moving and i==0 and absf(float(fields[25])-wreck.stats().scatter_energy_j) > 1e-3:
			printerr("Scatter expenditure mismatch ", fields[25], " expected ", wreck.stats().scatter_energy_j)
			return false
		var origin: Vector3 = wreck._groups[i].center
		var box: AABB = wreck._body_local_bounds(i)
		var expected := [origin + body.center_of_mass, body.linear_velocity, body.angular_velocity,
			origin + box.position, origin + box.end]
		if absf(body.mass - float(fields[8])) > 2e-6:
			printerr("Mass mismatch ", i, " expected ", body.mass, " got ", fields[8])
			return false
		for j in expected.size():
			if moving and frame > 0 and j in [1, 2]:
				continue
			var start := 9 + 3*j
			var actual := Vector3(float(fields[start]), float(fields[start+1]), float(fields[start+2]))
			var tolerance := 2e-5 if j in [1, 2] else 2e-6
			if actual.distance_to(expected[j]) > tolerance:
				printerr("Launch mismatch ", i, " vector ", j, " expected ", expected[j], " got ", actual)
				return false
		if moving:
			if not _motion(body, fields, i, frame, origin, metrics, contacts):
				return false
			continue
		var count := 0
		var low := Vector3(INF, INF, INF)
		var high := -low
		for node: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if not node.is_visible_in_tree():
				continue
			for surface in node.mesh.get_surface_count():
				var arrays := node.mesh.surface_get_arrays(surface)
				var points: PackedVector3Array = node.global_transform * arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
				count += indices.size()
				for index in indices:
					low = low.min(points[index])
					high = high.max(points[index])
		for k in 3:
			worst = maxf(worst, absf(low[k]-float(fields[k+2])))
			worst = maxf(worst, absf(high[k]-float(fields[k+5])))
		if not is_finite(worst) or worst > 2e-6 or count != 3*int(fields[1]):
			printerr("Placement mismatch ", rows[next-1], " expected ", count, " corners ", low, high, " error=", worst)
			return false
	if metrics.is_empty():
		print("Placed bodies=", next-1, " worst_m=", worst)
	return next == rows.size() and contacts.reciprocal()
