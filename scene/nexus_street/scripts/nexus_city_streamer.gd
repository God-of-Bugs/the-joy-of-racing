# nexus_city_streamer.gd
# Deterministic chunk streamer for NEXUS CITY.
# Streams 64m x 64m city blocks around the player using shared pre-baked PBR scenes & meshes,
# preserving the approved Hero Street prototype at chunk (0, 0) as the visual source of truth.
extends Node3D

const Layout = preload("res://scene/nexus_street/scripts/nexus_city_layout.gd")
const EnvKit = preload("res://scene/nexus_street/scripts/nexus_city_env_kit.gd")

const BLDG_DIR := "res://scene/nexus_street/buildings/"
const STREET_DIR := "res://scene/nexus_street/street/"
const PROP_DIR := "res://scene/nexus_street/props/"

@export var streaming_radius: int = 1 # 3x3 = 9 chunks (192m x 192m) active around player
@export var hysteresis_margin: float = 8.0
@export var lighting_controller: Node

var _scenes: Dictionary = {}
var _env_kit: EnvKit = null
var _loaded_chunks: Dictionary = {} # Vector2i -> Node3D
var _player_chunk: Vector2i = Vector2i(9999, 9999)
var _player_node: Node3D = null
var _light_cull_timer: float = 0.0
var _last_load_ms: float = 0.0
var _pending_chunks: Array[Vector2i] = []
var _pending_unload_chunks: Array[Node3D] = []
var _pending_unload_by_coord: Dictionary = {} # Vector2i -> Node3D (removed from tree, awaiting 1/frame free)


func _ready() -> void:
	_preload_all_assets()
	_player_node = get_tree().get_first_node_in_group("player") as Node3D
	if not _player_node:
		_player_node = get_parent().get_node_or_null("Player") as Node3D

	var start_pos := _player_node.global_position if _player_node else Vector3.ZERO
	_player_chunk = Layout.world_to_chunk(start_pos)
	_sync_chunks_around(_player_chunk)


func _preload_all_assets() -> void:
	var paths := {
		"road_ns": STREET_DIR + "chunk_road_ns_64.tscn",
		"road_ew": STREET_DIR + "chunk_road_ew_64.tscn",
		"road_bazaar": STREET_DIR + "chunk_road_bazaar_64.tscn",
		"plaza_base": STREET_DIR + "chunk_plaza_base_64.tscn",
		"lamp": PROP_DIR + "street_lamp.tscn",
		"tree": PROP_DIR + "urban_tree.tscn",
		"stall": PROP_DIR + "market_stall.tscn",
		"shelter": PROP_DIR + "bus_shelter.tscn",
		"bench": PROP_DIR + "park_bench.tscn",
		"clocktower": PROP_DIR + "civic_clocktower.tscn",
		"park_48": PROP_DIR + "civic_park_48.tscn",
		# Hero Street Approved Buildings
		"hero_verma": BLDG_DIR + "building_01_verma.tscn",
		"hero_apex": BLDG_DIR + "building_02_apex.tscn",
		"hero_sharma": BLDG_DIR + "building_03_sharma.tscn",
		"hero_nagrik": BLDG_DIR + "building_04_nagrik.tscn",
		"hero_rear": BLDG_DIR + "hero_rear_wing.tscn",
		# District Building Catalog
		"comm_cafe": BLDG_DIR + "building_comm_cafe.tscn",
		"comm_medical": BLDG_DIR + "building_comm_medical.tscn",
		"comm_hardware": BLDG_DIR + "building_comm_hardware.tscn",
		"mkt_textiles": BLDG_DIR + "building_mkt_textiles.tscn",
		"res_a": BLDG_DIR + "building_res_society_a.tscn",
		"res_b": BLDG_DIR + "building_res_society_b.tscn",
		"corp_fincorp": BLDG_DIR + "building_corp_fincorp.tscn",
		"corp_infotech": BLDG_DIR + "building_corp_infotech.tscn",
		"civic_hall": BLDG_DIR + "building_civic_hall.tscn",
	}
	for k in paths.keys():
		_scenes[k] = load(paths[k])
	_env_kit = EnvKit.new()
	_env_kit.preload_resources()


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


