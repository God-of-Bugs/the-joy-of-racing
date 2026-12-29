## Reusable H3 64m x 64m chunk streaming base for THE JOY OF RACING.
## Supports velocity-aware predictive loading, multi-anchor tracking, time-budgeted
## main-thread processing, threaded ResourceLoader region manifests with ref-counted
## caching/eviction, strict container mutual-exclusion invariants, and chunk-level light culling.
class_name StreetCityStreamerBase
extends Node3D

const StreetSettings := preload("res://game/core/street_settings.gd")
const Layout := preload("res://game/world/street_city_layout.gd")
const WorldRegionRegistry := preload("res://game/world/regions/world_region_registry.gd")
const WorldRegionDefinition := preload("res://game/world/regions/world_region_definition.gd")

@export var streaming_radius: int = 2
@export var anchor_streaming_radius: int = 1
@export var hysteresis_margin: float = 8.0
@export var velocity_lookahead_sec: float = 1.25
@export var max_lookahead_dist_m: float = 110.0
@export var frame_budget_usec: int = 2500
@export var max_operations_per_frame: int = 8
@export var region_warm_buffer_m: float = 128.0
@export var enable_threaded_loading: bool = true
@export var lighting_controller: Node

var _region_registry: WorldRegionRegistry = null
var _scenes: Dictionary = {} # Compatibility alias reflecting active region scenes
var _region_caches: Dictionary = {} # String region_id -> { resources, pending, failed, active_chunks, requested_paths }
var _chunk_region_owner: Dictionary = {} # Vector2i -> String region_id
var _loaded_chunks: Dictionary = {} # Vector2i -> Node3D
var _chunk_lights: Dictionary = {} # Vector2i -> Array[Node3D]
var _player_chunk: Vector2i = Vector2i(9999, 9999)
var _lookahead_chunk: Vector2i = Vector2i(9999, 9999)
var _player_node: Node3D = null
var _velocity_source: Node3D = null
var _tracked_anchors: Array[Node3D] = []
var _anchor_chunks: Dictionary = {} # int (instance_id) -> Vector2i
var _light_cull_timer: float = 0.0
var _last_load_ms: float = 0.0
var _last_unload_ms: float = 0.0
var _last_frame_stream_ms: float = 0.0
var _pending_chunks: Array[Vector2i] = []
var _pending_chunk_set: Dictionary = {} # Vector2i -> true
var _pending_unload_chunks: Array[Node3D] = []
var _pending_unload_by_coord: Dictionary = {} # Vector2i -> Node3D
var _pending_unload_coord_by_node: Dictionary = {} # int (instance_id) -> Vector2i
var _drain_spawn_next: bool = true
var _total_spawns: int = 0
var _total_unloads: int = 0
var _total_restores: int = 0
var _active_region_id: String = ""
var _last_forward_dir: Vector2 = Vector2.ZERO
var _last_sync_pos: Vector3 = Vector3.ZERO
var _last_sync_vel: Vector2 = Vector2.ZERO


func apply_platform_streaming_policy() -> void:
	if StreetSettings.is_web_platform():
		enable_threaded_loading = false


func _ready() -> void:
	apply_platform_streaming_policy()
	if _region_registry == null:
		_region_registry = WorldRegionRegistry.create_default_registry()
	_player_node = get_tree().get_first_node_in_group("player") as Node3D
	if not _player_node and get_parent():
		_player_node = get_parent().get_node_or_null("StreetPlayer") as Node3D

	var start_pos := _get_tracking_position()
	_player_chunk = Layout.world_to_chunk(start_pos)
	_lookahead_chunk = _player_chunk
	_active_region_id = _resolve_region_id_for_pos(start_pos)

	# Prewarm starting region(s) safely before synchronous initial chunk population.
	_prewarm_warm_regions_sync(start_pos)
	_preload_all_assets()
	_sync_chunks_around(_player_chunk, false, start_pos, Vector2.ZERO)


func set_region_registry(registry: WorldRegionRegistry) -> void:
	_region_registry = registry if registry else WorldRegionRegistry.create_default_registry()
	if is_inside_tree():
		_active_region_id = _resolve_region_id_for_pos(_get_tracking_position())


func get_region_registry() -> WorldRegionRegistry:
	return _region_registry


func get_active_region_id() -> String:
	return _active_region_id


