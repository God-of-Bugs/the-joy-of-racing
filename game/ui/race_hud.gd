## Race HUD — Displays countdown, lap/checkpoint telemetry, race timer, route alerts, and finish results.
## Positioned in top-right and upper-center regions to avoid overlapping SharedCityHUD, VehicleHUD, or PromptLabel.
class_name RaceHUD
extends CanvasLayer

signal restart_requested
signal free_roam_requested

@onready var telemetry_card: PanelContainer = $TelemetryCard
@onready var race_title_lbl: Label = $TelemetryCard/Margin/VBox/TitleLabel
@onready var pos_lbl: Label = $TelemetryCard/Margin/VBox/StatsRow/PositionLabel
@onready var lap_lbl: Label = $TelemetryCard/Margin/VBox/StatsRow/LapLabel
@onready var cp_lbl: Label = $TelemetryCard/Margin/VBox/StatsRow/CheckpointLabel
@onready var timer_lbl: Label = $TelemetryCard/Margin/VBox/TimerLabel
@onready var off_route_lbl: Label = $TelemetryCard/Margin/VBox/OffRouteLabel

@onready var countdown_panel: PanelContainer = $CountdownPanel
@onready var countdown_lbl: Label = $CountdownPanel/Margin/CountdownLabel

@onready var alert_panel: PanelContainer = $AlertPanel
@onready var alert_lbl: Label = $AlertPanel/Margin/AlertLabel
@onready var turn_guide_card: PanelContainer = get_node_or_null("TurnGuideCard") as PanelContainer
@onready var turn_arrow_canvas: Control = get_node_or_null("TurnGuideCard/Margin/HBox/ArrowCanvas") as Control
@onready var turn_dir_lbl: Label = get_node_or_null("TurnGuideCard/Margin/HBox/TextVBox/DirLabel") as Label
@onready var turn_dist_lbl: Label = get_node_or_null("TurnGuideCard/Margin/HBox/TextVBox/DistLabel") as Label
@onready var turn_then_lbl: Label = get_node_or_null("TurnGuideCard/Margin/HBox/TextVBox/ThenLabel") as Label
@onready var wrong_way_banner: PanelContainer = get_node_or_null("WrongWayBanner") as PanelContainer

@onready var results_overlay: CenterContainer = $ResultsOverlay
@onready var res_race_lbl: Label = $ResultsOverlay/ResultsCard/Margin/VBox/RaceNameLabel
@onready var res_total_lbl: Label = $ResultsOverlay/ResultsCard/Margin/VBox/TotalTimeLabel
@onready var res_best_lbl: Label = $ResultsOverlay/ResultsCard/Margin/VBox/BestLapLabel
@onready var res_splits_lbl: Label = $ResultsOverlay/ResultsCard/Margin/VBox/SplitsLabel
@onready var res_standings_lbl: Label = $ResultsOverlay/ResultsCard/Margin/VBox/StandingsLabel
@onready var restart_btn: Button = $ResultsOverlay/ResultsCard/Margin/VBox/BtnRow/RestartBtn
@onready var free_roam_btn: Button = $ResultsOverlay/ResultsCard/Margin/VBox/BtnRow/FreeRoamBtn

var _countdown_hide_timer: float = 0.0
var _alert_hide_timer: float = 0.0
var _prev_mouse_mode_on_results: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _turn_dir: String = "STRAIGHT"
var _turn_braking: bool = false
var _turn_style: StyleBoxFlat = null
var _wrong_way_active: bool = false
var _wrong_way_pulse: float = 0.0


func _ready() -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_PAUSABLE
	countdown_panel.visible = false
	alert_panel.visible = false
	off_route_lbl.visible = false
	results_overlay.visible = false
	if turn_guide_card:
		turn_guide_card.visible = false
		var st := turn_guide_card.get_theme_stylebox("panel")
		if st is StyleBoxFlat:
			_turn_style = st.duplicate() as StyleBoxFlat
			turn_guide_card.add_theme_stylebox_override("panel", _turn_style)
	if turn_arrow_canvas and not turn_arrow_canvas.draw.is_connected(_on_turn_arrow_draw):
		turn_arrow_canvas.draw.connect(_on_turn_arrow_draw)
	if wrong_way_banner:
		wrong_way_banner.visible = false

	restart_btn.pressed.connect(func():
		hide_results()
		restart_requested.emit()
	)
	free_roam_btn.pressed.connect(func():
		hide_results()
		free_roam_requested.emit()
	)


