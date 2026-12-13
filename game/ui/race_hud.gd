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


func _ready() -> void:
	layer = 14
	process_mode = Node.PROCESS_MODE_PAUSABLE
	countdown_panel.visible = false
	alert_panel.visible = false
	off_route_lbl.visible = false
	results_overlay.visible = false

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


func set_idle_preview(race_name: String) -> void:
	telemetry_card.visible = true
	race_title_lbl.text = race_name.to_upper()
	if pos_lbl:
		pos_lbl.text = "READY"
	lap_lbl.text = "1v1 STREET"
	cp_lbl.text = "DRIVE TO START"
	timer_lbl.text = "00:00.00"
	off_route_lbl.visible = false
	results_overlay.visible = false
	countdown_panel.visible = false
	alert_panel.visible = false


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
			else:
				lines.append("%d. %s  —  Lap %d (In Progress)" % [r_rank, r_name, int(s.get("current_lap", 1))])
		res_standings_lbl.text = "\n".join(lines)

	results_overlay.visible = true
	if DisplayServer.get_name() != "headless":
		_prev_mouse_mode_on_results = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_apply_focus.bind(restart_btn).call_deferred()


func hide_results() -> void:
	if not results_overlay.visible:
		return
	results_overlay.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


static func _apply_focus(ctrl: Control) -> void:
	if is_instance_valid(ctrl) and ctrl.is_inside_tree() and ctrl.is_visible_in_tree():
		ctrl.grab_focus()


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
