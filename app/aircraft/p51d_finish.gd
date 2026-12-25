# Skin materials of the P-51D (P51-V08, rebuilt for V16). Parameters live in the generated p51d_appearance.gd; the stock look is
# p51d_factory.gdshader and each livery in assets/vehicle-paints/p51d-mustang-120/ builds on the same two include files:
# p51d_skin.gdshaderinc (uniforms, markings, paint) and p51d_skin_surface.gdshaderinc (plates, joints, rivets, relief, stains).
# All of them draw from positions in the airplane frame, which paint_to_model gives for each mesh, so the parts need no UVs and
# artwork crosses hinges, panels and doors in one piece. No shader reads TIME.
# The numbers say how a part is made: FUSELAGE plates, WING filled and sprayed skin, TAIL_H and TAIL_V riveted tail, PLAIN fairings
# and doors, CONTROL flap and aileron, ELEVATOR, RUDDER fabric over ribs, SPINNER and GLARE painted in front of the pilot.
extends RefCounted

const Appearance := preload("res://aircraft/p51d_appearance.gd")
const GEOMETRY: Dictionary = preload("res://aircraft/p51d_geometry.gd").DATA
const SHADER := preload("res://aircraft/p51d_factory.gdshader")
const MARKINGS := preload("res://assets/aircraft/p51d-mustang-120/markings.png")
# The shader's includes, named here so that the model manifest pins them.
const INCLUDES := [preload("res://aircraft/p51d_skin.gdshaderinc"), preload("res://aircraft/p51d_skin_surface.gdshaderinc"),
	preload("res://assets/aircraft/p51d-mustang-120/markings.gdshaderinc")]
const A: Dictionary = Appearance.DATA
const FUSELAGE := 0
const WING := 1
const TAIL_H := 2
const TAIL_V := 3
const PLAIN := 4
const CONTROL := 5
const ELEVATOR := 6
const RUDDER := 7
const SPINNER := 8
const GLARE := 9

static var _materials := {}


## The shared, immutable material of a skin part whose mesh sits at `place` in the airplane frame.
static func material(part: int, place: Transform3D) -> ShaderMaterial:
	var key := [part, place]
	if _materials.has(key): return _materials[key]
	var m: ShaderMaterial
	if place == Transform3D.IDENTITY:
		m = _build(part)
	else:
		m = material(part, Transform3D.IDENTITY).duplicate()
		m.set_shader_parameter("paint_to_model", Projection(place))
	_materials[key] = m
	return m


## Gives the skin surfaces of a mesh built in code their place in the airplane frame.
static func lay_out(mesh: ArrayMesh, place: Transform3D) -> void:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as ShaderMaterial
		if m != null and m.shader == SHADER: mesh.surface_set_material(s, material(m.get_shader_parameter("part"), place))


