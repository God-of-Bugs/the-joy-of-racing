## Modular chunk catalog & prop-composition helpers for Nayagarh Downtown (Day 1).
class_name NayagarhDowntownCatalog
extends RefCounted

const DT_ROAD_DIR := "res://game/world/downtown/roads/"
const DT_BLDG_DIR := "res://game/world/downtown/buildings/"
const DT_PROP_DIR := "res://game/world/downtown/props/"
const LEGACY_BLDG_DIR := "res://scene/nexus_street/buildings/"
const LEGACY_PROP_DIR := "res://scene/nexus_street/props/"


static func get_scene_paths() -> Dictionary:
	return {
		# Modular 64x64 Downtown Road Chunks
		"dt_road_ave_central": DT_ROAD_DIR + "road_main_avenue_central.tscn",
		"dt_road_int_12m": DT_ROAD_DIR + "road_main_intersection_12m.tscn",
		"dt_road_north_hub": DT_ROAD_DIR + "road_north_hub_plaza.tscn",
		"dt_road_south_gw": DT_ROAD_DIR + "road_south_gateway.tscn",
		"dt_road_side_t12": DT_ROAD_DIR + "road_side_t_12m.tscn",
		"dt_road_side_t9": DT_ROAD_DIR + "road_side_t_9m.tscn",
		"dt_road_corner_nw": DT_ROAD_DIR + "road_corner_nw_12m.tscn",
		"dt_road_corner_ne": DT_ROAD_DIR + "road_corner_ne_12m.tscn",
		"dt_road_skirt": DT_ROAD_DIR + "road_skyline_skirt.tscn",
		# Modern Indian Metropolitan Downtown Buildings
		"dt_surya_one": DT_BLDG_DIR + "bldg_surya_one_tower.tscn",
		"dt_mall": DT_BLDG_DIR + "bldg_nayagarh_central_mall.tscn",
		"dt_motors": DT_BLDG_DIR + "bldg_surya_motors_showroom.tscn",
		"dt_pragati": DT_BLDG_DIR + "bldg_pragati_tower.tscn",
		"dt_bharat_tech": DT_BLDG_DIR + "bldg_bharat_tech_plaza.tscn",
		"dt_corner_cafe": DT_BLDG_DIR + "bldg_deccan_corner_arcade.tscn",
		"dt_civic_hub": DT_BLDG_DIR + "bldg_civic_hub_pavilion.tscn",
		"dt_skyline_a": DT_BLDG_DIR + "bldg_skyline_backdrop_a.tscn",
		"dt_skyline_b": DT_BLDG_DIR + "bldg_skyline_backdrop_b.tscn",
		# Downtown Indian Street Furniture & Identity Props
		"dt_dual_lamp": DT_PROP_DIR + "prop_avenue_dual_lamp.tscn",
		"dt_single_lamp": DT_PROP_DIR + "prop_avenue_single_lamp.tscn",
		"dt_signal": DT_PROP_DIR + "prop_traffic_signal.tscn",
		"dt_gantry": DT_PROP_DIR + "prop_overhead_gantry.tscn",
		"dt_bus_shelter": DT_PROP_DIR + "prop_bus_shelter_nayagarh.tscn",
		"dt_auto": DT_PROP_DIR + "prop_auto_rickshaw.tscn",
		"dt_auto_sign": DT_PROP_DIR + "prop_auto_stand_sign.tscn",
		"dt_chai": DT_PROP_DIR + "prop_chai_vendor_kiosk.tscn",
		"dt_pole": DT_PROP_DIR + "prop_utility_pole_indian.tscn",
		"dt_wires": DT_PROP_DIR + "prop_wire_span_14m.tscn",
		"dt_barricade": DT_PROP_DIR + "prop_road_barricade.tscn",
		"dt_car_white": DT_PROP_DIR + "prop_parked_sedan_white.tscn",
		"dt_car_silver": DT_PROP_DIR + "prop_parked_sedan_silver.tscn",
		"dt_sign_50": DT_PROP_DIR + "prop_road_sign_50.tscn",
		"dt_sign_p": DT_PROP_DIR + "prop_road_sign_parking.tscn",
		"dt_bollard": DT_PROP_DIR + "prop_bollard_metro.tscn",
		# Reused verified assets from res://scene/nexus_street/
		"hero_verma": LEGACY_BLDG_DIR + "building_01_verma.tscn",
		"hero_apex": LEGACY_BLDG_DIR + "building_02_apex.tscn",
		"hero_sharma": LEGACY_BLDG_DIR + "building_03_sharma.tscn",
		"hero_nagrik": LEGACY_BLDG_DIR + "building_04_nagrik.tscn",
		"comm_cafe": LEGACY_BLDG_DIR + "building_comm_cafe.tscn",
		"comm_medical": LEGACY_BLDG_DIR + "building_comm_medical.tscn",
		"comm_hardware": LEGACY_BLDG_DIR + "building_comm_hardware.tscn",
		"corp_fincorp": LEGACY_BLDG_DIR + "building_corp_fincorp.tscn",
		"corp_infotech": LEGACY_BLDG_DIR + "building_corp_infotech.tscn",
		"tree": LEGACY_PROP_DIR + "urban_tree.tscn",
		"bench": LEGACY_PROP_DIR + "park_bench.tscn",
	}


