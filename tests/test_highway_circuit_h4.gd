## Automated H4.3 & H4.4 test suite:
## Connected South Gateway highway, reciprocal portals, overpass elevation <= 6%,
## open South Gateway mesh/collider, Nayagarh International GP Circuit geometry,
## pit lane metadata, cross-region GPS routing, vehicle compatibility, and speed lookahead.
extends RefCounted

const StreetCityWorldScene := preload("res://game/world/street_city.tscn")
const WorldRegionRegistry := preload("res://game/world/regions/world_region_registry.gd")
const HighwayCatalogScript := preload("res://game/world/highway/highway_catalog.gd")
const CircuitCatalogScript := preload("res://game/world/circuit/circuit_catalog.gd")
const WorldMapDatabaseScript := preload("res://game/world/map/world_map_database.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const StreetInputScript := preload("res://game/core/street_input.gd")

const TEST_PROFILE_PATH := "user://test_h4_hw_circuit_profile.cfg"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_cleanup_temp_profile()
	PlayerProfileScript.reset_to_defaults()
	VehicleCatalogScript.reset_to_default_catalog()
	StreetInputScript.clear_all_virtual_sources()

	_test_regions_portals_and_cross_region_gps()
	_test_highway_elevation_and_grade()
	_test_gp_circuit_geometry_pit_lane_and_grid()
	await _test_open_south_gateway_and_high_speed_lookahead(root)
	await _test_all_three_vehicles_on_gp_circuit(root)
	await _test_h41_end_to_end_connectivity_and_event_access(root)

	StreetInputScript.clear_all_virtual_sources()
	_cleanup_temp_profile()
	PlayerProfileScript.reset_to_defaults()
	VehicleCatalogScript.reset_to_default_catalog()

	return {
		"suite": "HighwayCircuitH4",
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


func _test_regions_portals_and_cross_region_gps() -> void:
	var reg: WorldRegionRegistry = WorldRegionRegistry.create_default_registry()
	_check(reg.get_region_count() == 3, "Production registry has downtown, highway_south, circuit_nayagarh.")
	_check(reg.get_region("downtown") != null, "Downtown region registered.")
	_check(reg.get_region("highway_south") != null, "South Expressway region registered.")
	_check(reg.get_region("circuit_nayagarh") != null, "Nayagarh GP Circuit region registered.")

	var portal_errs := reg.validate_all_portals()
	_check(portal_errs.is_empty(), "All production portals reciprocal & aligned (errs=%s)." % str(portal_errs))

	# Cross-region GPS routing from Downtown origin -> GP Circuit Paddock!
	var db := WorldMapDatabaseScript.new()
	db.build_from_registry(reg)
	_check(db.portal_validation_errors.is_empty(), "WorldMapDatabase validates production portals with zero errors.")
	var route := db.compute_route(Vector3(0.0, 0.0, 0.0), Vector3(132.0, 0.0, 384.0))
	_check(bool(route.get("reachable", false)), "GPS route reachable from Downtown to GP Circuit Paddock.")
	_check(float(route.get("distance", 0.0)) > 400.0, "Downtown->GP GPS distance sensible (%.1fm)." % float(route.get("distance", 0.0)))

	# Ensure circuit_nayagarh track ribbon preview added to map road_segments
	var has_circuit_seg := false
	for s: Dictionary in db.road_segments:
		if String(s.get("tier", "")) == "circuit":
			has_circuit_seg = true
			break
	_check(has_circuit_seg, "Full map includes GP Circuit track ribbon preview.")


func _test_highway_elevation_and_grade() -> void:
	_check(is_equal_approx(HighwayCatalogScript.get_highway_elevation(160.0), 0.0), "Portal seam at Z=160 is flush Y=0.0.")
	_check(is_equal_approx(HighwayCatalogScript.get_highway_elevation(224.0), 0.0), "Overpass start at Z=224 is flush Y=0.0.")
	_check(is_equal_approx(HighwayCatalogScript.get_highway_elevation(288.0), 1.8), "Overpass crest at Z=288 reaches Y=1.8m.")
	_check(is_equal_approx(HighwayCatalogScript.get_highway_elevation(352.0), 0.0), "Overpass end at Z=352 returns flush Y=0.0.")
	_check(is_equal_approx(HighwayCatalogScript.get_highway_elevation(384.0), 0.0), "Grand Interchange at Z=384 is flush Y=0.0.")

	var max_grade := 0.0
	for z in range(160, 384):
		var dy := absf(HighwayCatalogScript.get_highway_elevation(float(z + 1)) - HighwayCatalogScript.get_highway_elevation(float(z)))
		max_grade = maxf(max_grade, dy)
	_check(max_grade <= 0.06, "Highway maximum grade stays <= 6.0%% (measured %.2f%%)." % (max_grade * 100.0))


func _test_gp_circuit_geometry_pit_lane_and_grid() -> void:
	var samples := CircuitCatalogScript.get_track_samples()
	var lap_len := CircuitCatalogScript.get_total_lap_length()
	_check(samples.size() >= 100, "GP Circuit spline has dense smooth sampling (%d)." % samples.size())
	_check(lap_len >= 1800.0 and lap_len <= 2200.0, "GP Circuit lap length fits approved 1800-2200m band (measured %.1fm)." % lap_len)

	# Verify full track + 14.8m runoff stays strictly inside circuit_nayagarh bounds [96..800] x [160..608]
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	var max_turn_deg := 0.0
	for s: Dictionary in samples:
		var p: Vector2 = s["pos"]
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.y)
		max_z = maxf(max_z, p.y)
		max_turn_deg = maxf(max_turn_deg, rad_to_deg(absf(float(s["curv"]))))
	_check(min_x - CircuitCatalogScript.RUNOFF_HALF_WIDTH >= 96.0, "GP Circuit west runoff inside region bound (%.1fm >= 96m)." % (min_x - CircuitCatalogScript.RUNOFF_HALF_WIDTH))
	_check(max_x + CircuitCatalogScript.RUNOFF_HALF_WIDTH <= 800.0, "GP Circuit east runoff inside region bound (%.1fm <= 800m)." % (max_x + CircuitCatalogScript.RUNOFF_HALF_WIDTH))
	_check(min_z - CircuitCatalogScript.RUNOFF_HALF_WIDTH >= 160.0, "GP Circuit north runoff inside region bound (%.1fm >= 160m)." % (min_z - CircuitCatalogScript.RUNOFF_HALF_WIDTH))
	_check(max_z + CircuitCatalogScript.RUNOFF_HALF_WIDTH <= 608.0, "GP Circuit south runoff inside region bound (%.1fm <= 608m)." % (max_z + CircuitCatalogScript.RUNOFF_HALF_WIDTH))
	_check(max_turn_deg <= 40.0, "GP Circuit corners remain smooth (max segment turn %.1f deg <= 40 deg)." % max_turn_deg)

	# Verify non-adjacent track separation (no self-overlap or pinched hairpin)
	var min_nonadj := INF
	var sn := samples.size()
	for i in range(sn):
		var pa: Vector2 = samples[i]["pos"]
		for j in range(i + 6, sn - 6):
			var pb: Vector2 = samples[j]["pos"]
			min_nonadj = minf(min_nonadj, pa.distance_to(pb))
	_check(min_nonadj >= 30.0, "GP Circuit non-adjacent track clearance >= 30m (measured %.1fm)." % min_nonadj)

	# Verify key grandstands/marshal posts stay clear of racing surface & runoff
	for prop_pt in [Vector2(435.0, 208.0), Vector2(490.0, 550.0), Vector2(786.0, 300.0), Vector2(642.0, 438.0), Vector2(178.0, 515.0), Vector2(170.0, 326.0)]:
		var d_min := INF
		for s: Dictionary in samples:
			d_min = minf(d_min, prop_pt.distance_to(s["pos"] as Vector2))
		_check(d_min >= CircuitCatalogScript.RUNOFF_HALF_WIDTH, "Venue prop %s clears track runoff (%.1fm >= %.1fm)." % [str(prop_pt), d_min, CircuitCatalogScript.RUNOFF_HALF_WIDTH])

	# Verify clockwise orientation via shoelace signed area (+X East, +Z South -> positive area = clockwise from above)
	var area2 := 0.0
	var n := samples.size()
	for i in range(n):
		var p0: Vector2 = samples[i]["pos"]
		var p1: Vector2 = samples[(i + 1) % n]["pos"]
		area2 += (p0.x * p1.y - p1.x * p0.y)
	_check(area2 > 0.0, "GP Circuit runs clockwise (signed area2=%.0f)." % area2)

	var gp_def := CircuitCatalogScript.create_gp_race_definition()
	_check(gp_def.grid_slots.size() == 8, "GP Circuit defines full 8-car 2x4 grid.")
	_check(gp_def.checkpoints.size() == 10, "GP Circuit defines 10 ordered checkpoints.")
	_check(gp_def.pit_enabled and is_equal_approx(gp_def.pit_speed_limit_mps, 16.7), "GP Circuit enables pit lane foundation with 16.7 m/s speed limit.")
	_check(gp_def.pit_box_positions.size() == 8, "GP Circuit includes 8 pit box positions.")
	_check(gp_def.track_half_width == 7.5, "GP Circuit track width is 15.0m (half_width=7.5m).")
	_check(is_equal_approx(gp_def.dnf_timeout_sec, 25.0), "GP Circuit enables 25s auto-DNF timeout.")
	_check(is_equal_approx(gp_def.post_player_finish_grace_sec, 18.0), "GP Circuit enables 18s post-player finish grace.")

	# Verify all 8 grid slots stay strictly inside circuit_nayagarh bounds and don't overlap
	for i in range(gp_def.grid_slots.size()):
		for j in range(i + 1, gp_def.grid_slots.size()):
			var d := gp_def.grid_slots[i].origin.distance_to(gp_def.grid_slots[j].origin)
			_check(d >= 4.4, "Grid slot %d vs %d separation >= 4.4m (%.2fm)." % [i, j, d])


func _test_open_south_gateway_and_high_speed_lookahead(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer

	# South Gateway chunk (0, 2) must use open expressway chute when highway_south is registered!
	streamer.force_update_streaming(Vector3(0.0, 0.0, 140.0))
	var gw_chunk: Node3D = streamer._loaded_chunks.get(Vector2i(0, 2))
	_check(gw_chunk != null and gw_chunk.get_node_or_null("OpenGatewayRoad") != null, "Downtown (0,2) opens to South Expressway when highway_south registered.")
	_check(streamer._loaded_chunks.has(Vector2i(0, 3)), "Connected Highway chunk (0,3) loaded seamlessly across portal.")

	# Highway speed lookahead (>35 m/s) extends further than city speed
	var city_look: Vector2i = streamer._compute_lookahead_chunk(Vector3(0.0, 0.0, 192.0), Vector2(0.0, 25.0))
	var hw_look: Vector2i = streamer._compute_lookahead_chunk(Vector3(0.0, 0.0, 192.0), Vector2(0.0, 75.0))
	_check(hw_look.y > city_look.y, "High-speed highway velocity lookahead reaches farther ahead (hw=%s vs city=%s)." % [str(hw_look), str(city_look)])

	await _unmount_city(world, root)


func _test_all_three_vehicles_on_gp_circuit(root: Node) -> void:
	for vid in ["vikas_street_sedan", "nayagarh_gt_coupe", "agni_track_rs"]:
		PlayerProfileScript.reset_to_defaults()
		PlayerProfileScript.select_vehicle(vid)
		PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true)
		PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true)
		var world := StreetCityWorldScene.instantiate()
		world.set_initial_district("downtown")
		root.add_child(world)
		await root.get_tree().process_frame
		await root.get_tree().physics_frame

		_check(world.select_race_event("gp_international", 3, 1, 1, true), "Vehicle '%s' enters GP circuit event cleanly." % vid)
		_check(world.vehicle.vehicle_definition.vehicle_id == vid, "Player retains selected '%s' on GP circuit." % vid)
		_check(world.get_rival_count() == 0, "Event selection leaves 0 AI rivals before START (H8-D).")
		_check(world.spawn_active_event_ai_field() == 3, "AI field spawns independently alongside '%s' on launch." % vid)

		await _unmount_city(world, root)


