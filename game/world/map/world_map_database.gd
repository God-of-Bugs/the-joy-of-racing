## Road-Accurate World Map & Waypoint Navigation Database for THE JOY OF RACING.
## Derives all road corridors, widths, median barriers, districts, POIs, and AStar2D routing
## directly from StreetCityLayout, DowntownRoadBuilder, NayagarhDowntownCatalog, and RaceDefinition.
class_name WorldMapDatabase
extends RefCounted

const StreetCityLayout := preload("res://game/world/street_city_layout.gd")
const RaceDefScript := preload("res://game/race/race_definition.gd")

## Playable world footprint inside perimeter walls (DowntownRoadBuilder).
const WORLD_MIN := Vector2(-72.4, -148.7)
const WORLD_MAX := Vector2(72.4, 138.1)

const ROAD_HALF_BOUNDS := Vector2(69.0, 134.0)
const SURYA_MOTORS_WORLD_POS := Vector3(14.0, 0.14, -85.0)

var road_segments: Array[Dictionary] = []
var median_segments: Array[Dictionary] = []
var block_footprints: Array[Rect2] = []
var district_zones: Array[Dictionary] = []
var pois: Array[Dictionary] = []
var race_checkpoints: Array[Dictionary] = []
var race_start_pos: Vector3 = Vector3(-4.5, 0.0, 24.0)

var _astar: AStar2D = AStar2D.new()
var _node_positions: Dictionary = {} # int id -> Vector2 (x, z)
var _edges: Array[Vector2i] = [] # Pairs of connected AStar node IDs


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
	_edges.clear()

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

	# Race locations & checkpoints from RaceDefinition
	if race_def:
		race_start_pos = race_def.start_gate_pos
		pois.append({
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
	if not is_within_playable_world(to_world):
		return {
			"reachable": false,
			"reason": "Destination outside Nayagarh Downtown road network",
			"points": PackedVector2Array(),
			"distance": 0.0,
		}

	var start_snap := snap_to_nearest_road_point(from_world)
	var end_snap := snap_to_nearest_road_point(to_world)
	var start_edge: Vector2i = start_snap["edge"]
	var end_edge: Vector2i = end_snap["edge"]
	if start_edge.x == -1 or end_edge.x == -1:
		return {"reachable": false, "reason": "No drivable road graph", "points": PackedVector2Array(), "distance": 0.0}

	var start_pt: Vector2 = start_snap["point"]
	var end_pt: Vector2 = end_snap["point"]

	# Same road segment -> direct line without crossing median!
	if start_edge == end_edge:
		var direct_pts := PackedVector2Array([start_pt, end_pt])
		return {
			"reachable": true,
			"reason": "",
			"points": direct_pts,
			"distance": start_pt.distance_to(end_pt),
		}

	# Choose best endpoint pair (AStar start_id -> end_id) including exact snapped entry/exit distance
	var start_candidates := [start_edge.x, start_edge.y]
	var end_candidates := [end_edge.x, end_edge.y]
	var best_total := INF
	var best_path := PackedVector2Array()

	for s_id in start_candidates:
		var s_node_pt := _node_positions[s_id] as Vector2
		var d_entry := start_pt.distance_to(s_node_pt)
		for e_id in end_candidates:
			var id_path := _astar.get_id_path(s_id, e_id)
			if id_path.is_empty():
				continue
			var e_node_pt := _node_positions[e_id] as Vector2
			var d_exit := e_node_pt.distance_to(end_pt)
			var pts := PackedVector2Array()
			pts.append(start_pt)
			var total := d_entry + d_exit
			for i in range(id_path.size()):
				var wp := _node_positions[id_path[i]] as Vector2
				if i > 0:
					total += wp.distance_to(_node_positions[id_path[i - 1]] as Vector2)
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
