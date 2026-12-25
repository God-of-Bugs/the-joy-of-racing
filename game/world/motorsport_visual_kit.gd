## Shared H7.1 Motorsport Visual Kit (Intel UHD / OpenGL 3.3 optimized).
## Centralizes opaque gunmetal, brushed metallic trim, restrained LED materials,
## and reusable procedural builders for Event Entry Towers, Checkpoints, and Gantries.
## Zero real-time lights, zero shadow casting, zero per-frame scripts.
class_name MotorsportVisualKit
extends RefCounted

static var _ready_mats: bool = false
static var mat_frame: StandardMaterial3D = null
static var mat_fascia: StandardMaterial3D = null
static var mat_trim: StandardMaterial3D = null
static var mat_led_cyan: StandardMaterial3D = null
static var mat_led_amber: StandardMaterial3D = null
static var mat_led_red: StandardMaterial3D = null
static var mat_led_emerald: StandardMaterial3D = null
static var mat_led_dim: StandardMaterial3D = null
static var mat_checker_white: StandardMaterial3D = null
static var mat_checker_dark: StandardMaterial3D = null


static func ensure_materials() -> void:
	if _ready_mats:
		return
	_ready_mats = true

	mat_frame = StandardMaterial3D.new()
	mat_frame.albedo_color = Color(0.10, 0.12, 0.15, 1.0)
	mat_frame.metallic = 0.68
	mat_frame.roughness = 0.34

	mat_fascia = StandardMaterial3D.new()
	mat_fascia.albedo_color = Color(0.055, 0.072, 0.10, 1.0)
	mat_fascia.metallic = 0.55
	mat_fascia.roughness = 0.28

	mat_trim = StandardMaterial3D.new()
	mat_trim.albedo_color = Color(0.56, 0.62, 0.68, 1.0)
	mat_trim.metallic = 0.85
	mat_trim.roughness = 0.22

	mat_led_cyan = _make_led_mat(Color(0.18, 0.82, 0.96), 1.05)
	mat_led_amber = _make_led_mat(Color(0.96, 0.62, 0.16), 1.05)
	mat_led_red = _make_led_mat(Color(0.98, 0.16, 0.12), 1.65)
	mat_led_emerald = _make_led_mat(Color(0.20, 0.94, 0.46), 1.35)

	mat_led_dim = StandardMaterial3D.new()
	mat_led_dim.albedo_color = Color(0.14, 0.16, 0.19, 1.0)
	mat_led_dim.metallic = 0.35
	mat_led_dim.roughness = 0.28

	mat_checker_white = StandardMaterial3D.new()
	mat_checker_white.albedo_color = Color(0.84, 0.86, 0.88, 1.0)
	mat_checker_white.roughness = 0.62

	mat_checker_dark = StandardMaterial3D.new()
	mat_checker_dark.albedo_color = Color(0.09, 0.10, 0.12, 1.0)
	mat_checker_dark.roughness = 0.65


static func _make_led_mat(col: Color, emit_mult: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, 1.0)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = emit_mult
	m.roughness = 0.22
	return m


