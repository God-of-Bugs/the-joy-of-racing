## Automated unit & integration tests for H3 WorldRegionDefinition, WorldRegionRegistry,
## multi-region WorldMapDatabase connectivity, elevation weights, and H4-Nav compatibility.
extends RefCounted

const WorldRegionDefinition := preload("res://game/world/regions/world_region_definition.gd")
const WorldRegionRegistry := preload("res://game/world/regions/world_region_registry.gd")
const WorldRegionPortal := preload("res://game/world/regions/world_region_portal.gd")
const WorldRegionEnvironment := preload("res://game/world/regions/world_region_environment.gd")
const WorldRegionSpawn := preload("res://game/world/regions/world_region_spawn.gd")
const WorldMapDatabaseScript := preload("res://game/world/map/world_map_database.gd")
const RaceDefScript := preload("res://game/race/race_definition.gd")
const StreetLightingScript := preload("res://game/world/street_lighting_controller.gd")

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(_root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_test_downtown_tres_and_default_registry()
	_test_duplicate_invalid_and_overlapping_regions()
	_test_portal_resolution_and_alignment_validation()
	_test_manifest_path_validation()
	_test_multi_region_map_database_elevation_and_h4_nav()
	_test_region_environment_override()

	return {
		"suite": "WorldRegionRegistryH3",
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


func _make_region(rid: String, rect_c: Rect2i, bounds_xz: Rect2) -> WorldRegionDefinition:
	var d := WorldRegionDefinition.new()
	d.region_id = rid
	d.display_name = rid.capitalize()
	d.region_type = "mountain"
	d.chunk_rect = rect_c
	d.world_bounds_xz = bounds_xz
	return d


func _make_portal(pid: String, target_reg: String, target_p: String, pos: Vector3, yaw: float, width: float = 12.0) -> WorldRegionPortal:
	var p := WorldRegionPortal.new()
	p.portal_id = pid
	p.target_region_id = target_reg
	p.target_portal_id = target_p
	p.world_pos = pos
	p.yaw = yaw
	p.road_width = width
	return p


func _test_downtown_tres_and_default_registry() -> void:
	var reg: WorldRegionRegistry = WorldRegionRegistry.create_default_registry()
	_check(reg.get_region_count() == 3, "Default registry loads Downtown, South Expressway, and GP Circuit.")
	var dt: WorldRegionDefinition = reg.get_region("downtown")
	_check(dt != null and dt.is_valid(), "region_downtown.tres loads cleanly and validates.")
	if dt == null:
		return
	_check(dt.region_id == "downtown", "Downtown region_id == 'downtown'.")
	_check(dt.chunk_rect == Rect2i(-1, -2, 3, 5), "Downtown chunk_rect matches existing 3x5 grid.")
	_check(dt.spawns.size() == 5, "Downtown bridges all 5 StreetCityLayout districts as spawns.")
	_check(dt.get_spawn("hub") != null and dt.get_spawn("downtown") != null, "Hub and Downtown spawns resolve.")
	_check(dt.get_resolved_asset_manifest().size() >= 40, "Downtown resolves asset manifest dynamically from catalog.")
	_check(reg.validate_manifest_paths(dt).is_empty(), "All Downtown manifest resource paths exist.")

	# Chunk & world position lookups
	_check(reg.get_region_for_chunk(Vector2i(0, 0)) == dt, "Chunk (0,0) belongs to Downtown.")
	_check(reg.get_region_for_chunk(Vector2i(-1, -2)) == dt, "Chunk (-1,-2) belongs to Downtown.")
	_check(reg.get_region_for_chunk(Vector2i(1, 2)) == dt, "Chunk (1,2) belongs to Downtown.")
	_check(reg.get_region_for_chunk(Vector2i(15, 15)) == null, "Distant chunk (15,15) is unregistered.")
	_check(reg.get_region_for_world_pos(Vector3(0, 0, 0)) == dt, "Origin resolves to Downtown.")
	_check(reg.get_region_for_world_pos(Vector3(1500, 0, 1500)) == null, "Far position returns null region.")

	var hub_info: Dictionary = reg.get_spawn_info("hub")
	_check(hub_info.has("spawn_player") and hub_info.has("spawn_car"), "get_spawn_info preserves StreetCityLayout dict keys.")


func _test_duplicate_invalid_and_overlapping_regions() -> void:
	var reg: WorldRegionRegistry = WorldRegionRegistry.create_default_registry()

	# Null & invalid fields
	_check(not bool(reg.register_region(null)["ok"]), "Null region rejected.")
	var empty_reg := WorldRegionDefinition.new()
	_check(not bool(reg.register_region(empty_reg)["ok"]), "Empty region_id rejected.")

	var bad_elev := _make_region("bad_elev", Rect2i(10, 10, 2, 2), Rect2(600, 600, 128, 128))
	bad_elev.min_elevation_y = 50.0
	bad_elev.max_elevation_y = 10.0
	_check(not bool(reg.register_region(bad_elev, false)["ok"]), "min_elevation_y > max_elevation_y rejected.")

	# Duplicate ID
	var dup_dt := _make_region("downtown", Rect2i(10, 10, 2, 2), Rect2(600, 600, 128, 128))
	_check(not bool(reg.register_region(dup_dt, false)["ok"]), "Duplicate region_id rejected.")

	# Overlapping chunk_rect
	var overlap := _make_region("overlap_west", Rect2i(-3, -1, 3, 2), Rect2(-200, -64, 192, 128))
	_check(not bool(reg.register_region(overlap, false)["ok"]), "Overlapping chunk_rect rejected.")

	# Non-overlapping adjacent synthetic region succeeds
	var base_count := reg.get_region_count()
	var mtn := _make_region("mountain", Rect2i(-1, -6, 3, 4), Rect2(-96, -416, 192, 267.3))
	_check(bool(reg.register_region(mtn, false)["ok"]), "Valid non-overlapping region registers.")
	_check(reg.get_region_count() == base_count + 1, "Registry count incremented by 1.")
	var ids: Array[WorldRegionDefinition] = reg.get_all_regions()
	_check(ids[0].region_id == "circuit_nayagarh" and ids[1].region_id == "downtown" and ids[2].region_id == "highway_south" and ids[3].region_id == "mountain", "Registry returns deterministically sorted regions.")

	var adj: Array[WorldRegionDefinition] = reg.find_adjacent_regions("downtown", 32.0)
	var adj_ids: Array[String] = []
	for a in adj:
		adj_ids.append(a.region_id)
	_check(adj_ids.has("mountain") and adj_ids.has("highway_south"), "Adjacent lookup detects neighboring regions within buffer.")

	var gb: Rect2 = reg.get_global_world_bounds()
	_check(gb.position.y <= -415.0 and gb.end.y >= 138.0, "Global world bounds expand to cover all registered regions.")


func _test_portal_resolution_and_alignment_validation() -> void:
	var reg := WorldRegionRegistry.new()
	var reg_a := _make_region("downtown", Rect2i(-1, -2, 3, 5), Rect2(-72.4, -148.7, 144.8, 286.8))
	var reg_b := _make_region("mountain", Rect2i(-1, -6, 3, 4), Rect2(-96.0, -404.7, 192.0, 256.0))

	# Aligned reciprocal portals
	var pa := _make_portal("north_gate", "mountain", "south_gate", Vector3(0.0, 0.0, -148.7), 0.0, 12.0)
	var pb := _make_portal("south_gate", "downtown", "north_gate", Vector3(0.0, 0.0, -148.7), PI, 12.0)
	reg_a.portals = [pa]
	reg_b.portals = [pb]

	_check(bool(reg.register_region(reg_a, false)["ok"]), "Registered reg_a.")
	_check(bool(reg.register_region(reg_b, false)["ok"]), "Registered reg_b.")

	var resolved := reg.resolve_portal("downtown", "north_gate")
	_check(bool(resolved["valid"]) and (resolved["target_portal"] as WorldRegionPortal).portal_id == "south_gate", "Valid portal resolves to target portal.")
	_check(not bool(reg.resolve_portal("downtown", "missing_portal")["valid"]), "Missing portal rejected.")
	_check(reg.validate_all_portals().is_empty(), "Aligned reciprocal portals pass validation.")

	# Misaligned position
	pb.world_pos = Vector3(5.0, 0.0, -148.7)
	_check(not reg.validate_all_portals().is_empty(), "Position-misaligned portal fails validation.")
	pb.world_pos = Vector3(0.0, 0.0, -148.7)

	# Incompatible yaw
	pb.yaw = PI * 0.5
	_check(not reg.validate_all_portals().is_empty(), "Yaw-misaligned portal fails validation.")
	pb.yaw = PI

	# Incompatible width
	pb.road_width = 6.0
	_check(not reg.validate_all_portals().is_empty(), "Road-width mismatch fails validation.")
	pb.road_width = 12.0

	# Non-reciprocal target
	pb.target_portal_id = "wrong_portal"
	_check(not reg.validate_all_portals().is_empty(), "Non-reciprocal portal fails validation.")


func _test_manifest_path_validation() -> void:
	var reg := WorldRegionRegistry.new()
	var bad_reg := _make_region("broken_manifest", Rect2i(10, 10, 2, 2), Rect2(600, 600, 128, 128))
	bad_reg.asset_manifest = {"missing_prop": "res://game/world/does_not_exist_h3.tscn"}
	var m_errs := reg.validate_manifest_paths(bad_reg)
	_check(m_errs.size() == 1, "Missing manifest asset path reported cleanly.")
	_check(not bool(reg.register_region(bad_reg, true)["ok"]), "Registry rejects missing manifest paths when check_manifest_files=true.")


func _test_multi_region_map_database_elevation_and_h4_nav() -> void:
	var reg: WorldRegionRegistry = WorldRegionRegistry.create_default_registry()
	# Isolate Downtown->Mountain synthetic test cleanly by removing default highway/circuit regions
	reg.unregister_region("highway_south")
	reg.unregister_region("circuit_nayagarh")
	var dt: WorldRegionDefinition = reg.get_region("downtown")
	var dt_copy := dt.duplicate() as WorldRegionDefinition
	var dt_portal := _make_portal("north_hw", "mountain_synth", "south_hw", Vector3(-4.5, 0.0, -128.0), 0.0, 12.0)
	dt_copy.portals = [dt_portal]
	reg.unregister_region("downtown")
	reg.register_region(dt_copy, false)

	var mtn := _make_region("mountain_synth", Rect2i(-2, -8, 4, 4), Rect2(-128.0, -512.0, 256.0, 384.0))
	mtn.min_elevation_y = 0.0
	mtn.max_elevation_y = 40.0
	var mtn_portal := _make_portal("south_hw", "downtown", "north_hw", Vector3(-4.5, 0.0, -128.0), PI, 12.0)
	mtn.portals = [mtn_portal]
	mtn.road_segments = [
		{"name": "Hillclimb Pass", "a": Vector2(-4.5, -128.0), "b": Vector2(-4.5, -228.0), "width": 12.0, "tier": "highway", "elev_a": 0.0, "elev_b": 40.0},
	]
	mtn.nav_nodes = [
		{"id": "entry", "pos": Vector3(-4.5, 0.0, -128.0), "portal_id": "south_hw"},
		{"id": "summit", "pos": Vector3(-4.5, 40.0, -228.0), "portal_id": ""},
	]
	mtn.nav_edges = [
		{"a": "entry", "b": "summit", "width": 12.0, "tier": "highway"},
	]
	_check(bool(reg.register_region(mtn, false)["ok"]), "Synthetic mountain corridor registers cleanly.")

	var rdef := RaceDefScript.create_downtown_circuit()
	var db := WorldMapDatabaseScript.new(rdef)
	db.build_from_registry(reg, rdef)

	_check(db.portal_validation_errors.is_empty(), "Multi-region portals validate cleanly in WorldMapDatabase.")
	_check(db.unloaded_region_outlines.size() == 1, "Unloaded region metadata exposed for 2D map drawing.")
	_check(db.world_min.y <= -511.0, "Dynamic world_min expands to include mountain region.")

	# No duplicate edges in graph
	var seen_edges := {}
	var dup_found := false
	for e in db._edges:
		var k := Vector2i(mini(e.x, e.y), maxi(e.x, e.y))
		if seen_edges.has(k):
			dup_found = true
			break
		seen_edges[k] = true
	_check(not dup_found, "Multi-region graph contains zero duplicate edges.")

	# Downtown GPS route continuity
	var dt_route := db.compute_route(Vector3(-4.5, 0.0, 20.0), Vector3(4.5, 0.0, -85.0))
	_check(bool(dt_route["reachable"]) and float(dt_route["distance"]) > 50.0, "Downtown GPS route remains reachable.")

	# Cross-region route with 3D elevation weight (100m horizontal + 40m vertical ~= 107.7m > 100m!)
	var x_route := db.compute_route(Vector3(-4.5, 0.0, -128.0), Vector3(-4.5, 40.0, -228.0))
	_check(bool(x_route["reachable"]), "Cross-region route through portal is reachable.")
	_check(float(x_route["distance"]) > 105.0, "Cross-region route distance accounts for 3D elevation gain (%.2fm)." % float(x_route["distance"]))

	# Existing H4-Nav APIs preserved identically
	_check(db.race_route_points.size() == 38, "H4-Nav 38-point route preserved.")
	var proj := db.sample_track_projection(Vector3(-4.5, 0.0, 24.0), 0)
	_check(bool(proj.get("valid", false)), "H4-Nav sample_track_projection preserved.")
	var guide := db.get_upcoming_turn_guidance(Vector3(-4.5, 0.0, 24.0), 0)
	_check(bool(guide.get("valid", false)), "H4-Nav get_upcoming_turn_guidance preserved.")


func _test_region_environment_override() -> void:
	var ctrl := StreetLightingScript.new()
	var wenv := WorldEnvironment.new()
	var env := Environment.new()
	env.fog_enabled = true
	wenv.environment = env
	var sun := DirectionalLight3D.new()
	ctrl.world_environment = wenv
	ctrl.sun_light = sun
	ctrl.apply_preset(StreetLightingScript.Preset.DAY)
	var base_fog := env.fog_density
	var base_sun := sun.light_energy

	var disabled_ov := WorldRegionEnvironment.new()
	disabled_ov.enabled = false
	disabled_ov.day_fog_density = 0.02
	ctrl.set_region_environment(disabled_ov)
	_check(is_equal_approx(env.fog_density, base_fog), "Disabled region environment leaves Downtown preset untouched.")

	var mtn_ov := WorldRegionEnvironment.new()
	mtn_ov.enabled = true
	mtn_ov.day_fog_density = 0.015
	mtn_ov.sun_energy_scale = 0.75
	ctrl.set_region_environment(mtn_ov)
	_check(is_equal_approx(env.fog_density, 0.015), "Enabled region environment overrides fog density.")
	_check(is_equal_approx(sun.light_energy, base_sun * 0.75), "Enabled region environment scales sun energy.")

	ctrl.free()
	wenv.free()
	sun.free()
