## Indian metropolitan street furniture, transit, utility, and identity prop builders.
class_name DowntownPropBuilder
extends RefCounted

const H := preload("res://game/world/downtown/builders/downtown_mesh_helper.gd")
const MESH_DIR := "res://game/world/downtown/assets/meshes/"
const PROP_DIR := "res://game/world/downtown/props/"


static func build_all(mats: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PROP_DIR))
	_build_avenue_dual_lamp(mats)
	_build_avenue_single_lamp(mats)
	_build_traffic_signal(mats)
	_build_overhead_gantry(mats)
	_build_bus_shelter_nayagarh(mats)
	_build_auto_rickshaw(mats)
	_build_auto_stand_sign(mats)
	_build_chai_vendor_kiosk(mats)
	_build_utility_pole_indian(mats)
	_build_wire_span_14m(mats)
	_build_road_barricade(mats)
	_build_parked_sedan(mats, "prop_parked_sedan_white", "mat_car_white")
	_build_parked_sedan(mats, "prop_parked_sedan_silver", "mat_car_silver")
	_build_road_sign(mats, "prop_road_sign_50", "mat_sign_speed_50")
	_build_road_sign(mats, "prop_road_sign_parking", "mat_sign_parking_p")
	_build_bollard_metro(mats)


static func _finalize_prop(root: Node3D, b: Dictionary, mats: Dictionary, slug: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "PropMesh"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = H.commit_and_save_mesh(b, mats, MESH_DIR + slug + ".res")
	root.add_child(mi)
	H.save_scene(root, PROP_DIR + slug + ".tscn")


static func _add_spot_lamp(parent: Node3D, node_name: String, pos: Vector3) -> void:
	var spot := SpotLight3D.new()
	spot.name = node_name
	spot.position = pos
	spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	spot.light_color = Color(1.0, 0.80, 0.48, 1.0)
	spot.light_energy = 5.0
	spot.spot_range = 17.5
	spot.spot_angle = 65.0
	spot.spot_angle_attenuation = 0.65
	spot.shadow_enabled = false
	spot.add_to_group("street_lights", true)
	parent.add_child(spot)


# -----------------------------------------------------------------------------
# 1. DUAL-ARM MEDIAN STREETLAMP (for Main Avenue center divider)
# -----------------------------------------------------------------------------
static func _build_avenue_dual_lamp(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_AvenueDualLamp"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(0, 0, 0), Vector3(0, 0.75, 0), 0.16, 0.12, 8)
	H.add_tapered_cylinder(b, "mat_metal_steel", Vector3(0, 0.75, 0), Vector3(0, 6.6, 0), 0.10, 0.065, 8)
	for sgn: float in [-1.0, 1.0]:
		H.add_box(b, "mat_metal_steel", Vector3(sgn * 1.15, 6.52, 0), Vector3(2.3, 0.09, 0.09), 1.0)
		H.add_box(b, "mat_metal_dark", Vector3(sgn * 2.25, 6.48, 0), Vector3(0.68, 0.12, 0.34), 1.0)
		H.add_box(b, "mat_lamp_lens", Vector3(sgn * 2.25, 6.40, 0), Vector3(0.56, 0.04, 0.24), 1.0)
	var center_spot := SpotLight3D.new()
	center_spot.name = "MedianSpotLight"
	center_spot.position = Vector3(0.0, 6.35, 0.0)
	center_spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	center_spot.light_color = Color(1.0, 0.80, 0.48, 1.0)
	center_spot.light_energy = 5.5
	center_spot.spot_range = 17.5
	center_spot.spot_angle = 74.0
	center_spot.spot_angle_attenuation = 0.65
	center_spot.shadow_enabled = false
	center_spot.add_to_group("street_lights", true)
	root.add_child(center_spot)

	H.add_collider(body, Vector3(0, 2.5, 0), Vector3(0.32, 5.0, 0.32))
	_finalize_prop(root, b, mats, "prop_avenue_dual_lamp")


# -----------------------------------------------------------------------------
# 2. SINGLE-ARM SIDEWALK STREETLAMP (facing +X road)
# -----------------------------------------------------------------------------
static func _build_avenue_single_lamp(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_AvenueSingleLamp"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(0, 0, 0), Vector3(0, 0.65, 0), 0.14, 0.10, 8)
	H.add_tapered_cylinder(b, "mat_metal_steel", Vector3(0, 0.65, 0), Vector3(0, 6.0, 0), 0.09, 0.06, 8)
	H.add_box(b, "mat_metal_steel", Vector3(0.95, 5.95, 0), Vector3(1.9, 0.09, 0.09), 1.0)
	H.add_box(b, "mat_metal_dark", Vector3(1.85, 5.91, 0), Vector3(0.64, 0.12, 0.32), 1.0)
	H.add_box(b, "mat_lamp_lens", Vector3(1.85, 5.83, 0), Vector3(0.52, 0.04, 0.22), 1.0)
	_add_spot_lamp(root, "StreetLight", Vector3(1.85, 5.75, 0))

	H.add_collider(body, Vector3(0, 2.5, 0), Vector3(0.30, 5.0, 0.30))
	_finalize_prop(root, b, mats, "prop_avenue_single_lamp")


# -----------------------------------------------------------------------------
# 3. INDIAN CANTILEVER TRAFFIC SIGNAL MAST (arm extends along +X over lane)
# -----------------------------------------------------------------------------
static func _build_traffic_signal(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_TrafficSignal"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	# Striped yellow/black base + tall steel mast + 3.8m cantilever arm (5.4m clearance)
	for sy in range(4):
		var mk := "mat_curb_yellow" if (sy % 2 == 0) else "mat_curb_black"
		H.add_tapered_cylinder(b, mk, Vector3(0, float(sy) * 0.55, 0), Vector3(0, float(sy + 1) * 0.55, 0), 0.13, 0.13, 8)
	H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(0, 2.2, 0), Vector3(0, 5.8, 0), 0.11, 0.085, 8)
	H.add_box(b, "mat_metal_dark", Vector3(1.95, 5.55, 0), Vector3(3.9, 0.14, 0.14), 1.0)

	# 2 Overhead 3-Aspect Signal Heads + 1 Pedestrian Signal Box
	for hx in [1.4, 3.3]:
		H.add_box(b, "mat_metal_dark", Vector3(hx, 5.20, 0), Vector3(0.34, 0.88, 0.26), 1.0)
		for sz_f in [-0.14, 0.14]:
			H.add_box(b, "mat_beacon_red", Vector3(hx, 5.46, sz_f), Vector3(0.16, 0.16, 0.03), 1.0)
			H.add_box(b, "mat_signal_amber", Vector3(hx, 5.20, sz_f), Vector3(0.16, 0.16, 0.03), 1.0)
			H.add_box(b, "mat_signal_green", Vector3(hx, 4.94, sz_f), Vector3(0.16, 0.16, 0.03), 1.0)

	H.add_box(b, "mat_metal_dark", Vector3(0.18, 3.0, 0), Vector3(0.24, 0.62, 0.22), 1.0)
	H.add_box(b, "mat_signal_green", Vector3(0.31, 2.86, 0), Vector3(0.03, 0.16, 0.14), 1.0)
	H.add_box(b, "mat_beacon_red", Vector3(0.31, 3.14, 0), Vector3(0.03, 0.16, 0.14), 1.0)

	H.add_collider(body, Vector3(0, 2.6, 0), Vector3(0.36, 5.2, 0.36))
	_finalize_prop(root, b, mats, "prop_traffic_signal")


# -----------------------------------------------------------------------------
# 4. MAIN AVENUE OVERHEAD DIRECTION GANTRY (19m span across 18m Main Avenue!)
# -----------------------------------------------------------------------------
static func _build_overhead_gantry(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_OverheadGantry"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	var col_x := 9.95
	for sx in [-col_x, col_x]:
		H.add_tapered_cylinder(b, "mat_metal_steel", Vector3(sx, 0, -0.35), Vector3(sx, 6.8, -0.35), 0.14, 0.12, 8)
		H.add_tapered_cylinder(b, "mat_metal_steel", Vector3(sx, 0, 0.35), Vector3(sx, 6.8, 0.35), 0.14, 0.12, 8)
		H.add_box(b, "mat_curb_yellow", Vector3(sx, 0.85, 0), Vector3(0.36, 1.7, 1.0), 1.0)
		H.add_collider(body, Vector3(sx, 2.6, 0), Vector3(0.45, 5.2, 1.1))

	# Overhead Truss Beam at Y = 6.2m..6.8m (zero road obstruction below 5.8m!)
	H.add_box(b, "mat_metal_steel", Vector3(0, 6.25, 0), Vector3(col_x * 2.0 + 0.5, 0.16, 0.78), 1.5)
	H.add_box(b, "mat_metal_steel", Vector3(0, 6.80, 0), Vector3(col_x * 2.0 + 0.5, 0.16, 0.78), 1.5)
	for px in range(-8, 9, 2):
		H.add_box(b, "mat_metal_steel", Vector3(float(px), 6.52, -0.34), Vector3(0.08, 0.52, 0.08), 1.0)
		H.add_box(b, "mat_metal_steel", Vector3(float(px), 6.52, 0.34), Vector3(0.08, 0.52, 0.08), 1.0)

	# Bilingual Green Indian Avenue Direction Signboard facing both N & S
	for board_x in [-4.5, 4.5]:
		H.add_box(b, "mat_metal_dark", Vector3(board_x, 6.52, 0), Vector3(6.6, 1.72, 0.16), 1.0)
		H.add_uv_panel_z(b, "mat_sign_gantry_vikas_marg", Vector3(board_x, 6.52, 0.10), 6.4, 1.58, 1.0)
		H.add_uv_panel_z(b, "mat_sign_gantry_vikas_marg", Vector3(board_x, 6.52, -0.10), 6.4, 1.58, -1.0)

	_finalize_prop(root, b, mats, "prop_overhead_gantry")


# -----------------------------------------------------------------------------
# 5. NAYAGARH CITY BUS SHELTER (facing +X road)
# -----------------------------------------------------------------------------
static func _build_bus_shelter_nayagarh(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_BusShelterNayagarh"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	for pz in [-2.8, 0.0, 2.8]:
		H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(-0.6, 0, pz), Vector3(-0.6, 2.75, pz), 0.07, 0.06, 8)
		H.add_box(b, "mat_metal_dark", Vector3(0.18, 2.78, pz), Vector3(1.75, 0.09, 0.09), 1.0)
	H.add_box(b, "mat_acp_silver", Vector3(0.18, 2.88, 0), Vector3(1.85, 0.12, 6.2), 1.5)
	H.add_box(b, "mat_glass_reflective", Vector3(-0.6, 1.4, 0), Vector3(0.04, 2.4, 5.5), 1.5)
	H.add_box(b, "mat_metal_dark", Vector3(1.02, 2.86, 0), Vector3(0.18, 0.78, 4.8), 1.0)
	H.add_uv_panel_x(b, "mat_sign_metro_bus_stop", Vector3(1.12, 2.86, 0), 4.6, 0.70, 1.0)
	H.add_box(b, "mat_metal_steel", Vector3(-0.18, 0.46, 0), Vector3(0.46, 0.06, 4.2), 1.0)
	for bz in [-1.6, 1.6]:
		H.add_box(b, "mat_metal_dark", Vector3(-0.18, 0.23, bz), Vector3(0.40, 0.44, 0.08), 1.0)

	H.add_collider(body, Vector3(-0.15, 1.4, 0), Vector3(1.15, 2.8, 6.0))
	_finalize_prop(root, b, mats, "prop_bus_shelter_nayagarh")


# -----------------------------------------------------------------------------
# 6. ICONIC INDIAN AUTO-RICKSHAW (Static parked 3-wheeler, facing -Z)
# -----------------------------------------------------------------------------
static func _build_auto_rickshaw(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_AutoRickshaw"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	# Lower yellow chassis + green mid-stripe + passenger cabin + black fabric hood
	H.add_box(b, "mat_auto_yellow", Vector3(0, 0.46, 0.18), Vector3(1.28, 0.50, 2.15), 1.2)
	H.add_box(b, "mat_auto_yellow", Vector3(0, 0.48, -0.98), Vector3(0.76, 0.48, 0.56), 1.0)
	H.add_box(b, "mat_auto_green", Vector3(0, 0.68, 0.18), Vector3(1.30, 0.14, 2.17), 1.2)
	H.add_box(b, "mat_auto_green", Vector3(0, 0.68, -0.98), Vector3(0.78, 0.12, 0.58), 1.0)
	# Windshield & front nose
	H.add_box(b, "mat_glass_reflective", Vector3(0, 1.08, -0.78), Vector3(1.06, 0.58, 0.05), 1.0)
	H.add_box(b, "mat_metal_dark", Vector3(0, 1.08, -0.76), Vector3(1.14, 0.64, 0.04), 1.0)
	H.add_box(b, "mat_lamp_lens", Vector3(0, 0.52, -1.27), Vector3(0.20, 0.14, 0.04), 1.0)
	# Black canvas roof hood & rear struts
	H.add_box(b, "mat_auto_hood", Vector3(0, 1.54, 0.18), Vector3(1.26, 0.34, 2.08), 1.4)
	H.add_box(b, "mat_auto_hood", Vector3(0, 1.12, 1.14), Vector3(1.24, 0.86, 0.16), 1.4)
	for px in [-0.58, 0.58]:
		H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(px, 0.72, -0.75), Vector3(px, 1.42, -0.75), 0.025, 0.025, 6)
		H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(px, 0.72, 0.15), Vector3(px, 1.42, 0.15), 0.025, 0.025, 6)
	# 3 Wheels (1 front center + 2 rear)
	H.add_tapered_cylinder(b, "mat_curb_black", Vector3(-0.10, 0.22, -0.95), Vector3(0.10, 0.22, -0.95), 0.22, 0.22, 10)
	for wx in [-0.62, 0.50]:
		H.add_tapered_cylinder(b, "mat_curb_black", Vector3(wx, 0.22, 0.82), Vector3(wx + 0.12, 0.22, 0.82), 0.22, 0.22, 10)

	H.add_collider(body, Vector3(0, 0.85, -0.05), Vector3(1.36, 1.7, 2.6))
	_finalize_prop(root, b, mats, "prop_auto_rickshaw")


# -----------------------------------------------------------------------------
# 7. AUTO-RICKSHAW STAND SIGNPOST
# -----------------------------------------------------------------------------
static func _build_auto_stand_sign(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_AutoStandSign"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}
	H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(0, 0, 0), Vector3(0, 2.9, 0), 0.055, 0.05, 8)
	H.add_box(b, "mat_metal_dark", Vector3(0, 2.55, 0), Vector3(1.88, 0.56, 0.12), 1.0)
	H.add_uv_panel_z(b, "mat_sign_auto_stand", Vector3(0, 2.55, 0.07), 1.80, 0.48, 1.0)
	H.add_uv_panel_z(b, "mat_sign_auto_stand", Vector3(0, 2.55, -0.07), 1.80, 0.48, -1.0)
	H.add_collider(body, Vector3(0, 1.4, 0), Vector3(0.24, 2.8, 0.24))
	_finalize_prop(root, b, mats, "prop_auto_stand_sign")


# -----------------------------------------------------------------------------
# 8. ROADSIDE CHAI & SNACK VENDOR KIOSK
# -----------------------------------------------------------------------------
static func _build_chai_vendor_kiosk(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_ChaiVendorKiosk"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	H.add_box(b, "mat_wood_teak", Vector3(0, 0.48, 0), Vector3(1.25, 0.96, 2.6), 1.2)
	H.add_box(b, "mat_metal_steel", Vector3(0, 0.99, 0), Vector3(1.34, 0.06, 2.68), 1.0)
	# Tea kettle / glass jar display + snack crates
	H.add_tapered_cylinder(b, "mat_metal_steel", Vector3(0.18, 1.02, -0.65), Vector3(0.18, 1.38, -0.65), 0.16, 0.15, 10)
	H.add_box(b, "mat_glass_shopfront", Vector3(0.25, 1.24, 0.35), Vector3(0.45, 0.44, 0.72), 1.0)
	for pz in [-1.22, 1.22]:
		for px in [-0.56, 0.56]:
			H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(px, 0.96, pz), Vector3(px, 2.38, pz), 0.03, 0.03, 6)
	# Sloped striped awning & bilingual chai sign
	for s in range(5):
		H.add_box(b, "mat_awning_striped", Vector3(-0.55 + float(s) * 0.32, 2.48 - float(s) * 0.06, 0), Vector3(0.36, 0.04, 2.85), 1.2)
	H.add_box(b, "mat_metal_dark", Vector3(0.64, 2.34, 0), Vector3(0.10, 0.46, 2.2), 1.0)
	H.add_uv_panel_x(b, "mat_sign_chai_vendor", Vector3(0.70, 2.34, 0), 2.12, 0.40, 1.0)
	H.add_box(b, "mat_lamp_lens", Vector3(0.25, 2.14, 0), Vector3(0.12, 0.14, 0.12), 1.0)
	# Two small stools tucked close to counter
	for sz in [-0.7, 0.7]:
		H.add_tapered_cylinder(b, "mat_plaster_terra", Vector3(0.95, 0, sz), Vector3(0.95, 0.42, sz), 0.16, 0.18, 8)

	H.add_collider(body, Vector3(0.05, 0.65, 0), Vector3(1.5, 1.3, 2.75))
	_finalize_prop(root, b, mats, "prop_chai_vendor_kiosk")


# -----------------------------------------------------------------------------
# 9. SIDE-STREET ELECTRICITY POLE + TRANSFORMER + OVERHEAD WIRE SPAN
# -----------------------------------------------------------------------------
static func _build_utility_pole_indian(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_UtilityPoleIndian"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}

	H.add_box(b, "mat_concrete_curb", Vector3(0, 3.7, 0), Vector3(0.24, 7.4, 0.24), 1.5)
	H.add_box(b, "mat_curb_yellow", Vector3(0, 0.85, 0), Vector3(0.27, 1.3, 0.27), 1.0)
	H.add_box(b, "mat_metal_steel", Vector3(0, 6.8, 0), Vector3(0.10, 0.10, 1.75), 1.0)
	H.add_box(b, "mat_metal_steel", Vector3(0, 7.25, 0), Vector3(0.10, 0.10, 1.45), 1.0)
	# Pole-mounted grey distribution box
	H.add_box(b, "mat_plaster_slate", Vector3(0.26, 4.4, 0), Vector3(0.42, 0.85, 0.56), 1.2)
	for iz in [-0.72, 0.0, 0.72]:
		H.add_tapered_cylinder(b, "mat_plaster_terra", Vector3(0, 6.85, iz), Vector3(0, 7.0, iz), 0.05, 0.04, 6)

	H.add_collider(body, Vector3(0, 2.5, 0), Vector3(0.32, 5.0, 0.32))
	_finalize_prop(root, b, mats, "prop_utility_pole_indian")


static func _build_wire_span_14m(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_WireSpan14m"
	var b := {}
	for dz in [-0.65, 0.0, 0.65]:
		H.add_cable_sag(b, "mat_metal_dark", Vector3(-7.0, 6.9, dz), Vector3(7.0, 6.9, dz), 0.42, 7)
	_finalize_prop(root, b, mats, "prop_wire_span_14m")


# -----------------------------------------------------------------------------
# 10. MUNICIPAL BOUNDARY BARRICADE & STATIC PARKED CARS & ROAD SIGNS
# -----------------------------------------------------------------------------
static func _build_road_barricade(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_RoadBarricade"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}
	# Jersey concrete base + steel frame + bilingual expansion sign (5.6m wide)
	H.add_box(b, "mat_concrete_curb", Vector3(0, 0.36, 0), Vector3(5.6, 0.72, 0.55), 1.5)
	for bx in [-2.0, -0.66, 0.66, 2.0]:
		H.add_box(b, "mat_curb_yellow", Vector3(bx, 0.78, 0), Vector3(0.9, 0.18, 0.58), 1.0)
	H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(-1.8, 0.72, 0), Vector3(-1.8, 2.1, 0), 0.05, 0.05, 6)
	H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(1.8, 0.72, 0), Vector3(1.8, 2.1, 0), 0.05, 0.05, 6)
	H.add_box(b, "mat_metal_dark", Vector3(0, 1.55, 0), Vector3(4.2, 1.08, 0.12), 1.0)
	H.add_uv_panel_z(b, "mat_sign_road_closed", Vector3(0, 1.55, 0.07), 4.05, 0.98, 1.0)
	H.add_uv_panel_z(b, "mat_sign_road_closed", Vector3(0, 1.55, -0.07), 4.05, 0.98, -1.0)
	H.add_collider(body, Vector3(0, 1.0, 0), Vector3(5.7, 2.0, 0.7))
	_finalize_prop(root, b, mats, "prop_road_barricade")


static func _build_parked_sedan(mats: Dictionary, slug: String, body_mat: String) -> void:
	var root := Node3D.new(); root.name = slug
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}
	H.add_box(b, body_mat, Vector3(0, 0.52, 0), Vector3(1.82, 0.52, 4.32), 1.5)
	H.add_box(b, "mat_curtain_wall", Vector3(0, 0.98, 0.10), Vector3(1.52, 0.44, 2.16), 1.5)
	H.add_box(b, body_mat, Vector3(0, 1.24, 0.12), Vector3(1.48, 0.11, 1.84), 1.5)
	H.add_box(b, "mat_lamp_lens", Vector3(0, 0.56, -2.17), Vector3(1.44, 0.10, 0.04), 1.0)
	H.add_box(b, "mat_beacon_red", Vector3(0, 0.62, 2.17), Vector3(1.48, 0.10, 0.04), 1.0)
	for wx in [-0.84, 0.84]:
		for wz in [-1.32, 1.32]:
			H.add_tapered_cylinder(b, "mat_curb_black", Vector3(wx - 0.11, 0.32, wz), Vector3(wx + 0.11, 0.32, wz), 0.32, 0.32, 10)
	H.add_collider(body, Vector3(0, 0.72, 0), Vector3(1.86, 1.44, 4.38))
	_finalize_prop(root, b, mats, slug)


static func _build_road_sign(mats: Dictionary, slug: String, sign_mat: String) -> void:
	var root := Node3D.new(); root.name = slug
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}
	H.add_tapered_cylinder(b, "mat_metal_steel", Vector3(0, 0, 0), Vector3(0, 2.8, 0), 0.045, 0.045, 8)
	H.add_box(b, "mat_metal_dark", Vector3(0, 2.48, 0), Vector3(0.76, 0.76, 0.06), 1.0)
	H.add_uv_panel_z(b, sign_mat, Vector3(0, 2.48, 0.036), 0.72, 0.72, 1.0)
	H.add_uv_panel_z(b, sign_mat, Vector3(0, 2.48, -0.036), 0.72, 0.72, -1.0)
	H.add_collider(body, Vector3(0, 1.4, 0), Vector3(0.20, 2.8, 0.20))
	_finalize_prop(root, b, mats, slug)


static func _build_bollard_metro(mats: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Prop_BollardMetro"
	var body := StaticBody3D.new(); body.name = "PropCollision"; root.add_child(body)
	var b := {}
	H.add_tapered_cylinder(b, "mat_metal_dark", Vector3(0, 0, 0), Vector3(0, 0.88, 0), 0.11, 0.09, 8)
	H.add_tapered_cylinder(b, "mat_curb_yellow", Vector3(0, 0.62, 0), Vector3(0, 0.76, 0), 0.105, 0.105, 8)
	H.add_collider(body, Vector3(0, 0.45, 0), Vector3(0.24, 0.90, 0.24))
	_finalize_prop(root, b, mats, "prop_bollard_metro")
