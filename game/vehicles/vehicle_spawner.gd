## Reusable Vehicle Spawner helper for THE JOY OF RACING.
## Validates VehicleDefinition and PackedScene, instantiates StreetVehicle safely,
## applies definition + optional custom paint before SceneTree insertion, and reports explicit failures.
class_name VehicleSpawner
extends RefCounted


static func spawn_vehicle(
	definition: VehicleDefinition,
	custom_paint: Variant = null,
	showcase_mode: bool = false
) -> Dictionary:
	if definition == null:
		return _fail("VehicleDefinition is null.")

	var check := definition.validate()
	if not bool(check.get("valid", false)):
		var errs := ", ".join(PackedStringArray(check.get("errors", [])))
		return _fail("Invalid VehicleDefinition '%s': %s" % [definition.vehicle_id, errs])

	var packed := definition.vehicle_scene
	if packed == null or not packed.can_instantiate():
		return _fail("Missing or uninstantiable vehicle_scene for '%s'." % definition.vehicle_id)

	var inst := packed.instantiate()
	if inst == null:
		return _fail("PackedScene.instantiate() returned null for '%s'." % definition.vehicle_id)

	if not (inst is StreetVehicle):
		_free_node_safe(inst)
		return _fail("Instantiated scene root is not a StreetVehicle for '%s'." % definition.vehicle_id)

	var car := inst as StreetVehicle
	if showcase_mode:
		car.set_showcase_mode(true)

	if not car.apply_vehicle_definition(definition, true):
		_free_node_safe(car)
		return _fail("StreetVehicle.apply_vehicle_definition() failed for '%s'." % definition.vehicle_id)

	if custom_paint is Color:
		var paint := custom_paint as Color
		if paint.r >= 0.0 and paint.g >= 0.0 and paint.b >= 0.0:
			car.apply_paint_color(paint)

	return {
		"ok": true,
		"vehicle": car,
		"error": "",
	}


static func _fail(reason: String) -> Dictionary:
	push_warning("[VehicleSpawner] " + reason)
	return {
		"ok": false,
		"vehicle": null,
		"error": reason,
	}


static func _free_node_safe(node: Node) -> void:
	if not node or not is_instance_valid(node):
		return
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.free()
