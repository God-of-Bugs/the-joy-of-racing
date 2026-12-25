## Code-built Mode Select Screen for THE JOY OF RACING (H8-B).
## Lightweight 2D Japanese motorsport-inspired UI (zero 3D world/vehicle/region instantiation).
## Selecting any mode delegates to GameMain.show_world_select(mode_category) (H8-C).
class_name ModeSelectScreen
extends Control

signal mode_selected(mode_category: String)
signal back_requested

const MODE_DEFINITIONS: Array[Dictionary] = [
	{
		"id": "city_free_roam",
		"tag": "OPEN WORLD",
		"title": "CITY FREE ROAM",
		"description": "Explore the city, drive freely and discover locations.",
		"accent": Color(0.22, 0.78, 0.88, 1.0),
	},
	{
		"id": "city_street_racing",
		"tag": "STREET EVENTS",
		"title": "CITY STREET RACING",
		"description": "Discover and enter available street racing events.",
		"accent": Color(0.88, 0.18, 0.18, 1.0),
	},
	{
		"id": "gp_motorsport",
		"tag": "PRO CIRCUIT",
		"title": "GP MOTORSPORT",
		"description": "Access the professional Grand Prix circuit and its events.",
		"accent": Color(0.88, 0.18, 0.18, 1.0),
	},
	{
		"id": "explore_regions",
		"tag": "WORLD MAP",
		"title": "EXPLORE REGIONS",
		"description": "Explore available connected regions and view future destinations.",
		"accent": Color(0.84, 0.88, 0.94, 1.0),
	},
]

const COL_BG := Color(0.039, 0.051, 0.071, 1.0)
const COL_SURFACE := Color(0.067, 0.086, 0.122, 0.96)
const COL_SURFACE_HOVER := Color(0.094, 0.125, 0.176, 0.98)
const COL_BORDER := Color(0.165, 0.204, 0.267, 0.90)
const COL_RED := Color(0.878, 0.180, 0.180, 1.0)
const COL_CYAN := Color(0.220, 0.776, 0.878, 1.0)
const COL_WHITE := Color(0.957, 0.965, 0.976, 1.0)
const COL_MUTED := Color(0.580, 0.635, 0.710, 1.0)
const COL_NOTICE_BG := Color(0.145, 0.075, 0.075, 0.95)
const COL_NOTICE_BORDER := Color(0.878, 0.280, 0.260, 0.90)

var _mode_buttons: Dictionary = {} # String mode_id -> Button
var _mode_order: Array[String] = []
var _back_btn: Button = null
var _status_panel: PanelContainer = null
var _status_label: Label = null
var _status_message: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_build_ui()
	_queue_focus_safe(_mode_buttons.get("city_free_roam") as Control)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not is_inside_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		back_requested.emit()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = COL_BG
	add_child(bg)

	var top_bar := ColorRect.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.offset_top = 0.0
	top_bar.offset_bottom = 4.0
	top_bar.color = COL_RED
	add_child(top_bar)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 3)
	header.add_child(title_box)

	var eyebrow := Label.new()
	eyebrow.text = "NAYAGARH // SELECT EXPERIENCE"
	eyebrow.add_theme_font_size_override("font_size", 11)
	eyebrow.add_theme_color_override("font_color", COL_CYAN)
	title_box.add_child(eyebrow)

	var title := Label.new()
	title.text = "MODE SELECT"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", COL_WHITE)
	title_box.add_child(title)

	_back_btn = Button.new()
	_back_btn.name = "BackButton"
	_back_btn.text = "BACK [ESC]"
	_back_btn.custom_minimum_size = Vector2(148.0, 40.0)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_btn_styles(_back_btn, COL_SURFACE, COL_SURFACE_HOVER, COL_BORDER, COL_CYAN, 1)
	_back_btn.pressed.connect(func(): back_requested.emit())
	header.add_child(_back_btn)

	# 2x2 Grid of mode category cards
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	root_vbox.add_child(grid)

	_mode_buttons.clear()
	_mode_order.clear()
	for def in MODE_DEFINITIONS:
		var mid := String(def["id"])
		var btn := _build_mode_card(def)
		grid.add_child(btn)
		_mode_buttons[mid] = btn
		_mode_order.append(mid)

	_wire_focus_neighbors()

	# Honest status bar (shows guidance or safe H8-C pending notice)
	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusPanel"
	var sb_status := _make_stylebox(COL_SURFACE, COL_BORDER, 1, 6, 16, 10)
	_status_panel.add_theme_stylebox_override("panel", sb_status)
	root_vbox.add_child(_status_panel)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Choose a mode to continue to World Select.  |  ESC / Back to return to Main Menu."
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", COL_MUTED)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_panel.add_child(_status_label)
	_status_message = _status_label.text


func _build_mode_card(def: Dictionary) -> Button:
	var mode_id := String(def["id"])
	var accent: Color = def["accent"] as Color

	var btn := Button.new()
	btn.name = "ModeCard_" + mode_id
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(300.0, 178.0)
	btn.clip_contents = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.text = ""
	_apply_btn_styles(btn, COL_SURFACE, COL_SURFACE_HOVER, COL_BORDER, COL_CYAN, 2)

	var outer := HBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_theme_constant_override("separation", 0)
	btn.add_child(outer)

	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(5.0, 0.0)
	stripe.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stripe.color = accent
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(stripe)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_bottom", 18)
	outer.add_child(pad)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 7)
	pad.add_child(vb)

	var tag_lbl := Label.new()
	tag_lbl.text = String(def["tag"])
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", accent)
	vb.add_child(tag_lbl)

	var name_lbl := Label.new()
	name_lbl.text = String(def["title"])
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.add_theme_font_size_override("font_size", 22)
	name_lbl.add_theme_color_override("font_color", COL_WHITE)
	vb.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = String(def["description"])
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_lbl.add_theme_font_size_override("font_size", 13)
	desc_lbl.add_theme_color_override("font_color", COL_MUTED)
	vb.add_child(desc_lbl)

	var hint_lbl := Label.new()
	hint_lbl.text = "SELECT MODE  ▸"
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(COL_WHITE.r, COL_WHITE.g, COL_WHITE.b, 0.78))
	vb.add_child(hint_lbl)

	btn.pressed.connect(func(): select_mode(mode_id))
	return btn


func _wire_focus_neighbors() -> void:
	if _mode_order.size() < 4 or _back_btn == null:
		return
	var b0 := _mode_buttons[_mode_order[0]] as Control
	var b1 := _mode_buttons[_mode_order[1]] as Control
	var b2 := _mode_buttons[_mode_order[2]] as Control
	var b3 := _mode_buttons[_mode_order[3]] as Control

	b0.focus_neighbor_right = b1.get_path()
	b0.focus_neighbor_bottom = b2.get_path()
	b0.focus_neighbor_top = _back_btn.get_path()

	b1.focus_neighbor_left = b0.get_path()
	b1.focus_neighbor_bottom = b3.get_path()
	b1.focus_neighbor_top = _back_btn.get_path()

	b2.focus_neighbor_top = b0.get_path()
	b2.focus_neighbor_right = b3.get_path()

	b3.focus_neighbor_top = b1.get_path()
	b3.focus_neighbor_left = b2.get_path()

	_back_btn.focus_neighbor_bottom = b0.get_path()


func select_mode(mode_id: String) -> void:
	if not _mode_buttons.has(mode_id):
		return
	mode_selected.emit(mode_id)


func show_unavailable_notice(mode_category: String) -> void:
	if not _status_label or not _status_panel:
		return
	var display_title := mode_category.replace("_", " ").to_upper()
	for def in MODE_DEFINITIONS:
		if String(def["id"]) == mode_category:
			display_title = String(def["title"])
			break
	_status_message = "WORLD SELECT UNAVAILABLE — %s destination screen is scheduled for H8-C. Return to Main Menu to use Quick Continue or Garage." % display_title
	_status_label.text = _status_message
	_status_label.add_theme_color_override("font_color", COL_WHITE)
	_status_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_NOTICE_BG, COL_NOTICE_BORDER, 1, 6, 16, 10))


func get_mode_ids() -> Array[String]:
	return _mode_order.duplicate()


func get_mode_button(mode_id: String) -> Button:
	return _mode_buttons.get(mode_id, null) as Button


func get_back_button() -> Button:
	return _back_btn


func get_status_message() -> String:
	return _status_message


static func _make_stylebox(bg: Color, border: Color, border_w: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	return sb


static func _apply_btn_styles(btn: Button, bg: Color, bg_hover: Color, border: Color, focus_border: Color, border_w: int) -> void:
	var normal := _make_stylebox(bg, border, border_w, 6, 12, 8)
	var hover := _make_stylebox(bg_hover, focus_border, border_w, 6, 12, 8)
	var focus := _make_stylebox(bg_hover, focus_border, maxi(2, border_w), 6, 12, 8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", focus)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_color_override("font_color", COL_WHITE)
	btn.add_theme_color_override("font_hover_color", COL_WHITE)
	btn.add_theme_color_override("font_focus_color", COL_WHITE)


static func _apply_deferred_focus(ctrl: Control) -> void:
	if is_instance_valid(ctrl) and ctrl.is_inside_tree() and ctrl.is_visible_in_tree():
		ctrl.grab_focus()


func _queue_focus_safe(ctrl: Control) -> void:
	if ctrl != null:
		_apply_deferred_focus.bind(ctrl).call_deferred()
