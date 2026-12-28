## H8-B Main Menu Cleanup & Mode Select regression suite.
## Covers Main Menu navigation & branding cleanup, Mode Select 4 categories,
## honest World Select pending notice, Back/ESC navigation, Quick Continue fallback,
## Garage/Settings/Controls/Quit wiring, duplicate-instance guard, and keyboard focus chain.
extends RefCounted

const GAME_MAIN_SCENE := preload("res://game/core/main.tscn")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")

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

	await _test_main_menu_and_mode_select(root)
	await _test_quick_continue_and_garage(root)

	PlayerProfileScript.reset_to_defaults()
	return {
		"suite": "H8BMenuModeSelect",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _test_main_menu_and_mode_select(root: Window) -> void:
	PlayerProfileScript.reset_to_defaults()
	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame
	await root.get_tree().process_frame

	# 1. Main Menu opens cleanly with cleaned motorsport branding
	_check(game_main.current_state == game_main.AppState.MAIN_MENU, "Initial state must be MAIN_MENU")
	var menu := game_main._active_child as Control
	_check(menu != null and is_instance_valid(menu), "MainMenu must mount inside SceneHost")
	var eyebrow := menu.get_node_or_null("SafeMargin/LayoutSplit/LeftPane/Margin/VBox/Eyebrow") as Label
	_check(eyebrow != null and not eyebrow.text.to_upper().contains("COMBAT"), "MainMenu eyebrow must not contain GROUNDED COMBAT")
	_check(menu.play_btn != null and menu.play_btn.text == "PLAY", "PLAY button present")
	_check(menu.quick_continue_btn != null and menu.quick_continue_btn.text == "QUICK DRIVE", "QUICK DRIVE button present")
	_check(menu.garage_btn != null and menu.garage_btn.text == "GARAGE", "GARAGE button present")
	_check(menu.settings_btn != null and menu.settings_btn.text == "SETTINGS", "SETTINGS button present")
	_check(menu.controls_btn != null and menu.controls_btn.text == "CONTROLS", "CONTROLS button present")
	_check(menu.quit_btn != null and menu.quit_btn.text == "QUIT", "QUIT button present")
	_check(menu.get_node_or_null("SafeMargin/LayoutSplit/LeftPane/Margin/VBox/DistrictRow") == null, "Legacy Downtown District dropdown removed from MainMenu")
	_check(String(menu.quick_continue_status_lbl.text).to_lower().contains("not saved between visits"), "Quick Drive displays unsaved-session status on fresh session")

	# 8. Settings & Controls overlays + ESC close + focus restore
	menu._open_settings()
	await root.get_tree().process_frame
	_check(menu.overlay_center.visible and menu.settings_panel.visible and not menu.controls_panel.visible, "Settings overlay opens cleanly")
	var ev_esc := InputEventAction.new()
	ev_esc.action = "ui_cancel"
	ev_esc.pressed = true
	menu._unhandled_input(ev_esc)
	await root.get_tree().process_frame
	_check(not menu.overlay_center.visible and not menu.settings_panel.visible, "ESC closes Settings overlay")

	menu._open_controls()
	await root.get_tree().process_frame
	_check(menu.overlay_center.visible and menu.controls_panel.visible and not menu.settings_panel.visible, "Controls overlay opens cleanly")
	menu._close_overlays()
	await root.get_tree().process_frame
	_check(not menu.overlay_center.visible and not menu.controls_panel.visible, "Controls close button closes overlay")

	# 9. Quit signal wiring verified (temporarily disconnect to avoid exiting the test runner)
	_check(menu.quit_requested.is_connected(game_main._on_quit_requested), "GameMain connects quit_requested to _on_quit_requested")
	menu.quit_requested.disconnect(game_main._on_quit_requested)
	var quit_emitted := [false]
	var quit_cb := func(): quit_emitted[0] = true
	menu.quit_requested.connect(quit_cb)
	menu.quit_btn.pressed.emit()
	_check(bool(quit_emitted[0]), "Quit button emits quit_requested")
	menu.quit_requested.disconnect(quit_cb)
	menu.quit_requested.connect(game_main._on_quit_requested)

	# 10. Keyboard focus chain wired cleanly on Main Menu
	_check(not menu.play_btn.focus_neighbor_bottom.is_empty(), "PLAY button has keyboard focus_neighbor_bottom")
	_check(menu.play_btn.get_node_or_null(menu.play_btn.focus_neighbor_bottom) == menu.quick_continue_btn, "PLAY -> QUICK CONTINUE focus neighbor")
	_check(menu.quick_continue_btn.get_node_or_null(menu.quick_continue_btn.focus_neighbor_bottom) == menu.garage_btn, "QUICK CONTINUE -> GARAGE focus neighbor")
	_check(menu.controls_btn.get_node_or_null(menu.controls_btn.focus_neighbor_bottom) == menu.quit_btn, "CONTROLS -> QUIT focus neighbor")

	# 2. PLAY opens Mode Select (and prevents duplicate instances)
	menu.play_btn.pressed.emit()
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MODE_SELECT, "PLAY transitions GameMain to MODE_SELECT")
	var mode_screen := game_main._active_child as Control
	_check(mode_screen != null and mode_screen.has_method("get_mode_ids"), "ModeSelectScreen mounts in SceneHost")
	_check(game_main.scene_host.get_child_count() == 1, "No duplicate screen instances in SceneHost")
	_check(bool(game_main.show_mode_select()) and game_main._active_child == mode_screen, "Repeated show_mode_select() reuses active ModeSelectScreen")

	# 3. All four mode categories present
	var expected_modes: Array[String] = ["city_free_roam", "city_street_racing", "gp_motorsport", "explore_regions"]
	var actual_modes: Array = mode_screen.get_mode_ids()
	_check(actual_modes == expected_modes, "ModeSelect exposes exact 4 mode categories (got %s)" % str(actual_modes))
	var first_btn: Button = mode_screen.get_mode_button("city_free_roam")
	_check(first_btn != null and not first_btn.focus_neighbor_right.is_empty() and not first_btn.focus_neighbor_bottom.is_empty(), "ModeSelect cards expose keyboard/gamepad 2D focus neighbors")

	# 4. Selecting each category transitions cleanly to World Select (H8-C) without duplicates
	for mid in expected_modes:
		game_main.show_mode_select()
		await root.get_tree().process_frame
		mode_screen = game_main._active_child as Control
		var mbtn: Button = mode_screen.get_mode_button(mid)
		_check(mbtn != null, "Button exists for mode '%s'" % mid)
		mbtn.pressed.emit()
		await root.get_tree().process_frame
		_check(game_main.get_selected_mode_category() == mid, "Selecting '%s' passes category to GameMain.show_world_select()" % mid)
		_check(game_main.current_state == game_main.AppState.WORLD_SELECT, "Selecting '%s' enters WORLD_SELECT (H8-C)" % mid)
		_check(game_main.scene_host.get_child_count() == 1, "Single active child after entering WORLD_SELECT for '%s'" % mid)

	# 5. Back / ESC navigation returns World Select -> Mode Select -> Main Menu cleanly
	var ws_ctrl := game_main._active_child as Control
	var esc_ws := InputEventAction.new()
	esc_ws.action = "ui_cancel"
	esc_ws.pressed = true
	ws_ctrl._unhandled_input(esc_ws)
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MODE_SELECT, "ESC on WorldSelect returns to MODE_SELECT")
	mode_screen = game_main._active_child as Control
	var esc_mode := InputEventAction.new()
	esc_mode.action = "ui_cancel"
	esc_mode.pressed = true
	mode_screen._unhandled_input(esc_mode)
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MAIN_MENU, "ESC on ModeSelect returns to MAIN_MENU")
	_check(game_main.scene_host.get_child_count() == 1, "Single active child after returning to MAIN_MENU")

	# Back button click also returns to Main Menu
	game_main.show_mode_select()
	await root.get_tree().process_frame
	var ms2 := game_main._active_child as Control
	ms2.get_back_button().pressed.emit()
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MAIN_MENU, "Back button on ModeSelect returns to MAIN_MENU")

	game_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame


func _test_quick_continue_and_garage(root: Window) -> void:
	PlayerProfileScript.reset_to_defaults()
	var game_main := GAME_MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame

	# 7. Garage navigation remains functional & returns to Main Menu
	var menu := game_main._active_child as Control
	menu.garage_btn.pressed.emit()
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.GARAGE, "GARAGE button opens GarageScreen")
	var garage := game_main._active_child as Control
	_check(garage != null and garage.has_signal("back_requested"), "GarageScreen mounted cleanly")
	garage.back_requested.emit()
	await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.MAIN_MENU, "Garage Back returns to MAIN_MENU")

	# 6. Quick Continue handles missing/invalid sessions safely (Downtown Hub Free Roam fallback)
	PlayerProfileScript.set_last_session("invalid_future_region", "missing_spawn", false, "gp_international")
	menu = game_main._active_child as Control
	menu.quick_continue_btn.pressed.emit()
	for _i in range(5):
		await root.get_tree().process_frame
	_check(game_main.current_state == game_main.AppState.STREET_CITY, "Quick Continue enters StreetCityWorld")
	var world: Node = game_main._active_child
	_check(world != null and (world.get("race_manager") as RaceManagerScript).state == RaceManagerScript.RaceState.IDLE, "Quick Continue stays IDLE (never starts a race)")
	_check(world.get_active_region_id() == "downtown", "Quick Continue invalid region falls back safely to downtown")

	game_main.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame
