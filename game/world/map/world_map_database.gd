## Road-Accurate World Map & Waypoint Navigation Database for THE JOY OF RACING.
## Derives all road corridors, widths, median barriers, districts, POIs, and AStar2D routing
## directly from StreetCityLayout, DowntownRoadBuilder, NayagarhDowntownCatalog, and RaceDefinition.
class_name WorldMapDatabase
extends RefCounted

const StreetCityLayout := preload("res://game/world/street_city_layout.gd")
const RaceDefScript := preload("res://game/race/race_definition.gd")
const CircuitCatalogScript := preload("res://game/world/circuit/circuit_catalog.gd")
const WorldRegionRegistry := preload("res://game/world/regions/world_region_registry.gd")
const WorldRegionDefinition := preload("res://game/world/regions/world_region_definition.gd")

## Playable world footprint inside perimeter walls (DowntownRoadBuilder).
const WORLD_MIN := Vector2(-72.4, -148.7)
const WORLD_MAX := Vector2(72.4, 138.1)

const ROAD_HALF_BOUNDS := Vector2(69.0, 134.0)
const SURYA_MOTORS_WORLD_POS := Vector3(14.0, 0.14, -85.0)

const CORNER_MIN_VERTEX_DEG := 12.0
const CORNER_CLUSTER_MAX_GAP_M := 22.0
const CORNER_MIN_TOTAL_DEG := 22.0
const CORNER_SHARP_MIN_DEG := 65.0
const CORNER_BRAKING_DIST_M := 35.0
const CORNER_STRAIGHT_DIST_M := 135.0
const CORNER_THEN_GAP_M := 75.0
const EXPECTED_WINDOW_ACCEPT_DIST_M := 28.0

var road_segments: Array[Dictionary] = []
var median_segments: Array[Dictionary] = []
var block_footprints: Array[Rect2] = []
var district_zones: Array[Dictionary] = []
var pois: Array[Dictionary] = []
var race_checkpoints: Array[Dictionary] = []
var race_start_pos: Vector3 = Vector3(-4.5, 0.0, 24.0)
var race_definition: RaceDefinition = null
var race_route_points: PackedVector2Array = PackedVector2Array()
var race_route_closed: PackedVector2Array = PackedVector2Array()
var race_cumulative_dist: PackedFloat32Array = PackedFloat32Array()
var race_total_length: float = 0.0
var race_checkpoint_wp_indices: PackedInt32Array = PackedInt32Array()
var race_checkpoint_s: PackedFloat32Array = PackedFloat32Array()
var race_corners: Array[Dictionary] = []

var _astar: AStar2D = AStar2D.new()
var _node_positions: Dictionary = {} # int id -> Vector2 (x, z)
var _node_elevations: Dictionary = {} # int id -> float (y)
var _edges: Array[Vector2i] = [] # Pairs of connected AStar node IDs
var _next_node_id: int = 1
var _region_registry: WorldRegionRegistry = null
var _portal_node_ids: Dictionary = {} # String "region_id:portal_id" -> int global_node_id
var world_min: Vector2 = WORLD_MIN
var world_max: Vector2 = WORLD_MAX
var unloaded_region_outlines: Array[Dictionary] = []
var portal_validation_errors: Array[String] = []


func _init(race_def: RaceDefinition = null) -> void:
	build_downtown_map(race_def if race_def else RaceDefScript.create_downtown_circuit())


