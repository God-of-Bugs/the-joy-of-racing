## Modern Indian metropolitan building & landmark PackedScene builders for Nayagarh Downtown.
class_name DowntownBuildingBuilder
extends RefCounted

const H := preload("res://game/world/downtown/builders/downtown_mesh_helper.gd")
const MESH_DIR := "res://game/world/downtown/assets/meshes/"
const BLDG_DIR := "res://game/world/downtown/buildings/"


static func build_all(mats: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BLDG_DIR))
	_build_surya_one_tower(mats)
	_build_nayagarh_central_mall(mats)
	_build_surya_motors_showroom(mats)
	_build_pragati_tower(mats)
	_build_bharat_tech_plaza(mats)
	_build_deccan_corner_arcade(mats)
	_build_civic_hub_pavilion(mats)
	_build_skyline_backdrop_a(mats)
	_build_skyline_backdrop_b(mats)


static func _finalize_bldg(root: Node3D, b: Dictionary, mats: Dictionary, slug: String, cast_shadow: bool = true) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "BuildingMesh"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = H.commit_and_save_mesh(b, mats, MESH_DIR + slug + ".res")
	root.add_child(mi)
	H.save_scene(root, BLDG_DIR + slug + ".tscn")


static func _add_lobby_canopy(b: Dictionary, x_front: float, cz: float, width_z: float, y_pos: float, proj_x: float = 2.6, mat_body: String = "mat_acp_charcoal") -> void:
	H.add_box(b, mat_body, Vector3(x_front + proj_x * 0.5, y_pos, cz), Vector3(proj_x, 0.28, width_z), 2.0)
	H.add_box(b, "mat_metal_steel", Vector3(x_front + proj_x * 0.5, y_pos + 0.16, cz), Vector3(proj_x + 0.08, 0.06, width_z + 0.08), 1.5)
	H.add_box(b, "mat_interior_warm_lit", Vector3(x_front + proj_x * 0.45, y_pos - 0.15, cz), Vector3(proj_x * 0.65, 0.04, width_z * 0.72), 1.5)


static func _add_curtain_tower_tier(
	b: Dictionary,
	x0: float,
	x1: float,
	z_w: float,
	y_bot: float,
	y_top: float,
	mullion_mat: String,
	accent_mat: String,
	add_night_windows: bool = true
) -> void:
	var cx := (x0 + x1) * 0.5
	var dx := x1 - x0
	var h := y_top - y_bot
	var cy := (y_bot + y_top) * 0.5

	# Core glazed curtain-wall volume
	H.add_box(b, "mat_curtain_wall", Vector3(cx, cy, 0.0), Vector3(dx, h, z_w), 4.2)

	# Structural corner & mid-span ACP piers for genuine depth
	for pz in [-z_w * 0.5 + 0.35, z_w * 0.5 - 0.35]:
		H.add_box(b, accent_mat, Vector3(x1 + 0.08, cy, pz), Vector3(0.45, h, 0.72), 2.2)
		H.add_box(b, accent_mat, Vector3(x0 - 0.08, cy, pz), Vector3(0.45, h, 0.72), 2.2)

	# Vertical metallic louver fins on front & rear faces
	var bay_step := 3.4
	var z_cur := -z_w * 0.5 + 2.2
	while z_cur <= z_w * 0.5 - 2.0:
		H.add_box(b, mullion_mat, Vector3(x1 + 0.12, cy, z_cur), Vector3(0.28, h, 0.18), 1.5)
		H.add_box(b, mullion_mat, Vector3(x0 - 0.12, cy, z_cur), Vector3(0.28, h, 0.18), 1.5)
		z_cur += bay_step

	# Horizontal floor slab accent bands & selective night-lit upper office strips (never on ground floor!)
	var floor_h := 3.6
	var fy := y_bot + floor_h
	var fl := 0
	while fy < y_top - 0.5:
		H.add_box(b, accent_mat, Vector3(cx, fy, 0.0), Vector3(dx + 0.24, 0.36, z_w + 0.24), 2.4)
		if add_night_windows and fy >= 6.8 and (fl % 2 == 0 or fl % 3 == 0):
			var lit_mat := "mat_window_lit_cool" if (fl % 2 == 0) else "mat_window_lit_warm"
			var strip_w := z_w * 0.22
			var off_z := (-z_w * 0.22) if (fl % 3 == 0) else (z_w * 0.20)
			H.add_box(b, lit_mat, Vector3(x1 + 0.008, fy - 1.65, off_z), Vector3(0.015, 1.35, strip_w), 1.5)
			H.add_box(b, lit_mat, Vector3(x0 - 0.008, fy - 1.65, -off_z), Vector3(0.015, 1.35, strip_w), 1.5)
		fy += floor_h
		fl += 1


