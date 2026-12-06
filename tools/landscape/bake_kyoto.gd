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
	for path: String in Kyoto.LAYERS:
		var label: String = Kyoto.LAYERS[path]
		var layer := (load(path) as PackedScene).instantiate() as Node3D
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
	if check:
		var encoded := Kyoto.baked_contact_bytes()
		var inventory: Variant = null if encoded.is_empty() else bytes_to_var(encoded)
		if not inventory is Dictionary or not Kyoto.contacts_match_source(inventory, contacts.world):
			printerr("Stale Kyoto contact inventory")
			ok = false
	else:
		var inventory := Resource.new()
		inventory.set_meta("world_bytes", var_to_bytes(contacts.world))
		ok = ResourceSaver.save(result, Kyoto.SKYLINE_PATH) == OK and \
			ResourceSaver.save(inventory, Kyoto.CONTACTS_PATH, ResourceSaver.FLAG_COMPRESS) == OK
	print("Kyoto skylines and contacts: ", "verified" if check and ok else ("baked" if ok else "failed"))
	quit(0 if ok else 1)
