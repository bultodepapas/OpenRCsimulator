## World-space presentation only. The host grants the draws and disposes this
## sibling on field replacement. No timer, random source or simulation callback.
extends Node3D

const StormBank := preload("res://render/weather/storm_bank.gd")
const Incident := preload("res://scenery/ambient/habitat_light.gd")
const FieldData := preload("res://data/field_loader.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const NearGrass := preload("res://render/near_grass.gd")
const INVALID := Vector3(INF, INF, INF)
# Study discs in surveyed Club north/east metres, not pilot-relative emitters.
const CANDIDATES := [Vector2(-7.942,21.965), Vector2(-7.056,-22.787),
	Vector2(38.206,41.731), Vector2(36.340,-45.402)]
const NOZZLE_VERTEX := Vector3(-374.4167,0.045,369.6667)
const PACKET_SIZE := 159
var _layer: int
var _bugs: MultiMeshInstance3D
var _rain: MeshInstance3D
var _spray: MeshInstance3D
var _nozzle := INVALID
var _path := PackedVector3Array()
var _incident := Incident.new()


func setup(layer_mask: int) -> void:
	_layer = layer_mask
	_path.resize(8)


## Read the retained High meadow (already clipped by final lights, RC track,
## people and field masks). Only actual tussocks support perched replies.
func survey(field: Node3D, want_fireflies := true, want_spray := true,
		field_data: Dictionary = {}) -> PackedVector3Array:
	var sites := PackedVector3Array([INVALID,INVALID,INVALID,INVALID,INVALID])
	_nozzle = INVALID
	if not (want_fireflies or want_spray) or not is_instance_valid(field) or not field.is_inside_tree():
		return sites
	var meadow := field.get_node_or_null("RunwayMeadow") as Node3D
	var scenery := field.get_node_or_null("Scenery") as Node3D
	if scenery == null:
		return sites
	var pasture := field.get_node_or_null("Countryside/Surface_-1_-1") as MeshInstance3D
	if want_spray and pasture != null and pasture.is_visible_in_tree() and pasture.mesh != null:
		# Exact sheared pasture corner of an interior cell in parcel 17, >25 m
		# inside the cropped polygon. Match BOTH the final vertex and cover class.
		var arrays: Array = pasture.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cover: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for i in mini(vertices.size(),cover.size()):
			if cover[i].x==7.0 and vertices[i].distance_squared_to(NOZZLE_VERTEX)<0.000001:
				_nozzle = pasture.global_transform*vertices[i]
				sites[4] = _nozzle
				break
	if not want_fireflies or meadow==null or not meadow.is_visible_in_tree() or str(meadow.get_meta("quality",""))!="high":
		return sites
	if field_data.is_empty():
		field_data = FieldData.load_from().field
	var light_data := FieldLights.load_from()
	if field_data.is_empty() or not light_data.ok or field.has_meta("rc_track_identity"):
		# Independent track layouts do not expose their expanded final footprint.
		return sites
	var exclusions: Array = scenery.get_meta("grass_exclusions",[]).duplicate()
	exclusions.append_array(NearGrass.light_exclusions(light_data.lights))
	var nearest := PackedFloat64Array([INF,INF,INF,INF])
	for node: Node in meadow.get_children():
		var batch := node as MultiMeshInstance3D
		if batch==null or batch.multimesh==null or not batch.is_visible_in_tree():
			continue
		var mm := batch.multimesh
		var count := mm.instance_count if mm.visible_instance_count<0 else mm.visible_instance_count
		for i in count:
			var at := batch.global_transform * mm.get_instance_transform(i).origin
			var ne := Vector2(-at.z,at.x)
			for j in CANDIDATES.size():
				var d := ne.distance_squared_to(CANDIDATES[j])
				if d<nearest[j] and d<0.8*0.8:
					nearest[j]=d
					sites[j]=at
	var fixtures := field.find_children("*","Light3D",true,false)
	for branch: String in ["AirfieldLighting","FieldLights","Campfire"]:
		var installation := field.get_parent().get_node_or_null(NodePath(branch))
		if installation != null:
			fixtures.append_array(installation.find_children("*","Light3D",true,false))
	for j in CANDIDATES.size():
		if sites[j].is_finite() and not _clear_patch(sites[j],field_data,exclusions,fixtures):
			sites[j]=INVALID
	return sites


static func _clear_patch(at: Vector3, field: Dictionary, exclusions: Array, fixtures: Array) -> bool:
	for i in 9:
		var offset := Vector2.ZERO if i==8 else Vector2.from_angle(i*TAU/8.0)*1.1
		if not NearGrass.accepts(-at.z+offset.x,at.x+offset.y,field,exclusions):
			return false
	for fx: Light3D in fixtures:
		# Conservatively keep a patch outside even a currently disabled fixture's beam.
		# Field-specific assemblies can switch on after this one-time survey.
		var delta := at+Vector3.UP*0.6-fx.global_position
		var distance := delta.length()
		if fx is OmniLight3D and distance<=fx.omni_range+1.5:
			return false
		if fx is SpotLight3D and distance<=fx.spot_range+1.5:
			var margin := asin(minf(1.0,1.5/maxf(distance,0.001)))
			if distance<1.5 or (-fx.global_basis.z).angle_to(delta)<deg_to_rad(fx.spot_angle)+margin:
				return false
	return true


func light_sample(environment: Environment, eye: Vector3, toward_sun: Vector3,
		want_rain: bool, want_spray: bool) -> Dictionary:
	return _incident.sample(environment,eye,toward_sun,_nozzle,want_rain,want_spray)


func hide_all() -> void:
	if _bugs != null:
		_bugs.multimesh.visible_instance_count=0
		_bugs.hide()
	if _rain != null:
		_rain.hide()
	if _spray != null:
		_spray.hide()


func present(packet: PackedFloat64Array, camera: Camera3D) -> void:
	if _layer==0 or not is_instance_valid(camera) or packet.size()!=PACKET_SIZE:
		hide_all()
		return
	for value in packet:
		if not is_finite(value):
			hide_all()
			return
	var count := int(packet[0])
	if count!=packet[0] or count<0 or count>27 or packet[1] not in [0.0,1.0] or packet[2] not in [0.0,1.0]:
		hide_all()
		return
	var density := 0.0
	var environment := camera.environment
	if environment==null and camera.is_inside_tree():
		environment = camera.get_world_3d().environment
	if environment!=null and environment.fog_enabled:
		density = environment.fog_density * 0.35
	if count>0:
		if _bugs==null:
			_bugs = MultiMeshInstance3D.new()
			_bugs.name="Fireflies"
			var mm := MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_custom_data=true
			mm.mesh=QuadMesh.new()
			mm.instance_count=27
			mm.visible_instance_count=0
			_bugs.multimesh=mm
			_prepare(_bugs,"habitat_fireflies")
			_bugs.extra_cull_margin=0.2
		(_bugs.material_override as ShaderMaterial).set_shader_parameter(&"haze_density",density)
		var drawn := 0
		for j in count:
			var k := 51+4*j
			var at := _point(packet,k)
			if not camera.is_position_in_frustum(at):
				continue
			var strength := packet[k+3]
			_bugs.multimesh.set_instance_transform(drawn,Transform3D(Basis.IDENTITY,at))
			_bugs.multimesh.set_instance_custom_data(drawn,Color(absf(strength),float(strength<0),0,0))
			drawn+=1
		_bugs.multimesh.visible_instance_count=drawn
		_bugs.visible=drawn>0
	elif _bugs!=null:
		_bugs.multimesh.visible_instance_count=0
		_bugs.hide()
	if packet[1]==1.0:
		var extent := _point(packet,12)
		if minf(extent.x,minf(extent.y,extent.z))<=0.0:
			hide_all()
			return
		if _rain==null:
			_rain=_volume("RainSpectrum","habitat_rain")
			var material := _rain.material_override as ShaderMaterial
			material.set_shader_parameter(&"shaft_texture", load(StormBank.RAIN_TEXTURE))
		_update_volume(_rain,packet,_point(packet,9),extent,packet[15],packet[16]*0.0006,density)
	elif _rain!=null:
		_rain.hide()
	if packet[2]==1.0:
		if _spray==null:
			_spray=_volume("IrrigationSpray","habitat_spray")
		var nozzle := _point(packet,17)
		var bounds := AABB(_point(packet,21),Vector3.ZERO)
		for j in 8:
			_path[j]=_point(packet,21+3*j)
			bounds=bounds.expand(_path[j])
		bounds=bounds.grow(1.05)
		# Ellipsoid contains the entire padded box, including the eye-inside route.
		_update_volume(_spray,packet,nozzle+bounds.get_center(),bounds.size*0.866026,
			packet[20],0.32,density)
		(_spray.material_override as ShaderMaterial).set_shader_parameter(&"nozzle",nozzle)
		(_spray.material_override as ShaderMaterial).set_shader_parameter(&"path",_path)
	elif _spray!=null:
		_spray.hide()


func _volume(label: String, shader_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name=label
	node.mesh=BoxMesh.new()
	_prepare(node,shader_name)
	(node.material_override as ShaderMaterial).set_shader_parameter(&"bow_lut",load("res://scenery/ambient/habitat_spectrum.tres"))
	return node


func _prepare(node: GeometryInstance3D, shader_name: String) -> void:
	node.layers=_layer
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	var material := ShaderMaterial.new()
	material.shader=load("res://scenery/ambient/"+shader_name+".gdshader") as Shader
	node.material_override=material
	add_child(node)


static func _update_volume(node: MeshInstance3D, row: PackedFloat64Array, center: Vector3,
		radii: Vector3, light: float, water: float, haze: float) -> void:
	node.position=center
	node.scale=radii*2.0
	var material := node.material_override as ShaderMaterial
	material.set_shader_parameter(&"center",center)
	material.set_shader_parameter(&"radii",radii)
	material.set_shader_parameter(&"sun_direction",_point(row,3))
	material.set_shader_parameter(&"direct_rgb",_point(row,6))
	material.set_shader_parameter(&"incident",light)
	material.set_shader_parameter(&"water_density",water)
	material.set_shader_parameter(&"haze_density",haze)
	node.show()


static func _point(row: PackedFloat64Array, offset: int) -> Vector3:
	return Vector3(row[offset],row[offset+1],row[offset+2])