func _spawn_chunk(coords: Vector2i) -> void:
	if _loaded_chunks.has(coords) or _restore_pending_unload_chunk(coords):
		return
	var t0 := Time.get_ticks_usec()
	var chunk := Node3D.new()
	chunk.name = "CityChunk_%d_%d" % [coords.x, coords.y]
	chunk.position = Layout.chunk_to_world_center(coords)

	var district := Layout.get_district(coords)
	var h := Layout.deterministic_hash(coords.x, coords.y, 17)

	match district:
		Layout.District.HERO_COMMERCIAL:
			_populate_hero_chunk(chunk)
		Layout.District.NATIONAL_RESERVE:
			_populate_national_reserve_chunk(chunk)
		Layout.District.COMMERCIAL:
			_populate_commercial_chunk(chunk, coords, h)
		Layout.District.MARKET:
			_populate_market_chunk(chunk, coords, h)
		Layout.District.CORPORATE:
			_populate_corporate_chunk(chunk, coords, h)
		Layout.District.RESIDENTIAL:
			_populate_residential_chunk(chunk, coords, h)
		Layout.District.CIVIC_PARK:
			_populate_civic_park_chunk(chunk)
		Layout.District.CIVIC_TRANSIT:
			_populate_civic_transit_chunk(chunk)
		Layout.District.CIVIC_PLAZA:
			_populate_civic_plaza_chunk(chunk)
		Layout.District.PERIMETER_EDGE:
			_populate_perimeter_edge_chunk(chunk, coords, h)

	add_child(chunk)
	_loaded_chunks[coords] = chunk

	if lighting_controller and lighting_controller.has_method("sync_chunk_lights"):
		lighting_controller.sync_chunk_lights(chunk)

	_last_load_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _place(parent: Node3D, scene_key: String, pos: Vector3, rot_y: float = 0.0, scale_f: float = 1.0) -> Node3D:
	var ps: PackedScene = _scenes.get(scene_key)
	if not ps:
		return null
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	if not is_equal_approx(scale_f, 1.0):
		inst.scale = Vector3.ONE * scale_f
	_apply_mesh_lod_culling(inst, scene_key)
	parent.add_child(inst)
	return inst


func _apply_mesh_lod_culling(node: Node, scene_key: String) -> void:
	var is_small_prop := scene_key in ["stall", "bench", "shelter", "lamp", "tree"]
	var vis_end := 115.0 if is_small_prop else 165.0
	var no_shadow_prop := scene_key in ["stall", "bench", "shelter", "hero_rear", "lamp"]
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.visibility_range_end <= 0.0:
				mi.visibility_range_end = vis_end
			if no_shadow_prop:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif c.get_child_count() > 0:
			_apply_mesh_lod_culling(c, scene_key)


func _add_street_lamps_ns(chunk: Node3D, z_positions: Array, curb_x: float = 4.65) -> void:
	for zp in z_positions:
		_place(chunk, "lamp", Vector3(-curb_x, 0.15, float(zp)), 0.0)
		_place(chunk, "lamp", Vector3(curb_x, 0.15, float(zp)), PI)


func _add_street_lamps_ew(chunk: Node3D, x_positions: Array, curb_z: float = 4.65) -> void:
	for xp in x_positions:
		_place(chunk, "lamp", Vector3(float(xp), 0.15, -curb_z), -PI * 0.5)
		_place(chunk, "lamp", Vector3(float(xp), 0.15, curb_z), PI * 0.5)


func _add_outer_avenue_trees(chunk: Node3D) -> void:
	for corner in [
		Vector3(-25.6, 0.15, -24.8), Vector3(25.6, 0.15, -24.8),
		Vector3(-25.6, 0.15, 24.8), Vector3(25.6, 0.15, 24.8)
	]:
		_place(chunk, "tree", corner, 0.0, 0.92)


