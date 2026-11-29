extends RefCounted
## Aircraft labels for statistics. A stock suffix preserves the caller's exact scope or record ID.

const AircraftIdentity := preload("res://statistics/aircraft_identity.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")


static func display_name(id: String, fallback: String) -> String:
	if not AircraftIdentity.matches("skywalker-x8", id) \
			and not AircraftIdentity.matches("stock:skywalker-x8", id):
		return fallback
	var catalog_id := "moonrunner-x99" if Catalog.has("moonrunner-x99") else "skywalker-x8"
	var name := str(Catalog.entry(catalog_id).get("name", fallback))
	if id.begins_with("stock:"):
		name += " · " + id
	return name