func build_downtown_map(race_def: RaceDefinition) -> void:
	road_segments.clear()
	median_segments.clear()
	block_footprints.clear()
	district_zones.clear()
	pois.clear()
	race_checkpoints.clear()
	_astar.clear()
	_node_positions.clear()
	_node_elevations.clear()
	_edges.clear()
	_portal_node_ids.clear()
	unloaded_region_outlines.clear()
	portal_validation_errors.clear()
	world_min = WORLD_MIN
	world_max = WORLD_MAX
	_next_node_id = 1

	# 1. Exact drivable road centerlines & widths from DowntownRoadBuilder
	road_segments = [
		# Vikas Marg dual carriageways (split around 1m central median)
		{"name": "Vikas Marg West", "a": Vector2(-4.5, -134.0), "b": Vector2(-4.5, 134.0), "width": 8.0, "tier": "avenue"},
		{"name": "Vikas Marg East", "a": Vector2(4.5, -134.0), "b": Vector2(4.5, 134.0), "width": 8.0, "tier": "avenue"},
		# Outer North-South 10m parallel avenues
		{"name": "West Parallel Ave", "a": Vector2(-64.0, -134.0), "b": Vector2(-64.0, 134.0), "width": 10.0, "tier": "arterial"},
		{"name": "East Parallel Ave", "a": Vector2(64.0, -134.0), "b": Vector2(64.0, 134.0), "width": 10.0, "tier": "arterial"},
		# East-West boulevards & cross streets
		{"name": "North Hub Blvd", "a": Vector2(-69.0, -128.0), "b": Vector2(69.0, -128.0), "width": 12.0, "tier": "boulevard"},
		{"name": "North Cross St", "a": Vector2(-69.0, -64.0), "b": Vector2(69.0, -64.0), "width": 12.0, "tier": "boulevard"},
		{"name": "Bazaar & Tech Lane", "a": Vector2(-69.0, 0.0), "b": Vector2(69.0, 0.0), "width": 9.0, "tier": "street"},
		{"name": "South Cross St", "a": Vector2(-69.0, 64.0), "b": Vector2(69.0, 64.0), "width": 12.0, "tier": "boulevard"},
		{"name": "South Gateway Blvd", "a": Vector2(-69.0, 128.0), "b": Vector2(69.0, 128.0), "width": 12.0, "tier": "boulevard"},
	]

	# Exact impassable median strips along Vikas Marg (X in [-0.5, +0.5])
	median_segments = [
		{"a": Vector2(0.0, -116.5), "b": Vector2(0.0, -75.5), "width": 1.0},
		{"a": Vector2(0.0, -52.5), "b": Vector2(0.0, -10.5), "width": 1.0},
		{"a": Vector2(0.0, 10.5), "b": Vector2(0.0, 52.5), "width": 1.0},
		{"a": Vector2(0.0, 75.5), "b": Vector2(0.0, 116.5), "width": 1.0},
	]

	# City sidewalk/building block pads surrounding the road corridors (for visual & route clarity)
	for x_band in [[-59.0, 50.0], [9.0, 50.0]]:
		var x0: float = float(x_band[0])
		var w: float = float(x_band[1])
		block_footprints.append(Rect2(x0, -122.0, w, 52.0))
		block_footprints.append(Rect2(x0, -58.0, w, 53.5))
		block_footprints.append(Rect2(x0, 4.5, w, 53.5))
		block_footprints.append(Rect2(x0, 70.0, w, 52.0))

	# District zones matching StreetCityLayout chunk assignments
	district_zones = [
		{"id": "hub", "label": "CIVIC HUB PLAZA", "center": Vector2(0.0, -141.0), "rect": Rect2(-32.0, -148.7, 64.0, 52.7), "color": Color(0.32, 0.85, 0.96, 1.0)},
		{"id": "downtown", "label": "VIKAS MARG", "center": Vector2(36.0, 32.0), "rect": Rect2(-32.0, -96.0, 64.0, 192.0), "color": Color(0.96, 0.64, 0.16, 1.0)},
		{"id": "commercial", "label": "WEST BAZAAR", "center": Vector2(-34.0, 26.0), "rect": Rect2(-72.4, -32.0, 40.4, 160.0), "color": Color(0.36, 0.92, 0.62, 1.0)},
		{"id": "industrial", "label": "EAST TECH & AUTO", "center": Vector2(36.0, -32.0), "rect": Rect2(32.0, -128.0, 40.4, 256.0), "color": Color(0.95, 0.44, 0.24, 1.0)},
		{"id": "arena", "label": "NW PLAZA", "center": Vector2(-34.0, -82.0), "rect": Rect2(-72.4, -128.0, 40.4, 96.0), "color": Color(0.92, 0.28, 0.42, 1.0)},
		{"id": "south_gw", "label": "SOUTH GATEWAY", "center": Vector2(26.0, 118.0), "rect": Rect2(-32.0, 96.0, 64.0, 42.1), "color": Color(0.75, 0.82, 0.90, 1.0)},
	]

	# Build dual-carriageway road graph enforcing Vikas Marg median openings
	_build_road_graph()

	# Race locations, authoritative route polyline, and clustered corners
	set_race_route(race_def)

	# Surya Motors Showroom Landmark (in chunk (0, -1) facing Vikas Marg East)
	pois.append({
		"id": "showroom_surya",
		"name": "Surya Motors Showroom",
		"category": "showroom",
		"pos": SURYA_MOTORS_WORLD_POS,
		"color": Color(0.98, 0.78, 0.22, 1.0),
	})

	# District Beacons from StreetCityLayout
	for d_id in StreetCityLayout.BEACON_ORDER:
		var d: Dictionary = StreetCityLayout.DISTRICTS[d_id]
		pois.append({
			"id": "beacon_" + d_id,
			"name": String(d.get("beacon_label", d_id)),
			"category": "beacon",
			"pos": d.get("beacon_pos", Vector3.ZERO),
			"color": d.get("color", Color.CYAN),
		})


func _build_road_graph() -> void:
	var next_id := 1
	var grid_ids: Dictionary = {} # String "col_z" -> int

	var z_levels := [-128.0, -64.0, 0.0, 64.0, 128.0]
	var x_cols := [-64.0, -4.5, 4.5, 64.0]

	# Primary 4x5 road intersection graph (West Ave, Vikas W, Vikas E, East Ave x 5 E-W streets)
	for zi in range(z_levels.size()):
		for xi in range(x_cols.size()):
			var id := next_id
			next_id += 1
			var pt := Vector2(x_cols[xi], z_levels[zi])
			_astar.add_point(id, pt)
			_node_positions[id] = pt
			grid_ids["%d_%d" % [xi, zi]] = id

	# Extra mid-block nodes along E-W corridors & Vikas Marg for accurate close-range destination snapping
	var connect_pairs: Array[Vector2i] = []

	# North-South segments (West Ave, Vikas W, Vikas E, East Ave)
	for xi in range(x_cols.size()):
		for zi in range(z_levels.size() - 1):
			var a: int = grid_ids["%d_%d" % [xi, zi]]
			var b: int = grid_ids["%d_%d" % [xi, zi + 1]]
			var mid_pt := ((_node_positions[a] as Vector2) + (_node_positions[b] as Vector2)) * 0.5
			var mid_id := next_id
			next_id += 1
			_astar.add_point(mid_id, mid_pt)
			_node_positions[mid_id] = mid_pt
			connect_pairs.append(Vector2i(a, mid_id))
			# On Vikas Marg East between z=-96 (mid_pt) and z=-64 (zi+1=1), insert Surya Motors curb node at (4.5, -85.0)
			if xi == 2 and zi == 0:
				var showroom_id := next_id
				next_id += 1
				_astar.add_point(showroom_id, Vector2(4.5, -85.0))
				_node_positions[showroom_id] = Vector2(4.5, -85.0)
				connect_pairs.append(Vector2i(mid_id, showroom_id))
				connect_pairs.append(Vector2i(showroom_id, b))
			else:
				connect_pairs.append(Vector2i(mid_id, b))

	# East-West segments across all 5 cross-streets
	# Vikas W (xi=1, x=-4.5) connects to Vikas E (xi=2, x=+4.5) ONLY at these 5 open intersections!
	for zi in range(z_levels.size()):
		for xi in range(x_cols.size() - 1):
			var a: int = grid_ids["%d_%d" % [xi, zi]]
			var b: int = grid_ids["%d_%d" % [xi + 1, zi]]
			if xi == 0 or xi == 2:
				var mid_pt := ((_node_positions[a] as Vector2) + (_node_positions[b] as Vector2)) * 0.5
				var mid_id := next_id
				next_id += 1
				_astar.add_point(mid_id, mid_pt)
				_node_positions[mid_id] = mid_pt
				connect_pairs.append(Vector2i(a, mid_id))
				connect_pairs.append(Vector2i(mid_id, b))
			else:
				connect_pairs.append(Vector2i(a, b))

	for pair in connect_pairs:
		if _astar.has_point(pair.x) and _astar.has_point(pair.y) and not _astar.are_points_connected(pair.x, pair.y):
			_astar.connect_points(pair.x, pair.y, true)
			_edges.append(pair)
	_next_node_id = next_id
	for nid in _node_positions:
		_node_elevations[nid] = 0.0


