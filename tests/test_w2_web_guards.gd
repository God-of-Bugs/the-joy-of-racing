## Automated unit & integration tests for W2: Web Platform Guards & UX Hygiene.
## Exercises both Web and Desktop branches headlessly using StreetSettings' platform override seam.
## Never modifies real user://street_settings.cfg or triggers real browser APIs.
extends RefCounted

const StreetSettings := preload("res://game/core/street_settings.gd")
const StreetInput := preload("res://game/core/street_input.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const StreetCityStreamerBase := preload("res://game/world/street_city_streamer_base.gd")
const GAME_MAIN_SCENE := preload("res://game/core/main.tscn")

const TEST_SETTINGS_PATH := "user://test_w2_street_settings.cfg"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(root: Window) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_cleanup_temp_file()
	StreetSettings.set_web_platform_override(-1)
	StreetSettings.reset_to_defaults()
	PlayerProfileScript.reset_to_defaults()

	_test_web_settings_no_disk_io_and_display_guards()
	_test_desktop_settings_persistence_preserved()
	await _test_web_and_desktop_menu_ui_guards_and_focus(root)
	await _test_web_quit_guard_and_focus_loss_safety(root)
	await _test_w28_chase_orbit_reset_and_pause_vsync(root)
	_test_streaming_threaded_loading_policy()

	_cleanup_temp_file()
	StreetSettings.set_web_platform_override(-1)
	StreetSettings.reset_to_defaults()
	PlayerProfileScript.reset_to_defaults()

	return {
		"suite": "W2WebGuards",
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


func _cleanup_temp_file() -> void:
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))


func _test_web_settings_no_disk_io_and_display_guards() -> void:
	_cleanup_temp_file()
	# Seed a desktop settings file on disk first to prove Web never reads it.
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume_db", -18.0)
	cfg.set_value("controls", "mouse_sens_scale", 1.75)
	cfg.set_value("display", "fullscreen", true)
	cfg.set_value("display", "vsync", true)
	cfg.set_value("world", "lighting_preset", 0)
	_check(cfg.save(TEST_SETTINGS_PATH) == OK, "Fixture desktop settings file created.")

	StreetSettings.set_web_platform_override(1)
	StreetSettings.reset_to_defaults()
	_check(StreetSettings.is_web_platform(), "Web override activates Web platform branch.")
	_check(not StreetSettings.should_apply_fullscreen_automatically(), "Web must never auto-apply fullscreen on startup.")
	_check(not StreetSettings.should_apply_vsync(), "Web must skip desktop VSync configuration.")

	# Attempt to load seeded file on Web -> must ignore disk completely.
	StreetSettings.load_from_path(TEST_SETTINGS_PATH, true)
	_check(is_equal_approx(StreetSettings.master_volume_db, StreetSettings.DEFAULT_MASTER_VOLUME_DB), "Web load_from_path() must not read master_volume_db from disk.")
	_check(not StreetSettings.fullscreen_enabled, "Web load_from_path() must not load fullscreen=true from disk.")
	_check(not StreetSettings.vsync_enabled, "Web load_from_path() must not load vsync=true from disk.")

	# Fresh Web session resets defaults.
	StreetSettings.master_volume_db = -12.0
	StreetSettings.mouse_sens_scale = 1.6
	StreetSettings._loaded = false
	StreetSettings.load_and_apply()
	_check(is_equal_approx(StreetSettings.master_volume_db, StreetSettings.DEFAULT_MASTER_VOLUME_DB), "Fresh Web load_and_apply() resets volume to default.")
	_check(is_equal_approx(StreetSettings.mouse_sens_scale, StreetSettings.DEFAULT_MOUSE_SENS_SCALE), "Fresh Web load_and_apply() resets sensitivity to default.")

	# Modifying settings & calling save_to_path(force_io=true) must keep in-memory state & write nothing.
	_cleanup_temp_file()
	StreetSettings.master_volume_db = -9.0
	StreetSettings.mouse_sens_scale = 1.4
	StreetSettings.lighting_preset = 1
	StreetSettings.save_to_path(TEST_SETTINGS_PATH, true)
	_check(not FileAccess.file_exists(TEST_SETTINGS_PATH), "Web save_to_path() must never write to disk/IndexedDB.")
	_check(is_equal_approx(StreetSettings.master_volume_db, -9.0), "Web keeps updated volume in memory for session.")
	_check(is_equal_approx(StreetSettings.get_effective_mouse_sens(1.0), 1.4), "Web applies updated sensitivity at runtime.")
	_check(StreetSettings.set_fullscreen_from_user_gesture(true) and StreetSettings.fullscreen_enabled, "Direct user-gesture fullscreen setter updates state cleanly.")
	_check(not FileAccess.file_exists(TEST_SETTINGS_PATH), "User-gesture fullscreen toggle on Web must not write to disk.")

	StreetSettings.set_web_platform_override(-1)