# =============================================================================
# DISTRICT CHUNK ASSEMBLERS
# =============================================================================

func _populate_hero_chunk(chunk: Node3D) -> void:
	# Exact approved Hero Street Prototype at chunk (0, 0) + rear avenue wings
	_place(chunk, "road_ns", Vector3.ZERO)
	_place(chunk, "hero_verma", Vector3(-8.0, 0.15, -12.0), 0.0)
	_place(chunk, "hero_apex", Vector3(-8.0, 0.15, 12.0), 0.0)
	_place(chunk, "hero_sharma", Vector3(8.0, 0.15, -12.0), 0.0)
	_place(chunk, "hero_nagrik", Vector3(8.0, 0.15, 12.0), 0.0)

	# Rear avenue facades along X = +-23.8 facing the outer X = +-32 perimeter avenues
	_place(chunk, "hero_rear", Vector3(-23.8, 0.15, 0.0), PI)
	_place(chunk, "hero_rear", Vector3(23.8, 0.15, 0.0), 0.0)

	_add_street_lamps_ns(chunk, [-19.0, 0.0, 19.0])
	_place(chunk, "tree", Vector3(-5.8, 0.15, -23.5))
	_place(chunk, "tree", Vector3(-5.8, 0.15, 1.1), 0.0, 0.92)
	_place(chunk, "tree", Vector3(-5.8, 0.15, 23.5))
	_place(chunk, "tree", Vector3(5.8, 0.15, -23.5))
	_place(chunk, "tree", Vector3(5.8, 0.15, -1.1), 0.0, 0.90)
	_place(chunk, "tree", Vector3(5.8, 0.15, 23.5))
	# Hero Street (Chunk 0,0) keeps exact approved layout; add only north corner street marker.
	if _env_kit:
		_env_kit.add_street_sign(chunk, Vector3(4.80, 0.15, -26.5), PI * 0.08, "HERO STREET\nFINANCIAL PLAZA ->")


func _populate_national_reserve_chunk(chunk: Node3D) -> void:
	# Chunk (0, -2) provides the clean granite block under NationalReserveBuilding and its South Forecourt.
	_place(chunk, "plaza_base", Vector3.ZERO)
	_place(chunk, "lamp", Vector3(-6.8, 0.15, 25.0), 0.0)
	_place(chunk, "lamp", Vector3(6.8, 0.15, 25.0), PI)
	_place(chunk, "lamp", Vector3(-6.8, 0.15, 16.0), 0.0)
	_place(chunk, "lamp", Vector3(6.8, 0.15, 16.0), PI)
	_place(chunk, "tree", Vector3(-23.5, 0.15, 24.5), 0.0, 0.92)
	_place(chunk, "tree", Vector3(23.5, 0.15, 24.5), 0.0, 0.92)
	_place(chunk, "tree", Vector3(-23.5, 0.15, 15.0), 0.0, 0.90)
	_place(chunk, "tree", Vector3(23.5, 0.15, 15.0), 0.0, 0.90)

	# Perimeter lighting & environmental storytelling around the Reserve compound
	_place(chunk, "lamp", Vector3(-27.35, 0.15, -4.0), 0.0)
	_place(chunk, "lamp", Vector3(27.35, 0.15, -4.0), PI)
	_place(chunk, "lamp", Vector3(-14.0, 0.15, -27.3), -PI * 0.5)
	_place(chunk, "lamp", Vector3(14.0, 0.15, -27.3), -PI * 0.5)
	if _env_kit:
		_env_kit.add_parked_patrol_cruiser(chunk, Vector3(12.2, 0.15, 21.2), -0.32, true)
		_env_kit.add_utility_cabinet(chunk, Vector3(-14.2, 0.15, 19.8), 0.0)
		_env_kit.add_cctv_mast(chunk, Vector3(-16.5, 0.15, 23.2), 0.45)
		_env_kit.add_cctv_mast(chunk, Vector3(16.5, 0.15, 23.2), -0.45)
		_env_kit.add_planter_box(chunk, Vector3(-18.5, 0.15, 24.8))
		_env_kit.add_planter_box(chunk, Vector3(18.5, 0.15, 24.8))
		_env_kit.add_planter_box(chunk, Vector3(-26.8, 0.15, -18.0))
		_env_kit.add_planter_box(chunk, Vector3(26.8, 0.15, -18.0))
		_env_kit.add_cctv_mast(chunk, Vector3(0.0, 0.15, -27.3), PI)
		_env_kit.add_street_sign(chunk, Vector3(-10.5, 0.15, 26.8), 0.0, "NATIONAL RESERVE PLAZA\nSECURITY CHECKPOINT")


