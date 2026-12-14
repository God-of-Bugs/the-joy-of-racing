## Explicit Vehicle Definition Catalog & Validator for THE JOY OF RACING.
## Avoids runtime directory scanning; registers verified .tres definitions in deterministic order.
class_name VehicleCatalog
extends RefCounted

const VehicleDefScript := preload("res://game/vehicles/vehicle_definition.gd")

const DEFAULT_VEHICLE_ID := "vikas_street_sedan"

const DEFINITION_PATHS: Array[String] = [
	"res://game/vehicles/definitions/vikas_street_sedan.tres",
	"res://game/vehicles/definitions/nayagarh_gt_coupe.tres",
	"res://game/vehicles/definitions/agni_track_rs.tres",
]

static var _loaded: bool = false
static var _definitions: Array[VehicleDefinition] = []
static var _by_id: Dictionary = {} # String -> VehicleDefinition
static var _validation_errors: Array[String] = []


static func _ensure_loaded() -> void:
	if not _loaded:
		load_default_catalog()


static func load_default_catalog() -> void:
	var loaded_defs: Array[VehicleDefinition] = []
	var load_errors: Array[String] = []
	for path in DEFINITION_PATHS:
		if not ResourceLoader.exists(path):
			load_errors.append("Missing vehicle definition resource: %s" % path)
			continue
		var res := ResourceLoader.load(path)
		if res is VehicleDefinition:
			loaded_defs.append(res as VehicleDefinition)
		else:
			load_errors.append("Invalid resource type at %s (expected VehicleDefinition)." % path)
	register_definitions(loaded_defs, load_errors)


static func register_definitions(defs: Array, initial_errors: Array[String] = []) -> void:
	_definitions.clear()
	_by_id.clear()
	_validation_errors = initial_errors.duplicate()
	_loaded = true

	for item in defs:
		if not (item is VehicleDefinition):
			var type_err := "Ignored non-VehicleDefinition entry in catalog."
			_validation_errors.append(type_err)
			push_warning("[VehicleCatalog] " + type_err)
			continue

		var vdef := item as VehicleDefinition
		var check := vdef.validate()
		if not bool(check["valid"]):
			var errs := ", ".join(PackedStringArray(check["errors"]))
			var msg := "Rejected invalid VehicleDefinition (%s): %s" % [vdef.vehicle_id, errs]
			_validation_errors.append(msg)
			push_warning("[VehicleCatalog] " + msg)
			continue

		var vid := vdef.vehicle_id.strip_edges()
		if _by_id.has(vid):
			var dup_msg := "Duplicate vehicle_id detected and skipped: '%s'" % vid
			_validation_errors.append(dup_msg)
			push_warning("[VehicleCatalog] " + dup_msg)
			continue

		_by_id[vid] = vdef
		_definitions.append(vdef)


static func reset_to_default_catalog() -> void:
	_loaded = false
	load_default_catalog()


static func get_all_definitions() -> Array[VehicleDefinition]:
	_ensure_loaded()
	return _definitions.duplicate()


static func get_vehicle_ids() -> Array[String]:
	_ensure_loaded()
	var ids: Array[String] = []
	for vdef in _definitions:
		ids.append(vdef.vehicle_id)
	return ids


static func has_vehicle(vehicle_id: String) -> bool:
	_ensure_loaded()
	return _by_id.has(vehicle_id.strip_edges())


static func find_definition(vehicle_id: String) -> VehicleDefinition:
	_ensure_loaded()
	return _by_id.get(vehicle_id.strip_edges(), null) as VehicleDefinition


static func get_definition(vehicle_id: String) -> VehicleDefinition:
	_ensure_loaded()
	var found := find_definition(vehicle_id)
	if found != null:
		return found
	return get_default_definition()


static func get_default_definition() -> VehicleDefinition:
	_ensure_loaded()
	if _by_id.has(DEFAULT_VEHICLE_ID):
		return _by_id[DEFAULT_VEHICLE_ID] as VehicleDefinition
	if not _definitions.is_empty():
		return _definitions[0]
	return null


static func get_validation_errors() -> Array[String]:
	_ensure_loaded()
	return _validation_errors.duplicate()
