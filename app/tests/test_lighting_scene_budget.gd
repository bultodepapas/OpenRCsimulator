extends SceneTree

const Selector := preload("res://render/lighting/scene_light_selector.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Budget := preload("res://render/lighting/lighting_scene_budget.gd")

class Probe:
	extends RefCounted
	var stable_id := ""
	var budget: Variant = null
	var grant := {"spill_lights": 0, "vfx_anchors": 0}
	var events: Array = []
	var peers: Array = []
	var cap := 2
	var over_cap_callbacks := 0
	var reentrant_request: Dictionary = {}
	var reenter_once := false
	var on_next_grant := Callable()

	func _init(id: String, event_log: Array = []) -> void:
		stable_id = id
		events = event_log

	func apply_scene_budget(value: Dictionary) -> void:
		grant = value.duplicate(true)
		events.append({"id": stable_id, "grant": grant.duplicate(true)})
		var spill_total := 0
		var vfx_total := 0
		for peer: Probe in peers:
			spill_total += int(peer.grant.spill_lights)
			vfx_total += int(peer.grant.vfx_anchors)
		if spill_total > cap or vfx_total > cap:
			over_cap_callbacks += 1
		if on_next_grant.is_valid():
			var invoke := on_next_grant
			on_next_grant = Callable()
			invoke.call()
		if reenter_once and budget != null:
			reenter_once = false
			budget.submit(self, reentrant_request)


var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_world_identity()
	_test_ranking_and_revocation_order()
	_test_stable_id_tie_break()
	_test_quality_changes_and_bounds()
	_test_fitted_tape_reservation()
	_test_unregister_and_weak_cleanup()
	_test_reentrant_submission()
	_test_peer_removal(false)
	_test_peer_removal(true)
	_test_direct_groups()
	_test_managed_aircraft_limits()
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		var setting := "rendering/limits/cluster_builder/max_clustered_elements"
		var previous: Variant = ProjectSettings.get_setting(setting)
		var previous_level := ScenePolicy.level
		ScenePolicy.level = 5
		ProjectSettings.set_setting(setting, 32)
		var limits: Dictionary = ScenePolicy.field_limits(Vector2i.ZERO).limits
		_check("Maximum respects a smaller packaged cluster capacity", limits["world/spot"] == 32 and limits["world/omni"] == 32)
		ProjectSettings.set_setting(setting, 512)
		limits = ScenePolicy.field_limits(Vector2i.ZERO).limits
		_check("Maximum exposes the full packaged cluster capacity", limits["world/spot"] == 512 and limits["world/omni"] == 512)
		ScenePolicy.level = 4
		_check("Decorative keeps its lower budget on the same package", ScenePolicy.field_limits(Vector2i.ZERO).limits["world/spot"] == 32)
		ProjectSettings.set_setting(setting, previous)
		ScenePolicy.level = previous_level
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var object_setting := "rendering/limits/opengl/max_lights_per_object"
		var prior_object: Variant = ProjectSettings.get_setting(object_setting)
		var prior_level := ScenePolicy.level
		ScenePolicy.level = 5
		ProjectSettings.set_setting(object_setting, 12)
		var envelope := ScenePolicy.field_limits(Vector2i.ZERO)
		_check("Compatibility Maximum uses packaged world and receiver capacities", envelope.paired == 12
			and envelope.limits["world/spot"] == int(ProjectSettings.get_setting_with_override("rendering/limits/opengl/max_renderable_lights")))
		ProjectSettings.set_setting(object_setting, prior_object)
		ScenePolicy.level = prior_level
	print("lighting scene budget checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_fitted_tape_reservation() -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var fitted := Probe.new("fitted")
	var stock := Probe.new("stock")
	budget.register_owner(fitted, fitted.stable_id, Budget.PUBLISH_METHOD, true)
	budget.register_owner(stock, stock.stable_id)
	budget.submit(fitted, _request(0, 1.0, 20, 20))
	budget.submit(stock, _request(0, 5.0, 20, 20))
	_check("Standard fitted owner adds one tape, while VFX stays capped", fitted.grant.spill_lights == 3
		and fitted.grant.vfx_anchors == 2 and stock.grant.spill_lights == 0 and budget.receipt().spill_limit == 3)
	budget.submit(stock, _request(1, 5.0, 20, 20))
	_check("a higher-ranked stock owner cannot spend the fitted slot", stock.grant.spill_lights == 2 and fitted.grant.spill_lights == 0 and budget.receipt().spill_limit == 2)
	budget.set_quality("high")
	budget.submit(fitted, _request(2, 1.0, 20, 20))
	_check("High fitted owner can present both strips inside the existing world cap", fitted.grant.spill_lights == 4 and stock.grant.spill_lights == 0 and budget.receipt().spill_limit == 4)
	var flash := _request(2, 1.0, 2, 0)
	flash["strobe"] = true
	budget.submit(fitted, flash)
	flash.priority = 3
	budget.submit(stock, flash)
	_check("one world flash slot follows owner ranking", stock.grant.has("strobe") and not fitted.grant.has("strobe"))
	budget.set_quality("low")
	_check("Low withdraws fitted grants and the world flash slot", fitted.grant.spill_lights == 0 and not stock.grant.has("strobe") and budget.receipt().spill_limit == 0)
	budget.unregister_owner(fitted)
	budget.unregister_owner(stock)


func _test_world_identity() -> void:
	var shared_world := World3D.new()
	var isolated_world := World3D.new()
	var view_a := SubViewport.new()
	var view_b := SubViewport.new()
	view_a.world_3d = shared_world
	view_b.world_3d = shared_world
	var budget_a = Budget.for_world(view_a.world_3d)
	var budget_b = Budget.for_world(view_b.world_3d)
	var budget_isolated = Budget.for_world(isolated_world)
	_check("viewports sharing World3D share a coordinator", budget_a == budget_b)
	_check("separate World3D resources isolate coordinators", budget_a != budget_isolated)
	var shared_owners: Array[Probe] = []
	var isolated_owners: Array[Probe] = []
	for index in range(3):
		var shared_owner := Probe.new("owner-%d" % index)
		var isolated_owner := Probe.new("owner-%d" % index)
		shared_owners.append(shared_owner)
		isolated_owners.append(isolated_owner)
		var shared_budget = budget_a if index % 2 == 0 else budget_b
		_check("shared-world owner %d registers" % index,
			shared_budget.register_owner(shared_owner, shared_owner.stable_id))
		_check("isolated-world owner %d registers" % index,
			budget_isolated.register_owner(isolated_owner, isolated_owner.stable_id))
		shared_budget.submit(shared_owner, _request(0, float(index), 1, 0))
		budget_isolated.submit(isolated_owner, _request(0, float(index), 1, 0))
	_check("shared viewports use one combined cap while a separate World3D has its own",
		_count_granted(shared_owners, "spill_lights") == 2
			and _count_granted(isolated_owners, "spill_lights") == 2)
	for owner: Probe in shared_owners:
		budget_a.unregister_owner(owner)
	for owner: Probe in isolated_owners:
		budget_isolated.unregister_owner(owner)
	view_a.free()
	view_b.free()
	shared_world = null
	isolated_world = null
	budget_a = null
	budget_b = null
	budget_isolated = null
	Budget._prune_world_registry()
	_check("weak World3D registry prunes abandoned coordinators",
		Budget._world_registry.is_empty())


func _test_ranking_and_revocation_order() -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var events: Array = []
	var far := Probe.new("far", events)
	var middle := Probe.new("middle", events)
	var near := Probe.new("near", events)
	var preferred := Probe.new("preferred", events)
	var peers: Array = [far, middle, near, preferred]
	for owner: Probe in peers:
		owner.peers = peers
		owner.cap = 2
		_check("owner %s registers" % owner.stable_id, budget.register_owner(owner, owner.stable_id))
	# Submit out of rank order. Standard grants two independent spill/VFX requests.
	budget.submit(far, _request(0, 90.0, 1, 1))
	budget.submit(middle, _request(0, 20.0, 1, 1))
	budget.submit(near, _request(0, 10.0, 1, 1))
	_check("nearest owners receive equal-priority grants", near.grant.spill_lights == 1
		and middle.grant.spill_lights == 1 and far.grant.spill_lights == 0)
	_check("spill and VFX have independent scene caps", near.grant.vfx_anchors == 1
		and middle.grant.vfx_anchors == 1 and far.grant.vfx_anchors == 0)
	# A higher stable priority wins even at a greater distance. The displaced owner is
	# synchronously revoked before the preferred owner is enabled.
	events.clear()
	budget.submit(preferred, _request(10, 500.0, 1, 1))
	_check("higher priority outranks distance", preferred.grant.spill_lights == 1
		and near.grant.spill_lights == 1 and middle.grant.spill_lights == 0)
	var displaced_revoke := _event_index(events, "middle", 0)
	var preferred_grant := _event_index(events, "preferred", 1)
	_check("revocations publish before new grants", displaced_revoke >= 0 and preferred_grant > displaced_revoke)
	_check("synchronous publish never transiently exceeds either cap",
		peers.all(func(owner: Probe) -> bool: return owner.over_cap_callbacks == 0))
	var receipt: Dictionary = budget.receipt()
	_check("receipt reports limits and stable ranked rows", receipt.spill_limit == 2
		and receipt.vfx_anchor_limit == 2 and receipt.grants.size() == 4
		and receipt.grants[0].stable_id == "preferred")
	budget.unregister_owner(far)
	budget.unregister_owner(middle)
	budget.unregister_owner(near)
	budget.unregister_owner(preferred)
	budget = null
	world = null


func _test_stable_id_tie_break() -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var owners: Array[Probe] = [Probe.new("c"), Probe.new("b"), Probe.new("a")]
	for owner: Probe in owners:
		_check("stable tie owner %s registers" % owner.stable_id,
			budget.register_owner(owner, owner.stable_id))
		budget.submit(owner, _request(4, 12.0, 1, 0))
	_check("equal priority and distance use stable ID, independent of submission order",
		owners[0].grant.spill_lights == 0 and owners[1].grant.spill_lights == 1
			and owners[2].grant.spill_lights == 1)
	var receipt: Dictionary = budget.receipt()
	_check("receipt rows follow the same stable tie order",
		receipt.grants[0].stable_id == "a" and receipt.grants[1].stable_id == "b"
			and receipt.grants[2].stable_id == "c")
	for owner: Probe in owners:
		budget.unregister_owner(owner)
	budget = null
	world = null


func _test_quality_changes_and_bounds() -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var owners: Array[Probe] = []
	for index in range(5):
		var owner := Probe.new("q%d" % index)
		owners.append(owner)
		_check("quality owner %d registers" % index, budget.register_owner(owner, owner.stable_id))
		budget.submit(owner, _request(0, float(index), 1, 1))
	_check("Standard independently caps each category at two",
		_count_granted(owners, "spill_lights") == 2 and _count_granted(owners, "vfx_anchors") == 2)
	_check("High independently raises both caps to four", budget.set_quality("high")
		and _count_granted(owners, "spill_lights") == 4 and _count_granted(owners, "vfx_anchors") == 4)
	_check("Low synchronously revokes all decorative grants", budget.set_quality("low")
		and _count_granted(owners, "spill_lights") == 0 and _count_granted(owners, "vfx_anchors") == 0)
	_check("invalid quality leaves the accepted quality unchanged",
		not budget.set_quality("ultra") and budget.quality() == "low")
	_check("per-owner request counts clamp to two", budget.set_quality("high")
		and budget.submit(owners[0], _request(0, 0.0, 99, 99)) == {"spill_lights": 2, "vfx_anchors": 2})
	for owner: Probe in owners:
		budget.unregister_owner(owner)
	budget = null
	world = null


func _test_unregister_and_weak_cleanup() -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var events: Array = []
	var first := Probe.new("first", events)
	var second := Probe.new("second", events)
	_check("unregister fixture registers", budget.register_owner(first, "first") and budget.register_owner(second, "second"))
	budget.submit(first, _request(1, 1.0, 1, 1))
	budget.submit(second, _request(0, 2.0, 2, 2))
	_check("fixture starts with both owners granted", first.grant.spill_lights == 1 and second.grant.spill_lights == 1)
	var event_start := events.size()
	budget.unregister_owner(first)
	_check("unregister publishes zero to the departing owner", first.grant.spill_lights == 0 and first.grant.vfx_anchors == 0)
	_check("unregister immediately frees capacity for the next owner", second.grant.spill_lights == 2
		and second.grant.vfx_anchors == 2 and budget.registered_owner_count() == 1)
	var first_revoke := _event_index_from(events, "first", 0, event_start)
	var second_increase := _event_index_from(events, "second", 2, event_start)
	_check("unregister callback happens before the replacement grant", first_revoke >= 0 and second_increase > first_revoke)
	budget.unregister_owner(second)
	first = null
	second = null

	var weak_owner_ref: WeakRef = _register_ephemeral(budget)
	_check("registry stores weak owner references", weak_owner_ref.get_ref() == null)
	_check("query prunes a dead owner and its stale grant", budget.registered_owner_count() == 0
		and budget.receipt().registered_owners == 0)
	budget = null
	world = null


func _test_reentrant_submission() -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var owner := Probe.new("reentrant")
	owner.budget = budget
	_check("reentrant owner registers", budget.register_owner(owner, owner.stable_id))
	owner.reenter_once = true
	owner.reentrant_request = _request(2, 0.0, 1, 1)
	var result: Dictionary = budget.submit(owner, _request(1, 2.0, 1, 1))
	_check("callback-triggered submit is bounded and reconciled", result.spill_lights == 1
		and result.vfx_anchors == 1 and owner.grant == result)
	budget.unregister_owner(owner)
	budget = null
	world = null


func _test_peer_removal(replace_registration: bool) -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var events := []
	var first := Probe.new("first", events)
	var peer := Probe.new("peer", events)
	budget.set_quality("high")
	budget.register_owner(first, first.stable_id)
	budget.register_owner(peer, peer.stable_id)
	budget.submit(first, _request(1, 1.0, 2, 0))
	budget.submit(peer, _request(0, 1.0, 2, 0))
	first.on_next_grant = func() -> void:
		budget.unregister_owner(peer)
		if replace_registration:
			budget.register_owner(peer, "replacement")
			budget.submit(peer, _request(0, 1.0, 0, 1))
	events.clear()
	budget.set_quality("low")
	_check("removed peer receives exactly one revoke", events.size() == 2)
	budget.set_quality("high")
	_check("retired peer cannot regain its old request", peer.grant.spill_lights == 0
		and peer.grant.vfx_anchors == int(replace_registration))
	var receipt: Dictionary = budget.receipt()
	_check("receipt matches surviving registrations", receipt.registered_owners == 1 + int(replace_registration)
		and receipt.grants.size() == receipt.registered_owners
		and receipt.grants.all(func(row: Dictionary) -> bool: return row.stable_id != "peer"))
	budget.unregister_owner(first)
	budget.unregister_owner(peer)


func _spot(id: String, count: int, minimum: int, reservation: int, receiver := "turf") -> Dictionary:
	var costs := {"world/spot": count, "view/pilot/spot": count}
	costs["receiver/%s/spot" % receiver] = count
	return {"id": id, "importance": minimum, "minimum": minimum, "reservation": reservation, "costs": costs}


func _test_direct_groups() -> void:
	var limits := {"world/spot": 12, "receiver/turf/spot": 8, "receiver/shelter/spot": 8, "view/pilot/spot": 12}
	var groups := [_spot("landing", 2, 1, 1), _spot("nav", 2, 2, 2), _spot("threshold", 2, 2, 3),
		_spot("field-west", 1, 2, 0), _spot("field-east", 1, 2, 0), _spot("accent", 1, 5, 0, "shelter")]
	var result := Selector.select(groups, 1, limits)
	_check("essential activates just the installed landing pair", result.ok and result.grants.keys() == ["landing"])
	result = Selector.select(groups, 5, limits)
	_check("maximum serves nine spots across disjoint receivers", result.ok and result.grants.size() == 6
		and result.used["world/spot"] == 9 and result.used["receiver/turf/spot"] == 8)
	groups[-1] = _spot("accent", 1, 5, 0)
	result = Selector.select(groups, 5, limits)
	_check("full turf rejects the decorative light at its limiting scope",
		result.grants.size() == 5 and result.denied == {"accent": "receiver/turf/spot"})
	var explained := Selector.select(groups, 5, limits, {}, true)
	_check("capture receipts explain the applied order and limiting resource", not result.has("fixtures")
		and explained.grants == result.grants and explained.fixtures.landing.rank == 1
		and explained.fixtures.accent.decision == "receiver/turf/spot"
		and explained.fixtures.accent.costs["world/spot"] == 1)
	groups.reverse()
	_check("input order cannot change decisions", Selector.select(groups, 5, limits) == result)
	limits["world/spot"] = 3
	result = Selector.select(groups, 5, limits)
	_check("one remaining slot skips both functional pairs and serves a single",
		result.grants.size() == 2 and result.grants.has("landing") and result.grants.has("field-east"))
	_check("unconverted usage over cap fails closed", not Selector.select(groups, 1, limits, {"world/spot": 4}).ok)
	_check("duplicate fixture keys refuse the snapshot", not Selector.select([groups[0], groups[0]], 5, limits).ok)
	groups[0].costs["unsupported"] = 1
	_check("unknown scope refuses the snapshot", not Selector.select(groups, 5, limits).ok)
	var a := _spot("a", 1, 3, 0)
	var b := _spot("b", 1, 3, 0)
	limits["world/spot"] = 1
	a.coverage = 0.25
	b.coverage = 0.5
	a.incumbent = true
	_check("coverage precedes incumbency", Selector.select([a, b], 3, limits).grants == {"b": true})
	a.target = true
	_check("target priority precedes coverage", Selector.select([a, b], 3, limits).grants == {"a": true})
	b.target = true
	a.coverage = 0.5
	a.incumbent = false
	b.incumbent = true
	_check("incumbent breaks an equal bucket tie", Selector.select([a, b], 3, limits).grants == {"b": true})
	b.enabled = false
	_check("incumbency never keeps an inactive source", Selector.select([a, b], 3, limits).grants == {"a": true})


func _test_managed_aircraft_limits() -> void:
	var world := World3D.new()
	var budget = Budget.for_world(world)
	var owner := Probe.new("aircraft")
	budget.register_owner(owner, owner.stable_id, Budget.PUBLISH_METHOD, true)
	budget.set_quality("low")
	var request := _request(0, 1.0, 4, 2)
	request.strobe = true
	ScenePolicy.level = 5
	ScenePolicy.inherited_aircraft_quality = true
	var actual: Dictionary = budget.submit(owner, request)
	_check("managed maximum admits inherited-Low spill while effects remain off",
		actual.spill_lights == 4 and actual.vfx_anchors == 0 and actual.has("strobe"))
	ScenePolicy.inherited_aircraft_quality = false
	actual = budget.submit(owner, request)
	_check("explicit Low gates aircraft spill in managed mode", actual.spill_lights == 0 and not actual.has("strobe"))
	ScenePolicy.level = 2
	ScenePolicy.inherited_aircraft_quality = true
	budget.set_quality("standard")
	actual = budget.submit(owner, request)
	_check("managed nearby spends just two slots without the legacy fitted supplement",
		actual.spill_lights == 2 and actual.vfx_anchors == 2 and not actual.has("strobe"))
	budget.unregister_owner(owner)
	ScenePolicy.level = 0
	ScenePolicy.inherited_aircraft_quality = false


func _register_ephemeral(budget: Variant) -> WeakRef:
	var owner := Probe.new("ephemeral")
	var owner_ref: WeakRef = weakref(owner)
	budget.register_owner(owner, "ephemeral")
	budget.submit(owner, _request(0, 0.0, 1, 1))
	return owner_ref


func _request(priority: int, distance_m: float, spill_lights: int, vfx_anchors: int) -> Dictionary:
	return {"priority": priority, "distance_m": distance_m,
		"spill_lights": spill_lights, "vfx_anchors": vfx_anchors}


func _count_granted(owners: Array, field: String) -> int:
	var total := 0
	for owner_value: Variant in owners:
		total += int(owner_value.grant.get(field, 0))
	return total


func _event_index(events: Array, id: String, spill_grant: int) -> int:
	return _event_index_from(events, id, spill_grant, 0)


func _event_index_from(events: Array, id: String, spill_grant: int, start: int) -> int:
	for index in range(start, events.size()):
		var event: Dictionary = events[index]
		var grant: Dictionary = event.get("grant", {})
		if str(event.get("id", "")) == id and int(grant.get("spill_lights", -1)) == spill_grant:
			return index
	return -1


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)
