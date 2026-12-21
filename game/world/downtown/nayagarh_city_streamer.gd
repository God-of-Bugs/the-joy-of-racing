## Nayagarh region-aware city chunk streamer extending StreetCityStreamerBase.
## Dispatches global chunk coordinates through WorldRegionRegistry while preserving
## exact Downtown chunk generation, skyline collar safety, and chunk-indexed light culling.
class_name NayagarhCityStreamer
extends "res://game/world/street_city_streamer_base.gd"

const Catalog := preload("res://game/world/downtown/nayagarh_downtown_catalog.gd")
const HighwayCatalog := preload("res://game/world/highway/highway_catalog.gd")
const CityLayout := preload("res://game/world/street_city_layout.gd")

const DOWNTOWN_SKYLINES_MAX_X := 3
const DOWNTOWN_SKYLINES_MAX_Z := 4


func _resolve_region_id_for_chunk(coords: Vector2i) -> String:
	if _region_registry:
		var reg := _region_registry.get_region_for_chunk(coords)
		if reg:
			return reg.region_id
	if abs(coords.x) <= DOWNTOWN_SKYLINES_MAX_X and abs(coords.y) <= DOWNTOWN_SKYLINES_MAX_Z:
		return "downtown"
	return ""


func _resolve_region_id_for_pos(pos: Vector3) -> String:
	if _region_registry:
		var reg := _region_registry.get_region_for_world_pos(pos)
		if reg:
			return reg.region_id
	return _resolve_region_id_for_chunk(Layout.world_to_chunk(pos))


func _preload_all_assets() -> void:
	if _region_registry == null:
		return
	var dt := _region_registry.get_region("downtown")
	if dt:
		request_region_manifest("downtown", true)
	else:
		var paths := Catalog.get_scene_paths()
		for k in paths.keys():
			if ResourceLoader.exists(paths[k]):
				_scenes[k] = load(paths[k])


func _spawn_chunk(coords: Vector2i) -> void:
	if _loaded_chunks.has(coords) or _restore_pending_unload_chunk(coords):
		return
	var t0 := Time.get_ticks_usec()

	var owner_reg: WorldRegionDefinition = _region_registry.get_region_for_chunk(coords) if _region_registry else null
	var owner_id := ""
	var chunk := Node3D.new()
	chunk.position = Layout.chunk_to_world_center(coords)

	if owner_reg != null:
		owner_id = owner_reg.region_id
		chunk.name = "%sChunk_%d_%d" % [owner_id.capitalize(), coords.x, coords.y]
		var reg_scenes := get_region_resources(owner_id)
		if owner_id == "downtown" and coords == Vector2i(0, 2) and _region_registry != null and _region_registry.get_region("highway_south") != null:
			# Open Downtown South Gateway (0, 2) ONLY when highway_south is actually registered!
			HighwayCatalog.populate_open_south_gateway(chunk, _scenes if reg_scenes.is_empty() else reg_scenes)
		elif owner_reg.provider_script and owner_reg.provider_script.has_method("populate_chunk"):
			owner_reg.provider_script.call("populate_chunk", chunk, coords, reg_scenes)
		elif owner_id == "downtown":
			Catalog.populate_chunk(chunk, coords, _scenes if reg_scenes.is_empty() else reg_scenes)
	elif abs(coords.x) <= DOWNTOWN_SKYLINES_MAX_X and abs(coords.y) <= DOWNTOWN_SKYLINES_MAX_Z:
		# Unregistered coordinate inside Downtown's skyline collar only — never covers registered regions!
		owner_id = "downtown"
		chunk.name = "NayagarhSkirt_%d_%d" % [coords.x, coords.y]
		var dt_scenes := get_region_resources("downtown")
		Catalog.populate_chunk(chunk, coords, _scenes if dt_scenes.is_empty() else dt_scenes)
	else:
		# Empty unregistered coordinate outside any region & skyline collar.
		chunk.name = "EmptyChunk_%d_%d" % [coords.x, coords.y]

	add_child(chunk)
	_loaded_chunks[coords] = chunk
	if not owner_id.is_empty():
		_chunk_region_owner[coords] = owner_id
		_increment_region_active_chunks(owner_id)
	_register_chunk_lights(coords, chunk)

	if lighting_controller and lighting_controller.has_method("sync_chunk_lights"):
		lighting_controller.sync_chunk_lights(chunk)

	_total_spawns += 1
	_last_load_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _cull_distant_streetlights(player_pos: Vector3) -> void:
	var night_factor := 0.0
	if lighting_controller and "current_night_factor" in lighting_controller:
		night_factor = lighting_controller.current_night_factor
	if night_factor <= 0.02:
		return

	var max_dist := 34.0
	var max_dist_sq := max_dist * max_dist
	var chunk_cull_sq := (max_dist + Layout.CHUNK_SIZE * 0.72) * (max_dist + Layout.CHUNK_SIZE * 0.72)

	for coords: Vector2i in _chunk_lights:
		var lights: Array = _chunk_lights[coords]
		var center := Layout.chunk_to_world_center(coords)
		var chunk_far := center.distance_squared_to(player_pos) > chunk_cull_sq
		for node_v in lights:
			if node_v is Node3D and is_instance_valid(node_v):
				var n3d := node_v as Node3D
				n3d.visible = (not chunk_far) and (n3d.global_position.distance_squared_to(player_pos) <= max_dist_sq)


func get_region_cache_stats() -> Dictionary:
	var stats := {}
	for rid in _region_caches:
		var cache: Dictionary = _region_caches[rid]
		stats[rid] = {
			"loaded": (cache["resources"] as Dictionary).size(),
			"pending": (cache["pending"] as Dictionary).size(),
			"failed": (cache["failed"] as Dictionary).size(),
			"active_chunks": int(cache["active_chunks"]),
		}
	return stats


func get_telemetry() -> Dictionary:
	var pos := _get_tracking_position()
	var zinfo := CityLayout.get_zone_info_for_registry(pos, _region_registry)
	var cached_scene_count := 0
	for rid in _region_caches:
		cached_scene_count += ((_region_caches[rid] as Dictionary)["resources"] as Dictionary).size()
	return {
		"active_chunks": _loaded_chunks.size(),
		"pending_chunks": _pending_chunks.size(),
		"pending_unloads": _pending_unload_chunks.size(),
		"player_chunk": _player_chunk,
		"lookahead_chunk": _lookahead_chunk,
		"active_region_id": _active_region_id,
		"district": String(zinfo.get("name", "Nayagarh Downtown")),
		"last_load_ms": _last_load_ms,
		"last_unload_ms": _last_unload_ms,
		"last_frame_stream_ms": _last_frame_stream_ms,
		"cached_regions": _region_caches.size(),
		"cached_scene_count": cached_scene_count,
		"registered_lights": _get_registered_light_count(),
		"total_spawns": _total_spawns,
		"total_unloads": _total_unloads,
		"total_restores": _total_restores,
		"player_pos": pos,
	}
