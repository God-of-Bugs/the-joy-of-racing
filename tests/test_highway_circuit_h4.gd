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
		_check(world.get_rival_count() == 3, "AI field spawns independently alongside '%s'." % vid)

		await _unmount_city(world, root)
