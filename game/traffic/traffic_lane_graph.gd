## Directed Left-Hand Traffic (LHT) civilian lane graph built read-only from existing road geometry.
## Covers Downtown grid, South Gateway, NH-48 Expressway, and Grand Interchange turnaround.
## Strictly excludes GP circuit, pit lane, paddock, entry apron, and sealed future portals.
class_name TrafficLaneGraph
extends RefCounted

const TrafficConfig := preload("res://game/traffic/traffic_config.gd")
const HighwayCatalog := preload("res://game/world/highway/highway_catalog.gd")

var nodes: Dictionary = {}        # int id -> { id, pos: Vector2, elev: float, junction_key: String, region_id: String, out_edges: Array[int] }
var edges: Dictionary = {}        # int id -> { id, from: int, to: int, a: Vector2, b: Vector2, dir: Vector2, length: float, tier: String, speed_limit: float, lane_width: float, region_id: String, junction_key: String, elev_a: float, elev_b: float }
var edge_ids: Array[int] = []
var edges_by_region: Dictionary = {} # String region_id -> Array[int]
var region_edge_cdf: Dictionary = {} # String region_id -> PackedFloat32Array
var region_total_len: Dictionary = {} # String region_id -> float
var _next_node_id: int = 1
var _next_edge_id: int = 1


## Computes Indian LHT left-side unit offset in Godot right-handed XZ (+X East, +Z South).
## Check: South (0, +1) -> (+1, 0) East; North (0, -1) -> (-1, 0) West; East (+1, 0) -> (0, -1) North; West (-1, 0) -> (0, +1) South.
static func lht_left_normal(dir_xz: Vector2) -> Vector2:
	var n := dir_xz.normalized() if dir_xz.length_squared() > 0.0001 else Vector2.DOWN
	return Vector2(n.y, -n.x)


static func build_default_nayagarh_graph():
	var g := new()
	g._build_downtown_and_expressway_lht()
	return g


func _add_node(pos: Vector2, region_id: String, junction_key: String = "", elev: float = 0.0) -> int:
	var id := _next_node_id
	_next_node_id += 1
	nodes[id] = {
		"id": id,
		"pos": pos,
		"elev": elev,
		"region_id": region_id,
		"junction_key": junction_key,
		"out_edges": [] as Array[int],
	}
	return id


func _add_edge(from_id: int, to_id: int, tier: String, lane_width: float, region_id: String, junction_key: String = "") -> int:
	if not nodes.has(from_id) or not nodes.has(to_id) or from_id == to_id:
		return -1
	var na: Dictionary = nodes[from_id]
	var nb: Dictionary = nodes[to_id]
	var pa: Vector2 = na["pos"] as Vector2
	var pb: Vector2 = nb["pos"] as Vector2
	var delta := pb - pa
	var length := delta.length()
	if length < 0.5:
		return -1
	var dir := delta / length
	var id := _next_edge_id
	_next_edge_id += 1
	var spd: float = float(TrafficConfig.SPEED_LIMITS.get(tier, 12.0))
	edges[id] = {
		"id": id,
		"from": from_id,
		"to": to_id,
		"a": pa,
		"b": pb,
		"dir": dir,
		"length": length,
		"tier": tier,
		"speed_limit": spd,
		"lane_width": lane_width,
		"region_id": region_id,
		"junction_key": junction_key,
		"elev_a": float(na["elev"]),
		"elev_b": float(nb["elev"]),
	}
	edge_ids.append(id)
	(na["out_edges"] as Array[int]).append(id)
	return id


