## Session-Only In-Memory Player Profile (W1: Unsaved Browser Release).
## Holds selected vehicle, starter roster, optional paint overrides, and last safe
## Free Roam session location for the active running session only.
## Performs ZERO persistent disk reads or writes and has NO runtime dependency on SaveSystemV2.
## Resets to clean defaults on every fresh application or browser launch.
class_name PlayerProfile
extends RefCounted

const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")

const PERSISTENCE_ENABLED: bool = false
const DEFAULT_VEHICLE_ID := VehicleCatalogScript.DEFAULT_VEHICLE_ID
const FALLBACK_DEFINITION_PATH := "res://game/vehicles/definitions/vikas_street_sedan.tres"
const FALLBACK_SCENE_PATH := "res://game/vehicles/street_vehicle.tscn"

static var selected_vehicle_id: String = DEFAULT_VEHICLE_ID
static var owned_vehicle_ids: Array[String] = []
static var vehicle_paints: Dictionary = {} # String vehicle_id -> Color
# Session-only Quick Drive return metadata (always resolves to FREE_ROAM).
static var has_saved_session: bool = false
static var last_region_id: String = "downtown"
static var last_spawn_id: String = "hub"
static var last_in_vehicle: bool = false
static var last_event_id: String = "" # Metadata only; never auto-starts a race.

static var _loaded: bool = false


static func is_persistence_enabled() -> bool:
	return PERSISTENCE_ENABLED


static func is_automated_cli() -> bool:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for a in args:
		if a == "--script" or a == "--smoke-test" or a == "--perf-check":
			return true
	return false


static func reset_to_defaults() -> void:
	selected_vehicle_id = DEFAULT_VEHICLE_ID
	owned_vehicle_ids = _build_default_owned_ids()
	if not owned_vehicle_ids.has(selected_vehicle_id):
		selected_vehicle_id = owned_vehicle_ids[0] if not owned_vehicle_ids.is_empty() else DEFAULT_VEHICLE_ID
	vehicle_paints.clear()
	has_saved_session = false
	last_region_id = "downtown"
	last_spawn_id = "hub"
	last_in_vehicle = false
	last_event_id = ""
	_loaded = true


static func _build_default_owned_ids() -> Array[String]:
	var defaults: Array[String] = []
	for vid in VehicleCatalogScript.get_vehicle_ids():
		var vdef := VehicleCatalogScript.find_definition(vid)
		if vdef and vdef.unlocked_by_default and not defaults.has(vid):
			defaults.append(vid)
	if not defaults.has(DEFAULT_VEHICLE_ID) and VehicleCatalogScript.has_vehicle(DEFAULT_VEHICLE_ID):
		defaults.insert(0, DEFAULT_VEHICLE_ID)
	return defaults


static func ensure_loaded() -> bool:
	if _loaded:
		return true
	load_profile()
	return true


## Fresh launch initializer: resets in-memory session state to defaults with zero disk I/O.
## Returns false to signal that no persistent profile was loaded from disk.
static func load_profile() -> bool:
	reset_to_defaults()
	return false


## Session-only no-op save: keeps validated state in memory without touching disk.
static func save_profile() -> bool:
	ensure_loaded()
	_sanitize_state()
	return true


## Backward-compatible API shim: performs zero disk reads and preserves active session state.
static func load_from_path(_path: String, _force_io: bool = false) -> bool:
	ensure_loaded()
	_sanitize_state()
	return false


## Backward-compatible API shim: performs zero disk writes.
static func save_to_path(_path: String, _force_io: bool = false) -> bool:
	ensure_loaded()
	_sanitize_state()
	return false


static func _sanitize_state() -> void:
	var valid_owned: Array[String] = []
	for item in owned_vehicle_ids:
		var vid := String(item).strip_edges()
		if VehicleCatalogScript.has_vehicle(vid) and not valid_owned.has(vid):
			valid_owned.append(vid)
	if valid_owned.is_empty():
		valid_owned = _build_default_owned_ids()
	if not valid_owned.has(DEFAULT_VEHICLE_ID) and VehicleCatalogScript.has_vehicle(DEFAULT_VEHICLE_ID):
		valid_owned.insert(0, DEFAULT_VEHICLE_ID)
	owned_vehicle_ids = valid_owned

	var clean_sel := selected_vehicle_id.strip_edges()
	if VehicleCatalogScript.has_vehicle(clean_sel) and owned_vehicle_ids.has(clean_sel):
		selected_vehicle_id = clean_sel
	elif VehicleCatalogScript.has_vehicle(DEFAULT_VEHICLE_ID) and owned_vehicle_ids.has(DEFAULT_VEHICLE_ID):
		selected_vehicle_id = DEFAULT_VEHICLE_ID
	elif not owned_vehicle_ids.is_empty():
		selected_vehicle_id = owned_vehicle_ids[0]
	else:
		selected_vehicle_id = DEFAULT_VEHICLE_ID

	if last_region_id.strip_edges().is_empty():
		last_region_id = "downtown"
	if last_spawn_id.strip_edges().is_empty():
		last_spawn_id = "hub"


