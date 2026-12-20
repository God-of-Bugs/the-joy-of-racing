extends RefCounted
## Automated tests for H4-Nav: Race Navigation & Track Visibility.

const STREET_CITY_SCENE := preload("res://game/world/street_city.tscn")
const MINIMAP_HUD_SCENE := preload("res://game/ui/minimap_hud.tscn")
const WORLD_MAP_SCENE := preload("res://game/ui/world_map_overlay.tscn")
const RaceDefScript := preload("res://game/race/race_definition.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")
const RaceCheckpointScript := preload("res://game/race/race_checkpoint.gd")
const WorldMapDatabaseScript := preload("res://game/world/map/world_map_database.gd")
const RaceGuidanceVisualsScript := preload("res://game/race/race_route_guidance_visuals.gd")

const TEST_PROFILE_PATH := "user://test_h4nav_player_profile.cfg"


class SpyMapDB extends WorldMapDatabase:
	var projection_calls: int = 0

	func sample_track_projection(world_pos: Vector3, target_gate_idx: int = -1) -> Dictionary:
		projection_calls += 1
		return super.sample_track_projection(world_pos, target_gate_idx)

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_reset_temp_profile()

	_test_route_geometry_and_alignment()
	_test_checkpoint_overshoot_sector_rendering()
	_test_fallback_route_for_custom_definition()
	_test_turn_guidance_and_clustering()
	await _test_map_projection_caching_m2(root)
	await _test_wrong_way_and_secondary_gates(root)
	await _test_world_hud_maps_and_lifecycle(root)

	_cleanup_temp_profile()
	VehicleCatalog.reset_to_default_catalog()
	PlayerProfile.reset_to_defaults()

	return {
		"suite": "RaceNavigationH4Nav",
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


func _reset_temp_profile() -> void:
	_cleanup_temp_profile()
	VehicleCatalog.reset_to_default_catalog()
	PlayerProfile.reset_to_defaults()
	PlayerProfile.select_vehicle("vikas_street_sedan")
	PlayerProfile.save_to_path(TEST_PROFILE_PATH)
	PlayerProfile.load_from_path(TEST_PROFILE_PATH)


func _mount_city(root: Node, district_id: String = "downtown") -> Node:
	var world: Node = STREET_CITY_SCENE.instantiate()
	world.set_initial_district(district_id)
	root.add_child(world)
	await root.get_tree().process_frame
	await root.get_tree().physics_frame
	await root.get_tree().process_frame
	return world


func _unmount_city(root: Node, world: Node) -> void:
	if world != null and is_instance_valid(world):
		world.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame
	await root.get_tree().process_frame


func _test_route_geometry_and_alignment() -> void:
	var def := RaceDefScript.create_downtown_circuit()
	var db := WorldMapDatabaseScript.new(def)

	_check(db.race_route_points.size() == 38, "Expected 38 authoritative route points.")
	_check(db.race_route_closed.size() == 39, "Expected 39 points in closed route polyline.")
	_check(db.race_route_closed[0].is_equal_approx(db.race_route_closed[38]), "Closed polyline must close onto start.")
	_check(db.race_total_length > 735.0 and db.race_total_length < 750.0, "Expected Downtown loop length near 741.6m, got %.2f" % db.race_total_length)

	_check(db.race_checkpoint_wp_indices.size() == def.checkpoints.size() + 1, "Checkpoint index map must include Start/Finish gate.")
	var prev_idx := 0
	for i in range(def.checkpoints.size()):
		var cp_wp: int = int(db.race_checkpoint_wp_indices[i])
		var cp_pos: Vector3 = def.checkpoints[i]["pos"] as Vector3
		var d: float = db.race_route_points[cp_wp].distance_to(Vector2(cp_pos.x, cp_pos.z))
		_check(d < 0.05, "CP%d should align with exact route vertex (dist=%.3f)." % [i + 1, d])
		_check(cp_wp > prev_idx, "CP%d waypoint index (%d) must strictly follow previous (%d)." % [i + 1, cp_wp, prev_idx])
		prev_idx = cp_wp
	_check(int(db.race_checkpoint_wp_indices[def.checkpoints.size()]) == 0, "Finish gate should map to WP[00].")

	# Projection accuracy on South Straight and Turn 1 apex
	var p_straight := db.sample_track_projection(Vector3(-4.5, 0.0, 64.0), 0)
	_check(bool(p_straight["valid"]) and float(p_straight["distance"]) < 0.05, "Projection on CP1 should have ~0m lateral offset.")
	var p_grid := db.sample_track_projection(Vector3(-6.1, 0.05, 16.0), 0)
	_check(bool(p_grid["valid"]) and float(p_grid["distance"]) < 2.0, "Start grid should project cleanly onto last-to-start segment.")

	# Sector-biased projection avoids wrong-street snap approaching Turn 6 chicane
	var p_chicane := db.sample_track_projection(Vector3(10.0, 0.0, -64.0), 7)
	_check(bool(p_chicane["valid"]) and (int(p_chicane["seg_idx"]) == 32 or int(p_chicane["seg_idx"]) == 31), "Sector-biased projection should stay on North Cross approach.")


func _test_checkpoint_overshoot_sector_rendering() -> void:
	var def := RaceDefScript.create_downtown_circuit()
	var db := WorldMapDatabaseScript.new(def)
	var cp1_wp: int = db.get_gate_wp_index(0) # WP[01]
	var cp2_wp: int = db.get_gate_wp_index(1) # WP[07]
	var finish_wp: int = db.get_gate_wp_index(def.checkpoints.size()) # WP[00]

	# 1. Normal approach to CP1
	var p_app := db.sample_track_projection(Vector3(-4.5, 0.0, 44.0), 0)
	var poly_app := db.get_sector_polyline_points(int(p_app["seg_idx"]), cp1_wp, p_app["point"] as Vector2)
	var len_app := WorldMapDatabaseScript._polyline_length(poly_app)
	_check(poly_app.size() == 2 and is_equal_approx(len_app, 20.0), "Normal approach to CP1 should measure ~20m.")
	_check(poly_app[poly_app.size() - 1].is_equal_approx(db.race_route_points[cp1_wp]), "Approach polyline must end at CP1.")

	# 2. Projection exactly at target waypoint CP1
	var p_exact := db.sample_track_projection(Vector3(-4.5, 0.0, 64.0), 0)
	var poly_exact := db.get_sector_polyline_points(int(p_exact["seg_idx"]), cp1_wp, p_exact["point"] as Vector2)
	_check(WorldMapDatabaseScript._polyline_length(poly_exact) <= 0.2, "Exact target position must not wrap circuit.")

	# 3. Projection one segment beyond CP1 (WP[02] -> WP[03], seg_idx == 2 == cp1_wp + 1)
	var p_over := db.sample_track_projection(Vector3(-4.5, 0.0, 105.0), 0)
	_check(int(p_over["seg_idx"]) == cp1_wp + 1, "Overshooting past WP[02] within CP1 window resolves to target_wp + 1.")
	var poly_over := db.get_sector_polyline_points(int(p_over["seg_idx"]), cp1_wp, p_over["point"] as Vector2)
	var len_over := WorldMapDatabaseScript._polyline_length(poly_over)
	_check(poly_over.size() == 3, "Overshoot return polyline should trace player -> WP[02] -> WP[01].")
	_check(len_over > 39.0 and len_over < 43.0, "Overshoot return segment should be ~41m back to CP1, got %.2fm (must not wrap 741m)." % len_over)
	_check(poly_over[poly_over.size() - 1].is_equal_approx(db.race_route_points[cp1_wp]), "Overshoot polyline must end at missed CP1.")

	# 4. Overshoot near route closure WP[37] -> WP[00] (heading to Finish WP[00], overshot onto seg 1)
	var p_fin_app := db.sample_track_projection(Vector3(-4.5, 0.0, 0.0), def.checkpoints.size())
	var poly_fin_app := db.get_sector_polyline_points(int(p_fin_app["seg_idx"]), finish_wp, p_fin_app["point"] as Vector2)
	_check(is_equal_approx(WorldMapDatabaseScript._polyline_length(poly_fin_app), 24.0), "Normal approach to Finish across WP[37]->WP[00] should be ~24m.")

	var p_fin_over := db.sample_track_projection(Vector3(-4.5, 0.0, 70.0), def.checkpoints.size())
	_check(int(p_fin_over["seg_idx"]) == 1, "Overshooting Finish past CP1 resolves to seg 1.")
	var poly_fin_over := db.get_sector_polyline_points(int(p_fin_over["seg_idx"]), finish_wp, p_fin_over["point"] as Vector2)
	var len_fin_over := WorldMapDatabaseScript._polyline_length(poly_fin_over)
	_check(len_fin_over > 44.0 and len_fin_over < 48.0, "Finish overshoot return should be ~46m back through CP1 to Finish, got %.2fm." % len_fin_over)

	# Closure seam backward overshoot check: target = WP[37], player projected onto seg 0 (WP[00] -> WP[01])
	var poly_seam := db.get_sector_polyline_points(0, 37, Vector2(-4.5, 30.0))
	var len_seam := WorldMapDatabaseScript._polyline_length(poly_seam)
	_check(len_seam > 28.0 and len_seam < 32.0, "Closure seam overshoot (seg 0 -> WP[37]) must measure ~30m, got %.2fm." % len_seam)

	# 5. Normal forward sector rendering resumes once next checkpoint (CP2) is active
	var p_next := db.sample_track_projection(Vector3(-4.5, 0.0, 105.0), 1)
	var poly_next := db.get_sector_polyline_points(int(p_next["seg_idx"]), cp2_wp, p_next["point"] as Vector2)
	var len_next := WorldMapDatabaseScript._polyline_length(poly_next)
	_check(len_next > 45.0 and len_next < 65.0, "After CP1 passes, active sector from z=105 to CP2 should trace forward ~53m, got %.2fm." % len_next)
	_check(poly_next[poly_next.size() - 1].is_equal_approx(db.race_route_points[cp2_wp]), "Next sector polyline must end at CP2.")


func _test_map_projection_caching_m2(root: Node) -> void:
	var def := RaceDefScript.create_downtown_circuit()
	var spy_db := SpyMapDB.new(def)
	var minimap: MinimapHUD = MINIMAP_HUD_SCENE.instantiate() as MinimapHUD
	var wmap: WorldMapOverlay = WORLD_MAP_SCENE.instantiate() as WorldMapOverlay
	root.add_child(minimap)
	root.add_child(wmap)
	await root.get_tree().process_frame

	minimap.set_map_database(spy_db)
	wmap.set_map_database(spy_db)
	await root.get_tree().process_frame

	# 1. Closed WorldMapOverlay performs zero projections across 20 active-race frames
	spy_db.projection_calls = 0
	for i in range(20):
		wmap.update_actors(Vector3(-4.5, 0.0, 44.0 + float(i)), PI, false, Vector3.ZERO, 0.0, true, 0, false)
	_check(spy_db.projection_calls == 0, "Closed WorldMapOverlay must perform 0 track projections (got %d)." % spy_db.projection_calls)
	_check(int(wmap.get("_race_proj_wp_seg")) == -1 and not (wmap.get("_race_proj_point") as Vector2).is_finite(), "Closed WorldMapOverlay should keep cached projection cleared.")

	# 2. Opening WorldMapOverlay refreshes once; redraw reuses cache without projecting again
	wmap.open_map()
	await root.get_tree().process_frame
	_check(spy_db.projection_calls == 1, "Opening WorldMapOverlay must compute 1 projection (got %d)." % spy_db.projection_calls)
	_check(int(wmap.get("_race_proj_wp_seg")) == 0, "Open WorldMapOverlay should cache current segment.")
	wmap.map_canvas.queue_redraw()
	await root.get_tree().process_frame
	_check(spy_db.projection_calls == 1, "WorldMapOverlay redraw must reuse cached projection without extra queries (got %d)." % spy_db.projection_calls)

	# Updates while open project once per update
	wmap.update_actors(Vector3(-4.5, 0.0, 105.0), PI, false, Vector3.ZERO, 0.0, true, 0, false)
	await root.get_tree().process_frame
	_check(spy_db.projection_calls == 2, "Open WorldMapOverlay update + redraw should execute 1 projection (got %d)." % spy_db.projection_calls)
	_check(int(wmap.get("_race_proj_wp_seg")) == 2, "Open WorldMapOverlay should reflect overshoot segment.")

	wmap.close_map()
	_check(int(wmap.get("_race_proj_wp_seg")) == -1 and not (wmap.get("_race_proj_point") as Vector2).is_finite(), "Closing WorldMapOverlay must clear cached projection.")
	wmap.update_actors(Vector3(-4.5, 0.0, 44.0), PI, false, Vector3.ZERO, 0.0, false, -1, false)
	_check(spy_db.projection_calls == 2, "Closed WorldMapOverlay must stay at 0 extra calls in free roam.")

	# 3. MinimapHUD projects once per active-race update_state and reuses cache inside _on_canvas_draw
	spy_db.projection_calls = 0
	minimap.update_state(Vector3(-4.5, 0.0, 44.0), PI, false, Vector3.ZERO, 0.0, true, 0, false)
	await root.get_tree().process_frame
	_check(spy_db.projection_calls == 1, "MinimapHUD update_state + draw must execute strictly 1 projection (got %d)." % spy_db.projection_calls)
	_check((minimap.get("_race_proj_point") as Vector2).is_equal_approx(Vector2(-4.5, 44.0)), "MinimapHUD must cache projected point in update_state.")
	minimap.map_canvas.queue_redraw()
	await root.get_tree().process_frame
	_check(spy_db.projection_calls == 1, "MinimapHUD extra redraw must reuse cached projection (got %d)." % spy_db.projection_calls)

	# Switch back to free roam -> clears cached state cleanly with 0 projections
	minimap.update_state(Vector3(-4.5, 0.0, 44.0), PI, false, Vector3.ZERO, 0.0, false, -1, false)
	await root.get_tree().process_frame
	_check(spy_db.projection_calls == 1, "Free roam MinimapHUD must perform 0 race track projections.")
	_check(int(minimap.get("_race_proj_wp_seg")) == -1 and not (minimap.get("_race_proj_point") as Vector2).is_finite(), "Free roam MinimapHUD must clear stale cached projection.")

	minimap.free()
	wmap.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame


func _test_fallback_route_for_custom_definition() -> void:
	var custom := RaceDefScript.new()
	custom.race_id = "custom_fallback"
	custom.start_gate_pos = Vector3(0.0, 0.0, 0.0)
	custom.checkpoints = [
		{"pos": Vector3(0.0, 0.0, 50.0), "yaw": 0.0, "size": Vector3(8, 4, 4), "label": "A"},
		{"pos": Vector3(50.0, 0.0, 50.0), "yaw": PI * 0.5, "size": Vector3(8, 4, 4), "label": "B"},
		{"pos": Vector3(50.0, 0.0, 0.0), "yaw": PI, "size": Vector3(8, 4, 4), "label": "C"},
	]
	custom.ai_waypoints = []

	var db := WorldMapDatabaseScript.new(custom)
	_check(db.race_route_points.size() == 4, "Empty ai_waypoints fallback should build loop from start + checkpoints.")
	_check(is_equal_approx(db.race_total_length, 200.0), "Fallback square loop should measure 200m.")
	_check(db.race_corners.size() == 4, "Fallback 90-deg square should extract 4 corners.")


func _test_turn_guidance_and_clustering() -> void:
	var def := RaceDefScript.create_downtown_circuit()
	var db := WorldMapDatabaseScript.new(def)

	_check(db.race_corners.size() == 6, "Expected 6 clustered corners on Downtown circuit, got %d." % db.race_corners.size())
	if db.race_corners.size() == 6:
		for i in range(5):
			_check(String(db.race_corners[i]["dir"]) == "RIGHT", "Turn %d should be RIGHT." % (i + 1))
			_check(float(db.race_corners[i]["angle_deg"]) >= 70.0, "Turn %d cumulative angle should exceed 70 deg." % (i + 1))
		_check(String(db.race_corners[5]["dir"]) == "LEFT", "Turn 6 (chicane) should be LEFT.")
		_check(float(db.race_corners[5]["angle_deg"]) >= 75.0, "Turn 6 cumulative angle should exceed 75 deg.")

	# Approaching Turn 1 on Vikas South
	var g_far := db.get_upcoming_turn_guidance(Vector3(-4.5, 0.0, 44.0), 1)
	_check(String(g_far["direction"]) == "RIGHT" and not bool(g_far["braking"]), "At 79.5m before Turn 1, braking flag should be false.")
	_check(float(g_far["distance_m"]) > 75.0 and float(g_far["distance_m"]) < 85.0, "Turn 1 approach distance should be ~79.5m.")

	# Inside braking zone for Turn 1
	var g_brake := db.get_upcoming_turn_guidance(Vector3(-4.5, 0.0, 100.0), 1)
	_check(String(g_brake["direction"]) == "RIGHT" and bool(g_brake["braking"]), "Within 35m of sharp Turn 1, braking emphasis must activate.")

	# No direction flicker across clustered bevel vertices WP[04] -> WP[05]
	var g_v4 := db.get_upcoming_turn_guidance(Vector3(-5.0, 0.0, 123.5), 1)
	var g_mid := db.get_upcoming_turn_guidance(Vector3(-7.8, 0.0, 125.5), 1)
	var g_v5 := db.get_upcoming_turn_guidance(Vector3(-10.5, 0.0, 127.5), 1)
	_check(String(g_v4["direction"]) == "RIGHT" and bool(g_v4["in_turn"]), "WP[04] must stay inside clustered Turn 1.")
	_check(String(g_mid["direction"]) == "RIGHT" and bool(g_mid["in_turn"]), "Mid-apex between WP[04] and WP[05] must stay RIGHT without flicker.")
	_check(String(g_v5["direction"]) == "RIGHT" and bool(g_v5["in_turn"]), "WP[05] must finish Turn 1 cleanly without double-turn flicker.")

	# Long straight (> 135m) reports STRAIGHT
	var g_straight := db.get_upcoming_turn_guidance(Vector3(-65.0, 0.0, 64.0), 3)
	_check(String(g_straight["direction"]) == "STRAIGHT", "Long West Ave straight (>135m to Turn 3) should show STRAIGHT.")
	_check(String(g_straight["next_turn_dir"]) == "RIGHT", "Long straight still knows next corner direction is RIGHT.")

	# Closely spaced subsequent turn preview: Turn 5 approach (East Ave) -> THEN LEFT (Turn 6 chicane)
	var g_chicane_preview := db.get_upcoming_turn_guidance(Vector3(64.5, 0.0, -90.0), 6)
	_check(String(g_chicane_preview["direction"]) == "RIGHT" and String(g_chicane_preview["then_dir"]) == "LEFT", "Turn 5 approach must preview THEN LEFT for North Cross chicane.")


func _test_wrong_way_and_secondary_gates(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var mgr: RaceManager = world.get("race_manager") as RaceManager
	var veh: StreetVehicle = world.get("vehicle") as StreetVehicle
	var player: CharacterBody3D = world.get("player") as CharacterBody3D

	veh.enter_vehicle(player)
	var wrong_signals: Array[bool] = []
	mgr.wrong_way_changed.connect(func(flag: bool): wrong_signals.append(flag))

	_check(mgr.start_race(), "Race should start from grid.")
	# Secondary gate visibility in countdown
	_check(mgr._checkpoints[0].get_visual_state() == RaceCheckpointScript.VisualState.NEXT_TARGET, "CP1 active during countdown.")
	_check(mgr._checkpoints[1].get_visual_state() == RaceCheckpointScript.VisualState.UPCOMING_SECONDARY, "CP2 previewed during countdown.")

	# Wrong-way suppressed during COUNTDOWN even if oriented backwards
	veh.global_position = Vector3(-4.5, 0.05, 44.0)
	veh.rotation.y = 0.0 # facing North (-Z) against South (+Z) track
	veh._forward_speed = 12.0
	veh.velocity = Vector3(0.0, 0.0, -12.0)
	mgr._update_off_route_check(1.5)
	_check(not mgr.is_wrong_way, "Wrong-way must remain suppressed during COUNTDOWN.")

	mgr._begin_racing()
	_check(mgr.state == RaceManagerScript.RaceState.RACING, "Should transition to RACING.")

	# Clear grace period safely before wrong-way checks
	mgr._wrong_way_grace_timer = 0.0

	# Correct direction (+Z, yaw=PI)
	veh.global_position = Vector3(-4.5, 0.05, 44.0)
	veh.rotation.y = PI
	veh._forward_speed = 16.0
	veh.velocity = Vector3(0.0, 0.0, 16.0)
	mgr._update_off_route_check(1.0)
	_check(not mgr.is_wrong_way and not mgr.is_off_route, "Correct forward driving must clear wrong-way and off-route.")

	# Stationary vehicle facing backwards -> never triggers wrong-way
	veh.rotation.y = 0.0
	veh._forward_speed = 0.0
	veh.velocity = Vector3.ZERO
	mgr._update_off_route_check(2.0)
	_check(not mgr.is_wrong_way, "Stationary backward-facing vehicle must not trigger wrong-way.")

	# Intentional reverse recovery while facing forward (yaw=PI, velocity=-6, _forward_speed=-6) -> never triggers
	veh.rotation.y = PI
	veh._forward_speed = -6.0
	veh.velocity = Vector3(0.0, 0.0, -6.0)
	mgr._update_off_route_check(2.0)
	_check(not mgr.is_wrong_way, "Intentional reverse gear while facing forward must not trigger wrong-way.")

	# Short spinout (< 0.8s) facing backwards -> suppressed by debounce
	veh.rotation.y = 0.0
	veh._forward_speed = 10.0
	veh.velocity = Vector3(0.0, 0.0, -10.0)
	mgr._update_off_route_check(0.4)
	_check(not mgr.is_wrong_way, "Short backward excursion < 0.8s must not trigger wrong-way.")

	# Sustained wrong-way (>= 0.8s total) -> triggers wrong_way_changed(true)
	mgr._update_off_route_check(0.6)
	_check(mgr.is_wrong_way and wrong_signals.has(true), "Sustained backward driving must trigger wrong-way.")

	# Turning back around -> recovers immediately
	veh.rotation.y = PI
	veh._forward_speed = 8.0
	veh.velocity = Vector3(0.0, 0.0, 8.0)
	mgr._update_off_route_check(0.1)
	_check(not mgr.is_wrong_way and wrong_signals.has(false), "Correcting heading must clear wrong-way promptly.")

	# Unoccupied vehicle -> clears and suppresses wrong-way
	veh.rotation.y = 0.0
	veh._forward_speed = 12.0
	veh.velocity = Vector3(0.0, 0.0, -12.0)
	mgr._update_off_route_check(1.0)
	_check(mgr.is_wrong_way, "Wrong-way active before exiting vehicle.")
	veh.is_occupied = false
	mgr._update_off_route_check(0.2)
	_check(not mgr.is_wrong_way, "Unoccupied vehicle must clear and suppress wrong-way.")
	veh.is_occupied = true

	# Pause & completion suppress wrong-way
	veh.rotation.y = 0.0
	veh._forward_speed = 12.0
	veh.velocity = Vector3(0.0, 0.0, -12.0)
	mgr._update_off_route_check(1.0)
	_check(mgr.is_wrong_way, "Confirm active wrong-way before pause test.")
	mgr.notify_pause_changed(true)
	_check(not mgr.is_wrong_way, "Pause must clear/suppress wrong-way.")
	mgr.notify_pause_changed(false)

	# Off-route polyline vs old chord test: Turn 1 apex (-10.5, 127.5) during CP1->CP2 must NOT be off-route
	mgr.next_checkpoint_idx = 1
	veh.global_position = Vector3(-10.5, 0.05, 127.5)
	veh.rotation.y = PI * 0.5
	veh._forward_speed = 14.0
	veh.velocity = Vector3(-14.0, 0.0, 0.0)
	mgr._update_off_route_check(0.2)
	_check(not mgr.is_off_route, "Driving Turn 1 apex on road must never be flagged off-route.")

	# Gate visual state at CP8 -> Start/Finish and finish leg
	mgr.next_checkpoint_idx = 7
	mgr._refresh_gate_visuals()
	_check(mgr._checkpoints[7].get_visual_state() == RaceCheckpointScript.VisualState.NEXT_TARGET, "CP8 active when index=7.")
	_check(mgr._start_gate.get_visual_state() == RaceCheckpointScript.VisualState.UPCOMING_SECONDARY, "Start/Finish gate previewed when heading to CP8.")

	mgr.next_checkpoint_idx = 8
	mgr._refresh_gate_visuals()
	_check(mgr._start_gate.get_visual_state() == RaceCheckpointScript.VisualState.FINISH_READY, "Finish gate becomes primary FINISH_READY after CP8.")
	_check(mgr._checkpoints[0].get_visual_state() == RaceCheckpointScript.VisualState.UPCOMING_SECONDARY, "Next lap CP1 previewed before final lap finish.")

	mgr._complete_race()
	_check(not mgr.is_wrong_way, "Race completion must clear wrong-way.")
	await root.get_tree().process_frame

	await _unmount_city(root, world)


func _test_world_hud_maps_and_lifecycle(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var mgr: RaceManager = world.get("race_manager") as RaceManager
	var veh: StreetVehicle = world.get("vehicle") as StreetVehicle
	var player: CharacterBody3D = world.get("player") as CharacterBody3D
	var minimap: MinimapHUD = world.get("minimap_hud") as MinimapHUD
	var wmap: WorldMapOverlay = world.get("world_map") as WorldMapOverlay
	var rhud: RaceHUD = world.get("race_hud") as RaceHUD
	var vis: Node = world.get("_route_guidance_visuals") as Node

	_check(vis != null and is_instance_valid(vis), "RaceRouteGuidanceVisuals must exist on StreetCityWorld.")
	_check(not bool(vis.get("visible")), "World-space guidance markers must stay hidden in free roam.")
	_check(int(vis.call("get_corner_board_count")) == 14, "Expected 14 batched corner boards across Turns 1-5.")
	_check(int(vis.call("get_road_arrow_count")) == 16, "Expected 16 batched road approach arrows.")
	var corner_mm := vis.get_node_or_null("CornerChevronsMM") as MultiMeshInstance3D
	var arrow_mm := vis.get_node_or_null("RoadArrowsMM") as MultiMeshInstance3D
	_check(corner_mm != null and corner_mm.multimesh != null and corner_mm.multimesh.mesh != null and corner_mm.multimesh.mesh.get_surface_count() == 1, "CornerChevronsMM mesh must have 1 valid surface.")
	_check(arrow_mm != null and arrow_mm.multimesh != null and arrow_mm.multimesh.mesh != null and arrow_mm.multimesh.mesh.get_surface_count() == 1, "RoadArrowsMM mesh must have 1 valid surface.")
	var has_col := false
	var has_light := false
	for c in vis.get_children():
		if c is CollisionObject3D or c is CollisionShape3D:
			has_col = true
		if c is Light3D:
			has_light = true
	_check(not has_col and not has_light, "World-space race guidance markers must use zero colliders and zero lights.")

	# Free-roam GPS coexistence
	_check(bool(world.call("set_waypoint", "Surya Motors Showroom", WorldMapDatabaseScript.SURYA_MOTORS_WORLD_POS)), "GPS waypoint route should activate in free roam.")
	_check(rhud.turn_guide_card != null and not rhud.turn_guide_card.visible, "TurnGuideCard hidden in free roam.")
	_check(rhud.wrong_way_banner != null and not rhud.wrong_way_banner.visible, "WrongWayBanner hidden in free roam.")

	# Enter vehicle & start race -> world visuals + TurnGuideCard visible, GPS remains tracked separately
	veh.enter_vehicle(player)
	mgr.start_race()
	mgr._begin_racing()
	await root.get_tree().process_frame
	await root.get_tree().process_frame

	_check(bool(vis.get("visible")), "World-space guidance markers must be visible during active race.")
	_check(rhud.turn_guide_card.visible, "TurnGuideCard must be visible during active race.")

	# CP8 -> Finish transition propagates to MinimapHUD & WorldMapOverlay
	mgr.next_checkpoint_idx = 8
	await root.get_tree().process_frame
	_check(bool(minimap.get("_race_finish_leg")), "MinimapHUD must highlight Start/Finish after CP8.")
	_check(bool(wmap.get("_race_finish_leg")), "WorldMapOverlay must highlight Start/Finish after CP8.")

	# Wrong-way banner propagates cleanly to RaceHUD
	veh.global_position = Vector3(-4.5, 0.05, 44.0)
	veh.rotation.y = 0.0
	veh._forward_speed = 12.0
	veh.velocity = Vector3(0.0, 0.0, -12.0)
	mgr._wrong_way_grace_timer = 0.0
	mgr._update_off_route_check(1.0)
	await root.get_tree().process_frame
	_check(rhud.wrong_way_banner.visible, "WrongWayBanner must be visible in RaceHUD when wrong-way is active.")

	# World map toggle during race works cleanly and resumes without breaking navigation
	wmap.open_map()
	await root.get_tree().process_frame
	_check(wmap.is_open and mgr.state == RaceManagerScript.RaceState.PAUSED, "WorldMapOverlay must pause active race cleanly.")
	wmap.close_map()
	await root.get_tree().process_frame
	_check(not wmap.is_open and mgr.state == RaceManagerScript.RaceState.RACING, "Closing WorldMap must resume active race.")

	# Abort to free roam clears every race guidance UI/marker and preserves GPS
	mgr.abort_to_free_roam()
	await root.get_tree().process_frame
	_check(not bool(vis.get("visible")), "Aborting race must hide world-space markers.")
	_check(not rhud.turn_guide_card.visible and not rhud.wrong_way_banner.visible, "Aborting race must hide TurnGuideCard & WrongWayBanner.")
	_check(not bool(minimap.get("_race_active")) and not bool(wmap.get("_race_active")), "Map overlays must clear active race flags on abort.")
	_check(bool(minimap.get("_waypoint_active")), "Free-roam GPS waypoint should survive race abort cleanly.")

	# Showroom Garage overlay compatibility after race completion
	world.call("clear_waypoint", false)
	veh._forward_speed = 0.0
	veh.velocity = Vector3.ZERO
	veh._exit_vehicle_at(veh.global_transform)
	await root.get_tree().process_frame
	player.global_position = Vector3(12.5, 1.0, -85.0)
	_check(bool(world.call("open_showroom_garage")), "Showroom Garage overlay must still open cleanly.")
	await root.get_tree().process_frame
	_check(bool(world.call("is_garage_open")), "Garage overlay should report open.")
	world.call("close_showroom_garage")
	await root.get_tree().process_frame
	_check(not bool(world.call("is_garage_open")), "Garage overlay should close cleanly.")

	await _unmount_city(root, world)