func _test_desktop_settings_persistence_preserved() -> void:
	_cleanup_temp_file()
	StreetSettings.set_web_platform_override(0)
	StreetSettings.reset_to_defaults()
	_check(not StreetSettings.is_web_platform(), "Desktop override activates Desktop branch.")
	_check(StreetSettings.should_apply_vsync(), "Desktop keeps VSync configuration enabled.")
	_check(StreetSettings.DEFAULT_VSYNC_ENABLED and StreetSettings.vsync_enabled, "Desktop defaults VSync to enabled (W2.8).")
	_check(StreetSettings.DEFAULT_LIGHTING_PRESET == 1 and StreetSettings.lighting_preset == 1, "Default lighting preset is Golden Dusk (1) (J1-A).")

	# Missing vsync/lighting keys in existing ConfigFile default cleanly on desktop.
	var partial_cfg := ConfigFile.new()
	partial_cfg.set_value("audio", "master_volume_db", -5.0)
	_check(partial_cfg.save(TEST_SETTINGS_PATH) == OK, "Partial desktop settings fixture created.")
	StreetSettings.vsync_enabled = false
	StreetSettings.lighting_preset = 2
	StreetSettings.load_from_path(TEST_SETTINGS_PATH, true)
	_check(StreetSettings.vsync_enabled, "Desktop missing vsync key falls back to enabled default (W2.8).")
	_check(StreetSettings.lighting_preset == 1, "Desktop missing lighting_preset key falls back to Golden Dusk (1) default (J1-A).")

	# Legacy pre-J1-A ConfigFile (saved lighting_preset=0 without lighting_default_version) migrates to Golden Dusk
	# while preserving all other user preferences and without deleting the file.
	var legacy_cfg := ConfigFile.new()
	legacy_cfg.set_value("audio", "master_volume_db", -7.0)
	legacy_cfg.set_value("controls", "mouse_sens_scale", 1.3)
	legacy_cfg.set_value("controls", "horn_joy_button", 3)
	legacy_cfg.set_value("display", "fullscreen", false)
	legacy_cfg.set_value("display", "vsync", false)
	legacy_cfg.set_value("world", "lighting_preset", 0)
	_check(legacy_cfg.save(TEST_SETTINGS_PATH) == OK, "Legacy pre-J1-A desktop settings fixture created.")
	StreetSettings.reset_to_defaults()
	StreetSettings.load_from_path(TEST_SETTINGS_PATH, true)
	_check(StreetSettings.lighting_preset == 1, "Legacy pre-J1-A DAY preference migrates to Golden Dusk (1) on load.")
	_check(is_equal_approx(StreetSettings.master_volume_db, -7.0), "Legacy migration preserves master_volume_db.")
	_check(is_equal_approx(StreetSettings.mouse_sens_scale, 1.3), "Legacy migration preserves mouse_sens_scale.")
	_check(StreetSettings.horn_joy_button == 3 and not StreetSettings.vsync_enabled, "Legacy migration preserves horn binding and VSync preference.")
	_check(FileAccess.file_exists(TEST_SETTINGS_PATH), "Legacy migration does not delete settings file.")

	# Manual desktop override (vsync=false) persists across reset + reload.
	StreetSettings.master_volume_db = -14.5
	StreetSettings.mouse_sens_scale = 1.35
	StreetSettings.fullscreen_enabled = true
	StreetSettings.vsync_enabled = false
	StreetSettings.lighting_preset = 0
	StreetSettings.save_to_path(TEST_SETTINGS_PATH, true)
	_check(FileAccess.file_exists(TEST_SETTINGS_PATH), "Desktop save_to_path() still writes ConfigFile.")

	StreetSettings.reset_to_defaults()
	_check(StreetSettings.vsync_enabled, "Desktop reset_to_defaults() restores VSync enabled default.")
	StreetSettings.load_from_path(TEST_SETTINGS_PATH, true)
	_check(is_equal_approx(StreetSettings.master_volume_db, -14.5), "Desktop loads persisted volume.")
	_check(is_equal_approx(StreetSettings.mouse_sens_scale, 1.35), "Desktop loads persisted sensitivity.")
	_check(StreetSettings.fullscreen_enabled and not StreetSettings.vsync_enabled, "Desktop loads persisted fullscreen and manual VSync override (off).")
	_check(StreetSettings.lighting_preset == 0, "Desktop loads persisted lighting preset.")

	_cleanup_temp_file()
	StreetSettings.set_web_platform_override(-1)


