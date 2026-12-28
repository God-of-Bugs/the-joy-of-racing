## H8-C World Select + Quick Continue Persistence regression suite.
## Covers all 4 World Select modes, registry-driven destinations & events, locked future regions,
## Quick Continue persistence/roundtrip/fallbacks/v1 compatibility/save failure handling,
## active-race protection, H7 Event Details preservation, GP Free Drive IDLE, and traffic safety.
extends RefCounted

const GAME_MAIN_SCENE := preload("res://game/core/main.tscn")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const LaunchContextScript := preload("res://game/core/launch_context.gd")
const WorldRegionRegistryScript := preload("res://game/world/regions/world_region_registry.gd")
const RaceEventRegistryScript := preload("res://game/race/race_event_registry.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")

const TEST_PROFILE_PATH := "user://test_h8c_profile.cfg"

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

	await _test_world_select_all_modes(root)
	_test_quick_continue_persistence_and_failure()
	await _test_end_to_end_launches_and_h7_preservation(root)

	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))
	PlayerProfileScript.reset_to_defaults()

	return {
		"suite": "H8CWorldSelectQC",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _test_world_select_all_modes(root: Window) -> void:
	PlayerProfileScript.reset_to_defaults()
	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame

	var reg_world: WorldRegionRegistry = game_main.get_region_registry()
	var reg_events: RaceEventRegistry = game_main.get_event_registry()

	# 1. Screen creation, no duplicates, and Back navigation
	_check(bool(game_main.show_mode_select()), "show_mode_select() succeeds")
	await root.get_tree().process_frame
	_check(bool(game_main.show_world_select("city_free_roam")), "show_world_select(city_free_roam) succeeds")
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.WORLD_SELECT, "AppState is WORLD_SELECT")
	var ws := game_main._active_child as Control
	_check(ws != null and game_main.scene_host.get_child_count() == 1, "Single WorldSelectScreen mounted")
	_check(bool(game_main.show_world_select("city_free_roam")) and game_main._active_child == ws, "Repeated show_world_select reuses instance")

	# 3. City Free Roam valid destinations (Downtown spawns from registry)
	var fr_ids: Array = ws.get_entry_ids()
	_check(fr_ids.has("fr:downtown:hub"), "City Free Roam includes hub")
	_check(fr_ids.has("fr:downtown:downtown") and fr_ids.has("fr:downtown:commercial") and fr_ids.has("fr:downtown:industrial") and fr_ids.has("fr:downtown:arena"), "City Free Roam includes all Downtown district spawns")
	ws.select_entry("fr:downtown:commercial")
	var fr_ctx: LaunchContextScript = ws.build_context_for_selected()
	_check(fr_ctx != null and fr_ctx.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM and fr_ctx.region_id == "downtown" and fr_ctx.spawn_id == "commercial", "Selected Downtown spawn builds valid FREE_ROAM context")
	_check(not ws.get_launch_button().disabled, "Available destination Launch button enabled")

	# 4. City Street Racing registry-driven events
	_check(bool(game_main.show_world_select("city_street_racing")), "Switch to city_street_racing")
	await root.get_tree().process_frame
	var st_ids: Array = ws.get_entry_ids()
	_check(st_ids.has("ev:street_downtown"), "Street Racing lists street_downtown from RaceEventRegistry")
	var st_data: Dictionary = ws.get_entry_data("ev:street_downtown")
	_check(String(st_data.get("title", "")) == "Nayagarh Grand Circuit" and int(st_data.get("laps", 0)) == 3 and int(st_data.get("total_cars", 0)) == 2, "Street event metadata matches RaceEventDefinition & grid_slots cap")
	ws.select_entry("ev:street_downtown")
	var st_ctx: LaunchContextScript = ws.build_context_for_selected()
	_check(st_ctx != null and st_ctx.launch_mode == LaunchContextScript.LaunchMode.RACE_EVENT and st_ctx.event_id == "street_downtown" and st_ctx.in_vehicle, "Street event builds valid RACE_EVENT LaunchContext")

	# 5 & 6. GP Motorsport: Free Drive / Paddock + GP Race event
	_check(bool(game_main.show_world_select("gp_motorsport")), "Switch to gp_motorsport")
	await root.get_tree().process_frame
	var gp_ids: Array = ws.get_entry_ids()
	_check(gp_ids.has("fr:circuit_nayagarh:circuit_paddock"), "GP Motorsport includes GP Free Drive / Paddock")
	_check(gp_ids.has("ev:gp_international"), "GP Motorsport includes GP International Race")
	ws.select_entry("fr:circuit_nayagarh:circuit_paddock")
	var gp_fr_ctx: LaunchContextScript = ws.build_context_for_selected()
	_check(gp_fr_ctx != null and gp_fr_ctx.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM and gp_fr_ctx.region_id == "circuit_nayagarh" and gp_fr_ctx.spawn_id == "circuit_paddock", "GP Paddock builds FREE_ROAM context")
	ws.select_entry("ev:gp_international")
	var gp_ev_ctx: LaunchContextScript = ws.build_context_for_selected()
	_check(gp_ev_ctx != null and gp_ev_ctx.launch_mode == LaunchContextScript.LaunchMode.RACE_EVENT and gp_ev_ctx.event_id == "gp_international", "GP Race builds RACE_EVENT context")

	# 7 & 8. Explore Regions: available regions + locked future regions (NOT in registry)
	_check(bool(game_main.show_world_select("explore_regions")), "Switch to explore_regions")
	await root.get_tree().process_frame
	var ex_ids: Array = ws.get_entry_ids()
	_check(ex_ids.has("reg:downtown") and ex_ids.has("reg:highway_south") and ex_ids.has("reg:circuit_nayagarh"), "Explore Regions lists Downtown, NH-48, and GP Circuit")
	for f_id in ["future_mountain", "future_coastal", "future_desert"]:
		_check(ex_ids.has(f_id), "Explore Regions displays locked card '%s'" % f_id)
		_check(ws.select_entry(f_id), "Selecting locked card '%s' shows details" % f_id)
		_check(ws.get_launch_button().disabled, "Locked region '%s' disables Launch button" % f_id)
		_check(ws.build_context_for_selected() == null, "Locked region '%s' never produces LaunchContext" % f_id)
		_check(not ws.launch_selected(), "launch_selected() rejects locked region '%s'" % f_id)
	_check(reg_world.get_region_count() == 3, "Future regions are NEVER registered into WorldRegionRegistry")
	_check(reg_world.get_region("mountain") == null and reg_world.get_region("coastal") == null and reg_world.get_region("desert") == null, "No fake future region IDs exist in WorldRegionRegistry")
	_check(reg_events.get_event_count() == 2, "RaceEventRegistry count unchanged")

	# 9. Invalid destination rejection
	_check(not ws.select_entry("does_not_exist"), "Invalid entry_id rejected cleanly")

	# 10. Back navigation & keyboard focus neighbors
	var back_btn: Button = ws.get_back_button()
	_check(back_btn != null and not back_btn.focus_neighbor_bottom.is_empty(), "WorldSelect focus neighbors wired")
	back_btn.pressed.emit()
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MODE_SELECT, "WorldSelect Back button returns to MODE_SELECT")

	game_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame


func _test_quick_continue_persistence_and_failure() -> void:
	var reg_world: WorldRegionRegistry = WorldRegionRegistryScript.create_default_registry()

	# 11. No-session Downtown Hub fallback
	PlayerProfileScript.reset_to_defaults()
	var qc_empty: LaunchContextScript = LaunchContextScript.create_quick_continue(PlayerProfileScript.get_last_session(), reg_world)
	_check(qc_empty.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM and qc_empty.region_id == "downtown" and qc_empty.spawn_id == "hub", "No-session Quick Continue falls back to downtown/hub FREE_ROAM")

	# 17 & 21. Session-only profile preserves selected vehicle & paint with zero disk I/O
	var custom_col := Color(0.18, 0.72, 0.42, 1.0)
	PlayerProfileScript.reset_to_defaults()
	_check(PlayerProfileScript.select_vehicle("agni_track_rs"), "Select agni_track_rs in session")
	_check(PlayerProfileScript.set_vehicle_paint("agni_track_rs", custom_col), "Set custom paint in session")
	_check(PlayerProfileScript.selected_vehicle_id == "agni_track_rs", "Session selected vehicle preserved")
	_check(PlayerProfileScript.get_vehicle_paint("agni_track_rs").is_equal_approx(custom_col), "Session paint color preserved")
	_check(not PlayerProfileScript.has_saved_session, "Fresh session keeps has_saved_session=false")

	# 12, 13, 14, 18, 19. Valid Downtown, NH-48, GP Paddock session roundtrip & never starts a race
	for row in [["downtown", "commercial", false], ["highway_south", "highway_south", true], ["circuit_nayagarh", "circuit_paddock", true]]:
		_check(PlayerProfileScript.save_last_session(String(row[0]), String(row[1]), bool(row[2]), "gp_international", TEST_PROFILE_PATH, true), "save_last_session %s/%s succeeds" % [row[0], row[1]])
		_check(not FileAccess.file_exists(TEST_PROFILE_PATH), "save_last_session performs zero disk writes")
		_check(PlayerProfileScript.ensure_loaded(), "ensure_loaded keeps active session")
		var sess := PlayerProfileScript.get_last_session()
		_check(bool(sess["has_saved_session"]) and String(sess["launch_mode"]) == "free_roam", "Session always restores as free_roam")
		_check(PlayerProfileScript.selected_vehicle_id == "agni_track_rs" and PlayerProfileScript.get_vehicle_paint("agni_track_rs").is_equal_approx(custom_col), "Saving session preserves vehicle & paint")
		var qc: LaunchContextScript = LaunchContextScript.create_quick_continue(sess, reg_world)
		_check(qc.launch_mode == LaunchContextScript.LaunchMode.FREE_ROAM and qc.event_id.is_empty(), "Quick Drive never starts a race")
		_check(qc.region_id == String(row[0]) and qc.spawn_id == String(row[1]) and qc.in_vehicle == bool(row[2]), "Quick Drive restores %s/%s in_vehicle=%s" % [row[0], row[1], str(row[2])])

	# 15 & 16. Invalid region / spawn fallback
	var bad_reg_qc: LaunchContextScript = LaunchContextScript.create_quick_continue({"region_id": "future_mountain", "spawn_id": "peak"}, reg_world)
	_check(bad_reg_qc.region_id == "downtown" and bad_reg_qc.spawn_id == "hub", "Invalid session region falls back to downtown/hub")
	var bad_sp_qc: LaunchContextScript = LaunchContextScript.create_quick_continue({"region_id": "downtown", "spawn_id": "ghost_alley"}, reg_world)
	_check(bad_sp_qc.region_id == "downtown" and bad_sp_qc.spawn_id == "hub", "Invalid session spawn falls back to downtown/hub")

	# 22. Session-only update succeeds in memory without writing invalid paths
	PlayerProfileScript.save_last_session("highway_south", "highway_south", true, "", TEST_PROFILE_PATH, true)
	var sess_ok := PlayerProfileScript.save_last_session("circuit_nayagarh", "circuit_paddock", false, "", "user://__nonexistent_dir_h8c__/profile.cfg", true)
	_check(sess_ok, "Session-only save_last_session ignores disk path and succeeds in memory")
	_check(not FileAccess.file_exists("user://__nonexistent_dir_h8c__/profile.cfg"), "No file written to nonexistent dir")
	var kept := PlayerProfileScript.get_last_session()
	_check(String(kept["region_id"]) == "circuit_nayagarh" and String(kept["spawn_id"]) == "circuit_paddock" and not bool(kept["in_vehicle"]), "Session-only metadata reflects latest safe Free Roam update")


