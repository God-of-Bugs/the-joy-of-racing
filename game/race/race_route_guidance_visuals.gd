## Batched race-only 3D directional guidance visuals (outer corner chevron boards + asphalt approach arrows).
## Uses 2 MultiMeshInstance3D batches with zero collision bodies, zero lights, and visibility_range culling.
class_name RaceRouteGuidanceVisuals
extends Node3D

var _corner_mm_inst: MultiMeshInstance3D = null
var _arrow_mm_inst: MultiMeshInstance3D = null
var _corner_placements: Array[Dictionary] = []
var _arrow_placements: Array[Dictionary] = []


func configure(race_def: RaceDefinition) -> void:
	for child in get_children():
		child.queue_free()
	_corner_mm_inst = null
	_arrow_mm_inst = null
	_corner_placements.clear()
	_arrow_placements.clear()

	if not race_def:
		visible = false
		return

	_corner_placements = _build_verified_corner_boards(race_def)
	_arrow_placements = _build_verified_road_arrows(race_def)

	if not _corner_placements.is_empty():
		var c_mm := MultiMesh.new()
		c_mm.transform_format = MultiMesh.TRANSFORM_3D
		c_mm.mesh = _build_corner_chevron_board_mesh()
		c_mm.instance_count = _corner_placements.size()
		for i in range(_corner_placements.size()):
			c_mm.set_instance_transform(i, _corner_placements[i]["transform"] as Transform3D)
		_corner_mm_inst = MultiMeshInstance3D.new()
		_corner_mm_inst.name = "CornerChevronsMM"
		_corner_mm_inst.multimesh = c_mm
		_corner_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_corner_mm_inst.visibility_range_end = 135.0
		add_child(_corner_mm_inst)

	if not _arrow_placements.is_empty():
		var a_mm := MultiMesh.new()
		a_mm.transform_format = MultiMesh.TRANSFORM_3D
		a_mm.mesh = _build_road_chevron_arrow_mesh()
		a_mm.instance_count = _arrow_placements.size()
		for i in range(_arrow_placements.size()):
			a_mm.set_instance_transform(i, _arrow_placements[i]["transform"] as Transform3D)
		_arrow_mm_inst = MultiMeshInstance3D.new()
		_arrow_mm_inst.name = "RoadArrowsMM"
		_arrow_mm_inst.multimesh = a_mm
		_arrow_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arrow_mm_inst.visibility_range_end = 135.0
		add_child(_arrow_mm_inst)

	visible = false


func set_race_visible(enabled: bool) -> void:
	visible = enabled


func get_corner_board_count() -> int:
	return _corner_placements.size()


func get_road_arrow_count() -> int:
	return _arrow_placements.size()


func get_corner_placements() -> Array[Dictionary]:
	return _corner_placements.duplicate(true)


func get_arrow_placements() -> Array[Dictionary]:
	return _arrow_placements.duplicate(true)


static func _build_board_transform(pos: Vector3, exit_dir: Vector3, _approach_dir: Vector3, extra_yaw: float = 0.0) -> Transform3D:
	# Mesh chevrons always point along local +X on both +Z and -Z faces.
	# Aligning local +X to corner exit_dir keeps chevron direction accurate from either face.
	var x_axis := Vector3(exit_dir.x, 0.0, exit_dir.z).normalized()
	var y_axis := Vector3.UP
	var z_axis := x_axis.cross(y_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis).orthonormalized()
	if absf(extra_yaw) > 0.001:
		basis = basis.rotated(Vector3.UP, extra_yaw)
	return Transform3D(basis, pos)


