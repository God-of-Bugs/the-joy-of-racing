## Full-Screen Interactive World Map Overlay for THE JOY OF RACING.
## Bound to `toggle_map` (M). Supports pan, zoom, POI selection, click-to-route via WorldMapDatabase,
## race/beacon/showroom/AI markers, and clean non-conflicting pause/resume isolation.
class_name WorldMapOverlay
extends CanvasLayer

const WorldMapDatabaseScript := preload("res://game/world/map/world_map_database.gd")
const StreetInput := preload("res://game/core/street_input.gd")

signal map_toggled(is_open: bool)
signal waypoint_selected(dest_name: String, world_pos: Vector3)
signal waypoint_cleared

const MIN_ZOOM := 0.35
const MAX_ZOOM := 5.25
const DEFAULT_ZOOM := 1.80

@onready var root_frame: PanelContainer = $SafeMargin/Frame
@onready var map_canvas: Control = $SafeMargin/Frame/Margin/RootVBox/BodySplit/MapClip/MapCanvas
@onready var poi_list: VBoxContainer = $SafeMargin/Frame/Margin/RootVBox/BodySplit/Sidebar/Margin/VBox/PoiScroll/PoiList
@onready var route_info_lbl: Label = $SafeMargin/Frame/Margin/RootVBox/BodySplit/Sidebar/Margin/VBox/RouteStatusLabel
@onready var zoom_lbl: Label = $SafeMargin/Frame/Margin/RootVBox/Header/ZoomLabel
@onready var zoom_out_btn: Button = $SafeMargin/Frame/Margin/RootVBox/Header/ZoomOutBtn
@onready var zoom_in_btn: Button = $SafeMargin/Frame/Margin/RootVBox/Header/ZoomInBtn
@onready var center_btn: Button = $SafeMargin/Frame/Margin/RootVBox/Header/CenterBtn
@onready var clear_wp_btn: Button = $SafeMargin/Frame/Margin/RootVBox/BodySplit/Sidebar/Margin/VBox/ClearWpBtn
@onready var close_btn: Button = $SafeMargin/Frame/Margin/RootVBox/Header/CloseBtn

var is_open: bool = false
var _map_db: WorldMapDatabase = null

var _zoom_px_per_m: float = DEFAULT_ZOOM
var _view_center_world: Vector2 = Vector2(0.0, -5.0)
var _dragging: bool = false
var _drag_moved_px: float = 0.0

var _player_pos: Vector3 = Vector3.ZERO
var _player_yaw: float = 0.0
var _rival_pos: Vector3 = Vector3.ZERO
var _rival_yaw: float = 0.0
var _has_rival: bool = false
var _rivals: Array[Dictionary] = []
var _race_active: bool = false
var _active_cp_idx: int = -1
var _race_finish_leg: bool = false
var _race_proj_wp_seg: int = -1
var _race_proj_point: Vector2 = Vector2.INF

var _waypoint_active: bool = false
var _waypoint_name: String = ""
var _waypoint_pos: Vector3 = Vector3.ZERO
var _route_points: PackedVector2Array = PackedVector2Array()
var _route_distance: float = 0.0

var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 32
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	if map_canvas:
		map_canvas.draw.connect(_on_canvas_draw)
		map_canvas.gui_input.connect(_on_canvas_gui_input)
	if zoom_out_btn:
		zoom_out_btn.pressed.connect(func(): _adjust_zoom(0.8))
	if zoom_in_btn:
		zoom_in_btn.pressed.connect(func(): _adjust_zoom(1.25))
	if center_btn:
		center_btn.pressed.connect(reset_view)
	if clear_wp_btn:
		clear_wp_btn.pressed.connect(func(): waypoint_cleared.emit())
	if close_btn:
		close_btn.pressed.connect(close_map)
	_update_zoom_label()
	_update_route_status()


func set_map_database(db: WorldMapDatabase) -> void:
	_map_db = db
	_refresh_open_projection()
	_rebuild_poi_buttons()
	if map_canvas:
		map_canvas.queue_redraw()


func open_map() -> void:
	if is_open:
		return
	StreetInput.release_all_virtual_controls()
	is_open = true
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	visible = true
	_refresh_open_projection()
	if map_canvas:
		map_canvas.queue_redraw()
	map_toggled.emit(true)
	if close_btn:
		close_btn.call_deferred("grab_focus")


func close_map() -> void:
	if not is_open:
		return
	is_open = false
	_dragging = false
	visible = false
	_race_proj_wp_seg = -1
	_race_proj_point = Vector2.INF
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _prev_mouse_mode
	map_toggled.emit(false)


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("toggle_map") or event.is_action_pressed("ui_cancel"):
		close_map()
		get_viewport().set_input_as_handled()


