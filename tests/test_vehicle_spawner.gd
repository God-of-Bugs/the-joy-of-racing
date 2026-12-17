## Automated unit & regression tests for VehicleSpawner (Phase H2-D.1).
extends RefCounted

const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const VehicleDefScript := preload("res://game/vehicles/vehicle_definition.gd")
const VehicleSpawnerScript := preload("res://game/vehicles/vehicle_spawner.gd")

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	VehicleCatalogScript.reset_to_default_catalog()

	_test_spawns_all_three_vehicles(root)
	_test_custom_paint_without_mutating_shared_resource(root)
	_test_showcase_mode(root)
	_test_rejects_null_and_invalid_definition()
	_test_rejects_missing_and_uninstantiable_scene()
	_test_rejects_incompatible_root_node_type()
	_test_handles_configuration_failure_without_leak()

	return {
		"suite": "VehicleSpawner",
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


func _cleanup_node(node: Node, root: Node) -> void:
	if node and is_instance_valid(node):
		if node.get_parent() == root:
			root.remove_child(node)
		node.free()


func _test_spawns_all_three_vehicles(root: Node) -> void:
	var expected := {
		"vikas_street_sedan": "StreetVehicle",
		"nayagarh_gt_coupe": "SuryaGTCoupe",
		"agni_track_rs": "AgniTrackRS",
	}

	for vid in expected.keys():
		var vdef := VehicleCatalogScript.find_definition(vid)
		_check(vdef != null, "Catalog must contain '%s'." % vid)
		if vdef == null:
			continue

		var res := VehicleSpawnerScript.spawn_vehicle(vdef)
		_check(bool(res.get("ok", false)), "spawn_vehicle('%s') should succeed: %s" % [vid, String(res.get("error", ""))])
		_check(String(res.get("error", "")).is_empty(), "Successful spawn should have empty error string.")

		var car := res.get("vehicle") as StreetVehicle
		_check(car != null, "Spawned vehicle for '%s' must be StreetVehicle." % vid)
		if car == null:
			continue

		_check(car.name == String(expected[vid]), "Spawned scene root name for '%s' should be '%s', got '%s'." % [vid, expected[vid], car.name])
		_check(not car.is_inside_tree(), "spawn_vehicle() must return vehicle before SceneTree insertion.")
		_check(car.vehicle_definition == vdef, "vehicle_definition should be assigned before SceneTree insertion.")
		_check(is_equal_approx(car.max_forward_speed, vdef.max_forward_speed), "max_forward_speed should match definition for '%s'." % vid)
		_check(is_equal_approx(car.accel_rate, vdef.accel_rate), "accel_rate should match definition for '%s'." % vid)
		_check(is_equal_approx(car.lateral_grip, vdef.lateral_grip), "lateral_grip should match definition for '%s'." % vid)
		_check(car.body_paint_color.is_equal_approx(vdef.default_paint_color), "Default paint should match definition for '%s'." % vid)

		root.add_child(car)
		_check(car.is_in_group("vehicle"), "Added vehicle '%s' should join 'vehicle' group." % vid)
		_check(not car.is_showcase_mode(), "Default spawn should not be in showcase mode.")
		_cleanup_node(car, root)


func _test_custom_paint_without_mutating_shared_resource(root: Node) -> void:
	var vdef := VehicleCatalogScript.find_definition("nayagarh_gt_coupe")
	_check(vdef != null, "GT Coupe definition must exist.")
	if vdef == null:
		return

	var orig_color := vdef.default_paint_color
	var custom_paint := Color(0.14, 0.88, 0.42, 1.0)
	var res := VehicleSpawnerScript.spawn_vehicle(vdef, custom_paint)
	_check(bool(res.get("ok", false)), "Custom paint spawn should succeed.")

	var car := res.get("vehicle") as StreetVehicle
	_check(car != null, "Custom paint vehicle should be valid.")
	if car == null:
		return

	_check(car.body_paint_color.is_equal_approx(custom_paint), "body_paint_color should match custom paint.")
	_check(vdef.default_paint_color.is_equal_approx(orig_color), "Shared VehicleDefinition.default_paint_color must not be mutated.")

	root.add_child(car)
	var lower := car.get_node_or_null("ChassisVisual/LowerHull") as MeshInstance3D
	_check(lower != null and lower.material_override is StandardMaterial3D, "LowerHull material_override should be applied in _ready().")
	if lower and lower.material_override is StandardMaterial3D:
		var mat := lower.material_override as StandardMaterial3D
		_check(mat.albedo_color.is_equal_approx(custom_paint), "Applied material albedo should match custom paint.")
	_cleanup_node(car, root)


func _test_showcase_mode(root: Node) -> void:
	var vdef := VehicleCatalogScript.find_definition("agni_track_rs")
	_check(vdef != null, "Track RS definition must exist.")
	if vdef == null:
		return

	var res := VehicleSpawnerScript.spawn_vehicle(vdef, null, true)
	_check(bool(res.get("ok", false)), "Showcase spawn should succeed.")
	var car := res.get("vehicle") as StreetVehicle
	_check(car != null and car.is_showcase_mode(), "Showcase flag should be enabled before entering SceneTree.")
	if car:
		root.add_child(car)
		_check(not car.is_physics_processing(), "Showcase vehicle should disable physics processing.")
		_check(car.door_left != null and car.door_left.prompt_text.is_empty(), "Showcase vehicle should clear door prompts.")
		_cleanup_node(car, root)


func _test_rejects_null_and_invalid_definition() -> void:
	var null_res := VehicleSpawnerScript.spawn_vehicle(null)
	_check(not bool(null_res.get("ok", true)), "Null definition must fail.")
	_check(null_res.get("vehicle") == null, "Null definition must return null vehicle.")
	_check(not String(null_res.get("error", "")).is_empty(), "Null definition must provide error message.")

	var invalid_def := VehicleDefScript.new()
	invalid_def.vehicle_id = ""
	invalid_def.display_name = ""
	invalid_def.max_forward_speed = -5.0
	var inv_res := VehicleSpawnerScript.spawn_vehicle(invalid_def)
	_check(not bool(inv_res.get("ok", true)), "Invalid definition must fail.")
	_check(inv_res.get("vehicle") == null, "Invalid definition must return null vehicle.")
	_check(not String(inv_res.get("error", "")).is_empty(), "Invalid definition must provide error message.")


func _test_rejects_missing_and_uninstantiable_scene() -> void:
	var base_def := VehicleCatalogScript.find_definition("vikas_street_sedan")
	_check(base_def != null, "Base definition must exist.")
	if base_def == null:
		return

	var missing_scene_def := base_def.duplicate() as VehicleDefinition
	missing_scene_def.vehicle_scene = null
	var missing_res := VehicleSpawnerScript.spawn_vehicle(missing_scene_def)
	_check(not bool(missing_res.get("ok", true)), "Missing vehicle_scene must fail.")
	_check(missing_res.get("vehicle") == null, "Missing vehicle_scene must return null vehicle.")

	var empty_packed := PackedScene.new()
	var empty_scene_def := base_def.duplicate() as VehicleDefinition
	empty_scene_def.vehicle_scene = empty_packed
	var empty_res := VehicleSpawnerScript.spawn_vehicle(empty_scene_def)
	_check(not bool(empty_res.get("ok", true)), "Uninstantiable PackedScene must fail.")
	_check(empty_res.get("vehicle") == null, "Uninstantiable PackedScene must return null vehicle.")
	_check(not String(empty_res.get("error", "")).is_empty(), "Uninstantiable PackedScene must provide error message.")


func _test_rejects_incompatible_root_node_type() -> void:
	var base_def := VehicleCatalogScript.find_definition("vikas_street_sedan")
	if base_def == null:
		return

	var wrong_root := Node3D.new()
	wrong_root.name = "WrongNode"
	var packed := PackedScene.new()
	var pack_err := packed.pack(wrong_root)
	wrong_root.free()
	_check(pack_err == OK, "Should pack temporary wrong root PackedScene.")

	var bad_def := base_def.duplicate() as VehicleDefinition
	bad_def.vehicle_scene = packed
	var res := VehicleSpawnerScript.spawn_vehicle(bad_def)
	_check(not bool(res.get("ok", true)), "Incompatible root node type must fail.")
	_check(res.get("vehicle") == null, "Incompatible root node type must return null vehicle.")
	_check("StreetVehicle" in String(res.get("error", "")), "Error should identify incompatible StreetVehicle root type.")


func _test_handles_configuration_failure_without_leak() -> void:
	var base_def := VehicleCatalogScript.find_definition("vikas_street_sedan")
	if base_def == null:
		return

	var script_src := """
extends StreetVehicle

func apply_vehicle_definition(_definition: VehicleDefinition, _apply_default_paint: bool = true) -> bool:
	return false
"""
	var failing_script := GDScript.new()
	failing_script.source_code = script_src
	_check(failing_script.reload() == OK, "Temporary failing StreetVehicle script should compile.")

	var dummy_car := CharacterBody3D.new()
	dummy_car.set_script(failing_script)
	var packed := PackedScene.new()
	var pack_err := packed.pack(dummy_car)
	dummy_car.free()
	_check(pack_err == OK, "Should pack temporary failing StreetVehicle PackedScene.")

	var fail_def := base_def.duplicate() as VehicleDefinition
	fail_def.vehicle_scene = packed
	var res := VehicleSpawnerScript.spawn_vehicle(fail_def)
	_check(not bool(res.get("ok", true)), "Configuration failure must fail.")
	_check(res.get("vehicle") == null, "Configuration failure must return null vehicle.")
	_check("apply_vehicle_definition" in String(res.get("error", "")), "Error should report apply_vehicle_definition failure.")
