extends RefCounted
## DT-MAC-06b C2/C5b: periodic noise tiles shared by ground, near grass and sky. The analytic path stays
## active until a cooked image or HDR readback passes seed-specific checks and publishes an RG16F texture.
## The checks detect blank, wrong-seed and implausible samples; they do not prove every pixel or displayed frame.
## At most MAX_TILES are retained, including failures. Disabling both modes cancels
## in-flight work and releases every tile. Removing the last live consumer also
## releases them. A failed seed remains analytic until either release.

const ENVIRONMENT_KEY := "OPENRC_CLOUD_SHADOW_MAP"
const GROUND_ENVIRONMENT_KEY := "OPENRC_CLOUD_SHADOW_MAP_GROUND"
const SKY_ENVIRONMENT_KEY := "OPENRC_CLOUD_SHADOW_MAP_SKY"
const CLASSIC_BODY_KEY := "OPENRC_CLASSIC_CLOUD_BODY"
## PERF-SKY-01: "analytic" returns layered skies to per-pixel cloud noise (body and fine relief octaves).
const LAYERED_TILES_KEY := "OPENRC_LAYERED_CLOUD_TILES"
const STOCK_SEED := 1253
const STOCK_TILE := "res://assets/sky/cloud-cache/1253.res"
const STOCK_RECIPE := 1
const SIZE := 2048
const MAX_TILES := 4
const BAKE_FRAMES := 3
const MAX_ATTEMPTS := 2
const SAMPLE_COUNT := 16
const SAMPLE_TOLERANCE := 0.02
const SHADER := preload("res://render/cloud_shadow_map.gdshader")
const SkyMirror := preload("res://render/sun/sky_mirror.gd")

# seed -> {status: pending|ready|failed, attempts, failure, texture}
static var _tiles: Dictionary = {}
# instance id (or id:slot) -> {material: WeakRef, seed, mode, slot, status}; weak references only.
static var _consumers: Dictionary = {}
static var _settings: Dictionary = {}
static var _generation := 0
static var _registrations := 0
static var _bake_serial := 0
static var _next_metal_bake_frame := 0
static var _capacity_waiting := false
static var _capacity_generation := -1
static var _watching_capacity := false
const PRUNE_EVERY := 64


static func _environment() -> Dictionary:
	return {global = OS.get_environment(ENVIRONMENT_KEY), ground = OS.get_environment(GROUND_ENVIRONMENT_KEY),
		sky = OS.get_environment(SKY_ENVIRONMENT_KEY)}


static func _requested(environment: Dictionary, mode: String) -> bool:
	var value := str(environment.get(mode, ""))
	if value == "0" or value == "1":
		return value == "1"
	value = str(environment.global)
	if value == "0" or value == "1":
		return value == "1"
	return DisplayServer.get_name() != "headless"


## True when at least one mode is requested. Per-mode settings inherit the global setting when unset.
static func enabled() -> bool:
	var environment := _environment()
	return _requested(environment, "ground") or _requested(environment, "sky")


static func classic_body_requested() -> bool:
	return OS.get_environment(CLASSIC_BODY_KEY) in ["", "cached"]


static func layered_tiles_requested() -> bool:
	return OS.get_environment(LAYERED_TILES_KEY) in ["", "cached"]


## Return only a published, validated texture. A first request starts an asynchronous bake and returns null.
static func texture_for(seed: int) -> Texture2D:
	_sync_settings()
	if not enabled():
		return null
	var tile := _ensure_tile(seed)
	return tile.get("texture") if tile.get("status", "") == "ready" else null


## A ready tile passed the sampled image check.
static func baked(seed: int) -> bool:
	return _tiles.get(seed, {}).get("status", "") == "ready"


## Keep this binding current across seed and mode changes. Pending/failed/capacity cases use analytic noise.
## `mode` identifies the consumer, not a different tile: both modes share a validated texture for each seed.
static func apply(mat: ShaderMaterial, seed: int, mode: String = "ground", slot: int = 0) -> void:
	var bound := _bind(mat, seed, mode, slot)
	if bound.is_empty():
		_retry_capacity()
		return
	if bound.has("previous"):
		_release_if_abandoned(int(bound.previous))
	_sync_consumer(bound.id)
	_retry_capacity()