func _build_downtown_and_expressway_lht() -> void:
	# Grid coordinates match exact Downtown road centerlines in WorldMapDatabase:
	#   X: -64.0 (West Ave), -4.5 (Vikas West NB), +4.5 (Vikas East SB), +64.0 (East Ave)
	#   Z: -128.0, -64.0, 0.0, +64.0, +128.0
	# Two-way arterial/boulevard/street lane offsets follow Indian LHT (`lht_left_normal`).
	var z_vals: Array[float] = [-128.0, -64.0, 0.0, 64.0, 128.0]
	var x_ns: Array[float] = [-64.0, 64.0]
	var off_ns := 2.4 # Half-separation inside 10m West/East parallel avenues
	var off_ew := 2.4 # Half-separation inside 9-12m cross streets

	# Per-intersection lane anchor dictionaries: key "xi_zi" -> node_id
	# For each of the 4x5 intersections, create dedicated entry/exit nodes per direction.
	var jn_nb_in := {}  # Arriving going North (Z decreasing)
	var jn_nb_out := {} # Departing going North
	var jn_sb_in := {}  # Arriving going South (Z increasing)
	var jn_sb_out := {} # Departing going South
	var jn_eb_in := {}  # Arriving going East (X increasing)
	var jn_eb_out := {} # Departing going East
	var jn_wb_in := {}  # Arriving going West (X decreasing)
	var jn_wb_out := {} # Departing going West

	var j_half := 5.8

	# 1. Outer parallel avenues: X = -64 (West Ave) and X = +64 (East Ave)
	for xi in range(2):
		var cx := x_ns[xi]
		for zi in range(z_vals.size()):
			var cz := z_vals[zi]
			var jk := "dt_%d_%d" % [xi * 3, zi]
			# Northbound (0, -1): LHT left is -X -> cx - off_ns
			jn_nb_in["%d_%d" % [xi, zi]] = _add_node(Vector2(cx - off_ns, cz + j_half), "downtown", jk)
			jn_nb_out["%d_%d" % [xi, zi]] = _add_node(Vector2(cx - off_ns, cz - j_half), "downtown", jk)
			# Southbound (0, +1): LHT left is +X -> cx + off_ns
			jn_sb_in["%d_%d" % [xi, zi]] = _add_node(Vector2(cx + off_ns, cz - j_half), "downtown", jk)
			jn_sb_out["%d_%d" % [xi, zi]] = _add_node(Vector2(cx + off_ns, cz + j_half), "downtown", jk)
			# Eastbound (+1, 0): LHT left is -Z -> cz - off_ew
			jn_eb_in["%d_%d" % [xi, zi]] = _add_node(Vector2(cx - j_half, cz - off_ew), "downtown", jk)
			jn_eb_out["%d_%d" % [xi, zi]] = _add_node(Vector2(cx + j_half, cz - off_ew), "downtown", jk)
			# Westbound (-1, 0): LHT left is +Z -> cz + off_ew
			jn_wb_in["%d_%d" % [xi, zi]] = _add_node(Vector2(cx + j_half, cz + off_ew), "downtown", jk)
			jn_wb_out["%d_%d" % [xi, zi]] = _add_node(Vector2(cx - j_half, cz + off_ew), "downtown", jk)

			# Internal junction connectors (only legal connected directions!)
			var has_n := zi > 0
			var has_s := zi < z_vals.size() - 1
			var has_w := xi == 1
			var has_e := xi == 0
			var k := "%d_%d" % [xi, zi]
			if has_n and has_s:
				_add_edge(jn_nb_in[k], jn_nb_out[k], "boulevard", 4.0, "downtown", jk)
				_add_edge(jn_sb_in[k], jn_sb_out[k], "boulevard", 4.0, "downtown", jk)
			if has_s:
				if has_e: _add_edge(jn_nb_in[k], jn_eb_out[k], "boulevard", 4.0, "downtown", jk)
				if has_w: _add_edge(jn_nb_in[k], jn_wb_out[k], "boulevard", 4.0, "downtown", jk)
			if has_n:
				if has_e: _add_edge(jn_sb_in[k], jn_eb_out[k], "boulevard", 4.0, "downtown", jk)
				if has_w: _add_edge(jn_sb_in[k], jn_wb_out[k], "boulevard", 4.0, "downtown", jk)
			if has_e:
				if has_s: _add_edge(jn_wb_in[k], jn_sb_out[k], "boulevard", 4.0, "downtown", jk)
				if has_n: _add_edge(jn_wb_in[k], jn_nb_out[k], "boulevard", 4.0, "downtown", jk)
			if has_w:
				if has_s: _add_edge(jn_eb_in[k], jn_sb_out[k], "boulevard", 4.0, "downtown", jk)
				if has_n: _add_edge(jn_eb_in[k], jn_nb_out[k], "boulevard", 4.0, "downtown", jk)

	# 2. Vikas Marg center dual carriageway (West = -4.5 NB ONLY, East = +4.5 SB ONLY in LHT!)
	var v_nb_in := {}
	var v_nb_out := {}
	var v_sb_in := {}
	var v_sb_out := {}
	var v_eb_in := {}
	var v_eb_out := {}
	var v_wb_in := {}
	var v_wb_out := {}

	for zi in range(z_vals.size()):
		var cz := z_vals[zi]
		var jk := "dt_vikas_%d" % zi
		v_nb_in[zi] = _add_node(Vector2(-4.5, cz + j_half), "downtown", jk)
		v_nb_out[zi] = _add_node(Vector2(-4.5, cz - j_half), "downtown", jk)
		v_sb_in[zi] = _add_node(Vector2(4.5, cz - j_half), "downtown", jk)
		v_sb_out[zi] = _add_node(Vector2(4.5, cz + j_half), "downtown", jk)
		v_eb_in[zi] = _add_node(Vector2(-9.5, cz - off_ew), "downtown", jk)
		v_eb_out[zi] = _add_node(Vector2(9.5, cz - off_ew), "downtown", jk)
		v_wb_in[zi] = _add_node(Vector2(9.5, cz + off_ew), "downtown", jk)
		v_wb_out[zi] = _add_node(Vector2(-9.5, cz + off_ew), "downtown", jk)

		var has_n := zi > 0
		var has_s := true # At zi=4 (Z=128), South connects straight onto NH-48 Expressway!
		# Eastbound straight & turns
		_add_edge(v_eb_in[zi], v_eb_out[zi], "boulevard", 4.0, "downtown", jk)
		if has_n: _add_edge(v_eb_in[zi], v_nb_out[zi], "boulevard", 4.0, "downtown", jk)
		if has_s: _add_edge(v_eb_in[zi], v_sb_out[zi], "boulevard", 4.0, "downtown", jk)
		# Westbound straight & turns
		_add_edge(v_wb_in[zi], v_wb_out[zi], "boulevard", 4.0, "downtown", jk)
		if has_n: _add_edge(v_wb_in[zi], v_nb_out[zi], "boulevard", 4.0, "downtown", jk)
		if has_s: _add_edge(v_wb_in[zi], v_sb_out[zi], "boulevard", 4.0, "downtown", jk)
		# Vikas NB (arriving from South) -> straight North, left West, right East
		if has_n: _add_edge(v_nb_in[zi], v_nb_out[zi], "avenue", 4.0, "downtown", jk)
		_add_edge(v_nb_in[zi], v_wb_out[zi], "avenue", 4.0, "downtown", jk)
		_add_edge(v_nb_in[zi], v_eb_out[zi], "avenue", 4.0, "downtown", jk)
		# Vikas SB (arriving from North) -> straight South, left East, right West
		if has_n:
			_add_edge(v_sb_in[zi], v_sb_out[zi], "avenue", 4.0, "downtown", jk)
			_add_edge(v_sb_in[zi], v_eb_out[zi], "avenue", 4.0, "downtown", jk)
			_add_edge(v_sb_in[zi], v_wb_out[zi], "avenue", 4.0, "downtown", jk)

	# 3. Connect outer N-S avenue segments
	for xi in range(2):
		for zi in range(z_vals.size() - 1):
			var k_n := "%d_%d" % [xi, zi]
			var k_s := "%d_%d" % [xi, zi + 1]
			_add_edge(jn_sb_out[k_n], jn_sb_in[k_s], "arterial", 4.5, "downtown")
			_add_edge(jn_nb_out[k_s], jn_nb_in[k_n], "arterial", 4.5, "downtown")

	# 4. Connect Vikas Marg N-S carriageways
	for zi in range(z_vals.size() - 1):
		_add_edge(v_sb_out[zi], v_sb_in[zi + 1], "avenue", 4.0, "downtown")
		_add_edge(v_nb_out[zi + 1], v_nb_in[zi], "avenue", 4.0, "downtown")

	# 5. Connect all 5 E-W cross streets (West Ave <-> Vikas <-> East Ave)
	for zi in range(z_vals.size()):
		var tier := "street" if zi == 2 else "boulevard"
		var lw := 4.0 if zi == 2 else 4.5
		var kw := "0_%d" % zi
		var ke := "1_%d" % zi
		_add_edge(jn_eb_out[kw], v_eb_in[zi], tier, lw, "downtown")
		_add_edge(v_wb_out[zi], jn_wb_in[kw], tier, lw, "downtown")
		_add_edge(v_eb_out[zi], jn_eb_in[ke], tier, lw, "downtown")
		_add_edge(jn_wb_out[ke], v_wb_in[zi], tier, lw, "downtown")

	# 6. Connect South Gateway (Z=128) -> NH-48 Expressway (Z=160..384) -> Grand Interchange turnaround!
	#    NO edges into West Desert stub (X < -12), South Coastal stub (Z > 396), or GP Circuit (X >= 96)!
	var hw_z_pts: Array[float] = [160.0, 224.0, 256.0, 288.0, 320.0, 352.0, 378.0]
	var prev_sb: int = v_sb_out[4]
	var next_nb_target: int = v_nb_in[4]
	var sb_nodes: Array[int] = []
	var nb_nodes: Array[int] = []
	for hz in hw_z_pts:
		var hy := HighwayCatalog.get_highway_elevation(hz)
		var rid := "highway_south" if hz >= 160.0 else "downtown"
		# LHT: Southbound = +X (+5.75), Northbound = -X (-5.75)
		sb_nodes.append(_add_node(Vector2(5.75, hz), rid, "", hy))
		nb_nodes.append(_add_node(Vector2(-5.75, hz), rid, "", hy))

	for i in range(sb_nodes.size()):
		_add_edge(prev_sb, sb_nodes[i], "highway", 4.5, "highway_south")
		prev_sb = sb_nodes[i]
	# Grand Interchange safe turnaround arc (stays strictly inside X in [-6, +6], Z in [378..390])
	var ix_e := _add_node(Vector2(5.75, 386.0), "highway_south", "hw_ix", 0.0)
	var ix_w := _add_node(Vector2(-5.75, 386.0), "highway_south", "hw_ix", 0.0)
	_add_edge(prev_sb, ix_e, "highway", 4.5, "highway_south", "hw_ix")
	_add_edge(ix_e, ix_w, "highway", 4.5, "highway_south", "hw_ix")
	_add_edge(ix_w, nb_nodes[nb_nodes.size() - 1], "highway", 4.5, "highway_south", "hw_ix")

	for i in range(nb_nodes.size() - 1, 0, -1):
		_add_edge(nb_nodes[i], nb_nodes[i - 1], "highway", 4.5, "highway_south")
	_add_edge(nb_nodes[0], next_nb_target, "highway", 4.5, "highway_south")

	# Prune any node with no outgoing edge (defensive zero-dead-end invariant)
	_prune_dead_ends()
	_rebuild_region_indices()