func _populate_financial_avenue_chunk(chunk: Node3D, h: int) -> void:
	# Chunk (0, -1): Main North-South Financial Avenue leading directly into National Reserve.
	_place(chunk, "road_ns", Vector3.ZERO)
	# Note: all buildings in pool must share West-facing-East origin convention (-8 at rot 0, +8 at rot PI).
	var pool := ["corp_fincorp", "corp_infotech", "comm_cafe", "hero_apex"]
	_place(chunk, pool[h % pool.size()], Vector3(-8.0, 0.15, -12.0), 0.0)
	_place(chunk, pool[(h + 1) % pool.size()], Vector3(-8.0, 0.15, 12.0), 0.0)
	_place(chunk, pool[(h + 2) % pool.size()], Vector3(8.0, 0.15, -12.0), PI)
	_place(chunk, pool[(h + 3) % pool.size()], Vector3(8.0, 0.15, 12.0), PI)
	_place(chunk, "hero_rear", Vector3(-23.8, 0.15, 0.0), PI)
	_place(chunk, "hero_rear", Vector3(23.8, 0.15, 0.0), 0.0)
	_add_street_lamps_ns(chunk, [-19.0, 0.0, 19.0])
	_place(chunk, "tree", Vector3(-5.8, 0.15, -23.2))
	_place(chunk, "tree", Vector3(5.8, 0.15, 23.2))

	if _env_kit:
		# Keep road lane x in [-4.2, +4.2] and sidewalk lane |x| in [5.2, 7.0] unobstructed.
		_env_kit.add_road_stop_zone(chunk, -24.5, 0.01)
		_env_kit.add_security_barrier(chunk, Vector3(-4.52, 0.15, -26.0), 0.0)
		_env_kit.add_security_barrier(chunk, Vector3(4.52, 0.15, -26.0), 0.0)
		_env_kit.add_traffic_cone(chunk, Vector3(-4.42, 0.15, -22.8))
		_env_kit.add_traffic_cone(chunk, Vector3(4.42, 0.15, -22.8))
		_env_kit.add_traffic_cone(chunk, Vector3(-4.42, 0.15, -29.2))
		_env_kit.add_traffic_cone(chunk, Vector3(4.42, 0.15, -29.2))
		_env_kit.add_street_sign(chunk, Vector3(4.95, 0.15, -21.5), -0.15, "NATIONAL RESERVE\nLOCKDOWN ZONE AHEAD")
		_env_kit.add_cctv_mast(chunk, Vector3(-4.95, 0.15, -14.5), 0.35)
		_env_kit.add_utility_cabinet(chunk, Vector3(-6.8, 0.15, -2.5), 0.0)
		_env_kit.add_street_sign(chunk, Vector3(-5.0, 0.15, 16.0), 0.25, "CENTRAL PARK <-\nRESERVE PLAZA ^")


