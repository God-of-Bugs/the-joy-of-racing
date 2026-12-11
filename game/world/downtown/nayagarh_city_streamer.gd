## Nayagarh Downtown city chunk streamer extending NexusCityStreamer.
## Reuses the existing streaming loop, hysteresis, deferred unload & light culling.
class_name NayagarhCityStreamer
extends "res://scene/nexus_street/scripts/nexus_city_streamer.gd"

const Catalog := preload("res://game/world/downtown/nayagarh_downtown_catalog.gd")
const CityLayout := preload("res://game/world/street_city_layout.gd")


func _preload_all_assets() -> void:
	var paths := Catalog.get_scene_paths()
	for k in paths.keys():
		if ResourceLoader.exists(paths[k]):
			_scenes[k] = load(paths[k])


func _spawn_chunk(coords: Vector2i) -> void:
	if _loaded_chunks.has(coords) or _restore_pending_unload_chunk(coords):
		return
	var t0 := Time.get_ticks_usec()
	var chunk := Node3D.new()
	chunk.name = "NayagarhChunk_%d_%d" % [coords.x, coords.y]
	chunk.position = Layout.chunk_to_world_center(coords)

	Catalog.populate_chunk(chunk, coords, _scenes)

	add_child(chunk)
	_loaded_chunks[coords] = chunk

	if lighting_controller and lighting_controller.has_method("sync_chunk_lights"):
		lighting_controller.sync_chunk_lights(chunk)

	_last_load_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _cull_distant_streetlights(player_pos: Vector3) -> void:
	var night_factor := 0.0
	if lighting_controller and "current_night_factor" in lighting_controller:
		night_factor = lighting_controller.current_night_factor
	if night_factor <= 0.02:
		return

	var max_dist_sq := 34.0 * 34.0
	for node in get_tree().get_nodes_in_group("street_lights"):
		if node is Node3D and is_instance_valid(node):
			var n3d := node as Node3D
			n3d.visible = n3d.global_position.distance_squared_to(player_pos) <= max_dist_sq


func get_telemetry() -> Dictionary:
	var pos := _player_node.global_position if _player_node else Vector3.ZERO
	var zinfo := CityLayout.get_zone_info(pos)
	return {
		"active_chunks": _loaded_chunks.size(),
		"player_chunk": _player_chunk,
		"district": String(zinfo.get("name", "Nayagarh Downtown")),
		"last_load_ms": _last_load_ms,
		"player_pos": pos
	}
