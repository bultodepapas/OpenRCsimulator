extends RefCounted
## Pure admission of atomic direct-light groups over a detached per-world snapshot.
## Each cost key names a typed scope, e.g. world/spot, receiver/turf/spot or view/pilot/spot.
## Receipts describe selection only. The coordinator must validate actual owner bindings before publishing.

const MAX_GROUPS := 2048
const MAX_SCOPES := 8192
const MAX_GROUP_SCOPES := 256 # Both native types can each overlap 96 exact receivers plus the views.
const MAX_COUNT := 65535


static func select(groups: Array, level: int, limits: Dictionary, fixed: Dictionary = {}, explain := false) -> Dictionary:
	if level < 1 or level > 5 or groups.size() > MAX_GROUPS or limits.size() > MAX_SCOPES or fixed.size() > limits.size():
		return _failure("invalid_envelope")
	for scope: Variant in limits:
		if not _key_valid(scope) or not _count_valid(limits[scope]):
			return _failure("invalid_limit")
	for scope: Variant in fixed:
		if not limits.has(scope) or not _count_valid(fixed[scope]) or fixed[scope] > limits[scope]:
			return _failure("fixed_overflow")
	var used := fixed.duplicate()
	var ranked: Array[Dictionary] = []
	var seen := {}
	var denied := {}
	for group: Variant in groups:
		if not group is Dictionary or not _group_valid(group):
			return _failure("invalid_group")
		var id: String = group.id
		if seen.has(id):
			return _failure("duplicate_id")
		seen[id] = true
		var native_count := 0
		for scope: Variant in group.costs:
			var cost: Variant = group.costs[scope]
			if not limits.has(scope) or not _count_valid(cost) or cost == 0:
				return _failure("invalid_cost")
			if scope in ["world/spot", "world/omni"]:
				native_count += int(cost)
		if native_count == 0:
			return _failure("missing_world_cost")
		if not group.get("enabled", true):
			denied[id] = "inactive"
		elif level < int(group.minimum):
			denied[id] = "tier"
		elif not group.get("relevant", true):
			denied[id] = "irrelevant"
		else:
			var reservation := int(group.get("reservation", 0))
			var coverage := clampf(float(group.get("coverage", 0.0)), 0.0, 1.0)
			ranked.append({"id": id, "costs": group.costs, "reservation": reservation if reservation else 4,
				"importance": group.importance, "target": group.get("target", false),
				"bucket": mini(15, floori(16.0 * coverage / native_count)), "incumbent": group.get("incumbent", false)})
	ranked.sort_custom(_higher_rank)
	var grants := {}
	for group: Dictionary in ranked:
		var costs: Dictionary = group.costs
		var blocker := ""
		for scope: String in costs:
			if int(used.get(scope, 0)) + int(costs[scope]) > int(limits[scope]):
				# Prefer the world ceiling to a redundant full shared-view ceiling.
				if blocker.is_empty() or (scope.begins_with("world/") and blocker.begins_with("view/")) \
						or (scope < blocker and not (scope.begins_with("view/") and blocker.begins_with("world/"))):
					blocker = scope
		if not blocker.is_empty():
			denied[group.id] = blocker
			continue
		for scope: String in costs:
			used[scope] = int(used.get(scope, 0)) + int(costs[scope])
		grants[group.id] = true
	var result := {"ok": true, "reason": "", "grants": grants, "denied": denied, "used": used}
	if explain:
		var fixtures := {}
		for group: Dictionary in groups:
			fixtures[group.id] = {"minimum": group.minimum, "importance": group.importance,
				"reservation": group.get("reservation", 0), "costs": group.costs.duplicate(),
				"decision": denied.get(group.id, "granted")}
		for i in ranked.size():
			var group := ranked[i]
			fixtures[group.id].merge({"rank": i + 1, "target": group.target,
				"coverage_bucket_per_light": group.bucket, "incumbent": group.incumbent})
		result["fixtures"] = fixtures
	return result


static func _higher_rank(a: Dictionary, b: Dictionary) -> bool:
	if a.reservation != b.reservation: return a.reservation < b.reservation
	if a.importance != b.importance: return a.importance < b.importance
	if a.target != b.target: return a.target
	if a.bucket != b.bucket: return a.bucket > b.bucket
	if a.incumbent != b.incumbent: return a.incumbent
	return a.id < b.id


static func _group_valid(group: Dictionary) -> bool:
	if not _key_valid(group.get("id")) or not group.get("costs") is Dictionary or group.costs.size() > MAX_GROUP_SCOPES:
		return false
	for key: String in ["importance", "minimum"]:
		if not group.get(key) is int or int(group[key]) < 1 or int(group[key]) > 5: return false
	for key: String in ["enabled", "relevant", "target", "incumbent"]:
		if not group.get(key, false) is bool: return false
	var reserved: Variant = group.get("reservation", 0)
	var coverage: Variant = group.get("coverage", 0.0)
	return reserved is int and int(reserved) >= 0 and int(reserved) <= 3 \
		and typeof(coverage) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(coverage))


static func _key_valid(key: Variant) -> bool:
	return key is String and not key.is_empty() and key.length() <= 240


static func _count_valid(value: Variant) -> bool:
	return value is int and value >= 0 and value <= MAX_COUNT


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "grants": {}, "denied": {}, "used": {}}
