## SC-08-R4: folding tubular frame and tensioned cloth in the existing cell batch.
## Visual dimensions are estimates. Fabric001 CC0 is filtered into vertex colours.
extends RefCounted
const MeshKit = preload("res://scenery/mesh_kit.gd")
const Palette = preload("res://scenery/palette.gd")
const Fabric = preload("res://assets/landscape/windsock/Fabric001_1K-JPG_Color.jpg")
const TUBE_RADIAL_SEGMENTS := 4
# Narrow outer strips are the actual folded hems in the panel, so the binding
# follows the same folds on either side of the chair without overlay geometry.
const PANEL_U := [0.0, 0.035, 0.16, 0.34, 0.55, 0.81, 0.965, 1.0]
const PANEL_V := [0.0, 0.065, 0.34, 0.65, 0.90, 1.0]
const FACE_CORNERS := [3, 1, 2, 3, 0, 1, 0, 2, 1, 0, 3, 2]
static var _fabric: Image

static func build(k: MeshKit, at: Vector3, yaw: float, seed: int, detail := "") -> void:
	var saved := k.xf
	k.xf = saved*Transform3D(Basis(Vector3.UP,yaw),at)
	var cloth: Color = Palette.pick([Palette.col("fabric_green"),Palette.col("fabric_blue"),Palette.col("flag_red"),Palette.col("box_black")],seed)
	var sides := 12 if detail == "detailed" else (8 if detail == "standard" else TUBE_RADIAL_SEGMENTS)
	var frame := Palette.col("steel_dark")
	var rubber := Palette.col("tyre")
	for side: float in [-1.0,1.0]:
		var x := side*0.25
		# Crossing legs are offset sideways so the folding joint has real clearance.
		_tube(k,sides,Vector3(x,0.025,-0.21),Vector3(x,0.45,0.21),0.0125,frame)
		_tube(k,sides,Vector3(x+side*0.027,0.025,0.21),Vector3(x+side*0.027,0.45,-0.21),0.0125,frame)
		for z: float in [-0.21,0.21]:
			var fx := x+(side*0.027 if z>0 else 0.0)
			k.box(Vector3(0.041,0.026,0.055),Vector3(fx,0.013,z),rubber)
		_tube(k,sides,Vector3(x,0.44,-0.21),Vector3(x,0.45,0.21),0.0125,frame)
		_tube(k,sides,Vector3(x,0.45,0.21),Vector3(x,0.88,0.296),0.0125,frame)
		_tube(k,sides,Vector3(x,0.88,0.296),Vector3(side*0.22,0.92,0.304),0.0125,frame)
		if detail == "detailed":
			# Laced canvas loops turn around the back uprights.
			for y: float in [0.54, 0.82]:
				var z := 0.21 + 0.20 * (y - 0.45)
				_tube(k,sides,Vector3(x,y,z),Vector3(x,y+0.027,z+0.005),0.016,cloth.darkened(0.24))
		# Hinge plates, exposed axle and folding stop below the seat.
		k.box(Vector3(0.009,0.074,0.055),Vector3(side*0.29,0.238,0),frame.lightened(0.08),true)
		_tube(k,sides,Vector3(side*0.285,0.238,0),Vector3(side*0.302,0.238,0),0.010,Palette.col("steel"),true)
		k.beam(Vector3(side*0.277,0.355,-0.116),Vector3(side*0.25,0.355,0.116),0.012,frame.lightened(0.10))
	for side: float in [-1.0,1.0]:
		var half_width := 0.25 if side<0 else 0.277
		_tube(k,sides,Vector3(-half_width,0.085,side*0.1507),Vector3(half_width,0.085,side*0.1507),0.010,frame)
	_tube(k,sides,Vector3(-0.22,0.92,0.304),Vector3(0.22,0.92,0.304),0.0125,frame)
	_tube(k,sides,Vector3(-0.277,0.45,-0.21),Vector3(0.277,0.45,-0.21),0.0125,frame,true)
	var exposure := Palette.hash01(seed, 15)
	var canvas := cloth.lerp(Color("#a8a292"), 0.09 + 0.18 * exposure)
	for back: bool in [false,true]:
		_cloth(k, back, canvas, seed)
	_pocket(k, canvas, seed)
	k.xf = saved

