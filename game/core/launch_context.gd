## Typed, data-driven LaunchContext for THE JOY OF RACING (H8-A).
## Validates region, spawn, race event, optional vehicle override, and launch mode strictly
## against WorldRegionRegistry, RaceEventRegistry, VehicleCatalog, and PlayerProfile.
## Never creates duplicate registries and never auto-starts a race during Quick Continue.
class_name LaunchContext
extends RefCounted

const WorldRegionRegistry := preload("res://game/world/regions/world_region_registry.gd")
const WorldRegionDefinition := preload("res://game/world/regions/world_region_definition.gd")
const RaceEventRegistry := preload("res://game/race/race_event_registry.gd")
const RaceEventDefinition := preload("res://game/race/race_event_definition.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")

enum LaunchMode {
	FREE_ROAM,
	RACE_EVENT,
}

const DEFAULT_REGION_ID := "downtown"
const DEFAULT_SPAWN_ID := "hub"
const DEFAULT_SOURCE_TAG := "default"

var launch_mode: LaunchMode = LaunchMode.FREE_ROAM
var region_id: String = DEFAULT_REGION_ID
var spawn_id: String = DEFAULT_SPAWN_ID
var event_id: String = ""
var vehicle_id: String = "" # Empty defers to PlayerProfile.get_selected_definition().
var in_vehicle: bool = false
var race_laps_override: int = -1
var race_ai_override: int = -1
var race_difficulty_override: int = -1
var source_tag: String = DEFAULT_SOURCE_TAG


static func create_free_roam(
	target_region_id: String = DEFAULT_REGION_ID,
	target_spawn_id: String = DEFAULT_SPAWN_ID,
	start_in_vehicle: bool = false,
	tag: String = "free_roam"
):
	var ctx = new()
	ctx.launch_mode = LaunchMode.FREE_ROAM
	ctx.region_id = target_region_id.strip_edges()
	ctx.spawn_id = target_spawn_id.strip_edges()
	ctx.event_id = ""
	ctx.in_vehicle = start_in_vehicle
	ctx.source_tag = tag
	return ctx


static func create_race_event(
	target_event_id: String,
	start_in_vehicle: bool = true,
	tag: String = "race_event"
):
	var ctx = new()
	ctx.launch_mode = LaunchMode.RACE_EVENT
	ctx.region_id = ""
	ctx.spawn_id = ""
	ctx.event_id = target_event_id.strip_edges()
	ctx.in_vehicle = start_in_vehicle
	ctx.source_tag = tag
	return ctx


## Builds a Quick Continue context from persisted session metadata.
## ALWAYS resolves to FREE_ROAM with empty event_id so a saved event never auto-starts a race.
static func create_quick_continue(
	session_data: Dictionary,
	region_reg: WorldRegionRegistry = null,
	tag: String = "quick_continue"
):
	var raw_region := String(session_data.get("region_id", DEFAULT_REGION_ID)).strip_edges()
	var raw_spawn := String(session_data.get("spawn_id", DEFAULT_SPAWN_ID)).strip_edges()
	var raw_in_veh := bool(session_data.get("in_vehicle", false))
	var ctx = create_free_roam(raw_region, raw_spawn, raw_in_veh, tag)
	if region_reg != null:
		return ctx.resolve(region_reg, null)["context"]
	if ctx.region_id.is_empty():
		ctx.region_id = DEFAULT_REGION_ID
	if ctx.spawn_id.is_empty():
		ctx.spawn_id = DEFAULT_SPAWN_ID
	return ctx


static func is_race_ready(vehicle: Node, ctx) -> bool:
	if ctx == null or ctx.launch_mode != LaunchMode.RACE_EVENT:
		return false
	if not ctx.in_vehicle:
		return false
	if vehicle == null or not is_instance_valid(vehicle):
		return false
	var occ: Variant = vehicle.get("is_occupied")
	return (occ is bool) and bool(occ)


func duplicate_context():
	var copy = new()
	copy.launch_mode = launch_mode
	copy.region_id = region_id
	copy.spawn_id = spawn_id
	copy.event_id = event_id
	copy.vehicle_id = vehicle_id
	copy.in_vehicle = in_vehicle
	copy.race_laps_override = race_laps_override
	copy.race_ai_override = race_ai_override
	copy.race_difficulty_override = race_difficulty_override
	copy.source_tag = source_tag
	return copy