func _populate_commercial_chunk(chunk: Node3D, coords: Vector2i, h: int) -> void:
	if coords == Vector2i(0, -1):
		_populate_financial_avenue_chunk(chunk, h)
		return
	var is_ew := (coords == Vector2i(-1, 0))
	var pool := ["comm_cafe", "comm_medical", "comm_hardware", "hero_verma", "hero_apex"]
	var k0: String = pool[h % pool.size()]
	var k1: String = pool[(h + 1) % pool.size()]
	var k2: String = pool[(h + 2) % pool.size()]
	var k3: String = pool[(h + 3) % pool.size()]

	if is_ew:
		_place(chunk, "road_ew", Vector3.ZERO)
		# North buildings (z = -8, facing South -> rot = -PI/2)
		_place(chunk, k0, Vector3(-12.0, 0.15, -8.0), -PI * 0.5)
		_place(chunk, k1, Vector3(12.0, 0.15, -8.0), -PI * 0.5)
		# South buildings (z = +8, facing North -> rot = +PI/2)
		_place(chunk, k2, Vector3(-12.0, 0.15, 8.0), PI * 0.5)
		_place(chunk, k3, Vector3(12.0, 0.15, 8.0), PI * 0.5)
		_place(chunk, "hero_rear", Vector3(0.0, 0.15, -23.8), PI * 0.5)
		_place(chunk, "hero_rear", Vector3(0.0, 0.15, 23.8), -PI * 0.5)
		_add_street_lamps_ew(chunk, [-18.0, 0.0, 18.0])
		_place(chunk, "tree", Vector3(-23.2, 0.15, -5.8))
		_place(chunk, "tree", Vector3(23.2, 0.15, 5.8))
	else:
		_place(chunk, "road_ns", Vector3.ZERO)
		_place(chunk, k0, Vector3(-8.0, 0.15, -12.0), 0.0)
		_place(chunk, k1, Vector3(-8.0, 0.15, 12.0), 0.0)
		_place(chunk, k2, Vector3(8.0, 0.15, -12.0), PI)
		_place(chunk, k3, Vector3(8.0, 0.15, 12.0), PI)
		_place(chunk, "hero_rear", Vector3(-23.8, 0.15, 0.0), PI)
		_place(chunk, "hero_rear", Vector3(23.8, 0.15, 0.0), 0.0)
		_add_street_lamps_ns(chunk, [-19.0, 0.0, 19.0])
		_place(chunk, "tree", Vector3(-5.8, 0.15, -23.2))
		_place(chunk, "tree", Vector3(5.8, 0.15, 23.2))


func _populate_market_chunk(chunk: Node3D, coords: Vector2i, h: int) -> void:
	_place(chunk, "road_bazaar", Vector3.ZERO)
	# Tighter bazaar street frontage (X = +-8.0), wide pedestrian sidewalks with street stalls at X = +-4.4!
	var pool := ["mkt_textiles", "comm_cafe", "comm_hardware", "res_a"]
	_place(chunk, pool[h % pool.size()], Vector3(-8.0, 0.15, -12.0), 0.0)
	_place(chunk, pool[(h + 1) % pool.size()], Vector3(-8.0, 0.15, 12.0), 0.0)
	_place(chunk, pool[(h + 2) % pool.size()], Vector3(8.0, 0.15, -12.0), PI)
	_place(chunk, pool[(h + 3) % pool.size()], Vector3(8.0, 0.15, 12.0), PI)

	# Rear facades on outer avenues
	_place(chunk, "hero_rear", Vector3(-23.8, 0.15, 0.0), PI)
	_place(chunk, "hero_rear", Vector3(23.8, 0.15, 0.0), 0.0)

	# Roadside wooden market vendor stalls along the wide bazaar sidewalks
	for sz in [-16.5, -7.5, 7.5, 16.5]:
		if (int(absf(sz)) + coords.x) % 2 == 0:
			_place(chunk, "stall", Vector3(-4.2, 0.15, sz), 0.0)
		else:
			_place(chunk, "stall", Vector3(4.2, 0.15, sz), PI)

	_add_street_lamps_ns(chunk, [-20.0, 0.0, 20.0], 3.3)
	_place(chunk, "tree", Vector3(-25.5, 0.15, -24.5), 0.0, 0.9)
	_place(chunk, "tree", Vector3(25.5, 0.15, 24.5), 0.0, 0.9)