func build_from_registry(registry: WorldRegionRegistry, race_def: RaceDefinition = null) -> void:
	_region_registry = registry
	build_downtown_map(race_def if race_def else RaceDefScript.create_downtown_circuit())
	if registry == null:
		return

	var g_bounds := registry.get_global_world_bounds()
	world_min = g_bounds.position
	world_max = g_bounds.end

	var all_regions := registry.get_all_regions()
	var dt_node_ids: Array[int] = []
	for nid_v in _node_positions:
		dt_node_ids.append(int(nid_v))
	var nodes_by_region: Dictionary = {"downtown": dt_node_ids}
	for reg in all_regions:
		if reg == null or reg.region_id == "downtown":
			continue
		var local_to_global := {}
		var reg_nodes: Array[int] = []
		for n_data: Dictionary in reg.nav_nodes:
			var l_id := String(n_data.get("id", ""))
			if l_id.is_empty():
				continue
			var n_pos := n_data.get("pos", Vector3.ZERO) as Vector3
			var gid := _next_node_id
			_next_node_id += 1
			_astar.add_point(gid, Vector2(n_pos.x, n_pos.z))
			_node_positions[gid] = Vector2(n_pos.x, n_pos.z)
			_node_elevations[gid] = n_pos.y
			local_to_global[l_id] = gid
			reg_nodes.append(gid)
			var pid := String(n_data.get("portal_id", ""))
			if not pid.is_empty():
				_portal_node_ids["%s:%s" % [reg.region_id, pid]] = gid
		nodes_by_region[reg.region_id] = reg_nodes

		for e_data: Dictionary in reg.nav_edges:
			var la := String(e_data.get("a", ""))
			var lb := String(e_data.get("b", ""))
			if local_to_global.has(la) and local_to_global.has(lb):
				var ga: int = local_to_global[la]
				var gb: int = local_to_global[lb]
				if ga != gb and not _astar.are_points_connected(ga, gb):
					_astar.connect_points(ga, gb, true)
					_edges.append(Vector2i(ga, gb))

		for seg: Dictionary in reg.road_segments:
			road_segments.append(seg.duplicate())

		for dz: Dictionary in reg.districts:
			district_zones.append(dz.duplicate())

		# Add real drivable AStar2D nodes, edges, pit lane, and track ribbons for circuit regions
		if reg.region_id == "circuit_nayagarh":
			var c_samples := CircuitCatalogScript.get_track_samples()
			var cn := c_samples.size()
			var circ_node_ids: Array[int] = []
			for ci in range(0, cn, 2):
				var pa: Vector2 = c_samples[ci]["pos"]
				var pb: Vector2 = c_samples[(ci + 2) % cn]["pos"]
				road_segments.append({"name": "Nayagarh GP Track", "a": pa, "b": pb, "width": 15.0, "tier": "circuit", "elev_a": 0.0, "elev_b": 0.0})
				var cid := _next_node_id
				_next_node_id += 1
				_astar.add_point(cid, pa)
				_node_positions[cid] = pa
				_node_elevations[cid] = 0.0
				circ_node_ids.append(cid)
				nodes_by_region[reg.region_id].append(cid)
			for ki in range(circ_node_ids.size()):
				var ga: int = circ_node_ids[ki]
				var gb: int = circ_node_ids[(ki + 1) % circ_node_ids.size()]
				if ga != gb and not _astar.are_points_connected(ga, gb):
					_astar.connect_points(ga, gb, true)
					_edges.append(Vector2i(ga, gb))
			# Connect gp_track_entry (204, 380) to the nearest real GP track loop node!
			if local_to_global.has("gp_track_entry") and not circ_node_ids.is_empty():
				var entry_gid: int = local_to_global["gp_track_entry"]
				var entry_pt: Vector2 = _node_positions[entry_gid]
				var near_circ := _find_nearest_node_in_list(entry_pt, circ_node_ids)
				if near_circ >= 0 and near_circ != entry_gid and not _astar.are_points_connected(entry_gid, near_circ):
					_astar.connect_points(entry_gid, near_circ, true)
					_edges.append(Vector2i(entry_gid, near_circ))
			# Add real Pit Lane nodes & edges connected at Pit Entry (260,262) and Pit Exit (605,262)
			var pit_pts: Array[Vector2] = [Vector2(260.0, 262.0), Vector2(435.0, 262.0), Vector2(605.0, 262.0)]
			var pit_ids: Array[int] = []
			for pp in pit_pts:
				var pid_pit := _next_node_id
				_next_node_id += 1
				_astar.add_point(pid_pit, pp)
				_node_positions[pid_pit] = pp
				_node_elevations[pid_pit] = 0.0
				pit_ids.append(pid_pit)
				nodes_by_region[reg.region_id].append(pid_pit)
			for pi in range(pit_ids.size() - 1):
				_astar.connect_points(pit_ids[pi], pit_ids[pi + 1], true)
				_edges.append(Vector2i(pit_ids[pi], pit_ids[pi + 1]))
				road_segments.append({"name": "GP Pit Lane", "a": pit_pts[pi], "b": pit_pts[pi + 1], "width": 8.0, "tier": "street", "elev_a": 0.0, "elev_b": 0.0})
			var pe_near := _find_nearest_node_in_list(Vector2(260.0, 240.0), circ_node_ids)
			var px_near := _find_nearest_node_in_list(Vector2(605.0, 240.0), circ_node_ids)
			if pe_near >= 0:
				_astar.connect_points(pit_ids[0], pe_near, true)
				_edges.append(Vector2i(pit_ids[0], pe_near))
			if px_near >= 0:
				_astar.connect_points(pit_ids[2], px_near, true)
				_edges.append(Vector2i(pit_ids[2], px_near))
			# Expose real GP Start Grid POI directly on the main straight
			var gp_def_poi := CircuitCatalogScript.create_gp_race_definition()
			pois.append({
				"id": "gp_start_grid",
				"name": "GP START GRID",
				"category": "race",
				"pos": gp_def_poi.get_grid_slot(0).origin,
				"color": Color(0.98, 0.34, 0.24, 1.0),
			})

		# Expose region spawn POIs on the full map sidebar for seamless cross-region GPS navigation
		for sp in reg.spawns:
			if sp:
				pois.append({
					"id": "spawn_" + sp.spawn_id,
					"name": sp.beacon_label if not sp.beacon_label.is_empty() else sp.display_name,
					"category": "race" if reg.region_type == "circuit" else "beacon",
					"pos": sp.car_pos,
					"color": sp.color,
				})

		unloaded_region_outlines.append({
			"region_id": reg.region_id,
			"display_name": reg.display_name,
			"rect": reg.world_bounds_xz,
			"roads": reg.road_segments.duplicate(),
			"min_elevation_y": reg.min_elevation_y,
			"max_elevation_y": reg.max_elevation_y,
			"color": Color(0.45, 0.78, 0.92, 0.85),
		})

	# Ensure portal anchor nodes exist and validate/stitch reciprocal portals without duplicates.
	for reg in all_regions:
		if reg == null:
			continue
		for p in reg.portals:
			if p == null:
				continue
			var pk := "%s:%s" % [reg.region_id, p.portal_id]
			if not _portal_node_ids.has(pk):
				var p2 := Vector2(p.world_pos.x, p.world_pos.z)
				var own_nodes: Array = nodes_by_region.get(reg.region_id, [])
				var near_id := _find_nearest_node_in_list(p2, own_nodes) if not own_nodes.is_empty() else _find_nearest_node_in_rect(p2, reg.world_bounds_xz.grow(16.0))
				var pid_node := _next_node_id
				_next_node_id += 1
				_astar.add_point(pid_node, p2)
				_node_positions[pid_node] = p2
				_node_elevations[pid_node] = p.world_pos.y
				_portal_node_ids[pk] = pid_node
				if near_id >= 0 and not _astar.are_points_connected(near_id, pid_node):
					_astar.connect_points(near_id, pid_node, true)
					_edges.append(Vector2i(near_id, pid_node))
				# Downtown South Gateway (0, 2) spans BOTH Vikas Marg carriageways: connect East carriageway (4.5, 128) too!
				if reg.region_id == "downtown" and p.portal_id == "south_expressway":
					var east_id := _find_nearest_node_in_list(Vector2(4.5, 128.0), own_nodes)
					if east_id >= 0 and east_id != pid_node and not _astar.are_points_connected(east_id, pid_node):
						_astar.connect_points(east_id, pid_node, true)
						_edges.append(Vector2i(east_id, pid_node))

	portal_validation_errors = registry.validate_all_portals()
	var connected_portals := {}
	for reg in all_regions:
		if reg == null:
			continue
		for p in reg.portals:
			if p == null:
				continue
			var res := registry.resolve_portal(reg.region_id, p.portal_id)
			if not bool(res.get("valid", false)):
				continue
			var pk_a := "%s:%s" % [reg.region_id, p.portal_id]
			var dst_p = res.get("target_portal")
			if dst_p == null:
				continue
			var pk_b := "%s:%s" % [p.target_region_id, String(dst_p.portal_id)]
			var pair_key := "%s|%s" % [pk_a, pk_b] if pk_a < pk_b else "%s|%s" % [pk_b, pk_a]
			if connected_portals.has(pair_key):
				continue
			if p.world_pos.distance_to(dst_p.world_pos) > 0.25 or absf(p.road_width - dst_p.road_width) > 1.0:
				continue
			var yaw_ok := minf(
				absf(angle_difference(p.yaw, dst_p.yaw)),
				absf(angle_difference(p.yaw, wrapf(dst_p.yaw + PI, -PI, PI)))
			) <= 0.15
			if not yaw_ok:
				continue
			if _portal_node_ids.has(pk_a) and _portal_node_ids.has(pk_b):
				var ga: int = _portal_node_ids[pk_a]
				var gb: int = _portal_node_ids[pk_b]
				if ga != gb and not _astar.are_points_connected(ga, gb):
					_astar.connect_points(ga, gb, true)
					_edges.append(Vector2i(ga, gb))
				connected_portals[pair_key] = true


