## Material loader & PBR material generator for Nayagarh Downtown.
class_name DowntownMaterialLibrary
extends RefCounted

const LEGACY_MAT_DIR := "res://scene/nexus_street/materials/"
const DT_TEX_DIR := "res://game/world/downtown/assets/textures/"
const DT_MAT_DIR := "res://game/world/downtown/assets/materials/"

const SIGN_MAT_KEYS: Array[String] = [
	"mat_sign_surya_motors",
	"mat_sign_nayagarh_mall",
	"mat_sign_surya_tower",
	"mat_sign_pragati_bank",
	"mat_sign_deccan_cafe",
	"mat_sign_bharat_tech",
	"mat_sign_sanjeevani",
	"mat_sign_civic_hub",
	"mat_sign_metro_bus_stop",
	"mat_sign_auto_stand",
	"mat_sign_chai_vendor",
	"mat_sign_gantry_vikas_marg",
]


static func load_or_build_all() -> Dictionary:
	var mats: Dictionary = {}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DT_MAT_DIR))

	# Reuse verified materials from res://scene/nexus_street/materials/
	for key in [
		"mat_concrete_curb", "mat_curb_yellow", "mat_curb_black",
		"mat_marking_white", "mat_marking_yellow", "mat_tactile_yellow", "mat_iron_grate",
		"mat_granite_dark", "mat_sandstone", "mat_plaster_cream", "mat_plaster_ochre",
		"mat_plaster_slate", "mat_plaster_terra", "mat_brick_heritage", "mat_shutter_steel",
		"mat_awning_striped", "mat_awning_blue", "mat_awning_green",
		"mat_metal_dark", "mat_metal_steel", "mat_wood_teak", "mat_ac_white", "mat_tank_black",
		"mat_glass_reflective", "mat_glass_shopfront", "mat_interior_dark",
		"mat_interior_warm_lit", "mat_interior_cool_lit", "mat_atm_glow",
		"mat_lamp_lens", "mat_beacon_red", "mat_bark", "mat_foliage", "mat_grass",
	]:
		var p: String = LEGACY_MAT_DIR + key + ".tres"
		if ResourceLoader.exists(p):
			mats[key] = load(p)

	# New Nayagarh Downtown architectural & road PBR materials
	_make_mat(mats, "mat_asphalt_avenue", Color(0.92, 0.93, 0.96, 1.0), 0.70, 0.04,
		"asphalt_avenue_albedo.png", "asphalt_avenue_normal.png", "asphalt_avenue_roughness.png", 1.15)
	_make_mat(mats, "mat_sidewalk_granite", Color(0.94, 0.93, 0.91, 1.0), 0.72, 0.02,
		"sidewalk_granite_albedo.png", "sidewalk_granite_normal.png", "sidewalk_granite_roughness.png", 1.2)
	_make_mat(mats, "mat_curtain_wall", Color(0.94, 0.97, 1.0, 1.0), 0.16, 0.35,
		"curtain_wall_albedo.png", "curtain_wall_normal.png", "curtain_wall_roughness.png", 1.1)
	_make_mat(mats, "mat_acp_charcoal", Color(0.26, 0.29, 0.34, 1.0), 0.38, 0.45,
		"acp_panel_albedo.png", "acp_panel_normal.png", "acp_panel_roughness.png", 1.0)
	_make_mat(mats, "mat_acp_silver", Color(0.76, 0.79, 0.82, 1.0), 0.34, 0.55,
		"acp_panel_albedo.png", "acp_panel_normal.png", "acp_panel_roughness.png", 1.0)
	_make_mat(mats, "mat_acp_bronze", Color(0.56, 0.46, 0.38, 1.0), 0.40, 0.42,
		"acp_panel_albedo.png", "acp_panel_normal.png", "acp_panel_roughness.png", 1.0)
	_make_mat(mats, "mat_jaali_sandstone", Color(0.86, 0.78, 0.68, 1.0), 0.74, 0.04,
		"jaali_screen_albedo.png", "jaali_screen_normal.png", "jaali_screen_roughness.png", 1.25)

	# Auto-rickshaw & vehicle prop finishes
	_make_mat(mats, "mat_auto_yellow", Color(0.92, 0.70, 0.10, 1.0), 0.42, 0.18)
	_make_mat(mats, "mat_auto_green", Color(0.08, 0.44, 0.22, 1.0), 0.45, 0.15)
	_make_mat(mats, "mat_auto_hood", Color(0.11, 0.11, 0.12, 1.0), 0.88, 0.0)
	_make_mat(mats, "mat_car_white", Color(0.84, 0.86, 0.88, 1.0), 0.28, 0.38)
	_make_mat(mats, "mat_car_silver", Color(0.60, 0.63, 0.67, 1.0), 0.26, 0.55)
	_make_mat(mats, "mat_window_lit_warm", Color(0.72, 0.60, 0.42, 1.0), 0.25, 0.10,
		"", "", "", 1.0, Color(0.95, 0.76, 0.46), 0.72)
	_make_mat(mats, "mat_window_lit_cool", Color(0.56, 0.68, 0.78, 1.0), 0.25, 0.10,
		"", "", "", 1.0, Color(0.68, 0.84, 0.96), 0.68)
	_make_mat(mats, "mat_signal_green", Color(0.16, 0.92, 0.34, 1.0), 0.2, 0.0, "", "", "", 1.0, Color(0.16, 0.95, 0.36), 1.4)
	_make_mat(mats, "mat_signal_amber", Color(0.98, 0.68, 0.12, 1.0), 0.2, 0.0, "", "", "", 1.0, Color(0.98, 0.66, 0.12), 1.2)

	# Bilingual Hindi + English signboards (restrained emission so signage stays crisp at night)
	var sign_defs := {
		"mat_sign_surya_motors": ["sign_surya_motors.png", Color(1.0, 0.93, 0.82), 0.72],
		"mat_sign_nayagarh_mall": ["sign_nayagarh_mall.png", Color(1.0, 0.95, 0.84), 0.75],
		"mat_sign_surya_tower": ["sign_surya_tower.png", Color(0.86, 0.95, 1.0), 0.78],
		"mat_sign_pragati_bank": ["sign_pragati_bank.png", Color(1.0, 0.94, 0.82), 0.72],
		"mat_sign_deccan_cafe": ["sign_deccan_cafe.png", Color(1.0, 0.92, 0.80), 0.70],
		"mat_sign_bharat_tech": ["sign_bharat_tech.png", Color(0.86, 1.0, 0.95), 0.74],
		"mat_sign_sanjeevani": ["sign_sanjeevani.png", Color(0.88, 0.98, 0.92), 0.65],
		"mat_sign_civic_hub": ["sign_civic_hub.png", Color(1.0, 0.94, 0.82), 0.70],
		"mat_sign_metro_bus_stop": ["sign_metro_bus_stop.png", Color(0.92, 0.96, 1.0), 0.75],
		"mat_sign_auto_stand": ["sign_auto_stand.png", Color(1.0, 0.94, 0.76), 0.68],
		"mat_sign_chai_vendor": ["sign_chai_vendor.png", Color(1.0, 0.92, 0.78), 0.72],
		"mat_sign_gantry_vikas_marg": ["sign_gantry_vikas_marg.png", Color(0.92, 0.98, 0.94), 0.48],
		"mat_sign_road_closed": ["sign_road_closed.png", Color(1.0, 0.92, 0.70), 0.35],
		"mat_sign_speed_50": ["sign_speed_50.png", Color.BLACK, 0.0],
		"mat_sign_parking_p": ["sign_parking_p.png", Color.BLACK, 0.0],
	}
	for skey in sign_defs.keys():
		var sd: Array = sign_defs[skey]
		_make_mat(mats, skey, Color.WHITE, 0.34, 0.04, String(sd[0]), "", "", 1.0, sd[1] as Color, float(sd[2]))

	return mats


