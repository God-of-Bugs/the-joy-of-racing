## Reusable 64m x 64m chunk streaming base for THE JOY OF RACING.
## Manages hysteresis boundary checks, staggered chunk loading/unloading, and light culling
## without any legacy Detective or National Reserve dependencies.
class_name StreetCityStreamerBase
extends Node3D

const Layout := preload("res://game/world/street_city_layout.gd")

@export var streaming_radius: int = 1
@export var anchor_streaming_radius: int = 1
@export var hysteresis_margin: float = 8.0
@export var lighting_controller: Node

var _scenes: Dictionary = {}
var _loaded_chunks: Dictionary = {} # Vector2i -> Node3D
var _player_chunk: Vector2i = Vector2i(9999, 9999)
var _player_node: Node3D = null
var _tracked_anchors: Array[Node3D] = []
var _anchor_chunks: Dictionary = {} # int (instance_id) -> Vector2i
var _light_cull_timer: float = 0.0
var _last_load_ms: float = 0.0
var _pending_chunks: Array[Vector2i] = []
var _pending_unload_chunks: Array[Node3D] = []
var _pending_unload_by_coord: Dictionary = {} # Vector2i -> Node3D


func _ready() -> void:
	_preload_all_assets()
	_player_node = get_tree().get_first_node_in_group("player") as Node3D
	if not _player_node:
		_player_node = get_parent().get_node_or_null("StreetPlayer") as Node3D

	var start_pos := _player_node.global_position if _player_node else Vector3.ZERO
	_player_chunk = Layout.world_to_chunk(start_pos)
	_sync_chunks_around(_player_chunk)


func _preload_all_assets() -> void:
	pass


func _process(delta: float) -> void:
	if not _player_node:
		_player_node = get_tree().get_first_node_in_group("player") as Node3D
		if not _player_node:
			return

	var pos := _player_node.global_position
	var cur_center := Layout.chunk_to_world_center(_player_chunk)
	var half := Layout.CHUNK_SIZE * 0.5 + hysteresis_margin

	if absf(pos.x - cur_center.x) > half or absf(pos.z - cur_center.z) > half:
		var new_chunk := Layout.world_to_chunk(pos)
		if new_chunk != _player_chunk:
			_player_chunk = new_chunk
			_sync_chunks_around(_player_chunk, true)
	else:
		for anchor in _tracked_anchors:
			if is_instance_valid(anchor) and anchor.is_inside_tree():
				var ac := Layout.world_to_chunk(anchor.global_position)
				var aid := anchor.get_instance_id()
				if not _anchor_chunks.has(aid) or _anchor_chunks[aid] != ac:
					_anchor_chunks[aid] = ac
					_sync_chunks_around(_player_chunk, true)
					break

	if not _pending_unload_chunks.is_empty():
		var old_node: Node3D = _pending_unload_chunks.pop_front()
		_erase_pending_unload_ref(old_node)
		if is_instance_valid(old_node):
			old_node.queue_free()
	elif not _pending_chunks.is_empty():
		var next_c: Vector2i = _pending_chunks.pop_front()
		if not _loaded_chunks.has(next_c):
			_spawn_chunk(next_c)

	_light_cull_timer += delta
	if _light_cull_timer >= 0.25:
		_light_cull_timer = 0.0
		_cull_distant_streetlights(pos)


func set_tracked_anchors(anchors: Array[Node3D]) -> void:
	_tracked_anchors.clear()
	_anchor_chunks.clear()
	for a in anchors:
		if is_instance_valid(a):
			_tracked_anchors.append(a)
			_anchor_chunks[a.get_instance_id()] = Layout.world_to_chunk(a.global_position)
	if _player_chunk != Vector2i(9999, 9999):
		_sync_chunks_around(_player_chunk, false)


func force_update_streaming(pos: Vector3) -> void:
	_pending_chunks.clear()
	for old_node in _pending_unload_chunks:
		if is_instance_valid(old_node):
			if old_node.get_parent() == self:
				remove_child(old_node)
			old_node.queue_free()
	_pending_unload_chunks.clear()
	_pending_unload_by_coord.clear()
	_player_chunk = Layout.world_to_chunk(pos)
	_sync_chunks_around(_player_chunk, false)
	_cull_distant_streetlights(pos)


func _erase_pending_unload_ref(node: Node3D) -> void:
	for k in _pending_unload_by_coord.keys():
		if _pending_unload_by_coord[k] == node:
			_pending_unload_by_coord.erase(k)
			break


func _restore_pending_unload_chunk(coords: Vector2i) -> bool:
	if not _pending_unload_by_coord.has(coords):
		return false
	var reused: Node3D = _pending_unload_by_coord[coords]
	_pending_unload_by_coord.erase(coords)
	_pending_unload_chunks.erase(reused)
	if not is_instance_valid(reused):
		return false
	reused.visible = true
	if reused.get_parent() != self:
		add_child(reused)
	_loaded_chunks[coords] = reused
	if lighting_controller and lighting_controller.has_method("sync_chunk_lights"):
		lighting_controller.sync_chunk_lights(reused)
	return true


func _sync_chunks_around(center_chunk: Vector2i, staggered: bool = false) -> void:
	var wanted := {}
	for dz in range(-streaming_radius, streaming_radius + 1):
		for dx in range(-streaming_radius, streaming_radius + 1):
			var c := Vector2i(center_chunk.x + dx, center_chunk.y + dz)
			wanted[c] = true
	for anchor in _tracked_anchors:
		if is_instance_valid(anchor) and anchor.is_inside_tree():
			var ac := Layout.world_to_chunk(anchor.global_position)
			_anchor_chunks[anchor.get_instance_id()] = ac
			for dz in range(-anchor_streaming_radius, anchor_streaming_radius + 1):
				for dx in range(-anchor_streaming_radius, anchor_streaming_radius + 1):
					wanted[Vector2i(ac.x + dx, ac.y + dz)] = true

	for existing in _loaded_chunks.keys():
		if not wanted.has(existing):
			var old_node: Node3D = _loaded_chunks[existing]
			_loaded_chunks.erase(existing)
			if is_instance_valid(old_node):
				# Remove from SceneTree immediately so StaticBody3D colliders and
				# "street_lights" group membership do not linger while awaiting free.
				if old_node.get_parent() == self:
					remove_child(old_node)
				if staggered:
					old_node.visible = false
					_pending_unload_chunks.append(old_node)
					_pending_unload_by_coord[existing] = old_node
				else:
					old_node.queue_free()

	for idx in range(_pending_chunks.size() - 1, -1, -1):
		if not wanted.has(_pending_chunks[idx]):
			_pending_chunks.remove_at(idx)

	var to_spawn: Array[Vector2i] = []
	for c in wanted.keys():
		if not _loaded_chunks.has(c) and not _pending_chunks.has(c):
			if not _restore_pending_unload_chunk(c):
				to_spawn.append(c)

	if not to_spawn.is_empty():
		to_spawn.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var da := (a - center_chunk).length_squared()
			var db := (b - center_chunk).length_squared()
			return da < db
		)
		if staggered:
			for i in range(to_spawn.size()):
				_pending_chunks.append(to_spawn[i])
		else:
			for c in to_spawn:
				_spawn_chunk(c)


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
	_pending_chunks.clear()
	_loaded_chunks.clear()
	_scenes.clear()
	_tracked_anchors.clear()
	_anchor_chunks.clear()
	_player_node = null
