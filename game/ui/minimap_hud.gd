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

var _waypoint_active: bool = false
var _waypoint_pos: Vector3 = Vector3.ZERO
var _waypoint_name: String = ""
var _route_points: PackedVector2Array = PackedVector2Array()
var _route_distance: float = 0.0

var _race_active: bool = false
var _active_cp_idx: int = -1


func _ready() -> void:
	layer = 10
	if map_canvas and not map_canvas.draw.is_connected(_on_canvas_draw):
		map_canvas.draw.connect(_on_canvas_draw)
	_update_footer()


func set_map_database(db: WorldMapDatabase) -> void:
	_map_db = db
	if map_canvas:
		map_canvas.queue_redraw()


func update_state(
	player_pos: Vector3,
	player_yaw: float,
	has_rival: bool = false,
	rival_pos: Vector3 = Vector3.ZERO,
	rival_yaw: float = 0.0,
	race_active: bool = false,
	active_cp_idx: int = -1
) -> void:
	_player_pos = player_pos
	_player_yaw = player_yaw
	_has_rival = has_rival
	_rival_pos = rival_pos
	_rival_yaw = rival_yaw
	_race_active = race_active
	_active_cp_idx = active_cp_idx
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
	if _waypoint_active:
		footer_label.text = "%s (%dm)" % [_waypoint_name, int(roundf(_route_distance))]
	else:
		footer_label.text = "[M] NAYAGARH MAP"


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

	# 4. Selected GPS Route polyline
	if _waypoint_active and _route_points.size() >= 2:
		var xform_pts := PackedVector2Array()
		for rp in _route_points:
			xform_pts.append(_xf_pt(rp, p_xz, fwd, right, center))
		map_canvas.draw_polyline(xform_pts, Color(0.28, 0.92, 1.0, 0.95), 3.0, true)

	# 5. Race checkpoints (highlighted when race is active)
	for cp: Dictionary in _map_db.race_checkpoints:
		var cp_p := cp["pos"] as Vector3
		var sp := _xf_pt(Vector2(cp_p.x, cp_p.z), p_xz, fwd, right, center)
		var idx := int(cp["index"])
		if _race_active and idx == _active_cp_idx:
			map_canvas.draw_circle(sp, 5.2, Color(0.98, 0.72, 0.20, 1.0))
			map_canvas.draw_circle(sp, 2.5, Color(1.0, 1.0, 1.0, 1.0))
		else:
			map_canvas.draw_circle(sp, 2.4, Color(0.95, 0.68, 0.24, 0.55))

	# 6. Showroom, Race Start, and District Beacon POIs
	for poi: Dictionary in _map_db.pois:
		var p3 := poi["pos"] as Vector3
		var sp := _xf_pt(Vector2(p3.x, p3.z), p_xz, fwd, right, center)
		var cat := String(poi["category"])
		var col := poi["color"] as Color
		if cat == "showroom":
			map_canvas.draw_rect(Rect2(sp - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), col)
		elif cat == "race":
			var tri := PackedVector2Array([sp + Vector2(0, -5), sp + Vector2(4.5, 4), sp + Vector2(-4.5, 4)])
			map_canvas.draw_colored_polygon(tri, col)
		else:
			map_canvas.draw_circle(sp, 2.8, col)

	# 7. Active Destination Pin
	if _waypoint_active:
		var wp_sp := _xf_pt(Vector2(_waypoint_pos.x, _waypoint_pos.z), p_xz, fwd, right, center)
		var clamped := Vector2(clampf(wp_sp.x, 7.0, sz.x - 7.0), clampf(wp_sp.y, 7.0, sz.y - 7.0))
		map_canvas.draw_circle(clamped, 5.0, Color(0.28, 0.92, 1.0, 0.95))
		map_canvas.draw_circle(clamped, 2.2, Color(0.05, 0.08, 0.12, 1.0))

	# 8. AI Rival Blip rotated relative to player heading
	if _has_rival:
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
