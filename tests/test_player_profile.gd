## Automated unit & regression tests for PlayerProfile (Session-Only W1 runtime).
extends RefCounted

const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")

const TEST_PROFILE_PATH := "user://test_h2d1_player_profile.cfg"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(_root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_cleanup_temp_file()
	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()

	_test_ensure_loaded_once_and_no_disk_io()
	_test_session_shim_preserves_in_memory_profile()
	_test_invalid_selected_id_sanitized()
	_test_unowned_vehicle_rejected()
	_test_valid_owned_vehicle_preserved()
	_test_missing_catalog_definitions_fallback_safely()
	_test_existing_session_data_not_reset()

	_cleanup_temp_file()
	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()

	return {
		"suite": "PlayerProfile",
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
	var abs_path := ProjectSettings.globalize_path(TEST_PROFILE_PATH)
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(abs_path)


func _test_ensure_loaded_once_and_no_disk_io() -> void:
	_check(PlayerProfileScript.is_automated_cli(), "Expected is_automated_cli() == true under --script.")
	_check(not PlayerProfileScript.is_persistence_enabled(), "Session-only runtime disables persistence.")

	PlayerProfileScript._loaded = false
	PlayerProfileScript.selected_vehicle_id = "agni_track_rs"
	var first_load := PlayerProfileScript.ensure_loaded()
	_check(first_load, "First ensure_loaded() should initialize in-memory defaults and return true.")
	_check(PlayerProfileScript._loaded, "ensure_loaded() should mark _loaded = true.")
	_check(PlayerProfileScript.selected_vehicle_id == VehicleCatalogScript.DEFAULT_VEHICLE_ID, "Fresh load should reset to default vehicle.")
	_check(PlayerProfileScript.save_profile(), "Session-only save_profile() updates/sanitizes memory cleanly without disk IO.")

	var sel_ok := PlayerProfileScript.select_vehicle("agni_track_rs")
	_check(sel_ok, "select_vehicle('agni_track_rs') should succeed for owned starter vehicle.")
	var custom_col := Color(0.22, 0.77, 0.91, 1.0)
	_check(PlayerProfileScript.set_vehicle_paint("agni_track_rs", custom_col), "set_vehicle_paint() should succeed.")

	for _i in range(3):
		var repeat_res := PlayerProfileScript.ensure_loaded()
		_check(repeat_res, "Repeated ensure_loaded() should return true.")
	_check(PlayerProfileScript.selected_vehicle_id == "agni_track_rs", "Repeated ensure_loaded() must not overwrite in-memory selected_vehicle_id.")
	_check(PlayerProfileScript.get_vehicle_paint("agni_track_rs").is_equal_approx(custom_col), "Repeated ensure_loaded() must not overwrite in-memory custom paint.")


func _test_session_shim_preserves_in_memory_profile() -> void:
	_cleanup_temp_file()
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("nayagarh_gt_coupe")
	var col := Color(0.85, 0.55, 0.15, 1.0)
	PlayerProfileScript.set_vehicle_paint("nayagarh_gt_coupe", col)
	_check(not PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true), "save_to_path() must not write to disk in session-only mode.")
	_check(not FileAccess.file_exists(TEST_PROFILE_PATH), "No profile file may be created on disk.")
	_check(not PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true), "load_from_path() must not read from disk in session-only mode.")
	_check(PlayerProfileScript.ensure_loaded(), "ensure_loaded() should return true.")
	_check(PlayerProfileScript.selected_vehicle_id == "nayagarh_gt_coupe", "Session shim preserves selected vehicle in memory.")
	_check(PlayerProfileScript.get_vehicle_paint("nayagarh_gt_coupe").is_equal_approx(col), "Session shim preserves custom paint in memory.")