static func is_small_prop(scene_key: String) -> bool:
	return scene_key in [
		"dt_dual_lamp", "dt_single_lamp", "dt_signal", "dt_bus_shelter",
		"dt_auto", "dt_auto_sign", "dt_chai", "dt_pole", "dt_wires",
		"dt_barricade", "dt_car_white", "dt_car_silver", "dt_sign_50",
		"dt_sign_p", "dt_bollard", "tree", "bench"
	]


static func is_road_or_horizon(scene_key: String) -> bool:
	return scene_key == "dt_surya_one" or scene_key == "dt_pragati" or scene_key == "dt_mall" or scene_key == "dt_civic_hub"


static func should_disable_shadow(scene_key: String) -> bool:
	return is_small_prop(scene_key) or scene_key.begins_with("dt_road_") or scene_key.begins_with("dt_skyline_") or scene_key == "dt_gantry"


static func place_item(scenes: Dictionary, parent: Node3D, key: String, pos: Vector3, rot_y: float = 0.0, scale_v: Vector3 = Vector3.ONE) -> Node3D:
	var ps: PackedScene = scenes.get(key)
	if not ps:
		return null
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	if scale_v != Vector3.ONE:
		inst.scale = scale_v
	_apply_culling_recursive(inst, key)
	parent.add_child(inst)
	return inst


static func _apply_culling_recursive(node: Node, scene_key: String) -> void:
	var vis_end := 100.0 if is_small_prop(scene_key) else (0.0 if is_road_or_horizon(scene_key) else (205.0 if scene_key.begins_with("dt_road_") or scene_key.begins_with("dt_skyline_") else 155.0))
	var no_shadow := should_disable_shadow(scene_key)
	for c in node.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if vis_end > 0.0 and mi.visibility_range_end <= 0.0:
				mi.visibility_range_end = vis_end
			if no_shadow:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif c.get_child_count() > 0:
			_apply_culling_recursive(c, scene_key)


static func populate_chunk(chunk: Node3D, coords: Vector2i, scenes: Dictionary) -> void:
	var cx := coords.x
	var cz := coords.y

	if abs(cx) > 1 or abs(cz) > 2:
		_populate_skyline_skirt(chunk, coords, scenes)
		return

	if cx == 0:
		match cz:
			-2: _populate_north_hub(chunk, scenes)
			-1: _populate_north_intersection(chunk, scenes)
			0: _populate_central_avenue(chunk, scenes)
			1: _populate_south_intersection(chunk, scenes)
			2: _populate_south_gateway(chunk, scenes)
		return

	var is_east := (cx == 1)
	match cz:
		-2: _populate_outer_corner(chunk, is_east, true, scenes)
		2: _populate_outer_corner(chunk, is_east, false, scenes)
		0: _populate_central_side_street(chunk, is_east, scenes)
		-1, 1: _populate_cross_side_t(chunk, is_east, cz, scenes)


