## TPD-17. The toys' own copy of the scenery's collision shapes, built once before the flight.
## The shared world stays as it is: it also decides airplane crashes. Here roofs get their real slopes, crowns an egg
## shape and cars a cabin, so that no toy rests on thin air.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")

const Solid := Law.Solid
const Surface := Law.Surface

## Gable and hip roofs by collision part, in the prefab's metres: half x, half z at the eaves, eave height, rise and
## the horizontal length of the x and z slopes (0 = upright gable end). From scenery/prefabs.gd and club_shed.gd.
const ROOFS := {
	"pavilion_main_roof": [5.0, 3.5, 2.85, 1.8, 3.43, 3.5],
	"shed": [1.7, 1.4, 2.0, 0.85, 1.7, 0.0],
	"farmhouse": [4.9, 3.9, 5.022, 2.178, 4.9, 0.0],
	"church": [4.3, 9.3, 6.6625, 4.8375, 4.3, 0.0],
	"barn": [5.35, 7.35, 3.35, 3.95, 5.35, 0.0],
}
## Walls under those roofs: half x, half z, height.
const WALLS := {"shed": [1.5, 1.2, 2.0], "farmhouse": [4.5, 3.5, 5.022], "church": [4.0, 9.0, 6.6625], "barn": [5.0, 7.0, 3.35]}
const CHURCH_NAVE_Z := 3.5
const PASS_THROUGH: Array[String] = ["person"] # they move, and a toy on a head looks wrong


## {solids: rows for Law, damage: the scenery damage id of each row}.
static func build(world: Dictionary) -> Dictionary:
	var solids := PackedFloat64Array()
	var damage := PackedStringArray()
	for proxy: Dictionary in world.get("proxies", []):
		if proxy.kind in PASS_THROUGH:
			continue
		_add(solids, proxy)
		while damage.size() < solids.size() / Law.SOLID_STRIDE:
			damage.append(str(proxy.get("damage_id", "")))
	return {solids = solids, damage = damage}


static func _add(out: PackedFloat64Array, proxy: Dictionary) -> void:
	var part: String = proxy.part
	var surface := Surface.TREE if proxy.kind == "tree_foliage" else Surface.VEHICLE if proxy.kind == "vehicle" \
		else Surface.ROOF if proxy.kind == "building" else Surface.OBJECT
	if proxy.shape == "capsule":
		_row(out, proxy, Solid.CAPSULE, 0.0, 0.0, proxy.down, 0.0, proxy.half_length, proxy.radius, Vector2.ZERO, surface)
		return
	if surface == Surface.TREE:
		var egg := part in ["crown", "bush"]
		_row(out, proxy, Solid.CROWN if egg else Solid.BOX, 0.0, 0.0, proxy.down,
			proxy.half_x, proxy.half_down, proxy.half_z, Vector2.ZERO, surface)
		return
	if part == "silo":
		_row(out, proxy, Solid.CAPSULE, 0.0, 0.0, -7.45, 0.0, 4.85, 2.6, Vector2.ZERO, surface)
		return
	if ROOFS.has(part):
		var shift := CHURCH_NAVE_Z if part == "church" else 0.0
		var roof: Array = ROOFS[part]
		_row(out, proxy, Solid.ROOF, 0.0, shift, -roof[2], roof[0], roof[3], roof[1], Vector2(roof[4], roof[5]), surface)
		if WALLS.has(part):
			var wall: Array = WALLS[part]
			_row(out, proxy, Solid.BOX, 0.0, shift, -wall[2] * 0.5, wall[0], wall[2] * 0.5, wall[1], Vector2.ZERO, surface)
		if part == "church":
			_row(out, proxy, Solid.BOX, 0.0, -7.5, -8.5, 2.5, 8.5, 2.5, Vector2.ZERO, surface)
			_row(out, proxy, Solid.ROOF, 0.0, -7.5, -17.0, 2.4, 12.0, 2.4, Vector2(2.4, 2.4), surface)
		return
	if part.begins_with("car_"):
		# Body to the window line and a cabin over the middle: estimated from the four car models.
		var height: float = proxy.half_down * 2.0
		_row(out, proxy, Solid.BOX, 0.0, 0.0, -height * 0.31, proxy.half_x * 0.93, height * 0.31, proxy.half_z, Vector2.ZERO, surface)
		_row(out, proxy, Solid.BOX, 0.0, proxy.half_z * 0.12, -height * 0.48, proxy.half_x * 0.72, height * 0.48,
			proxy.half_z * 0.42, Vector2.ZERO, surface)
		return
	_row(out, proxy, Solid.BOX, 0.0, 0.0, proxy.down, proxy.half_x, proxy.half_down, proxy.half_z, Vector2.ZERO, surface)


# `x` and `z` move the centre along the placement's own axes, as collision_world.gd places its parts.
static func _row(out: PackedFloat64Array, proxy: Dictionary, type: int, x: float, z: float, down: float,
		half_x: float, half_up: float, half_z: float, runs: Vector2, surface: int) -> void:
	var s: float = proxy.sin_heading
	var c: float = proxy.cos_heading
	out.append_array(PackedFloat64Array([type, proxy.north - s * x - c * z, proxy.east + c * x - s * z, down,
		half_x, half_up, half_z, s, c, runs.x, runs.y, surface]))
