## Deterministic data-driven registry for H3 world regions, portals, and bounds.
class_name WorldRegionRegistry
extends RefCounted

const WorldRegionDefinition := preload("res://game/world/regions/world_region_definition.gd")
const WorldRegionPortal := preload("res://game/world/regions/world_region_portal.gd")
const WorldRegionSpawn := preload("res://game/world/regions/world_region_spawn.gd")
const StreetCityLayout := preload("res://game/world/street_city_layout.gd")

const DEFAULT_REGION_PATHS: Array[String] = [
	"res://game/world/regions/region_downtown.tres",
	"res://game/world/regions/region_highway_south.tres",
	"res://game/world/regions/region_circuit_nayagarh.tres",
]

var _regions_by_id: Dictionary = {} # String -> WorldRegionDefinition
var _sorted_ids: Array[String] = []


static func create_default_registry():
	var reg := new()
	for rpath in DEFAULT_REGION_PATHS:
		if ResourceLoader.exists(rpath):
			var loaded := load(rpath) as WorldRegionDefinition
			if loaded:
				# Bridge StreetCityLayout.DISTRICTS cleanly when region_downtown.tres keeps spawns empty
				if loaded.region_id == "downtown" and loaded.spawns.is_empty():
					var runtime_copy := loaded.duplicate() as WorldRegionDefinition
					var bridged_spawns: Array[WorldRegionSpawn] = []
					for d_id in StreetCityLayout.BEACON_ORDER:
						if StreetCityLayout.DISTRICTS.has(d_id):
							bridged_spawns.append(WorldRegionSpawn.from_district_dict(StreetCityLayout.DISTRICTS[d_id] as Dictionary))
					runtime_copy.spawns = bridged_spawns
					reg.register_region(runtime_copy, false)
				else:
					reg.register_region(loaded, false)
	return reg


func clear() -> void:
	_regions_by_id.clear()
	_sorted_ids.clear()


func register_region(def: WorldRegionDefinition, check_manifest_files: bool = true) -> Dictionary:
	if def == null:
		return {"ok": false, "error": "WorldRegionDefinition is null."}

	var errs := def.get_validation_errors()
	if not errs.is_empty():
		return {"ok": false, "error": " ".join(errs)}

	var rid := def.region_id.strip_edges()
	if _regions_by_id.has(rid):
		return {"ok": false, "error": "Duplicate region_id '%s'." % rid}

	for existing_id in _sorted_ids:
		var other: WorldRegionDefinition = _regions_by_id[existing_id]
		if def.chunk_rect.intersects(other.chunk_rect):
			return {
				"ok": false,
				"error": "Region '%s' chunk_rect %s overlaps existing region '%s' chunk_rect %s." % [rid, str(def.chunk_rect), existing_id, str(other.chunk_rect)],
			}

	if check_manifest_files:
		var m_errs := validate_manifest_paths(def)
		if not m_errs.is_empty():
			return {"ok": false, "error": " ".join(m_errs)}

	_regions_by_id[rid] = def
	_sorted_ids.append(rid)
	_sorted_ids.sort()
	return {"ok": true, "error": ""}


func unregister_region(region_id: String) -> bool:
	var rid := region_id.strip_edges()
	if not _regions_by_id.has(rid):
		return false
	_regions_by_id.erase(rid)
	_sorted_ids.erase(rid)
	return true


func get_region(region_id: String) -> WorldRegionDefinition:
	return _regions_by_id.get(region_id.strip_edges(), null) as WorldRegionDefinition


func get_region_count() -> int:
	return _sorted_ids.size()


func get_all_regions() -> Array[WorldRegionDefinition]:
	var out: Array[WorldRegionDefinition] = []
	for rid in _sorted_ids:
		var def: WorldRegionDefinition = _regions_by_id[rid]
		if def:
			out.append(def)
	return out


func get_region_for_chunk(coords: Vector2i) -> WorldRegionDefinition:
	for rid in _sorted_ids:
		var def: WorldRegionDefinition = _regions_by_id[rid]
		if def and def.contains_chunk(coords):
			return def
	return null


func get_region_for_world_pos(pos: Vector3) -> WorldRegionDefinition:
	for rid in _sorted_ids:
		var def: WorldRegionDefinition = _regions_by_id[rid]
		if def and def.contains_world_pos(pos):
			return def
	return get_region_for_chunk(StreetCityLayout.world_to_chunk(pos))


func find_adjacent_regions(region_id: String, buffer_m: float = 96.0) -> Array[WorldRegionDefinition]:
	var out: Array[WorldRegionDefinition] = []
	var src := get_region(region_id)
	if src == null:
		return out
	var seen: Dictionary = {src.region_id: true}
	for p in src.portals:
		if p and _regions_by_id.has(p.target_region_id) and not seen.has(p.target_region_id):
			seen[p.target_region_id] = true
			out.append(_regions_by_id[p.target_region_id] as WorldRegionDefinition)

	var expanded := src.world_bounds_xz.grow(maxf(0.0, buffer_m))
	for rid in _sorted_ids:
		if seen.has(rid):
			continue
		var other: WorldRegionDefinition = _regions_by_id[rid]
		if other and expanded.intersects(other.world_bounds_xz):
			seen[rid] = true
			out.append(other)
	return out


func find_warm_regions_for_position(pos: Vector3, buffer_m: float = 128.0) -> Array[WorldRegionDefinition]:
	var out: Array[WorldRegionDefinition] = []
	var p2 := Vector2(pos.x, pos.z)
	for rid in _sorted_ids:
		var def: WorldRegionDefinition = _regions_by_id[rid]
		if def and def.world_bounds_xz.grow(maxf(0.0, buffer_m)).has_point(p2):
			out.append(def)
	return out