func _test_h41_end_to_end_connectivity_and_event_access(root: Node) -> void:
	# 1. Graph connectivity: Downtown -> South Gateway (both West & East) -> NH-48 -> Paddock -> Circuit -> Grid + Unreachable check
	var reg: WorldRegionRegistry = WorldRegionRegistry.create_default_registry()
	var db := WorldMapDatabaseScript.new()
	db.build_from_registry(reg)
	var gp_def := CircuitCatalogScript.create_gp_race_definition()

	var route_grid := db.compute_route(Vector3(0.0, 0.0, 0.0), gp_def.get_grid_slot(0).origin)
	var grid_pts: PackedVector2Array = route_grid.get("points", PackedVector2Array())
	var grid_end := grid_pts[grid_pts.size() - 1] if not grid_pts.is_empty() else Vector2(-999, -999)
	var grid_gap := grid_end.distance_to(Vector2(gp_def.get_grid_slot(0).origin.x, gp_def.get_grid_slot(0).origin.z))
	_check(bool(route_grid.get("reachable", false)), "H4.1: GPS route reachable from Downtown to GP Start Grid.")
	_check(float(route_grid.get("distance", 0.0)) > 800.0, "H4.1: Downtown->GP Grid route follows full drivable road+track (%.1fm)." % float(route_grid.get("distance", 0.0)))
	_check(grid_gap <= 15.0, "H4.1: Downtown->GP Grid route ends at actual grid (gap=%.1fm)." % grid_gap)

	# East carriageway (4.5, 128) has real edge to South Gateway portal
	var route_east := db.compute_route(Vector3(4.5, 0.0, 120.0), Vector3(0.0, 0.0, 200.0))
	_check(bool(route_east.get("reachable", false)) and float(route_east.get("distance", 0.0)) < 120.0, "H4.1: Downtown East carriageway connects directly to South Gateway/NH-48.")

	# Unreachable off-road destinations MUST return reachable=false (never silently snap across empty space!)
	var route_infield := db.compute_route(Vector3(0.0, 0.0, 0.0), Vector3(450.0, 0.0, 420.0))
	_check(not bool(route_infield.get("reachable", false)), "H4.1: Deep off-road infield destination returns reachable=false.")
	_check((route_infield.get("points", PackedVector2Array()) as PackedVector2Array).is_empty(), "H4.1: Unreachable route returns empty polyline.")

	# GP POIs match real visible entrance (132, 384) and real grid slot
	var found_paddock_poi := false
	var found_grid_poi := false
	for poi: Dictionary in db.pois:
		if String(poi.get("id", "")) == "spawn_circuit_paddock":
			found_paddock_poi = true
			var p: Vector3 = poi["pos"]
			_check(p.distance_to(Vector3(132.0, 0.06, 384.0)) < 1.0, "H4.1: GP CIRCUIT POI aligns with visible entrance gate.")
		elif String(poi.get("id", "")) == "gp_start_grid":
			found_grid_poi = true
			var gp: Vector3 = poi["pos"]
			_check(gp.distance_to(gp_def.get_grid_slot(0).origin) < 1.0, "H4.1: GP START GRID POI matches grid slot 0.")
	_check(found_paddock_poi and found_grid_poi, "H4.1: Both GP CIRCUIT and GP START GRID POIs exposed.")

	# 2. Live world: physical raycast clearance Paddock -> GP Track + visible trigger + real driving + normal event launch
	var world: Node = await _mount_city(root, "downtown")
	var streamer = world.streamer
	streamer.force_update_streaming(Vector3(184.0, 0.0, 384.0))
	await root.get_tree().physics_frame
	await root.get_tree().physics_frame

	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var q_entry := PhysicsRayQueryParameters3D.create(Vector3(140.0, 0.75, 384.0), Vector3(204.0, 0.75, 384.0))
	q_entry.collision_mask = 1
	var hit_entry := space.intersect_ray(q_entry)
	_check(hit_entry.is_empty(), "H4.1: Paddock -> GP Circuit entrance corridor is completely clear of barriers.")

	# Visible discoverable trigger at (132, 0, 384)
	var trig: Node3D = world.get_node_or_null("CircuitPaddockTrigger")
	_check(trig != null and trig.global_position.distance_to(Vector3(132.0, 0.0, 384.0)) < 0.5, "H4.1: CircuitPaddockTrigger aligned with paddock road center.")
	_check(trig != null and trig.get_node_or_null("EventGroundPad") != null and trig.get_node_or_null("EventBannerLabel") != null, "H4.1: GP entrance has visible ground pad and banner sign.")

	# Real player-controlled vehicle drives from Paddock (140, 384) directly onto GP track surface (X >= 196)!
	var veh: StreetVehicle = world.vehicle
	veh.enter_vehicle(world.player)
	await root.get_tree().physics_frame
	veh.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(140.0, 0.08, 384.0)))
	streamer.force_update_streaming(Vector3(140.0, 0.0, 384.0))
	for _s in range(4):
		await root.get_tree().physics_frame
	Input.action_press("move_forward", 1.0)
	var min_y := 999.0
	for _i in range(240):
		await root.get_tree().physics_frame
		min_y = minf(min_y, veh.global_position.y)
		if veh.global_position.x >= 198.0:
			break
	Input.action_release("move_forward")
	_check(veh.global_position.x >= 198.0, "H4.1: Real player car drives continuously onto GP Circuit (end X=%.1f >= 198)." % veh.global_position.x)
	_check(veh.get_forward_speed() > 18.0, "H4.1: Real player car retains racing speed across entrance onto GP track (spd=%.1f m/s)." % veh.get_forward_speed())
	_check(min_y >= -0.04, "H4.1: No grass/void drop between Paddock and GP Circuit (min_y=%.3f)." % min_y)

	# High-speed pass-through safety: reject event activation when moving > 6 m/s
	veh.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(132.0, 0.08, 384.0)))
	veh._forward_speed = 18.0
	_check(not world.try_activate_paddock_event(), "H4.1: High-speed pass-through does not accidentally trigger GP event.")

	# Stopped/slow player at paddock gate configures gp_international (8 cars on START!)
	veh._forward_speed = 0.0
	_check(world.try_activate_paddock_event(), "H4.1: Stopped player at visible GP gate launches gp_international.")
	_check(world.get_active_event_id() == "gp_international" and world.get_rival_count() == 0, "H4.1/H8-D: Event configuration leaves 0 AI before race start.")
	_check(world.spawn_active_event_ai_field() == 7, "H4.1: GP event spawns 7 independent AI rivals on START (8 total cars).")
	_check(world.race_manager.start_race(), "H4.1: Player can immediately start 8-car GP race countdown.")
	world.race_manager.abort_to_free_roam()
	await root.get_tree().process_frame
	_check(world.get_rival_count() == 0, "H8-D: Aborting GP race despawns all 7 AI rivals.")

	await _unmount_city(world, root)