func set_velocity_source(node: Node3D) -> void:
	_velocity_source = node


func _preload_all_assets() -> void:
	pass


func _get_tracking_position() -> Vector3:
	if _velocity_source and is_instance_valid(_velocity_source) and _velocity_source.is_inside_tree():
		return _velocity_source.global_position
	if _player_node and is_instance_valid(_player_node):
		return _player_node.global_position
	return Vector3.ZERO


func _get_tracking_velocity_xz() -> Vector2:
	var src: Node3D = _velocity_source if (_velocity_source and is_instance_valid(_velocity_source) and _velocity_source.is_inside_tree()) else _player_node
	if src and is_instance_valid(src) and "velocity" in src:
		var vel: Variant = src.get("velocity")
		if vel is Vector3:
			var v3 := vel as Vector3
			return Vector2(v3.x, v3.z)
	return Vector2.ZERO


func _resolve_region_id_for_chunk(coords: Vector2i) -> String:
	if _region_registry:
		var reg := _region_registry.get_region_for_chunk(coords)
		if reg:
			return reg.region_id
	return _get_fallback_region_id()


func _resolve_region_id_for_pos(pos: Vector3) -> String:
	if _region_registry:
		var reg := _region_registry.get_region_for_world_pos(pos)
		if reg:
			return reg.region_id
	return _get_fallback_region_id()


func _get_fallback_region_id() -> String:
	return "downtown"