func _rebuild_region_indices() -> void:
	edges_by_region.clear()
	region_edge_cdf.clear()
	region_total_len.clear()
	for eid in edge_ids:
		var e: Dictionary = edges[eid]
		var rid := String(e["region_id"])
		if not edges_by_region.has(rid):
			edges_by_region[rid] = [] as Array[int]
		(edges_by_region[rid] as Array[int]).append(eid)
	for rid in edges_by_region:
		var rlist: Array[int] = edges_by_region[rid]
		var cdf := PackedFloat32Array()
		var total := 0.0
		for eid in rlist:
			var l := float(edges[eid]["length"])
			total += l
			cdf.append(total)
		region_edge_cdf[rid] = cdf
		region_total_len[rid] = total


func pick_weighted_edge_for_region(region_id: String, rng: RandomNumberGenerator) -> int:
	if not edges_by_region.has(region_id):
		if edge_ids.is_empty():
			return -1
		return edge_ids[rng.randi_range(0, edge_ids.size() - 1)]
	var rlist: Array[int] = edges_by_region[region_id]
	var cdf: PackedFloat32Array = region_edge_cdf[region_id]
	var total := float(region_total_len.get(region_id, 0.0))
	if rlist.is_empty():
		return -1
	if total <= 0.01:
		return rlist[rng.randi_range(0, rlist.size() - 1)]
	var target := rng.randf_range(0.0, total)
	for i in range(cdf.size()):
		if target <= cdf[i]:
			return rlist[i]
	return rlist[rlist.size() - 1]