## Register or retarget one consumer without touching the tile cache. Returns {} when nothing is bound, else
## {id, previous?}, where `previous` is the seed this consumer just abandoned. Audit 2026-11-19 F28: a batch
## retargets every slot first, so admission and eviction see the complete desired owner set.
static func _bind(mat: ShaderMaterial, seed: int, mode: String, slot: int) -> Dictionary:
	if not is_instance_valid(mat) or mode not in ["ground", "sky"] or slot < 0 or slot >= MAX_TILES \
			or (slot > 0 and mode != "sky"):
		return {}
	_sync_settings()
	var id: Variant = _consumer_key(mat, slot)
	if not _requested(_settings, mode):
		_disable_consumer(id, mat, slot)
		return {}
	var bound := {id = id}
	var entry: Dictionary = _consumers.get(id, {})
	if not entry.is_empty() and entry.material.get_ref() != mat:
		_consumers.erase(id)
		entry = {}
		_generation += 1
	if entry.is_empty():
		_registrations += 1
		if _registrations % PRUNE_EVERY == 0:
			_prune_consumers()
		entry = {material = weakref(mat), seed = seed, mode = mode, slot = slot, status = ""}
		_consumers[id] = entry
		_generation += 1
	elif int(entry.seed) != seed or str(entry.mode) != mode:
		if int(entry.seed) != seed:
			bound.previous = int(entry.seed)
		entry.seed = seed
		entry.mode = mode
		_generation += 1
	return bound


## SA-10: an abandoned bake is wasted GPU work and blocks a cache slot; ready/failed tiles stay warm until a new
## seed needs their slot (_reclaim_unreferenced).
static func _release_if_abandoned(seed: int) -> void:
	if _tiles.get(seed, {}).get("status", "") == "pending" and not _seed_referenced(seed):
		_release_tile(seed)


## Bind up to MAX_TILES distinct eligible sky-layer seeds. Extra layers remain analytic.
## Clearing unused slots also removes stale bindings after a preset change.
## Audit 2026-11-19 F28: every slot is retargeted before any tile is admitted or evicted. Rebinding slot by slot
## made a shifted set ([A,B,C,D] -> [E,A,B,C]) evict and rebake every retained tile; now only D goes.
static func apply_sky(mat: ShaderMaterial, seeds: Array) -> void:
	if not is_instance_valid(mat):
		return
	if _set_parameter(mat, "classic_cloud_body_cached", classic_body_requested()):
		_generation += 1
	if _set_parameter(mat, "layered_cloud_tiles", layered_tiles_requested()):
		_generation += 1
	var unique: Array[int] = []
	for raw: Variant in seeds:
		if typeof(raw) == TYPE_INT and not unique.has(int(raw)):
			unique.append(int(raw))
	var ids: Array = []
	var abandoned: Array[int] = []
	for slot in MAX_TILES:
		if slot < unique.size():
			var bound := _bind(mat, unique[slot], "sky", slot)
			if not bound.is_empty():
				ids.append(bound.id)
				if bound.has("previous"):
					abandoned.append(int(bound.previous))
		else:
			_disable_consumer(_consumer_key(mat, slot), mat, slot)
	for seed: int in abandoned:
		_release_if_abandoned(seed)
	for id: Variant in ids:
		_sync_consumer(id)
	_retry_capacity()


static func _consumer_key(mat: ShaderMaterial, slot: int) -> Variant:
	return mat.get_instance_id() if slot == 0 else "%d:%d" % [mat.get_instance_id(), slot]


static func _slot_parameter(slot: int, suffix: String) -> String:
	if slot == 0:
		return "cloud_shadow_map" + suffix
	return "cloud_relief_map_%d%s" % [slot, suffix]


## Stop a ground consumer when the selected appearance cannot cast a cloud shadow.
static func clear_ground(mat: ShaderMaterial) -> void:
	if is_instance_valid(mat):
		_disable_consumer(_consumer_key(mat, 0), mat)
		_retry_capacity()


