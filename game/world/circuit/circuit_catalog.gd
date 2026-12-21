## Procedural Nayagarh International GP Circuit (Hybrid Formula + GT) — H4.4.
## Single-source-of-truth closed Catmull-Rom spline (~1.9-2.0 km, 15.0m wide, clockwise)
## generates per-chunk asphalt mesh + exact trimesh colliders, apex kerbs, runoff,
## safety barriers, dedicated pit lane + garages, start gantry + 5 lights, 2x4 grid,
## braking boards, grandstands, marshal posts, paddock access road, and RaceDefinition.
class_name CircuitCatalog
extends RefCounted

const RaceDefScript := preload("res://game/race/race_definition.gd")

const CHUNK_SIZE := 64.0
const TRACK_HALF_WIDTH := 7.5      # 15.0m wide racing surface
const RUNOFF_HALF_WIDTH := 14.8    # Gravel/asphalt runoff outside track edge
const BARRIER_HEIGHT := 1.35
const KERB_WIDTH := 1.3
const SAMPLES_COUNT := 128

const MAIN_STRAIGHT_Z := 240.0
const START_FINISH_X := 435.0
const PIT_LANE_Z := 262.0
const PIT_LANE_X0 := 255.0
const PIT_LANE_X1 := 615.0
const PIT_ENTRY_GAP_X0 := 250.0
const PIT_ENTRY_GAP_X1 := 290.0
const PIT_EXIT_GAP_X0 := 580.0
const PIT_EXIT_GAP_X1 := 620.0
const PADDOCK_SPAWN_POS := Vector3(132.0, 0.05, 384.0)
const PADDOCK_ENTRY_Z := 384.0
const PADDOCK_ENTRY_GAP_Z0 := 373.0
const PADDOCK_ENTRY_GAP_Z1 := 395.0
const PADDOCK_ENTRY_MAX_X := 215.0

const MAT_ASPHALT := "res://game/world/downtown/assets/materials/mat_asphalt_avenue.tres"

# Clockwise Hybrid Formula + GT control points (+X = East, +Z = South, ~1836m lap):
# Main straight (445m) -> T1 heavy hairpin -> T2-4 technical S-bends -> T5 fast sweeper
# -> T6 tight braking corner -> T7-8 flowing chicane -> T9 long final corner
const CONTROL_POINTS: Array[Vector2] = [
	Vector2(220.0, 240.0),
	Vector2(360.0, 240.0),
	Vector2(500.0, 240.0),
	Vector2(665.0, 240.0),
	Vector2(735.0, 256.0), # T1 Hairpin entry
	Vector2(768.0, 306.0), # T1 Hairpin apex
	Vector2(726.0, 356.0), # T1 Hairpin exit
	Vector2(648.0, 384.0), # T2 S-bend left
	Vector2(676.0, 438.0), # T3 S-bend right
	Vector2(742.0, 492.0), # T4 S-bend exit
	Vector2(692.0, 556.0), # T5 Fast sweeper entry
	Vector2(576.0, 582.0), # T5 Fast sweeper apex
	Vector2(432.0, 584.0), # T5/Back straight
	Vector2(304.0, 578.0), # T6 braking approach
	Vector2(216.0, 556.0), # T6 tight right corner
	Vector2(196.0, 494.0), # T6 exit north
	Vector2(248.0, 440.0), # T7 chicane right
	Vector2(204.0, 380.0), # T8 chicane left
	Vector2(188.0, 314.0), # T9 final corner entry
	Vector2(184.0, 262.0), # T9 final corner apex
]

static var _cached_samples: Array[Dictionary] = []
static var _cached_length: float = 0.0
static var _shared_mats: Dictionary = {}


