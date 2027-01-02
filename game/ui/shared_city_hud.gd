## Stage 1 Shared City HUD — District banner, directional beacon compass, and clean transient notices.
class_name SharedCityHUD
extends CanvasLayer

@onready var district_name_lbl: Label = $TopLeftCard/Margin/VBox/DistrictName
@onready var district_role_lbl: Label = $TopLeftCard/Margin/VBox/DistrictRole
@onready var compass_target_lbl: Label = $TopCenterCard/Margin/VBox/TargetLabel
@onready var compass_dir_lbl: Label = $TopCenterCard/Margin/VBox/DirectionLabel
@onready var notice_panel: PanelContainer = $BottomNotice
@onready var notice_lbl: Label = $BottomNotice/Margin/NoticeLabel
@onready var lighting_lbl: Label = $BottomRightHints/Margin/HintsLabel

var _notice_timer: Timer = null


func _ready() -> void:
	layer = 12
	notice_panel.visible = false
	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.timeout.connect(func(): notice_panel.visible = false)
	add_child(_notice_timer)


func set_district(d_name: String, d_role: String) -> void:
	if district_name_lbl:
		district_name_lbl.text = d_name.to_upper()
	if district_role_lbl:
		district_role_lbl.text = d_role


func update_beacon_compass(beacon_title: String, world_target: Vector3, player_pos: Vector3, cam_yaw: float, route_dist_m: float = -1.0) -> void:
	var delta := Vector3(world_target.x - player_pos.x, 0.0, world_target.z - player_pos.z)
	var dist_m := int(roundf(route_dist_m if route_dist_m >= 0.0 else delta.length()))
	if compass_target_lbl:
		compass_target_lbl.text = "BEACON: %s  //  %d m  [M MAP | TAB]" % [beacon_title, dist_m]
	if compass_dir_lbl:
		if dist_m <= 4:
			compass_dir_lbl.text = "ON TARGET"
		else:
			var target_yaw := atan2(-delta.x, -delta.z)
			var rel := wrapf(target_yaw - cam_yaw, -PI, PI)
			var deg := int(roundf(rad_to_deg(-rel)))
			var arrow := "AHEAD"
			if deg < -35:
				arrow = "LEFT %d deg" % abs(deg)
			elif deg > 35:
				arrow = "RIGHT %d deg" % deg
			compass_dir_lbl.text = "%s (%s)" % [_cardinal_for_delta(delta), arrow]


func _cardinal_for_delta(d: Vector3) -> String:
	if absf(d.x) > absf(d.z):
		return "EAST" if d.x > 0.0 else "WEST"
	return "SOUTH" if d.z > 0.0 else "NORTH"


func set_lighting_label(preset_name: String) -> void:
	if lighting_lbl:
		var short_name := preset_name.split(" ")[0]
		lighting_lbl.text = "[WASD/Arrows] Drive  [C] Cam  [M] Map  [H] Horn  [E] Use  [L] %s  [Esc]" % short_name


func show_notice(msg: String, duration: float = 3.5) -> void:
	if not notice_panel or not notice_lbl:
		return
	notice_lbl.text = msg
	notice_panel.visible = true
	if _notice_timer:
		_notice_timer.stop()
		_notice_timer.wait_time = maxf(0.8, duration)
		_notice_timer.start()