static func _make_mat(
	mats: Dictionary,
	mat_name: String,
	albedo_col: Color,
	roughness: float,
	metallic: float = 0.0,
	tex_albedo: String = "",
	tex_normal: String = "",
	tex_rough: String = "",
	normal_scale: float = 1.0,
	emission_col: Color = Color.BLACK,
	emission_energy: float = 0.0
) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_color = albedo_col
	m.roughness = roughness
	m.metallic = metallic
	if not tex_albedo.is_empty():
		m.albedo_texture = load(DT_TEX_DIR + tex_albedo)
	if not tex_normal.is_empty():
		m.normal_enabled = true
		m.normal_texture = load(DT_TEX_DIR + tex_normal)
		m.normal_scale = normal_scale
	if not tex_rough.is_empty():
		m.roughness_texture = load(DT_TEX_DIR + tex_rough)
		m.roughness = 1.0
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission_col
		m.emission_energy_multiplier = emission_energy
		if not tex_albedo.is_empty():
			m.emission_texture = m.albedo_texture
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	var path := DT_MAT_DIR + mat_name + ".tres"
	ResourceSaver.save(m, path)
	mats[mat_name] = load(path)


static func get_downtown_sign_material_paths() -> Array[String]:
	var out: Array[String] = []
	for k in SIGN_MAT_KEYS:
		out.append(DT_MAT_DIR + k + ".tres")
	return out
