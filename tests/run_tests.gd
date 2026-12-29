## Headless SceneTree test runner for THE JOY OF RACING.
## Usage: godot --headless --path . --script res://tests/run_tests.gd
extends SceneTree

const TestPlayerProfile := preload("res://tests/test_player_profile.gd")
const TestVehicleSpawner := preload("res://tests/test_vehicle_spawner.gd")
const TestCityVehicleH2D2 := preload("res://tests/test_city_vehicle_integration.gd")
const TestShowroomGarageH2D3 := preload("res://tests/test_showroom_garage_overlay.gd")
const TestRaceNavigationH4Nav := preload("res://tests/test_race_navigation.gd")
const TestStreetInputH4 := preload("res://tests/test_street_input.gd")
const TestWorldRegionRegistryH3 := preload("res://tests/test_world_region_registry.gd")
const TestWorldStreamingH3 := preload("res://tests/test_world_streaming_h3.gd")
const TestMultiAIRacingH4 := preload("res://tests/test_multi_ai_racing_h4.gd")
const TestHighwayCircuitH4 := preload("res://tests/test_highway_circuit_h4.gd")
const TestTrafficH5 := preload("res://tests/test_traffic_h5.gd")
const TestH6DrivingSkills := preload("res://tests/test_h6_gameplay_improvements.gd")
const TestH62RaceCollisions := preload("res://tests/test_h62_race_collisions.gd")
const TestRaceEventRegH7 := preload("res://tests/test_race_event_registration_h7.gd")
const TestH8ALaunchArch := preload("res://tests/test_h8a_launch_architecture.gd")
const TestH8BMenuModeSelect := preload("res://tests/test_h8b_main_menu_mode_select.gd")
const TestH8CWorldSelectQC := preload("res://tests/test_h8c_world_select_quick_continue.gd")
const TestW1SessionOnly := preload("res://tests/test_w1_session_only_profile.gd")
const TestW2WebGuards := preload("res://tests/test_w2_web_guards.gd")
# Note: H9-A disk-save suite (tests/test_h9a_save_system_v2.gd) is preserved separately on disk
# and excluded from the unsaved W1 session-only runtime suite. Run core SaveSystemV2 tests via:
# godot --headless --path . --script res://tests/run_h9a_disk_save_tests.gd


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	await process_frame
	var suites := [
		TestPlayerProfile.new(),
		TestVehicleSpawner.new(),
		TestCityVehicleH2D2.new(),
		TestShowroomGarageH2D3.new(),
		TestRaceNavigationH4Nav.new(),
		TestStreetInputH4.new(),
		TestWorldRegionRegistryH3.new(),
		TestWorldStreamingH3.new(),
		TestMultiAIRacingH4.new(),
		TestHighwayCircuitH4.new(),
		TestTrafficH5.new(),
		TestH6DrivingSkills.new(),
		TestH62RaceCollisions.new(),
		TestRaceEventRegH7.new(),
		TestH8ALaunchArch.new(),
		TestH8BMenuModeSelect.new(),
		TestH8CWorldSelectQC.new(),
		TestW1SessionOnly.new(),
		TestW2WebGuards.new(),
	]

	var total_passed := 0
	var total_failed := 0

	for suite in suites:
		var result: Dictionary = await suite.run(root)
		var s_name := String(result.get("suite", "Unknown"))
		var s_pass := int(result.get("passed", 0))
		var s_fail := int(result.get("failed", 0))
		total_passed += s_pass
		total_failed += s_fail
		print("[TEST] %-18s  passed=%d  failed=%d" % [s_name, s_pass, s_fail])
		for err in result.get("errors", []):
			printerr("  [FAIL] [%s] %s" % [s_name, String(err)])

	print("[TEST] TOTAL: passed=%d  failed=%d" % [total_passed, total_failed])
	quit(0 if total_failed == 0 else 1)
