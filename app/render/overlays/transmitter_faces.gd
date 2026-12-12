# HUD-15: all geometry uses the displayed photo's top-left origin and logical pixels.
extends RefCounted

const IDS := ["jeti_ds24_ii", "radiolink_t16d", "radiomaster_pocket", "jeti_dc16_ii", "radiomaster_tx16s_mkii", "radiolink_t12d"]
const DIRECTORY := "res://assets/ui/"
const MODELS := {
	jeti_ds24_ii = {
		title = "JETI DS-24 II", shell = "jeti_ds24_ii_shell", size = Vector2(180, 222),
		pivots = [Vector2(39, 126), Vector2(139, 126)], travel = Vector2(12, 12),
		radius = 20.0, cap_size = 9.0, glass = Rect2(58, 23, 67, 64),
		style = "stack", accent = Color("ff924b"),
		lamps = [Rect2(83, 164, 16, 16)], lamp_colors = [Color("75ef9a")],
	},
	radiolink_t16d = {
		title = "RadioLink T16D", shell = "radiolink_t16d_shell", size = Vector2(180, 213),
		pivots = [Vector2(39, 108), Vector2(139, 108)], travel = Vector2(12, 12),
		radius = 20.0, cap_size = 10.0, glass = Rect2(62, 154, 56, 42),
		style = "timer", accent = Color("ff7478"),
		lamps = [Rect2(76.5, 80.5, 4, 4), Rect2(99.5, 80.5, 4, 4)],
		lamp_colors = [Color("ff5858"), Color("6df577")],
	},
	radiomaster_pocket = {
		title = "RadioMaster Pocket", shell = "radiomaster_pocket", size = Vector2(180, 176),
		pivots = [Vector2(42.3, 94.4), Vector2(137.7, 94.4)], travel = Vector2(11, 10),
		radius = 19.5, cap_size = 9.0, glass = Rect2(70, 68.7, 40, 23),
		style = "mono", accent = Color("8ddcd7"),
		lamps = [Rect2(4, 108, 12, 6), Rect2(164, 108, 12, 6)],
		lamp_colors = [Color("77d6a7"), Color("77d6a7")],
	},
	jeti_dc16_ii = {
		title = "JETI DC-16 II", shell = "jeti_dc16_ii", size = Vector2(180, 149),
		pivots = [Vector2(35.2, 85), Vector2(144, 85)], travel = Vector2(9.5, 9.5),
		radius = 15.8, cap_size = 8.0, glass = Rect2(66.6, 51.8, 44.2, 33.4),
		style = "stack", accent = Color("ff9383"),
		lamps = [Rect2(100.5, 117.5, 3, 3)], lamp_colors = [Color("75ef9a")],
	},
	radiomaster_tx16s_mkii = {
		title = "RadioMaster TX16S MkII", shell = "radiomaster_tx16s_mkii", size = Vector2(180, 222),
		pivots = [Vector2(50, 123), Vector2(130, 123)], travel = Vector2(10.5, 10.5),
		radius = 18.2, cap_size = 7.0, glass = Rect2(52, 160, 76, 43),
		style = "stack", accent = Color("95caef"),
		lamps = [], lamp_colors = [],
	},
	radiolink_t12d = {
		title = "RadioLink T12D", shell = "radiolink_t12d", size = Vector2(180, 213),
		pivots = [Vector2(42, 109), Vector2(138, 109)], travel = Vector2(14, 14),
		radius = 22.5, cap_size = 9.0, glass = Rect2(63.5, 155.1, 53.4, 41.2),
		style = "timer", accent = Color("ffd77a"),
		lamps = [Rect2(76.5, 82.5, 4, 4), Rect2(99.5, 82.5, 4, 4)],
		lamp_colors = [Color("ff5858"), Color("6df577")],
	},
}


static func title(id: String) -> String:
	return str(MODELS[id].title) if MODELS.has(id) else ""


static func texture_path(id: String) -> String:
	return DIRECTORY + str(MODELS[id].shell) + ".png" if geometry_valid(id) else ""


static func thumbnail(id: String) -> Texture2D:
	return _small_texture(id, "_thumb")


static func stick_cap(id: String) -> Texture2D:
	return _small_texture(id, "_cap")


static func _small_texture(id: String, suffix: String) -> Texture2D:
	if not MODELS.has(id):
		return null
	var path := DIRECTORY + id + suffix + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func geometry_valid(id: String) -> bool:
	if not MODELS.has(id) or IDS.count(id) != 1:
		return false
	var face: Dictionary = MODELS[id]
	var bounds := Rect2(Vector2.ZERO, face.size)
	var glass: Rect2 = face.glass
	if not bounds.is_finite() or not glass.is_finite() or not glass.has_area() or not bounds.encloses(glass):
		return false
	var travel: Vector2 = face.travel
	if not travel.is_finite() or travel.x <= 0.0 or travel.y <= 0.0 or face.pivots.size() != 2:
		return false
	var cap_radius := float(face.cap_size) * 0.5
	if not is_finite(cap_radius) or cap_radius <= 0 or not is_finite(face.radius) or face.radius <= cap_radius:
		return false
	var extent := travel + Vector2.ONE * cap_radius
	for pivot: Vector2 in face.pivots:
		if not pivot.is_finite() or not bounds.encloses(Rect2(pivot - extent, extent * 2.0)):
			return false
	for lamp: Rect2 in face.lamps:
		if not lamp.has_area() or not bounds.encloses(lamp):
			return false
	return face.lamps.size() == face.lamp_colors.size() and face.style in ["stack", "timer", "mono"]