# -----------------------------------------------------------------------------
# MAIN AVENUE CHUNKS (cx == 0)
# -----------------------------------------------------------------------------

static func _populate_north_hub(chunk: Node3D, s: Dictionary) -> void:
	place_item(s, chunk, "dt_road_north_hub", Vector3.ZERO)
	# Landmark Civic & Metro Hub Pavilion facing South (+Z) across North Plaza
	place_item(s, chunk, "dt_civic_hub", Vector3(0.0, 0.14, -20.5), -PI * 0.5)
	place_item(s, chunk, "dt_pragati", Vector3(-14.0, 0.14, 21.0), 0.0)
	place_item(s, chunk, "dt_bharat_tech", Vector3(14.0, 0.14, 21.0), PI)

	place_item(s, chunk, "dt_bus_shelter", Vector3(10.0, 0.14, 20.5), PI)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, 21.5), 0.0)
	place_item(s, chunk, "dt_signal", Vector3(-10.0, 0.14, 7.6), 0.0)
	place_item(s, chunk, "dt_signal", Vector3(10.0, 0.14, 7.6), PI)
	place_item(s, chunk, "dt_single_lamp", Vector3(-22.0, 0.14, -6.8), -PI * 0.5)
	place_item(s, chunk, "dt_single_lamp", Vector3(22.0, 0.14, -6.8), -PI * 0.5)

	for tx in [-24.0, 24.0]:
		place_item(s, chunk, "tree", Vector3(tx, 0.14, -14.0))
		place_item(s, chunk, "tree", Vector3(tx * 0.85, 0.14, -19.0), 0.0, Vector3.ONE * 0.92)
		place_item(s, chunk, "bench", Vector3(tx * 0.48, 0.14, -10.5), -PI * 0.5)
	for bx in [-10.0, -6.0, 6.0, 10.0]:
		place_item(s, chunk, "dt_bollard", Vector3(bx, 0.14, -6.5))
	for tz in [12.0, 28.5]:
		place_item(s, chunk, "tree", Vector3(-10.2, 0.14, tz))
		place_item(s, chunk, "tree", Vector3(10.2, 0.14, tz))


static func _populate_north_intersection(chunk: Node3D, s: Dictionary) -> void:
	place_item(s, chunk, "dt_road_int_12m", Vector3.ZERO)
	# 54m Surya One Landmark Skyscraper (NW), Surya Motors Showroom (NE), Corner Cafe (SW), Fincorp (SE)
	place_item(s, chunk, "dt_surya_one", Vector3(-14.0, 0.14, -21.0), 0.0)
	place_item(s, chunk, "dt_motors", Vector3(14.0, 0.14, -21.0), PI)
	place_item(s, chunk, "dt_corner_cafe", Vector3(-14.0, 0.14, 10.0), PI * 0.5)
	place_item(s, chunk, "corp_fincorp", Vector3(14.0, 0.14, 21.0), PI)

	_add_four_way_signals(chunk, s, 10.0, 7.8)
	place_item(s, chunk, "dt_gantry", Vector3(0.0, 0.14, 18.0), 0.0)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, -21.5), 0.0)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, 21.5), 0.0)
	for cx_s in [-10.2, 10.2]:
		for cz_s in [-27.5, 28.5]:
			place_item(s, chunk, "tree", Vector3(cx_s, 0.14, cz_s))
		for cz_b in [-10.4, 10.4]:
			place_item(s, chunk, "dt_bollard", Vector3(cx_s, 0.14, cz_b))