func _test_web_and_desktop_menu_ui_guards_and_focus(root: Window) -> void:
	# 1. Web MainMenu hides QuitButton & VSync row, excludes QuitButton from focus chain.
	StreetSettings.set_web_platform_override(1)
	StreetSettings.reset_to_defaults()
	var web_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(web_main)
	await root.get_tree().process_frame
	var web_menu := web_main._active_child as Control
	_check(web_menu != null and not web_menu.quit_btn.visible, "Web MainMenu hides QuitButton.")
	_check(not (web_menu.vsync_option.get_parent() as Control).visible, "Web MainMenu hides VSync row.")
	_check(web_menu.controls_btn.focus_neighbor_bottom.is_empty(), "Web MainMenu controls_btn does not point focus to hidden QuitButton.")
	_check(web_menu.quit_btn.focus_neighbor_top.is_empty(), "Hidden Web QuitButton clears focus_neighbor_top.")
	_check(web_menu.play_btn.get_node_or_null(web_menu.play_btn.focus_neighbor_bottom) == web_menu.quick_continue_btn, "Web MainMenu PLAY -> QUICK DRIVE focus intact.")
	_check(web_menu.settings_btn.get_node_or_null(web_menu.settings_btn.focus_neighbor_bottom) == web_menu.controls_btn, "Web MainMenu SETTINGS -> CONTROLS focus intact.")

	# Calling _on_quit_requested() on Web never quits SceneTree.
	web_main._on_quit_requested()
	_check(is_instance_valid(web_main) and web_main.current_state == web_main.AppState.MAIN_MENU, "Web _on_quit_requested() stays safely on Main Menu without terminating.")

	web_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame

	# 2. Desktop MainMenu keeps QuitButton, VSync row, and full focus chain intact.
	StreetSettings.set_web_platform_override(0)
	StreetSettings.reset_to_defaults()
	var desk_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(desk_main)
	await root.get_tree().process_frame
	var desk_menu := desk_main._active_child as Control
	_check(desk_menu != null and desk_menu.quit_btn.visible, "Desktop MainMenu keeps QuitButton visible.")
	_check((desk_menu.vsync_option.get_parent() as Control).visible, "Desktop MainMenu keeps VSync row visible.")
	_check(desk_menu.controls_btn.get_node_or_null(desk_menu.controls_btn.focus_neighbor_bottom) == desk_menu.quit_btn, "Desktop MainMenu keeps CONTROLS -> QUIT focus chain.")

	desk_main.free()
	root.get_tree().paused = false
	StreetSettings.set_web_platform_override(-1)
	await root.get_tree().process_frame