func _prune_dead_ends() -> void:
	var changed := true
	while changed:
		changed = false
		var dead_nodes: Array[int] = []
		for nid in nodes:
			if (nodes[nid]["out_edges"] as Array).is_empty():
				dead_nodes.append(int(nid))
		if dead_nodes.is_empty():
			break
		changed = true
		var dead_set := {}
		for d in dead_nodes:
			dead_set[d] = true
			nodes.erase(d)
		for i in range(edge_ids.size() - 1, -1, -1):
			var eid := edge_ids[i]
			var e: Dictionary = edges[eid]
			if dead_set.has(int(e["from"])) or dead_set.has(int(e["to"])):
				var fn := int(e["from"])
				if nodes.has(fn):
					(nodes[fn]["out_edges"] as Array).erase(eid)
				edges.erase(eid)
				edge_ids.remove_at(i)


func get_edge(edge_id: int) -> Dictionary:
	return edges.get(edge_id, {}) as Dictionary


func get_next_edge_choices(edge_id: int) -> Array[int]:
	var e := get_edge(edge_id)
	if e.is_empty():
		return []
	var to_id := int(e["to"])
	if not nodes.has(to_id):
		return []
	var raw: Array = nodes[to_id]["out_edges"]
	var out: Array[int] = []
	for cand in raw:
		out.append(int(cand))
	return out