static func _populate_central_avenue(chunk: Node3D, s: Dictionary) -> void:
	place_item(s, chunk, "dt_road_ave_central", Vector3.ZERO)
	place_item(s, chunk, "dt_pragati", Vector3(-14.0, 0.14, -20.0), 0.0)
	place_item(s, chunk, "dt_bharat_tech", Vector3(-14.0, 0.14, 20.0), 0.0)
	place_item(s, chunk, "corp_infotech", Vector3(14.0, 0.14, -20.0), PI)
	place_item(s, chunk, "dt_mall", Vector3(14.0, 0.14, 20.0), PI)

	# Transit Bus Stop, Auto-Rickshaw Stand, Chai Kiosk, Overhead Gantry
	place_item(s, chunk, "dt_bus_shelter", Vector3(-10.0, 0.14, -18.0), 0.0)
	place_item(s, chunk, "dt_auto_sign", Vector3(9.6, 0.14, -9.8), -PI * 0.5)
	place_item(s, chunk, "dt_auto", Vector3(7.9, 0.0, -13.2), 0.0)
	place_item(s, chunk, "dt_auto", Vector3(7.9, 0.0, -17.2), 0.0)
	place_item(s, chunk, "dt_chai", Vector3(12.5, 0.14, -6.5), PI)

	place_item(s, chunk, "dt_gantry", Vector3(0.0, 0.14, -25.0), 0.0)
	place_item(s, chunk, "dt_sign_50", Vector3(-9.5, 0.14, 12.2), 0.0)
	place_item(s, chunk, "dt_sign_50", Vector3(9.5, 0.14, -25.5), PI)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, -20.5), 0.0)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, 20.5), 0.0)

	for sx in [-10.2, 10.2]:
		for sz in [-28.0, 28.0, -7.2, 7.2]:
			if not (sx > 0.0 and sz < 0.0 and absf(sz + 7.2) < 1.0):
				place_item(s, chunk, "tree", Vector3(sx, 0.14, sz))


static func _populate_south_intersection(chunk: Node3D, s: Dictionary) -> void:
	place_item(s, chunk, "dt_road_int_12m", Vector3.ZERO)
	# Note: hero_nagrik faces -X by default, so rot PI makes it face +X across Main Ave
	place_item(s, chunk, "hero_nagrik", Vector3(-14.0, 0.14, -21.0), PI)
	place_item(s, chunk, "dt_corner_cafe", Vector3(14.0, 0.14, -10.0), -PI * 0.5)
	place_item(s, chunk, "hero_apex", Vector3(-14.0, 0.14, 21.0), 0.0)
	place_item(s, chunk, "dt_bharat_tech", Vector3(14.0, 0.14, 21.0), PI)

	_add_four_way_signals(chunk, s, 10.0, 7.8)
	place_item(s, chunk, "dt_bus_shelter", Vector3(10.0, 0.14, 20.5), PI)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, -21.5), 0.0)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, 21.5), 0.0)
	for cx_s in [-10.2, 10.2]:
		for cz_s in [-27.5, 28.5]:
			place_item(s, chunk, "tree", Vector3(cx_s, 0.14, cz_s))


static func _populate_south_gateway(chunk: Node3D, s: Dictionary) -> void:
	place_item(s, chunk, "dt_road_south_gw", Vector3.ZERO)
	place_item(s, chunk, "corp_fincorp", Vector3(-14.0, 0.14, -21.0), 0.0)
	place_item(s, chunk, "dt_pragati", Vector3(14.0, 0.14, -21.0), PI)

	# Visual road closure barricades + skyline towers along South Gateway edge
	for bx in [-5.8, 0.0, 5.8, -19.0, 19.0]:
		place_item(s, chunk, "dt_barricade", Vector3(bx, 0.14, 9.8), 0.0)
	place_item(s, chunk, "dt_skyline_a", Vector3(0.0, 0.14, 12.2), PI * 0.5)
	place_item(s, chunk, "dt_skyline_b", Vector3(-22.0, 0.14, 12.6), PI * 0.5)
	place_item(s, chunk, "dt_skyline_b", Vector3(22.0, 0.14, 12.6), PI * 0.5)

	place_item(s, chunk, "dt_signal", Vector3(-10.0, 0.14, -7.6), 0.0)
	place_item(s, chunk, "dt_signal", Vector3(10.0, 0.14, -7.6), PI)
	place_item(s, chunk, "dt_dual_lamp", Vector3(0.0, 0.18, -21.5), 0.0)
	place_item(s, chunk, "dt_single_lamp", Vector3(-20.0, 0.14, 6.8), PI * 0.5)
	place_item(s, chunk, "dt_single_lamp", Vector3(20.0, 0.14, 6.8), PI * 0.5)