static func _build(part: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("paint_to_model", Projection.IDENTITY)
	m.set_shader_parameter("fine_detail", true)
	m.set_shader_parameter("markings_on", true)
	m.set_shader_parameter("markings", MARKINGS)
	var colors: Dictionary = A.colors
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("aluminium_dark", Color(colors.aluminium_dark))
	m.set_shader_parameter("panel_line", Color(colors.panel_line))
	m.set_shader_parameter("rivet", Color(colors.rivet))
	var sprayed := part == WING or part == CONTROL
	m.set_shader_parameter("aluminium", Color(colors.wing_aluminium if sprayed else colors.aluminium))
	var roughness: Array = A.metal.wing_roughness_range if sprayed else A.metal.roughness_range
	m.set_shader_parameter("metallic_value", A.metal.wing_metallic if sprayed else A.metal.metallic)
	m.set_shader_parameter("roughness_range", Vector2(roughness[0], roughness[1]))
	m.set_shader_parameter("mottle", A.metal.mottle)
	m.set_shader_parameter("tone_variation", A.metal.tone_variation)
	m.set_shader_parameter("line_width", A.panel_lines.width_m)
	m.set_shader_parameter("line_darkening", A.panel_lines.darkening)
	m.set_shader_parameter("rivet_pitch", A.panel_lines.rivet_pitch_m)
	m.set_shader_parameter("rivet_radius", A.panel_lines.rivet_radius_m)
	m.set_shader_parameter("rivet_darkening", A.panel_lines.rivet_darkening)
	var majors: Array = A.fuselage.major_z_m
	var packed := PackedFloat32Array()
	for i in 8: packed.append(float(majors[i]) if i < majors.size() else 0.0)
	m.set_shader_parameter("major_z", packed)
	m.set_shader_parameter("major_count", majors.size())
	m.set_shader_parameter("fus_pitch", A.fuselage.pitch_m)
	m.set_shader_parameter("fus_pitch_from", A.fuselage.pitch_from_z_m)
	m.set_shader_parameter("dividers", _rows(A.fuselage.dividers_zy_m.values(), 7))
	m.set_shader_parameter("joints", _rows(A.fuselage.joints_zy_m, 12))
	m.set_shader_parameter("joint_count", A.fuselage.joints_zy_m.size())
	m.set_shader_parameter("covers", _rows(A.fuselage.covers_zy_m, 4))
	m.set_shader_parameter("cover_count", A.fuselage.covers_zy_m.size())
	m.set_shader_parameter("filter_plate", _row(A.fuselage.filter_plate_zy_m))
	m.set_shader_parameter("filter_holes", Vector4(A.fuselage.filter_holes[0], A.fuselage.filter_holes[1], A.fuselage.filter_holes[2], deg_to_rad(float(A.fuselage.filter_tilt_deg))))
	var fasteners: Dictionary = A.fuselage.fasteners
	m.set_shader_parameter("fastener", Vector2(fasteners.radius_m, fasteners.row_offset_m))
	m.set_shader_parameter("divider_fasteners", _floats(fasteners.divider_spacing_m.values(), 7))
	m.set_shader_parameter("joint_fasteners", _floats(fasteners.joint_spacing_m, 12))
	m.set_shader_parameter("wing_joints", Vector3(A.wing.joint_spans_m[0], A.wing.joint_spans_m[1], A.wing.joint_spans_m[2]))
	m.set_shader_parameter("wing_joint_chord", A.wing.joint_chord_fraction)
	m.set_shader_parameter("gun_bay", _row(A.wing.gun_bay_span_chord))
	m.set_shader_parameter("tank_door", _row(A.wing.tank_door_span_chord))
	m.set_shader_parameter("stab_joints", Vector2(A.tail.stab_joint_span_m, A.tail.stab_joint_chord_fraction))
	m.set_shader_parameter("fin_joint", _row(A.tail.fin_joint_zy_m))
	m.set_shader_parameter("rib_pitch", A.wing.rib_pitch_m)
	m.set_shader_parameter("spars", Vector2(A.wing.spar_chord_fractions[0], A.wing.spar_chord_fractions[1]))
	m.set_shader_parameter("rib_from", A.wing.rib_from_span_m)
	var w: Dictionary = GEOMETRY.wing
	m.set_shader_parameter("half_span", float(w.span) / 2.0)
	m.set_shader_parameter("root_chord", w.root_chord)
	m.set_shader_parameter("tip_chord", w.tip_chord)
	m.set_shader_parameter("le_z_tip", w.le_z_tip)
	m.set_shader_parameter("hinge_chords", Vector2(w.flap_chord_fraction, w.aileron_chord_fraction))
	m.set_shader_parameter("servo_covers", _row(A.wing.servo_covers_span_z_m))
	m.set_shader_parameter("servo_cover_size", _row(A.wing.servo_cover_half_m + A.tail.servo_cover_half_m))
	m.set_shader_parameter("stab_cover", Vector2(A.tail.stab_cover_span_z_m[0], A.tail.stab_cover_span_z_m[1]))
	var t: Dictionary = GEOMETRY.tail
	m.set_shader_parameter("tail_pitch", A.tail.pitch_m)
	m.set_shader_parameter("tail_spar", A.tail.spar_fraction)
	m.set_shader_parameter("stab_root_le", t.stab_root_le_z)
	m.set_shader_parameter("stab_root_chord", t.stab_root_chord)
	m.set_shader_parameter("stab_tip_le", t.stab_tip_le_z)
	m.set_shader_parameter("stab_tip_chord", t.stab_tip_chord)
	m.set_shader_parameter("stab_half_span", t.stab_half_span)
	m.set_shader_parameter("stab_hinge_z", float(t.stab_root_le_z) + float(t.elevator_hinge_fraction) * float(t.stab_root_chord))
	m.set_shader_parameter("fin_hinge_z", t.rudder_hinge_z)
	m.set_shader_parameter("fin_chord", float(t.rudder_hinge_z) - float(t.fin_root_le_z))
	return m


static func _row(r: Array) -> Vector4:
	return Vector4(r[0], r[1], r[2], r[3])


static func _floats(values: Array, size: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in size: out.append(float(values[i]) if i < values.size() else 0.0)
	return out


static func _rows(rows: Array, size: int) -> PackedVector4Array:
	var out := PackedVector4Array()
	for i in size: out.append(_row(rows[i]) if i < rows.size() else Vector4.ZERO)
	return out


## Metallic value of a finish material (for checks).
static func metallic_of(mat: Material) -> float:
	if mat is StandardMaterial3D: return (mat as StandardMaterial3D).metallic
	if mat is ShaderMaterial: return float((mat as ShaderMaterial).get_shader_parameter("metallic_value"))
	return 0.0