func sample_edge_position(edge_id: int, t: float) -> Vector3:
	var e := get_edge(edge_id)
	if e.is_empty():
		return Vector3.ZERO
	var ct := clampf(t, 0.0, 1.0)
	var pa: Vector2 = e["a"] as Vector2
	var pb: Vector2 = e["b"] as Vector2
	var p := pa.lerp(pb, ct)
	var y: float = HighwayCatalog.get_highway_elevation(p.y) if String(e["region_id"]) == "highway_south" else lerpf(float(e["elev_a"]), float(e["elev_b"]), ct)
	return Vector3(p.x, y, p.y)


func validate() -> Array[String]:
	var errs: Array[String] = []
	if edge_ids.is_empty():
		errs.append("TrafficLaneGraph has zero edges.")
		return errs
	for nid in nodes:
		var n: Dictionary = nodes[nid]
		var p: Vector2 = n["pos"] as Vector2
		if p.x >= TrafficConfig.EXCLUDED_MIN_X:
			errs.append("Node %d enters excluded GP circuit zone (x=%.1f)." % [int(nid), p.x])
		if p.y >= TrafficConfig.EXCLUDED_COASTAL_MIN_Z:
			errs.append("Node %d enters excluded coastal stub (z=%.1f)." % [int(nid), p.y])
		if p.y > 350.0 and p.x < TrafficConfig.EXCLUDED_DESERT_MAX_X:
			errs.append("Node %d enters excluded desert stub (x=%.1f, z=%.1f)." % [int(nid), p.x, p.y])
		if (n["out_edges"] as Array).is_empty():
			errs.append("Node %d is a dead end (no outgoing lane edges)." % int(nid))
	for eid in edge_ids:
		var e: Dictionary = edges[eid]
		if float(e["length"]) < 0.5:
			errs.append("Edge %d too short (%.2fm)." % [eid, float(e["length"])])
		if float(e["lane_width"]) < 2.8:
			errs.append("Edge %d narrower than civilian car width (%.2fm)." % [eid, float(e["lane_width"])])
	return errs
