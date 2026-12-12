extends RefCounted
## Statistics may group aliases for the picker. History labels retain the exact stored ID.

const AircraftIdentity := preload("res://statistics/aircraft_identity.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")


static func picker_id(id: String) -> String:
	var aliases := AircraftIdentity.related(id)
	return _installed_alias(aliases) if aliases.size() == 2 else id


static func display_name(id: String, fallback: String) -> String:
	var aliases := AircraftIdentity.related(id)
	if aliases.size() != 2:
		return fallback
	var catalog_id := _installed_alias(aliases).trim_prefix("stock:")
	var label := str(Catalog.entry(catalog_id).get("name", fallback))
	return label + " · " + id if id.begins_with("stock:") else label


static func _installed_alias(aliases: PackedStringArray) -> String:
	return aliases[1] if Catalog.has(aliases[1].trim_prefix("stock:")) else aliases[0]