func _find_nearest_node_in_list(pt: Vector2, ids: Array) -> int:
	var best_id := -1
	var best_d := INF
	for nid_v in ids:
		var nid := int(nid_v)
		if not _node_positions.has(nid):
			continue
		var np: Vector2 = _node_positions[nid]
		var d := pt.distance_squared_to(np)
		if d < best_d:
			best_d = d
			best_id = nid
	return best_id


func _find_nearest_node_in_rect(pt: Vector2, bounds: Rect2) -> int:
	var best_id := -1
	var best_d := INF
	for nid in _node_positions:
		var np: Vector2 = _node_positions[nid]
		if not bounds.has_point(np):
			continue
		var d := pt.distance_squared_to(np)
		if d < best_d:
			best_d = d
			best_id = int(nid)
	return best_id


func get_node_elevation(node_id: int) -> float:
	return float(_node_elevations.get(node_id, 0.0))


func _interp_edge_elevation(edge: Vector2i, pt_xz: Vector2) -> float:
	if edge.x < 0 or edge.y < 0:
		return 0.0
	var pa: Vector2 = _node_positions.get(edge.x, Vector2.ZERO)
	var pb: Vector2 = _node_positions.get(edge.y, Vector2.ZERO)
	var ea: float = float(_node_elevations.get(edge.x, 0.0))
	var eb: float = float(_node_elevations.get(edge.y, 0.0))
	var ab := pb - pa
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return ea
	var t := clampf((pt_xz - pa).dot(ab) / len_sq, 0.0, 1.0)
	return lerpf(ea, eb, t)


func _edge_distance_3d(id_a: int, id_b: int) -> float:
	var pa: Vector2 = _node_positions[id_a]
	var pb: Vector2 = _node_positions[id_b]
	var dy: float = float(_node_elevations.get(id_b, 0.0)) - float(_node_elevations.get(id_a, 0.0))
	var dx: float = pb.x - pa.x
	var dz: float = pb.y - pa.y
	return sqrt(dx * dx + dy * dy + dz * dz)


func is_within_playable_bounds(world_pos: Vector3) -> bool:
	return (
		world_pos.x >= world_min.x and world_pos.x <= world_max.x
		and world_pos.z >= world_min.y and world_pos.z <= world_max.y
	)


static func is_within_playable_world(world_pos: Vector3) -> bool:
	return (
		world_pos.x >= WORLD_MIN.x and world_pos.x <= WORLD_MAX.x
		and world_pos.z >= WORLD_MIN.y and world_pos.z <= WORLD_MAX.y
	)


