## Modular Connected South Gateway Expressway catalog & chunk builder (H4.3).
## Links Downtown (0, 2) South edge (Z=160) to Grand Interchange (0, 6) (Z=384),
## branching East to Nayagarh International GP Circuit (X=96, Z=384) and reserving
## closed future portals for Western Desert Corridor & Southern Coastal Harbour.
class_name HighwayCatalog
extends RefCounted

const CHUNK_SIZE := 64.0
const HW_HALF_WIDTH := 12.0       # 24m total width
const CARRIAGEWAY_WIDTH := 9.5    # 2 x 9.5m dual carriageways
const MEDIAN_HALF_WIDTH := 1.0    # 2m central median
const PORTAL_Z := 160.0
const INTERCHANGE_Z := 384.0
const CIRCUIT_GATE_X := 96.0

const MAT_ASPHALT := "res://game/world/downtown/assets/materials/mat_asphalt_avenue.tres"
const MAT_GRANITE := "res://game/world/downtown/assets/materials/mat_sidewalk_granite.tres"
const MAT_CHARCOAL := "res://game/world/downtown/assets/materials/mat_acp_charcoal.tres"
const MAT_SILVER := "res://game/world/downtown/assets/materials/mat_acp_silver.tres"
const LAMP_SCENE := "res://game/world/downtown/props/prop_avenue_dual_lamp.tscn"
const TREE_SCENE := "res://scene/nexus_street/props/urban_tree.tscn"

static var _shared_mats: Dictionary = {}
static var _deck_geom_cache: Dictionary = {} # String "z0:z1" -> { road_mesh, road_shape, med_mesh, med_shape, bar_mesh, bar_shape, white_mesh, yellow_mesh }


