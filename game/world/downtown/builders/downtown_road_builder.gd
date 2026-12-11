## Modular 64m x 64m road & sidewalk chunk builder for Nayagarh Downtown.
class_name DowntownRoadBuilder
extends RefCounted

const H := preload("res://game/world/downtown/builders/downtown_mesh_helper.gd")
const MESH_DIR := "res://game/world/downtown/assets/meshes/"
const ROAD_DIR := "res://game/world/downtown/roads/"


static func build_all(mats: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROAD_DIR))
	_build_main_avenue_central(mats)
	_build_main_intersection_12m(mats)
	_build_north_hub_plaza(mats)
	_build_south_gateway(mats)
	_build_side_t_12m(mats)
	_build_side_t_9m(mats)
	_build_corner_nw_12m(mats)
	_build_corner_ne_12m(mats)
	_build_skyline_skirt(mats)


static func _init_chunk(scene_name: String) -> Dictionary:
	var root := Node3D.new()
	root.name = scene_name
	var body := StaticBody3D.new()
	body.name = "RoadCollision"
	root.add_child(body)
	var b := {}
	# Continuous 64x64 asphalt foundation slab (top surface at exact Y = 0.0)
	H.add_box(b, "mat_asphalt_avenue", Vector3(0.0, -0.10, 0.0), Vector3(64.0, 0.20, 64.0), 3.6)
	H.add_collider(body, Vector3(0.0, -0.10, 0.0), Vector3(64.0, 0.20, 64.0))
	return {"root": root, "body": body, "b": b}


static func _finalize_chunk(ctx: Dictionary, name_slug: String, mats: Dictionary) -> void:
	var root: Node3D = ctx["root"]
	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = H.commit_and_save_mesh(ctx["b"], mats, MESH_DIR + name_slug + ".res")
	root.add_child(mi)
	H.save_scene(root, ROAD_DIR + name_slug + ".tscn")


static func _add_sidewalk_pad(ctx: Dictionary, x0: float, x1: float, z0: float, z1: float, curb_edges: Array[String]) -> void:
	var b: Dictionary = ctx["b"]
	var body: StaticBody3D = ctx["body"]
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var sx := x1 - x0
	var sz := z1 - z0
	H.add_box(b, "mat_sidewalk_granite", Vector3(cx, 0.07, cz), Vector3(sx, 0.14, sz), 1.8)
	H.add_collider(body, Vector3(cx, 0.07, cz), Vector3(sx, 0.14, sz))

	# Municipal Indian curbs + subtle tactile strips along road-facing edges
	for edge in curb_edges:
		match edge:
			"E":
				_add_curb_line_z(b, x1 - 0.11, z0, z1, true)
				H.add_box(b, "mat_tactile_yellow", Vector3(x1 - 0.72, 0.144, cz), Vector3(0.32, 0.008, maxf(sz - 1.4, 1.0)), 1.0)
			"W":
				_add_curb_line_z(b, x0 + 0.11, z0, z1, true)
				H.add_box(b, "mat_tactile_yellow", Vector3(x0 + 0.72, 0.144, cz), Vector3(0.32, 0.008, maxf(sz - 1.4, 1.0)), 1.0)
			"S":
				_add_curb_line_x(b, z1 - 0.11, x0, x1, true)
				H.add_box(b, "mat_tactile_yellow", Vector3(cx, 0.144, z1 - 0.72), Vector3(maxf(sx - 1.4, 1.0), 0.008, 0.32), 1.0)
			"N":
				_add_curb_line_x(b, z0 + 0.11, x0, x1, true)
				H.add_box(b, "mat_tactile_yellow", Vector3(cx, 0.144, z0 + 0.72), Vector3(maxf(sx - 1.4, 1.0), 0.008, 0.32), 1.0)