func snap_to_nearest_road_point(world_pos: Vector3) -> Dictionary:
	var p2 := Vector2(world_pos.x, world_pos.z)
	var best_pt := p2
	var best_dist := INF
	var best_edge := Vector2i(-1, -1)

	for edge in _edges:
		var pa := _node_positions[edge.x] as Vector2
		var pb := _node_positions[edge.y] as Vector2
		var c := Geometry2D.get_closest_point_to_segment(p2, pa, pb)
		var d := p2.distance_to(c)
		if d < best_dist:
			best_dist = d
			best_pt = c
			best_edge = edge

	return {
		"point": best_pt,
		"distance": best_dist,
		"edge": best_edge,
	}


func compute_route(from_world: Vector3, to_world: Vector3) -> Dictionary:
	if not is_within_playable_bounds(to_world):
		return {
			"reachable": false,
			"reason": "Destination outside registered road network",
			"points": PackedVector2Array(),
			"distance": 0.0,
		}

	var start_snap := snap_to_nearest_road_point(from_world)
	var end_snap := snap_to_nearest_road_point(to_world)
	const MAX_SNAP_DIST_M := 28.0
	var start_edge: Vector2i = start_snap["edge"]
	var end_edge: Vector2i = end_snap["edge"]
	if start_edge.x == -1 or end_edge.x == -1:
		return {"reachable": false, "reason": "No drivable road graph", "points": PackedVector2Array(), "distance": 0.0}
	if float(end_snap["distance"]) > MAX_SNAP_DIST_M:
		return {
			"reachable": false,
			"reason": "Destination is %.0fm off any drivable road" % float(end_snap["distance"]),
			"points": PackedVector2Array(),
			"distance": 0.0,
		}

	var start_pt: Vector2 = start_snap["point"]
	var end_pt: Vector2 = end_snap["point"]

	# Same road segment -> direct line without crossing median! (Uses 3D elevation-aware distance.)
	if start_edge == end_edge:
		var direct_pts := PackedVector2Array([start_pt, end_pt])
		var sy := _interp_edge_elevation(start_edge, start_pt)
		var ey := _interp_edge_elevation(end_edge, end_pt)
		var dist_3d := Vector3(end_pt.x - start_pt.x, ey - sy, end_pt.y - start_pt.y).length()
		return {
			"reachable": true,
			"reason": "",
			"points": direct_pts,
			"distance": dist_3d,
		}

	# Choose best endpoint pair (AStar start_id -> end_id) including exact snapped entry/exit distance
	var start_candidates := [start_edge.x, start_edge.y]
	var end_candidates := [end_edge.x, end_edge.y]
	var best_total := INF
	var best_path := PackedVector2Array()

	var start_elev := _interp_edge_elevation(start_edge, start_pt)
	var end_elev := _interp_edge_elevation(end_edge, end_pt)
	for s_id in start_candidates:
		var s_node_pt := _node_positions[s_id] as Vector2
		var s_node_y := float(_node_elevations.get(s_id, 0.0))
		var d_entry := Vector3(s_node_pt.x - start_pt.x, s_node_y - start_elev, s_node_pt.y - start_pt.y).length()
		for e_id in end_candidates:
			var id_path := _astar.get_id_path(s_id, e_id)
			if id_path.is_empty():
				continue
			var e_node_pt := _node_positions[e_id] as Vector2
			var e_node_y := float(_node_elevations.get(e_id, 0.0))
			var d_exit := Vector3(end_pt.x - e_node_pt.x, end_elev - e_node_y, end_pt.y - e_node_pt.y).length()
			var pts := PackedVector2Array()
			pts.append(start_pt)
			var total := d_entry + d_exit
			for i in range(id_path.size()):
				var wp := _node_positions[id_path[i]] as Vector2
				if i > 0:
					total += _edge_distance_3d(id_path[i - 1], id_path[i])
				if wp.distance_squared_to(pts[pts.size() - 1]) > 0.25:
					pts.append(wp)
			if end_pt.distance_squared_to(pts[pts.size() - 1]) > 0.25:
				pts.append(end_pt)

			if total < best_total:
				best_total = total
				best_path = pts

	if best_path.is_empty():
		return {
			"reachable": false,
			"reason": "No connected road route found",
			"points": PackedVector2Array(),
			"distance": 0.0,
		}

	# Trim redundant near-collinear backtrack hook if start_pt -> second_pt already passes through start_edge
	if best_path.size() >= 3:
		var seg_ab := (best_path[1] - best_path[0])
		var seg_bc := (best_path[2] - best_path[1])
		if seg_ab.length_squared() > 0.01 and seg_bc.length_squared() > 0.01:
			if seg_ab.normalized().dot(seg_bc.normalized()) < -0.8 and start_pt.distance_to(best_path[2]) < best_path[0].distance_to(best_path[1]) + best_path[1].distance_to(best_path[2]):
				# Verify best_path[2] lies along the same edge line
				var on_same_edge := is_equal_approx(start_pt.x, best_path[2].x) or is_equal_approx(start_pt.y, best_path[2].y)
				if on_same_edge:
					best_path.remove_at(1)
					best_total = _polyline_length(best_path)

	if best_path.size() >= 3:
		var last := best_path.size() - 1
		var s1 := best_path[last - 1] - best_path[last - 2]
		var s2 := best_path[last] - best_path[last - 1]
		if s1.length_squared() > 0.01 and s2.length_squared() > 0.01:
			if s1.normalized().dot(s2.normalized()) < -0.8:
				var on_same_edge := is_equal_approx(best_path[last].x, best_path[last - 2].x) or is_equal_approx(best_path[last].y, best_path[last - 2].y)
				if on_same_edge:
					best_path.remove_at(last - 1)
					best_total = _polyline_length(best_path)

	return {
		"reachable": true,
		"reason": "",
		"points": best_path,
		"distance": best_total,
	}


static func _polyline_length(pts: PackedVector2Array) -> float:
	var sum := 0.0
	for i in range(pts.size() - 1):
		sum += pts[i].distance_to(pts[i + 1])
	return sum


func get_graph_edge_segments() -> Array[Array]:
	var out: Array[Array] = []
	for e in _edges:
		out.append([_node_positions[e.x], _node_positions[e.y]])
	return out