func resolve_portal(source_region_id: String, portal_id: String) -> Dictionary:
	var src_reg := get_region(source_region_id)
	if src_reg == null:
		return {"valid": false, "error": "Source region '%s' not registered." % source_region_id}
	var src_portal := src_reg.get_portal(portal_id)
	if src_portal == null:
		return {"valid": false, "error": "Portal '%s' not found in region '%s'." % [portal_id, source_region_id]}
	var dst_reg := get_region(src_portal.target_region_id)
	if dst_reg == null:
		return {"valid": false, "error": "Target region '%s' not registered for portal '%s'." % [src_portal.target_region_id, portal_id]}
	var dst_portal: WorldRegionPortal = null
	if not src_portal.target_portal_id.is_empty():
		dst_portal = dst_reg.get_portal(src_portal.target_portal_id)
		if dst_portal == null:
			return {"valid": false, "error": "Target portal '%s' not found in region '%s'." % [src_portal.target_portal_id, dst_reg.region_id]}
	return {
		"valid": true,
		"error": "",
		"source_region": src_reg,
		"source_portal": src_portal,
		"target_region": dst_reg,
		"target_portal": dst_portal,
	}


func validate_all_portals(pos_tol_m: float = 0.25, yaw_tol_rad: float = 0.15, width_tol_m: float = 1.0) -> Array[String]:
	var errs: Array[String] = []
	for rid in _sorted_ids:
		var src_reg: WorldRegionDefinition = _regions_by_id[rid]
		for p in src_reg.portals:
			if p == null:
				continue
			var res := resolve_portal(rid, p.portal_id)
			if not bool(res.get("valid", false)):
				errs.append(String(res.get("error", "Invalid portal.")))
				continue
			var dst_portal := res.get("target_portal") as WorldRegionPortal
			if dst_portal == null:
				errs.append("Portal '%s.%s' missing reciprocal target_portal_id." % [rid, p.portal_id])
				continue
			if dst_portal.target_region_id != rid or (not dst_portal.target_portal_id.is_empty() and dst_portal.target_portal_id != p.portal_id):
				errs.append("Portal '%s.%s' target '%s.%s' is not reciprocal." % [rid, p.portal_id, p.target_region_id, dst_portal.portal_id])
			var dist_3d := p.world_pos.distance_to(dst_portal.world_pos)
			if dist_3d > pos_tol_m:
				errs.append("Portal '%s.%s' position mismatch vs '%s.%s' (%.2fm > %.2fm)." % [rid, p.portal_id, p.target_region_id, dst_portal.portal_id, dist_3d, pos_tol_m])
			var yaw_diff_same := absf(angle_difference(p.yaw, dst_portal.yaw))
			var yaw_diff_opp := absf(angle_difference(p.yaw, wrapf(dst_portal.yaw + PI, -PI, PI)))
			if minf(yaw_diff_same, yaw_diff_opp) > yaw_tol_rad:
				errs.append("Portal '%s.%s' yaw incompatible with '%s.%s'." % [rid, p.portal_id, p.target_region_id, dst_portal.portal_id])
			if absf(p.road_width - dst_portal.road_width) > width_tol_m:
				errs.append("Portal '%s.%s' road_width mismatch vs '%s.%s' (%.2fm vs %.2fm)." % [rid, p.portal_id, p.target_region_id, dst_portal.portal_id, p.road_width, dst_portal.road_width])
	return errs


func validate_manifest_paths(def: WorldRegionDefinition) -> Array[String]:
	var errs: Array[String] = []
	if def == null:
		errs.append("Region is null.")
		return errs
	var manifest := def.get_resolved_asset_manifest()
	for k in manifest:
		var p_val: Variant = manifest[k]
		if not (p_val is String) or String(p_val).strip_edges().is_empty():
			errs.append("Region '%s' manifest key '%s' has empty or non-String path." % [def.region_id, String(k)])
			continue
		var rpath := String(p_val)
		if not rpath.begins_with("res://") or not ResourceLoader.exists(rpath):
			errs.append("Region '%s' manifest key '%s' path not found: %s" % [def.region_id, String(k), rpath])
	return errs


func get_spawn_info(spawn_id: String, preferred_region_id: String = "") -> Dictionary:
	if not preferred_region_id.is_empty():
		var pref := get_region(preferred_region_id)
		if pref:
			var sp := pref.get_spawn(spawn_id)
			if sp:
				return sp.to_district_dict()
	for rid in _sorted_ids:
		var def: WorldRegionDefinition = _regions_by_id[rid]
		var sp := def.get_spawn(spawn_id)
		if sp:
			return sp.to_district_dict()
	if StreetCityLayout.DISTRICTS.has(spawn_id):
		return (StreetCityLayout.DISTRICTS[spawn_id] as Dictionary).duplicate()
	return {}


func get_global_world_bounds() -> Rect2:
	if _sorted_ids.is_empty():
		return Rect2(-72.4, -148.7, 144.8, 286.8)
	var first_def: WorldRegionDefinition = _regions_by_id[_sorted_ids[0]]
	var bounds := first_def.world_bounds_xz
	for i in range(1, _sorted_ids.size()):
		var def: WorldRegionDefinition = _regions_by_id[_sorted_ids[i]]
		bounds = bounds.merge(def.world_bounds_xz)
	return bounds