# -----------------------------------------------------------------------------
# 1. LANDMARK TOWER: SURYA ONE (54m Stepped Glass Skyscraper, 22m wide x 17m deep)
# -----------------------------------------------------------------------------
static func _build_surya_one_tower(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_SuryaOneTower"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}

	var w := 22.0
	var d := 17.0
	var pod_h := 7.2
	var mid_top := 32.4
	var crown_top := 46.8

	# Podium (double-height granite & glazed lobby)
	H.add_box(b, "mat_granite_dark", Vector3(-d * 0.5, 0.16, 0.0), Vector3(d + 0.8, 0.32, w + 0.6), 2.0)
	H.add_box(b, "mat_acp_charcoal", Vector3(-d * 0.5, pod_h * 0.5, 0.0), Vector3(d - 0.6, pod_h, w - 0.4), 2.6)
	H.add_box(b, "mat_glass_shopfront", Vector3(-0.35, 3.2, 0.0), Vector3(0.08, 5.4, w - 3.6), 2.0)
	H.add_box(b, "mat_interior_cool_lit", Vector3(-1.4, 5.4, 0.0), Vector3(1.4, 0.14, w - 5.0), 1.5)
	for cz in [-9.6, -4.8, 4.8, 9.6]:
		H.add_box(b, "mat_granite_dark", Vector3(-0.15, pod_h * 0.5, cz), Vector3(0.95, pod_h, 1.1), 2.0)
	_add_lobby_canopy(b, 0.0, 0.0, 11.0, 5.2, 2.8, "mat_acp_charcoal")

	# Tower Lower Shaft (7.2m -> 32.4m) & Stepped Upper Shaft (32.4m -> 46.8m)
	_add_curtain_tower_tier(b, -d + 1.0, -0.4, w - 1.2, pod_h, mid_top, "mat_metal_steel", "mat_acp_charcoal")
	_add_curtain_tower_tier(b, -d + 2.4, -1.6, w - 4.4, mid_top, crown_top, "mat_metal_steel", "mat_acp_silver")

	# Architectural Crown Fin + Signboard + Spire & Aviation Beacon (54m total!)
	H.add_box(b, "mat_acp_charcoal", Vector3(-d * 0.5, crown_top + 1.4, 0.0), Vector3(8.5, 2.8, 12.0), 2.2)
	H.add_box(b, "mat_metal_steel", Vector3(-2.6, crown_top + 2.2, 0.0), Vector3(0.35, 4.4, 15.0), 1.5)
	H.add_box(b, "mat_metal_dark", Vector3(-0.08, pod_h - 0.65, 0.0), Vector3(0.22, 1.3, 8.2), 1.0)
	H.add_uv_panel_x(b, "mat_sign_surya_tower", Vector3(0.05, pod_h - 0.65, 0.0), 8.0, 1.18, 1.0)
	H.add_box(b, "mat_metal_dark", Vector3(-1.35, crown_top + 1.4, 0.0), Vector3(0.22, 1.5, 9.6), 1.0)
	H.add_uv_panel_x(b, "mat_sign_surya_tower", Vector3(-1.22, crown_top + 1.4, 0.0), 9.4, 1.38, 1.0)

	H.add_tapered_cylinder(b, "mat_metal_steel", Vector3(-d * 0.5, crown_top + 2.8, 0.0), Vector3(-d * 0.5, 54.0, 0.0), 0.14, 0.05, 8)
	H.add_box(b, "mat_beacon_red", Vector3(-d * 0.5, 54.15, 0.0), Vector3(0.26, 0.26, 0.26), 1.0)

	H.add_collider(body, Vector3(-d * 0.5, crown_top * 0.5, 0.0), Vector3(d, crown_top, w))
	_finalize_bldg(root, b, mats, "bldg_surya_one_tower")


# -----------------------------------------------------------------------------
# 2. LANDMARK MALL: NAYAGARH CENTRAL (23m Wide x 16m Deep Shopping Complex, 21m H)
# -----------------------------------------------------------------------------
static func _build_nayagarh_central_mall(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_NayagarhCentralMall"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}

	var w := 23.0
	var d := 16.0
	var gf_h := 5.6
	var total_h := 20.5

	# Granite plaza plinth & recessed colonnade arcade
	H.add_box(b, "mat_granite_dark", Vector3(-d * 0.5, 0.12, 0.0), Vector3(d + 0.5, 0.24, w + 0.4), 2.2)
	# Recessed ground floor body behind 2.4m deep pedestrian arcade!
	H.add_box(b, "mat_acp_charcoal", Vector3(-d * 0.5 - 1.2, gf_h * 0.5, 0.0), Vector3(d - 2.4, gf_h, w), 2.8)
	# Upper shopping floors overhanging the colonnade cleanly
	H.add_box(b, "mat_acp_silver", Vector3(-d * 0.5, gf_h + (total_h - gf_h) * 0.5, 0.0), Vector3(d, total_h - gf_h, w), 2.8)

	# Colonnade columns along front (X = -0.5)
	for cz in [-10.6, -4.6, 4.6, 10.6]:
		H.add_box(b, "mat_acp_bronze", Vector3(-0.55, gf_h * 0.5, cz), Vector3(0.85, gf_h, 0.90), 1.8)

	# Illuminated shopfront glazing inside arcade wings
	H.add_box(b, "mat_glass_shopfront", Vector3(-2.35, 2.5, -7.6), Vector3(0.06, 4.4, 5.2), 2.0)
	H.add_box(b, "mat_glass_shopfront", Vector3(-2.35, 2.5, 7.6), Vector3(0.06, 4.4, 5.2), 2.0)
	H.add_box(b, "mat_interior_warm_lit", Vector3(-3.0, 4.3, -7.6), Vector3(0.8, 0.14, 4.8), 1.5)
	H.add_box(b, "mat_interior_warm_lit", Vector3(-3.0, 4.3, 7.6), Vector3(0.8, 0.14, 4.8), 1.5)

	# Central Double-Height Glazed Mall Atrium Portal
	H.add_box(b, "mat_curtain_wall", Vector3(-0.4, 8.2, 0.0), Vector3(1.2, 15.8, 8.2), 3.6)
	H.add_box(b, "mat_interior_warm_lit", Vector3(-0.9, 6.2, 0.0), Vector3(0.6, 0.18, 7.2), 1.5)
	_add_lobby_canopy(b, 0.2, 0.0, 9.2, 5.4, 2.5, "mat_acp_bronze")

	# Upper retail facade curtain bands & bronze louvers
	for side_z in [-7.6, 7.6]:
		H.add_box(b, "mat_curtain_wall", Vector3(0.05, 11.2, side_z), Vector3(0.16, 4.8, 5.4), 3.6)
		H.add_box(b, "mat_jaali_sandstone", Vector3(0.14, 16.6, side_z), Vector3(0.24, 3.6, 5.6), 2.0)

	# Main bilingual mall fascia signboard
	H.add_box(b, "mat_metal_dark", Vector3(0.32, 17.6, 0.0), Vector3(0.24, 2.25, 12.2), 1.0)
	H.add_uv_panel_x(b, "mat_sign_nayagarh_mall", Vector3(0.46, 17.6, 0.0), 11.8, 2.05, 1.0)

	# Rooftop parapet & chillers
	H.add_box(b, "mat_acp_charcoal", Vector3(-0.22, total_h + 0.65, 0.0), Vector3(0.44, 1.3, w + 0.2), 2.5)
	H.add_box(b, "mat_metal_steel", Vector3(-8.5, total_h + 1.1, -5.0), Vector3(4.0, 2.2, 5.0), 2.0)
	H.add_box(b, "mat_metal_steel", Vector3(-8.5, total_h + 1.1, 5.0), Vector3(4.0, 2.2, 5.0), 2.0)

	# Collision matches main envelope + colonnade piers cleanly
	H.add_collider(body, Vector3(-d * 0.5 - 1.2, gf_h * 0.5, 0.0), Vector3(d - 2.4, gf_h, w))
	H.add_collider(body, Vector3(-d * 0.5, gf_h + (total_h - gf_h) * 0.5, 0.0), Vector3(d, total_h - gf_h, w))
	for cz in [-10.6, -4.6, 4.6, 10.6]:
		H.add_collider(body, Vector3(-0.55, gf_h * 0.5, cz), Vector3(0.9, gf_h, 0.95))

	_finalize_bldg(root, b, mats, "bldg_nayagarh_central_mall")


# -----------------------------------------------------------------------------
# 3. PREMIUM AUTO SHOWROOM: SURYA MOTORS (22m Wide x 16m Deep, 24m H)
# -----------------------------------------------------------------------------
static func _build_surya_motors_showroom(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_SuryaMotorsShowroom"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}

	var w := 22.0
	var d := 16.0
	var show_h := 5.6
	var total_h := 24.0

	# Showroom double-height glazed hall with visible display cars inside!
	H.add_box(b, "mat_granite_dark", Vector3(-d * 0.5, 0.12, 0.0), Vector3(d + 0.4, 0.24, w + 0.4), 2.0)
	H.add_box(b, "mat_acp_charcoal", Vector3(-d * 0.5 - 2.4, show_h * 0.5, 0.0), Vector3(d - 4.8, show_h, w), 2.6)
	# Interior showroom bright ceiling & display plinths + stylized showroom car silhouettes
	H.add_box(b, "mat_interior_cool_lit", Vector3(-2.6, show_h - 0.35, 0.0), Vector3(4.2, 0.12, w - 2.4), 1.5)
	for cz in [-5.2, 5.2]:
		var car_mat := "mat_car_white" if cz < 0.0 else "mat_car_silver"
		H.add_box(b, "mat_acp_silver", Vector3(-2.6, 0.34, cz), Vector3(3.4, 0.20, 5.2), 1.5)
		H.add_box(b, car_mat, Vector3(-2.6, 0.72, cz), Vector3(1.85, 0.54, 4.2), 1.5)
		H.add_box(b, "mat_curtain_wall", Vector3(-2.6, 1.18, cz), Vector3(1.50, 0.42, 2.1), 1.5)
	# Floor-to-ceiling clear showroom glass front
	H.add_box(b, "mat_glass_shopfront", Vector3(-0.22, show_h * 0.5, 0.0), Vector3(0.04, show_h - 0.6, w - 1.8), 1.8)
	for mz in [-10.4, -3.5, 3.5, 10.4]:
		H.add_box(b, "mat_acp_charcoal", Vector3(-0.2, show_h * 0.5, mz), Vector3(0.45, show_h, 0.65), 1.5)

	_add_lobby_canopy(b, 0.0, 0.0, w - 1.2, show_h + 0.1, 2.2, "mat_acp_charcoal")
	H.add_box(b, "mat_metal_dark", Vector3(0.14, show_h + 0.85, 0.0), Vector3(0.22, 1.25, 8.6), 1.0)
	H.add_uv_panel_x(b, "mat_sign_surya_motors", Vector3(0.26, show_h + 0.85, 0.0), 8.4, 1.15, 1.0)

	# Upper commercial tower floors
	_add_curtain_tower_tier(b, -d, -0.4, w - 0.6, show_h + 0.2, total_h, "mat_acp_bronze", "mat_acp_charcoal")
	H.add_box(b, "mat_acp_charcoal", Vector3(-d * 0.5, total_h + 0.55, 0.0), Vector3(d, 1.1, w), 2.5)

	H.add_collider(body, Vector3(-d * 0.5, total_h * 0.5, 0.0), Vector3(d, total_h, w))
	_finalize_bldg(root, b, mats, "bldg_surya_motors_showroom")


# -----------------------------------------------------------------------------
# 4. CORPORATE BANK TOWER: PRAGATI TOWER (22m Wide x 16m Deep, 38m Jaali + Glass)
# -----------------------------------------------------------------------------
static func _build_pragati_tower(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_PragatiTower"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}

	var w := 22.0
	var d := 16.0
	var gf_h := 5.2
	var total_h := 38.0

	H.add_box(b, "mat_granite_dark", Vector3(-d * 0.5, 0.14, 0.0), Vector3(d + 0.5, 0.28, w + 0.5), 2.0)
	H.add_box(b, "mat_granite_dark", Vector3(-d * 0.5, gf_h * 0.5, 0.0), Vector3(d - 0.4, gf_h, w), 2.4)
	H.add_box(b, "mat_glass_shopfront", Vector3(-0.35, 2.4, 0.0), Vector3(0.06, 4.2, w - 4.0), 1.8)
	H.add_box(b, "mat_interior_warm_lit", Vector3(-1.2, 4.1, 0.0), Vector3(0.9, 0.14, w - 5.2), 1.5)
	_add_lobby_canopy(b, 0.0, 0.0, 10.0, gf_h - 0.2, 2.4, "mat_acp_bronze")

	H.add_box(b, "mat_metal_dark", Vector3(0.12, gf_h + 0.72, 0.0), Vector3(0.22, 1.2, 8.2), 1.0)
	H.add_uv_panel_x(b, "mat_sign_pragati_bank", Vector3(0.24, gf_h + 0.72, 0.0), 8.0, 1.1, 1.0)

	# Upper shaft with warm Indian sandstone jaali louver wings flanking central curtain wall
	_add_curtain_tower_tier(b, -d + 0.8, -0.3, w - 1.2, gf_h, total_h, "mat_acp_bronze", "mat_sandstone")
	for side_z in [-8.4, 8.4]:
		H.add_box(b, "mat_jaali_sandstone", Vector3(-0.15, (gf_h + total_h) * 0.5, side_z), Vector3(0.55, total_h - gf_h, 4.2), 2.0)

	# Mechanical crown
	H.add_box(b, "mat_jaali_sandstone", Vector3(-d * 0.5, total_h + 1.2, 0.0), Vector3(d - 3.0, 2.4, w - 3.0), 2.2)

	H.add_collider(body, Vector3(-d * 0.5, total_h * 0.5, 0.0), Vector3(d, total_h, w))
	_finalize_bldg(root, b, mats, "bldg_pragati_tower")


# -----------------------------------------------------------------------------
# 5. TECH COMMERCIAL HUB: BHARAT TECH PLAZA (20m Wide x 16m Deep, 30m Stepped)
# -----------------------------------------------------------------------------
static func _build_bharat_tech_plaza(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_BharatTechPlaza"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}

	var w := 20.0
	var d := 16.0
	var pod_h := 11.4
	var total_h := 29.8

	H.add_box(b, "mat_granite_dark", Vector3(-d * 0.5, 0.12, 0.0), Vector3(d + 0.4, 0.24, w + 0.4), 2.0)
	_add_curtain_tower_tier(b, -d, -0.2, w, 0.24, pod_h, "mat_acp_charcoal", "mat_acp_silver")
	_add_curtain_tower_tier(b, -d + 1.0, -2.4, w - 2.4, pod_h, total_h, "mat_metal_steel", "mat_acp_charcoal")

	H.add_box(b, "mat_glass_shopfront", Vector3(-0.25, 2.3, 0.0), Vector3(0.06, 4.1, w - 3.2), 1.8)
	_add_lobby_canopy(b, 0.0, 0.0, 9.2, 4.8, 2.3, "mat_acp_charcoal")
	H.add_box(b, "mat_metal_dark", Vector3(0.14, 5.6, 0.0), Vector3(0.22, 1.15, 7.6), 1.0)
	H.add_uv_panel_x(b, "mat_sign_bharat_tech", Vector3(0.26, 5.6, 0.0), 7.4, 1.05, 1.0)
	H.add_box(b, "mat_acp_charcoal", Vector3(-d * 0.5, total_h + 0.65, 0.0), Vector3(9.0, 1.3, 10.0), 2.2)

	H.add_collider(body, Vector3(-d * 0.5, total_h * 0.5, 0.0), Vector3(d, total_h, w))
	_finalize_bldg(root, b, mats, "bldg_bharat_tech_plaza")


# -----------------------------------------------------------------------------
# 6. CORNER MIXED-USE ARCADE: DECCAN ROASTERY & STUDIOS (17m x 17m, 2-Side Front)
# Origin (0, 0, 0) = +X/+Z corner (extends into X in [-17, 0], Z in [-17, 0])
# -----------------------------------------------------------------------------
static func _build_deccan_corner_arcade(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_DeccanCornerArcade"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}

	var s := 17.0
	var gf_h := 4.4
	var total_h := 16.4
	var cx := -s * 0.5
	var cz := -s * 0.5

	H.add_box(b, "mat_granite_dark", Vector3(cx, 0.12, cz), Vector3(s + 0.3, 0.24, s + 0.3), 2.0)
	H.add_box(b, "mat_plaster_cream", Vector3(cx, total_h * 0.5, cz), Vector3(s - 0.3, total_h, s - 0.3), 2.6)

	# Ground-floor glazed cafe frontage on BOTH +X and +Z faces!
	H.add_box(b, "mat_glass_shopfront", Vector3(-0.22, 1.9, cz), Vector3(0.06, 3.2, s - 2.8), 1.8)
	H.add_box(b, "mat_interior_warm_lit", Vector3(-0.9, 3.2, cz), Vector3(0.7, 0.12, s - 3.6), 1.5)
	H.add_box(b, "mat_glass_shopfront", Vector3(cx, 1.9, -0.22), Vector3(s - 2.8, 3.2, 0.06), 1.8)
	H.add_box(b, "mat_interior_warm_lit", Vector3(cx, 3.2, -0.9), Vector3(s - 3.6, 0.12, 0.7), 1.5)

	# Clean unified canopy awnings & bilingual cafe signboards on BOTH faces (no sawtooth step shadows!)
	H.add_box(b, "mat_awning_striped", Vector3(0.68, 3.05, cz), Vector3(1.36, 0.08, s - 2.6), 1.2)
	H.add_box(b, "mat_metal_dark", Vector3(0.68, 2.98, cz), Vector3(1.38, 0.04, s - 2.55), 1.0)
	H.add_box(b, "mat_awning_striped", Vector3(cx, 3.05, 0.68), Vector3(s - 2.6, 0.08, 1.36), 1.2)
	H.add_box(b, "mat_metal_dark", Vector3(cx, 2.98, 0.68), Vector3(s - 2.55, 0.04, 1.38), 1.0)

	H.add_box(b, "mat_metal_dark", Vector3(0.08, gf_h - 0.35, cz), Vector3(0.20, 1.08, 6.6), 1.0)
	H.add_uv_panel_x(b, "mat_sign_deccan_cafe", Vector3(0.20, gf_h - 0.35, cz), 6.4, 0.98, 1.0)
	H.add_box(b, "mat_metal_dark", Vector3(cx, gf_h - 0.35, 0.08), Vector3(6.6, 1.08, 0.20), 1.0)
	H.add_uv_panel_z(b, "mat_sign_deccan_cafe", Vector3(cx, gf_h - 0.35, 0.20), 6.4, 0.98, 1.0)

	# Upper floors (3 floors x 4m) with windows & chhajjas on BOTH street faces + return windows
	for f in range(3):
		var fy := gf_h + float(f) * 4.0
		H.add_box(b, "mat_sandstone", Vector3(cx, fy + 0.08, cz), Vector3(s + 0.1, 0.18, s + 0.1), 2.0)
		for idx in range(3):
			var off := -13.5 + float(idx) * 5.0
			var imat := "mat_window_lit_warm" if ((f + idx) % 2 == 0) else "mat_interior_dark"
			# +X face
			H.add_box(b, "mat_metal_dark", Vector3(-0.08, fy + 2.0, off), Vector3(0.18, 2.0, 2.6), 1.0)
			H.add_box(b, imat, Vector3(-0.03, fy + 2.0, off), Vector3(0.06, 1.78, 2.35), 1.0)
			H.add_box(b, "mat_concrete_curb", Vector3(0.24, fy + 3.05, off), Vector3(0.55, 0.08, 2.9), 1.5)
			# +Z face
			H.add_box(b, "mat_metal_dark", Vector3(off, fy + 2.0, -0.08), Vector3(2.6, 2.0, 0.18), 1.0)
			H.add_box(b, imat, Vector3(off, fy + 2.0, -0.03), Vector3(2.35, 1.78, 0.06), 1.0)
			H.add_box(b, "mat_concrete_curb", Vector3(off, fy + 3.05, 0.24), Vector3(2.9, 0.08, 0.55), 1.5)
			# -X & -Z returns
			H.add_box(b, "mat_metal_dark", Vector3(-s + 0.08, fy + 2.0, off), Vector3(0.12, 1.8, 2.2), 1.0)
			H.add_box(b, "mat_metal_dark", Vector3(off, fy + 2.0, -s + 0.08), Vector3(2.2, 1.8, 0.12), 1.0)

	# Rooftop parapet & Sintex tanks
	H.add_box(b, "mat_plaster_cream", Vector3(cx, total_h + 0.45, cz), Vector3(s, 0.9, s), 2.5)
	H.add_tapered_cylinder(b, "mat_tank_black", Vector3(-12.0, total_h + 0.9, -12.0), Vector3(-12.0, total_h + 2.3, -12.0), 0.72, 0.72, 10)
	H.add_tapered_cylinder(b, "mat_tank_black", Vector3(-10.0, total_h + 0.9, -12.0), Vector3(-10.0, total_h + 2.3, -12.0), 0.72, 0.72, 10)

	H.add_collider(body, Vector3(cx, total_h * 0.5, cz), Vector3(s, total_h, s))
	_finalize_bldg(root, b, mats, "bldg_deccan_corner_arcade")


# -----------------------------------------------------------------------------
# 7. LANDMARK #3: NAYAGARH CIVIC & METRO HUB PAVILION (36m Wide x 12m Deep, 18m H)
# Origin (0, 0, 0) front center facing +X (rotated -PI/2 when placed along Z = -20.5 facing +Z South!)
# -----------------------------------------------------------------------------
static func _build_civic_hub_pavilion(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_CivicHubPavilion"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}

	var w := 36.0
	var d := 12.0
	var h := 14.2

	# Grand stepped sandstone plinth & sweeping modern transit canopy
	H.add_box(b, "mat_granite_dark", Vector3(-d * 0.5, 0.16, 0.0), Vector3(d + 2.0, 0.32, w + 1.0), 2.2)
	H.add_box(b, "mat_sandstone", Vector3(-d * 0.5 - 0.8, h * 0.5, 0.0), Vector3(d - 1.6, h, w - 1.2), 2.8)
	H.add_box(b, "mat_curtain_wall", Vector3(-1.3, 4.4, 0.0), Vector3(0.08, 7.6, w - 8.0), 3.2)
	H.add_box(b, "mat_interior_warm_lit", Vector3(-2.0, 7.2, 0.0), Vector3(1.2, 0.18, w - 9.0), 1.5)

	# Monumental colonnade pillars & cantilevered steel wing roof
	for pz in [-16.0, -9.6, -3.2, 3.2, 9.6, 16.0]:
		H.add_box(b, "mat_sandstone", Vector3(0.2, 4.8, pz), Vector3(0.95, 9.6, 0.95), 2.0)
	H.add_box(b, "mat_acp_silver", Vector3(0.6, 10.1, 0.0), Vector3(4.8, 0.55, w + 2.4), 2.0)
	H.add_box(b, "mat_acp_charcoal", Vector3(0.6, 10.45, 0.0), Vector3(5.0, 0.25, w + 2.6), 2.0)

	# Central civic clock / digital mast rising to 19m
	H.add_box(b, "mat_acp_charcoal", Vector3(-2.5, 16.4, 0.0), Vector3(3.4, 4.6, 6.2), 2.0)
	H.add_box(b, "mat_interior_cool_lit", Vector3(-0.76, 16.6, 0.0), Vector3(0.06, 2.2, 3.6), 1.0)
	H.add_box(b, "mat_metal_dark", Vector3(3.05, 10.6, 0.0), Vector3(0.24, 1.55, 11.4), 1.0)
	H.add_uv_panel_x(b, "mat_sign_civic_hub", Vector3(3.20, 10.6, 0.0), 11.2, 1.42, 1.0)

	H.add_collider(body, Vector3(-d * 0.5, h * 0.5, 0.0), Vector3(d + 1.5, h, w))
	_finalize_bldg(root, b, mats, "bldg_civic_hub_pavilion")


# -----------------------------------------------------------------------------
# 8. LIGHTWEIGHT HORIZON SKYLINE BACKDROP TOWERS (2 draw calls, 0 shadows!)
# -----------------------------------------------------------------------------
static func _build_skyline_backdrop_a(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_SkylineBackdropA"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}
	_add_curtain_tower_tier(b, -18.0, 0.0, 22.0, 0.0, 44.0, "mat_acp_charcoal", "mat_acp_charcoal", false)
	H.add_box(b, "mat_acp_charcoal", Vector3(-9.0, 45.2, 0.0), Vector3(9.0, 2.4, 12.0), 2.4)
	H.add_collider(body, Vector3(-9.0, 22.0, 0.0), Vector3(18.0, 44.0, 22.0))
	_finalize_bldg(root, b, mats, "bldg_skyline_backdrop_a", false)


static func _build_skyline_backdrop_b(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Bldg_SkylineBackdropB"
	var body := StaticBody3D.new(); body.name = "BuildingCollision"; root.add_child(body)
	var b := {}
	_add_curtain_tower_tier(b, -16.0, 0.0, 24.0, 0.0, 34.0, "mat_acp_bronze", "mat_acp_bronze", false)
	H.add_box(b, "mat_acp_bronze", Vector3(-8.0, 35.0, 0.0), Vector3(12.0, 2.0, 14.0), 2.4)
	H.add_collider(body, Vector3(-8.0, 17.0, 0.0), Vector3(16.0, 34.0, 24.0))
	_finalize_bldg(root, b, mats, "bldg_skyline_backdrop_b", false)