func set_active_race_definition(race_def: RaceDefinition) -> void:
	set_race_route(race_def)


func set_race_route(race_def: RaceDefinition) -> void:
	race_definition = race_def
	race_checkpoints.clear()
	race_route_points = PackedVector2Array()
	race_route_closed = PackedVector2Array()
	race_cumulative_dist = PackedFloat32Array()
	race_total_length = 0.0
	race_checkpoint_wp_indices = PackedInt32Array()
	race_checkpoint_s = PackedFloat32Array()
	race_corners.clear()

	for i in range(pois.size() - 1, -1, -1):
		if String(pois[i].get("category", "")) == "race":
			pois.remove_at(i)

	if not race_def:
		return

	race_start_pos = race_def.start_gate_pos
	pois.insert(0, {
		"id": "race_start",
		"name": race_def.race_name,
		"category": "race",
		"pos": race_def.start_gate_pos,
		"color": Color(0.32, 0.96, 0.56, 1.0),
	})
	for idx in range(race_def.checkpoints.size()):
		var cp: Dictionary = race_def.checkpoints[idx]
		race_checkpoints.append({
			"index": idx,
			"label": String(cp.get("label", "CP %d" % (idx + 1))),
			"pos": cp.get("pos", Vector3.ZERO),
		})

	race_route_points = extract_route_points(race_def)
	if race_route_points.size() < 2:
		return

	race_route_closed = race_route_points.duplicate()
	race_route_closed.append(race_route_points[0])
	race_cumulative_dist = build_cumulative_distances(race_route_points)
	if race_cumulative_dist.size() == race_route_points.size() + 1:
		race_total_length = race_cumulative_dist[race_cumulative_dist.size() - 1]

	# Map each checkpoint (0..C-1) plus Start/Finish gate (index C) onto nearest route vertex
	for idx in range(race_def.checkpoints.size()):
		var cp_p: Vector3 = race_def.checkpoints[idx].get("pos", Vector3.ZERO) as Vector3
		var cp_wp: int = find_nearest_waypoint_index(race_route_points, Vector2(cp_p.x, cp_p.z))
		race_checkpoint_wp_indices.append(cp_wp)
		race_checkpoint_s.append(race_cumulative_dist[cp_wp] if cp_wp >= 0 and cp_wp < race_cumulative_dist.size() else 0.0)
	var finish_wp: int = find_nearest_waypoint_index(race_route_points, Vector2(race_def.start_gate_pos.x, race_def.start_gate_pos.z))
	race_checkpoint_wp_indices.append(finish_wp)
	race_checkpoint_s.append(race_cumulative_dist[finish_wp] if finish_wp >= 0 and finish_wp < race_cumulative_dist.size() else 0.0)

	race_corners = extract_clustered_corners(race_route_points, race_cumulative_dist, race_total_length)


static func extract_route_points(race_def: RaceDefinition) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if not race_def:
		return pts
	if not race_def.ai_waypoints.is_empty():
		for wp: Dictionary in race_def.ai_waypoints:
			var v: Vector3 = wp.get("pos", Vector3.ZERO) as Vector3
			var p2 := Vector2(v.x, v.z)
			if pts.is_empty() or p2.distance_squared_to(pts[pts.size() - 1]) > 0.01:
				pts.append(p2)
		if pts.size() >= 2 and pts[pts.size() - 1].distance_squared_to(pts[0]) <= 0.01:
			pts.remove_at(pts.size() - 1)
		return pts

	# Fallback when a custom RaceDefinition omits ai_waypoints: start gate + ordered checkpoints
	var start_p2 := Vector2(race_def.start_gate_pos.x, race_def.start_gate_pos.z)
	pts.append(start_p2)
	for cp: Dictionary in race_def.checkpoints:
		var v: Vector3 = cp.get("pos", Vector3.ZERO) as Vector3
		var p2 := Vector2(v.x, v.z)
		if p2.distance_squared_to(pts[pts.size() - 1]) > 0.01:
			pts.append(p2)
	if pts.size() >= 2 and pts[pts.size() - 1].distance_squared_to(pts[0]) <= 0.01:
		pts.remove_at(pts.size() - 1)
	return pts