static func select_vehicle(vehicle_id: String) -> bool:
	ensure_loaded()
	var clean_id := vehicle_id.strip_edges()
	if not VehicleCatalogScript.has_vehicle(clean_id) or not owned_vehicle_ids.has(clean_id):
		return false
	selected_vehicle_id = clean_id
	return true


static func get_selected_definition() -> VehicleDefinition:
	ensure_loaded()
	_sanitize_state()

	var vdef := VehicleCatalogScript.find_definition(selected_vehicle_id)
	if vdef != null and vdef.is_valid_definition() and owned_vehicle_ids.has(vdef.vehicle_id):
		return vdef

	var fallback := VehicleCatalogScript.get_default_definition()
	if fallback != null and fallback.is_valid_definition():
		if owned_vehicle_ids.has(fallback.vehicle_id):
			selected_vehicle_id = fallback.vehicle_id
		return fallback

	return _create_emergency_default_definition()


static func _create_emergency_default_definition() -> VehicleDefinition:
	if ResourceLoader.exists(FALLBACK_DEFINITION_PATH):
		var res := ResourceLoader.load(FALLBACK_DEFINITION_PATH)
		if res is VehicleDefinition and (res as VehicleDefinition).is_valid_definition():
			return res as VehicleDefinition
	var emergency := VehicleCatalogScript.VehicleDefScript.new() as VehicleDefinition
	emergency.vehicle_id = DEFAULT_VEHICLE_ID
	emergency.display_name = "Vikas Street Sedan"
	if ResourceLoader.exists(FALLBACK_SCENE_PATH):
		emergency.vehicle_scene = ResourceLoader.load(FALLBACK_SCENE_PATH) as PackedScene
	return emergency


static func set_vehicle_paint(vehicle_id: String, color: Color) -> bool:
	ensure_loaded()
	var clean_id := vehicle_id.strip_edges()
	if not VehicleCatalogScript.has_vehicle(clean_id):
		return false
	vehicle_paints[clean_id] = color
	return true


static func get_vehicle_paint(vehicle_id: String) -> Color:
	ensure_loaded()
	var clean_id := vehicle_id.strip_edges()
	if vehicle_paints.has(clean_id) and vehicle_paints[clean_id] is Color:
		return vehicle_paints[clean_id] as Color
	var vdef := VehicleCatalogScript.find_definition(clean_id)
	if vdef == null:
		vdef = VehicleCatalogScript.get_default_definition()
	return vdef.default_paint_color if vdef else Color(0.11, 0.13, 0.16, 1.0)


static func set_last_session(
	region_id: String,
	spawn_id: String,
	in_vehicle: bool = false,
	event_id: String = ""
) -> void:
	ensure_loaded()
	var clean_reg := region_id.strip_edges()
	var clean_sp := spawn_id.strip_edges()
	last_region_id = clean_reg if not clean_reg.is_empty() else "downtown"
	last_spawn_id = clean_sp if not clean_sp.is_empty() else "hub"
	last_in_vehicle = in_vehicle
	last_event_id = event_id.strip_edges()
	has_saved_session = true


## Updates the last safe Free Roam location in memory for Quick Drive return during
## the current session only. Performs zero disk I/O.
static func save_last_session(
	region_id: String,
	spawn_id: String,
	in_vehicle: bool = false,
	event_id: String = "",
	_path: String = "",
	_force_io: bool = false
) -> bool:
	set_last_session(region_id, spawn_id, in_vehicle, event_id)
	return true


static func get_last_session() -> Dictionary:
	ensure_loaded()
	return {
		"has_saved_session": has_saved_session,
		"launch_mode": "free_roam", # Guaranteed safe: never auto-starts a race.
		"region_id": last_region_id,
		"spawn_id": last_spawn_id,
		"in_vehicle": last_in_vehicle,
		"event_id": last_event_id,
	}