static func _add_four_way_signals(chunk: Node3D, s: Dictionary, sx: float, sz: float) -> void:
	place_item(s, chunk, "dt_signal", Vector3(-sx, 0.14, sz), 0.0)
	place_item(s, chunk, "dt_signal", Vector3(sx, 0.14, -sz), PI)
	place_item(s, chunk, "dt_signal", Vector3(-sx - 0.4, 0.14, -sz + 0.4), -PI * 0.5)
	place_item(s, chunk, "dt_signal", Vector3(sx + 0.4, 0.14, sz - 0.4), PI * 0.5)


# -----------------------------------------------------------------------------
# DENSE SIDE STREETS & PARALLEL AVENUES (cx == -1 West, cx == +1 East)
# -----------------------------------------------------------------------------

static func _populate_central_side_street(chunk: Node3D, is_east: bool, s: Dictionary) -> void:
	var sub := Node3D.new()
	sub.name = "SideStreetContainer"
	if is_east:
		sub.rotation.y = PI
	chunk.add_child(sub)

	place_item(s, sub, "dt_road_side_t9", Vector3.ZERO)

	if not is_east:
		# West Cafe & Bazaar Lane (-1, 0)
		place_item(s, sub, "comm_cafe", Vector3(-8.6, 0.14, -21.0), 0.0)
		place_item(s, sub, "hero_verma", Vector3(-8.6, 0.14, 0.0), 0.0)
		place_item(s, sub, "comm_medical", Vector3(-8.6, 0.14, 21.0), 0.0)
		place_item(s, sub, "dt_corner_cafe", Vector3(8.5, 0.14, -8.0), -PI * 0.5)
		place_item(s, sub, "hero_sharma", Vector3(19.5, 0.14, 8.0), -PI * 0.5)
		place_item(s, sub, "dt_chai", Vector3(7.4, 0.14, 15.0), PI)
	else:
		# East Tech & Auto Side Street (+1, 0) (rotated PI into world!)
		place_item(s, sub, "comm_hardware", Vector3(-8.6, 0.14, -21.0), 0.0)
		place_item(s, sub, "hero_apex", Vector3(-8.6, 0.14, 0.0), 0.0)
		place_item(s, sub, "hero_nagrik", Vector3(-8.6, 0.14, 21.0), PI)
		place_item(s, sub, "dt_bharat_tech", Vector3(20.0, 0.14, -8.0), -PI * 0.5)
		place_item(s, sub, "comm_cafe", Vector3(20.0, 0.14, 8.0), PI * 0.5)
		place_item(s, sub, "dt_auto_sign", Vector3(7.4, 0.14, 12.5), PI)
		place_item(s, sub, "dt_auto", Vector3(4.3, 0.0, 16.0), 0.0)

	# Overhead Electricity Poles & Catenary Wire Spans across 9m side street & 10m side avenue
	for px in [14.5, 25.5]:
		place_item(s, sub, "dt_pole", Vector3(px, 0.14, -5.2), -PI * 0.5)
		place_item(s, sub, "dt_pole", Vector3(px, 0.14, 5.2), PI * 0.5)
		place_item(s, sub, "dt_wires", Vector3(px, 0.14, 0.0), PI * 0.5, Vector3(0.75, 1.0, 1.0))

	for pz in [-16.0, 16.0]:
		place_item(s, sub, "dt_pole", Vector3(-5.6, 0.14, pz), 0.0)
		place_item(s, sub, "dt_pole", Vector3(5.6, 0.14, pz), PI)
		place_item(s, sub, "dt_wires", Vector3(0.0, 0.14, pz), 0.0, Vector3(0.80, 1.0, 1.0))

	# Parked cars tucked cleanly into marked curbside bays (leaving 6.8m clear lane!)
	place_item(s, sub, "dt_car_white", Vector3(15.5, 0.0, 3.48), PI * 0.5)
	place_item(s, sub, "dt_car_silver", Vector3(22.0, 0.0, 3.48), PI * 0.5)
	place_item(s, sub, "dt_sign_p", Vector3(12.2, 0.14, 5.2), 0.0)

	# Lamps & urban trees
	for lz in [-24.0, 24.0]:
		place_item(s, sub, "dt_single_lamp", Vector3(-5.5, 0.14, lz), 0.0)
		place_item(s, sub, "dt_single_lamp", Vector3(5.5, 0.14, lz), PI)
	place_item(s, sub, "tree", Vector3(-6.2, 0.14, -9.5))
	place_item(s, sub, "tree", Vector3(-6.2, 0.14, 10.5))
	place_item(s, sub, "tree", Vector3(6.8, 0.14, -10.5))