func _populate_corporate_chunk(chunk: Node3D, coords: Vector2i, h: int) -> void:
	if (coords.x + coords.y) % 2 == 0:
		# High-rise Corporate Canyon Street (NS)
		_place(chunk, "road_ns", Vector3.ZERO)
		var cpool := ["corp_fincorp", "corp_infotech", "hero_apex"]
		_place(chunk, cpool[h % cpool.size()], Vector3(-8.0, 0.15, -12.0), 0.0)
		_place(chunk, cpool[(h + 1) % cpool.size()], Vector3(-8.0, 0.15, 12.0), 0.0)
		_place(chunk, cpool[(h + 2) % cpool.size()], Vector3(8.0, 0.15, -12.0), PI)
		_place(chunk, cpool[h % cpool.size()], Vector3(8.0, 0.15, 12.0), PI)
		_add_street_lamps_ns(chunk, [-18.0, 0.0, 18.0])
		_add_outer_avenue_trees(chunk)
	else:
		# Corporate Forecourt & Twin Office Plaza Block
		_place(chunk, "plaza_base", Vector3.ZERO)
		_place(chunk, "corp_fincorp", Vector3(-8.5, 0.15, -11.5), 0.0)
		_place(chunk, "corp_infotech", Vector3(-8.5, 0.15, 11.5), 0.0)
		_place(chunk, "corp_infotech", Vector3(8.5, 0.15, -11.5), PI)
		_place(chunk, "corp_fincorp", Vector3(8.5, 0.15, 11.5), PI)
		_place(chunk, "lamp", Vector3(-3.5, 0.15, 0.0), 0.0)
		_place(chunk, "lamp", Vector3(3.5, 0.15, 0.0), PI)
		_place(chunk, "bench", Vector3(-2.5, 0.15, -14.0), 0.0)
		_place(chunk, "bench", Vector3(2.5, 0.15, 14.0), PI)
		_add_outer_avenue_trees(chunk)
		if _env_kit:
			_env_kit.add_directory_totem(chunk, Vector3(-3.2, 0.15, 0.0), 0.0, "CORPORATE PLAZA\nFINCORP • INFOTECH")
			_env_kit.add_planter_box(chunk, Vector3(-3.0, 0.15, -5.5))
			_env_kit.add_planter_box(chunk, Vector3(3.0, 0.15, 5.5))
			_env_kit.add_parked_patrol_cruiser(chunk, Vector3(13.5, 0.15, 22.5), PI * 0.5, false)
			_env_kit.add_utility_cabinet(chunk, Vector3(-16.0, 0.15, -24.5), 0.0)


func _populate_residential_chunk(chunk: Node3D, coords: Vector2i, h: int) -> void:
	if abs(coords.x + coords.y) % 2 == 1:
		# Residential Lane with Indian Housing Societies
		_place(chunk, "road_ew", Vector3.ZERO)
		_place(chunk, "res_a" if (h % 2 == 0) else "res_b", Vector3(-11.5, 0.15, -8.5), -PI * 0.5)
		_place(chunk, "res_b" if (h % 2 == 0) else "res_a", Vector3(11.5, 0.15, -8.5), -PI * 0.5)
		_place(chunk, "res_b" if (h % 2 == 0) else "res_a", Vector3(-11.5, 0.15, 8.5), PI * 0.5)
		_place(chunk, "res_a" if (h % 2 == 0) else "res_b", Vector3(11.5, 0.15, 8.5), PI * 0.5)
		_add_street_lamps_ew(chunk, [-18.0, 0.0, 18.0])
		_add_outer_avenue_trees(chunk)
		if _env_kit:
			_env_kit.add_utility_cabinet(chunk, Vector3(-22.0, 0.15, -5.2), 0.0)
			_env_kit.add_street_sign(chunk, Vector3(22.0, 0.15, 4.9), PI * 0.5, "SECTOR HOUSING\nRESIDENTIAL LANE")
	else:
		# Gated Residential Society Courtyard Block (walkable central garden!)
		_place(chunk, "plaza_base", Vector3.ZERO)
		_place(chunk, "res_a", Vector3(-11.0, 0.15, -12.0), 0.0)
		_place(chunk, "res_b", Vector3(-11.0, 0.15, 12.0), 0.0)
		_place(chunk, "res_b", Vector3(11.0, 0.15, -12.0), PI)
		_place(chunk, "res_a", Vector3(11.0, 0.15, 12.0), PI)
		_place(chunk, "tree", Vector3(0.0, 0.15, -7.0))
		_place(chunk, "tree", Vector3(0.0, 0.15, 7.0))
		_place(chunk, "bench", Vector3(-3.2, 0.15, 0.0), 0.0)
		_place(chunk, "bench", Vector3(3.2, 0.15, 0.0), PI)
		_place(chunk, "lamp", Vector3(-4.0, 0.15, -16.0), 0.0)
		_place(chunk, "lamp", Vector3(4.0, 0.15, 16.0), PI)
		if _env_kit:
			_env_kit.add_planter_box(chunk, Vector3(0.0, 0.15, 0.0))
			_env_kit.add_bollard(chunk, Vector3(-4.5, 0.15, -24.5))
			_env_kit.add_bollard(chunk, Vector3(4.5, 0.15, -24.5))
			_env_kit.add_parked_patrol_cruiser(chunk, Vector3(-14.5, 0.15, 22.8), PI * 0.5, false)


