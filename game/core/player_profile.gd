## Standalone Player Profile Persistence (`user://player_profile.cfg`).
## Stores selected vehicle, owned starter roster, and optional paint overrides using ConfigFile,
## mirroring StreetSettings CLI safety without requiring any global autoload.
class_name PlayerProfile
extends RefCounted

const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")

const PROFILE_PATH := "user://player_profile.cfg"
const DEFAULT_VEHICLE_ID := VehicleCatalogScript.DEFAULT_VEHICLE_ID
const FALLBACK_DEFINITION_PATH := "res://game/vehicles/definitions/vikas_street_sedan.tres"
const FALLBACK_SCENE_PATH := "res://game/vehicles/street_vehicle.tscn"

static var selected_vehicle_id: String = DEFAULT_VEHICLE_ID
static var owned_vehicle_ids: Array[String] = []
static var vehicle_paints: Dictionary = {} # String vehicle_id -> Color
# H8-A minimum viable session restore metadata (always resumes in FREE_ROAM).
static var has_saved_session: bool = false
static var last_region_id: String = "downtown"
static var last_spawn_id: String = "hub"
static var last_in_vehicle: bool = false
static var last_event_id: String = "" # Metadata only; never auto-starts a race.
static var _loaded: bool = false


static func is_automated_cli() -> bool:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for a in args:
		if a == "--script" or a == "--smoke-test" or a == "--perf-check":
			return true
	return false


static func reset_to_defaults() -> void:
	selected_vehicle_id = DEFAULT_VEHICLE_ID
	owned_vehicle_ids.clear()
	for vid in VehicleCatalogScript.get_vehicle_ids():
		var vdef := VehicleCatalogScript.find_definition(vid)
		if vdef and vdef.unlocked_by_default and not owned_vehicle_ids.has(vid):
			owned_vehicle_ids.append(vid)
	if not owned_vehicle_ids.has(DEFAULT_VEHICLE_ID) and VehicleCatalogScript.has_vehicle(DEFAULT_VEHICLE_ID):
		owned_vehicle_ids.insert(0, DEFAULT_VEHICLE_ID)
	if not owned_vehicle_ids.has(selected_vehicle_id):
		selected_vehicle_id = owned_vehicle_ids[0] if not owned_vehicle_ids.is_empty() else DEFAULT_VEHICLE_ID
	vehicle_paints.clear()
	has_saved_session = false
	last_region_id = "downtown"
	last_spawn_id = "hub"
	last_in_vehicle = false
	last_event_id = ""
	_loaded = true


static func ensure_loaded() -> bool:
	if _loaded:
		return true
	return load_profile()


static func load_profile() -> bool:
	if is_automated_cli():
		reset_to_defaults()
		return false
	return load_from_path(PROFILE_PATH)


static func save_profile() -> bool:
	if is_automated_cli():
		return false
	return save_to_path(PROFILE_PATH)