static func _populate_cross_side_t(chunk: Node3D, is_east: bool, cz: int, s: Dictionary) -> void:
	var sub := Node3D.new()
	sub.name = "CrossSideTContainer"
	if is_east:
		sub.rotation.y = PI
	chunk.add_child(sub)

	place_item(s, sub, "dt_road_side_t12", Vector3.ZERO)

	if not is_east and cz == -1:
		# (-1, -1) NW Plaza & Corner Arcade
		place_item(s, sub, "hero_apex", Vector3(-8.6, 0.14, -21.0), 0.0)
		place_item(s, sub, "comm_cafe", Vector3(-8.6, 0.14, 0.0), 0.0)
		place_item(s, sub, "hero_verma", Vector3(-8.6, 0.14, 21.0), 0.0)
		place_item(s, sub, "dt_corner_cafe", Vector3(8.5, 0.14, -10.0), -PI * 0.5)
		place_item(s, sub, "corp_infotech", Vector3(20.0, 0.14, 10.0), PI * 0.5)
		place_item(s, sub, "dt_auto_sign", Vector3(6.8, 0.14, 14.0), PI)
		place_item(s, sub, "dt_auto", Vector3(3.9, 0.0, 17.5), 0.0)
	else:
		place_item(s, sub, "corp_infotech", Vector3(-8.6, 0.14, -21.0), 0.0)
		place_item(s, sub, "comm_hardware", Vector3(-8.6, 0.14, 0.0), 0.0)
		place_item(s, sub, "comm_medical", Vector3(-8.6, 0.14, 21.0), 0.0)
		place_item(s, sub, "hero_verma", Vector3(20.0, 0.14, -10.0), -PI * 0.5)
		place_item(s, sub, "dt_corner_cafe", Vector3(8.5, 0.14, 10.0), PI)

	for pz in [-18.0, 18.0]:
		place_item(s, sub, "dt_pole", Vector3(-5.6, 0.14, pz), 0.0)
		place_item(s, sub, "dt_pole", Vector3(5.6, 0.14, pz), PI)
		place_item(s, sub, "dt_wires", Vector3(0.0, 0.14, pz), 0.0, Vector3(0.80, 1.0, 1.0))
		place_item(s, sub, "dt_single_lamp", Vector3(-5.5, 0.14, pz - 4.5), 0.0)
		place_item(s, sub, "dt_single_lamp", Vector3(5.5, 0.14, pz + 4.5), PI)

	place_item(s, sub, "dt_single_lamp", Vector3(19.0, 0.14, -6.5), -PI * 0.5)
	place_item(s, sub, "tree", Vector3(-6.2, 0.14, -11.0))
	place_item(s, sub, "tree", Vector3(-6.2, 0.14, 11.0))


