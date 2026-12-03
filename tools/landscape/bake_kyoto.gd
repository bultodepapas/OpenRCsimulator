## Run the pinned Godot headless with --path app --script <absolute-path-to-this-script>.
## Pass -- --check to compare the shipped skylines and contacts against their authoritative sources.
extends SceneTree

const Kyoto := preload("res://landscapes/kyoto_pontocho/landscape.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Skyline := preload("res://render/sun/skyline.gd")


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var field := FieldLoader.load_from(Kyoto.FIELD_PATH)
	if not field.ok:
		printerr(field.errors)
		quit(1)
		return
	var station: Dictionary = field.field.pilot
	var eye := Vector3(station.east, station.eye_height - station.down, -station.north)
	var result := Resource.new()
	result.set_meta("eye", eye)
	var check := "--check" in OS.get_cmdline_user_args()
	var saved := load(Kyoto.SKYLINE_PATH) as Resource if check else null
	var ok: bool = not check or (saved != null and saved.get_meta("eye") == eye)
	var layers := {"KyotoBasin": Kyoto.BASIN_PATH, "KyotoCity": Kyoto.CITY_PATH, "Pontocho": Kyoto.DISTRICT_PATH}
	for label: String in layers:
		var layer := (load(layers[label]) as PackedScene).instantiate() as Node3D
		root.add_child(layer)
		var skyline := Skyline.new(layer, eye)
		skyline.finish()
		result.set_meta(label, skyline.bins)
		if check and (saved == null or saved.get_meta(label) != skyline.bins):
			printerr("Stale Kyoto pilot skyline for ", label)
			ok = false
		layer.free()
	var contacts := Kyoto.build_contacts({proxies = []})
	if not contacts.ok:
		printerr(contacts.errors)
		quit(1)
		return
	var bytes := var_to_bytes(contacts.world)
	if check:
		var inventory := load(Kyoto.CONTACTS_PATH) as Resource
		if inventory == null or inventory.get_meta("world_bytes") != bytes:
			printerr("Stale Kyoto contact inventory")
			ok = false
	else:
		var inventory := Resource.new()
		inventory.set_meta("world_bytes", bytes)
		ok = ResourceSaver.save(result, Kyoto.SKYLINE_PATH) == OK and \
			ResourceSaver.save(inventory, Kyoto.CONTACTS_PATH, ResourceSaver.FLAG_COMPRESS) == OK
	print("Kyoto skylines and contacts: ", "verified" if check and ok else ("baked" if ok else "failed"))
	quit(0 if ok else 1)
