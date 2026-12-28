## Automated unit & integration tests for W1: Session-Only Runtime & Quick Drive.
## Verifies zero persistent player-profile disk I/O, three selectable default vehicles,
## session-only vehicle/paint preservation across Menu/Garage/World transitions,
## fresh-launch reset, Quick Drive Downtown Hub start, session return to last safe
## Free Roam spawn, interrupted-race safety, and unsaved messaging on Main Menu & Garage.
extends RefCounted

const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const LaunchContextScript := preload("res://game/core/launch_context.gd")
const WorldRegionRegistryScript := preload("res://game/world/regions/world_region_registry.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")
const GAME_MAIN_SCENE := preload("res://game/core/main.tscn")

const TEST_DIR := "user://test_w1_no_write"
const TEST_PATH := "user://test_w1_no_write/should_not_exist.json"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()
	_cleanup_test_dir()

	_test_persistence_disabled_and_zero_disk_io()
	_test_three_vehicles_and_selection()
	_test_paint_selection_in_session()
	_test_fresh_launch_resets_defaults()
	_test_quick_drive_and_session_return_context()
	await _test_menu_garage_world_session_flow(root)
	await _test_interrupted_race_never_resumes(root)
	_test_race_results_ephemeral()

	_cleanup_test_dir()
	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()

	return {
		"suite": "W1SessionOnly",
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


func _cleanup_test_dir() -> void:
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d := DirAccess.open(abs_dir)
	if d != null:
		d.list_dir_begin()
		var fname := d.get_next()
		while not fname.is_empty():
			if fname != "." and fname != "..":
				DirAccess.remove_absolute(abs_dir.path_join(fname))
			fname = d.get_next()
		d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _test_persistence_disabled_and_zero_disk_io() -> void:
	_check(not PlayerProfileScript.is_persistence_enabled(), "PlayerProfile.is_persistence_enabled() must be false in W1.")
	_check(not FileAccess.file_exists("user://save_v2.json"), "Real user://save_v2.json must not exist/be created during W1 tests.")
	_check(not FileAccess.file_exists("user://save_v2.backup.json"), "Real user://save_v2.backup.json must not exist/be created during W1 tests.")
	_check(not FileAccess.file_exists("user://save_v2.tmp"), "Real user://save_v2.tmp must not exist/be created during W1 tests.")

	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("agni_track_rs")
	PlayerProfileScript.set_vehicle_paint("agni_track_rs", Color(0.11, 0.77, 0.91, 1.0))

	_check(PlayerProfileScript.save_profile(), "Session-only save_profile() should return true without disk I/O.")
	_check(not PlayerProfileScript.save_to_path(TEST_PATH, true), "save_to_path() must not perform disk writes even with force_io=true.")
	_check(not FileAccess.file_exists(TEST_PATH), "save_to_path() must not create any file on disk.")
	_check(not PlayerProfileScript.load_from_path(TEST_PATH, true), "load_from_path() must not perform disk reads even with force_io=true.")
	_check(PlayerProfileScript.selected_vehicle_id == "agni_track_rs", "load_from_path() shim must preserve active in-memory session selection.")
	_check(not FileAccess.file_exists("user://save_v2.json"), "save_profile() must never write user://save_v2.json.")

	_check(PlayerProfileScript.save_last_session("highway_south", "highway_south", true, "", TEST_PATH, true), "save_last_session() updates in-memory state cleanly.")
	_check(not FileAccess.file_exists(TEST_PATH), "save_last_session() must not write any file on disk.")


func _test_three_vehicles_and_selection() -> void:
	PlayerProfileScript.reset_to_defaults()
	var expected: Array[String] = ["vikas_street_sedan", "nayagarh_gt_coupe", "agni_track_rs"]
	_check(PlayerProfileScript.owned_vehicle_ids.size() == 3, "All 3 starter vehicles must be available by default.")
	for vid in expected:
		_check(PlayerProfileScript.owned_vehicle_ids.has(vid), "Starter roster must include '%s'." % vid)
		_check(PlayerProfileScript.select_vehicle(vid), "Should be able to select '%s'." % vid)
		_check(PlayerProfileScript.selected_vehicle_id == vid, "selected_vehicle_id must update to '%s'." % vid)
		var vdef := PlayerProfileScript.get_selected_definition()
		_check(vdef != null and vdef.vehicle_id == vid, "get_selected_definition() must resolve '%s'." % vid)

	# Reject unknown/invalid vehicle ID
	_check(not PlayerProfileScript.select_vehicle("not_a_real_car"), "Unknown vehicle ID must be rejected.")
	_check(PlayerProfileScript.selected_vehicle_id == "agni_track_rs", "Rejected selection must keep previous valid vehicle.")


func _test_paint_selection_in_session() -> void:
	PlayerProfileScript.reset_to_defaults()
	var custom_a := Color(0.18, 0.72, 0.94, 1.0)
	var custom_b := Color(0.95, 0.34, 0.16, 1.0)
	_check(PlayerProfileScript.set_vehicle_paint("nayagarh_gt_coupe", custom_a), "set_vehicle_paint() succeeds for valid vehicle.")
	_check(PlayerProfileScript.set_vehicle_paint("agni_track_rs", custom_b), "set_vehicle_paint() supports distinct paints per vehicle.")
	_check(not PlayerProfileScript.set_vehicle_paint("ghost_car", custom_a), "set_vehicle_paint() rejects unknown vehicle.")
	_check(PlayerProfileScript.get_vehicle_paint("nayagarh_gt_coupe").is_equal_approx(custom_a), "GT Coupe paint preserved in memory.")
	_check(PlayerProfileScript.get_vehicle_paint("agni_track_rs").is_equal_approx(custom_b), "Agni paint preserved in memory.")
	_check(PlayerProfileScript.ensure_loaded(), "Repeated ensure_loaded() keeps session state intact.")
	_check(PlayerProfileScript.get_vehicle_paint("nayagarh_gt_coupe").is_equal_approx(custom_a), "ensure_loaded() must not wipe in-session paint.")


func _test_fresh_launch_resets_defaults() -> void:
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("agni_track_rs")
	PlayerProfileScript.set_vehicle_paint("agni_track_rs", Color(0.1, 0.2, 0.3, 1.0))
	PlayerProfileScript.set_last_session("circuit_nayagarh", "circuit_paddock", true, "gp_international")

	# Simulate fresh application/browser launch
	_check(not PlayerProfileScript.load_profile(), "Fresh load_profile() returns false (no disk load).")
	_check(PlayerProfileScript.selected_vehicle_id == VehicleCatalogScript.DEFAULT_VEHICLE_ID, "Fresh launch resets selected vehicle to default.")
	_check(PlayerProfileScript.vehicle_paints.is_empty(), "Fresh launch clears custom paints.")
	_check(not PlayerProfileScript.has_saved_session, "Fresh launch resets has_saved_session=false.")
	_check(PlayerProfileScript.last_region_id == "downtown" and PlayerProfileScript.last_spawn_id == "hub", "Fresh launch resets Quick Drive target to downtown/hub.")
	_check(not PlayerProfileScript.last_in_vehicle and PlayerProfileScript.last_event_id.is_empty(), "Fresh launch resets in_vehicle and event_id.")


func _test_quick_drive_and_session_return_context() -> void:
	var reg_world: WorldRegionRegistry = WorldRegionRegistryScript.create_default_registry()
	PlayerProfileScript.reset_to_defaults()

	# Fresh session Quick Drive -> Downtown Hub Free Roam
	var qd_fresh: LaunchContextScript = LaunchContextScript.create_quick_continue(PlayerProfileScript.get_last_session(), reg_world)
	_check(qd_fresh.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM, "Fresh Quick Drive must be FREE_ROAM.")
	_check(qd_fresh.region_id == "downtown" and qd_fresh.spawn_id == "hub", "Fresh Quick Drive must launch Downtown Hub.")
	_check(qd_fresh.event_id.is_empty(), "Fresh Quick Drive must have empty event_id.")

	# Session return after roaming in NH-48
	PlayerProfileScript.save_last_session("highway_south", "highway_south", true, "gp_international")
	var qd_return: LaunchContextScript = LaunchContextScript.create_quick_continue(PlayerProfileScript.get_last_session(), reg_world)
	_check(qd_return.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM, "Session return must stay FREE_ROAM.")
	_check(qd_return.region_id == "highway_south" and qd_return.spawn_id == "highway_south" and qd_return.in_vehicle, "Session return restores last safe Free Roam spawn.")
	_check(qd_return.event_id.is_empty(), "Session return never carries race event_id.")

	# Invalid session location falls back to Downtown Hub
	var qd_bad: LaunchContextScript = LaunchContextScript.create_quick_continue({"region_id": "invalid_region", "spawn_id": "bad_spawn"}, reg_world)
	_check(qd_bad.region_id == "downtown" and qd_bad.spawn_id == "hub" and qd_bad.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM, "Invalid session location falls back to downtown/hub.")


func _test_menu_garage_world_session_flow(root: Node) -> void:
	PlayerProfileScript.reset_to_defaults()
	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame
	await root.get_tree().process_frame

	# 1. Verify Main Menu Quick Drive & unsaved message
	var menu := game_main._active_child as Control
	_check(menu != null and menu.quick_continue_btn.text == "QUICK DRIVE", "Main Menu primary quick-launch button must say QUICK DRIVE.")
	var status_txt := String(menu.quick_continue_status_lbl.text).to_lower()
	_check(status_txt.contains("downtown hub") and status_txt.contains("not saved between visits"), "Fresh Main Menu status must describe Downtown Hub and unsaved sessions.")

	# 2. Open Garage, select Agni Track RS + custom paint, confirm -> check unsaved message
	menu.garage_btn.pressed.emit()
	await root.get_tree().process_frame
	var garage := game_main._active_child as Control
	_check(garage != null and garage.select_preview_by_id("agni_track_rs"), "Garage previews Agni Track RS.")
	var custom_paint := Color(0.14, 0.84, 0.62, 1.0)
	PlayerProfileScript.set_vehicle_paint("agni_track_rs", custom_paint)
	_check(garage.confirm_selection(), "Garage confirms Agni Track RS for session.")
	var notice_txt := String(garage.notice_label.text).to_lower()
	_check(notice_txt.contains("session") and notice_txt.contains("not saved"), "Garage notice must state session-only equip (not permanent save).")
	_check(not notice_txt.contains("write failed"), "Garage notice must never report a profile file write failure.")

	# 3. Return to Menu -> verify selection preserved
	garage.back_requested.emit()
	await root.get_tree().process_frame
	menu = game_main._active_child as Control
	_check(PlayerProfileScript.selected_vehicle_id == "agni_track_rs", "Menu return preserves selected vehicle in session.")
	_check(String(menu.equipped_vehicle_lbl.text).contains("Agni Track RS"), "Menu equipped label reflects session selection.")

	# 4. Launch Quick Drive from fresh session -> lands Downtown Hub with Agni Track RS & paint
	menu.quick_continue_btn.pressed.emit()
	for _i in range(5):
		await root.get_tree().process_frame
	var world: Node = game_main._active_child
	_check(world != null and world.get_active_region_id() == "downtown", "Fresh Quick Drive lands in downtown.")
	_check((world.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "Quick Drive starts in Free Roam IDLE.")
	_check(world.vehicle != null and world.vehicle.vehicle_definition != null and world.vehicle.vehicle_definition.vehicle_id == "agni_track_rs", "World spawns session-selected Agni Track RS.")
	_check(world.vehicle != null and world.vehicle.body_paint_color.is_equal_approx(custom_paint), "World applies session-selected custom paint.")

	# 5. Record safe Free Roam return location in NH-48, return to menu, verify Quick Drive status & return
	_check(PlayerProfileScript.save_last_session("highway_south", "highway_south", true, ""), "Session return location saved in memory.")
	game_main.show_main_menu()
	await root.get_tree().process_frame
	menu = game_main._active_child as Control
	status_txt = String(menu.quick_continue_status_lbl.text).to_lower()
	_check(status_txt.contains("return to") and status_txt.contains("highway south") and status_txt.contains("not saved between visits"), "Returning menu shows session-return Free Roam target and unsaved notice.")
	menu.quick_continue_btn.pressed.emit()
	for _i in range(5):
		await root.get_tree().process_frame
	world = game_main._active_child
	_check(world != null and world.get_active_region_id() == "highway_south", "Quick Drive returns to last safe Free Roam region in same session.")
	_check(world.vehicle != null and world.vehicle.vehicle_definition.vehicle_id == "agni_track_rs", "Selected vehicle preserved across world return.")
	_check(world.vehicle != null and world.vehicle.body_paint_color.is_equal_approx(custom_paint), "Custom paint preserved across world return.")

	game_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame


func _test_interrupted_race_never_resumes(root: Node) -> void:
	PlayerProfileScript.reset_to_defaults()
	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame

	PlayerProfileScript.set_last_session("highway_south", "highway_south", true, "gp_international")
	_check(bool(game_main.quick_continue()), "Quick Drive launches cleanly even with race event_id metadata.")
	for _i in range(5):
		await root.get_tree().process_frame
	var world: Node = game_main._active_child
	_check(world != null and (world.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "Interrupted race metadata never auto-starts a race.")
	_check(world.get_active_region_id() == "highway_south", "Safe Free Roam region still honored.")

	game_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame


func _test_race_results_ephemeral() -> void:
	var rm := RaceManagerScript.new()
	_check(rm.get("player_profile") == null, "RaceManager holds no PlayerProfile persistence reference.")
	rm.free()
	_check(not PlayerProfileScript.is_persistence_enabled(), "Race result checks keep persistence disabled.")