static func _get_shared_mat(key: String, col: Color, rough: float = 0.78, metallic: float = 0.0, unshaded: bool = false, emit_col: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := _make_mat(col, rough, metallic, unshaded, emit_col, emit_e)
	_shared_mats[key] = m
	return m


static func get_scene_paths() -> Dictionary:
	return {
		"circ_asphalt": MAT_ASPHALT,
	}


static func get_track_samples() -> Array[Dictionary]:
	if not _cached_samples.is_empty():
		return _cached_samples
	var cp_n := CONTROL_POINTS.size()
	var pts: Array[Vector2] = []
	var per_seg := maxi(4, int(ceilf(float(SAMPLES_COUNT) / float(cp_n))))
	for i in range(cp_n):
		var p0 := CONTROL_POINTS[(i - 1 + cp_n) % cp_n]
		var p1 := CONTROL_POINTS[i]
		var p2 := CONTROL_POINTS[(i + 1) % cp_n]
		var p3 := CONTROL_POINTS[(i + 2) % cp_n]
		for j in range(per_seg):
			var t := float(j) / float(per_seg)
			pts.append(_catmull_rom(p0, p1, p2, p3, t))

	var n := pts.size()
	var cum := 0.0
	_cached_samples.clear()
	for i in range(n):
		var p_prev := pts[(i - 1 + n) % n]
		var p_cur := pts[i]
		var p_next := pts[(i + 1) % n]
		var fwd := (p_next - p_prev)
		fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector2.RIGHT
		var right := Vector2(-fwd.y, fwd.x)
		var d_in := (p_cur - p_prev).normalized()
		var d_out := (p_next - p_cur).normalized()
		var cross_y := d_in.x * d_out.y - d_in.y * d_out.x
		var ang := acos(clampf(d_in.dot(d_out), -1.0, 1.0))
		var signed_curv := ang * (1.0 if cross_y > 0.0 else -1.0)
		var seg_len := p_cur.distance_to(p_next)
		_cached_samples.append({
			"idx": i,
			"pos": p_cur,
			"fwd": fwd,
			"right": right,
			"curv": signed_curv,
			"arc_s": cum,
			"seg_len": seg_len,
		})
		cum += seg_len
	_cached_length = cum
	return _cached_samples


static func get_total_lap_length() -> float:
	if _cached_samples.is_empty():
		get_track_samples()
	return _cached_length


static func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


static func _make_mat(col: Color, rough: float = 0.78, metallic: float = 0.0, unshaded: bool = false, emit_col: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = emit_e
	return m


static func _add_box(parent: Node3D, node_name: String, sz: Vector3, pos: Vector3, mat: Material, add_col: bool = false, vis_end: float = 240.0) -> MeshInstance3D:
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


static func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, norm: Vector3, tile_m: float = 4.0) -> void:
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


static func _in_pit_gap(pt: Vector2) -> bool:
	if absf(pt.y - MAIN_STRAIGHT_Z) > 22.0:
		return false
	return (pt.x >= PIT_ENTRY_GAP_X0 and pt.x <= PIT_ENTRY_GAP_X1) or (pt.x >= PIT_EXIT_GAP_X0 and pt.x <= PIT_EXIT_GAP_X1)


static func _in_paddock_gap(pt: Vector2) -> bool:
	return pt.x <= PADDOCK_ENTRY_MAX_X and pt.y >= PADDOCK_ENTRY_GAP_Z0 and pt.y <= PADDOCK_ENTRY_GAP_Z1


static func populate_chunk(chunk: Node3D, coords: Vector2i, scenes: Dictionary) -> void:
	var cx := float(coords.x) * CHUNK_SIZE
	var cz := float(coords.y) * CHUNK_SIZE
	var chunk_rect := Rect2(cx - 32.0, cz - 32.0, 64.0, 64.0)
	var hit_rect := chunk_rect.grow(RUNOFF_HALF_WIDTH + 6.0)

	# Continuous infield ground slab at Y = -0.05 (prevents any void drop!)
	var ground_mat := _get_shared_mat("ground", Color(0.22, 0.30, 0.19, 1.0), 0.96)
	_add_box(chunk, "CircuitGround", Vector3(64.0, 0.20, 64.0), Vector3(0.0, -0.15, 0.0), ground_mat, true, 260.0)

	var samples := get_track_samples()
	var n := samples.size()

	var st_asph := SurfaceTool.new(); st_asph.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_runoff := SurfaceTool.new(); st_runoff.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_kerb_r := SurfaceTool.new(); st_kerb_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_kerb_w := SurfaceTool.new(); st_kerb_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_line := SurfaceTool.new(); st_line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bar := SurfaceTool.new(); st_bar.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_track := false
	var has_kerb_r := false
	var has_kerb_w := false
	var has_bar := false

	for i in range(n):
		var s0: Dictionary = samples[i]
		var s1: Dictionary = samples[(i + 1) % n]
		var p0: Vector2 = s0["pos"]
		var p1: Vector2 = s1["pos"]
		var mid := (p0 + p1) * 0.5
		if not chunk_rect.has_point(mid):
			continue
		if not hit_rect.has_point(mid):
			continue
		has_track = true

		var r0: Vector2 = s0["right"]
		var r1: Vector2 = s1["right"]
		var l0 := Vector3(p0.x - cx, 0.0, p0.y - cz)
		var l1 := Vector3(p1.x - cx, 0.0, p1.y - cz)
		var vr0 := Vector3(r0.x, 0.0, r0.y)
		var vr1 := Vector3(r1.x, 0.0, r1.y)

		# 1. Asphalt racing ribbon (15.0m wide, Y = 0.008 cleanly above infield ground Y = -0.05)
		_quad(st_asph, l0 - vr0 * TRACK_HALF_WIDTH + Vector3(0, 0.008, 0), l0 + vr0 * TRACK_HALF_WIDTH + Vector3(0, 0.008, 0), l1 + vr1 * TRACK_HALF_WIDTH + Vector3(0, 0.008, 0), l1 - vr1 * TRACK_HALF_WIDTH + Vector3(0, 0.008, 0), Vector3.UP, 4.0)

		# 2. White track-edge lines (Y = 0.022)
		for side: float in [-1.0, 1.0]:
			var off_in: float = side * (TRACK_HALF_WIDTH - 0.35)
			var off_out: float = side * (TRACK_HALF_WIDTH - 0.12)
			_quad(st_line, l0 + vr0 * off_in + Vector3(0, 0.022, 0), l0 + vr0 * off_out + Vector3(0, 0.022, 0), l1 + vr1 * off_out + Vector3(0, 0.022, 0), l1 + vr1 * off_in + Vector3(0, 0.022, 0), Vector3.UP, 1.0)

		# 3. Runoff gravel/asphalt aprons outside both edges (Y = -0.015)
		for side: float in [-1.0, 1.0]:
			var ri: float = side * TRACK_HALF_WIDTH
			var ro: float = side * RUNOFF_HALF_WIDTH
			_quad(st_runoff, l0 + vr0 * minf(ri, ro) + Vector3(0, -0.015, 0), l0 + vr0 * maxf(ri, ro) + Vector3(0, -0.015, 0), l1 + vr1 * maxf(ri, ro) + Vector3(0, -0.015, 0), l1 + vr1 * minf(ri, ro) + Vector3(0, -0.015, 0), Vector3.UP, 5.0)

		# 4. Apex rumble kerbs where curvature is noticeable
		var curv_mag := absf(float(s0["curv"])) + absf(float(s1["curv"]))
		if curv_mag > 0.08:
			var use_red := (i % 2 == 0)
			var k_st := st_kerb_r if use_red else st_kerb_w
			if use_red:
				has_kerb_r = true
			else:
				has_kerb_w = true
			for side in [-1.0, 1.0]:
				var ki: float = side * TRACK_HALF_WIDTH
				var ko: float = side * (TRACK_HALF_WIDTH + KERB_WIDTH)
				_quad(k_st, l0 + vr0 * minf(ki, ko) + Vector3(0, 0.032, 0), l0 + vr0 * maxf(ki, ko) + Vector3(0, 0.032, 0), l1 + vr1 * maxf(ki, ko) + Vector3(0, 0.032, 0), l1 + vr1 * minf(ki, ko) + Vector3(0, 0.032, 0), Vector3.UP, 1.0)

		# 5. Outer concrete/steel safety barriers (leave pit gaps on main straight & paddock entry gap at T8!)
		for side: float in [-1.0, 1.0]:
			var is_inside_pit_edge: bool = (side > 0.0 and absf(mid.y - MAIN_STRAIGHT_Z) < 16.0 and mid.x >= PIT_LANE_X0 - 15.0 and mid.x <= PIT_LANE_X1 + 15.0)
			if is_inside_pit_edge and _in_pit_gap(mid):
				continue
			if side < 0.0 and _in_paddock_gap(mid):
				continue
			var b_dist: float = (TRACK_HALF_WIDTH + 3.2) if is_inside_pit_edge else RUNOFF_HALF_WIDTH
			has_bar = true
			var b0: Vector3 = l0 + vr0 * (side * b_dist)
			var b1: Vector3 = l1 + vr1 * (side * b_dist)
			var b0o: Vector3 = l0 + vr0 * (side * (b_dist + 0.7))
			var b1o: Vector3 = l1 + vr1 * (side * (b_dist + 0.7))
			var face_n := Vector3(-r0.x * side, 0.0, -r0.y * side).normalized()
			_quad(st_bar, b0, b0 + Vector3(0, BARRIER_HEIGHT, 0), b1 + Vector3(0, BARRIER_HEIGHT, 0), b1, face_n, 2.0)
			_quad(st_bar, b0 + Vector3(0, BARRIER_HEIGHT, 0), b0o + Vector3(0, BARRIER_HEIGHT, 0), b1o + Vector3(0, BARRIER_HEIGHT, 0), b1 + Vector3(0, BARRIER_HEIGHT, 0), Vector3.UP, 2.0)
			_quad(st_bar, b0o + Vector3(0, BARRIER_HEIGHT, 0), b0o, b1o, b1o + Vector3(0, BARRIER_HEIGHT, 0), -face_n, 2.0)

	if has_track:
		var asph_mat: Material = scenes.get("circ_asphalt") as Material
		if asph_mat == null and ResourceLoader.exists(MAT_ASPHALT):
			asph_mat = load(MAT_ASPHALT) as Material
		if asph_mat == null:
			asph_mat = _make_mat(Color(0.14, 0.15, 0.17, 1.0), 0.86)
		var am := st_asph.commit()
		am.surface_set_material(0, asph_mat)
		var a_mi := MeshInstance3D.new()
		a_mi.name = "CircuitTrackMesh"
		a_mi.mesh = am
		a_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		a_mi.visibility_range_end = 280.0
		chunk.add_child(a_mi)

		# Exact trimesh collider from the SAME asphalt surface mesh
		var a_sb := StaticBody3D.new()
		a_sb.name = "CircuitTrackCol"
		var a_cs := CollisionShape3D.new()
		a_cs.shape = am.create_trimesh_shape()
		a_sb.add_child(a_cs)
		chunk.add_child(a_sb)

		var rm := st_runoff.commit()
		rm.surface_set_material(0, _get_shared_mat("runoff", Color(0.56, 0.52, 0.44, 1.0), 0.94))
		var r_mi := MeshInstance3D.new()
		r_mi.name = "CircuitRunoff"
		r_mi.mesh = rm
		r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r_mi.visibility_range_end = 260.0
		chunk.add_child(r_mi)

		var lm := st_line.commit()
		lm.surface_set_material(0, _get_shared_mat("edge_line", Color(0.95, 0.96, 0.98, 1.0), 0.65, 0.0, true))
		var l_mi := MeshInstance3D.new()
		l_mi.name = "CircuitEdgeLines"
		l_mi.mesh = lm
		l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_mi.visibility_range_end = 220.0
		chunk.add_child(l_mi)

	if has_kerb_r:
		var km_r := st_kerb_r.commit()
		km_r.surface_set_material(0, _get_shared_mat("kerb_r", Color(0.86, 0.14, 0.12, 1.0), 0.65))
		var kr_mi := MeshInstance3D.new(); kr_mi.mesh = km_r
		kr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kr_mi.visibility_range_end = 220.0
		chunk.add_child(kr_mi)
	if has_kerb_w:
		var km_w := st_kerb_w.commit()
		km_w.surface_set_material(0, _get_shared_mat("kerb_w", Color(0.94, 0.94, 0.96, 1.0), 0.65))
		var kw_mi := MeshInstance3D.new(); kw_mi.mesh = km_w
		kw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kw_mi.visibility_range_end = 220.0
		chunk.add_child(kw_mi)

	if has_bar:
		var bm := st_bar.commit()
		bm.surface_set_material(0, _get_shared_mat("barrier", Color(0.76, 0.78, 0.82, 1.0), 0.72))
		var b_mi := MeshInstance3D.new()
		b_mi.name = "CircuitBarriers"
		b_mi.mesh = bm
		b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_mi.visibility_range_end = 250.0
		chunk.add_child(b_mi)
		var b_sb := StaticBody3D.new()
		var b_cs := CollisionShape3D.new()
		b_cs.shape = bm.create_trimesh_shape()
		b_sb.add_child(b_cs)
		chunk.add_child(b_sb)

	# Place venue infrastructure cleanly by chunk containment
	_populate_venue_features(chunk, chunk_rect, cx, cz, scenes)


static func _populate_venue_features(chunk: Node3D, rect: Rect2, cx: float, cz: float, scenes: Dictionary) -> void:
	var asph_mat: Material = scenes.get("circ_asphalt") as Material
	if asph_mat == null and ResourceLoader.exists(MAT_ASPHALT):
		asph_mat = load(MAT_ASPHALT) as Material
	if asph_mat == null:
		asph_mat = _make_mat(Color(0.15, 0.16, 0.18, 1.0), 0.88)

	# 1. Paddock Access Road from Highway East Gate (96, 384) -> Paddock Plaza (160, 384) -> GP Track Entrance (208, 384)
	if rect.has_point(Vector2(128.0, 384.0)):
		_add_box(chunk, "PaddockAccessRoad", Vector3(64.0, 0.20, 24.0), Vector3(128.0 - cx, -0.10, 384.0 - cz), asph_mat, true, 260.0)
		var p_mat := _get_shared_mat("paddock_steel", Color(0.08, 0.10, 0.14, 1.0), 0.55)
		_add_box(chunk, "PaddockArchL", Vector3(0.6, 7.2, 0.6), Vector3(114.0 - cx, 3.6, 371.5 - cz), p_mat, true)
		_add_box(chunk, "PaddockArchR", Vector3(0.6, 7.2, 0.6), Vector3(114.0 - cx, 3.6, 396.5 - cz), p_mat, true)
		_add_box(chunk, "PaddockArchTop", Vector3(1.0, 1.5, 26.0), Vector3(114.0 - cx, 7.4, 384.0 - cz), _get_shared_mat("paddock_red", Color(0.84, 0.16, 0.12, 1.0), 0.4), false)
		var lbl := Label3D.new()
		lbl.text = "NAYAGARH INTL GP CIRCUIT"
		lbl.font_size = 54
		lbl.outline_size = 6
		lbl.position = Vector3(113.4 - cx, 7.4, 384.0 - cz)
		lbl.rotation.y = -PI * 0.5
		chunk.add_child(lbl)
		# Lane stripes continuing seamlessly into the GP Track Entrance Apron
		var white_p := _get_shared_mat("paddock_white", Color(0.95, 0.96, 0.98, 1.0), 0.6, 0.0, true)
		var yellow_p := _get_shared_mat("paddock_yellow", Color(0.95, 0.76, 0.18, 1.0), 0.6, 0.0, true)
		for lx in [104.0, 118.0, 132.0, 146.0]:
			_add_box(chunk, "PaddockDash", Vector3(5.5, 0.02, 0.18), Vector3(lx - cx, 0.022, 384.0 - cz), white_p, false, 180.0)
		_add_box(chunk, "PaddockEdgeN", Vector3(64.0, 0.02, 0.20), Vector3(128.0 - cx, 0.022, 373.5 - cz), yellow_p, false, 180.0)
		_add_box(chunk, "PaddockEdgeS", Vector3(64.0, 0.02, 0.20), Vector3(128.0 - cx, 0.022, 394.5 - cz), yellow_p, false, 180.0)

	# 1b. Continuous drivable Paddock Entrance Apron bridging X=160 -> GP Circuit T8 (X=208, Z=384)
	if rect.has_point(Vector2(184.0, 384.0)):
		_add_box(chunk, "PaddockTrackConnector", Vector3(48.0, 0.20, 20.0), Vector3(184.0 - cx, -0.096, 384.0 - cz), asph_mat, true, 260.0)
		var bar_mat := _get_shared_mat("barrier", Color(0.76, 0.78, 0.82, 1.0), 0.72)
		_add_box(chunk, "ConnectorWallN", Vector3(31.0, 1.15, 0.7), Vector3(175.5 - cx, 0.575, 373.65 - cz), bar_mat, true, 220.0)
		_add_box(chunk, "ConnectorWallS", Vector3(31.0, 1.15, 0.7), Vector3(175.5 - cx, 0.575, 394.35 - cz), bar_mat, true, 220.0)
		var white_c := _get_shared_mat("paddock_white", Color(0.95, 0.96, 0.98, 1.0), 0.6, 0.0, true)
		for cx_d in [168.0, 180.0, 192.0]:
			_add_box(chunk, "ConnectorDash", Vector3(5.5, 0.02, 0.18), Vector3(cx_d - cx, 0.026, 384.0 - cz), white_c, false, 180.0)
		var entry_lbl := Label3D.new()
		entry_lbl.text = "TRACK ACCESS  >>>  GP CIRCUIT"
		entry_lbl.font_size = 38
		entry_lbl.outline_size = 5
		entry_lbl.modulate = Color(0.98, 0.86, 0.28, 1.0)
		entry_lbl.position = Vector3(168.0 - cx, 3.2, 373.6 - cz)
		entry_lbl.rotation.y = PI
		chunk.add_child(entry_lbl)

	# 2. Dedicated Pit Lane (Z = 262.0, X in [255..615], 8.0m wide) + Pit Wall + Pit Garages
	for px in [288.0, 352.0, 416.0, 480.0, 544.0, 608.0]:
		if rect.has_point(Vector2(px, PIT_LANE_Z)):
			var seg_w := 64.0
			_add_box(chunk, "PitLaneDeck", Vector3(seg_w, 0.16, 8.0), Vector3(px - cx, -0.075, PIT_LANE_Z - cz), asph_mat, true, 240.0)
			var pit_line := _make_mat(Color(0.95, 0.78, 0.22, 1.0), 0.6, 0.0, true)
			_add_box(chunk, "PitBoxLine", Vector3(8.5, 0.02, 0.18), Vector3(px - cx, 0.018, (PIT_LANE_Z + 2.8) - cz), pit_line, false, 180.0)
	if rect.has_point(Vector2(416.0, 279.0)):
		# Pit Building & 4 Open Garage Bays
		var wall_m := _make_mat(Color(0.88, 0.90, 0.93, 1.0), 0.55)
		var roof_m := _make_mat(Color(0.14, 0.18, 0.24, 1.0), 0.45, 0.4)
		var bay_m := _make_mat(Color(0.06, 0.07, 0.09, 1.0), 0.9)
		_add_box(chunk, "PitBuildingBody", Vector3(58.0, 6.2, 12.0), Vector3(416.0 - cx, 3.1, 281.0 - cz), wall_m, true, 260.0)
		_add_box(chunk, "PitCanopy", Vector3(62.0, 0.55, 16.0), Vector3(416.0 - cx, 6.4, 278.0 - cz), roof_m, false, 260.0)
		for bx in [-21.0, -7.0, 7.0, 21.0]:
			_add_box(chunk, "GarageBay", Vector3(9.5, 3.8, 0.4), Vector3((416.0 + bx) - cx, 1.9, 274.8 - cz), bay_m, false, 200.0)
		var pit_lbl := Label3D.new()
		pit_lbl.text = "PIT GARAGES  //  SPEED LIMIT 60 KM/H"
		pit_lbl.font_size = 40
		pit_lbl.outline_size = 5
		pit_lbl.modulate = Color(0.98, 0.80, 0.22, 1.0)
		pit_lbl.position = Vector3(416.0 - cx, 7.4, 270.0 - cz)
		pit_lbl.rotation.y = PI
		chunk.add_child(pit_lbl)

	# 3. Start/Finish Overhead Gantry + 5 Starting Lights + Checkered Line + 8 Grid Boxes
	if rect.has_point(Vector2(START_FINISH_X, MAIN_STRAIGHT_Z)):
		var steel := _make_mat(Color(0.22, 0.25, 0.30, 1.0), 0.48, 0.6)
		var gx := START_FINISH_X - cx
		var gz := MAIN_STRAIGHT_Z - cz
		_add_box(chunk, "SF_PillarN", Vector3(0.55, 7.6, 0.55), Vector3(gx, 3.8, gz - 8.8), steel, true, 260.0)
		_add_box(chunk, "SF_PillarS", Vector3(0.55, 7.6, 0.55), Vector3(gx, 3.8, gz + 8.8), steel, true, 260.0)
		_add_box(chunk, "SF_Bridge", Vector3(1.6, 1.35, 18.6), Vector3(gx, 7.2, gz), steel, false, 260.0)
		var red_light := _make_mat(Color(0.95, 0.14, 0.10, 1.0), 0.3, 0.0, false, Color(1.0, 0.12, 0.08), 2.2)
		for loff in [-4.0, -2.0, 0.0, 2.0, 4.0]:
			_add_box(chunk, "StartLight", Vector3(0.4, 0.48, 0.48), Vector3(gx - 0.85, 6.2, gz + loff), red_light, false, 200.0)
		var white_m := _make_mat(Color(0.96, 0.96, 0.98, 1.0), 0.6, 0.0, true)
		var black_m := _make_mat(Color(0.05, 0.06, 0.07, 1.0), 0.7, 0.0, true)
		for ri in range(10):
			for ci in range(2):
				var sq_m := white_m if ((ri + ci) % 2 == 0) else black_m
				_add_box(chunk, "SF_Chk", Vector3(0.75, 0.025, 1.45), Vector3(gx + (ci - 0.5) * 0.75, 0.022, gz - 6.5 + float(ri) * 1.45), sq_m, false, 190.0)

	# 8 Staggered Grid Boxes (2 columns x 4 rows, 4.5m lateral, 8.0m longitudinal)
	var grid_mat := _make_mat(Color(0.96, 0.96, 0.98, 1.0), 0.6, 0.0, true)
	for slot in range(8):
		var row := int(slot / 2)
		var col := slot % 2
		var gx_w := START_FINISH_X - 16.0 - float(row) * 8.0
		var gz_w := MAIN_STRAIGHT_Z + (-2.25 if col == 0 else 2.25)
		if rect.has_point(Vector2(gx_w, gz_w)):
			_add_box(chunk, "GridBox_%d" % slot, Vector3(0.22, 0.02, 2.2), Vector3(gx_w + 2.1 - cx, 0.022, gz_w - cz), grid_mat, false, 160.0)
			_add_box(chunk, "GridL_%d" % slot, Vector3(1.6, 0.02, 0.16), Vector3(gx_w + 1.3 - cx, 0.022, gz_w - 1.1 - cz), grid_mat, false, 160.0)
			_add_box(chunk, "GridR_%d" % slot, Vector3(1.6, 0.02, 0.16), Vector3(gx_w + 1.3 - cx, 0.022, gz_w + 1.1 - cz), grid_mat, false, 160.0)

	# 4. Grandstand Silhouettes (North straight & South sweeper)
	var gs_mat := _make_mat(Color(0.24, 0.28, 0.34, 1.0), 0.72)
	var roof_gs := _make_mat(Color(0.88, 0.90, 0.94, 1.0), 0.5)
	if rect.has_point(Vector2(435.0, 208.0)):
		_add_box(chunk, "MainGrandstand", Vector3(60.0, 9.0, 14.0), Vector3(435.0 - cx, 4.5, 208.0 - cz), gs_mat, true, 280.0)
		_add_box(chunk, "MainGSRoof", Vector3(62.0, 0.8, 17.0), Vector3(435.0 - cx, 10.2, 209.5 - cz), roof_gs, false, 280.0)
	if rect.has_point(Vector2(490.0, 550.0)):
		_add_box(chunk, "SouthGrandstand", Vector3(52.0, 7.5, 12.0), Vector3(490.0 - cx, 3.75, 550.0 - cz), gs_mat, true, 280.0)

	# 5. Braking Boards (150m / 100m / 50m) ahead of T1 hairpin & T6 corner
	var br_mat := _make_mat(Color(0.95, 0.96, 0.98, 1.0), 0.45)
	for spec in [
		{"pos": Vector2(510.0, 224.0), "txt": "150"},
		{"pos": Vector2(560.0, 224.0), "txt": "100"},
		{"pos": Vector2(610.0, 224.0), "txt": "50"},
		{"pos": Vector2(390.0, 562.0), "txt": "150"},
		{"pos": Vector2(340.0, 562.0), "txt": "100"},
		{"pos": Vector2(290.0, 554.0), "txt": "50"},
	]:
		var bp: Vector2 = spec["pos"]
		if rect.has_point(bp):
			_add_box(chunk, "BrakeBoard", Vector3(0.25, 1.4, 1.8), Vector3(bp.x - cx, 1.1, bp.y - cz), br_mat, false, 180.0)
			var bl := Label3D.new()
			bl.text = String(spec["txt"])
			bl.font_size = 44
			bl.modulate = Color(0.90, 0.12, 0.10, 1.0)
			bl.position = Vector3(bp.x - cx, 1.1, bp.y - cz + (0.2 if bp.y < 300.0 else -0.2))
			bl.rotation.y = PI * 0.5
			chunk.add_child(bl)

	# 6. Marshal Posts
	var mp_mat := _make_mat(Color(0.96, 0.56, 0.14, 1.0), 0.65)
	for mp in [Vector2(786.0, 300.0), Vector2(642.0, 438.0), Vector2(178.0, 515.0), Vector2(170.0, 326.0)]:
		if rect.has_point(mp):
			_add_box(chunk, "MarshalPost", Vector3(2.8, 3.0, 2.8), Vector3(mp.x - cx, 1.5, mp.y - cz), mp_mat, true, 200.0)


## Authoritative RaceDefinition built directly from the exact circuit spline.
static func create_gp_race_definition() -> RaceDefinition:
	var def := RaceDefScript.new()
	def.race_id = "nayagarh_intl_gp_circuit"
	def.race_name = "Nayagarh International GP"
	def.subtitle = "Hybrid Formula + GT Grand Prix Circuit"
	def.region_id = "circuit_nayagarh"
	def.event_category = "circuit"
	def.is_clockwise = true
	def.total_laps = 3
	def.countdown_seconds = 3
	def.default_ai_count = 7
	def.track_half_width = TRACK_HALF_WIDTH
	def.off_route_warning_distance = 36.0
	def.dnf_timeout_sec = 25.0
	def.post_player_finish_grace_sec = 18.0
	def.pit_enabled = true
	def.pit_speed_limit_mps = 16.7
	def.pit_entry_pos = Vector3(260.0, 0.0, PIT_LANE_Z)
	def.pit_exit_pos = Vector3(605.0, 0.0, PIT_LANE_Z)

	var boxes: Array[Transform3D] = []
	for bi in range(8):
		boxes.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(310.0 + float(bi) * 32.0, 0.05, PIT_LANE_Z)))
	def.pit_box_positions = boxes
	def.pit_lane_waypoints = [
		Vector3(255.0, 0.0, PIT_LANE_Z),
		Vector3(435.0, 0.0, PIT_LANE_Z),
		Vector3(615.0, 0.0, PIT_LANE_Z),
	]

	# Heading East (+X) in Godot (-Z forward) => yaw = -PI * 0.5
	var slots: Array[Transform3D] = []
	for slot in range(8):
		var row := int(slot / 2)
		var col := slot % 2
		var gx := START_FINISH_X - 16.0 - float(row) * 8.0
		var gz := MAIN_STRAIGHT_Z + (-2.25 if col == 0 else 2.25)
		slots.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(gx, 0.06, gz)))
	def.start_transform = slots[0]
	def.grid_slots = slots

	def.start_gate_pos = Vector3(START_FINISH_X, 0.0, MAIN_STRAIGHT_Z)
	def.start_gate_yaw = PI * 0.5
	def.start_gate_size = Vector3(16.0, 5.5, 4.5)

	# Build ordered AI waypoints starting right after Start/Finish line so WP0 aligns with start gate!
	var samples := get_track_samples()
	var n := samples.size()
	var start_i := 0
	var best_d2 := INF
	for i in range(n):
		var p: Vector2 = samples[i]["pos"]
		var d2 := p.distance_squared_to(Vector2(START_FINISH_X, MAIN_STRAIGHT_Z))
		if d2 < best_d2:
			best_d2 = d2
			start_i = i

	var wps: Array[Dictionary] = []
	var stride := 2 # ~64 smooth waypoints (~30m spacing)
	for k in range(0, n, stride):
		var s: Dictionary = samples[(start_i + k) % n]
		var p2: Vector2 = s["pos"]
		var c_mag := absf(float(s["curv"]))
		var spd := 31.0
		if c_mag > 0.22:
			spd = 14.5
		elif c_mag > 0.14:
			spd = 19.5
		elif c_mag > 0.08:
			spd = 25.0
		wps.append({"pos": Vector3(p2.x, 0.0, p2.y), "speed": spd})
	def.ai_waypoints = wps

	# 10 evenly spaced checkpoints aligned with exact waypoint vertices
	var cp_labels := [
		"Main Straight East", "Turn 1 Hairpin Exit", "Technical S-Bends",
		"Sector 2 Exit", "Fast Sweeper Entry", "Fast Sweeper Exit",
		"South Back Straight", "Turn 6 Braking Zone", "High-Speed Chicane",
		"Final Corner Exit",
	]
	var cps: Array[Dictionary] = []
	var wn := wps.size()
	for ci in range(10):
		var wi := int(roundf(float(ci + 1) * float(wn) / 11.0)) % wn
		var p_cur: Vector3 = wps[wi]["pos"]
		var p_nxt: Vector3 = wps[(wi + 1) % wn]["pos"]
		var d := p_nxt - p_cur
		var yaw_cp := atan2(-d.x, -d.z)
		cps.append({
			"pos": p_cur,
			"yaw": yaw_cp,
			"size": Vector3(16.0, 5.0, 5.0),
			"label": cp_labels[ci],
		})
	def.checkpoints = cps
	return def