func _test_end_to_end_launches_and_h7_preservation(root: Window) -> void:
	PlayerProfileScript.reset_to_defaults()

	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame

	# 26. GP Free Drive launch stays IDLE in circuit_nayagarh
	game_main.show_world_select("gp_motorsport")
	await root.get_tree().process_frame
	var ws := game_main._active_child as Control
	ws.select_entry("fr:circuit_nayagarh:circuit_paddock")
	_check(ws.launch_selected(), "GP Free Drive launches via WorldSelect")
	for _i in range(6):
		await root.get_tree().process_frame
	var gp_world: Node = game_main._active_child
	_check(game_main.current_state == game_main.AppState.STREET_CITY, "GP Free Drive entered STREET_CITY")
	_check(gp_world.get_active_region_id() == "circuit_nayagarh", "GP Free Drive landed in circuit_nayagarh")
	_check((gp_world.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "GP Free Drive leaves RaceManager IDLE")
	_check(gp_world.get("traffic_manager") != null, "TrafficManager remains mounted")

	# 20. Active race NEVER overwrites last safe Free Roam spawn
	PlayerProfileScript.set_last_session("downtown", "commercial", false)
	_check(PlayerProfileScript.last_region_id == "downtown" and PlayerProfileScript.last_spawn_id == "commercial", "Pre-race safe Free Roam spawn initialized")
	var rm := gp_world.get("race_manager") as RaceManagerScript
	gp_world.set("_event_panel_cooldown_until_ms", 0)
	gp_world._on_race_event_start_requested("gp_international")
	await root.get_tree().process_frame
	_check(rm.state == RaceManagerScript.RaceState.COUNTDOWN, "Race entered COUNTDOWN")
	_check(not gp_world.persist_safe_free_roam_session("circuit_nayagarh", "circuit_paddock", true, true), "persist_safe_free_roam_session refuses during COUNTDOWN")
	_check(not gp_world.persist_safe_session_on_exit(), "persist_safe_session_on_exit refuses during COUNTDOWN")
	_check(PlayerProfileScript.last_region_id == "downtown" and PlayerProfileScript.last_spawn_id == "commercial", "Active race did NOT overwrite last safe Free Roam spawn")

	# 25. World Select RACE_EVENT preserves H7 Event Details panel (never calls start_race directly)
	rm.abort_to_free_roam()
	await root.get_tree().process_frame
	game_main.show_world_select("gp_motorsport")
	await root.get_tree().process_frame
	ws = game_main._active_child as Control
	ws.select_entry("ev:gp_international")
	_check(ws.launch_selected(), "GP Race launches via WorldSelect")
	for _i in range(6):
		await root.get_tree().process_frame
	var ev_world: Node = game_main._active_child
	_check(bool(ev_world.is_event_panel_open()), "World Select RACE_EVENT opens H7 RaceEventPanel")
	_check((ev_world.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "World Select RACE_EVENT waits for START RACE confirmation")
	ev_world.close_race_event_panel()
	await root.get_tree().process_frame

	# 27. Return to Main Menu reuses persist_safe_session_on_exit() and preserves unsafe-state guards
	game_main.show_world_select("explore_regions")
	await root.get_tree().process_frame
	ws = game_main._active_child as Control
	ws.select_entry("reg:highway_south")
	_check(ws.launch_selected(), "NH-48 Free Roam launches for Return to Main Menu persistence test")
	for _i in range(6):
		await root.get_tree().process_frame
	var hw_world: Node = game_main._active_child
	var hw_pause: Node = hw_world.get("pause_menu")
	_check(hw_pause != null and hw_pause.return_to_menu_requested.is_connected(hw_world._on_return_to_menu_requested), "Pause Menu return_to_menu_requested must route through _on_return_to_menu_requested()")

	# Guard checks: Garage open, EventPanel open, and active race must all reject exit persistence
	PlayerProfileScript.set_last_session("downtown", "commercial", false)
	hw_world.set("_garage_open", true)
	_check(not hw_world.persist_safe_session_on_exit(), "persist_safe_session_on_exit refuses while Garage overlay is open")
	hw_world.set("_garage_open", false)
	hw_world.set("_event_panel_open", true)
	_check(not hw_world.persist_safe_session_on_exit(), "persist_safe_session_on_exit refuses while EventPanel is open")
	hw_world.set("_event_panel_open", false)
	var hw_rm := hw_world.get("race_manager") as RaceManagerScript
	hw_world._on_race_event_start_requested("gp_international")
	await root.get_tree().process_frame
	_check(hw_rm.state == RaceManagerScript.RaceState.COUNTDOWN, "Race entered COUNTDOWN before Return to Main Menu")
	_check(not hw_world.persist_safe_session_on_exit(), "persist_safe_session_on_exit refuses during active race before menu exit")
	hw_pause._on_menu_pressed()
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MAIN_MENU, "Return to Main Menu transitions back to MAIN_MENU")
	_check(not root.get_tree().paused, "Return to Main Menu unpauses SceneTree")
	_check(PlayerProfileScript.last_region_id == "downtown" and PlayerProfileScript.last_spawn_id == "commercial", "Unsafe race exit to Main Menu preserves prior safe Free Roam session")

	# Safe Free Roam Return to Main Menu path exits cleanly without corrupting prior state
	game_main.show_world_select("explore_regions")
	await root.get_tree().process_frame
	ws = game_main._active_child as Control
	ws.select_entry("reg:circuit_nayagarh")
	_check(ws.launch_selected(), "GP Free Drive launches for safe Return to Main Menu test")
	for _i in range(6):
		await root.get_tree().process_frame
	var safe_world: Node = game_main._active_child
	var safe_pause: Node = safe_world.get("pause_menu")
	_check(safe_world.get_active_region_id() == "circuit_nayagarh", "Safe world active region is circuit_nayagarh")
	_check(safe_pause != null and safe_pause.return_to_menu_requested.is_connected(safe_world._on_return_to_menu_requested), "Safe world Pause Menu signal connected to _on_return_to_menu_requested()")
	safe_pause._on_menu_pressed()
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MAIN_MENU, "Safe Return to Main Menu transitions back to MAIN_MENU")

	game_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame
