## Live Rotating Minimap HUD for THE JOY OF RACING.
## Renders actual Downtown road corridors, medians, race/showroom/district POIs,
## rival racer position, active route polyline, and rotated player heading chevron.
class_name MinimapHUD
extends CanvasLayer

const WorldMapDatabaseScript := preload("res://game/world/map/world_map_database.gd")

@export var zoom_px_per_meter: float = 1.45

@onready var card: PanelContainer = $MinimapCard
@onready var map_canvas: Control = $MinimapCard/Margin/VBox/RadarClip/RadarCanvas
@onready var footer_label: Label = $MinimapCard/Margin/VBox/FooterRow/RouteLabel
@onready var north_label: Label = $MinimapCard/Margin/VBox/RadarClip/NorthBadge

var _map_db: WorldMapDatabase = null
var _player_pos: Vector3 = Vector3.ZERO
var _player_yaw: float = 0.0
var _rival_pos: Vector3 = Vector3.ZERO
var _rival_yaw: float = 0.0
var _has_rival: bool = false
var _rivals: Array[Dictionary] = []

var _waypoint_active: bool = false
var _waypoint_pos: Vector3 = Vector3.ZERO
var _waypoint_name: String = ""
var _route_points: PackedVector2Array = PackedVector2Array()
var _route_distance: float = 0.0

var _race_active: bool = false
var _active_cp_idx: int = -1
var _race_finish_leg: bool = false
var _race_proj_wp_seg: int = -1
var _race_proj_point: Vector2 = Vector2.INF

var _buf_loop: PackedVector2Array = PackedVector2Array()
var _buf_active: PackedVector2Array = PackedVector2Array()
var _buf_next: PackedVector2Array = PackedVector2Array()
var _buf_gps: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	layer = 10
	if map_canvas and not map_canvas.draw.is_connected(_on_canvas_draw):
		map_canvas.draw.connect(_on_canvas_draw)
	_update_footer()


func set_map_database(db: WorldMapDatabase) -> void:
	_map_db = db
	_race_proj_wp_seg = -1
	_race_proj_point = Vector2.INF
	if map_canvas:
		map_canvas.queue_redraw()


func update_state(
	player_pos: Vector3,
	player_yaw: float,
	has_rival: bool = false,
	rival_pos: Vector3 = Vector3.ZERO,
	rival_yaw: float = 0.0,
	race_active: bool = false,
	active_cp_idx: int = -1,
	finish_leg: bool = false,
	rivals: Array[Dictionary] = []
) -> void:
	_player_pos = player_pos
	_player_yaw = player_yaw
	_has_rival = has_rival
	_rival_pos = rival_pos
	_rival_yaw = rival_yaw
	_rivals = rivals
	var prev_race := _race_active
	var prev_cp := _active_cp_idx
	var prev_fin := _race_finish_leg
	_race_active = race_active
	_active_cp_idx = active_cp_idx
	_race_finish_leg = race_active and (finish_leg or active_cp_idx < 0)
	if _map_db and _race_active:
		var t_gate: int = _get_effective_target_gate()
		var proj := _map_db.sample_track_projection(player_pos, t_gate)
		_race_proj_wp_seg = int(proj.get("seg_idx", -1))
		_race_proj_point = proj["point"] as Vector2 if bool(proj.get("valid", false)) else Vector2.INF
	else:
		_race_proj_wp_seg = -1
		_race_proj_point = Vector2.INF
	if prev_race != _race_active or prev_cp != _active_cp_idx or prev_fin != _race_finish_leg:
		_update_footer()
	if map_canvas:
		map_canvas.queue_redraw()


func set_waypoint_route(active: bool, wp_name: String, wp_pos: Vector3, points: PackedVector2Array, distance_m: float) -> void:
	_waypoint_active = active
	_waypoint_name = wp_name
	_waypoint_pos = wp_pos
	_route_points = points
	_route_distance = distance_m
	_update_footer()
	if map_canvas:
		map_canvas.queue_redraw()


func _update_footer() -> void:
	if not footer_label:
		return
	if _race_active:
		if _race_finish_leg:
			footer_label.text = "RACE // FINISH LINE"
		elif _active_cp_idx >= 0:
			footer_label.text = "RACE // CP %d" % (_active_cp_idx + 1)
		else:
			footer_label.text = "RACE IN PROGRESS"
	elif _waypoint_active:
		footer_label.text = "%s (%dm)" % [_waypoint_name, int(roundf(_route_distance))]
	else:
		footer_label.text = "[M] NAYAGARH MAP"


func _get_effective_target_gate() -> int:
	if not _map_db:
		return -1
	var total_cps := _map_db.race_checkpoints.size()
	if _race_finish_leg or _active_cp_idx < 0 or _active_cp_idx >= total_cps:
		return total_cps
	return _active_cp_idx


func _get_secondary_gate(target_gate: int) -> int:
	if not _map_db or _map_db.race_checkpoint_wp_indices.size() < 2:
		return -1
	return (target_gate + 1) % _map_db.race_checkpoint_wp_indices.size()


func _xform_world_array(src: PackedVector2Array, dst: PackedVector2Array, p_xz: Vector2, fwd: Vector2, right: Vector2, center: Vector2) -> void:
	var n := src.size()
	dst.resize(n)
	for i in range(n):
		dst[i] = _xf_pt(src[i], p_xz, fwd, right, center)


static func _clamp_point_to_margin(pt: Vector2, center: Vector2, rect_bounds: Rect2) -> Vector2:
	var dir := pt - center
	if dir.length_squared() < 0.001:
		return center
	var t_max := 1.0
	if absf(dir.x) > 0.0001:
		var tx: float = ((rect_bounds.end.x if dir.x > 0.0 else rect_bounds.position.x) - center.x) / dir.x
		if tx >= 0.0:
			t_max = minf(t_max, tx)
	if absf(dir.y) > 0.0001:
		var ty: float = ((rect_bounds.end.y if dir.y > 0.0 else rect_bounds.position.y) - center.y) / dir.y
		if ty >= 0.0:
			t_max = minf(t_max, ty)
	return center + dir * t_max


func world_to_minimap(world_xz: Vector2) -> Vector2:
	if not map_canvas:
		return Vector2.ZERO
	var center := map_canvas.size * 0.5
	var p_xz := Vector2(_player_pos.x, _player_pos.z)
	var fwd := Vector2(-sin(_player_yaw), -cos(_player_yaw)).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var rel := world_xz - p_xz
	return center + Vector2(rel.dot(right) * zoom_px_per_meter, -rel.dot(fwd) * zoom_px_per_meter)


func _on_canvas_draw() -> void:
	if not map_canvas or not _map_db:
		return
	var sz := map_canvas.size
	var center := sz * 0.5
	var fwd := Vector2(-sin(_player_yaw), -cos(_player_yaw)).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var p_xz := Vector2(_player_pos.x, _player_pos.z)

	# 1. Background urban block grid
	map_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.055, 0.075, 0.105, 1.0))

	# Helper transform closure (inline variables kept fast & allocation-free)
	for b_rect: Rect2 in _map_db.block_footprints:
		var pts := PackedVector2Array([
			_xf_pt(Vector2(b_rect.position.x, b_rect.position.y), p_xz, fwd, right, center),
			_xf_pt(Vector2(b_rect.end.x, b_rect.position.y), p_xz, fwd, right, center),
			_xf_pt(Vector2(b_rect.end.x, b_rect.end.y), p_xz, fwd, right, center),
			_xf_pt(Vector2(b_rect.position.x, b_rect.end.y), p_xz, fwd, right, center),
		])
		map_canvas.draw_colored_polygon(pts, Color(0.10, 0.13, 0.17, 0.92))

	# 2. Actual drivable road corridors scaled to true width
	for seg: Dictionary in _map_db.road_segments:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var w_px := maxf(3.0, float(seg["width"]) * zoom_px_per_meter)
		var pa := _xf_pt(a, p_xz, fwd, right, center)
		var pb := _xf_pt(b, p_xz, fwd, right, center)
		var col := Color(0.27, 0.32, 0.39, 1.0) if String(seg["tier"]) != "street" else Color(0.23, 0.28, 0.34, 1.0)
		map_canvas.draw_line(pa, pb, col, w_px, false)

	# 3. Solid Vikas Marg median divider strips
	for med: Dictionary in _map_db.median_segments:
		var ma := _xf_pt(med["a"] as Vector2, p_xz, fwd, right, center)
		var mb := _xf_pt(med["b"] as Vector2, p_xz, fwd, right, center)
		map_canvas.draw_line(ma, mb, Color(0.95, 0.66, 0.18, 0.9), maxf(1.5, zoom_px_per_meter * 1.1))

	# 4. Authoritative Race Circuit & Active Sector (before/with GPS depending on race mode)
	var target_gate := _get_effective_target_gate() if _race_active else -1
	var secondary_gate := _get_secondary_gate(target_gate) if _race_active else -1

	if not _race_active:
		if _map_db.race_route_closed.size() >= 2:
			_xform_world_array(_map_db.race_route_closed, _buf_loop, p_xz, fwd, right, center)
			var idle_alpha := 0.16 if _waypoint_active else 0.30
			map_canvas.draw_polyline(_buf_loop, Color(0.96, 0.72, 0.24, idle_alpha), 2.0, true)

	# 4b. Selected GPS Route polyline (dominant cyan in free roam; dimmed under active race line)
	if _waypoint_active and _route_points.size() >= 2:
		_xform_world_array(_route_points, _buf_gps, p_xz, fwd, right, center)
		var gps_col := Color(0.28, 0.92, 1.0, 0.40) if _race_active else Color(0.28, 0.92, 1.0, 0.95)
		var gps_w := 2.0 if _race_active else 3.0
		map_canvas.draw_polyline(_buf_gps, gps_col, gps_w, true)

	if _race_active and _map_db.race_route_closed.size() >= 2:
		_xform_world_array(_map_db.race_route_closed, _buf_loop, p_xz, fwd, right, center)
		map_canvas.draw_polyline(_buf_loop, Color(0.04, 0.06, 0.09, 0.85), 5.0, true)
		map_canvas.draw_polyline(_buf_loop, Color(0.96, 0.72, 0.22, 0.44), 2.4, true)

		var target_wp := _map_db.get_gate_wp_index(target_gate)
		var next_wp := _map_db.get_gate_wp_index(secondary_gate)
		if target_wp >= 0 and next_wp >= 0:
			var next_sector := _map_db.get_sector_polyline_points(target_wp, next_wp)
			if next_sector.size() >= 2:
				_xform_world_array(next_sector, _buf_next, p_xz, fwd, right, center)
				map_canvas.draw_polyline(_buf_next, Color(0.98, 0.82, 0.24, 0.82), 2.6, true)

		if target_wp >= 0:
			var from_wp := _race_proj_wp_seg if _race_proj_wp_seg >= 0 else _map_db.get_gate_wp_index((target_gate - 1 + _map_db.race_checkpoint_wp_indices.size()) % max(1, _map_db.race_checkpoint_wp_indices.size()))
			var active_sector := _map_db.get_sector_polyline_points(from_wp, target_wp, _race_proj_point)
			if active_sector.size() >= 2:
				_xform_world_array(active_sector, _buf_active, p_xz, fwd, right, center)
				map_canvas.draw_polyline(_buf_active, Color(0.04, 0.10, 0.08, 0.94), 5.6, true)
				map_canvas.draw_polyline(_buf_active, Color(0.28, 0.96, 0.56, 0.98), 3.2, true)

	# 5. Race checkpoints (distinguish active, upcoming secondary, and remaining)
	var total_cps := _map_db.race_checkpoints.size()
	for cp: Dictionary in _map_db.race_checkpoints:
		var cp_p := cp["pos"] as Vector3
		var sp := _xf_pt(Vector2(cp_p.x, cp_p.z), p_xz, fwd, right, center)
		var idx := int(cp["index"])
		if _race_active and idx == target_gate:
			map_canvas.draw_circle(sp, 5.4, Color(0.28, 0.96, 0.56, 1.0))
			map_canvas.draw_circle(sp, 2.5, Color(1.0, 1.0, 1.0, 1.0))
		elif _race_active and idx == secondary_gate:
			map_canvas.draw_circle(sp, 3.8, Color(0.98, 0.80, 0.24, 0.90))
			map_canvas.draw_circle(sp, 1.6, Color(0.06, 0.08, 0.12, 1.0))
		else:
			map_canvas.draw_circle(sp, 2.1, Color(0.95, 0.68, 0.24, 0.44 if _race_active else 0.52))

	# 6. Showroom, Race Start/Finish, and District Beacon POIs
	for poi: Dictionary in _map_db.pois:
		var p3 := poi["pos"] as Vector3
		var sp := _xf_pt(Vector2(p3.x, p3.z), p_xz, fwd, right, center)
		var cat := String(poi["category"])
		var col := poi["color"] as Color
		if cat == "showroom":
			map_canvas.draw_rect(Rect2(sp - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), col)
		elif cat == "race":
			if _race_active and target_gate == total_cps:
				map_canvas.draw_circle(sp, 6.4, Color(0.28, 0.98, 0.52, 0.95))
			elif _race_active and secondary_gate == total_cps:
				map_canvas.draw_circle(sp, 5.0, Color(0.98, 0.80, 0.24, 0.82))
			var tri := PackedVector2Array([sp + Vector2(0, -5), sp + Vector2(4.5, 4), sp + Vector2(-4.5, 4)])
			map_canvas.draw_colored_polygon(tri, col)
		else:
			map_canvas.draw_circle(sp, 2.8, col)

	# 6b. Directional edge indicator when active race target lies outside minimap viewport
	if _race_active and target_gate >= 0:
		var target_w3: Vector3 = _map_db.get_gate_position(target_gate)
		var target_sp := _xf_pt(Vector2(target_w3.x, target_w3.z), p_xz, fwd, right, center)
		var safe_rect := Rect2(Vector2(9.0, 9.0), sz - Vector2(18.0, 18.0))
		if not safe_rect.has_point(target_sp):
			var edge_pt := _clamp_point_to_margin(target_sp, center, safe_rect)
			var dir_edge := (target_sp - center).normalized()
			var side_edge := Vector2(-dir_edge.y, dir_edge.x)
			var edge_col := Color(0.28, 0.96, 0.56, 0.98)
			var edge_tri := PackedVector2Array([
				edge_pt + dir_edge * 5.0,
				edge_pt - dir_edge * 4.5 + side_edge * 4.5,
				edge_pt - dir_edge * 4.5 - side_edge * 4.5,
			])
			map_canvas.draw_colored_polygon(edge_tri, edge_col)

	# 7. Active Destination Pin
	if _waypoint_active:
		var wp_sp := _xf_pt(Vector2(_waypoint_pos.x, _waypoint_pos.z), p_xz, fwd, right, center)
		var clamped := Vector2(clampf(wp_sp.x, 7.0, sz.x - 7.0), clampf(wp_sp.y, 7.0, sz.y - 7.0))
		map_canvas.draw_circle(clamped, 5.0, Color(0.28, 0.92, 1.0, 0.95))
		map_canvas.draw_circle(clamped, 2.2, Color(0.05, 0.08, 0.12, 1.0))

	# 8. AI Rival Blips rotated relative to player heading (supports full multi-AI field)
	if not _rivals.is_empty():
		for rv: Dictionary in _rivals:
			if bool(rv.get("dnf", false)):
				continue
			var r_p3: Vector3 = rv.get("pos", Vector3.ZERO) as Vector3
			var r_y: float = float(rv.get("yaw", 0.0))
			var r_col: Color = rv.get("color", Color(0.96, 0.28, 0.20, 1.0)) as Color
			var rp := _xf_pt(Vector2(r_p3.x, r_p3.z), p_xz, fwd, right, center)
			var rfwd := Vector2(-sin(r_y), -cos(r_y)).normalized()
			var rfwd_screen := Vector2(rfwd.dot(right), -rfwd.dot(fwd)).normalized()
			var rside := Vector2(-rfwd_screen.y, rfwd_screen.x)
			var rtri := PackedVector2Array([
				rp + rfwd_screen * 6.2,
				rp - rfwd_screen * 4.2 + rside * 4.0,
				rp - rfwd_screen * 4.2 - rside * 4.0,
			])
			map_canvas.draw_colored_polygon(rtri, r_col)
	elif _has_rival:
		var rp := _xf_pt(Vector2(_rival_pos.x, _rival_pos.z), p_xz, fwd, right, center)
		var rfwd := Vector2(-sin(_rival_yaw), -cos(_rival_yaw)).normalized()
		var rfwd_screen := Vector2(rfwd.dot(right), -rfwd.dot(fwd)).normalized()
		var rside := Vector2(-rfwd_screen.y, rfwd_screen.x)
		var rtri := PackedVector2Array([
			rp + rfwd_screen * 6.5,
			rp - rfwd_screen * 4.5 + rside * 4.2,
			rp - rfwd_screen * 4.5 - rside * 4.2,
		])
		map_canvas.draw_colored_polygon(rtri, Color(0.96, 0.28, 0.20, 1.0))

	# 9. Player Chevron centered & pointing UP (ahead = player forward)
	var player_chev := PackedVector2Array([
		center + Vector2(0.0, -7.5),
		center + Vector2(5.5, 6.0),
		center + Vector2(0.0, 2.8),
		center + Vector2(-5.5, 6.0),
	])
	map_canvas.draw_colored_polygon(player_chev, Color(0.98, 0.99, 1.0, 1.0))

	# Update orbiting North indicator badge
	if north_label:
		var n_dir := Vector2(Vector2(0.0, -1.0).dot(right), -Vector2(0.0, -1.0).dot(fwd)).normalized()
		var n_pos := center + n_dir * (minf(sz.x, sz.y) * 0.5 - 10.0) - north_label.size * 0.5
		north_label.position = n_pos


func _xf_pt(w_xz: Vector2, p_xz: Vector2, fwd: Vector2, right: Vector2, center: Vector2) -> Vector2:
	var rel := w_xz - p_xz
	return center + Vector2(rel.dot(right) * zoom_px_per_meter, -rel.dot(fwd) * zoom_px_per_meter)
