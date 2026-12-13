extends SceneTree
## Rendered Metal regression for overlapping sky-layer requests and the opaque readback retry.

const CloudMap := preload("res://render/cloud_shadow_map.gd")
const SEEDS := [1659, 1661, 1663, 1667]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_driver_name() != "metal":
		printerr("Cloud bake scheduling requires rendered Metal.")
		quit(2)
		return
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://render/sky.gdshader")
	CloudMap.apply_sky(sky, SEEDS)
	var first: SubViewport = CloudMap._tiles[SEEDS[0]].viewport
	if not first.transparent_bg or CloudMap._tiles[SEEDS[3]].has("viewport"):
		_fail("Expected a transparent first bake and a queued fourth seed.")
		return
	# A white producer fails the seed-specific pixel check and exercises the retry.
	first.get_child(0).material = null
	var old_token: int = CloudMap._tiles[SEEDS[3]].token
	CloudMap.apply_sky(sky, SEEDS.slice(0, 3))
	CloudMap.apply_sky(sky, SEEDS)
	var new_token: int = CloudMap._tiles[SEEDS[3]].token
	if new_token == old_token:
		_fail("Re-requested seed retained the canceled bake token.")
		return
	var opaque_retry_seen := false
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await RenderingServer.frame_post_draw
		var tile: Dictionary = CloudMap._tiles[SEEDS[0]]
		var viewport := tile.get("viewport") as SubViewport
		if tile.attempts == 2 and is_instance_valid(viewport) and not viewport.transparent_bg:
			opaque_retry_seen = true
		if SEEDS.all(func(seed: int) -> bool: return CloudMap.baked(seed)):
			break
	for seed: int in SEEDS:
		if not CloudMap.baked(seed) or int(CloudMap._tiles[seed].attempts) != (2 if seed == SEEDS[0] else 1):
			_fail("Unexpected readiness or attempt count for seed %d." % seed)
			return
	if not opaque_retry_seen or CloudMap._tiles[SEEDS[3]].token != new_token:
		_fail("Missing opaque retry or stale publication.")
		return
	print("Metal cloud bake scheduling passed")
	quit(0)

func _fail(message: String) -> void:
	printerr(message)
	quit(1)