static func _get_shared_mat(key: String, col: Color, rough: float = 0.72, metallic: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := _make_colored_mat(col, rough, metallic, unshaded)
	_shared_mats[key] = m
	return m


static func get_scene_paths() -> Dictionary:
	return {
		"hw_asphalt": MAT_ASPHALT,
		"hw_granite": MAT_GRANITE,
		"hw_charcoal": MAT_CHARCOAL,
		"hw_silver": MAT_SILVER,
		"hw_lamp": LAMP_SCENE,
		"hw_tree": TREE_SCENE,
	}


## Analytical highway deck elevation (smooth cosine overpass, max grade = 4.4% <= 6%).
static func get_highway_elevation(world_z: float) -> float:
	if world_z <= 224.0 or world_z >= 352.0:
		return 0.0
	if world_z < 288.0:
		var t := (world_z - 224.0) / 64.0
		return 1.8 * 0.5 * (1.0 - cos(t * PI))
	var t_down := (world_z - 288.0) / 64.0
	return 1.8 * 0.5 * (1.0 + cos(t_down * PI))


static func _make_colored_mat(col: Color, rough: float = 0.72, metallic: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _add_box_mesh(parent: Node3D, node_name: String, sz: Vector3, pos: Vector3, mat: Material, add_col: bool = false, vis_end: float = 210.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	parent.add_child(mi)
	if add_col:
		var sb := StaticBody3D.new()
		sb.name = node_name + "_Col"
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sz
		cs.shape = bs
		cs.position = pos
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


static func _add_gantry(parent: Node3D, pos: Vector3, rot_y: float, top_text: String, sub_text: String, span_w: float = 25.0) -> void:
	var g := Node3D.new()
	g.name = "NHGantry"
	g.position = pos
	g.rotation.y = rot_y
	parent.add_child(g)

	var steel_mat := _get_shared_mat("steel", Color(0.32, 0.36, 0.40, 1.0), 0.55, 0.5)
	var board_mat := _get_shared_mat("nh_green", Color(0.05, 0.36, 0.20, 1.0), 0.42, 0.1) # Indian National Highway Green
	var border_mat := _get_shared_mat("white_u", Color(0.95, 0.96, 0.98, 1.0), 0.4, 0.0, true)

	_add_box_mesh(g, "PillarL", Vector3(0.45, 7.6, 0.45), Vector3(-span_w * 0.5, 3.8, 0.0), steel_mat, true, 240.0)
	_add_box_mesh(g, "PillarR", Vector3(0.45, 7.6, 0.45), Vector3(span_w * 0.5, 3.8, 0.0), steel_mat, true, 240.0)
	_add_box_mesh(g, "CrossBeam", Vector3(span_w + 0.5, 0.42, 0.45), Vector3(0.0, 7.4, 0.0), steel_mat, false, 240.0)
	_add_box_mesh(g, "Board", Vector3(minf(span_w - 2.0, 18.0), 2.5, 0.22), Vector3(0.0, 6.45, 0.0), board_mat, false, 240.0)
	_add_box_mesh(g, "Border", Vector3(minf(span_w - 1.8, 18.2), 0.14, 0.26), Vector3(0.0, 7.72, 0.0), border_mat, false, 240.0)

	for face_sign in [1.0, -1.0]:
		var l1 := Label3D.new()
		l1.text = top_text
		l1.font_size = 54
		l1.pixel_size = 0.009
		l1.outline_size = 8
		l1.modulate = Color(1.0, 1.0, 1.0, 1.0)
		l1.position = Vector3(0.0, 6.82, face_sign * 0.24)
		l1.rotation.y = 0.0 if face_sign > 0.0 else PI
		l1.visibility_range_end = 220.0
		g.add_child(l1)

		var l2 := Label3D.new()
		l2.text = sub_text
		l2.font_size = 36
		l2.pixel_size = 0.008
		l2.outline_size = 6
		l2.modulate = Color(0.98, 0.84, 0.28, 1.0)
		l2.position = Vector3(0.0, 5.88, face_sign * 0.24)
		l2.rotation.y = 0.0 if face_sign > 0.0 else PI
		l2.visibility_range_end = 220.0
		g.add_child(l2)


static func _add_closed_portal_gate(parent: Node3D, pos: Vector3, rot_y: float, title_txt: String, sub_txt: String) -> void:
	var gate := Node3D.new()
	gate.name = "FuturePortalGate"
	gate.position = pos
	gate.rotation.y = rot_y
	parent.add_child(gate)

	var conc_mat := _get_shared_mat("portal_conc", Color(0.62, 0.64, 0.66, 1.0), 0.85)
	var hazard_mat := _get_shared_mat("portal_hazard", Color(0.94, 0.62, 0.12, 1.0), 0.55)
	_add_box_mesh(gate, "SealBarrier", Vector3(24.8, 1.45, 1.2), Vector3(0.0, 0.725, 0.0), conc_mat, true, 220.0)
	for bx in [-9.0, -3.0, 3.0, 9.0]:
		_add_box_mesh(gate, "Stripe", Vector3(2.8, 0.28, 1.32), Vector3(bx, 1.15, 0.0), hazard_mat, false, 200.0)
	_add_gantry(gate, Vector3(0.0, 0.0, 0.0), 0.0, title_txt, sub_txt, 25.0)


static func _get_or_build_deck_geom(world_z0: float, world_z1: float, scenes: Dictionary) -> Dictionary:
	var cache_key := "%d:%d" % [int(roundf(world_z0)), int(roundf(world_z1))]
	if _deck_geom_cache.has(cache_key):
		return _deck_geom_cache[cache_key] as Dictionary

	var center_z := (world_z0 + world_z1) * 0.5
	var is_flat := (
		is_zero_approx(get_highway_elevation(world_z0))
		and is_zero_approx(get_highway_elevation(center_z))
		and is_zero_approx(get_highway_elevation(world_z1))
		and is_zero_approx(get_highway_elevation(lerpf(world_z0, world_z1, 0.25)))
		and is_zero_approx(get_highway_elevation(lerpf(world_z0, world_z1, 0.75)))
	)
	var steps := 1 if is_flat else 16
	var dz := (world_z1 - world_z0) / float(steps)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_med := SurfaceTool.new()
	st_med.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bar := SurfaceTool.new()
	st_bar.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(steps):
		var z0 := world_z0 + float(i) * dz
		var z1 := z0 + dz
		var y0 := get_highway_elevation(z0)
		var y1 := get_highway_elevation(z1)
		var lz0 := z0 - center_z
		var lz1 := z1 - center_z
		var dy := y1 - y0
		var norm := Vector3(0.0, dz, -dy).normalized()
		# Road surface quad [-12.0 .. +12.0]
		_quad(st, Vector3(-12.0, y0, lz0), Vector3(12.0, y0, lz0), Vector3(12.0, y1, lz1), Vector3(-12.0, y1, lz1), norm, 4.0)
		# Central raised median ([-1.0 .. +1.0], height 0.55m)
		_quad(st_med, Vector3(-1.0, y0 + 0.55, lz0), Vector3(1.0, y0 + 0.55, lz0), Vector3(1.0, y1 + 0.55, lz1), Vector3(-1.0, y1 + 0.55, lz1), norm, 2.0)
		_quad(st_med, Vector3(-1.0, y0, lz0), Vector3(-1.0, y0 + 0.55, lz0), Vector3(-1.0, y1 + 0.55, lz1), Vector3(-1.0, y1, lz1), Vector3.LEFT, 2.0)
		_quad(st_med, Vector3(1.0, y0 + 0.55, lz0), Vector3(1.0, y0, lz0), Vector3(1.0, y1, lz1), Vector3(1.0, y1 + 0.55, lz1), Vector3.RIGHT, 2.0)
		# Outer concrete safety barriers at x = +-12.0 .. +-12.8, height 1.25m
		for side in [-1.0, 1.0]:
			var bx_in: float = side * 12.0
			var bx_out: float = side * 12.8
			var face_n := Vector3(-side, 0.0, 0.0)
			_quad(st_bar, Vector3(bx_in, y0, lz0), Vector3(bx_in, y0 + 1.25, lz0), Vector3(bx_in, y1 + 1.25, lz1), Vector3(bx_in, y1, lz1), face_n, 2.0)
			_quad(st_bar, Vector3(minf(bx_in, bx_out), y0 + 1.25, lz0), Vector3(maxf(bx_in, bx_out), y0 + 1.25, lz0), Vector3(maxf(bx_in, bx_out), y1 + 1.25, lz1), Vector3(minf(bx_in, bx_out), y1 + 1.25, lz1), norm, 2.0)

	# Merge all 8 dashed white lane dividers & 16 yellow edge lines into 2 batched SurfaceTool meshes!
	var st_white := SurfaceTool.new()
	st_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lane_x in [-5.75, 5.75]:
		for k in range(4):
			var lz := -24.0 + float(k) * 16.0
			var z0 := lz - 2.75
			var z1 := lz + 2.75
			var wy0 := get_highway_elevation(center_z + z0) + 0.025
			var wy1 := get_highway_elevation(center_z + z1) + 0.025
			var wn := Vector3(0.0, 5.5, -(wy1 - wy0)).normalized()
			_quad(st_white, Vector3(lane_x - 0.09, wy0, z0), Vector3(lane_x + 0.09, wy0, z0), Vector3(lane_x + 0.09, wy1, z1), Vector3(lane_x - 0.09, wy1, z1), wn, 1.0)

	var st_yellow := SurfaceTool.new()
	st_yellow.begin(Mesh.PRIMITIVE_TRIANGLES)
	for edge_x in [-10.5, 10.5]:
		for k in range(8):
			var lz := -28.0 + float(k) * 8.0
			var z0 := lz - 3.95
			var z1 := lz + 3.95
			var wy0 := get_highway_elevation(center_z + z0) + 0.025
			var wy1 := get_highway_elevation(center_z + z1) + 0.025
			var yn := Vector3(0.0, 7.9, -(wy1 - wy0)).normalized()
			_quad(st_yellow, Vector3(edge_x - 0.10, wy0, z0), Vector3(edge_x + 0.10, wy0, z0), Vector3(edge_x + 0.10, wy1, z1), Vector3(edge_x - 0.10, wy1, z1), yn, 1.0)

	var road_mat: Material = scenes.get("hw_asphalt") as Material
	if road_mat == null:
		road_mat = _get_shared_mat("hw_asphalt_fb", Color(0.16, 0.17, 0.19, 1.0), 0.88)
	var road_mesh := st.commit()
	road_mesh.surface_set_material(0, road_mat)

	var med_mesh := st_med.commit()
	med_mesh.surface_set_material(0, _get_shared_mat("median", Color(0.68, 0.70, 0.72, 1.0), 0.82))

	var bar_mesh := st_bar.commit()
	bar_mesh.surface_set_material(0, _get_shared_mat("barrier", Color(0.76, 0.78, 0.80, 1.0), 0.78))

	var white_mesh := st_white.commit()
	white_mesh.surface_set_material(0, _get_shared_mat("white_u", Color(0.92, 0.94, 0.96, 1.0), 0.65, 0.0, true))

	var yellow_mesh := st_yellow.commit()
	yellow_mesh.surface_set_material(0, _get_shared_mat("yellow_u", Color(0.95, 0.76, 0.18, 1.0), 0.65, 0.0, true))

	# Exact trimesh colliders directly from the SAME meshes -> ZERO lip/seam mismatch!
	var entry := {
		"road_mesh": road_mesh,
		"road_shape": road_mesh.create_trimesh_shape(),
		"med_mesh": med_mesh,
		"med_shape": med_mesh.create_trimesh_shape(),
		"bar_mesh": bar_mesh,
		"bar_shape": bar_mesh.create_trimesh_shape(),
		"white_mesh": white_mesh,
		"yellow_mesh": yellow_mesh,
	}
	_deck_geom_cache[cache_key] = entry
	return entry


static func _add_sloped_highway_deck(chunk: Node3D, world_z0: float, world_z1: float, scenes: Dictionary) -> void:
	var g := _get_or_build_deck_geom(world_z0, world_z1, scenes)

	var road_mi := MeshInstance3D.new()
	road_mi.name = "HighwayDeck"
	road_mi.mesh = g["road_mesh"] as Mesh
	road_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	road_mi.visibility_range_end = 260.0
	chunk.add_child(road_mi)

	var sb := StaticBody3D.new()
	sb.name = "HighwayDeckCol"
	var cs := CollisionShape3D.new()
	cs.shape = g["road_shape"] as Shape3D
	sb.add_child(cs)
	chunk.add_child(sb)

	var med_mi := MeshInstance3D.new()
	med_mi.name = "HighwayMedian"
	med_mi.mesh = g["med_mesh"] as Mesh
	med_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	med_mi.visibility_range_end = 220.0
	chunk.add_child(med_mi)

	var med_sb := StaticBody3D.new()
	var med_cs := CollisionShape3D.new()
	med_cs.shape = g["med_shape"] as Shape3D
	med_sb.add_child(med_cs)
	chunk.add_child(med_sb)

	var bar_mi := MeshInstance3D.new()
	bar_mi.name = "HighwayBarriers"
	bar_mi.mesh = g["bar_mesh"] as Mesh
	bar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar_mi.visibility_range_end = 220.0
	chunk.add_child(bar_mi)

	var bar_sb := StaticBody3D.new()
	var bar_cs := CollisionShape3D.new()
	bar_cs.shape = g["bar_shape"] as Shape3D
	bar_sb.add_child(bar_cs)
	chunk.add_child(bar_sb)

	var white_mi := MeshInstance3D.new()
	white_mi.name = "LaneDashes"
	white_mi.mesh = g["white_mesh"] as Mesh
	white_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	white_mi.visibility_range_end = 180.0
	chunk.add_child(white_mi)

	var yellow_mi := MeshInstance3D.new()
	yellow_mi.name = "EdgeLines"
	yellow_mi.mesh = g["yellow_mesh"] as Mesh
	yellow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	yellow_mi.visibility_range_end = 180.0
	chunk.add_child(yellow_mi)


static func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, norm: Vector3, tile_m: float) -> void:
	var inv := 1.0 / maxf(tile_m, 0.1)
	var tri_n := (p2 - p0).cross(p1 - p0)
	var flip := tri_n.dot(norm) < 0.0
	var a := p1 if not flip else p2
	var b := p2 if not flip else p1
	var c := p2 if not flip else p3
	var d := p3 if not flip else p2
	for v: Vector3 in [p0, a, b, p0, c, d]:
		st.set_normal(norm)
		st.set_uv(Vector2(v.x * inv, v.z * inv))
		st.add_vertex(v)


static func _add_ground_verge(chunk: Node3D, col: Color, with_trees: bool, scenes: Dictionary) -> void:
	var grass_mat := _get_shared_mat("verge_%s" % col.to_html(false), col, 0.96)
	_add_box_mesh(chunk, "VergeGround", Vector3(64.0, 0.20, 64.0), Vector3(0.0, -0.18, 0.0), grass_mat, true, 260.0)
	if with_trees and scenes.has("hw_tree"):
		var tree_ps: PackedScene = scenes["hw_tree"] as PackedScene
		if tree_ps:
			for tp in [Vector3(-18.0, -0.08, -16.0), Vector3(18.0, -0.08, 12.0), Vector3(-16.0, -0.08, 18.0)]:
				var ti := tree_ps.instantiate() as Node3D
				ti.position = tp
				_disable_shadows(ti)
				chunk.add_child(ti)


static func _disable_shadows(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(node as MeshInstance3D).visibility_range_end = 140.0
	for c in node.get_children():
		_disable_shadows(c)


## Open Downtown South Gateway chunk (0, 2) ONLY when highway_south is registered.
static func populate_open_south_gateway(chunk: Node3D, scenes: Dictionary) -> void:
	var road_mat: Material = scenes.get("dt_road_asphalt") as Material
	if road_mat == null and ResourceLoader.exists(MAT_ASPHALT):
		road_mat = load(MAT_ASPHALT) as Material
	if road_mat == null:
		road_mat = _make_colored_mat(Color(0.16, 0.17, 0.19, 1.0), 0.88)

	var sw_mat: Material = load(MAT_GRANITE) as Material if ResourceLoader.exists(MAT_GRANITE) else _make_colored_mat(Color(0.55, 0.56, 0.58, 1.0))

	# Full 64x64 flat asphalt deck at exact Y = 0.0 (seamless north into (0,1) and south into (0,3)!)
	_add_box_mesh(chunk, "OpenGatewayRoad", Vector3(64.0, 0.20, 64.0), Vector3(0.0, -0.10, 0.0), road_mat, true, 240.0)

	# Four corner sidewalk pads leaving X in [-12, +12] completely open straight through Z = [-32..+32]!
	_add_box_mesh(chunk, "SW_NW", Vector3(20.0, 0.14, 26.0), Vector3(-22.0, 0.07, -19.0), sw_mat, true, 200.0)
	_add_box_mesh(chunk, "SW_NE", Vector3(20.0, 0.14, 26.0), Vector3(22.0, 0.07, -19.0), sw_mat, true, 200.0)
	_add_box_mesh(chunk, "SW_SW", Vector3(20.0, 0.14, 26.0), Vector3(-22.0, 0.07, 19.0), sw_mat, true, 200.0)
	_add_box_mesh(chunk, "SW_SE", Vector3(20.0, 0.14, 26.0), Vector3(22.0, 0.07, 19.0), sw_mat, true, 200.0)

	# Side edge walls flanking the open expressway chute (never blocking X in [-12, +12])
	var wall_mat := _get_shared_mat("gw_wall", Color(0.72, 0.74, 0.76, 1.0), 0.80)
	_add_box_mesh(chunk, "ChuteWallW", Vector3(0.8, 1.25, 26.0), Vector3(-12.4, 0.625, 19.0), wall_mat, true, 200.0)
	_add_box_mesh(chunk, "ChuteWallE", Vector3(0.8, 1.25, 26.0), Vector3(12.4, 0.625, 19.0), wall_mat, true, 200.0)

	# Flanking Downtown buildings shifted cleanly outside X=+-22
	if scenes.has("corp_fincorp"):
		var f := (scenes["corp_fincorp"] as PackedScene).instantiate() as Node3D
		f.position = Vector3(-16.0, 0.14, -21.0)
		chunk.add_child(f)
	if scenes.has("dt_pragati"):
		var p := (scenes["dt_pragati"] as PackedScene).instantiate() as Node3D
		p.position = Vector3(16.0, 0.14, -21.0)
		p.rotation.y = PI
		chunk.add_child(p)

	# Center highway lane markings through Z in [-32..+32]
	var yellow_mat := _get_shared_mat("yellow_u", Color(0.95, 0.76, 0.18, 1.0), 0.65, 0.0, true)
	var white_mat := _get_shared_mat("white_u", Color(0.92, 0.94, 0.96, 1.0), 0.65, 0.0, true)
	_add_box_mesh(chunk, "MedianStart", Vector3(1.4, 0.35, 20.0), Vector3(0.0, 0.175, 22.0), wall_mat, true, 180.0)
	for lx in [-5.75, 5.75]:
		for sz in [-20.0, -10.0, 14.0, 24.0]:
			_add_box_mesh(chunk, "LaneLine", Vector3(0.16, 0.02, 4.8), Vector3(lx, 0.02, sz), white_mat, false, 180.0)
	_add_box_mesh(chunk, "EdgeW", Vector3(0.18, 0.02, 26.0), Vector3(-10.5, 0.02, 19.0), yellow_mat, false, 180.0)
	_add_box_mesh(chunk, "EdgeE", Vector3(0.18, 0.02, 26.0), Vector3(10.5, 0.02, 19.0), yellow_mat, false, 180.0)

	# Overhead Indian NH Exit Gantry announcing the open South Expressway!
	_add_gantry(chunk, Vector3(0.0, 0.0, 14.0), 0.0, "SOUTH EXPRESSWAY  NH-48", "GP CIRCUIT 250m  |  DESERT WEST  |  COASTAL SOUTH", 25.0)


static func populate_chunk(chunk: Node3D, coords: Vector2i, scenes: Dictionary) -> void:
	var cx := coords.x
	var cz := coords.y
	var center_z := float(cz) * CHUNK_SIZE

	if cx == 0 and cz in [3, 4, 5]:
		_add_ground_verge(chunk, Color(0.24, 0.30, 0.20, 1.0), true, scenes)
		_add_sloped_highway_deck(chunk, center_z - 32.0, center_z + 32.0, scenes)
		if cz == 3:
			_add_gantry(chunk, Vector3(0.0, 0.0, 4.0), 0.0, "NAYAGARH GP CIRCUIT  ->  200m", "FUTURE: MOUNTAIN PASS (N) | DESERT (W) | COASTAL (S)", 25.0)
		elif cz == 4:
			_add_gantry(chunk, Vector3(0.0, get_highway_elevation(center_z), 0.0), 0.0, "EXPRESSWAY OVERPASS  100 km/h", "KEEP LEFT  |  MERGE RIGHT FOR CIRCUIT", 25.0)
		if scenes.has("hw_lamp"):
			var lps := scenes["hw_lamp"] as PackedScene
			if lps:
				for lz in [-18.0, 18.0]:
					var li := lps.instantiate() as Node3D
					li.position = Vector3(0.0, get_highway_elevation(center_z + lz) + 0.52, lz)
					_disable_shadows(li)
					chunk.add_child(li)
		return

	if cx == 0 and cz == 6:
		# Grand Interchange (flat Y = 0.0): connects N (Downtown), E (GP Circuit), W (Desert Gate), S (Coastal Gate)
		_add_ground_verge(chunk, Color(0.25, 0.31, 0.21, 1.0), false, scenes)
		var road_mat: Material = scenes.get("hw_asphalt") as Material
		if road_mat == null:
			road_mat = _make_colored_mat(Color(0.16, 0.17, 0.19, 1.0), 0.88)
		_add_box_mesh(chunk, "InterchangeNS", Vector3(24.0, 0.20, 64.0), Vector3(0.0, -0.10, 0.0), road_mat, true, 260.0)
		_add_box_mesh(chunk, "InterchangeEW", Vector3(64.0, 0.20, 24.0), Vector3(0.0, -0.10, 0.0), road_mat, true, 260.0)
		_add_closed_portal_gate(chunk, Vector3(0.0, 0.0, 28.0), 0.0, "COASTAL HARBOUR HIGHWAY", "COMING IN FUTURE EXPANSION")
		_add_gantry(chunk, Vector3(18.0, 0.0, 0.0), PI * 0.5, "NAYAGARH INTL GP CIRCUIT", "PADDOCK & GRANDSTANDS  >>>", 25.0)
		_add_gantry(chunk, Vector3(-18.0, 0.0, 0.0), -PI * 0.5, "WESTERN DESERT CORRIDOR", "PORTAL RESERVED  <<<", 25.0)
		return

	if cx == -1 and cz == 6:
		# West Desert Corridor stub + closed future portal
		_add_ground_verge(chunk, Color(0.36, 0.32, 0.24, 1.0), false, scenes)
		var road_mat: Material = scenes.get("hw_asphalt") as Material
		if road_mat == null:
			road_mat = _make_colored_mat(Color(0.16, 0.17, 0.19, 1.0), 0.88)
		_add_box_mesh(chunk, "DesertStubEW", Vector3(64.0, 0.20, 24.0), Vector3(0.0, -0.10, 0.0), road_mat, true, 240.0)
		var bar_mat := _get_shared_mat("barrier", Color(0.76, 0.78, 0.80, 1.0), 0.78)
		_add_box_mesh(chunk, "BarN", Vector3(64.0, 1.25, 0.8), Vector3(0.0, 0.625, -12.4), bar_mat, true, 220.0)
		_add_box_mesh(chunk, "BarS", Vector3(64.0, 1.25, 0.8), Vector3(0.0, 0.625, 12.4), bar_mat, true, 220.0)
		_add_closed_portal_gate(chunk, Vector3(-24.0, 0.0, 0.0), PI * 0.5, "WESTERN DESERT CORRIDOR", "PORTAL SEALED — FUTURE REGION")
		return

	if cx == 1 and cz == 6:
		# East Circuit Approach Expressway -> connects seamlessly to circuit_nayagarh at X = 96.0, Z = 384.0
		_add_ground_verge(chunk, Color(0.24, 0.31, 0.21, 1.0), true, scenes)
		var road_mat: Material = scenes.get("hw_asphalt") as Material
		if road_mat == null:
			road_mat = _make_colored_mat(Color(0.16, 0.17, 0.19, 1.0), 0.88)
		_add_box_mesh(chunk, "CircuitApproachEW", Vector3(64.0, 0.20, 24.0), Vector3(0.0, -0.10, 0.0), road_mat, true, 260.0)
		var bar_mat := _get_shared_mat("barrier", Color(0.76, 0.78, 0.80, 1.0), 0.78)
		_add_box_mesh(chunk, "BarN", Vector3(64.0, 1.25, 0.8), Vector3(0.0, 0.625, -12.4), bar_mat, true, 220.0)
		_add_box_mesh(chunk, "BarS", Vector3(64.0, 1.25, 0.8), Vector3(0.0, 0.625, 12.4), bar_mat, true, 220.0)
		var white_mat := _get_shared_mat("white_u", Color(0.92, 0.94, 0.96, 1.0), 0.65, 0.0, true)
		var yellow_mat := _get_shared_mat("yellow_u", Color(0.95, 0.76, 0.18, 1.0), 0.65, 0.0, true)
		for sz in [-5.75, 5.75]:
			for lx in [-20.0, -6.0, 8.0, 22.0]:
				_add_box_mesh(chunk, "Dash", Vector3(5.5, 0.02, 0.18), Vector3(lx, 0.025, sz), white_mat, false, 180.0)
		_add_box_mesh(chunk, "EdgeN", Vector3(64.0, 0.02, 0.20), Vector3(0.0, 0.025, -10.5), yellow_mat, false, 180.0)
		_add_box_mesh(chunk, "EdgeS", Vector3(64.0, 0.02, 0.20), Vector3(0.0, 0.025, 10.5), yellow_mat, false, 180.0)
		_add_gantry(chunk, Vector3(14.0, 0.0, 0.0), PI * 0.5, "NAYAGARH INTL GP CIRCUIT", "WELCOME  |  PADDOCK STRAIGHT AHEAD", 25.0)
		return

	# Flanking landscaped verges for (-1, 3..5) and (1, 3..5) so zero void is visible
	_add_ground_verge(chunk, Color(0.22, 0.28, 0.19, 1.0), true, scenes)