static func _add_curb_line_z(b: Dictionary, x_pos: float, z0: float, z1: float, striped: bool) -> void:
	if not striped:
		H.add_box(b, "mat_concrete_curb", Vector3(x_pos, 0.075, (z0 + z1) * 0.5), Vector3(0.22, 0.15, z1 - z0), 1.5)
		return
	var seg_len := 2.0
	var cur := z0
	var idx := 0
	while cur < z1 - 0.05:
		var nxt := minf(cur + seg_len, z1)
		var mk := "mat_curb_yellow" if (idx % 2 == 0) else "mat_curb_black"
		H.add_box(b, mk, Vector3(x_pos, 0.075, (cur + nxt) * 0.5), Vector3(0.22, 0.15, nxt - cur), 1.0)
		cur = nxt
		idx += 1


static func _add_curb_line_x(b: Dictionary, z_pos: float, x0: float, x1: float, striped: bool) -> void:
	if not striped:
		H.add_box(b, "mat_concrete_curb", Vector3((x0 + x1) * 0.5, 0.075, z_pos), Vector3(x1 - x0, 0.15, 0.22), 1.5)
		return
	var seg_len := 2.0
	var cur := x0
	var idx := 0
	while cur < x1 - 0.05:
		var nxt := minf(cur + seg_len, x1)
		var mk := "mat_curb_yellow" if (idx % 2 == 0) else "mat_curb_black"
		H.add_box(b, mk, Vector3((cur + nxt) * 0.5, 0.075, z_pos), Vector3(nxt - cur, 0.15, 0.22), 1.0)
		cur = nxt
		idx += 1


static func _add_avenue_median(ctx: Dictionary, z0: float, z1: float) -> void:
	var b: Dictionary = ctx["b"]
	var body: StaticBody3D = ctx["body"]
	var len_z := z1 - z0
	if len_z <= 1.0:
		return
	var cz := (z0 + z1) * 0.5
	H.add_box(b, "mat_granite_dark", Vector3(0.0, 0.09, cz), Vector3(1.0, 0.18, len_z), 1.6)
	H.add_collider(body, Vector3(0.0, 0.09, cz), Vector3(1.0, 0.18, len_z))
	# Yellow hazard end-caps at median breaks
	H.add_box(b, "mat_curb_yellow", Vector3(0.0, 0.095, z0 + 0.45), Vector3(1.04, 0.19, 0.90), 1.0)
	H.add_box(b, "mat_curb_yellow", Vector3(0.0, 0.095, z1 - 0.45), Vector3(1.04, 0.19, 0.90), 1.0)
	# Continuous double yellow lines flanking the median
	H.add_box(b, "mat_marking_yellow", Vector3(-0.62, 0.008, cz), Vector3(0.10, 0.01, len_z), 1.0)
	H.add_box(b, "mat_marking_yellow", Vector3(0.62, 0.008, cz), Vector3(0.10, 0.01, len_z), 1.0)


static func _add_avenue_lane_markings_ns(b: Dictionary, z0: float, z1: float) -> void:
	var cz := (z0 + z1) * 0.5
	var len_z := z1 - z0
	if len_z <= 0.5:
		return
	# White edge lines & drainage grates along X = +-8.3
	H.add_box(b, "mat_marking_white", Vector3(-8.35, 0.008, cz), Vector3(0.14, 0.01, len_z), 1.0)
	H.add_box(b, "mat_marking_white", Vector3(8.35, 0.008, cz), Vector3(0.14, 0.01, len_z), 1.0)
	# Dashed white lane dividers at X = +-4.5 (2 lanes each way!)
	var cur := z0 + 1.5
	while cur < z1 - 1.5:
		H.add_box(b, "mat_marking_white", Vector3(-4.5, 0.008, cur), Vector3(0.13, 0.01, 2.8), 1.0)
		H.add_box(b, "mat_marking_white", Vector3(4.5, 0.008, cur), Vector3(0.13, 0.01, 2.8), 1.0)
		cur += 6.2
	# Storm drain grates along gutter
	H.add_box(b, "mat_iron_grate", Vector3(-8.78, 0.012, cz), Vector3(0.36, 0.018, 0.85), 1.0)
	H.add_box(b, "mat_iron_grate", Vector3(8.78, 0.012, cz), Vector3(0.36, 0.018, 0.85), 1.0)


static func _add_crosswalk_ns(b: Dictionary, z_center: float, half_w: float = 8.2) -> void:
	var x := -half_w + 0.6
	while x <= half_w - 0.5:
		if absf(x) > 0.65:
			H.add_box(b, "mat_marking_white", Vector3(x, 0.009, z_center), Vector3(0.54, 0.01, 2.8), 1.0)
		x += 1.22


static func _add_crosswalk_ew(b: Dictionary, x_center: float, half_w: float = 5.4) -> void:
	var z := -half_w + 0.6
	while z <= half_w - 0.5:
		H.add_box(b, "mat_marking_white", Vector3(x_center, 0.009, z), Vector3(2.8, 0.01, 0.54), 1.0)
		z += 1.22


static func _add_stop_bars_avenue(b: Dictionary, z_north: float, z_south: float) -> void:
	# Left-hand traffic (India): Southbound uses West (-X), Northbound uses East (+X)
	H.add_box(b, "mat_marking_white", Vector3(-4.5, 0.009, z_north), Vector3(7.6, 0.01, 0.36), 1.0)
	H.add_box(b, "mat_marking_white", Vector3(4.5, 0.009, z_south), Vector3(7.6, 0.01, 0.36), 1.0)


static func _add_side_road_ew_markings(b: Dictionary, x0: float, x1: float, half_road: float) -> void:
	var len_x := x1 - x0
	if len_x <= 0.5:
		return
	var cx := (x0 + x1) * 0.5
	var edge := half_road - 0.55
	H.add_box(b, "mat_marking_white", Vector3(cx, 0.008, -edge), Vector3(len_x, 0.01, 0.12), 1.0)
	H.add_box(b, "mat_marking_white", Vector3(cx, 0.008, edge), Vector3(len_x, 0.01, 0.12), 1.0)
	var cur := x0 + 1.5
	while cur < x1 - 1.5:
		H.add_box(b, "mat_marking_yellow", Vector3(cur, 0.008, 0.0), Vector3(2.6, 0.01, 0.13), 1.0)
		cur += 5.8


static func _add_side_road_ns_markings(b: Dictionary, z0: float, z1: float, half_road: float = 5.0) -> void:
	var len_z := z1 - z0
	if len_z <= 0.5:
		return
	var cz := (z0 + z1) * 0.5
	var edge := half_road - 0.55
	H.add_box(b, "mat_marking_white", Vector3(-edge, 0.008, cz), Vector3(0.12, 0.01, len_z), 1.0)
	H.add_box(b, "mat_marking_white", Vector3(edge, 0.008, cz), Vector3(0.12, 0.01, len_z), 1.0)
	var cur := z0 + 1.5
	while cur < z1 - 1.5:
		H.add_box(b, "mat_marking_yellow", Vector3(0.0, 0.008, cur), Vector3(0.13, 0.01, 2.6), 1.0)
		cur += 5.8


