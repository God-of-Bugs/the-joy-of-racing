## H8-A Launch Architecture regression suite.
## Covers LaunchContext validation/fallback, Quick Continue safety, v1 profile compatibility,
## GameMain navigation entry points, enter_street_city() compatibility, and H7 registration integrity.
extends RefCounted

const LaunchContextScript := preload("res://game/core/launch_context.gd")
const WorldRegionRegistryScript := preload("res://game/world/regions/world_region_registry.gd")
const RaceEventRegistryScript := preload("res://game/race/race_event_registry.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")
const GAME_MAIN_SCENE := preload("res://game/core/main.tscn")

const TEST_PROFILE_PATH := "user://test_h8a_profile.cfg"

var _passed := 0
var _failed := 0
var _errors: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)


func run(root: Window) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	var reg_world: WorldRegionRegistry = WorldRegionRegistryScript.create_default_registry()
	var reg_events: RaceEventRegistry = RaceEventRegistryScript.create_default_registry()

	_test_default_and_valid_contexts(reg_world, reg_events)
	_test_invalid_rejection_and_hub_fallback(reg_world, reg_events)
	_test_vehicle_occupancy_and_quick_continue_safety(reg_world, reg_events)
	await _test_gamemain_entry_points_and_h7_integrity(root)

	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))
	PlayerProfileScript.reset_to_defaults()

	return {
		"suite": "H8ALaunchArch",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _test_default_and_valid_contexts(reg_world: WorldRegionRegistry, reg_events: RaceEventRegistry) -> void:
	# 1. Default LaunchContext
	var def_ctx := LaunchContextScript.new()
	_check(def_ctx.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM, "Default launch_mode must be FREE_ROAM")
	_check(def_ctx.region_id == "downtown" and def_ctx.spawn_id == "hub", "Default destination must be downtown/hub")
	_check(def_ctx.event_id.is_empty() and not def_ctx.in_vehicle, "Default event_id empty and in_vehicle false")
	var def_res := def_ctx.resolve(reg_world, reg_events)
	_check(bool(def_res["valid"]) and not bool(def_res["fallback_applied"]), "Default LaunchContext must validate cleanly")

	# 2. Valid Free Roam contexts (Downtown, NH-48, GP Paddock)
	for pair in [["downtown", "commercial"], ["highway_south", "highway_south"], ["circuit_nayagarh", "circuit_paddock"]]:
		var fr: LaunchContextScript = LaunchContextScript.create_free_roam(String(pair[0]), String(pair[1]), true, "mode_select")
		var res: Dictionary = fr.resolve(reg_world, reg_events)
		var out := res["context"] as LaunchContextScript
		_check(bool(res["valid"]) and not bool(res["fallback_applied"]), "Valid FREE_ROAM %s/%s must pass without fallback" % [pair[0], pair[1]])
		_check(out.region_id == String(pair[0]) and out.spawn_id == String(pair[1]) and out.in_vehicle, "FREE_ROAM %s/%s fields must preserve" % [pair[0], pair[1]])

	# 3. Valid Race Event contexts
	var st_ctx: LaunchContextScript = LaunchContextScript.create_race_event("street_downtown", true, "mode_select")
	var st_res: Dictionary = st_ctx.resolve(reg_world, reg_events)
	var st_out := st_res["context"] as LaunchContextScript
	_check(bool(st_res["valid"]) and st_out.launch_mode == LaunchContextScript.LaunchMode.RACE_EVENT, "street_downtown must resolve as RACE_EVENT")
	_check(st_out.region_id == "downtown" and st_out.in_vehicle, "street_downtown must map to downtown with in_vehicle=true")

	var gp_ctx: LaunchContextScript = LaunchContextScript.create_race_event("gp_international", true, "mode_select")
	var gp_res: Dictionary = gp_ctx.resolve(reg_world, reg_events)
	var gp_out := gp_res["context"] as LaunchContextScript
	_check(bool(gp_res["valid"]) and gp_out.region_id == "circuit_nayagarh" and gp_out.event_id == "gp_international", "gp_international must map to circuit_nayagarh")


func _test_invalid_rejection_and_hub_fallback(reg_world: WorldRegionRegistry, reg_events: RaceEventRegistry) -> void:
	# 4. Invalid region rejection + Downtown Hub fallback
	var bad_reg: LaunchContextScript = LaunchContextScript.create_free_roam("mountain_unbuilt", "summit", true, "test")
	var bad_reg_res: Dictionary = bad_reg.resolve(reg_world, reg_events)
	var bad_reg_out := bad_reg_res["context"] as LaunchContextScript
	_check(not bool(bad_reg_res["valid"]) and bool(bad_reg_res["fallback_applied"]), "Invalid region must be rejected with fallback")
	_check(bad_reg_out.region_id == "downtown" and bad_reg_out.spawn_id == "hub", "Invalid region must fall back to downtown/hub")

	# 5. Invalid spawn rejection (and mismatched region/spawn)
	var bad_sp: LaunchContextScript = LaunchContextScript.create_free_roam("downtown", "does_not_exist", false, "test")
	var bad_sp_res: Dictionary = bad_sp.resolve(reg_world, reg_events)
	var bad_sp_out := bad_sp_res["context"] as LaunchContextScript
	_check(not bool(bad_sp_res["valid"]) and bool(bad_sp_res["fallback_applied"]), "Invalid spawn must be rejected")
	_check(bad_sp_out.region_id == "downtown" and bad_sp_out.spawn_id == "hub", "Invalid downtown spawn must fall back to hub")

	var mismatch: LaunchContextScript = LaunchContextScript.create_free_roam("highway_south", "hub", false, "test")
	var mm_res: Dictionary = mismatch.resolve(reg_world, reg_events)
	var mm_out := mm_res["context"] as LaunchContextScript
	_check(not bool(mm_res["valid"]) and bool(mm_res["fallback_applied"]), "Mismatched region/spawn must be rejected")
	_check(mm_out.region_id == "highway_south" and mm_out.spawn_id == "highway_south", "Mismatched spawn in valid region must fall back to region default")

	# 6. Invalid event rejection (missing + unknown + null registry)
	var bad_ev: LaunchContextScript = LaunchContextScript.create_race_event("nonexistent_event", true, "test")
	var bad_ev_res: Dictionary = bad_ev.resolve(reg_world, reg_events)
	var bad_ev_out := bad_ev_res["context"] as LaunchContextScript
	_check(not bool(bad_ev_res["valid"]) and bool(bad_ev_res["fallback_applied"]), "Unknown event_id must be rejected")
	_check(bad_ev_out.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM and bad_ev_out.event_id.is_empty(), "Invalid event must downgrade to FREE_ROAM")
	_check(bad_ev_out.region_id == "downtown" and bad_ev_out.spawn_id == "hub", "Invalid event must fall back to downtown/hub")

	var empty_ev: LaunchContextScript = LaunchContextScript.create_race_event("", true, "test")
	var empty_ev_res: Dictionary = empty_ev.resolve(reg_world, reg_events)
	_check(not bool(empty_ev_res["valid"]) and (empty_ev_res["context"] as LaunchContextScript).launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM, "Empty event_id must downgrade to FREE_ROAM")

	var null_reg_ev: LaunchContextScript = LaunchContextScript.create_race_event("gp_international", true, "test")
	var null_ev_res: Dictionary = null_reg_ev.resolve(reg_world, null)
	_check(not bool(null_ev_res["valid"]) and (null_ev_res["context"] as LaunchContextScript).region_id == "downtown", "Null event registry must fall back safely")

	# 7. Invalid vehicle override + override clamping
	var bad_veh: LaunchContextScript = LaunchContextScript.create_free_roam("downtown", "hub", false, "test")
	bad_veh.vehicle_id = "fake_hypercar"
	var bv_res: Dictionary = bad_veh.resolve(reg_world, reg_events)
	_check(not bool(bv_res["valid"]) and (bv_res["context"] as LaunchContextScript).vehicle_id.is_empty(), "Unknown vehicle_id must be rejected and cleared")

	var clamped: LaunchContextScript = LaunchContextScript.create_race_event("gp_international", true, "test")
	clamped.race_laps_override = 99
	clamped.race_ai_override = 42
	var cl_out := clamped.resolve(reg_world, reg_events)["context"] as LaunchContextScript
	_check(cl_out.race_laps_override == 10 and cl_out.race_ai_override == 7, "Out-of-range race overrides must clamp cleanly")


func _test_vehicle_occupancy_and_quick_continue_safety(reg_world: WorldRegionRegistry, reg_events: RaceEventRegistry) -> void:
	# 8. Race launch requires an occupied player vehicle
	var unocc_ctx: LaunchContextScript = LaunchContextScript.create_race_event("street_downtown", false, "test")
	var unocc_res: Dictionary = unocc_ctx.resolve(reg_world, reg_events)
	var unocc_out := unocc_res["context"] as LaunchContextScript
	_check(unocc_out.in_vehicle, "RACE_EVENT resolution must force in_vehicle=true")
	_check((unocc_res["warnings"] as Array).size() > 0, "Forcing in_vehicle=true must emit warning")

	var dummy_car := CharacterBody3D.new()
	dummy_car.set_script(preload("res://game/vehicles/street_vehicle.gd"))
	_check(not LaunchContextScript.is_race_ready(dummy_car, unocc_out), "is_race_ready() must reject unoccupied vehicle")
	dummy_car.is_occupied = true
	_check(LaunchContextScript.is_race_ready(dummy_car, unocc_out), "is_race_ready() must accept occupied vehicle on RACE_EVENT")
	_check(not LaunchContextScript.is_race_ready(dummy_car, LaunchContextScript.create_free_roam()), "is_race_ready() must return false for FREE_ROAM")
	dummy_car.free()

	# 9. Quick Continue never starts a race + v1 profile backward compatibility
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "selected_vehicle_id", "nayagarh_gt_coupe")
	cfg.set_value("garage", "owned_vehicle_ids", PackedStringArray(["vikas_street_sedan", "nayagarh_gt_coupe"]))
	cfg.save(TEST_PROFILE_PATH)
	_check(PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true), "v1 [garage]-only profile must load cleanly")
	_check(not PlayerProfileScript.has_saved_session and PlayerProfileScript.selected_vehicle_id == "nayagarh_gt_coupe", "v1 profile preserves garage selection and defaults session safely")

	PlayerProfileScript.set_last_session("circuit_nayagarh", "circuit_paddock", true, "gp_international")
	_check(PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true), "Saving profile with [session] must succeed")
	PlayerProfileScript.reset_to_defaults()
	_check(PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true), "Reloading profile with [session] must succeed")
	var sess := PlayerProfileScript.get_last_session()
	_check(bool(sess["has_saved_session"]) and String(sess["launch_mode"]) == "free_roam", "get_last_session() must report free_roam")
	_check(String(sess["region_id"]) == "circuit_nayagarh" and String(sess["spawn_id"]) == "circuit_paddock", "Saved session region/spawn must roundtrip")
	var qc_ctx: LaunchContextScript = LaunchContextScript.create_quick_continue(sess, reg_world)
	_check(qc_ctx.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM and qc_ctx.event_id.is_empty(), "Quick Continue must never start a saved race event")

	var forced_qc: LaunchContextScript = LaunchContextScript.create_race_event("gp_international", true, "quick_continue")
	var fqc_res: Dictionary = forced_qc.resolve(reg_world, reg_events)
	var fqc_out := fqc_res["context"] as LaunchContextScript
	_check(fqc_out.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM and fqc_out.event_id.is_empty(), "quick_continue source_tag must downgrade RACE_EVENT to FREE_ROAM")

	var bad_qc: LaunchContextScript = LaunchContextScript.create_quick_continue({"region_id": "desert_future", "spawn_id": "oasis"}, reg_world)
	_check(bad_qc.region_id == "downtown" and bad_qc.spawn_id == "hub" and bad_qc.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM, "Invalid Quick Continue save must fall back to Downtown Hub")


