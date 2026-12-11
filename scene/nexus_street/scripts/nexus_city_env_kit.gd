# nexus_city_env_kit.gd
# Lightweight cached environmental-storytelling & urban-utilization prop builders
# for NexusCityStreamer. Pre-bakes multi-part static props into shared ArrayMeshes
# grouped by material surface with shadow casting disabled for Intel UHD performance.
class_name NexusCityEnvKit
extends RefCounted

const MAT_DIR := "res://scene/nexus_street/materials/"

var _mats: Dictionary = {}
var _meshes: Dictionary = {}
var _shapes: Dictionary = {}


func preload_resources() -> void:
	if not _mats.is_empty():
		return

	var file_map := {
		"metal_dark": "mat_metal_dark.tres",
		"metal_steel": "mat_metal_steel.tres",
		"granite": "mat_granite_dark.tres",
		"concrete": "mat_concrete_curb.tres",
		"curb_yellow": "mat_curb_yellow.tres",
		"curb_black": "mat_curb_black.tres",
		"marking_white": "mat_marking_white.tres",
		"marking_yellow": "mat_marking_yellow.tres",
		"beacon_red": "mat_beacon_red.tres",
		"lamp_lens": "mat_lamp_lens.tres",
		"glass": "mat_glass_reflective.tres",
		"cool_lit": "mat_interior_cool_lit.tres",
		"warm_lit": "mat_interior_warm_lit.tres",
		"foliage": "mat_foliage.tres",
		"bark": "mat_bark.tres",
		"wood": "mat_wood_teak.tres",
	}
	for key in file_map.keys():
		var path: String = MAT_DIR + file_map[key]
		if ResourceLoader.exists(path):
			_mats[key] = load(path)

	var mat_amber := StandardMaterial3D.new()
	mat_amber.albedo_color = Color(0.95, 0.72, 0.18)
	mat_amber.emission_enabled = true
	mat_amber.emission = Color(0.95, 0.68, 0.16)
	mat_amber.emission_energy_multiplier = 1.6
	_mats["amber"] = mat_amber

	var mat_cone := StandardMaterial3D.new()
	mat_cone.albedo_color = Color(0.88, 0.34, 0.08)
	mat_cone.roughness = 0.65
	_mats["cone"] = mat_cone

	var mat_cruiser := StandardMaterial3D.new()
	mat_cruiser.albedo_color = Color(0.10, 0.13, 0.19)
	mat_cruiser.metallic = 0.45
	mat_cruiser.roughness = 0.36
	_mats["cruiser_body"] = mat_cruiser

	var mat_van := StandardMaterial3D.new()
	mat_van.albedo_color = Color(0.76, 0.78, 0.80)
	mat_van.roughness = 0.55
	_mats["van_body"] = mat_van

	var mat_blue_led := StandardMaterial3D.new()
	mat_blue_led.albedo_color = Color(0.16, 0.48, 0.96)
	mat_blue_led.emission_enabled = true
	mat_blue_led.emission = Color(0.18, 0.54, 1.0)
	mat_blue_led.emission_energy_multiplier = 1.5
	_mats["blue_led"] = mat_blue_led

	# Bake each compound prop ONCE into a single multi-surface ArrayMesh (minimal draw & cull calls)
	_meshes["barrier"] = _bake_parts([
		{"m": _box(Vector3(0.46, 0.68, 2.2)), "mat": "concrete", "p": Vector3(0.0, 0.34, 0.0)},
		{"m": _box(Vector3(0.50, 0.14, 2.22)), "mat": "curb_yellow", "p": Vector3(0.0, 0.75, 0.0)},
		{"m": _box(Vector3(0.48, 0.16, 0.45)), "mat": "curb_black", "p": Vector3(0.0, 0.42, -0.58)},
		{"m": _box(Vector3(0.48, 0.16, 0.45)), "mat": "curb_black", "p": Vector3(0.0, 0.42, 0.58)},
	])
	_meshes["bollard"] = _bake_parts([
		{"m": _cyl(0.11, 0.13, 0.90, 8), "mat": "metal_dark", "p": Vector3(0.0, 0.45, 0.0)},
		{"m": _cyl(0.125, 0.125, 0.12, 8), "mat": "marking_yellow", "p": Vector3(0.0, 0.72, 0.0)},
	])
	_meshes["cone"] = _bake_parts([
		{"m": _cyl(0.06, 0.20, 0.55, 8), "mat": "cone", "p": Vector3(0.0, 0.275, 0.0)},
		{"m": _cyl(0.11, 0.15, 0.12, 8), "mat": "marking_white", "p": Vector3(0.0, 0.31, 0.0)},
	])
	_meshes["cctv_mast"] = _bake_parts([
		{"m": _cyl(0.07, 0.09, 4.4, 8), "mat": "metal_dark", "p": Vector3(0.0, 2.2, 0.0)},
		{"m": _box(Vector3(0.08, 0.08, 0.42)), "mat": "metal_steel", "p": Vector3(0.0, 4.18, 0.21)},
		{"m": _box(Vector3(0.16, 0.14, 0.34)), "mat": "metal_dark", "p": Vector3(0.0, 4.10, 0.46), "r": Vector3(-0.35, 0.0, 0.0)},
		{"m": _box(Vector3(0.06, 0.05, 0.04)), "mat": "beacon_red", "p": Vector3(0.0, 4.14, 0.63), "r": Vector3(-0.35, 0.0, 0.0)},
	])
	_meshes["sign"] = _bake_parts([
		{"m": _cyl(0.055, 0.065, 2.75, 8), "mat": "metal_dark", "p": Vector3(0.0, 1.375, 0.0)},
		{"m": _box(Vector3(1.81, 0.78, 0.05)), "mat": "amber", "p": Vector3(0.0, 2.48, 0.0)},
		{"m": _box(Vector3(1.75, 0.72, 0.08)), "mat": "granite", "p": Vector3(0.0, 2.48, 0.0)},
	])
	_meshes["totem"] = _bake_parts([
		{"m": _box(Vector3(0.85, 2.4, 0.22)), "mat": "granite", "p": Vector3(0.0, 1.2, 0.0)},
		{"m": _box(Vector3(0.68, 1.15, 0.24)), "mat": "cool_lit", "p": Vector3(0.0, 1.42, 0.0)},
	])
	_meshes["util_box"] = _bake_parts([
		{"m": _box(Vector3(1.26, 0.14, 0.80)), "mat": "concrete", "p": Vector3(0.0, 0.07, 0.0)},
		{"m": _box(Vector3(1.1, 1.35, 0.65)), "mat": "metal_steel", "p": Vector3(0.0, 0.815, 0.0)},
		{"m": _box(Vector3(0.12, 0.10, 0.12)), "mat": "amber", "p": Vector3(0.38, 1.54, 0.18)},
	])
	_meshes["planter"] = _bake_parts([
		{"m": _box(Vector3(1.8, 0.52, 1.8)), "mat": "granite", "p": Vector3(0.0, 0.26, 0.0)},
		{"m": _box(Vector3(1.5, 0.48, 1.5)), "mat": "foliage", "p": Vector3(0.0, 0.72, 0.0)},
	])
	_meshes["stop_zone"] = _bake_parts([
		{"m": _box(Vector3(7.6, 0.015, 0.36)), "mat": "marking_yellow", "p": Vector3(0.0, 0.0, 0.0)},
		{"m": _box(Vector3(7.6, 0.015, 0.36)), "mat": "marking_yellow", "p": Vector3(0.0, 0.0, -3.2)},
		{"m": _box(Vector3(0.55, 0.015, 2.6)), "mat": "marking_white", "p": Vector3(-3.0, 0.0, -1.6)},
		{"m": _box(Vector3(0.55, 0.015, 2.6)), "mat": "marking_white", "p": Vector3(-1.8, 0.0, -1.6)},
		{"m": _box(Vector3(0.55, 0.015, 2.6)), "mat": "marking_white", "p": Vector3(-0.6, 0.0, -1.6)},
		{"m": _box(Vector3(0.55, 0.015, 2.6)), "mat": "marking_white", "p": Vector3(0.6, 0.0, -1.6)},
		{"m": _box(Vector3(0.55, 0.015, 2.6)), "mat": "marking_white", "p": Vector3(1.8, 0.0, -1.6)},
		{"m": _box(Vector3(0.55, 0.015, 2.6)), "mat": "marking_white", "p": Vector3(3.0, 0.0, -1.6)},
	])
	_meshes["bus_bay"] = _bake_parts([
		{"m": _box(Vector3(0.24, 0.015, 7.2)), "mat": "marking_white", "p": Vector3(-2.1, 0.0, 0.0)},
		{"m": _box(Vector3(0.24, 0.015, 7.2)), "mat": "marking_white", "p": Vector3(2.1, 0.0, 0.0)},
		{"m": _box(Vector3(4.2, 0.015, 0.22)), "mat": "marking_yellow", "p": Vector3(0.0, 0.0, -3.6)},
		{"m": _box(Vector3(4.2, 0.015, 0.22)), "mat": "marking_yellow", "p": Vector3(0.0, 0.0, 3.6)},
	])

	var base_car_parts: Array = [
		{"m": _box(Vector3(1.80, 0.54, 4.30)), "mat": "cruiser_body", "p": Vector3(0.0, 0.52, 0.0)},
		{"m": _box(Vector3(1.52, 0.48, 2.15)), "mat": "glass", "p": Vector3(0.0, 0.98, 0.08)},
		{"m": _box(Vector3(1.48, 0.12, 1.85)), "mat": "cruiser_body", "p": Vector3(0.0, 1.24, 0.10)},
		{"m": _box(Vector3(1.42, 0.10, 0.06)), "mat": "lamp_lens", "p": Vector3(0.0, 0.58, -2.14)},
	]
	for wx in [-0.82, 0.82]:
		for wz in [-1.32, 1.32]:
			base_car_parts.append({"m": _cyl(0.32, 0.32, 0.22, 10), "mat": "curb_black", "p": Vector3(wx, 0.32, wz), "r": Vector3(0.0, 0.0, PI * 0.5)})
	_meshes["civilian_car"] = _bake_parts(base_car_parts)

	var cruiser_parts := base_car_parts.duplicate()
	cruiser_parts.append({"m": _box(Vector3(1.10, 0.09, 0.22)), "mat": "metal_dark", "p": Vector3(0.0, 1.34, 0.05)})
	cruiser_parts.append({"m": _box(Vector3(0.45, 0.10, 0.24)), "mat": "beacon_red", "p": Vector3(-0.30, 1.36, 0.05)})
	cruiser_parts.append({"m": _box(Vector3(0.45, 0.10, 0.24)), "mat": "blue_led", "p": Vector3(0.30, 1.36, 0.05)})
	_meshes["security_cruiser"] = _bake_parts(cruiser_parts)

	var van_parts: Array = [
		{"m": _box(Vector3(2.05, 0.65, 4.95)), "mat": "van_body", "p": Vector3(0.0, 0.58, 0.0)},
		{"m": _box(Vector3(2.00, 1.25, 3.55)), "mat": "van_body", "p": Vector3(0.0, 1.50, 0.55)},
		{"m": _box(Vector3(1.82, 0.58, 0.95)), "mat": "glass", "p": Vector3(0.0, 1.30, -1.68)},
		{"m": _box(Vector3(2.04, 0.16, 3.60)), "mat": "curb_yellow", "p": Vector3(0.0, 1.15, 0.55)},
	]
	for wx in [-0.94, 0.94]:
		for wz in [-1.45, 1.55]:
			van_parts.append({"m": _cyl(0.32, 0.32, 0.22, 10), "mat": "curb_black", "p": Vector3(wx, 0.32, wz), "r": Vector3(0.0, 0.0, PI * 0.5)})
	_meshes["transit_van"] = _bake_parts(van_parts)

	# Shared collision shapes
	_shapes["barrier"] = _box_shape(Vector3(0.50, 0.85, 2.22))
	_shapes["bollard"] = _box_shape(Vector3(0.28, 0.92, 0.28))
	_shapes["pole"] = _box_shape(Vector3(0.22, 4.4, 0.22))
	_shapes["sign_post"] = _box_shape(Vector3(0.22, 2.8, 0.22))
	_shapes["totem"] = _box_shape(Vector3(0.90, 2.4, 0.28))
	_shapes["util"] = _box_shape(Vector3(1.26, 1.5, 0.80))
	_shapes["planter"] = _box_shape(Vector3(1.8, 1.0, 1.8))
	_shapes["car"] = _box_shape(Vector3(1.86, 1.45, 4.35))
	_shapes["van"] = _box_shape(Vector3(2.08, 2.2, 5.0))