static func _build_verified_corner_boards(race_def: RaceDefinition) -> Array[Dictionary]:
	# 1. Data-driven corner boards exported directly by track/circuit definitions (preferred for new circuits).
	if not race_def.corner_board_placements.is_empty():
		var custom_out: Array[Dictionary] = []
		for sp: Dictionary in race_def.corner_board_placements:
			var p: Vector3 = sp.get("pos", Vector3.ZERO) as Vector3
			var e: Vector3 = sp.get("dir", Vector3.RIGHT) as Vector3
			var y_rot: float = float(sp.get("yaw", 0.0))
			if e.length_squared() < 0.001:
				e = Vector3.RIGHT
			custom_out.append({
				"turn": int(sp.get("turn", 0)),
				"pos": p,
				"dir": e.normalized(),
				"transform": _build_board_transform(p, e, e, y_rot),
			})
		return custom_out

	# 2. Legacy Downtown verified sidewalk placements (preserves exact H4-Nav prop clearance).
	var out: Array[Dictionary] = []
	if race_def.race_id != "nayagarh_downtown_circuit":
		return _build_procedural_corner_boards(race_def)

	var specs: Array[Dictionary] = [
		# Turn 1: South Gateway outer sidewalk (Z = 134.9, barricades at Z = 137.8), exit West (-X)
		{"pos": Vector3(-1.5, 1.02, 134.9), "exit": Vector3(-1, 0, 0), "in": Vector3(0, 0, 1), "turn": 1, "yaw": 0.0},
		{"pos": Vector3(-6.0, 1.02, 134.9), "exit": Vector3(-1, 0, 0), "in": Vector3(0, 0, 1), "turn": 1, "yaw": 0.0},
		{"pos": Vector3(-10.5, 1.02, 134.9), "exit": Vector3(-1, 0, 0), "in": Vector3(0, 0, 1), "turn": 1, "yaw": 0.0},
		# Turn 2: SW Corner outer sidewalk (X = -69.8, barricades at X = -72.6), exit North (-Z)
		{"pos": Vector3(-69.8, 1.02, 131.5), "exit": Vector3(0, 0, -1), "in": Vector3(-1, 0, 0), "turn": 2, "yaw": 0.0},
		{"pos": Vector3(-69.8, 1.02, 127.0), "exit": Vector3(0, 0, -1), "in": Vector3(-1, 0, 0), "turn": 2, "yaw": 0.0},
		{"pos": Vector3(-69.8, 1.02, 122.5), "exit": Vector3(0, 0, -1), "in": Vector3(-1, 0, 0), "turn": 2, "yaw": 0.0},
		# Turn 3: NW Corner outer sidewalk (Z = -134.9, barricades at Z = -137.6), exit East (+X)
		{"pos": Vector3(-65.5, 1.02, -134.9), "exit": Vector3(1, 0, 0), "in": Vector3(0, 0, -1), "turn": 3, "yaw": 0.0},
		{"pos": Vector3(-60.5, 1.02, -134.9), "exit": Vector3(1, 0, 0), "in": Vector3(0, 0, -1), "turn": 3, "yaw": 0.0},
		{"pos": Vector3(-55.5, 1.02, -134.9), "exit": Vector3(1, 0, 0), "in": Vector3(0, 0, -1), "turn": 3, "yaw": 0.0},
		# Turn 4: NE Corner outer sidewalk (X = +69.8, barricades at X = +72.6), exit South (+Z)
		{"pos": Vector3(69.8, 1.02, -131.5), "exit": Vector3(0, 0, 1), "in": Vector3(1, 0, 0), "turn": 4, "yaw": 0.0},
		{"pos": Vector3(69.8, 1.02, -127.0), "exit": Vector3(0, 0, 1), "in": Vector3(1, 0, 0), "turn": 4, "yaw": 0.0},
		{"pos": Vector3(69.8, 1.02, -122.5), "exit": Vector3(0, 0, 1), "in": Vector3(1, 0, 0), "turn": 4, "yaw": 0.0},
		# Turn 5: East T-junction outer East sidewalk (X = 69.8, off East Ave asphalt), canted NW toward oncoming racers
		{"pos": Vector3(69.8, 1.02, -68.5), "exit": Vector3(-1, 0, 0), "in": Vector3(0, 0, 1), "turn": 5, "yaw": 0.42},
		{"pos": Vector3(69.8, 1.02, -62.5), "exit": Vector3(-1, 0, 0), "in": Vector3(0, 0, 1), "turn": 5, "yaw": 0.42},
	]
	for sp: Dictionary in specs:
		var p: Vector3 = sp["pos"] as Vector3
		var e: Vector3 = sp["exit"] as Vector3
		var a: Vector3 = sp["in"] as Vector3
		var y_rot: float = float(sp["yaw"])
		out.append({
			"turn": int(sp["turn"]),
			"pos": p,
			"dir": e.normalized(),
			"transform": _build_board_transform(p, e, a, y_rot),
		})
	return out


static func _build_procedural_corner_boards(race_def: RaceDefinition) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var wps := race_def.ai_waypoints
	var n := wps.size()
	if n < 6:
		return out
	var half_w := float(race_def.track_half_width) if ("track_half_width" in race_def and race_def.track_half_width > 2.0) else 7.0
	var offset_out := half_w + 1.8
	var turn_num := 0
	var last_placed_idx := -4
	for i in range(n):
		if i - last_placed_idx < 3:
			continue
		var p_prev := wps[(i - 1 + n) % n].get("pos", Vector3.ZERO) as Vector3
		var p_cur := wps[i].get("pos", Vector3.ZERO) as Vector3
		var p_next := wps[(i + 1) % n].get("pos", Vector3.ZERO) as Vector3
		var d_in := p_cur - p_prev
		var d_out := p_next - p_cur
		d_in.y = 0.0
		d_out.y = 0.0
		if d_in.length_squared() < 0.01 or d_out.length_squared() < 0.01:
			continue
		d_in = d_in.normalized()
		d_out = d_out.normalized()
		var dot_v := clampf(d_in.dot(d_out), -1.0, 1.0)
		var ang_deg := rad_to_deg(acos(dot_v))
		if ang_deg < 24.0:
			continue
		# Outer edge is opposite the turn direction (cross product sign)
		var cross_y := d_in.x * d_out.z - d_in.z * d_out.x
		var right_in := Vector3(-d_in.z, 0.0, d_in.x)
		var outer_dir := -right_in if cross_y > 0.0 else right_in
		var board_pos := Vector3(p_cur.x, p_cur.y + 1.05, p_cur.z) + outer_dir * offset_out
		turn_num += 1
		last_placed_idx = i
		out.append({
			"turn": turn_num,
			"pos": board_pos,
			"dir": d_out,
			"transform": _build_board_transform(board_pos, d_out, d_in, 0.0),
		})
	return out


static func _build_verified_road_arrows(race_def: RaceDefinition) -> Array[Dictionary]:
	# Flush asphalt arrows derived from ai_waypoints tangent pairs.
	var out: Array[Dictionary] = []
	var wps := race_def.ai_waypoints
	var n := wps.size()
	if n < 4:
		return out

	var sample_segs: Array[Dictionary] = []
	if not race_def.road_arrow_samples.is_empty():
		sample_segs = race_def.road_arrow_samples
	elif race_def.race_id == "nayagarh_downtown_circuit":
		# Curated Downtown segment samples avoiding crosswalk bars while illuminating approaches & Turn 6 chicane.
		sample_segs = [
			{"seg": 1, "t": 0.72}, # Vikas South approach -> Turn 1 (Z ~ 88.5)
			{"seg": 2, "t": 0.62}, # Vikas South braking zone -> Turn 1 (Z ~ 107.9)
			{"seg": 7, "t": 0.68}, # South Gateway West approach -> Turn 2 (X ~ -44.9)
			{"seg": 8, "t": 0.65}, # South Gateway West entry -> Turn 2 (X ~ -55.5)
			{"seg": 14, "t": 0.74}, # West Ave North approach -> Turn 3 (Z ~ -92.1)
			{"seg": 15, "t": 0.45}, # West Ave North braking zone -> Turn 3 (Z ~ -109.0)
			{"seg": 21, "t": 0.70}, # North Hub East approach -> Turn 4 (X ~ 42.0)
			{"seg": 22, "t": 0.55}, # North Hub East entry -> Turn 4 (X ~ 53.5)
			{"seg": 26, "t": 0.65}, # East Ave South approach -> Turn 5 (Z ~ -82.2)
			{"seg": 27, "t": 0.42}, # East Ave South entry -> Turn 5 (Z ~ -73.9)
			{"seg": 31, "t": 0.65}, # North Cross St -> Turn 6 chicane approach (X ~ 16.3)
			{"seg": 32, "t": 0.45}, # Chicane entry (X ~ 5.3)
			{"seg": 33, "t": 0.55}, # Chicane S-bend apex into Vikas South (X ~ -2.5, Z ~ -59.2)
			{"seg": 34, "t": 0.60}, # Vikas Final Sprint exit (X ~ -4.4, Z ~ -47.6)
			{"seg": 35, "t": 0.55}, # Vikas Final Sprint before CP8 (Z ~ -32.1)
			{"seg": 37, "t": 0.25}, # Pre-grid lead-in to Start/Finish (Z ~ 6.0)
		]
	else:
		# Generic stride placement for pro circuits and custom races (approx every ~4th waypoint).
		var stride := maxi(2, int(roundf(float(n) / 20.0)))
		for i in range(0, n, stride):
			sample_segs.append({"seg": i, "t": 0.5})

	for s: Dictionary in sample_segs:
		var seg_i: int = int(s["seg"])
		if seg_i < 0 or seg_i >= n:
			continue
		var t: float = float(s["t"])
		var pa: Vector3 = wps[seg_i].get("pos", Vector3.ZERO) as Vector3
		var pb: Vector3 = wps[(seg_i + 1) % n].get("pos", Vector3.ZERO) as Vector3
		var delta := pb - pa
		delta.y = 0.0
		if delta.length_squared() < 0.01:
			continue
		var fwd := delta.normalized()
		var pos := pa.lerp(pb, t)
		pos.y = lerpf(pa.y, pb.y, t) + 0.022
		# Mesh chevron nose points along local -Z
		var z_axis := -fwd
		var y_axis := Vector3.UP
		var x_axis := y_axis.cross(z_axis).normalized()
		var xf := Transform3D(Basis(x_axis, y_axis, z_axis).orthonormalized(), pos)
		out.append({
			"seg": seg_i,
			"pos": pos,
			"dir": fwd,
			"transform": xf,
		})
	return out