## Snapshot of live consumers and the seeds they require. `effective` is disabled, unused, ready, pending,
## failed, unavailable, capacity, inconsistent or mixed. Ready does not establish rendered or hardware qualification.
static func diagnostics() -> Dictionary:
	_sync_settings()
	_prune_consumers()
	_retry_capacity()
	var requested := {ground = _requested(_settings, "ground"), sky = _requested(_settings, "sky")}
	var consumers := {ground = [], sky = []}
	var required_seeds := {ground = [], sky = []}
	var ids := _consumers.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	for id in ids:
		var entry: Dictionary = _consumers[id]
		var mat := entry.material.get_ref() as ShaderMaterial
		if mat == null:
			continue
		var mode: String = entry.mode
		var seed: int = entry.seed
		var slot: int = int(entry.slot)
		var actual_enabled: bool = mat.get_shader_parameter(_slot_parameter(slot, "_enabled")) == true
		var status: String = entry.status
		var tile: Dictionary = _tiles.get(seed, {})
		if status == "ready":
			var mode_flag := "cloud_shadow_map_ground_enabled" if mode == "ground" else "cloud_shadow_map_detail_enabled"
			if not actual_enabled or (slot == 0 and mat.get_shader_parameter(mode_flag) != true) \
					or mat.get_shader_parameter(_slot_parameter(slot, "_seed")) != seed \
					or mat.get_shader_parameter(_slot_parameter(slot, "")) != tile.get("texture"):
				status = "inconsistent"
		elif actual_enabled:
			status = "inconsistent"
		if entry.has("observed_status") and entry.observed_status != status:
			_generation += 1
		entry.observed_status = status
		var binding := {seed = seed, slot = slot, status = status, enabled = actual_enabled}
		if mode == "sky" and slot == 0:
			# Binding readiness; the shader also selects by pass, solar elevation and view direction.
			binding.classic_body_bound = status == "ready" and mat.get_shader_parameter("classic_cloud_body_cached") == true \
				and mat.get_shader_parameter("layered_appearance") != true and mat.get_shader_parameter("cloud_seed") == seed
		if mode == "sky":
			binding.layered_tile_bound = status == "ready" and mat.get_shader_parameter("layered_cloud_tiles") == true \
				and mat.get_shader_parameter("layered_appearance") == true
		consumers[mode].append(binding)
		if not required_seeds[mode].has(seed):
			required_seeds[mode].append(seed)
	var effective := {}
	for mode: String in ["ground", "sky"]:
		required_seeds[mode].sort()
		var statuses := {}
		for consumer: Dictionary in consumers[mode]:
			statuses[consumer.status] = true
		if statuses.has("inconsistent"):
			effective[mode] = "inconsistent"
		elif not requested[mode]:
			effective[mode] = "disabled"
		elif consumers[mode].is_empty():
			effective[mode] = "unused"
		else:
			effective[mode] = statuses.keys()[0] if statuses.size() == 1 else "mixed"
	var seeds := []
	var tile_seeds := _tiles.keys()
	tile_seeds.sort()
	for seed: int in tile_seeds:
		var tile: Dictionary = _tiles[seed]
		seeds.append({seed = seed, status = tile.status, producer = tile.producer,
			attempts = tile.attempts, failure = tile.failure})
	return {environment = _settings.duplicate(), requested = requested, effective = effective,
		consumers = consumers, required_seeds = required_seeds, seeds = seeds, generation = _generation}


## Cheap counter for interval monitoring. Settings and freed consumers are observed on apply()/diagnostics().
static func diagnostics_generation() -> int:
	return _generation


static func _sync_settings() -> void:
	var current := _environment()
	if current == _settings:
		return
	_settings = current
	_generation += 1
	for id in _consumers.keys():
		_sync_consumer(id)
	if not _requested(_settings, "ground") and not _requested(_settings, "sky"):
		_cancel_tiles()


## Called on the main thread. Deferred and resumed bakes also check their unique token,
## so a canceled old bake cannot publish into a newly requested tile with the same seed.
static func _cancel_tiles() -> void:
	_capacity_waiting = false
	if _tiles.is_empty():
		return
	for tile: Dictionary in _tiles.values():
		var viewport: Variant = tile.get("viewport")
		if is_instance_valid(viewport):
			viewport.queue_free()
	_tiles.clear()
	_generation += 1


static func _prune_consumers() -> void:
	var removed := false
	for id in _consumers.keys():
		if _consumers[id].material.get_ref() == null:
			_consumers.erase(id)
			_generation += 1
			removed = true
	# Explicit texture_for() prewarming has no material consumers; only retire
	# that warm cache here when an actual last consumer was removed.
	if removed and _consumers.is_empty():
		_cancel_tiles()