func _test_web_quit_guard_and_focus_loss_safety(root: Window) -> void:
	StreetSettings.set_web_platform_override(1)
	StreetSettings.reset_to_defaults()
	PlayerProfileScript.reset_to_defaults()

	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame
	game_main.enter_street_city("hub")
	for _i in range(5):
		await root.get_tree().process_frame

	var world: Node = game_main._active_child
	var pm: Node = world.get("pause_menu")
	_check(pm != null and not pm.quit_btn.visible, "Web PauseMenu hides QuitBtn at runtime without editing protected .tscn.")
	_check(pm != null and not (pm.vsync_option.get_parent() as Control).visible, "Web PauseMenu hides VSync row at runtime without editing protected .tscn.")

	# Focus loss releases virtual controls, stops horn, and pauses active gameplay safely.
	StreetInput.connect_virtual_source("touch", "TestTouch")
	StreetInput.set_virtual_input("touch", {"accel": 1.0, "steer": 0.6, "handbrake": true, "horn": true})
	if world.vehicle != null and world.vehicle.horn_node != null:
		world.vehicle.horn_node._is_honking = true
	_check(is_equal_approx(StreetInput.get_vehicle_throttle(), 1.0), "Virtual throttle active before focus loss.")
	world.handle_focus_lost(true)
	_check(is_equal_approx(StreetInput.get_vehicle_throttle(), 0.0), "Focus loss releases virtual throttle.")
	_check(is_equal_approx(StreetInput.get_vehicle_steer(), 0.0), "Focus loss releases virtual steering.")
	_check(not StreetInput.is_handbrake_pressed(), "Focus loss releases virtual handbrake.")
	_check(not StreetInput.is_horn_pressed(), "Focus loss releases virtual horn.")
	if world.vehicle != null and world.vehicle.horn_node != null:
		_check(not world.vehicle.horn_node._is_honking, "Focus loss stops active vehicle horn state.")
	_check(pm.is_open and root.get_tree().paused, "Focus loss safely opens Pause Menu during active gameplay.")

	# Repeated focus loss does not duplicate or break Pause Menu state.
	world.handle_focus_lost(true)
	_check(pm.is_open and root.get_tree().paused, "Repeated focus loss keeps Pause Menu open cleanly.")
	pm.close_pause()
	await root.get_tree().process_frame

	# Focus loss while Garage / WorldMap / EventPanel is active does NOT open Pause Menu.
	world.set("_garage_open", true)
	world.handle_focus_lost(true)
	_check(not pm.is_open, "Focus loss does not open Pause Menu when Garage overlay is active.")
	world.set("_garage_open", false)

	world.set("_event_panel_open", true)
	world.handle_focus_lost(true)
	_check(not pm.is_open, "Focus loss does not open Pause Menu when EventPanel is active.")
	world.set("_event_panel_open", false)

	# Focus loss while WorldMap is open does not open Pause Menu on top.
	world.world_map.open_map()
	world.handle_focus_lost(true)
	_check(not pm.is_open and world.world_map.is_open, "Focus loss does not stack Pause Menu over open World Map.")
	world.world_map.close_map()
	await root.get_tree().process_frame

	# Emitting pause_menu.quit_requested on Web returns safely to Main Menu instead of quitting.
	pm.quit_requested.emit()
	await root.get_tree().process_frame
	_check(is_instance_valid(game_main) and game_main.current_state == game_main.AppState.MAIN_MENU, "Web PauseMenu quit_requested returns safely to Main Menu.")

	StreetInput.clear_all_virtual_sources()
	game_main.free()
	root.get_tree().paused = false
	StreetSettings.set_web_platform_override(-1)
	await root.get_tree().process_frame