static func _build_corner_chevron_board_mesh() -> ArrayMesh:
	# 1.9m wide x 1.0m tall double-sided unshaded panel; chevrons point +X in local space on both faces.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bg_col := Color(0.06, 0.08, 0.11, 1.0)
	var chev_col := Color(1.0, 0.78, 0.14, 1.0)

	for z_sign: float in [1.0, -1.0]:
		var z := z_sign * 0.03
		var norm := Vector3(0.0, 0.0, z_sign)
		# Dark background backing rectangle [-0.95..0.95, -0.50..0.50]
		_add_quad_to_st(st,
			Vector3(-0.95, -0.50, z), Vector3(0.95, -0.50, z),
			Vector3(0.95, 0.50, z), Vector3(-0.95, 0.50, z),
			norm, bg_col, z_sign < 0.0)

		# Two bold chevron arrows pointing +X cleanly ahead of both faces
		var cz := z_sign * 0.038
		for ox: float in [-0.46, 0.24]:
			# Upper arm (\) -> tip at (+0.26, 0)
			_add_quad_to_st(st,
				Vector3(ox - 0.18, 0.36, cz), Vector3(ox, 0.36, cz),
				Vector3(ox + 0.32, 0.0, cz), Vector3(ox + 0.14, 0.0, cz),
				norm, chev_col, z_sign < 0.0)
			# Lower arm (/) -> tip at (+0.26, 0)
			_add_quad_to_st(st,
				Vector3(ox + 0.14, 0.0, cz), Vector3(ox + 0.32, 0.0, cz),
				Vector3(ox, -0.36, cz), Vector3(ox - 0.18, -0.36, cz),
				norm, chev_col, z_sign < 0.0)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


static func _build_road_chevron_arrow_mesh() -> ArrayMesh:
	# Flush double V-chevron painted on asphalt pointing local -Z (forward direction).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.24, 0.98, 0.60, 0.88)
	var norm := Vector3.UP

	for oz: float in [0.65, -0.75]:
		_add_quad_to_st(st,
			Vector3(-1.55, 0.0, oz + 0.95), Vector3(-0.98, 0.0, oz + 0.95),
			Vector3(0.0, 0.0, oz - 0.35), Vector3(0.0, 0.0, oz - 0.98),
			norm, col, false)
		_add_quad_to_st(st,
			Vector3(0.98, 0.0, oz + 0.95), Vector3(1.55, 0.0, oz + 0.95),
			Vector3(0.0, 0.0, oz - 0.98), Vector3(0.0, 0.0, oz - 0.35),
			norm, col, false)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


static func _add_quad_to_st(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	norm: Vector3,
	col: Color,
	flip_winding: bool
) -> void:
	var verts: Array = [p0, p1, p2, p0, p2, p3] if not flip_winding else [p0, p2, p1, p0, p3, p2]
	for v_var in verts:
		var v: Vector3 = v_var as Vector3
		st.set_normal(norm)
		st.set_color(col)
		st.add_vertex(v)