func validate(
	region_reg: WorldRegionRegistry,
	event_reg: RaceEventRegistry = null
) -> Dictionary:
	var res := resolve(region_reg, event_reg)
	return {
		"valid": bool(res["valid"]),
		"errors": res["errors"],
		"warnings": res["warnings"],
	}


## Deterministically validates every field and returns a sanitized LaunchContext alongside
## explicit errors, warnings, and whether a Downtown Hub fallback was applied.
func resolve(
	region_reg: WorldRegionRegistry,
	event_reg: RaceEventRegistry = null
) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var fallback_applied := false

	var out = duplicate_context()
	out.region_id = out.region_id.strip_edges()
	out.spawn_id = out.spawn_id.strip_edges()
	out.event_id = out.event_id.strip_edges()
	out.vehicle_id = out.vehicle_id.strip_edges()

	if out.launch_mode != LaunchMode.FREE_ROAM and out.launch_mode != LaunchMode.RACE_EVENT:
		errors.append("Invalid launch_mode value '%s'; falling back to FREE_ROAM." % str(out.launch_mode))
		out.launch_mode = LaunchMode.FREE_ROAM
		fallback_applied = true

	# Optional vehicle override must exist in VehicleCatalog and be owned by PlayerProfile.
	if not out.vehicle_id.is_empty():
		PlayerProfileScript.ensure_loaded()
		if not VehicleCatalogScript.has_vehicle(out.vehicle_id):
			errors.append("Unknown vehicle_id '%s'; using PlayerProfile selected vehicle." % out.vehicle_id)
			out.vehicle_id = ""
			fallback_applied = true
		elif not PlayerProfileScript.owned_vehicle_ids.has(out.vehicle_id):
			errors.append("Unowned vehicle_id '%s'; using PlayerProfile selected vehicle." % out.vehicle_id)
			out.vehicle_id = ""
			fallback_applied = true

	# Quick Continue must never launch or auto-restart a race even if caller crafted RACE_EVENT.
	if out.source_tag == "quick_continue" and out.launch_mode == LaunchMode.RACE_EVENT:
		warnings.append("Quick Continue downgraded RACE_EVENT to FREE_ROAM.")
		out.launch_mode = LaunchMode.FREE_ROAM
		out.event_id = ""
		out.race_laps_override = -1
		out.race_ai_override = -1
		out.race_difficulty_override = -1
		fallback_applied = true

	if out.launch_mode == LaunchMode.RACE_EVENT:
		var ev: RaceEventDefinition = null
		if event_reg == null:
			errors.append("RaceEventRegistry unavailable for RACE_EVENT '%s'; falling back to Downtown Hub FREE_ROAM." % out.event_id)
		elif out.event_id.is_empty():
			errors.append("Missing required event_id for RACE_EVENT; falling back to Downtown Hub FREE_ROAM.")
		else:
			ev = event_reg.get_event(out.event_id)
			if ev == null:
				errors.append("Unknown event_id '%s'; falling back to Downtown Hub FREE_ROAM." % out.event_id)

		if ev == null:
			out.launch_mode = LaunchMode.FREE_ROAM
			out.event_id = ""
			out.region_id = DEFAULT_REGION_ID
			out.spawn_id = DEFAULT_SPAWN_ID
			out.race_laps_override = -1
			out.race_ai_override = -1
			out.race_difficulty_override = -1
			fallback_applied = true
		else:
			# Race launches must validate the event's owning region and occupy the player vehicle.
			var ev_region_id := ev.region_id.strip_edges()
			if region_reg == null or region_reg.get_region(ev_region_id) == null:
				errors.append("Event '%s' references invalid region '%s'; falling back to Downtown Hub FREE_ROAM." % [ev.event_id, ev_region_id])
				out.launch_mode = LaunchMode.FREE_ROAM
				out.event_id = ""
				out.region_id = DEFAULT_REGION_ID
				out.spawn_id = DEFAULT_SPAWN_ID
				out.race_laps_override = -1
				out.race_ai_override = -1
				out.race_difficulty_override = -1
				fallback_applied = true
			else:
				var ev_reg: WorldRegionDefinition = region_reg.get_region(ev_region_id)
				if not out.region_id.is_empty() and out.region_id != ev_region_id:
					warnings.append("Adjusted region_id '%s' to event '%s' region '%s'." % [out.region_id, ev.event_id, ev_region_id])
				out.region_id = ev_region_id
				if out.spawn_id.is_empty() or ev_reg.get_spawn(out.spawn_id) == null:
					if not out.spawn_id.is_empty():
						warnings.append("Spawn '%s' not found in event region '%s'; using region default." % [out.spawn_id, ev_region_id])
					out.spawn_id = ev_reg.default_spawn_id if not ev_reg.default_spawn_id.is_empty() else DEFAULT_SPAWN_ID
				if not out.in_vehicle:
					warnings.append("RACE_EVENT requires occupied player vehicle; forcing in_vehicle=true.")
					out.in_vehicle = true
				out.race_laps_override = _sanitize_override(out.race_laps_override, 1, 10, "race_laps_override", warnings)
				out.race_ai_override = _sanitize_override(out.race_ai_override, 1, 7, "race_ai_override", warnings)
				out.race_difficulty_override = _sanitize_override(out.race_difficulty_override, 0, 2, "race_difficulty_override", warnings)

	if out.launch_mode == LaunchMode.FREE_ROAM:
		out.event_id = ""
		out.race_laps_override = -1
		out.race_ai_override = -1
		out.race_difficulty_override = -1

		if region_reg == null:
			errors.append("WorldRegionRegistry unavailable; using Downtown Hub defaults.")
			out.region_id = DEFAULT_REGION_ID
			out.spawn_id = DEFAULT_SPAWN_ID
			fallback_applied = true
		else:
			if out.region_id.is_empty():
				out.region_id = DEFAULT_REGION_ID
			var reg: WorldRegionDefinition = region_reg.get_region(out.region_id)
			if reg == null:
				errors.append("Unknown region_id '%s'; falling back to Downtown Hub." % out.region_id)
				out.region_id = DEFAULT_REGION_ID
				out.spawn_id = DEFAULT_SPAWN_ID
				fallback_applied = true
				reg = region_reg.get_region(DEFAULT_REGION_ID)
			if reg != null:
				if out.spawn_id.is_empty():
					out.spawn_id = reg.default_spawn_id if not reg.default_spawn_id.is_empty() else DEFAULT_SPAWN_ID
				elif reg.get_spawn(out.spawn_id) == null:
					errors.append("Unknown spawn_id '%s' in region '%s'; falling back to safe spawn." % [out.spawn_id, reg.region_id])
					out.spawn_id = reg.default_spawn_id if (not reg.default_spawn_id.is_empty() and reg.get_spawn(reg.default_spawn_id) != null) else DEFAULT_SPAWN_ID
					if reg.get_spawn(out.spawn_id) == null:
						out.region_id = DEFAULT_REGION_ID
						out.spawn_id = DEFAULT_SPAWN_ID
					fallback_applied = true

	return {
		"context": out,
		"valid": errors.is_empty(),
		"fallback_applied": fallback_applied,
		"errors": errors,
		"warnings": warnings,
	}


func sanitize(
	region_reg: WorldRegionRegistry,
	event_reg: RaceEventRegistry = null
):
	return resolve(region_reg, event_reg)["context"]


func to_dict() -> Dictionary:
	return {
		"launch_mode": "race_event" if launch_mode == LaunchMode.RACE_EVENT else "free_roam",
		"region_id": region_id,
		"spawn_id": spawn_id,
		"event_id": event_id,
		"vehicle_id": vehicle_id,
		"in_vehicle": in_vehicle,
		"race_laps_override": race_laps_override,
		"race_ai_override": race_ai_override,
		"race_difficulty_override": race_difficulty_override,
		"source_tag": source_tag,
	}


static func _sanitize_override(val: int, min_v: int, max_v: int, field_name: String, warnings: Array[String]) -> int:
	if val == -1:
		return -1
	if val < min_v or val > max_v:
		warnings.append("Out-of-range %s (%d); clamped to [%d..%d]." % [field_name, val, min_v, max_v])
		return clampi(val, min_v, max_v)
	return val
