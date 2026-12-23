## TPD-12: the shipped models and the choice of cloth shapes. Everything is loaded once, when a pod is fitted.
## tools/toy_parachute/ builds the files. No mesh is made or edited in the game.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const FOLDER := "res://assets/toy_parachute/"
const PACKED_S := Law.PACKED_TICKS * Law.H
## Height of the cloth's origin while the hands hold it, and on a surface. Metres from the figure's origin.
const HANDS_Y := 0.0225
const GROUND_Y := 0.006 - Law.PROBE_M
## Seconds that the cloth needs to settle in each state. The law's folding time covers grass.
const SETTLE_S := {"grass": 0.4, "water": 1.6, "branch": 1.1, "edge": 0.8, "wall": 0.7}

const MODELS := ["Pod", "Rolls", "Canopy", "Figure", "Far"]

var fault := "" # Why nothing can be drawn, or ""
var meshes := {}
var toy_shader: Shader
var pod_shader: Shader
var atlas: Texture2D
var shapes: ImageTexture
var normals: ImageTexture
var riser := 0
var _states := {}
var _poses := {}
var _air := PackedFloat32Array()
var _air_last := 0


func _init() -> void:
	var scene := load(FOLDER + "toys.glb") as PackedScene
	var places := load(FOLDER + "toy_shapes.tres") as Image
	var directions := load(FOLDER + "toy_normals.tres") as Image
	atlas = load(FOLDER + "toys.png") as Texture2D
	if scene != null:
		var models := scene.instantiate()
		for piece: MeshInstance3D in models.find_children("*", "MeshInstance3D", true, false):
			meshes[String(piece.name)] = piece.mesh
		models.free()
	if places == null or directions == null or atlas == null or not meshes.has_all(MODELS):
		fault = "the toy parachute models are missing or not imported (%s)" % FOLDER
		return
	toy_shader = load("res://render/toy_parachute_toy.gdshader")
	pod_shader = load("res://render/toy_parachute_pod.gdshader")
	shapes = ImageTexture.create_from_image(places)
	normals = ImageTexture.create_from_image(directions)
	var layout: Dictionary = places.get_meta(&"layout")
	riser = int(layout.riser)
	for state: String in layout.states:
		var entry: Dictionary = layout.states[state]
		_states[state] = {first = int(entry.first), count = entry.moments.size(),
			box = AABB(_vector(entry.low), _vector(entry.high) - _vector(entry.low))}
	for pose: String in layout.poses:
		_poses[pose] = float(layout.poses[pose])
	_air = PackedFloat32Array(layout.states.air.moments)
	_air_last = _air.size() - 1


static func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func pose_row(pose: String) -> float:
	return _poses[pose]


## Bounds of every shape that a canopy of this diameter can take, its lines and its lamps included.
func bounds(diameter: float) -> AABB:
	var result := AABB(Vector3(-0.05, -0.06, -0.05), Vector3(0.10, 0.12, 0.10))
	for state: String in _states:
		var box: AABB = _states[state].box
		for y: float in [HANDS_Y, GROUND_Y]:
			result = result.merge(AABB(box.position * diameter + Vector3.UP * y, box.size * diameter))
	return result.grow(0.03)


## Rows for a toy in the air. The packed time shows the tail streaming out, then the shape follows the filled area.
func air_rows(fill: float, age: float, slot: int) -> Vector3:
	if fill <= 0.0:
		var x := 2.0 * smoothstep(0.0, PACKED_S, age)
		var first := minf(floorf(x), 1.0)
		return Vector3(first, first + 1.0, x - first)
	# An open canopy breathes a little, by about one percent of its width.
	var breath := 0.90 + 0.10 * sin(age * 5.3 + 1.7 * slot)
	var row := 2
	while row < _air_last - 1 and fill > _air[row + 1]:
		row += 1
	var share := clampf((fill - _air[row]) / (_air[row + 1] - _air[row]), 0.0, 1.0)
	return Vector3(row, row + 1, share * breath if row == _air_last - 1 else share)


## Rows for a toy that touched something: from its shape in the air (or its last shape in `from`) to rest.
func surface_rows(state: String, moment: float, fill: float, from: String = "") -> Vector3:
	var entry: Dictionary = _states[state]
	var start := _start_row(fill, from)
	if fill < 0.5 and from.is_empty():
		return Vector3(start, entry.first + entry.count - 1, moment) # A half-open canopy skips the topple.
	var x: float = moment * entry.count
	var step := mini(int(x), entry.count - 1)
	return Vector3(start if step == 0 else float(entry.first + step - 1), entry.first + step, x - step)


func _start_row(fill: float, from: String) -> float:
	if _states.has(from):
		return _states[from].first + _states[from].count - 1
	var row := 2
	while row < _air_last and absf(_air[row + 1] - fill) <= absf(_air[row] - fill):
		row += 1
	return row