func _box(sz: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = sz
	return m


func _cyl(top_r: float, bot_r: float, h: float, segs: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	m.radial_segments = segs
	return m


func _box_shape(sz: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = sz
	return s


func _bake_parts(parts: Array) -> ArrayMesh:
	var by_mat: Dictionary = {}
	for part in parts:
		var mk: String = part["mat"]
		if not by_mat.has(mk):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_mat[mk] = st
		var st_cur: SurfaceTool = by_mat[mk]
		var rot: Vector3 = part.get("r", Vector3.ZERO)
		var basis := Basis.from_euler(rot)
		var xf := Transform3D(basis, part["p"])
		st_cur.append_from(part["m"], 0, xf)

	var mesh := ArrayMesh.new()
	for mk in by_mat.keys():
		var st_done: SurfaceTool = by_mat[mk]
		var surf_idx := mesh.get_surface_count()
		st_done.commit(mesh)
		if _mats.has(mk):
			mesh.surface_set_material(surf_idx, _mats[mk])
	return mesh


func _spawn_mesh_prop(parent: Node3D, mesh_key: String, pos: Vector3, rot_y: float = 0.0, vis_end: float = 95.0, shape_key: String = "", col_offset: Vector3 = Vector3.ZERO) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[mesh_key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	root.add_child(mi)
	if not shape_key.is_empty():
		var sb := StaticBody3D.new()
		sb.position = col_offset
		var cs := CollisionShape3D.new()
		cs.shape = _shapes[shape_key]
		sb.add_child(cs)
		root.add_child(sb)
	parent.add_child(root)
	return root


func add_security_barrier(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	_spawn_mesh_prop(parent, "barrier", pos, rot_y, 90.0, "barrier", Vector3(0.0, 0.425, 0.0))


func add_traffic_cone(parent: Node3D, pos: Vector3) -> void:
	_spawn_mesh_prop(parent, "cone", pos, 0.0, 65.0)


func add_bollard(parent: Node3D, pos: Vector3) -> void:
	_spawn_mesh_prop(parent, "bollard", pos, 0.0, 80.0, "bollard", Vector3(0.0, 0.46, 0.0))


func add_cctv_mast(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	_spawn_mesh_prop(parent, "cctv_mast", pos, rot_y, 90.0, "pole", Vector3(0.0, 2.2, 0.0))


func add_street_sign(parent: Node3D, pos: Vector3, rot_y: float, text_str: String) -> void:
	var root := _spawn_mesh_prop(parent, "sign", pos, rot_y, 85.0, "sign_post", Vector3(0.0, 1.4, 0.0))
	for side_sign in [1.0, -1.0]:
		var lbl := Label3D.new()
		lbl.text = text_str
		lbl.font_size = 28
		lbl.outline_size = 4
		lbl.modulate = Color(0.96, 0.88, 0.62)
		lbl.outline_modulate = Color(0.06, 0.08, 0.12)
		lbl.pixel_size = 0.0042
		lbl.position = Vector3(0.0, 2.48, side_sign * 0.048)
		if side_sign < 0.0:
			lbl.rotation.y = PI
		lbl.visibility_range_end = 75.0
		root.add_child(lbl)


func add_directory_totem(parent: Node3D, pos: Vector3, rot_y: float, header_text: String) -> void:
	var root := _spawn_mesh_prop(parent, "totem", pos, rot_y, 85.0, "totem", Vector3(0.0, 1.2, 0.0))
	for side_sign in [1.0, -1.0]:
		var lbl := Label3D.new()
		lbl.text = header_text
		lbl.font_size = 24
		lbl.outline_size = 4
		lbl.modulate = Color(0.12, 0.18, 0.24)
		lbl.outline_modulate = Color(0.88, 0.94, 0.98)
		lbl.pixel_size = 0.0036
		lbl.position = Vector3(0.0, 1.42, side_sign * 0.126)
		if side_sign < 0.0:
			lbl.rotation.y = PI
		lbl.visibility_range_end = 75.0
		root.add_child(lbl)


func add_utility_cabinet(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	_spawn_mesh_prop(parent, "util_box", pos, rot_y, 90.0, "util", Vector3(0.0, 0.75, 0.0))


func add_planter_box(parent: Node3D, pos: Vector3) -> void:
	_spawn_mesh_prop(parent, "planter", pos, 0.0, 85.0, "planter", Vector3(0.0, 0.50, 0.0))


func add_parked_patrol_cruiser(parent: Node3D, pos: Vector3, rot_y: float = 0.0, is_security: bool = true) -> void:
	var mk := "security_cruiser" if is_security else "civilian_car"
	_spawn_mesh_prop(parent, mk, pos, rot_y, 105.0, "car", Vector3(0.0, 0.725, 0.0))


func add_parked_transit_van(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> void:
	_spawn_mesh_prop(parent, "transit_van", pos, rot_y, 105.0, "van", Vector3(0.0, 1.1, 0.0))


func add_road_stop_zone(parent: Node3D, z_pos: float, surface_y: float = 0.008) -> void:
	_spawn_mesh_prop(parent, "stop_zone", Vector3(0.0, surface_y, z_pos), 0.0, 95.0)


func add_bus_bay_markings(parent: Node3D, x_center: float, z_center: float, surface_y: float = 0.158) -> void:
	_spawn_mesh_prop(parent, "bus_bay", Vector3(x_center, surface_y, z_center), 0.0, 95.0)