func _populate_civic_park_chunk(chunk: Node3D) -> void:
	_place(chunk, "plaza_base", Vector3.ZERO)
	_place(chunk, "park_48", Vector3(0.0, 0.15, 0.0))
	_add_street_lamps_ns(chunk, [-20.0, 20.0], 25.5)
	if _env_kit:
		_env_kit.add_street_sign(chunk, Vector3(24.6, 0.15, -4.5), PI * 0.5, "CENTRAL CIVIC PARK\nRESERVE PLAZA ->")
		_env_kit.add_utility_cabinet(chunk, Vector3(25.2, 0.15, 5.0), PI * 0.5)
		_env_kit.add_planter_box(chunk, Vector3(-25.2, 0.15, -25.2))
		_env_kit.add_planter_box(chunk, Vector3(25.2, 0.15, 25.2))


func _populate_civic_transit_chunk(chunk: Node3D) -> void:
	_place(chunk, "plaza_base", Vector3.ZERO)
	_place(chunk, "civic_hall", Vector3(-8.5, 0.15, 0.0), 0.0)
	_place(chunk, "shelter", Vector3(14.5, 0.15, -11.0), 0.0)
	_place(chunk, "shelter", Vector3(14.5, 0.15, 11.0), 0.0)
	_place(chunk, "bench", Vector3(10.0, 0.15, -6.0), PI)
	_place(chunk, "bench", Vector3(10.0, 0.15, 6.0), PI)
	_place(chunk, "tree", Vector3(14.0, 0.15, -16.0))
	_place(chunk, "tree", Vector3(14.0, 0.15, 16.0))
	_place(chunk, "lamp", Vector3(14.0, 0.15, 0.0), PI)
	_place(chunk, "lamp", Vector3(14.0, 0.15, -21.0), PI)
	_place(chunk, "lamp", Vector3(14.0, 0.15, 21.0), PI)
	_add_outer_avenue_trees(chunk)
	if _env_kit:
		_env_kit.add_bus_bay_markings(chunk, 8.2, -11.0)
		_env_kit.add_bus_bay_markings(chunk, 8.2, 11.0)
		_env_kit.add_parked_transit_van(chunk, Vector3(8.2, 0.15, -11.0), 0.0)
		for bz in [-16.0, -6.0, 6.0, 16.0]:
			_env_kit.add_bollard(chunk, Vector3(11.8, 0.15, bz))
		_env_kit.add_directory_totem(chunk, Vector3(13.5, 0.15, 3.2), PI * 0.5, "SECTOR 7 TRANSIT\nBUS TERMINAL • RESERVE")
		_env_kit.add_utility_cabinet(chunk, Vector3(18.5, 0.15, -22.5), 0.0)
		_env_kit.add_street_sign(chunk, Vector3(23.5, 0.15, 19.5), PI * 0.5, "NATIONAL RESERVE ->\nEAST PLAZA")


