## Automated integration & regression tests for H3 Streaming Upgrade,
## velocity lookahead (65-85 m/s), multi-anchor tracking, async cache lifecycle,
## chunk light registry, region dispatch, and Downtown/Race/Garage/Input regressions.
extends RefCounted

const StreetCityWorldScene := preload("res://game/world/street_city.tscn")
const RegionDefScript := preload("res://game/world/regions/world_region_definition.gd")
const WorldRegionPortal := preload("res://game/world/regions/world_region_portal.gd")
const WorldRegionRegistry := preload("res://game/world/regions/world_region_registry.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const StreetInputScript := preload("res://game/core/street_input.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")

const TEST_PROFILE_PATH := "user://test_h3_streaming_profile.cfg"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


class FakeProvider:
	extends RefCounted
	static var spawned_coords: Array[Vector2i] = []
	static func get_scene_paths() -> Dictionary:
		return {"dummy_marker": "res://game/world/downtown/props/prop_bollard_metro.tscn"}
	static func populate_chunk(chunk: Node3D, coords: Vector2i, _scenes: Dictionary) -> void:
		spawned_coords.append(coords)
		var marker := Node3D.new()
		marker.name = "SyntheticRegionMarker"
		chunk.add_child(marker)


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_cleanup_temp_profile()
	PlayerProfileScript.reset_to_defaults()
	VehicleCatalogScript.reset_to_default_catalog()
	StreetInputScript.clear_all_virtual_sources()

	await _test_predictive_lookahead_and_reverse_safety(root)
	await _test_multi_anchor_and_duplicate_invariants(root)
	await _test_chunk_restore_light_registry_and_budget(root)
	await _test_async_cache_failure_ownership_and_eviction(root)
	await _test_region_aware_dispatch_prevents_skirt_overwrite(root)
	await _test_synthetic_second_region_portal_map_and_cache(root)
	await _test_unknown_region_and_skyline_collar_boundaries(root)
	await _test_downtown_race_garage_input_regressions(root)

	StreetInputScript.clear_all_virtual_sources()
	_cleanup_temp_profile()
	PlayerProfileScript.reset_to_defaults()
	VehicleCatalogScript.reset_to_default_catalog()

	return {
		"suite": "WorldStreamingH3",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors.duplicate(),
	}


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)


func _cleanup_temp_profile() -> void:
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))


func _mount_city(root: Node, district: String = "downtown"):
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("vikas_street_sedan")
	PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true)
	PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true)
	var world := StreetCityWorldScene.instantiate()
	world.set_initial_district(district)
	root.add_child(world)
	await root.get_tree().process_frame
	await root.get_tree().physics_frame
	return world


func _unmount_city(world: Node, root: Node) -> void:
	if world and is_instance_valid(world):
		if world.get_parent() == root:
			root.remove_child(world)
		world.free()
	await root.get_tree().process_frame


