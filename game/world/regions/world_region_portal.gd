## Typed inter-region road portal descriptor for H3 WorldRegionDefinition.
class_name WorldRegionPortal
extends Resource

@export var portal_id: String = ""
@export var target_region_id: String = ""
@export var target_portal_id: String = ""
@export var world_pos: Vector3 = Vector3.ZERO
@export var yaw: float = 0.0
@export var road_width: float = 12.0
@export var corridor_name: String = ""


func get_validation_errors() -> Array[String]:
	var errs: Array[String] = []
	if portal_id.strip_edges().is_empty():
		errs.append("Portal missing required portal_id.")
	if target_region_id.strip_edges().is_empty():
		errs.append("Portal '%s' missing target_region_id." % portal_id)
	if road_width <= 0.0:
		errs.append("Portal '%s' road_width must be positive." % portal_id)
	if not is_finite(world_pos.x) or not is_finite(world_pos.y) or not is_finite(world_pos.z):
		errs.append("Portal '%s' world_pos must be finite." % portal_id)
	if not is_finite(yaw):
		errs.append("Portal '%s' yaw must be finite." % portal_id)
	return errs


func is_valid() -> bool:
	return get_validation_errors().is_empty()