static func _sync_consumer(id: Variant) -> void:
	var entry: Dictionary = _consumers.get(id, {})
	if entry.is_empty():
		return
	var mat := entry.material.get_ref() as ShaderMaterial
	if mat == null:
		_consumers.erase(id)
		_generation += 1
		return
	var mode: String = entry.mode
	var seed: int = entry.seed
	var slot: int = int(entry.slot)
	if not _requested(_settings, mode):
		_disable_consumer(id, mat, slot)
		return
	var status: String
	var texture: Texture2D = null
	var tile := _ensure_tile(seed)
	status = str(tile.get("status", "capacity"))
	if status == "capacity":
		_capacity_waiting = true
	if status == "ready":
		texture = tile.texture
	var changed := str(entry.status) != status
	entry.status = status
	# Disable first so a changed seed cannot observe an old tile, even during an update.
	var enabled_parameter := _slot_parameter(slot, "_enabled")
	var texture_parameter := _slot_parameter(slot, "")
	var seed_parameter := _slot_parameter(slot, "_seed")
	if status != "ready" or mat.get_shader_parameter(seed_parameter) != seed \
			or mat.get_shader_parameter(texture_parameter) != texture:
		changed = _set_parameter(mat, enabled_parameter, false) or changed
	changed = _set_parameter(mat, texture_parameter, texture) or changed
	changed = _set_parameter(mat, seed_parameter, seed) or changed
	if slot == 0:
		changed = _set_parameter(mat, "cloud_shadow_map_ground_enabled", _requested(_settings, "ground")) or changed
		changed = _set_parameter(mat, "cloud_shadow_map_detail_enabled", _requested(_settings, "sky")) or changed
	if status == "ready":
		changed = _set_parameter(mat, enabled_parameter, true) or changed
	if changed:
		# This transition is counted here. Remember it so the next diagnostic
		# snapshot does not count the same internal publication a second time.
		# A later mismatch in the actual material still becomes inconsistent.
		entry.observed_status = status
		_generation += 1


## Disabled modes retain no weak references. A later apply registers a material again if it is re-enabled.
static func _disable_consumer(id: Variant, mat: ShaderMaterial, slot: int = 0) -> void:
	var changed := false
	var enabled_parameter := _slot_parameter(slot, "_enabled")
	var texture_parameter := _slot_parameter(slot, "")
	if mat.get_shader_parameter(enabled_parameter) == true:
		mat.set_shader_parameter(enabled_parameter, false)
		changed = true
	if mat.get_shader_parameter(texture_parameter) != null:
		mat.set_shader_parameter(texture_parameter, null)
		changed = true
	if _consumers.has(id):
		var previous_seed := int(_consumers[id].seed)
		_consumers.erase(id)
		changed = true
		# Prune dead weak references before deciding whether another material still
		# needs the shared cache. No callback is made from _cancel_tiles().
		_prune_consumers()
		if _consumers.is_empty():
			_cancel_tiles()
		else:
			_release_if_abandoned(previous_seed)
	if changed:
		_generation += 1


static func _set_parameter(mat: ShaderMaterial, key: String, value: Variant) -> bool:
	if mat.get_shader_parameter(key) == value:
		return false
	mat.set_shader_parameter(key, value)
	return true


static func _ensure_tile(seed: int) -> Dictionary:
	if _tiles.has(seed):
		return _tiles[seed]
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return {status = "unavailable"}
	if _tiles.size() >= MAX_TILES and not _reclaim_unreferenced(seed):
		return {} # every retained tile is still required: capacity, analytic fallback
	var tile := {status = "pending", attempts = 0, failure = "", texture = null, producer = "viewport"}
	_tiles[seed] = tile
	_generation += 1
	if seed == STOCK_SEED and classic_body_requested() and _requested(_settings, "sky") \
			and DisplayServer.get_name() != "headless" and ResourceLoader.exists(STOCK_TILE, "Image") \
			and ResourceLoader.load_threaded_request(STOCK_TILE, "Image") == OK:
		_bake_serial += 1
		tile.token = _bake_serial
		tile.producer = "cooked"
		_load_stock_tile.call_deferred(tree, _bake_serial)
	else:
		_start_bake(tree, seed)
	return tile