func _process(delta: float) -> void:
	if _countdown_hide_timer > 0.0:
		_countdown_hide_timer = maxf(0.0, _countdown_hide_timer - delta)
		if _countdown_hide_timer <= 0.0:
			countdown_panel.visible = false
	if _alert_hide_timer > 0.0:
		_alert_hide_timer = maxf(0.0, _alert_hide_timer - delta)
		if _alert_hide_timer <= 0.0:
			alert_panel.visible = false
	if _wrong_way_active and wrong_way_banner:
		_wrong_way_pulse += delta * 6.5
		wrong_way_banner.modulate.a = 0.85 + 0.15 * sin(_wrong_way_pulse)


func set_idle_preview(race_name: String, mode_label: String = "STREET CIRCUIT") -> void:
	telemetry_card.visible = true
	race_title_lbl.text = race_name.to_upper()
	if pos_lbl:
		pos_lbl.text = "READY"
	lap_lbl.text = mode_label.to_upper()
	cp_lbl.text = "DRIVE TO START"
	timer_lbl.text = "00:00.00"
	off_route_lbl.visible = false
	results_overlay.visible = false
	countdown_panel.visible = false
	alert_panel.visible = false
	hide_turn_guidance()
	set_wrong_way(false)


func update_race_telemetry(
	race_name: String,
	current_lap: int,
	total_laps: int,
	cp_done: int,
	total_cps: int,
	elapsed_sec: float,
	is_off_route: bool,
	position_rank: int = 1,
	total_racers: int = 1
) -> void:
	telemetry_card.visible = true
	race_title_lbl.text = race_name.to_upper()
	if pos_lbl:
		pos_lbl.text = "POS %d / %d" % [position_rank, total_racers]
	lap_lbl.text = "LAP %d / %d" % [current_lap, total_laps]
	cp_lbl.text = "CP %d / %d" % [cp_done, total_cps]
	timer_lbl.text = format_time(elapsed_sec)
	off_route_lbl.visible = is_off_route


func show_countdown(text_str: String, duration: float = 0.9) -> void:
	countdown_lbl.text = text_str
	countdown_lbl.add_theme_color_override(
		"font_color",
		Color(0.32, 0.96, 0.56, 1.0) if text_str == "GO!" else Color(0.98, 0.72, 0.22, 1.0)
	)
	countdown_panel.visible = true
	_countdown_hide_timer = duration


func show_alert(msg: String, duration: float = 2.0) -> void:
	alert_lbl.text = msg
	alert_panel.visible = true
	_alert_hide_timer = duration


func show_results(results: Dictionary) -> void:
	countdown_panel.visible = false
	alert_panel.visible = false
	off_route_lbl.visible = false
	hide_turn_guidance()
	set_wrong_way(false)

	var player_rank := int(results.get("player_rank", 1))
	var total_racers := int(results.get("total_racers", 1))
	res_race_lbl.text = "%s  —  %s PLACE (%d / %d)" % [
		String(results.get("race_name", "Street Race")).to_upper(),
		_ordinal(player_rank),
		player_rank,
		total_racers,
	]
	res_total_lbl.text = "TOTAL TIME:  %s" % format_time(float(results.get("total_time", 0.0)))
	res_best_lbl.text = "BEST LAP:    %s" % format_time(float(results.get("best_lap", 0.0)))

	var splits: Array = results.get("lap_times", [])
	var split_parts: Array[String] = []
	for i in range(splits.size()):
		split_parts.append("Lap %d: %s" % [i + 1, format_time(float(splits[i]))])
	res_splits_lbl.text = "  |  ".join(split_parts) if not split_parts.is_empty() else ""

	if res_standings_lbl:
		var standings: Array = results.get("standings", [])
		var lines: Array[String] = []
		for s in standings:
			var r_rank := int(s.get("rank", 1))
			var r_name := String(s.get("name", "Racer"))
			if bool(s.get("finished", false)):
				lines.append("%d. %s  —  %s" % [r_rank, r_name, format_time(float(s.get("finish_time", 0.0)))])
			elif bool(s.get("dnf", false)):
				var d_reason := String(s.get("dnf_reason", "Retired"))
				lines.append("DNF. %s  —  %s" % [r_name, d_reason])
			else:
				lines.append("%d. %s  —  Lap %d (In Progress)" % [r_rank, r_name, int(s.get("current_lap", 1))])
		res_standings_lbl.text = "\n".join(lines)

	results_overlay.visible = true
	if DisplayServer.get_name() != "headless":
		_prev_mouse_mode_on_results = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_focus_restart_button_deferred.call_deferred()


func hide_results() -> void:
	if not results_overlay.visible:
		return
	results_overlay.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func update_turn_guidance(guidance: Dictionary) -> void:
	if not turn_guide_card or not bool(guidance.get("valid", false)):
		hide_turn_guidance()
		return
	turn_guide_card.visible = true
	var dir_str := String(guidance.get("direction", "STRAIGHT"))
	var label_str := String(guidance.get("display_label", dir_str))
	var dist_m := int(roundf(float(guidance.get("distance_m", 0.0))))
	var in_turn := bool(guidance.get("in_turn", false))
	var braking := bool(guidance.get("braking", false))
	var then_label := String(guidance.get("then_label", ""))

	var changed_arrow := (_turn_dir != dir_str or _turn_braking != braking)
	_turn_dir = dir_str
	_turn_braking = braking

	var accent := Color(0.98, 0.54, 0.16, 1.0) if braking else (Color(0.32, 0.92, 1.0, 1.0) if dir_str != "STRAIGHT" else Color(0.84, 0.92, 0.98, 0.95))
	if _turn_style:
		_turn_style.border_color = accent
	if turn_dir_lbl:
		turn_dir_lbl.text = label_str
		turn_dir_lbl.add_theme_color_override("font_color", accent if braking else Color(0.95, 0.97, 0.99, 1.0))
	if turn_dist_lbl:
		turn_dist_lbl.text = "IN TURN" if in_turn else ("%d m" % dist_m)
		turn_dist_lbl.add_theme_color_override("font_color", accent)
	if turn_then_lbl:
		if then_label.is_empty():
			turn_then_lbl.visible = false
		else:
			turn_then_lbl.text = then_label
			turn_then_lbl.visible = true
	if changed_arrow and turn_arrow_canvas:
		turn_arrow_canvas.queue_redraw()


func hide_turn_guidance() -> void:
	if turn_guide_card:
		turn_guide_card.visible = false


func set_wrong_way(active: bool) -> void:
	_wrong_way_active = active
	if wrong_way_banner:
		wrong_way_banner.visible = active
		if not active:
			_wrong_way_pulse = 0.0
			wrong_way_banner.modulate.a = 1.0


func _on_turn_arrow_draw() -> void:
	if not turn_arrow_canvas:
		return
	var sz := turn_arrow_canvas.size
	var c := sz * 0.5
	var col := Color(0.98, 0.54, 0.16, 1.0) if _turn_braking else (Color(0.32, 0.92, 1.0, 1.0) if _turn_dir != "STRAIGHT" else Color(0.86, 0.94, 0.99, 0.95))

	if _turn_dir == "LEFT":
		var stem := PackedVector2Array([
			c + Vector2(6.0, 12.0),
			c + Vector2(6.0, -3.0),
			c + Vector2(-4.0, -3.0),
		])
		turn_arrow_canvas.draw_polyline(stem, col, 4.5, true)
		var head := PackedVector2Array([
			c + Vector2(-13.0, -3.0),
			c + Vector2(-3.0, -11.0),
			c + Vector2(-3.0, 5.0),
		])
		turn_arrow_canvas.draw_colored_polygon(head, col)
	elif _turn_dir == "RIGHT":
		var stem := PackedVector2Array([
			c + Vector2(-6.0, 12.0),
			c + Vector2(-6.0, -3.0),
			c + Vector2(4.0, -3.0),
		])
		turn_arrow_canvas.draw_polyline(stem, col, 4.5, true)
		var head := PackedVector2Array([
			c + Vector2(13.0, -3.0),
			c + Vector2(3.0, -11.0),
			c + Vector2(3.0, 5.0),
		])
		turn_arrow_canvas.draw_colored_polygon(head, col)
	else:
		turn_arrow_canvas.draw_line(c + Vector2(0.0, 12.0), c + Vector2(0.0, -3.0), col, 4.5, true)
		var head := PackedVector2Array([
			c + Vector2(0.0, -13.0),
			c + Vector2(8.0, -2.0),
			c + Vector2(-8.0, -2.0),
		])
		turn_arrow_canvas.draw_colored_polygon(head, col)


func _focus_restart_button_deferred() -> void:
	if is_instance_valid(restart_btn) and restart_btn.is_inside_tree() and restart_btn.is_visible_in_tree():
		restart_btn.grab_focus()


static func _ordinal(rank: int) -> String:
	match rank:
		1: return "1ST"
		2: return "2ND"
		3: return "3RD"
		_: return "%dTH" % rank


static func format_time(seconds: float) -> String:
	var s := maxf(0.0, seconds)
	var mins := int(s / 60.0)
	var secs := int(s) % 60
	var hundredths := int(floorf((s - floorf(s)) * 100.0)) % 100
	return "%02d:%02d.%02d" % [mins, secs, hundredths]