static func load_from_path(path: String, force_io: bool = false) -> bool:
	if is_automated_cli() and not force_io:
		reset_to_defaults()
		return false

	reset_to_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false

	# Validate owned_vehicle_ids against VehicleCatalog and deduplicate
	var raw_owned: Variant = cfg.get_value("garage", "owned_vehicle_ids", [])
	var parsed_owned: Array[String] = []
	if raw_owned is Array or raw_owned is PackedStringArray:
		for item in raw_owned:
			if not (item is String or item is StringName):
				continue
			var clean_id := String(item).strip_edges()
			if clean_id.is_empty():
				continue
			if VehicleCatalogScript.has_vehicle(clean_id) and not parsed_owned.has(clean_id):
				parsed_owned.append(clean_id)

	if not parsed_owned.is_empty():
		if not parsed_owned.has(DEFAULT_VEHICLE_ID) and VehicleCatalogScript.has_vehicle(DEFAULT_VEHICLE_ID):
			parsed_owned.insert(0, DEFAULT_VEHICLE_ID)
		owned_vehicle_ids = parsed_owned

	# Validate selected_vehicle_id against catalog and owned list
	var raw_sel: Variant = cfg.get_value("garage", "selected_vehicle_id", DEFAULT_VEHICLE_ID)
	if raw_sel is String or raw_sel is StringName:
		var cand_id := String(raw_sel).strip_edges()
		if VehicleCatalogScript.has_vehicle(cand_id) and owned_vehicle_ids.has(cand_id):
			selected_vehicle_id = cand_id
		else:
			selected_vehicle_id = DEFAULT_VEHICLE_ID
	else:
		selected_vehicle_id = DEFAULT_VEHICLE_ID

	# Validate optional saved paint colors
	var raw_paints: Variant = cfg.get_value("garage", "vehicle_paints", {})
	var clean_paints: Dictionary = {}
	if raw_paints is Dictionary:
		for k in raw_paints.keys():
			if not (k is String or k is StringName):
				continue
			var vid := String(k).strip_edges()
			if not VehicleCatalogScript.has_vehicle(vid):
				continue
			var pv: Variant = raw_paints[k]
			if pv is Color:
				clean_paints[vid] = pv
			elif pv is String and Color.html_is_valid(String(pv)):
				clean_paints[vid] = Color.html(String(pv))
	vehicle_paints = clean_paints

	# Optional H8-A [session] restore metadata (100% compatible with v1 [garage]-only saves)
	if cfg.has_section("session"):
		has_saved_session = bool(cfg.get_value("session", "has_saved_session", false))
		var raw_reg: Variant = cfg.get_value("session", "last_region_id", "downtown")
		last_region_id = String(raw_reg).strip_edges() if (raw_reg is String or raw_reg is StringName) else "downtown"
		var raw_sp: Variant = cfg.get_value("session", "last_spawn_id", "hub")
		last_spawn_id = String(raw_sp).strip_edges() if (raw_sp is String or raw_sp is StringName) else "hub"
		last_in_vehicle = bool(cfg.get_value("session", "last_in_vehicle", false))
		var raw_ev: Variant = cfg.get_value("session", "last_event_id", "")
		last_event_id = String(raw_ev).strip_edges() if (raw_ev is String or raw_ev is StringName) else ""

	_loaded = true
	_sanitize_state()
	return true


static func save_to_path(path: String, force_io: bool = false) -> bool:
	if is_automated_cli() and not force_io:
		return false
	ensure_loaded()
	_sanitize_state()

	var cfg := ConfigFile.new()
	cfg.set_value("garage", "selected_vehicle_id", selected_vehicle_id)
	cfg.set_value("garage", "owned_vehicle_ids", PackedStringArray(owned_vehicle_ids))

	var serialized_paints := {}
	for k in vehicle_paints.keys():
		var col: Variant = vehicle_paints[k]
		if col is Color:
			serialized_paints[String(k)] = col as Color
	cfg.set_value("garage", "vehicle_paints", serialized_paints)

	if has_saved_session:
		cfg.set_value("session", "has_saved_session", true)
		cfg.set_value("session", "last_launch_mode", "free_roam")
		cfg.set_value("session", "last_region_id", last_region_id)
		cfg.set_value("session", "last_spawn_id", last_spawn_id)
		cfg.set_value("session", "last_in_vehicle", last_in_vehicle)
		cfg.set_value("session", "last_event_id", last_event_id)

	return cfg.save(path) == OK


static func _sanitize_state() -> void:
	var valid_owned: Array[String] = []
	for item in owned_vehicle_ids:
		var vid := String(item).strip_edges()
		if VehicleCatalogScript.has_vehicle(vid) and not valid_owned.has(vid):
			valid_owned.append(vid)
	if valid_owned.is_empty():
		for vid in VehicleCatalogScript.get_vehicle_ids():
			var vdef := VehicleCatalogScript.find_definition(vid)
			if vdef and vdef.unlocked_by_default and not valid_owned.has(vid):
				valid_owned.append(vid)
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


## Atomically updates and persists the last valid Free Roam session metadata.
## If persistence fails, restores the previous in-memory session and returns false.
static func save_last_session(
	region_id: String,
	spawn_id: String,
	in_vehicle: bool = false,
	event_id: String = "",
	path: String = PROFILE_PATH,
	force_io: bool = false
) -> bool:
	ensure_loaded()
	if is_automated_cli() and not force_io:
		return false

	var prev_has := has_saved_session
	var prev_reg := last_region_id
	var prev_sp := last_spawn_id
	var prev_veh := last_in_vehicle
	var prev_ev := last_event_id

	set_last_session(region_id, spawn_id, in_vehicle, event_id)
	var ok := save_to_path(path, force_io)
	if not ok:
		has_saved_session = prev_has
		last_region_id = prev_reg
		last_spawn_id = prev_sp
		last_in_vehicle = prev_veh
		last_event_id = prev_ev
		push_warning("[PlayerProfile] Failed to save session metadata to '%s'; preserved previous valid session." % path)
	return ok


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