static func _tube(k: MeshKit, sides: int, a: Vector3, b: Vector3, radius: float, color: Color, exposed_ends := false) -> void:
	var axis := (b-a).normalized()
	var across := axis.cross(Vector3.RIGHT if absf(axis.x)<0.9 else Vector3.UP).normalized()
	var saved := k.xf
	k.xf = saved*Transform3D(Basis(across,axis,across.cross(axis)),a)
	k.cylinder(radius,radius,a.distance_to(b),sides,Vector3.ZERO,color,exposed_ends,null,exposed_ends)
	k.xf = saved

## Tension at the sockets pulls diagonal creases into the unsupported panel.
static func _point(u: float, v: float, back: bool, looseness: float) -> Vector3:
	var across := sin(PI * u)
	var belly := across * sin(PI * v)
	var diagonal := 1.0 - minf(1.0, absf(absf(2.0 * u - 1.0) - v) * 4.0)
	var crease := 0.014 * diagonal * belly
	if back:
		# The top corners follow the inward bends of the two frame uprights.
		var width := 0.249 - 0.026 * smoothstep(0.86, 1.0, v)
		return Vector3((2.0 * u - 1.0) * width, 0.485 + 0.445 * v - 0.016 * (1.0 - v) * across,
			0.215 + 0.088 * v + looseness * belly - crease)
	return Vector3(lerpf(-0.25, 0.25, u), 0.46 - looseness * belly + crease,
		lerpf(-0.214, 0.21, v))


static func _cloth(k: MeshKit, back: bool, tone: Color, seed: int) -> void:
	if _fabric == null:
		_fabric = Fabric.get_image()
		_fabric.resize(64, 64, Image.INTERPOLATE_LANCZOS)
	var looseness := 0.046 + Palette.hash01(seed, 18) * 0.024
	var points := PackedVector3Array()
	var dye := PackedFloat32Array()
	for v: float in PANEL_V:
		for u: float in PANEL_U:
			points.append(_point(u, v, back, looseness))
			var x := int(fposmod(u + seed * 0.173, 1.0) * 64)
			var y := int(fposmod(v + seed * 0.319, 1.0) * 64)
			dye.append(lerpf(0.89, 1.15, _fabric.get_pixel(x, y).r))
	var binding := tone.darkened(0.31)
	var facing := tone.lerp(Color("#aeb09d"), 0.31)
	for row in PANEL_V.size() - 1:
		for col in PANEL_U.size() - 1:
			var a := row * PANEL_U.size() + col
			var b := a + 1
			var d := a + PANEL_U.size()
			var c := d + 1
			var color := tone
			if col == 0 or col == PANEL_U.size() - 2 or row == 0:
				color = binding
			elif row == PANEL_V.size() - 2 and back:
				color = facing
			elif col == 1 or col == PANEL_U.size() - 3:
				color = tone.darkened(0.17)
			var first := k.cols.size()
			k.quad(points[d], points[c], points[b], points[a], color)
			k.quad(points[a], points[b], points[c], points[d], color)
			var corners := [a, b, c, d]
			for i in FACE_CORNERS.size():
				var shade := dye[corners[FACE_CORNERS[i]]] * (0.83 if i >= 6 else 1.0)
				k.cols[first + i] = Color(color.r * shade, color.g * shade, color.b * shade)


## A gusseted slip pocket sewn to the back of the cover. Its upper lip stands
## clear of the sling with a real opening and an inward-facing lining.
static func _pocket(k: MeshKit, tone: Color, seed: int) -> void:
	var looseness := 0.046 + Palette.hash01(seed, 18) * 0.024
	var lip := PackedVector3Array()
	var base := PackedVector3Array()
	var gusset := PackedVector3Array()
	for u: float in [0.16, 0.34, 0.55, 0.81]:
		var fullness := sin(PI * (u - 0.16) / 0.65)
		base.append(_point(u, 0.22, true, looseness) + Vector3.BACK * 0.006)
		gusset.append(_point(u, 0.59, true, looseness) + Vector3.BACK * (0.004 + 0.040 * fullness))
		lip.append(_point(u, 0.61, true, looseness) + Vector3.BACK * (0.004 + 0.040 * fullness))
	var pocket := tone.darkened(0.20)
	for i in lip.size() - 1:
		k.quad(base[i], base[i+1], gusset[i+1], gusset[i], pocket)
		k.quad(gusset[i], gusset[i+1], lip[i+1], lip[i], tone.lightened(0.10))
		k.quad(lip[i], lip[i+1], base[i+1], base[i], pocket.darkened(0.3))
