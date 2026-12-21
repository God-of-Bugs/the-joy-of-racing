## Data-driven world region descriptor for H3 open-world expansion.
## Encapsulates bounds, elevation metadata, portals, spawns, navigation data,
## asset manifest, streaming overrides, environment overrides, and race references.
class_name WorldRegionDefinition
extends Resource

const WorldRegionPortal := preload("res://game/world/regions/world_region_portal.gd")
const WorldRegionEnvironment := preload("res://game/world/regions/world_region_environment.gd")
const WorldRegionSpawn := preload("res://game/world/regions/world_region_spawn.gd")

@export var region_id: String = ""
@export var display_name: String = ""
@export var region_type: String = "urban"
@export var chunk_rect: Rect2i = Rect2i(0, 0, 1, 1)
@export var world_bounds_xz: Rect2 = Rect2(0.0, 0.0, 64.0, 64.0)
@export var base_elevation_y: float = 0.0
@export var min_elevation_y: float = 0.0
@export var max_elevation_y: float = 0.0
@export var default_spawn_id: String = ""
@export var spawns: Array[WorldRegionSpawn] = []
## Optional lightweight map zones: { "id", "label", "center": Vector2, "rect": Rect2, "color": Color }
@export var districts: Array[Dictionary] = []
## Lightweight road metadata for map rendering & region graph:
## { "name": String, "a": Vector2, "b": Vector2, "width": float, "tier": String, "elev_a": float, "elev_b": float }
@export var road_segments: Array[Dictionary] = []
## Optional 3D road graph metadata for multi-region GPS:
## nav_nodes: { "id": String, "pos": Vector3, "portal_id": String }
@export var nav_nodes: Array[Dictionary] = []
## nav_edges: { "a": String, "b": String, "width": float, "tier": String }
@export var nav_edges: Array[Dictionary] = []
@export var portals: Array[WorldRegionPortal] = []
## Explicit resource manifest ("key" -> "res://..."). When empty and `provider_script`
## exposes `get_scene_paths()`, `get_resolved_asset_manifest()` delegates to the provider
## to avoid duplicating existing catalogs such as NayagarhDowntownCatalog.
@export var asset_manifest: Dictionary = {}
@export var provider_script: Script = null
@export var streaming_radius_override: int = -1
@export var environment_profile: WorldRegionEnvironment = null
@export var race_definition_paths: Array[String] = []


func contains_chunk(coords: Vector2i) -> bool:
	return chunk_rect.has_point(coords)


func contains_world_pos(pos: Vector3) -> bool:
	return world_bounds_xz.has_point(Vector2(pos.x, pos.z))


func get_spawn(spawn_id: String) -> WorldRegionSpawn:
	for sp in spawns:
		if sp and sp.spawn_id == spawn_id:
			return sp
	return null


func get_portal(portal_id: String) -> WorldRegionPortal:
	for p in portals:
		if p and p.portal_id == portal_id:
			return p
	return null


func get_resolved_asset_manifest() -> Dictionary:
	if not asset_manifest.is_empty():
		return asset_manifest.duplicate()
	if provider_script and provider_script.has_method("get_scene_paths"):
		var provided: Variant = provider_script.call("get_scene_paths")
		if provided is Dictionary:
			return (provided as Dictionary).duplicate()
	return {}


func get_validation_errors() -> Array[String]:
	var errs: Array[String] = []
	if region_id.strip_edges().is_empty():
		errs.append("Region missing required region_id.")
	if display_name.strip_edges().is_empty():
		errs.append("Region '%s' missing required display_name." % region_id)
	if chunk_rect.size.x <= 0 or chunk_rect.size.y <= 0:
		errs.append("Region '%s' chunk_rect size must be positive." % region_id)
	if world_bounds_xz.size.x <= 0.0 or world_bounds_xz.size.y <= 0.0:
		errs.append("Region '%s' world_bounds_xz size must be positive." % region_id)
	if min_elevation_y > max_elevation_y:
		errs.append("Region '%s' min_elevation_y cannot exceed max_elevation_y." % region_id)

	var seen_spawns: Dictionary = {}
	for sp in spawns:
		if sp == null or sp.spawn_id.strip_edges().is_empty():
			errs.append("Region '%s' contains null or empty spawn_id." % region_id)
		elif seen_spawns.has(sp.spawn_id):
			errs.append("Region '%s' has duplicate spawn_id '%s'." % [region_id, sp.spawn_id])
		else:
			seen_spawns[sp.spawn_id] = true

	var seen_portals: Dictionary = {}
	for p in portals:
		if p == null:
			errs.append("Region '%s' contains null portal." % region_id)
			continue
		for p_err in p.get_validation_errors():
			errs.append("Region '%s': %s" % [region_id, p_err])
		if not p.portal_id.is_empty():
			if seen_portals.has(p.portal_id):
				errs.append("Region '%s' has duplicate portal_id '%s'." % [region_id, p.portal_id])
			else:
				seen_portals[p.portal_id] = true

	return errs


func is_valid() -> bool:
	return get_validation_errors().is_empty()