static func _populate_outer_corner(chunk: Node3D, is_east: bool, is_north: bool, s: Dictionary) -> void:
	var sub := Node3D.new()
	sub.name = "OuterCornerContainer"

	#NW=(-1,-2): dt_road_corner_nw rot 0; SE=(+1,+2): dt_road_corner_nw rot PI
	#NE=(+1,-2): dt_road_corner_ne rot 0; SW=(-1,+2): dt_road_corner_ne rot PI
	var use_nw := (not is_east and is_north) or (is_east and not is_north)
	var flip_pi := (not is_north)
	if flip_pi:
		sub.rotation.y = PI
	chunk.add_child(sub)

	if use_nw:
		place_item(s, sub, "dt_road_corner_nw", Vector3.ZERO)
		# Outer North & West boundaries + Inner SE corner building
		place_item(s, sub, "corp_fincorp", Vector3(19.0, 0.14, -10.0), -PI * 0.5)
		place_item(s, sub, "hero_apex", Vector3(-8.6, 0.14, 18.0), 0.0)
		place_item(s, sub, "dt_corner_cafe", Vector3(8.5, 0.14, 10.0), PI)
		for bx in [-1.5, 5.0]:
			place_item(s, sub, "dt_barricade", Vector3(bx, 0.14, -9.6), 0.0)
		for bz in [-1.5, 5.0]:
			place_item(s, sub, "dt_barricade", Vector3(-8.6, 0.14, bz), PI * 0.5)
		place_item(s, sub, "dt_single_lamp", Vector3(-5.5, 0.14, 20.0), 0.0)
		place_item(s, sub, "dt_single_lamp", Vector3(20.0, 0.14, -6.5), -PI * 0.5)
	else:
		place_item(s, sub, "dt_road_corner_ne", Vector3.ZERO)
		place_item(s, sub, "corp_infotech", Vector3(-19.0, 0.14, -10.0), -PI * 0.5)
		place_item(s, sub, "comm_cafe", Vector3(8.6, 0.14, 18.0), PI)
		place_item(s, sub, "dt_corner_cafe", Vector3(-8.5, 0.14, 10.0), PI * 0.5)
		for bx in [-5.0, 1.5]:
			place_item(s, sub, "dt_barricade", Vector3(bx, 0.14, -9.6), 0.0)
		for bz in [-1.5, 5.0]:
			place_item(s, sub, "dt_barricade", Vector3(8.6, 0.14, bz), PI * 0.5)
		place_item(s, sub, "dt_single_lamp", Vector3(5.5, 0.14, 20.0), PI)
		place_item(s, sub, "dt_single_lamp", Vector3(-20.0, 0.14, -6.5), -PI * 0.5)


static func _populate_skyline_skirt(chunk: Node3D, coords: Vector2i, s: Dictionary) -> void:
	place_item(s, chunk, "dt_road_skirt", Vector3.ZERO)
	var h := absi((coords.x * 73856093) ^ (coords.y * 19349663))
	var k0 := "dt_skyline_a" if (h % 2 == 0) else "dt_skyline_b"
	var k1 := "dt_skyline_b" if (h % 2 == 0) else "dt_skyline_a"
	if abs(coords.x) >= 2:
		var rot := PI if coords.x > 0 else 0.0
		var xp := -8.0 if coords.x > 0 else 8.0
		place_item(s, chunk, k0, Vector3(xp, 0.0, -15.0), rot)
		place_item(s, chunk, k1, Vector3(xp, 0.0, 15.0), rot)
	else:
		var rot := PI * 0.5 if coords.y > 0 else -PI * 0.5
		var zp := -8.0 if coords.y > 0 else 8.0
		place_item(s, chunk, k0, Vector3(-15.0, 0.0, zp), rot)
		place_item(s, chunk, k1, Vector3(15.0, 0.0, zp), rot)