func _refresh_open_projection() -> void:
	if is_open and _map_db and _race_active:
		var t_gate := _get_effective_target_gate()
		var proj := _map_db.sample_track_projection(_player_pos, t_gate)
		_race_proj_wp_seg = int(proj.get("seg_idx", -1))
		_race_proj_point = proj["point"] as Vector2 if bool(proj.get("valid", false)) else Vector2.INF
	else:
		_race_proj_wp_seg = -1
		_race_proj_point = Vector2.INF


func update_actors(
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
	if prev_race != _race_active or prev_cp != _active_cp_idx or prev_fin != _race_finish_leg:
		_update_route_status()
	if is_open:
		_refresh_open_projection()
		if map_canvas:
			map_canvas.queue_redraw()
	else:
		_race_proj_wp_seg = -1
		_race_proj_point = Vector2.INF


func set_waypoint_route(active: bool, wp_name: String, wp_pos: Vector3, points: PackedVector2Array, distance_m: float, status_override: String = "") -> void:
	_waypoint_active = active
	_waypoint_name = wp_name
	_waypoint_pos = wp_pos
	_route_points = points
	_route_distance = distance_m
	_update_route_status(status_override)
	if map_canvas:
		map_canvas.queue_redraw()


func reset_view() -> void:
	_zoom_px_per_m = DEFAULT_ZOOM
	_view_center_world = Vector2(0.0, -5.0)
	_update_zoom_label()
	if map_canvas:
		map_canvas.queue_redraw()


func _adjust_zoom(mult: float) -> void:
	_zoom_px_per_m = clampf(_zoom_px_per_m * mult, MIN_ZOOM, MAX_ZOOM)
	_update_zoom_label()
	if map_canvas:
		map_canvas.queue_redraw()


func _update_zoom_label() -> void:
	if zoom_lbl:
		zoom_lbl.text = "%.1fx" % (_zoom_px_per_m / DEFAULT_ZOOM)


func _update_route_status(status_override: String = "") -> void:
	if not route_info_lbl:
		return
	if not status_override.is_empty():
		route_info_lbl.text = status_override
		return
	var gps_text := ""
	if _waypoint_active:
		gps_text = "GPS (Cyan): %s (%d m)" % [_waypoint_name, int(roundf(_route_distance))]
	var active_race_name := _map_db.race_definition.race_name if (_map_db and _map_db.race_definition) else "Active Race Circuit"
	if _race_active:
		var target_txt := "FINISH LINE" if _race_finish_leg else ("CP %d" % (_active_cp_idx + 1) if _active_cp_idx >= 0 else "CIRCUIT")
		var r_txt := "ACTIVE RACE // TARGET: %s\nGreen: Active Leg | Gold: %s" % [target_txt, active_race_name]
		route_info_lbl.text = (r_txt + "\n" + gps_text) if not gps_text.is_empty() else r_txt
	elif _waypoint_active:
		route_info_lbl.text = "ACTIVE ROUTE (Cyan)\n%s\nRoad Distance: %d m\nGold: %s" % [_waypoint_name, int(roundf(_route_distance)), active_race_name]
	else:
		route_info_lbl.text = "NO ACTIVE WAYPOINT\nClick anywhere on the map or pick a landmark below.\nGold: %s" % active_race_name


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


func _draw_circuit_direction_ticks(pts_world: PackedVector2Array, color: Color, stride: int = 3) -> void:
	if not map_canvas or pts_world.size() < 2:
		return
	for i in range(0, pts_world.size() - 1, maxi(1, stride)):
		var wa := pts_world[i]
		var wb := pts_world[i + 1]
		if wa.distance_squared_to(wb) < 36.0:
			continue
		var mid_w := (wa + wb) * 0.5
		var sp := world_to_screen(mid_w)
		var dir := (world_to_screen(wb) - world_to_screen(wa)).normalized()
		var side := Vector2(-dir.y, dir.x)
		var tri := PackedVector2Array([
			sp + dir * 5.0,
			sp - dir * 3.5 + side * 3.5,
			sp - dir * 3.5 - side * 3.5,
		])
		map_canvas.draw_colored_polygon(tri, color)


func _rebuild_poi_buttons() -> void:
	if not poi_list or not _map_db:
		return
	for c in poi_list.get_children():
		c.queue_free()
	for poi: Dictionary in _map_db.pois:
		var btn := Button.new()
		var cat := String(poi["category"])
		var tag_txt := "RACE" if cat == "race" else ("CAR" if cat == "showroom" else "HUB")
		btn.text = "[%s] %s" % [tag_txt, String(poi["name"])]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var p_name := String(poi["name"])
		var p_pos := poi["pos"] as Vector3
		btn.pressed.connect(func(): waypoint_selected.emit(p_name, p_pos))
		poi_list.add_child(btn)


func _on_canvas_gui_input(event: InputEvent) -> void:
	if not is_open or not map_canvas:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_adjust_zoom(1.18)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_adjust_zoom(0.84)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved_px = 0.0
			else:
				if _dragging and _drag_moved_px < 6.0:
					var w2 := screen_to_world(mb.position)
					waypoint_selected.emit("Custom Pin", Vector3(w2.x, 0.0, w2.y))
				_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_drag_moved_px += mm.relative.length()
		_view_center_world -= mm.relative / _zoom_px_per_m
		var min_b: Vector2 = _map_db.world_min if _map_db else WorldMapDatabaseScript.WORLD_MIN
		var max_b: Vector2 = _map_db.world_max if _map_db else WorldMapDatabaseScript.WORLD_MAX
		_view_center_world.x = clampf(_view_center_world.x, min_b.x - 60.0, max_b.x + 60.0)
		_view_center_world.y = clampf(_view_center_world.y, min_b.y - 60.0, max_b.y + 60.0)
		map_canvas.queue_redraw()


func world_to_screen(w_xz: Vector2) -> Vector2:
	if not map_canvas:
		return Vector2.ZERO
	return map_canvas.size * 0.5 + (w_xz - _view_center_world) * _zoom_px_per_m


func screen_to_world(scr: Vector2) -> Vector2:
	if not map_canvas:
		return Vector2.ZERO
	return _view_center_world + (scr - map_canvas.size * 0.5) / _zoom_px_per_m


func _on_canvas_draw() -> void:
	if not map_canvas or not _map_db:
		return
	var sz := map_canvas.size
	var font := ThemeDB.fallback_font

	# 1. Backdrop + Dynamic Playable World Boundary
	map_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.035, 0.05, 0.075, 1.0))
	var tl := world_to_screen(_map_db.world_min)
	var br := world_to_screen(_map_db.world_max)
	map_canvas.draw_rect(Rect2(tl, br - tl), Color(0.06, 0.085, 0.12, 1.0))
	map_canvas.draw_rect(Rect2(tl, br - tl), Color(0.32, 0.72, 0.88, 0.45), false, 1.5)

	# 1b. Unloaded Registered Region Outlines (lightweight metadata, zero 3D instancing)
	for reg_out: Dictionary in _map_db.unloaded_region_outlines:
		var rr: Rect2 = reg_out["rect"]
		var r_tl := world_to_screen(rr.position)
		var r_br := world_to_screen(rr.end)
		var rc := reg_out.get("color", Color(0.45, 0.78, 0.92, 0.85)) as Color
		map_canvas.draw_rect(Rect2(r_tl, r_br - r_tl), Color(rc.r, rc.g, rc.b, 0.06))
		map_canvas.draw_rect(Rect2(r_tl, r_br - r_tl), Color(rc.r, rc.g, rc.b, 0.45), false, 1.2)
		map_canvas.draw_string(font, r_tl + Vector2(8, 16), String(reg_out.get("display_name", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(rc.r, rc.g, rc.b, 0.85))

	# 2. Subtle District Tints
	for dz: Dictionary in _map_db.district_zones:
		var r: Rect2 = dz["rect"]
		var r_tl := world_to_screen(r.position)
		var r_br := world_to_screen(r.end)
		var c := dz["color"] as Color
		map_canvas.draw_rect(Rect2(r_tl, r_br - r_tl), Color(c.r, c.g, c.b, 0.06))

	# 3. Urban Block Footprints
	for b_rect: Rect2 in _map_db.block_footprints:
		var b_tl := world_to_screen(b_rect.position)
		var b_br := world_to_screen(b_rect.end)
		map_canvas.draw_rect(Rect2(b_tl, b_br - b_tl), Color(0.11, 0.14, 0.19, 0.94))
		map_canvas.draw_rect(Rect2(b_tl, b_br - b_tl), Color(0.20, 0.25, 0.33, 0.65), false, 1.0)

	# 4. Exact Drivable Roads (true proportional widths)
	for seg: Dictionary in _map_db.road_segments:
		var pa := world_to_screen(seg["a"] as Vector2)
		var pb := world_to_screen(seg["b"] as Vector2)
		var w_px := maxf(4.0, float(seg["width"]) * _zoom_px_per_m)
		map_canvas.draw_line(pa, pb, Color(0.30, 0.36, 0.44, 1.0), w_px)

	# 5. Solid Vikas Marg Medians
	for med: Dictionary in _map_db.median_segments:
		var ma := world_to_screen(med["a"] as Vector2)
		var mb := world_to_screen(med["b"] as Vector2)
		map_canvas.draw_line(ma, mb, Color(0.95, 0.66, 0.18, 0.95), maxf(2.0, _zoom_px_per_m * 1.1))

	# 6. Authoritative Race Circuit Polyline + Active/Upcoming Sectors + GPS Coexistence
	var target_gate := _get_effective_target_gate() if _race_active else -1
	var secondary_gate := _get_secondary_gate(target_gate) if _race_active else -1

	if not _race_active and _map_db.race_route_closed.size() >= 2:
		var loop_pts := PackedVector2Array()
		for rp in _map_db.race_route_closed:
			loop_pts.append(world_to_screen(rp))
		map_canvas.draw_polyline(loop_pts, Color(0.98, 0.72, 0.22, 0.45), 2.6, true)
		_draw_circuit_direction_ticks(_map_db.race_route_closed, Color(0.98, 0.78, 0.30, 0.72), 4)

	# AStar2D GPS Route (dominant cyan in free roam; dimmed underneath active race route during race)
	if _waypoint_active and _route_points.size() >= 2:
		var xform_pts := PackedVector2Array()
		for rp in _route_points:
			xform_pts.append(world_to_screen(rp))
		var gps_col := Color(0.26, 0.92, 1.0, 0.42) if _race_active else Color(0.26, 0.92, 1.0, 0.95)
		var gps_w := 2.2 if _race_active else 4.0
		map_canvas.draw_polyline(xform_pts, gps_col, gps_w, true)

	if _race_active and _map_db.race_route_closed.size() >= 2:
		var loop_pts := PackedVector2Array()
		for rp in _map_db.race_route_closed:
			loop_pts.append(world_to_screen(rp))
		map_canvas.draw_polyline(loop_pts, Color(0.04, 0.06, 0.09, 0.85), 5.6, true)
		map_canvas.draw_polyline(loop_pts, Color(0.98, 0.72, 0.22, 0.56), 2.8, true)
		_draw_circuit_direction_ticks(_map_db.race_route_closed, Color(0.98, 0.78, 0.30, 0.85), 4)

		var target_wp := _map_db.get_gate_wp_index(target_gate)
		var next_wp := _map_db.get_gate_wp_index(secondary_gate)
		if target_wp >= 0 and next_wp >= 0:
			var next_world := _map_db.get_sector_polyline_points(target_wp, next_wp)
			if next_world.size() >= 2:
				var next_scr := PackedVector2Array()
				for np in next_world:
					next_scr.append(world_to_screen(np))
				map_canvas.draw_polyline(next_scr, Color(0.98, 0.84, 0.26, 0.85), 3.2, true)

		if target_wp >= 0:
			var from_wp := _race_proj_wp_seg if _race_proj_wp_seg >= 0 else _map_db.get_gate_wp_index((target_gate - 1 + _map_db.race_checkpoint_wp_indices.size()) % max(1, _map_db.race_checkpoint_wp_indices.size()))
			var active_world := _map_db.get_sector_polyline_points(from_wp, target_wp, _race_proj_point)
			if active_world.size() >= 2:
				var active_scr := PackedVector2Array()
				for ap in active_world:
					active_scr.append(world_to_screen(ap))
				map_canvas.draw_polyline(active_scr, Color(0.04, 0.10, 0.08, 0.94), 6.2, true)
				map_canvas.draw_polyline(active_scr, Color(0.28, 0.96, 0.56, 0.98), 3.8, true)
				_draw_circuit_direction_ticks(active_world, Color(0.88, 1.0, 0.92, 0.95), 2)

	# 7. District Name Labels
	for dz: Dictionary in _map_db.district_zones:
		var lpos := world_to_screen(dz["center"] as Vector2)
		var col := dz["color"] as Color
		map_canvas.draw_string(font, lpos - Vector2(46.0, 0.0), String(dz["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col.r, col.g, col.b, 0.72))

	# 8. Race Checkpoints (CP1..CP8)
	var total_cps := _map_db.race_checkpoints.size()
	for cp: Dictionary in _map_db.race_checkpoints:
		var cp_p := cp["pos"] as Vector3
		var sp := world_to_screen(Vector2(cp_p.x, cp_p.z))
		var idx := int(cp["index"])
		var is_target := (_race_active and idx == target_gate)
		var is_secondary := (_race_active and idx == secondary_gate)
		var r_cp := 7.4 if is_target else (5.6 if is_secondary else 4.2)
		var c_cp := Color(0.28, 0.96, 0.56, 1.0) if is_target else (Color(0.98, 0.80, 0.24, 0.92) if is_secondary else Color(0.95, 0.68, 0.24, 0.55 if _race_active else 0.70))
		map_canvas.draw_circle(sp, r_cp, c_cp)
		if is_target:
			map_canvas.draw_circle(sp, 3.0, Color(1.0, 1.0, 1.0, 1.0))
		map_canvas.draw_string(font, sp + Vector2(8, 4), "CP%d" % (idx + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, c_cp if (is_target or is_secondary) else Color(0.96, 0.84, 0.56, 0.85))

	# 9. POIs (Race Start, Surya Motors Showroom, District Beacons)
	for poi: Dictionary in _map_db.pois:
		var p3 := poi["pos"] as Vector3
		var sp := world_to_screen(Vector2(p3.x, p3.z))
		var cat := String(poi["category"])
		var col := poi["color"] as Color
		if cat == "showroom":
			map_canvas.draw_rect(Rect2(sp - Vector2(6, 6), Vector2(12, 12)), col)
			map_canvas.draw_string(font, sp + Vector2(9, 4), "SURYA MOTORS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		elif cat == "race":
			if _race_active and target_gate == total_cps:
				map_canvas.draw_circle(sp, 9.5, Color(0.28, 0.98, 0.52, 0.95), false, 2.5)
			elif _race_active and secondary_gate == total_cps:
				map_canvas.draw_circle(sp, 7.5, Color(0.98, 0.80, 0.24, 0.85), false, 2.0)
			var tri := PackedVector2Array([sp + Vector2(0, -7), sp + Vector2(6, 5), sp + Vector2(-6, 5)])
			map_canvas.draw_colored_polygon(tri, col)
			var race_lbl := "FINISH" if (_race_active and target_gate == total_cps) else "RACE START"
			map_canvas.draw_string(font, sp + Vector2(10, 4), race_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		else:
			map_canvas.draw_circle(sp, 4.2, col)

	# 10. Waypoint Pin
	if _waypoint_active:
		var wp_sp := world_to_screen(Vector2(_waypoint_pos.x, _waypoint_pos.z))
		map_canvas.draw_circle(wp_sp, 8.0, Color(0.28, 0.94, 1.0, 0.95))
		map_canvas.draw_circle(wp_sp, 3.5, Color(0.04, 0.06, 0.1, 1.0))

	# 11. AI Rival Arrows (North-up orientation on full-screen map; supports full multi-AI field)
	if not _rivals.is_empty():
		for rv: Dictionary in _rivals:
			if bool(rv.get("dnf", false)):
				continue
			var r_p3: Vector3 = rv.get("pos", Vector3.ZERO) as Vector3
			var r_y: float = float(rv.get("yaw", 0.0))
			var r_col: Color = rv.get("color", Color(0.96, 0.28, 0.20, 1.0)) as Color
			var rp := world_to_screen(Vector2(r_p3.x, r_p3.z))
			var rfwd := Vector2(-sin(r_y), -cos(r_y)).normalized()
			var rside := Vector2(-rfwd.y, rfwd.x)
			var rtri := PackedVector2Array([rp + rfwd * 7.6, rp - rfwd * 4.8 + rside * 4.6, rp - rfwd * 4.8 - rside * 4.6])
			map_canvas.draw_colored_polygon(rtri, r_col)
	elif _has_rival:
		var rp := world_to_screen(Vector2(_rival_pos.x, _rival_pos.z))
		var rfwd := Vector2(-sin(_rival_yaw), -cos(_rival_yaw)).normalized()
		var rside := Vector2(-rfwd.y, rfwd.x)
		var rtri := PackedVector2Array([rp + rfwd * 8.0, rp - rfwd * 5.0 + rside * 5.0, rp - rfwd * 5.0 - rside * 5.0])
		map_canvas.draw_colored_polygon(rtri, Color(0.96, 0.28, 0.20, 1.0))

	# 12. Player Arrow (North-up orientation on full-screen map)
	var pp := world_to_screen(Vector2(_player_pos.x, _player_pos.z))
	var pfwd := Vector2(-sin(_player_yaw), -cos(_player_yaw)).normalized()
	var pside := Vector2(-pfwd.y, pfwd.x)
	var ptri := PackedVector2Array([pp + pfwd * 9.5, pp - pfwd * 5.5 + pside * 6.0, pp - pfwd * 5.5 - pside * 6.0])
	map_canvas.draw_colored_polygon(ptri, Color(1.0, 1.0, 1.0, 1.0))