static func make_box(sz: Vector3, pos: Vector3, mat: StandardMaterial3D, vis_end: float = 195.0, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	return mi


## Builds a freestanding motorsport Race Event Registration Tower (replaces giant blue/amber sticks).
## Positioned strictly off usable asphalt on the event shoulder.
## Pass orient_ns_road=true for North-South roads (e.g. Vikas Marg) so towers sit on X shoulders.
static func build_event_entry_tower(parent: Node3D, is_gp: bool, display_name: String, orient_ns_road: bool = false) -> Node3D:
	ensure_materials()
	var accent_mat := mat_led_amber if is_gp else mat_led_cyan
	var accent_col := Color(0.98, 0.72, 0.24, 1.0) if is_gp else Color(0.28, 0.86, 0.98, 1.0)

	var frame := Node3D.new()
	frame.name = "EventEntryVisualFrame"
	if orient_ns_road:
		frame.rotation.y = PI * 0.5
	parent.add_child(frame)

	var root := Node3D.new()
	root.name = "EventEntryTower"
	root.position = Vector3(0.0, 0.0, -9.8 if not orient_ns_road else -6.4) # Strictly off road shoulder
	frame.add_child(root)

	# Grounded stepped plinth base
	root.add_child(make_box(Vector3(1.18, 0.20, 1.48), Vector3(0.0, 0.10, 0.0), mat_frame, 220.0, "TowerPlinthLow"))
	root.add_child(make_box(Vector3(0.94, 0.14, 1.24), Vector3(0.0, 0.27, 0.0), mat_trim, 220.0, "TowerPlinthStep"))

	# Monolithic gunmetal tower body
	root.add_child(make_box(Vector3(0.56, 3.65, 1.06), Vector3(0.0, 2.16, 0.0), mat_frame, 220.0, "TowerBody"))

	# Brushed metallic cantilevered canopy header
	root.add_child(make_box(Vector3(0.72, 0.22, 1.62), Vector3(0.0, 4.08, 0.22), mat_trim, 220.0, "TowerCanopy"))
	root.add_child(make_box(Vector3(0.68, 0.10, 1.56), Vector3(0.0, 3.92, 0.20), mat_fascia, 220.0, "TowerCanopyLip"))

	# Restrained recessed vertical LED strips on road-facing and front/back flanks
	root.add_child(make_box(Vector3(0.06, 3.20, 0.12), Vector3(0.29, 2.15, 0.42), accent_mat, 220.0, "TowerLed_A"))
	root.add_child(make_box(Vector3(0.06, 3.20, 0.12), Vector3(-0.29, 2.15, 0.42), accent_mat, 220.0, "TowerLed_B"))
	root.add_child(make_box(Vector3(0.06, 3.20, 0.12), Vector3(0.29, 2.15, -0.42), accent_mat, 220.0, "TowerLed_C"))
	root.add_child(make_box(Vector3(0.06, 3.20, 0.12), Vector3(-0.29, 2.15, -0.42), accent_mat, 220.0, "TowerLed_D"))

	# Branded dark fascia plate facing the road
	root.add_child(make_box(Vector3(0.78, 0.86, 1.44), Vector3(0.0, 3.38, 0.16), mat_fascia, 220.0, "TowerBrandPanel"))
	root.add_child(make_box(Vector3(0.82, 0.06, 1.48), Vector3(0.0, 2.94, 0.16), accent_mat, 220.0, "TowerBrandAccent"))

	# Clean readable event branding + ENTER EVENT indicator (direct child of trigger for compatibility)
	var brand_lbl := Label3D.new()
	brand_lbl.name = "EventBannerLabel"
	brand_lbl.text = "%s\nPRESS E — ENTER EVENT" % display_name.to_upper()
	brand_lbl.font_size = 32
	brand_lbl.outline_size = 6
	brand_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	brand_lbl.modulate = accent_col
	brand_lbl.position = Vector3(-6.4, 4.95, 0.0) if orient_ns_road else Vector3(0.0, 4.95, -9.64)
	brand_lbl.visibility_range_end = 210.0
	parent.add_child(brand_lbl)

	# Companion low-profile shoulder marker on opposite edge (visual framing, zero stick glare!)
	var opp := Node3D.new()
	opp.name = "EventShoulderMarker"
	opp.position = Vector3(0.0, 0.0, 9.8 if not orient_ns_road else 4.8)
	opp.add_child(make_box(Vector3(0.68, 0.18, 0.68), Vector3(0.0, 0.09, 0.0), mat_frame, 195.0, "MarkerBase"))
	opp.add_child(make_box(Vector3(0.28, 1.35, 0.28), Vector3(0.0, 0.85, 0.0), mat_frame, 195.0, "MarkerPost"))
	opp.add_child(make_box(Vector3(0.32, 0.14, 0.32), Vector3(0.0, 1.56, 0.0), mat_trim, 195.0, "MarkerCap"))
	opp.add_child(make_box(Vector3(0.06, 0.92, 0.10), Vector3(0.0, 0.88, -0.15), accent_mat, 195.0, "MarkerLed"))
	frame.add_child(opp)

	# Subtle flat ground-level edge-lit threshold strip (named EventGroundPad for H4.1 contract)
	var strip_sz := Vector3(10.6, 0.02, 0.22) if orient_ns_road else Vector3(0.22, 0.02, 11.4)
	var strip := make_box(strip_sz, Vector3(0.0, 0.015, 0.0), accent_mat, 165.0, "EventGroundPad")
	parent.add_child(strip)

	return root