static func build_cumulative_distances(pts: PackedVector2Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array()
	var n := pts.size()
	if n < 2:
		return cum
	cum.resize(n + 1)
	cum[0] = 0.0
	var acc := 0.0
	for i in range(n):
		var nxt := pts[(i + 1) % n]
		acc += pts[i].distance_to(nxt)
		cum[i + 1] = acc
	return cum


static func find_nearest_waypoint_index(pts: PackedVector2Array, p2: Vector2) -> int:
	if pts.is_empty():
		return -1
	var best_idx := 0
	var best_d2 := INF
	for i in range(pts.size()):
		var d2 := p2.distance_squared_to(pts[i])
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	return best_idx


static func extract_clustered_corners(
	pts: PackedVector2Array,
	cum_dist: PackedFloat32Array,
	total_len: float
) -> Array[Dictionary]:
	var corners: Array[Dictionary] = []
	var n := pts.size()
	if n < 3 or cum_dist.size() != n + 1 or total_len <= 1.0:
		return corners

	var vertex_angles: Array[float] = []
	vertex_angles.resize(n)
	for i in range(n):
		var prev_pt := pts[(i - 1 + n) % n]
		var cur_pt := pts[i]
		var next_pt := pts[(i + 1) % n]
		var v1 := (cur_pt - prev_pt)
		var v2 := (next_pt - cur_pt)
		if v1.length_squared() < 0.001 or v2.length_squared() < 0.001:
			vertex_angles[i] = 0.0
			continue
		v1 = v1.normalized()
		v2 = v2.normalized()
		# In Godot XZ (+X right, +Z south): cross > 0 is RIGHT, cross < 0 is LEFT.
		var cross := v1.x * v2.y - v1.y * v2.x
		var dot := clampf(v1.dot(v2), -1.0, 1.0)
		vertex_angles[i] = rad_to_deg(atan2(cross, dot))

	var raw_clusters: Array[Dictionary] = []
	var cur_cluster: Dictionary = {}
	for i in range(n):
		var ang: float = vertex_angles[i]
		if absf(ang) < CORNER_MIN_VERTEX_DEG:
			if not cur_cluster.is_empty():
				var exit_wp: int = int(cur_cluster["exit_wp"])
				var gap_since_exit: float = float(cum_dist[i]) - float(cum_dist[exit_wp])
				if gap_since_exit > CORNER_CLUSTER_MAX_GAP_M:
					raw_clusters.append(cur_cluster)
					cur_cluster = {}
			continue

		var t_sign: int = 1 if ang > 0.0 else -1
		if not cur_cluster.is_empty():
			var exit_wp: int = int(cur_cluster["exit_wp"])
			var gap: float = float(cum_dist[i]) - float(cum_dist[exit_wp])
			if int(cur_cluster["turn_sign"]) == t_sign and gap <= CORNER_CLUSTER_MAX_GAP_M:
				cur_cluster["exit_wp"] = i
				cur_cluster["angle_deg"] = float(cur_cluster["angle_deg"]) + absf(ang)
				(cur_cluster["wps"] as Array[int]).append(i)
				continue
			raw_clusters.append(cur_cluster)

		var wp_list: Array[int] = [i]
		cur_cluster = {
			"turn_sign": t_sign,
			"entry_wp": i,
			"exit_wp": i,
			"angle_deg": absf(ang),
			"wps": wp_list,
		}
	if not cur_cluster.is_empty():
		raw_clusters.append(cur_cluster)

	# Wrap-around merge if start and end vertices share the same turn direction
	if raw_clusters.size() >= 2:
		var first_c: Dictionary = raw_clusters[0]
		var last_c: Dictionary = raw_clusters[raw_clusters.size() - 1]
		if int(first_c["turn_sign"]) == int(last_c["turn_sign"]):
			var wrap_gap: float = (total_len - float(cum_dist[int(last_c["exit_wp"])])) + float(cum_dist[int(first_c["entry_wp"])])
			if wrap_gap <= CORNER_CLUSTER_MAX_GAP_M:
				last_c["exit_wp"] = int(first_c["exit_wp"])
				last_c["angle_deg"] = float(last_c["angle_deg"]) + float(first_c["angle_deg"])
				var merged_wps: Array[int] = (last_c["wps"] as Array[int]).duplicate()
				merged_wps.append_array(first_c["wps"] as Array[int])
				last_c["wps"] = merged_wps
				raw_clusters.remove_at(0)

	for c: Dictionary in raw_clusters:
		var total_deg: float = float(c["angle_deg"])
		if total_deg < CORNER_MIN_TOTAL_DEG:
			continue
		var entry_wp: int = int(c["entry_wp"])
		var exit_wp: int = int(c["exit_wp"])
		var entry_s: float = float(cum_dist[entry_wp])
		var exit_s: float = float(cum_dist[exit_wp])
		var span_m: float = wrapf(exit_s - entry_s, 0.0, total_len)
		var wp_list: Array[int] = c["wps"] as Array[int]
		var apex_wp: int = wp_list[wp_list.size() / 2]
		var dir_str: String = "RIGHT" if int(c["turn_sign"]) > 0 else "LEFT"
		var severity: String = "SHARP" if total_deg >= CORNER_SHARP_MIN_DEG else ("TURN" if total_deg >= 40.0 else "SLIGHT")
		var label_str: String = ("SHARP %s" % dir_str) if severity == "SHARP" else (("%s TURN" % dir_str) if severity == "TURN" else ("SLIGHT %s" % dir_str))
		corners.append({
			"dir": dir_str,
			"turn_sign": int(c["turn_sign"]),
			"entry_wp": entry_wp,
			"exit_wp": exit_wp,
			"entry_s": entry_s,
			"exit_s": exit_s,
			"span_m": span_m,
			"entry_pos": pts[entry_wp],
			"exit_pos": pts[exit_wp],
			"apex_pos": pts[apex_wp],
			"angle_deg": total_deg,
			"severity": severity,
			"label": label_str,
		})
	return corners


static func sample_projection_on_points(
	pts: PackedVector2Array,
	cum_dist: PackedFloat32Array,
	total_len: float,
	world_pos: Vector3,
	window_start_wp: int = -1,
	window_end_wp: int = -1
) -> Dictionary:
	var n := pts.size()
	if n < 2 or cum_dist.size() != n + 1 or total_len <= 0.1:
		return {"valid": false, "point": Vector2.ZERO, "tangent": Vector2(0.0, 1.0), "distance": 0.0, "seg_idx": -1, "arc_s": 0.0}

	var p2 := Vector2(world_pos.x, world_pos.z)
	if window_start_wp >= 0 and window_end_wp >= 0:
		var win_res := _find_best_segment_in_window(pts, cum_dist, total_len, p2, window_start_wp, window_end_wp)
		if bool(win_res["valid"]) and float(win_res["distance"]) <= EXPECTED_WINDOW_ACCEPT_DIST_M:
			return win_res

	return _find_best_segment_in_window(pts, cum_dist, total_len, p2, 0, n - 1)


static func _find_best_segment_in_window(
	pts: PackedVector2Array,
	cum_dist: PackedFloat32Array,
	total_len: float,
	p2: Vector2,
	start_wp: int,
	end_wp: int
) -> Dictionary:
	var n := pts.size()
	var s_wp := ((start_wp % n) + n) % n
	var e_wp := ((end_wp % n) + n) % n
	var best_seg := -1
	var best_d2 := INF
	var best_pt := p2
	var best_t := 0.0

	var seg := s_wp
	var guard := 0
	while guard < n:
		guard += 1
		var pa := pts[seg]
		var pb := pts[(seg + 1) % n]
		var seg_vec := pb - pa
		var len2 := seg_vec.length_squared()
		var t := clampf((p2 - pa).dot(seg_vec) / maxf(len2, 0.0001), 0.0, 1.0)
		var proj := pa + seg_vec * t
		var d2 := p2.distance_squared_to(proj)
		if d2 < best_d2:
			best_d2 = d2
			best_seg = seg
			best_pt = proj
			best_t = t
		if seg == e_wp:
			break
		seg = (seg + 1) % n

	if best_seg < 0:
		return {"valid": false, "point": Vector2.ZERO, "tangent": Vector2(0.0, 1.0), "distance": 0.0, "seg_idx": -1, "arc_s": 0.0}

	var a := pts[best_seg]
	var b := pts[(best_seg + 1) % n]
	var seg_len := a.distance_to(b)
	var tangent := (b - a).normalized() if seg_len > 0.001 else Vector2(0.0, 1.0)
	var arc_s := fmod(float(cum_dist[best_seg]) + best_t * seg_len, total_len)
	return {
		"valid": true,
		"point": best_pt,
		"tangent": tangent,
		"distance": sqrt(best_d2),
		"seg_idx": best_seg,
		"arc_s": arc_s,
	}


func get_expected_wp_window(target_gate_idx: int) -> Vector2i:
	var n := race_route_points.size()
	var g_count := race_checkpoint_wp_indices.size()
	if n < 2 or g_count < 2:
		return Vector2i(-1, -1)
	var clamped_target := clampi(target_gate_idx, 0, g_count - 1)
	var prev_gate := (clamped_target - 1 + g_count) % g_count
	var prev_wp := int(race_checkpoint_wp_indices[prev_gate])
	var target_wp := int(race_checkpoint_wp_indices[clamped_target])
	var w_start := (prev_wp - 2 + n) % n
	var w_end := (target_wp + 1) % n
	return Vector2i(w_start, w_end)


func sample_track_projection(world_pos: Vector3, target_gate_idx: int = -1) -> Dictionary:
	if target_gate_idx >= 0 and race_checkpoint_wp_indices.size() >= 2:
		var win := get_expected_wp_window(target_gate_idx)
		return sample_projection_on_points(race_route_points, race_cumulative_dist, race_total_length, world_pos, win.x, win.y)
	return sample_projection_on_points(race_route_points, race_cumulative_dist, race_total_length, world_pos)


func get_upcoming_turn_guidance(world_pos: Vector3, target_gate_idx: int = -1) -> Dictionary:
	var proj := sample_track_projection(world_pos, target_gate_idx)
	if not bool(proj["valid"]) or race_corners.is_empty() or race_total_length <= 1.0:
		return {
			"valid": false,
			"direction": "STRAIGHT",
			"next_turn_dir": "STRAIGHT",
			"display_label": "STRAIGHT",
			"severity": "NONE",
			"distance_m": 0.0,
			"in_turn": false,
			"braking": false,
			"then_dir": "",
			"then_label": "",
			"seg_idx": int(proj.get("seg_idx", -1)),
		}

	var arc_s: float = float(proj["arc_s"])
	var corner_count := race_corners.size()
	var best_idx := 0
	var best_dist := INF
	var best_in_turn := false

	for i in range(corner_count):
		var c: Dictionary = race_corners[i]
		var entry_s: float = float(c["entry_s"])
		var span: float = float(c["span_m"])
		var since_entry := wrapf(arc_s - entry_s, 0.0, race_total_length)
		var in_turn := since_entry <= span + 2.5
		var eff_dist := 0.0 if in_turn else wrapf(entry_s - arc_s, 0.0, race_total_length)
		if eff_dist < best_dist:
			best_dist = eff_dist
			best_idx = i
			best_in_turn = in_turn

	var cur_c: Dictionary = race_corners[best_idx]
	var cur_dir: String = String(cur_c["dir"])
	var cur_sev: String = String(cur_c["severity"])
	var cur_label: String = String(cur_c["label"])

	var next_c: Dictionary = race_corners[(best_idx + 1) % corner_count]
	var gap_after := wrapf(float(next_c["entry_s"]) - float(cur_c["exit_s"]), 0.0, race_total_length)
	var then_dir := ""
	var then_label := ""
	if gap_after <= CORNER_THEN_GAP_M:
		then_dir = String(next_c["dir"])
		then_label = "THEN %s (%d m)" % [then_dir, int(roundf(gap_after))]

	var is_straight_mode := (not best_in_turn) and best_dist > CORNER_STRAIGHT_DIST_M
	var dir_out := "STRAIGHT" if is_straight_mode else cur_dir
	var label_out := "STRAIGHT" if is_straight_mode else cur_label
	var braking := best_in_turn or (best_dist <= CORNER_BRAKING_DIST_M and cur_sev != "SLIGHT")

	return {
		"valid": true,
		"direction": dir_out,
		"next_turn_dir": cur_dir,
		"display_label": label_out,
		"severity": cur_sev,
		"distance_m": best_dist,
		"in_turn": best_in_turn,
		"braking": braking,
		"then_dir": then_dir,
		"then_label": then_label,
		"angle_deg": float(cur_c["angle_deg"]),
		"seg_idx": int(proj["seg_idx"]),
		"arc_s": arc_s,
	}


func get_sector_polyline_points(from_wp: int, to_wp: int, start_override: Vector2 = Vector2.INF) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := race_route_points.size()
	if n < 2 or from_wp < 0 or to_wp < 0:
		return out
	var f_wp := ((from_wp % n) + n) % n
	var t_wp := ((to_wp % n) + n) % n
	if start_override.is_finite():
		out.append(start_override)
		var fwd_steps: int = (t_wp - f_wp + n) % n
		var back_steps: int = (f_wp - t_wp + n) % n
		var is_overshot: bool = (back_steps == 0) or (back_steps <= 2 and back_steps < fwd_steps)
		if is_overshot:
			for step in range(back_steps + 1):
				var b_wp: int = (f_wp - step + n) % n
				if race_route_points[b_wp].distance_squared_to(out[out.size() - 1]) > 0.04:
					out.append(race_route_points[b_wp])
			return out

		var next_wp := (f_wp + 1) % n
		var idx := next_wp
		var guard := 0
		while guard <= n:
			guard += 1
			if race_route_points[idx].distance_squared_to(out[out.size() - 1]) > 0.04:
				out.append(race_route_points[idx])
			if idx == t_wp:
				break
			idx = (idx + 1) % n
	else:
		var idx := f_wp
		var guard := 0
		while guard <= n:
			guard += 1
			out.append(race_route_points[idx])
			if idx == t_wp:
				break
			idx = (idx + 1) % n
	return out


func get_gate_wp_index(gate_idx: int) -> int:
	if gate_idx >= 0 and gate_idx < race_checkpoint_wp_indices.size():
		return int(race_checkpoint_wp_indices[gate_idx])
	return -1


func get_gate_position(gate_idx: int) -> Vector3:
	if gate_idx >= 0 and gate_idx < race_checkpoints.size():
		return race_checkpoints[gate_idx].get("pos", race_start_pos) as Vector3
	return race_start_pos