# -----------------------------------------------------------------------------
# 1. CENTRAL MAIN AVENUE (X in [-9, +9] N-S + 9m Side Streets Z in [-4.5, +4.5])
# -----------------------------------------------------------------------------
static func _build_main_avenue_central(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadMainAvenueCentral")
	var b: Dictionary = ctx["b"]

	# 4 Quadrant Sidewalk & Building Platforms
	_add_sidewalk_pad(ctx, -32.0, -9.0, -32.0, -4.5, ["E", "S"])
	_add_sidewalk_pad(ctx, 9.0, 32.0, -32.0, -4.5, ["W", "S"])
	_add_sidewalk_pad(ctx, -32.0, -9.0, 4.5, 32.0, ["E", "N"])
	_add_sidewalk_pad(ctx, 9.0, 32.0, 4.5, 32.0, ["W", "N"])

	# Main Avenue medians (opened across Z in [-10.5, +10.5] for side-street turning!)
	_add_avenue_median(ctx, -32.0, -10.5)
	_add_avenue_median(ctx, 10.5, 32.0)

	_add_avenue_lane_markings_ns(b, -32.0, -10.5)
	_add_avenue_lane_markings_ns(b, 10.5, 32.0)
	_add_crosswalk_ns(b, -8.2)
	_add_crosswalk_ns(b, 8.2)
	_add_stop_bars_avenue(b, -10.2, 10.2)

	# 9m Side Street Markings & Crosswalks
	_add_side_road_ew_markings(b, -32.0, -13.0, 4.5)
	_add_side_road_ew_markings(b, 13.0, 32.0, 4.5)
	_add_crosswalk_ew(b, -11.0, 4.0)
	_add_crosswalk_ew(b, 11.0, 4.0)

	_finalize_chunk(ctx, "road_main_avenue_central", mats)


# -----------------------------------------------------------------------------
# 2. MAIN INTERSECTION (18m Avenue N-S x 12m Cross Street E-W)
# -----------------------------------------------------------------------------
static func _build_main_intersection_12m(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadMainIntersection12m")
	var b: Dictionary = ctx["b"]

	_add_sidewalk_pad(ctx, -32.0, -9.0, -32.0, -6.0, ["E", "S"])
	_add_sidewalk_pad(ctx, 9.0, 32.0, -32.0, -6.0, ["W", "S"])
	_add_sidewalk_pad(ctx, -32.0, -9.0, 6.0, 32.0, ["E", "N"])
	_add_sidewalk_pad(ctx, 9.0, 32.0, 6.0, 32.0, ["W", "N"])

	_add_avenue_median(ctx, -32.0, -11.5)
	_add_avenue_median(ctx, 11.5, 32.0)

	_add_avenue_lane_markings_ns(b, -32.0, -11.5)
	_add_avenue_lane_markings_ns(b, 11.5, 32.0)
	_add_crosswalk_ns(b, -8.8)
	_add_crosswalk_ns(b, 8.8)
	_add_stop_bars_avenue(b, -11.0, 11.0)

	_add_side_road_ew_markings(b, -32.0, -13.5, 6.0)
	_add_side_road_ew_markings(b, 13.5, 32.0, 6.0)
	_add_crosswalk_ew(b, -11.2, 5.4)
	_add_crosswalk_ew(b, 11.2, 5.4)
	# Stop bars on cross street (left-hand traffic: Eastbound on Z < 0 stops at X=-13.2, Westbound on Z > 0 stops at X=+13.2)
	H.add_box(b, "mat_marking_white", Vector3(-13.2, 0.009, 2.9), Vector3(0.34, 0.01, 5.0), 1.0)
	H.add_box(b, "mat_marking_white", Vector3(13.2, 0.009, -2.9), Vector3(0.34, 0.01, 5.0), 1.0)

	_finalize_chunk(ctx, "road_main_intersection_12m", mats)


# -----------------------------------------------------------------------------
# 3. NORTH HUB CIVIC PLAZA (18m Ave from South -> 12m North Loop Road -> Plaza)
# -----------------------------------------------------------------------------
static func _build_north_hub_plaza(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadNorthHubPlaza")
	var b: Dictionary = ctx["b"]

	# Full North Civic Plaza Forecourt (Z in [-32, -6])
	_add_sidewalk_pad(ctx, -32.0, 32.0, -32.0, -6.0, ["S"])
	# Decorative granite plaza inlay & planter perimeter
	H.add_box(b, "mat_granite_dark", Vector3(0.0, 0.145, -14.0), Vector3(26.0, 0.012, 10.0), 2.0)
	H.add_box(b, "mat_sandstone", Vector3(0.0, 0.152, -14.0), Vector3(22.0, 0.010, 7.6), 2.0)

	# South corners flanking Main Avenue
	_add_sidewalk_pad(ctx, -32.0, -9.0, 6.0, 32.0, ["E", "N"])
	_add_sidewalk_pad(ctx, 9.0, 32.0, 6.0, 32.0, ["W", "N"])

	_add_avenue_median(ctx, 11.5, 32.0)
	_add_avenue_lane_markings_ns(b, 11.5, 32.0)
	_add_crosswalk_ns(b, 8.8)
	H.add_box(b, "mat_marking_white", Vector3(4.5, 0.009, 11.0), Vector3(7.6, 0.01, 0.36), 1.0)

	_add_side_road_ew_markings(b, -32.0, -13.5, 6.0)
	_add_side_road_ew_markings(b, 13.5, 32.0, 6.0)
	_add_crosswalk_ew(b, -11.2, 5.4)
	_add_crosswalk_ew(b, 11.2, 5.4)

	# Continuous safety boundary behind Civic Hub Pavilion (Z = -20.7) and plaza side wings
	H.add_collider(ctx["body"], Vector3(0.0, 2.5, -21.2), Vector3(64.0, 5.0, 1.0))
	H.add_collider(ctx["body"], Vector3(-31.6, 2.5, -15.2), Vector3(0.8, 5.0, 12.0))
	H.add_collider(ctx["body"], Vector3(31.6, 2.5, -15.2), Vector3(0.8, 5.0, 12.0))

	_finalize_chunk(ctx, "road_north_hub_plaza", mats)


# -----------------------------------------------------------------------------
# 4. SOUTH GATEWAY BOULEVARD (18m Ave from North -> 12m South Loop + Boundary)
# -----------------------------------------------------------------------------
static func _build_south_gateway(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadSouthGateway")
	var b: Dictionary = ctx["b"]

	_add_sidewalk_pad(ctx, -32.0, -9.0, -32.0, -6.0, ["E", "S"])
	_add_sidewalk_pad(ctx, 9.0, 32.0, -32.0, -6.0, ["W", "S"])
	# Continuous South Boundary Platform
	_add_sidewalk_pad(ctx, -32.0, 32.0, 6.0, 32.0, ["N"])

	_add_avenue_median(ctx, -32.0, -11.5)
	_add_avenue_lane_markings_ns(b, -32.0, -11.5)
	_add_crosswalk_ns(b, -8.8)
	H.add_box(b, "mat_marking_white", Vector3(-4.5, 0.009, -11.0), Vector3(7.6, 0.01, 0.36), 1.0)

	_add_side_road_ew_markings(b, -32.0, -13.5, 6.0)
	_add_side_road_ew_markings(b, 13.5, 32.0, 6.0)
	_add_crosswalk_ew(b, -11.2, 5.4)
	_add_crosswalk_ew(b, 11.2, 5.4)

	# Safety boundary barrier along Z = +10.2 (leaves 4m South sidewalk walkable!)
	H.add_collider(ctx["body"], Vector3(0.0, 2.5, 10.6), Vector3(64.0, 5.0, 1.0))

	_finalize_chunk(ctx, "road_south_gateway", mats)


# -----------------------------------------------------------------------------
# 5. PARALLEL SIDE AVENUE + 12m CROSS STREET T-JUNCTION (Rot 0=West, Rot PI=East)
# -----------------------------------------------------------------------------
static func _build_side_t_12m(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadSideT12m")
	var b: Dictionary = ctx["b"]

	_add_sidewalk_pad(ctx, -32.0, -5.0, -32.0, 32.0, ["E"])
	_add_sidewalk_pad(ctx, 5.0, 32.0, -32.0, -6.0, ["W", "S"])
	_add_sidewalk_pad(ctx, 5.0, 32.0, 6.0, 32.0, ["W", "N"])

	_add_side_road_ns_markings(b, -32.0, -8.5, 5.0)
	_add_side_road_ns_markings(b, 8.5, 32.0, 5.0)
	_add_side_road_ew_markings(b, 8.5, 32.0, 6.0)
	_add_crosswalk_ew(b, 7.2, 5.4)
	_add_crosswalk_ns(b, -7.2, 4.4)
	_add_crosswalk_ns(b, 7.2, 4.4)

	# Continuous safety wall behind West sidewalk (X = -9.2)
	H.add_collider(ctx["body"], Vector3(-9.4, 2.5, 0.0), Vector3(1.0, 5.0, 64.0))

	_finalize_chunk(ctx, "road_side_t_12m", mats)


# -----------------------------------------------------------------------------
# 6. PARALLEL SIDE AVENUE + 9m DENSE SIDE STREET T-JUNCTION (Rot 0=West, PI=East)
# -----------------------------------------------------------------------------
static func _build_side_t_9m(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadSideT9m")
	var b: Dictionary = ctx["b"]

	_add_sidewalk_pad(ctx, -32.0, -5.0, -32.0, 32.0, ["E"])
	_add_sidewalk_pad(ctx, 5.0, 32.0, -32.0, -4.5, ["W", "S"])
	_add_sidewalk_pad(ctx, 5.0, 32.0, 4.5, 32.0, ["W", "N"])

	_add_side_road_ns_markings(b, -32.0, -7.2, 5.0)
	_add_side_road_ns_markings(b, 7.2, 32.0, 5.0)
	_add_side_road_ew_markings(b, 7.5, 32.0, 4.5)
	_add_crosswalk_ew(b, 6.6, 4.0)

	# Marked curbside parking bays along the 9m side street & West avenue
	for px in [15.5, 22.0]:
		H.add_box(b, "mat_marking_white", Vector3(px, 0.009, 3.85), Vector3(5.2, 0.01, 0.10), 1.0)
		H.add_box(b, "mat_marking_white", Vector3(px - 2.6, 0.009, 3.15), Vector3(0.10, 0.01, 1.5), 1.0)
		H.add_box(b, "mat_marking_white", Vector3(px + 2.6, 0.009, 3.15), Vector3(0.10, 0.01, 1.5), 1.0)

	H.add_collider(ctx["body"], Vector3(-9.4, 2.5, 0.0), Vector3(1.0, 5.0, 64.0))

	_finalize_chunk(ctx, "road_side_t_9m", mats)


# -----------------------------------------------------------------------------
# 7. NW CORNER TURN (connects +X 12m Loop & +Z 10m Side Ave; Rot PI = SE)
# -----------------------------------------------------------------------------
static func _build_corner_nw_12m(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadCornerNW12m")
	var b: Dictionary = ctx["b"]

	_add_sidewalk_pad(ctx, -32.0, 32.0, -32.0, -6.0, ["S"])
	_add_sidewalk_pad(ctx, -32.0, -5.0, -6.0, 32.0, ["E"])
	_add_sidewalk_pad(ctx, 5.0, 32.0, 6.0, 32.0, ["W", "N"])

	_add_side_road_ew_markings(b, 8.5, 32.0, 6.0)
	_add_side_road_ns_markings(b, 8.5, 32.0, 5.0)
	_add_crosswalk_ew(b, 7.2, 5.4)
	_add_crosswalk_ns(b, 7.8, 4.4)

	H.add_collider(ctx["body"], Vector3(0.0, 2.5, -10.4), Vector3(64.0, 5.0, 1.0))
	H.add_collider(ctx["body"], Vector3(-9.4, 2.5, 0.0), Vector3(1.0, 5.0, 64.0))

	_finalize_chunk(ctx, "road_corner_nw_12m", mats)


# -----------------------------------------------------------------------------
# 8. NE CORNER TURN (connects -X 12m Loop & +Z 10m Side Ave; Rot PI = SW)
# -----------------------------------------------------------------------------
static func _build_corner_ne_12m(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadCornerNE12m")
	var b: Dictionary = ctx["b"]

	_add_sidewalk_pad(ctx, -32.0, 32.0, -32.0, -6.0, ["S"])
	_add_sidewalk_pad(ctx, 5.0, 32.0, -6.0, 32.0, ["W"])
	_add_sidewalk_pad(ctx, -32.0, -5.0, 6.0, 32.0, ["E", "N"])

	_add_side_road_ew_markings(b, -32.0, -8.5, 6.0)
	_add_side_road_ns_markings(b, 8.5, 32.0, 5.0)
	_add_crosswalk_ew(b, -7.2, 5.4)
	_add_crosswalk_ns(b, 7.8, 4.4)

	H.add_collider(ctx["body"], Vector3(0.0, 2.5, -10.4), Vector3(64.0, 5.0, 1.0))
	H.add_collider(ctx["body"], Vector3(9.4, 2.5, 0.0), Vector3(1.0, 5.0, 64.0))

	_finalize_chunk(ctx, "road_corner_ne_12m", mats)


# -----------------------------------------------------------------------------
# 9. OUTER SKYLINE SKIRT CHUNK (Non-playable horizon ground pad)
# -----------------------------------------------------------------------------
static func _build_skyline_skirt(mats: Dictionary) -> void:
	var ctx := _init_chunk("RoadSkylineSkirt")
	_finalize_chunk(ctx, "road_skyline_skirt", mats)