func _process(delta: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	if not _player_node or not is_instance_valid(_player_node):
		_player_node = get_tree().get_first_node_in_group("player") as Node3D
		if not _player_node:
			return

	var pos := _get_tracking_position()
	var vel_xz := _get_tracking_velocity_xz()
	var new_region_id := _resolve_region_id_for_pos(pos)
	if not new_region_id.is_empty():
		_active_region_id = new_region_id

	# Poll asynchronous threaded resource loads on the main thread (never SceneTree from threads).
	_poll_threaded_loads()

	var pred_chunk := _compute_lookahead_chunk(pos, vel_xz)
	var cur_center := Layout.chunk_to_world_center(_player_chunk)
	var half := Layout.CHUNK_SIZE * 0.5 + hysteresis_margin
	var need_sync := false

	if absf(pos.x - cur_center.x) > half or absf(pos.z - cur_center.z) > half:
		var new_chunk := Layout.world_to_chunk(pos)
		if new_chunk != _player_chunk:
			_player_chunk = new_chunk
			need_sync = true

	if pred_chunk != _lookahead_chunk:
		_lookahead_chunk = pred_chunk
		need_sync = true

	# Process ALL tracked anchors (do not stop after the first changed anchor).
	for anchor in _tracked_anchors:
		if is_instance_valid(anchor) and anchor.is_inside_tree():
			var ac := Layout.world_to_chunk(anchor.global_position)
			var aid := anchor.get_instance_id()
			if not _anchor_chunks.has(aid) or _anchor_chunks[aid] != ac:
				_anchor_chunks[aid] = ac
				need_sync = true

	if need_sync:
		_request_warm_regions_async(pos, vel_xz)
		_sync_chunks_around(_player_chunk, true, pos, vel_xz)

	_drain_streaming_queues(frame_t0, pos, vel_xz)
	_evict_unused_region_caches(pos, vel_xz)

	_light_cull_timer += delta
	if _light_cull_timer >= 0.25:
		_light_cull_timer = 0.0
		_cull_distant_streetlights(pos)

	_last_frame_stream_ms = float(Time.get_ticks_usec() - frame_t0) / 1000.0


func _compute_lookahead_chunk(pos: Vector3, vel_xz: Vector2) -> Vector2i:
	var speed := vel_xz.length()
	if speed <= 5.0:
		return Layout.world_to_chunk(pos)
	var eff_sec := velocity_lookahead_sec if speed <= 35.0 else maxf(velocity_lookahead_sec, 1.65)
	var eff_cap := max_lookahead_dist_m if speed <= 35.0 else maxf(max_lookahead_dist_m, 145.0)
	var offset_len := minf(speed * eff_sec, eff_cap)
	var dir := vel_xz / speed
	var pred_pos := Vector3(pos.x + dir.x * offset_len, pos.y, pos.z + dir.y * offset_len)
	return Layout.world_to_chunk(pred_pos)


func _drain_streaming_queues(frame_t0_usec: int, pos: Vector3, vel_xz: Vector2) -> void:
	var budget := maxi(250, frame_budget_usec)
	var max_ops := maxi(1, max_operations_per_frame)
	var ops := 0
	var skipped_pending := 0

	while ops < max_ops:
		if ops > 0 and (Time.get_ticks_usec() - frame_t0_usec) >= budget:
			break
		var has_unload := not _pending_unload_chunks.is_empty()
		var has_spawn := not _pending_chunks.is_empty() and skipped_pending < _pending_chunks.size()
		if not has_unload and not has_spawn:
			break

		var urgent_spawn := false
		if has_spawn:
			var first_c := _pending_chunks[0]
			urgent_spawn = _is_chunk_urgent(first_c, pos, vel_xz)

		var do_spawn := false
		if urgent_spawn:
			do_spawn = true
		elif has_spawn and has_unload:
			do_spawn = _drain_spawn_next
			_drain_spawn_next = not _drain_spawn_next
		elif has_spawn:
			do_spawn = true
		else:
			do_spawn = false

		if do_spawn:
			var next_c: Vector2i = _pending_chunks[0]
			var reg_id := _resolve_region_id_for_chunk(next_c)
			if not _is_region_ready_for_chunk(reg_id, urgent_spawn):
				# Rotate unready async chunk to the back without blocking other ready chunks.
				_pending_chunks.pop_front()
				_pending_chunks.append(next_c)
				skipped_pending += 1
				continue
			_pending_chunks.pop_front()
			_pending_chunk_set.erase(next_c)
			if not _loaded_chunks.has(next_c):
				_spawn_chunk(next_c)
				ops += 1
		else:
			var t_u0 := Time.get_ticks_usec()
			var old_node: Node3D = _pending_unload_chunks.pop_front()
			_erase_pending_unload_ref(old_node)
			if is_instance_valid(old_node):
				old_node.queue_free()
				_total_unloads += 1
			_last_unload_ms = float(Time.get_ticks_usec() - t_u0) / 1000.0
			ops += 1


func _is_chunk_urgent(coords: Vector2i, _pos: Vector3, _vel_xz: Vector2) -> bool:
	if (coords - _player_chunk).length_squared() <= 2:
		return true
	for aid in _anchor_chunks:
		var ac: Vector2i = _anchor_chunks[aid]
		if (coords - ac).length_squared() <= 2:
			return true
	return false


func set_tracked_anchors(anchors: Array[Node3D]) -> void:
	_tracked_anchors.clear()
	_anchor_chunks.clear()
	for a in anchors:
		if is_instance_valid(a):
			_tracked_anchors.append(a)
			_anchor_chunks[a.get_instance_id()] = Layout.world_to_chunk(a.global_position)
	if _player_chunk != Vector2i(9999, 9999):
		_sync_chunks_around(_player_chunk, true, _get_tracking_position(), _get_tracking_velocity_xz())


func force_update_streaming(pos: Vector3) -> void:
	_clear_pending_queues_immediately()
	_player_chunk = Layout.world_to_chunk(pos)
	_lookahead_chunk = _player_chunk
	_active_region_id = _resolve_region_id_for_pos(pos)
	_prewarm_warm_regions_sync(pos)
	_sync_chunks_around(_player_chunk, false, pos, Vector2.ZERO)
	_evict_unused_region_caches(pos, Vector2.ZERO)
	_cull_distant_streetlights(pos)


func simulate_streaming_step(pos: Vector3, vel_xz: Vector2, delta: float = 0.016, process_budget_now: bool = true) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_poll_threaded_loads()
	_active_region_id = _resolve_region_id_for_pos(pos)
	_player_chunk = Layout.world_to_chunk(pos)
	_lookahead_chunk = _compute_lookahead_chunk(pos, vel_xz)
	_request_warm_regions_async(pos, vel_xz)
	_sync_chunks_around(_player_chunk, true, pos, vel_xz)
	if process_budget_now:
		_drain_streaming_queues(frame_t0, pos, vel_xz)
	_evict_unused_region_caches(pos, vel_xz)
	_light_cull_timer += delta
	if _light_cull_timer >= 0.25:
		_light_cull_timer = 0.0
		_cull_distant_streetlights(pos)
	_last_frame_stream_ms = float(Time.get_ticks_usec() - frame_t0) / 1000.0


func _clear_pending_queues_immediately() -> void:
	_pending_chunks.clear()
	_pending_chunk_set.clear()
	for old_node in _pending_unload_chunks:
		if is_instance_valid(old_node):
			var nid := old_node.get_instance_id()
			if _pending_unload_coord_by_node.has(nid):
				var old_c: Vector2i = _pending_unload_coord_by_node[nid]
				_decrement_region_active_chunks(_chunk_region_owner.get(old_c, ""))
				_chunk_region_owner.erase(old_c)
				_chunk_lights.erase(old_c)
			if old_node.get_parent() == self:
				remove_child(old_node)
			old_node.queue_free()
	_pending_unload_chunks.clear()
	_pending_unload_by_coord.clear()
	_pending_unload_coord_by_node.clear()


func _erase_pending_unload_ref(node: Node3D) -> void:
	if node == null:
		return
	var nid := node.get_instance_id()
	if _pending_unload_coord_by_node.has(nid):
		var c: Vector2i = _pending_unload_coord_by_node[nid]
		_pending_unload_coord_by_node.erase(nid)
		if _pending_unload_by_coord.get(c, null) == node:
			_pending_unload_by_coord.erase(c)
		_decrement_region_active_chunks(_chunk_region_owner.get(c, ""))
		_chunk_region_owner.erase(c)


func _restore_pending_unload_chunk(coords: Vector2i) -> bool:
	if not _pending_unload_by_coord.has(coords):
		return false
	var reused: Node3D = _pending_unload_by_coord[coords]
	_pending_unload_by_coord.erase(coords)
	_pending_unload_chunks.erase(reused)
	if not is_instance_valid(reused):
		return false
	_pending_unload_coord_by_node.erase(reused.get_instance_id())
	reused.visible = true
	if reused.get_parent() != self:
		add_child(reused)
	_loaded_chunks[coords] = reused
	_register_chunk_lights(coords, reused)
	if lighting_controller and lighting_controller.has_method("sync_chunk_lights"):
		lighting_controller.sync_chunk_lights(reused)
	_total_restores += 1
	return true


func _collect_wanted_chunks(center_chunk: Vector2i, vel_xz: Vector2) -> Dictionary:
	var wanted := {}
	# 1. Immediate safety ring around current player chunk (never unloaded under player).
	var p_rad := streaming_radius
	if _region_registry:
		var reg := _region_registry.get_region_for_chunk(center_chunk)
		if reg and reg.streaming_radius_override >= 0:
			p_rad = reg.streaming_radius_override
	for dz in range(-p_rad, p_rad + 1):
		for dx in range(-p_rad, p_rad + 1):
			wanted[Vector2i(center_chunk.x + dx, center_chunk.y + dz)] = true

	# 2. Velocity-aware lookahead corridor + ring (supplements, never replaces immediate ring).
	var speed := vel_xz.length()
	if speed > 5.0:
		var steps := maxi(1, int(ceilf((_lookahead_chunk - center_chunk).length())))
		for i in range(1, steps + 1):
			var t := float(i) / float(steps)
			var sample_c := Vector2i(
				int(roundf(lerpf(float(center_chunk.x), float(_lookahead_chunk.x), t))),
				int(roundf(lerpf(float(center_chunk.y), float(_lookahead_chunk.y), t)))
			)
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					wanted[Vector2i(sample_c.x + dx, sample_c.y + dz)] = true

	# 3. Independently tracked moving anchors (AI rivals, future traffic).
	for anchor in _tracked_anchors:
		if is_instance_valid(anchor) and anchor.is_inside_tree():
			var ac := Layout.world_to_chunk(anchor.global_position)
			_anchor_chunks[anchor.get_instance_id()] = ac
			for dz in range(-anchor_streaming_radius, anchor_streaming_radius + 1):
				for dx in range(-anchor_streaming_radius, anchor_streaming_radius + 1):
					wanted[Vector2i(ac.x + dx, ac.y + dz)] = true
	return wanted


func _sync_chunks_around(center_chunk: Vector2i, staggered: bool = false, pos: Vector3 = Vector3.ZERO, vel_xz: Vector2 = Vector2.ZERO) -> void:
	_last_sync_pos = pos
	_last_sync_vel = vel_xz
	_last_forward_dir = vel_xz.normalized() if vel_xz.length_squared() > 25.0 else Vector2.ZERO

	var wanted := _collect_wanted_chunks(center_chunk, vel_xz)

	for existing in _loaded_chunks.keys():
		if not wanted.has(existing):
			var old_node: Node3D = _loaded_chunks[existing]
			_loaded_chunks.erase(existing)
			_chunk_lights.erase(existing)
			if is_instance_valid(old_node):
				# Remove from SceneTree immediately so StaticBody3D colliders stop colliding.
				if old_node.get_parent() == self:
					remove_child(old_node)
				if staggered:
					old_node.visible = false
					_pending_unload_chunks.append(old_node)
					_pending_unload_by_coord[existing] = old_node
					_pending_unload_coord_by_node[old_node.get_instance_id()] = existing
				else:
					_decrement_region_active_chunks(_chunk_region_owner.get(existing, ""))
					_chunk_region_owner.erase(existing)
					old_node.queue_free()
					_total_unloads += 1
			else:
				_decrement_region_active_chunks(_chunk_region_owner.get(existing, ""))
				_chunk_region_owner.erase(existing)

	for idx in range(_pending_chunks.size() - 1, -1, -1):
		var pc := _pending_chunks[idx]
		if not wanted.has(pc):
			_pending_chunks.remove_at(idx)
			_pending_chunk_set.erase(pc)

	var to_spawn: Array[Vector2i] = []
	for c in wanted.keys():
		if not _loaded_chunks.has(c) and not _pending_chunk_set.has(c):
			if not _restore_pending_unload_chunk(c):
				to_spawn.append(c)

	if not to_spawn.is_empty():
		to_spawn.sort_custom(_compare_chunk_priority)
		if staggered:
			for c in to_spawn:
				if not _loaded_chunks.has(c) and not _pending_chunk_set.has(c):
					_pending_chunks.append(c)
					_pending_chunk_set[c] = true
		else:
			for c in to_spawn:
				if not _loaded_chunks.has(c):
					_spawn_chunk(c)

	if staggered and _pending_chunks.size() > 1:
		_pending_chunks.sort_custom(_compare_chunk_priority)


func _compare_chunk_priority(a: Vector2i, b: Vector2i) -> bool:
	var a_urgent := (a - _player_chunk).length_squared() <= 2
	var b_urgent := (b - _player_chunk).length_squared() <= 2
	if a_urgent != b_urgent:
		return a_urgent
	var sa := _chunk_priority_score(a)
	var sb := _chunk_priority_score(b)
	return sa < sb


func _chunk_priority_score(c: Vector2i) -> float:
	var diff := Vector2(float(c.x - _player_chunk.x), float(c.y - _player_chunk.y))
	var dist := diff.length()
	if _last_forward_dir.length_squared() > 0.1 and dist > 0.01:
		var dot_fwd := (diff / dist).dot(_last_forward_dir)
		return dist - dot_fwd * 1.4
	return dist


# -----------------------------------------------------------------------------
# REGION RESOURCE CACHING & THREADED ASYNC LOADING
# -----------------------------------------------------------------------------

func _ensure_region_cache(region_id: String) -> Dictionary:
	if not _region_caches.has(region_id):
		_region_caches[region_id] = {
			"resources": {},
			"pending": {},
			"failed": {},
			"active_chunks": 0,
			"requested_paths": {},
		}
	return _region_caches[region_id] as Dictionary


func _increment_region_active_chunks(region_id: String) -> void:
	if region_id.is_empty():
		return
	var cache := _ensure_region_cache(region_id)
	cache["active_chunks"] = int(cache["active_chunks"]) + 1


func _decrement_region_active_chunks(region_id: String) -> void:
	if region_id.is_empty() or not _region_caches.has(region_id):
		return
	var cache: Dictionary = _region_caches[region_id]
	cache["active_chunks"] = maxi(0, int(cache["active_chunks"]) - 1)


func request_region_manifest(region_id: String, sync_load: bool = false) -> void:
	if _region_registry == null or region_id.is_empty():
		return
	var reg := _region_registry.get_region(region_id)
	if reg == null:
		return
	var manifest := reg.get_resolved_asset_manifest()
	if manifest.is_empty():
		return
	var cache := _ensure_region_cache(region_id)
	var resources: Dictionary = cache["resources"]
	var pending: Dictionary = cache["pending"]
	var failed: Dictionary = cache["failed"]
	var requested_paths: Dictionary = cache["requested_paths"]

	for key in manifest:
		var k_str := String(key)
		if resources.has(k_str):
			continue
		var rpath_var: Variant = manifest[key]
		if not (rpath_var is String) or String(rpath_var).strip_edges().is_empty():
			failed[k_str] = "invalid_path"
			continue
		var rpath := String(rpath_var)
		if not rpath.begins_with("res://") or not ResourceLoader.exists(rpath):
			failed[k_str] = "missing_resource"
			continue

		if sync_load or not enable_threaded_loading:
			var res: Resource = null
			if pending.has(k_str):
				res = ResourceLoader.load_threaded_get(String(pending[k_str]))
				pending.erase(k_str)
			else:
				res = load(rpath)
			if res:
				resources[k_str] = res
				failed.erase(k_str)
				if region_id == "downtown":
					_scenes[k_str] = res
			else:
				failed[k_str] = "load_failed"
		else:
			if pending.has(k_str) or failed.has(k_str) or requested_paths.has(rpath):
				continue
			var err := ResourceLoader.load_threaded_request(rpath, "", false)
			if err == OK:
				pending[k_str] = rpath
				requested_paths[rpath] = k_str
			else:
				failed[k_str] = "request_error_%d" % err


func _poll_threaded_loads() -> void:
	if _region_caches.is_empty():
		return
	for region_id in _region_caches:
		var cache: Dictionary = _region_caches[region_id]
		var pending: Dictionary = cache["pending"]
		if pending.is_empty():
			continue
		var resources: Dictionary = cache["resources"]
		var failed: Dictionary = cache["failed"]
		var requested_paths: Dictionary = cache["requested_paths"]
		var done_keys: Array[String] = []
		for k_str in pending:
			var rpath := String(pending[k_str])
			var st := ResourceLoader.load_threaded_get_status(rpath)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				var res := ResourceLoader.load_threaded_get(rpath)
				if res:
					resources[k_str] = res
					if region_id == "downtown":
						_scenes[k_str] = res
				else:
					failed[k_str] = "null_resource"
				requested_paths.erase(rpath)
				done_keys.append(k_str)
			elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				failed[k_str] = "threaded_load_failed"
				requested_paths.erase(rpath)
				done_keys.append(k_str)
		for dk in done_keys:
			pending.erase(dk)


func _is_region_ready_for_chunk(region_id: String, allow_sync_fallback: bool) -> bool:
	if region_id.is_empty() or _region_registry == null:
		return true
	var reg := _region_registry.get_region(region_id)
	if reg == null or reg.get_resolved_asset_manifest().is_empty():
		return true
	var cache := _ensure_region_cache(region_id)
	var pending: Dictionary = cache["pending"]
	if pending.is_empty() and (not (cache["resources"] as Dictionary).is_empty() or not (cache["failed"] as Dictionary).is_empty()):
		return true
	if allow_sync_fallback:
		request_region_manifest(region_id, true)
		return true
	request_region_manifest(region_id, false)
	return pending.is_empty()


func prewarm_region_sync(region_id: String) -> void:
	request_region_manifest(region_id, true)


func _prewarm_warm_regions_sync(pos: Vector3) -> void:
	if _region_registry == null:
		return
	var warm := _region_registry.find_warm_regions_for_position(pos, region_warm_buffer_m)
	for reg in warm:
		request_region_manifest(reg.region_id, true)


func _request_warm_regions_async(pos: Vector3, vel_xz: Vector2) -> void:
	if _region_registry == null:
		return
	var warm := _region_registry.find_warm_regions_for_position(pos, region_warm_buffer_m)
	for reg in warm:
		request_region_manifest(reg.region_id, false)
	if vel_xz.length() > 5.0:
		var pred_pos := Vector3(
			pos.x + vel_xz.normalized().x * minf(vel_xz.length() * velocity_lookahead_sec, max_lookahead_dist_m),
			pos.y,
			pos.z + vel_xz.normalized().y * minf(vel_xz.length() * velocity_lookahead_sec, max_lookahead_dist_m)
		)
		var pred_warm := _region_registry.find_warm_regions_for_position(pred_pos, region_warm_buffer_m * 0.5)
		for reg in pred_warm:
			request_region_manifest(reg.region_id, false)


func _evict_unused_region_caches(pos: Vector3, vel_xz: Vector2) -> void:
	if _region_registry == null or _region_caches.is_empty():
		return
	var keep := {}
	if not _active_region_id.is_empty():
		keep[_active_region_id] = true
	for reg in _region_registry.find_warm_regions_for_position(pos, region_warm_buffer_m):
		keep[reg.region_id] = true
	if vel_xz.length() > 5.0:
		var pred_pos := Vector3(
			pos.x + vel_xz.normalized().x * minf(vel_xz.length() * velocity_lookahead_sec, max_lookahead_dist_m),
			pos.y,
			pos.z + vel_xz.normalized().y * minf(vel_xz.length() * velocity_lookahead_sec, max_lookahead_dist_m)
		)
		for reg in _region_registry.find_warm_regions_for_position(pred_pos, region_warm_buffer_m * 0.5):
			keep[reg.region_id] = true
	for pc in _pending_chunks:
		var pc_rid := _resolve_region_id_for_chunk(pc)
		if not pc_rid.is_empty():
			keep[pc_rid] = true
	for c in _chunk_region_owner:
		keep[_chunk_region_owner[c]] = true

	var to_evict: Array[String] = []
	for region_id in _region_caches:
		if keep.has(region_id):
			continue
		var cache: Dictionary = _region_caches[region_id]
		if int(cache["active_chunks"]) == 0 and (cache["pending"] as Dictionary).is_empty():
			to_evict.append(String(region_id))

	for rid in to_evict:
		_region_caches.erase(rid)
		if rid == "downtown":
			_scenes.clear()


func get_region_resources(region_id: String) -> Dictionary:
	if _region_caches.has(region_id):
		return (_region_caches[region_id] as Dictionary)["resources"] as Dictionary
	return {}


# -----------------------------------------------------------------------------
# CHUNK-LEVEL LIGHT REGISTRY
# -----------------------------------------------------------------------------

func _register_chunk_lights(coords: Vector2i, root_node: Node3D) -> void:
	var lights: Array[Node3D] = []
	_collect_lights_recursive(root_node, lights)
	if not lights.is_empty():
		_chunk_lights[coords] = lights


func _collect_lights_recursive(node: Node, out_lights: Array[Node3D]) -> void:
	if node is Node3D and node.is_in_group("street_lights"):
		out_lights.append(node as Node3D)
	for c in node.get_children():
		_collect_lights_recursive(c, out_lights)


func _get_registered_light_count() -> int:
	var total := 0
	for c in _chunk_lights:
		total += (_chunk_lights[c] as Array).size()
	return total


# -----------------------------------------------------------------------------
# INVARIANT & TELEMETRY HELPERS
# -----------------------------------------------------------------------------

func check_invariants() -> Array[String]:
	var errs: Array[String] = []
	if _pending_chunks.size() != _pending_chunk_set.size():
		errs.append("pending_chunks size (%d) != pending_chunk_set size (%d)" % [_pending_chunks.size(), _pending_chunk_set.size()])
	for c in _loaded_chunks:
		if _pending_chunk_set.has(c):
			errs.append("Chunk %s is in both loaded and pending." % str(c))
		if _pending_unload_by_coord.has(c):
			errs.append("Chunk %s is in both loaded and pending_unload." % str(c))
	for c in _pending_chunk_set:
		if _pending_unload_by_coord.has(c):
			errs.append("Chunk %s is in both pending and pending_unload." % str(c))
	return errs


func _spawn_chunk(_coords: Vector2i) -> void:
	pass


func _cull_distant_streetlights(_player_pos: Vector3) -> void:
	pass


func _exit_tree() -> void:
	for old_node in _pending_unload_chunks:
		if is_instance_valid(old_node):
			if old_node.is_inside_tree():
				old_node.queue_free()
			else:
				old_node.free()
	_pending_unload_chunks.clear()
	_pending_unload_by_coord.clear()
	_pending_unload_coord_by_node.clear()
	_pending_chunks.clear()
	_pending_chunk_set.clear()
	_loaded_chunks.clear()
	_chunk_lights.clear()
	_chunk_region_owner.clear()
	_region_caches.clear()
	_scenes.clear()
	_tracked_anchors.clear()
	_anchor_chunks.clear()
	_player_node = null
	_velocity_source = null