func _test_w28_chase_orbit_reset_and_pause_vsync(root: Window) -> void:
	StreetSettings.set_web_platform_override(0)
	StreetSettings.reset_to_defaults()
	PlayerProfileScript.reset_to_defaults()

	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame
	game_main.enter_street_city("hub")
	for _i in range(5):
		await root.get_tree().process_frame

	var world: Node = game_main._active_child
	var pm: Node = world.get("pause_menu")
	var veh: StreetVehicle = world.get("vehicle") as StreetVehicle
	_check(pm != null and veh != null, "W2.8 mounted main city with pause menu and player vehicle.")
	if pm != null:
		pm.open_pause()
		_check(pm.vsync_option.selected == 1, "Pause menu displays VSync On by default on desktop (W2.8).")
		pm.close_pause()
		await root.get_tree().process_frame
		# Toggle desktop VSync manually off via setting + sync check.
		StreetSettings.vsync_enabled = false
		pm.open_pause()
		_check(pm.vsync_option.selected == 0, "Pause menu reflects manual VSync Off override on desktop (W2.8).")
		pm.close_pause()
		StreetSettings.vsync_enabled = true
		await root.get_tree().process_frame

	if veh != null:
		# Inject stale orbit/pitch/spring state and confirm reset_motion_and_camera_at clears all of it.
		veh._orbit_yaw_offset = 1.25
		veh._orbit_pitch = -0.52
		veh._mouse_look_idle_time = 0.1
		veh._current_spring_len = 2.1
		if veh.cam_spring:
			veh.cam_spring.spring_length = 2.1
		if veh.cam_pivot:
			veh.cam_pivot.rotation = Vector3(-0.52, 1.25, 0.0)
		var target_xf := Transform3D(Basis(Vector3.UP, 0.75), veh.global_position)
		veh.reset_motion_and_camera_at(target_xf)
		_check(is_equal_approx(veh._orbit_yaw_offset, 0.0), "reset_motion_and_camera_at clears stale _orbit_yaw_offset.")
		_check(is_equal_approx(veh._orbit_pitch, -0.18), "reset_motion_and_camera_at resets stale _orbit_pitch.")
		_check(veh._mouse_look_idle_time >= 90.0, "reset_motion_and_camera_at resets _mouse_look_idle_time.")
		_check(is_equal_approx(veh._current_spring_len, StreetVehicle.BASE_SPRING_LENGTH), "reset_motion_and_camera_at restores spring length.")
		if veh.cam_pivot:
			_check(is_equal_approx(veh.cam_pivot.rotation.x, -0.18) and is_equal_approx(veh.cam_pivot.rotation.y, 0.0), "reset_motion_and_camera_at aligns cam_pivot immediately.")

		# Verify direct reset_chase_orbit() clears stale state on re-entry as well.
		veh._orbit_yaw_offset = -0.9
		veh._orbit_pitch = -0.45
		veh.reset_chase_orbit()
		_check(is_equal_approx(veh._orbit_yaw_offset, 0.0) and is_equal_approx(veh._orbit_pitch, -0.18), "reset_chase_orbit clears stale yaw/pitch.")
		_check(is_equal_approx(veh._chase_world_yaw, veh.rotation.y) and is_equal_approx(veh._prev_car_yaw, veh.rotation.y), "reset_chase_orbit aligns chase yaw with vehicle heading.")

	game_main.free()
	root.get_tree().paused = false
	StreetSettings.set_web_platform_override(-1)
	await root.get_tree().process_frame


func _test_streaming_threaded_loading_policy() -> void:
	var s_web := StreetCityStreamerBase.new()
	StreetSettings.set_web_platform_override(1)
	s_web.apply_platform_streaming_policy()
	_check(not s_web.enable_threaded_loading, "Web streaming policy disables enable_threaded_loading.")
	s_web.free()

	var s_desk := StreetCityStreamerBase.new()
	StreetSettings.set_web_platform_override(0)
	s_desk.apply_platform_streaming_policy()
	_check(s_desk.enable_threaded_loading, "Desktop streaming policy keeps enable_threaded_loading enabled.")
	s_desk.free()

	StreetSettings.set_web_platform_override(-1)