func _test_invalid_selected_id_sanitized() -> void:
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.selected_vehicle_id = "  nonexistent_car  "
	var vdef := PlayerProfileScript.get_selected_definition()
	_check(vdef != null, "get_selected_definition() must not return null for invalid ID.")
	_check(vdef.vehicle_id == VehicleCatalogScript.DEFAULT_VEHICLE_ID, "Invalid ID should sanitize to default vehicle.")
	_check(PlayerProfileScript.selected_vehicle_id == VehicleCatalogScript.DEFAULT_VEHICLE_ID, "selected_vehicle_id should be sanitized in-place.")

	PlayerProfileScript.selected_vehicle_id = "  nayagarh_gt_coupe  "
	vdef = PlayerProfileScript.get_selected_definition()
	_check(vdef != null and vdef.vehicle_id == "nayagarh_gt_coupe", "Whitespace-padded valid owned ID should resolve cleanly.")
	_check(PlayerProfileScript.selected_vehicle_id == "nayagarh_gt_coupe", "Whitespace should be trimmed on selected_vehicle_id.")

	PlayerProfileScript.selected_vehicle_id = "corrupt_id_999"
	PlayerProfileScript.save_profile()
	_check(PlayerProfileScript.selected_vehicle_id == VehicleCatalogScript.DEFAULT_VEHICLE_ID, "Invalid ID must sanitize back to default.")


func _test_unowned_vehicle_rejected() -> void:
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.owned_vehicle_ids = ["vikas_street_sedan"]
	PlayerProfileScript.selected_vehicle_id = "agni_track_rs"
	PlayerProfileScript.save_profile()
	var expected_owned: Array[String] = ["vikas_street_sedan"]
	_check(PlayerProfileScript.owned_vehicle_ids == expected_owned, "Owned list should contain only vikas_street_sedan.")
	_check(PlayerProfileScript.selected_vehicle_id == "vikas_street_sedan", "Unowned selected_vehicle_id must fall back to default.")

	_check(not PlayerProfileScript.select_vehicle("agni_track_rs"), "select_vehicle() must reject unowned vehicle.")
	_check(PlayerProfileScript.selected_vehicle_id == "vikas_street_sedan", "Rejected select_vehicle() must not change selection.")

	PlayerProfileScript.selected_vehicle_id = "agni_track_rs"
	var vdef := PlayerProfileScript.get_selected_definition()
	_check(vdef != null and vdef.vehicle_id == "vikas_street_sedan", "get_selected_definition() must reject unowned in-memory selection.")
	_check(PlayerProfileScript.selected_vehicle_id == "vikas_street_sedan", "selected_vehicle_id must sanitize back to owned default.")


func _test_valid_owned_vehicle_preserved() -> void:
	PlayerProfileScript.reset_to_defaults()
	_check(PlayerProfileScript.select_vehicle("agni_track_rs"), "Should select owned agni_track_rs.")
	var vdef := PlayerProfileScript.get_selected_definition()
	_check(vdef != null and vdef.vehicle_id == "agni_track_rs", "Valid owned selection should remain agni_track_rs.")
	_check(PlayerProfileScript.selected_vehicle_id == "agni_track_rs", "selected_vehicle_id should remain agni_track_rs.")


func _test_missing_catalog_definitions_fallback_safely() -> void:
	VehicleCatalogScript.register_definitions([])
	PlayerProfileScript.selected_vehicle_id = "agni_track_rs"
	var vdef := PlayerProfileScript.get_selected_definition()
	_check(vdef != null, "Empty catalog fallback must never return null.")
	_check(vdef.is_valid_definition(), "Empty catalog fallback must return a valid VehicleDefinition.")
	_check(vdef.vehicle_scene != null, "Empty catalog fallback must include a valid vehicle_scene.")

	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()


func _test_existing_session_data_not_reset() -> void:
	PlayerProfileScript.reset_to_defaults()
	var custom_col := Color(0.15, 0.45, 0.85, 1.0)
	PlayerProfileScript.select_vehicle("nayagarh_gt_coupe")
	PlayerProfileScript.set_vehicle_paint("nayagarh_gt_coupe", custom_col)

	_check(PlayerProfileScript.ensure_loaded(), "ensure_loaded() must not reset active session state.")
	var vdef := PlayerProfileScript.get_selected_definition()
	_check(vdef != null and vdef.vehicle_id == "nayagarh_gt_coupe", "Active selected vehicle must be preserved.")
	_check(PlayerProfileScript.owned_vehicle_ids.size() == 3, "Starter owned roster size must be preserved.")
	_check(PlayerProfileScript.get_vehicle_paint("nayagarh_gt_coupe").is_equal_approx(custom_col), "Active custom paint must be preserved.")