static func _load_stock_tile(tree: SceneTree, token: int) -> void:
	# Drain even a canceled request. The token protects a replacement tile with the same seed.
	var status := ResourceLoader.load_threaded_get_status(STOCK_TILE)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
		if _bake_is_current(STOCK_SEED, token):
			_sync_settings()
			_prune_consumers()
		status = ResourceLoader.load_threaded_get_status(STOCK_TILE)
	var image: Image
	if status in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_FAILED]:
		image = ResourceLoader.load_threaded_get(STOCK_TILE) as Image
	_sync_settings()
	_prune_consumers()
	if not _bake_is_current(STOCK_SEED, token):
		return
	if image == null or image.get_meta("cloud_seed", -1) != STOCK_SEED \
			or image.get_meta("cloud_recipe", -1) != STOCK_RECIPE \
			or image.get_format() != Image.FORMAT_RGH or image.has_mipmaps():
		_start_bake(tree, STOCK_SEED)
		return
	_complete_bake(tree, STOCK_SEED, image, "", token)


static func _seed_referenced(seed: int) -> bool:
	for entry: Dictionary in _consumers.values():
		if int(entry.seed) == seed and entry.material.get_ref() != null:
			return true
	return false


## SA-10: free one tile no live consumer requires, so obsolete seeds cannot hold every slot. Failed tiles go first,
## then pending bakes (still costing GPU work), then ready textures (a warm cache worth keeping longest).
static func _reclaim_unreferenced(requested_seed: int) -> bool:
	for status: String in ["failed", "pending", "ready"]:
		for seed: int in _tiles.keys():
			if seed != requested_seed and str(_tiles[seed].get("status", "")) == status and not _seed_referenced(seed):
				_release_tile(seed)
				return true
	return false


## Run after a complete rebind. A full cache can still donate a warm tile,
## and multiple waiters may share a single newly admitted seed.
static func _retry_capacity() -> void:
	if not _capacity_waiting:
		return
	if _capacity_generation != _generation:
		_capacity_waiting = false
		var full := false
		for id in _consumers.keys():
			var entry: Dictionary = _consumers.get(id, {})
			if entry.get("status") != "capacity":
				continue
			if full and not _tiles.has(entry.seed):
				continue
			_sync_consumer(id)
			if _capacity_waiting:
				full = true
		_capacity_generation = _generation
	if _capacity_waiting and not _watching_capacity:
		# A weak owner can disappear without another material update.
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			_watching_capacity = true
			tree.create_timer(0.5, true, false, true).timeout.connect(_check_waiting_owners)


static func _check_waiting_owners() -> void:
	_watching_capacity = false
	if _capacity_waiting:
		_sync_settings()
		_prune_consumers()
		_retry_capacity()


## Remove one tile. Its unique bake token disappears with it, so a deferred or awaiting bake cannot publish late.
static func _release_tile(seed: int) -> void:
	var tile: Dictionary = _tiles.get(seed, {})
	if tile.is_empty():
		return
	var viewport: Variant = tile.get("viewport")
	if is_instance_valid(viewport):
		viewport.queue_free()
	_tiles.erase(seed)
	_generation += 1


static func _start_bake(tree: SceneTree, seed: int) -> void:
	var tile: Dictionary = _tiles[seed]
	tile.producer = "viewport"
	tile.attempts += 1
	_bake_serial += 1
	var token := _bake_serial
	tile.token = token
	_generation += 1
	var metal := DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_driver_name() == "metal"
	if metal:
		# Each tile reads an HDR viewport back to the CPU. Spread simultaneous sky-layer
		# requests over separate process frames. Their readback waits can overlap.
		while Engine.get_process_frames() < _next_metal_bake_frame:
			await tree.process_frame
			if not _bake_is_current(seed, token):
				return
		_next_metal_bake_frame = Engine.get_process_frames() + 1
	var viewport := _create(seed, metal and int(tile.attempts) == 1)
	tile.viewport = viewport
	# Material refreshes can run during setup; attach once the root is free.
	_attach_and_bake.call_deferred(tree, viewport, seed, token)


static func _bake_is_current(seed: int, token: int) -> bool:
	var tile: Dictionary = _tiles.get(seed, {})
	return not tile.is_empty() and tile.get("status", "") == "pending" and tile.get("token", -1) == token


static func _attach_and_bake(tree: SceneTree, viewport: SubViewport, seed: int, token: int) -> void:
	_sync_settings()
	_prune_consumers()
	if not is_instance_valid(viewport):
		return
	if not _bake_is_current(seed, token) or not is_instance_valid(tree) or tree.root == null:
		viewport.queue_free()
		return
	tree.root.add_child(viewport)
	_bake(tree, viewport, seed, token)


static func _bake(tree: SceneTree, viewport: SubViewport, seed: int, token: int) -> void:
	# The wait is not evidence that the renderer displayed a frame. Recheck settings
	# on every frame, including when no material refresh observes an opt-out.
	for frame in BAKE_FRAMES:
		await tree.process_frame
		_sync_settings()
		_prune_consumers()
		if not _bake_is_current(seed, token):
			return
	var image: Image = null
	var failure := "viewport_freed"
	if is_instance_valid(viewport):
		if DisplayServer.get_name() == "headless":
			failure = "headless"
		else:
			image = viewport.get_texture().get_image()
			failure = "invalid_readback"
		viewport.queue_free()
	_complete_bake(tree, seed, image, failure, token)

static func _complete_bake(tree: SceneTree, seed: int, image: Image, failure: String, token: int = -1) -> void:
	var tile: Dictionary = _tiles.get(seed, {})
	if tile.is_empty() or tile.status != "pending" or (token >= 0 and int(tile.get("token", -1)) != token):
		return
	tile.erase("viewport")
	if image != null:
		failure = _validate_image(image, seed)
		if failure.is_empty():
			image.convert(Image.FORMAT_RGH)
			if image.get_format() == Image.FORMAT_RGH:
				var texture := ImageTexture.create_from_image(image)
				if texture != null and texture.get_size() == Vector2(SIZE, SIZE):
					tile.texture = texture
					tile.status = "ready"
					tile.failure = ""
				else:
					failure = "texture_creation"
			else:
				failure = "format_conversion"
	if tile.status == "pending":
		tile.failure = failure if not failure.is_empty() else "invalid_readback"
		if tile.attempts < MAX_ATTEMPTS and is_instance_valid(tree) and tree.root != null:
			_start_bake(tree, seed)
		else:
			tile.status = "failed"
	_generation += 1
	for id in _consumers.keys():
		if int(_consumers[id].seed) == seed:
			_sync_consumer(id)


## Compare scattered texel centers in both channels against the existing CPU cloud mirror. A tolerance
## allows half-float rounding and backend arithmetic differences without accepting a blank or wrong seed tile.
static func _validate_image(image: Image, seed: int) -> String:
	if image == null or image.is_empty() or image.get_size() != Vector2i(SIZE, SIZE):
		return "invalid_size"
	if image.get_format() not in [Image.FORMAT_RGH, Image.FORMAT_RGBH, Image.FORMAT_RGBAH,
			Image.FORMAT_RGF, Image.FORMAT_RGBF, Image.FORMAT_RGBAF]:
		return "non_hdr_format"
	for i in SAMPLE_COUNT:
		var point := _sample_point(i)
		var actual := image.get_pixel(point.x, point.y)
		var expected := _reference_sample(seed, point)
		if not is_finite(actual.r) or not is_finite(actual.g) \
				or absf(actual.r - expected.r) > SAMPLE_TOLERANCE \
				or absf(actual.g - expected.g) > SAMPLE_TOLERANCE:
			return "sample_mismatch"
	return ""


static func _sample_point(index: int) -> Vector2i:
	return Vector2i((index * 457 + 23) % SIZE, (index * 997 + 31) % SIZE)


static func _reference_sample(seed: int, point: Vector2i) -> Color:
	var cells := Vector2((float(point.x) + 0.5) * 64.0 / SIZE, (float(point.y) + 0.5) * 64.0 / SIZE)
	var low := 0.0
	for octave in 3:
		var scale := pow(2.0, octave)
		var period := int(64.0 * scale)
		var position := Vector2(fposmod(cells.x * scale, period), fposmod(cells.y * scale, period))
		low += 0.5 / scale * SkyMirror.value_noise(position, Vector2i(period, period),
			(seed + octave * 7919) & SkyMirror.MASK32)
	return Color(SkyMirror.fbm(cells, seed, Vector2.ONE), low, 0.0, 1.0)


static func _create(seed: int, keep_alpha: bool) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = "CloudShadowMap%d" % seed
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.disable_3d = true
	# Preserve the native RGBA readback on Metal. The final RGH conversion drops
	# both unused channels in one pass, and the original shader writes opaque alpha.
	viewport.transparent_bg = keep_alpha # Retry with the original opaque readback on validation failure.
	viewport.use_hdr_2d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(SIZE, SIZE)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("seed", seed)
	rect.material = material
	viewport.add_child(rect)
	return viewport