func _populate_civic_plaza_chunk(chunk: Node3D) -> void:
	_place(chunk, "plaza_base", Vector3.ZERO)
	_place(chunk, "clocktower", Vector3(0.0, 0.15, 0.0))
	_place(chunk, "civic_hall", Vector3(10.5, 0.15, 0.0), PI)
	_place(chunk, "comm_cafe", Vector3(-11.5, 0.15, 0.0), 0.0)
	_place(chunk, "bench", Vector3(-4.5, 0.15, -6.5), 0.0)
	_place(chunk, "bench", Vector3(-4.5, 0.15, 6.5), 0.0)
	_place(chunk, "lamp", Vector3(-4.5, 0.15, -14.0), 0.0)
	_place(chunk, "lamp", Vector3(-4.5, 0.15, 14.0), 0.0)
	_add_outer_avenue_trees(chunk)
	if _env_kit:
		_env_kit.add_directory_totem(chunk, Vector3(-4.2, 0.15, 0.0), PI * 0.5, "CLOCKTOWER SQUARE\nCIVIC HALL • CAFE")
		for bx in [-3.8, 3.8]:
			for bz in [-3.8, 3.8]:
				_env_kit.add_bollard(chunk, Vector3(bx, 0.15, bz))
		_env_kit.add_planter_box(chunk, Vector3(-16.0, 0.15, -16.0))
		_env_kit.add_planter_box(chunk, Vector3(-16.0, 0.15, 16.0))


func _populate_perimeter_edge_chunk(chunk: Node3D, coords: Vector2i, h: int) -> void:
	# Completes outer Ring Boulevard roads seamlessly & frames city edge with distant skyline blocks
	_place(chunk, "plaza_base", Vector3.ZERO)
	# Place perimeter buildings facing inward toward the core city so no void ever appears
	var bkeys := ["res_b", "corp_infotech", "res_a", "corp_fincorp"]
	var b0: String = bkeys[h % bkeys.size()]
	var b1: String = bkeys[(h + 1) % bkeys.size()]
	if abs(coords.x) > Layout.CITY_HALF_EXTENT:
		var rot := PI if coords.x > 0 else 0.0
		var x_pos := -9.0 if coords.x > 0 else 9.0
		_place(chunk, b0, Vector3(x_pos, 0.15, -12.0), rot)
		_place(chunk, b1, Vector3(x_pos, 0.15, 12.0), rot)
	else:
		var rot := PI * 0.5 if coords.y > 0 else -PI * 0.5
		var z_pos := -9.0 if coords.y > 0 else 9.0
		_place(chunk, b0, Vector3(-12.0, 0.15, z_pos), rot)
		_place(chunk, b1, Vector3(12.0, 0.15, z_pos), rot)
	_add_outer_avenue_trees(chunk)


func _cull_distant_streetlights(player_pos: Vector3) -> void:
	var night_factor := 0.0
	if lighting_controller and "current_night_factor" in lighting_controller:
		night_factor = lighting_controller.current_night_factor
	if night_factor <= 0.02:
		return

	var max_dist_sq := 38.0 * 38.0
	for node in get_tree().get_nodes_in_group("street_lights"):
		if node is Node3D and is_instance_valid(node):
			var n3d := node as Node3D
			var d2: float = n3d.global_position.distance_squared_to(player_pos)
			n3d.visible = d2 <= max_dist_sq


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
	_env_kit = null
	_player_node = null


func get_telemetry() -> Dictionary:
	var pos := _player_node.global_position if _player_node else Vector3.ZERO
	return {
		"active_chunks": _loaded_chunks.size(),
		"player_chunk": _player_chunk,
		"district": Layout.get_district_display_name(_player_chunk),
		"last_load_ms": _last_load_ms,
		"player_pos": pos
	}