func _test_predictive_lookahead_and_reverse_safety(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer
	_check(streamer != null, "Streamer exists in StreetCityWorld.")

	# Simulated 80 m/s forward drive along +Z from origin
	streamer.simulate_streaming_step(Vector3(0.0, 0.0, 0.0), Vector2(0.0, 80.0), 0.016, false)
	_check(streamer._lookahead_chunk.y >= 1, "80 m/s +Z velocity advances lookahead chunk ahead of origin (got %s)." % str(streamer._lookahead_chunk))
	_check(streamer._loaded_chunks.has(Vector2i(0, 0)), "Immediate safety chunk under player stays loaded.")
	_check(streamer.check_invariants().is_empty(), "No duplicate/overlapping chunk states after forward lookahead.")

	# Sudden reverse at 70 m/s along -Z must keep current chunk loaded and shift lookahead -Z
	streamer.simulate_streaming_step(Vector3(0.0, 0.0, 0.0), Vector2(0.0, -70.0), 0.016, true)
	_check(streamer._lookahead_chunk.y <= -1, "Sudden reverse velocity shifts lookahead to -Z (got %s)." % str(streamer._lookahead_chunk))
	_check(streamer._loaded_chunks.has(Vector2i(0, 0)), "Reversing never unloads chunk underneath player.")
	_check(streamer.check_invariants().is_empty(), "Invariants remain clean after sudden reverse.")

	# Step across multiple 65-85 m/s frames and verify lookahead chunks load ahead cleanly
	for i in range(6):
		var z_pos := float(i) * 40.0
		streamer.simulate_streaming_step(Vector3(0.0, 0.0, z_pos), Vector2(0.0, 85.0), 0.016, true)
		_check(streamer._loaded_chunks.has(streamer._player_chunk), "Player chunk remains loaded at step %d (%s)." % [i, str(streamer._player_chunk)])
	_check(streamer.check_invariants().is_empty(), "Invariants hold across high-speed 85 m/s sweep.")

	await _unmount_city(world, root)


func _test_multi_anchor_and_duplicate_invariants(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer

	var a1 := Node3D.new()
	var a2 := Node3D.new()
	world.add_child(a1)
	world.add_child(a2)
	a1.global_position = Vector3(64.0 * 4.0, 0.0, 0.0)
	a2.global_position = Vector3(-64.0 * 4.0, 0.0, 0.0)
	var anchors: Array[Node3D] = [a1, a2]
	streamer.set_tracked_anchors(anchors)

	# Move BOTH anchors simultaneously in one tick; ensure both are tracked (no break after first)
	a1.global_position = Vector3(64.0 * 5.0, 0.0, 0.0)
	a2.global_position = Vector3(-64.0 * 5.0, 0.0, 0.0)
	streamer.simulate_streaming_step(Vector3.ZERO, Vector2.ZERO, 0.016, true)
	_check(streamer._anchor_chunks.get(a1.get_instance_id(), Vector2i.ZERO) == Vector2i(5, 0), "Anchor 1 chunk updated to (5,0).")
	_check(streamer._anchor_chunks.get(a2.get_instance_id(), Vector2i.ZERO) == Vector2i(-5, 0), "Anchor 2 chunk updated simultaneously to (-5,0).")
	_check(streamer.check_invariants().is_empty(), "Multi-anchor tracking preserves mutual-exclusion invariants.")

	# Clearing anchors removes distant anchor ownership cleanly while preserving player chunk
	var no_anchors: Array[Node3D] = []
	streamer.set_tracked_anchors(no_anchors)
	streamer.simulate_streaming_step(Vector3.ZERO, Vector2.ZERO, 0.016, true)
	_check(streamer._loaded_chunks.has(Vector2i(0, 0)), "Player chunk preserved after clearing AI anchors.")
	_check(streamer.check_invariants().is_empty(), "Invariants clean after anchor clear.")

	a1.queue_free()
	a2.queue_free()
	await _unmount_city(world, root)


func _test_chunk_restore_light_registry_and_budget(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer
	var initial_lights: int = streamer._get_registered_light_count()
	_check(initial_lights > 0, "Chunk light registry tracks Downtown street lights (%d)." % initial_lights)

	# Step far enough to queue some chunks for unload (not freed yet), then immediately return
	streamer.simulate_streaming_step(Vector3(0.0, 0.0, 128.0), Vector2.ZERO, 0.016, false)
	var before_restores: int = streamer._total_restores
	streamer.simulate_streaming_step(Vector3(0.0, 0.0, 0.0), Vector2.ZERO, 0.016, true)
	_check(streamer._total_restores > before_restores, "Rapid return restores queued pending-unload chunks instead of respawning.")
	_check(streamer.check_invariants().is_empty(), "Chunk restore keeps invariants intact.")

	# Time budget processes multiple queued operations inside a single call when allowed
	streamer.force_update_streaming(Vector3(0.0, 0.0, -128.0))
	streamer.frame_budget_usec = 8000
	streamer.max_operations_per_frame = 6
	streamer.simulate_streaming_step(Vector3(0.0, 0.0, 128.0), Vector2(0.0, 80.0), 0.016, false)
	var q_before: int = streamer._pending_chunks.size() + streamer._pending_unload_chunks.size()
	if q_before > 1:
		streamer._drain_streaming_queues(Time.get_ticks_usec(), Vector3(0.0, 0.0, 128.0), Vector2(0.0, 80.0))
		var q_after: int = streamer._pending_chunks.size() + streamer._pending_unload_chunks.size()
		_check(q_after <= q_before - 2, "Time-budgeted drain processes multiple operations in one frame (%d -> %d)." % [q_before, q_after])

	# Verify DAY/SUNSET/NIGHT presets preserve light toggling with chunk-indexed culling
	var lighting = world.lighting
	if lighting:
		lighting.apply_preset(lighting.Preset.NIGHT)
		streamer._cull_distant_streetlights(Vector3.ZERO)
		lighting.apply_preset(lighting.Preset.DAY)
		_check(is_equal_approx(lighting.current_night_factor, 0.0), "DAY preset keeps night_factor at 0.0.")

	# Teardown clears all registries cleanly
	var streamer_ref = streamer
	await _unmount_city(world, root)
	_check(not is_instance_valid(streamer_ref), "World teardown frees streamer cleanly.")


func _test_async_cache_failure_ownership_and_eviction(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer
	var reg: WorldRegionRegistry = streamer.get_region_registry()

	# Synthetic region with one broken manifest path -> must record failure without deadlocking chunk spawn
	var broken := RegionDefScript.new()
	broken.region_id = "synth_broken"
	broken.display_name = "Synthetic Broken"
	broken.chunk_rect = Rect2i(10, 10, 2, 2)
	broken.world_bounds_xz = Rect2(608.0, 608.0, 128.0, 128.0)
	broken.asset_manifest = {"bad": "res://game/world/does_not_exist_h3_stream.tscn"}
	_check(bool(reg.register_region(broken, false)["ok"]), "Broken synthetic region registered with check_manifest_files=false.")

	streamer.request_region_manifest("synth_broken", false)
	var b_stats: Dictionary = streamer.get_region_cache_stats().get("synth_broken", {})
	_check(int(b_stats.get("failed", 0)) == 1, "Missing manifest asset recorded under failed count.")
	_check(streamer._is_region_ready_for_chunk("synth_broken", false), "Failed asset does not permanently deadlock chunk readiness.")

	# Synthetic valid region loads, stays cached while active, and evicts after departure
	FakeProvider.spawned_coords.clear()
	var valid_r := RegionDefScript.new()
	valid_r.region_id = "synth_valid"
	valid_r.display_name = "Synthetic Valid"
	valid_r.chunk_rect = Rect2i(20, 20, 2, 2)
	valid_r.world_bounds_xz = Rect2(1248.0, 1248.0, 128.0, 128.0)
	valid_r.provider_script = FakeProvider
	_check(bool(reg.register_region(valid_r, false)["ok"]), "Valid synthetic region registered.")

	streamer.force_update_streaming(Vector3(20.0 * 64.0, 0.0, 20.0 * 64.0))
	_check(streamer.get_region_cache_stats().has("synth_valid"), "Synthetic valid region cache created while active.")
	_check(int(streamer.get_region_cache_stats()["synth_valid"]["active_chunks"]) >= 1, "Cache tracks active_chunks ownership.")

	# Return far away to Downtown -> distant synthetic region cache must evict cleanly
	streamer.force_update_streaming(Vector3.ZERO)
	_check(not streamer.get_region_cache_stats().has("synth_valid"), "Unused distant region cache evicted after departure.")

	await _unmount_city(world, root)


func _test_region_aware_dispatch_prevents_skirt_overwrite(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer
	var reg: WorldRegionRegistry = streamer.get_region_registry()

	FakeProvider.spawned_coords.clear()
	var adj_r := RegionDefScript.new()
	adj_r.region_id = "synth_north"
	adj_r.display_name = "Synthetic North"
	# Occupies (0, -3), which would otherwise be inside Downtown's skyline collar!
	adj_r.chunk_rect = Rect2i(0, -3, 1, 1)
	adj_r.world_bounds_xz = Rect2(-32.0, -224.0, 64.0, 64.0)
	adj_r.provider_script = FakeProvider
	_check(bool(reg.register_region(adj_r, false)["ok"]), "Adjacent synthetic north region registered inside skyline collar.")

	streamer.force_update_streaming(Vector3(0.0, 0.0, -3.0 * 64.0))
	_check(FakeProvider.spawned_coords.has(Vector2i(0, -3)), "Region-aware dispatch routes (0,-3) to owning region instead of Downtown skyline skirt.")
	var spawned_chunk: Node3D = streamer._loaded_chunks.get(Vector2i(0, -3))
	_check(spawned_chunk != null and spawned_chunk.get_node_or_null("SyntheticRegionMarker") != null, "Spawned chunk contains owning region content, not skyline skirt.")

	await _unmount_city(world, root)


func _test_synthetic_second_region_portal_map_and_cache(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer
	var reg: WorldRegionRegistry = streamer.get_region_registry()
	reg.unregister_region("highway_south")
	reg.unregister_region("circuit_nayagarh")
	var dt_orig: RegionDefScript = reg.get_region("downtown")
	var dt_mem := dt_orig.duplicate() as RegionDefScript
	var dt_portal := WorldRegionPortal.new()
	dt_portal.portal_id = "north_test_gate"
	dt_portal.target_region_id = "synth_east_highland"
	dt_portal.target_portal_id = "west_test_gate"
	dt_portal.world_pos = Vector3(64.0 * 2.0, 0.0, 0.0)
	dt_portal.yaw = PI * 0.5
	dt_portal.road_width = 12.0
	dt_mem.portals = [dt_portal]
	reg.unregister_region("downtown")
	_check(bool(reg.register_region(dt_mem, false)["ok"]), "In-memory Downtown portal copy registered.")

	FakeProvider.spawned_coords.clear()
	var second := RegionDefScript.new()
	second.region_id = "synth_east_highland"
	second.display_name = "Synthetic East Highland"
	second.region_type = "mountain"
	# Adjacent east edge inside collar (x=2,3) and extending outside collar (x=4,5).
	second.chunk_rect = Rect2i(2, -1, 4, 3)
	second.world_bounds_xz = Rect2(96.0, -96.0, 256.0, 192.0)
	second.min_elevation_y = 0.0
	second.max_elevation_y = 25.0
	second.provider_script = FakeProvider
	var sp := WorldRegionPortal.new()
	sp.portal_id = "west_test_gate"
	sp.target_region_id = "downtown"
	sp.target_portal_id = "north_test_gate"
	sp.world_pos = Vector3(64.0 * 2.0, 0.0, 0.0)
	sp.yaw = -PI * 0.5
	sp.road_width = 12.0
	second.portals = [sp]
	second.nav_nodes = [
		{"id": "gate", "pos": Vector3(128.0, 0.0, 0.0), "portal_id": "west_test_gate"},
		{"id": "ridge", "pos": Vector3(256.0, 25.0, 0.0), "portal_id": ""},
	]
	second.nav_edges = [
		{"a": "gate", "b": "ridge", "width": 12.0, "tier": "highway"},
	]
	second.road_segments = [
		{"name": "Highland Link", "a": Vector2(128.0, 0.0), "b": Vector2(256.0, 0.0), "width": 12.0, "tier": "highway", "elev_a": 0.0, "elev_b": 25.0},
	]
	_check(bool(reg.register_region(second, false)["ok"]), "Synthetic second region registered in memory.")

	# Rebuild WorldMapDatabase from updated registry and verify outlines + cross-region route.
	world._setup_navigation_map()
	var map_db = world._map_db
	_check(map_db.portal_validation_errors.is_empty(), "Synthetic portal pair validates with zero errors.")
	_check(map_db.unloaded_region_outlines.size() == 1 and String(map_db.unloaded_region_outlines[0].get("region_id", "")) == "synth_east_highland", "Unloaded-region map outline exposed for second region.")
	var cross: Dictionary = map_db.compute_route(Vector3(0.0, 0.0, 0.0), Vector3(256.0, 25.0, 0.0))
	_check(bool(cross.get("reachable", false)) and float(cross.get("distance", 0.0)) > 250.0, "Cross-region route resolves through portal to second region (%.1fm)." % float(cross.get("distance", 0.0)))

	# Open and close WorldMapOverlay with unloaded-region outline present (must not error).
	if world.world_map:
		world.world_map.open_map()
		await root.get_tree().process_frame
		_check(world.world_map.is_open, "WorldMapOverlay opens cleanly with unloaded second-region outline.")
		world.world_map.close_map()
		await root.get_tree().process_frame

	# Clear pre-existing Downtown collar chunk (2,0) via a far jump so fresh dispatch uses the newly registered region.
	streamer.force_update_streaming(Vector3(-64.0 * 12.0, 0.0, 0.0))
	FakeProvider.spawned_coords.clear()

	# Prewarm second region manifest explicitly before crossing portal.
	streamer.prewarm_region_sync("synth_east_highland")
	var pre_stats: Dictionary = streamer.get_region_cache_stats().get("synth_east_highland", {})
	_check(int(pre_stats.get("loaded", 0)) == 1, "prewarm_region_sync loads second-region manifest before entry.")

	# Portal transition signal on StreetCityWorld.
	var transitions: Array[String] = []
	world.active_region_changed.connect(func(old_id: String, new_id: String):
		transitions.append("%s->%s" % [old_id, new_id])
	)
	world._update_active_region(Vector3(200.0, 0.0, 0.0))
	_check(world.get_active_region_id() == "synth_east_highland", "World active_region_id transitions across portal to second region.")
	_check(transitions.has("downtown->synth_east_highland"), "active_region_changed emitted on portal transition.")

	# Provider dispatch inside both collar-overlapping (2,0) and outer (4,0) chunks.
	streamer.force_update_streaming(Vector3(256.0, 0.0, 0.0))
	_check(FakeProvider.spawned_coords.has(Vector2i(2, 0)), "Collar-adjacent (2,0) dispatches to second region provider.")
	_check(FakeProvider.spawned_coords.has(Vector2i(4, 0)), "Outer (4,0) dispatches to second region provider.")
	var c20: Node3D = streamer._loaded_chunks.get(Vector2i(2, 0))
	_check(c20 != null and not c20.name.begins_with("NayagarhSkirt"), "Chunk (2,0) is owned by second region, never skyline skirt.")
	var active_stats: Dictionary = streamer.get_region_cache_stats().get("synth_east_highland", {})
	_check(int(active_stats.get("active_chunks", 0)) >= 2, "Second region cache retains while active chunks are loaded.")

	# Depart far away -> second region unloads and its cache evicts cleanly.
	streamer.force_update_streaming(Vector3(-64.0 * 12.0, 0.0, 0.0))
	_check(not streamer.get_region_cache_stats().has("synth_east_highland"), "Second region cache evicts cleanly after leaving buffer.")
	_check(streamer.check_invariants().is_empty(), "Invariants remain clean after multi-region portal and eviction cycle.")

	await _unmount_city(world, root)
	# Confirm default production registry contains no leaked synthetic test fixtures.
	var fresh_reg: WorldRegionRegistry = WorldRegionRegistry.create_default_registry()
	_check(fresh_reg.get_region_count() == 3 and fresh_reg.get_region("synth_east_highland") == null and fresh_reg.get_region("downtown") != null, "Default production registry stays free of synthetic test fixtures.")


func _test_unknown_region_and_skyline_collar_boundaries(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer

	# Inside skyline collar boundary (unregistered coords): intentionally Downtown skirt.
	_check(streamer._resolve_region_id_for_chunk(Vector2i(-3, -4)) == "downtown", "Boundary (-3,-4) inside collar resolves to downtown skirt.")
	_check(streamer._resolve_region_id_for_chunk(Vector2i(3, -4)) == "downtown", "Boundary (3,-4) inside collar resolves to downtown skirt.")

	# Just outside skyline collar boundary (unregistered coords): empty, no Downtown ownership/gating.
	_check(streamer._resolve_region_id_for_chunk(Vector2i(-4, 0)) == "", "Unregistered (-4,0) outside collar resolves to empty region.")
	_check(streamer._resolve_region_id_for_chunk(Vector2i(0, -5)) == "", "Unregistered (0,-5) outside collar resolves to empty region.")
	_check(streamer._resolve_region_id_for_chunk(Vector2i(-5, -5)) == "", "Unregistered (-5,-5) outside collar resolves to empty region.")
	_check(streamer._resolve_region_id_for_chunk(Vector2i(14, 14)) == "", "Unregistered (14,14) outside collar resolves to empty region.")

	# Force streaming directly at (-3, -4): should spawn NayagarhSkirt_-3_-4 inside collar and EmptyChunk_-4_-4 outside collar.
	streamer.force_update_streaming(Vector3(-3.0 * 64.0, 0.0, -4.0 * 64.0))
	var skirt_c: Node3D = streamer._loaded_chunks.get(Vector2i(-3, -4))
	var empty_c: Node3D = streamer._loaded_chunks.get(Vector2i(-4, -4))
	_check(skirt_c != null and skirt_c.name.begins_with("NayagarhSkirt_"), "Unregistered collar chunk (-3,-4) spawns NayagarhSkirt.")
	_check(empty_c != null and empty_c.name.begins_with("EmptyChunk_") and empty_c.get_child_count() == 0, "Unregistered out-of-collar chunk (-4,-4) spawns empty node with 0 children.")
	_check(not streamer._chunk_region_owner.has(Vector2i(-4, -4)), "Empty out-of-collar chunk does not claim Downtown ownership.")

	# Far unregistered position must leave Downtown cache evictable (not retained by EmptyChunk pending entries).
	streamer.force_update_streaming(Vector3(-12.0 * 64.0, 0.0, -12.0 * 64.0))
	_check(not streamer.get_region_cache_stats().has("downtown"), "Downtown cache evicts when surrounded solely by empty unregistered chunks.")
	_check(streamer.check_invariants().is_empty(), "Invariants stay clean in unregistered void.")

	await _unmount_city(world, root)


func _test_downtown_race_garage_input_regressions(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var veh = world.vehicle
	var player = world.player
	var rm = world.race_manager

	_check(world.get_active_region_id() == "downtown", "StreetCityWorld active region starts in 'downtown'.")
	_check(world.open_showroom_garage(), "Showroom Garage overlay still opens cleanly.")
	world.close_showroom_garage()
	await root.get_tree().process_frame

	veh.enter_vehicle(player)
	await root.get_tree().physics_frame
	_check(rm.start_race(), "RaceManager starts Downtown race with H3 region prewarm.")
	rm._begin_racing()
	_check(rm.state == RaceManagerScript.RaceState.RACING, "Race enters RACING.")
	rm.abort_to_free_roam()
	_check(rm.state == RaceManagerScript.RaceState.IDLE and not veh.race_controls_locked, "Abort restores free roam and unlocks vehicle.")

	# Virtual input cleanup still works alongside H3 streamer
	StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_TOUCH, "Touch", 0)
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_TOUCH, {"accel": 1.0})
	veh._forward_speed = 0.0
	_check(veh.attempt_exit(), "Exit vehicle still succeeds.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Virtual throttle releases on exit.")

	await _unmount_city(world, root)
	_check(not bool(StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_TOUCH).get("registered", true)), "World teardown unregisters virtual source.")
