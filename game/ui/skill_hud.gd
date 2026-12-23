## Lightweight code-built functional HUD for H6 Skill Points & Skill Chain.
## Modifies zero protected .tscn scenes.
class_name SkillHUD
extends CanvasLayer

const SkillConfig := preload("res://game/skills/skill_config.gd")

var _panel: PanelContainer = null
var _label_main: Label = null
var _label_sub: Label = null
var _decay_bar: ProgressBar = null
var _toast_timer: float = 0.0
var _showing_toast: bool = false
var _discrete_hold_timer: float = 0.0
var _held_sub_label: String = ""


func _ready() -> void:
	layer = 18
	_build_ui()
	visible = false


func _build_ui() -> void:
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.offset_left = -140.0
	_panel.offset_right = 140.0
	_panel.offset_top = 74.0
	_panel.offset_bottom = 132.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.13, 0.82)
	sb.border_color = Color(0.32, 0.78, 0.96, 0.80)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", sb)
	root_ctrl.add_child(_panel)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	_panel.add_child(vb)

	_label_main = Label.new()
	_label_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_main.add_theme_font_size_override("font_size", 16)
	_label_main.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	vb.add_child(_label_main)

	_label_sub = Label.new()
	_label_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label_sub.add_theme_font_size_override("font_size", 12)
	_label_sub.add_theme_color_override("font_color", Color(0.45, 0.86, 0.98, 0.95))
	vb.add_child(_label_sub)

	_decay_bar = ProgressBar.new()
	_decay_bar.show_percentage = false
	_decay_bar.custom_minimum_size = Vector2(220.0, 4.0)
	_decay_bar.min_value = 0.0
	_decay_bar.max_value = 1.0
	_decay_bar.value = 1.0
	vb.add_child(_decay_bar)


func _process(delta: float) -> void:
	if _discrete_hold_timer > 0.0:
		_discrete_hold_timer = maxf(0.0, _discrete_hold_timer - delta)
	if _showing_toast:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_showing_toast = false
			visible = false


func bind_manager(mgr: Node) -> void:
	if mgr == null:
		return
	if mgr.has_signal("skill_triggered"):
		mgr.skill_triggered.connect(func(skill_id: String, label: String, _pts: int):
			if _showing_toast or not _label_sub:
				return
			var is_discrete := (skill_id != "speed")
			if is_discrete:
				_held_sub_label = label
				_discrete_hold_timer = SkillConfig.HUD_DISCRETE_HOLD_SEC
				_label_sub.text = label
				_label_sub.add_theme_color_override("font_color", Color(0.45, 0.86, 0.98, 0.95))
			elif _discrete_hold_timer <= 0.0:
				_label_sub.text = label
				_label_sub.add_theme_color_override("font_color", Color(0.45, 0.86, 0.98, 0.95))
		)
	if mgr.has_signal("chain_updated"):
		mgr.chain_updated.connect(func(pending: int, mult: float, ratio: float, latest: String):
			_showing_toast = false
			visible = true
			if _label_main:
				_label_main.text = "%d  ×%d" % [pending, int(round(mult))]
				_label_main.add_theme_color_override("font_color", Color(0.98, 0.84, 0.34, 1.0))
			if _label_sub:
				if _discrete_hold_timer > 0.0 and not _held_sub_label.is_empty():
					_label_sub.text = _held_sub_label
				elif not latest.is_empty():
					_label_sub.text = latest
				_label_sub.add_theme_color_override("font_color", Color(0.45, 0.86, 0.98, 0.95))
			if _decay_bar:
				_decay_bar.visible = true
				_decay_bar.value = ratio
		)
	if mgr.has_signal("chain_banked"):
		mgr.chain_banked.connect(func(_total: int, added: int, _mult: float):
			_discrete_hold_timer = 0.0
			_held_sub_label = ""
			_showing_toast = true
			_toast_timer = 1.8
			visible = true
			if _label_main:
				_label_main.text = "BANKED +%d" % added
				_label_main.add_theme_color_override("font_color", Color(0.36, 0.96, 0.56, 1.0))
			if _label_sub:
				_label_sub.text = "SKILL CHAIN COMPLETE"
				_label_sub.add_theme_color_override("font_color", Color(0.75, 0.92, 0.82, 0.95))
			if _decay_bar:
				_decay_bar.visible = false
		)
	if mgr.has_signal("chain_broken"):
		mgr.chain_broken.connect(func(lost: int, reason: String):
			_discrete_hold_timer = 0.0
			_held_sub_label = ""
			_showing_toast = true
			_toast_timer = 1.8
			visible = true
			if _label_main:
				_label_main.text = "%s! -%d" % [reason, lost]
				_label_main.add_theme_color_override("font_color", Color(1.0, 0.36, 0.32, 1.0))
			if _label_sub:
				_label_sub.text = "CHAIN LOST"
				_label_sub.add_theme_color_override("font_color", Color(0.96, 0.65, 0.62, 0.95))
			if _decay_bar:
				_decay_bar.visible = false
		)