func _test_gamemain_entry_points_and_h7_integrity(root: Window) -> void:
	PlayerProfileScript.reset_to_defaults()
	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame

	var unavailable_routes: Array[String] = []
	game_main.navigation_route_unavailable.connect(func(r: String): unavailable_routes.append(r))

	# Entry points: Mode Select (H8-B) and World Select (H8-C) are both live
	_check(bool(game_main.show_mode_select()), "show_mode_select() opens ModeSelectScreen (H8-B)")
	_check(game_main.current_state == game_main.AppState.MODE_SELECT, "GameMain transitions to MODE_SELECT")
	_check(bool(game_main.show_world_select("city_street_racing")), "show_world_select() opens WorldSelectScreen (H8-C)")
	_check(game_main.current_state == game_main.AppState.WORLD_SELECT, "GameMain transitions to WORLD_SELECT")
	_check(game_main.get_selected_mode_category() == "city_street_racing", "show_world_select() stores selected mode category")
	_check(unavailable_routes.is_empty(), "No unavailable route signals for live H8-B/H8-C screens")
	game_main.show_main_menu()
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MAIN_MENU, "GameMain returns cleanly to MAIN_MENU")

	# 10. Legacy enter_street_city() backward compatibility
	game_main.enter_street_city("hub")
	for _i in range(4):
		await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.STREET_CITY, "enter_street_city() transitions to STREET_CITY")
	var world_fr: Node = game_main._active_child
	_check(world_fr != null and world_fr.get_launch_context() != null, "StreetCityWorld receives sanitized LaunchContext")
	_check(world_fr.get_launch_context().launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM, "enter_street_city() resolves as FREE_ROAM")
	_check((world_fr.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "enter_street_city() leaves RaceManager IDLE")

	# Quick Continue via GameMain never starts a race
	PlayerProfileScript.set_last_session("highway_south", "highway_south", true, "gp_international")
	_check(bool(game_main.quick_continue()), "quick_continue() launches world successfully")
	for _i in range(4):
		await root.get_tree().process_frame
	var world_qc: Node = game_main._active_child
	_check((world_qc.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "quick_continue() never starts a race")
	_check(world_qc.get_active_region_id() == "highway_south", "quick_continue() lands in saved valid region")
	_check(bool(world_qc.vehicle.is_occupied), "quick_continue() honors saved in_vehicle=true")

	# 11. RACE_EVENT launch opens H7 Event Details panel instead of bypassing registration
	var gp_ctx: LaunchContextScript = LaunchContextScript.create_race_event("gp_international", true, "mode_select")
	_check(bool(game_main.launch_world(gp_ctx)), "launch_world(gp_international) succeeds")
	for _i in range(6):
		await root.get_tree().process_frame
	var world_ev: Node = game_main._active_child
	_check(bool(world_ev.is_event_panel_open()), "RACE_EVENT launch must open H7 RaceEventPanel (not bypass registration)")
	_check((world_ev.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "RACE_EVENT launch must wait for H7 START RACE confirmation")
	_check(bool(world_ev.vehicle.is_occupied), "RACE_EVENT launch must occupy player vehicle")
	world_ev.close_race_event_panel()
	await root.get_tree().process_frame

	game_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame
