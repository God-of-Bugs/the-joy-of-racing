## Code-built Race Event Details & Registration Panel (H7.0).
## Displays only existing verified RaceEventDefinition metadata (no invented rewards/credits).
## Uses CanvasLayer layer 48 with PROCESS_MODE_ALWAYS; touches zero protected .tscn scenes.
class_name RaceEventPanel
extends CanvasLayer

const RaceEventDefinition := preload("res://game/race/race_event_definition.gd")

signal start_requested(event_id: String)
signal cancel_requested

const REGION_LABELS := {
	"downtown": "Downtown Nayagarh",
	"highway_south": "NH-48 South Expressway",
	"circuit_nayagarh": "Nayagarh International GP Circuit",
}

var _event_id: String = ""
var _title_label: Label = null
var _subtitle_label: Label = null
var _location_val: Label = null
var _category_val: Label = null
var _laps_val: Label = null
var _opponents_val: Label = null
var _total_cars_val: Label = null
var _desc_label: Label = null
var _start_btn: Button = null
var _cancel_btn: Button = null


func _ready() -> void:
	layer = 48
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.07, 0.62)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460.0, 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	sb.border_color = Color(0.32, 0.78, 0.96, 0.90)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var header_tag := Label.new()
	header_tag.text = "EVENT REGISTRATION"
	header_tag.add_theme_font_size_override("font_size", 11)
	header_tag.add_theme_color_override("font_color", Color(0.96, 0.72, 0.24, 1.0))
	vb.add_child(header_tag)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	vb.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", Color(0.45, 0.84, 0.96, 0.95))
	vb.add_child(_subtitle_label)

	var sep := HSeparator.new()
	vb.add_child(sep)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)

	_location_val = _add_stat_row(grid, "Location")
	_category_val = _add_stat_row(grid, "Format")
	_laps_val = _add_stat_row(grid, "Laps")
	_opponents_val = _add_stat_row(grid, "AI Opponents")
	_total_cars_val = _add_stat_row(grid, "Total Cars")

	_desc_label = Label.new()
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.add_theme_font_size_override("font_size", 12)
	_desc_label.add_theme_color_override("font_color", Color(0.76, 0.82, 0.88, 0.92))
	vb.add_child(_desc_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(btn_row)

	_cancel_btn = Button.new()
	_cancel_btn.name = "CancelButton"
	_cancel_btn.text = "CANCEL [ESC]"
	_cancel_btn.custom_minimum_size = Vector2(140.0, 38.0)
	_cancel_btn.pressed.connect(func(): cancel_requested.emit())
	btn_row.add_child(_cancel_btn)

	_start_btn = Button.new()
	_start_btn.name = "StartRaceButton"
	_start_btn.text = "START RACE"
	_start_btn.custom_minimum_size = Vector2(160.0, 38.0)
	_start_btn.pressed.connect(func():
		if not _event_id.is_empty():
			start_requested.emit(_event_id)
	)
	btn_row.add_child(_start_btn)


func _add_stat_row(grid: GridContainer, label_text: String) -> Label:
	var k := Label.new()
	k.text = label_text
	k.add_theme_font_size_override("font_size", 13)
	k.add_theme_color_override("font_color", Color(0.58, 0.66, 0.74, 0.95))
	grid.add_child(k)

	var v := Label.new()
	v.add_theme_font_size_override("font_size", 13)
	v.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	grid.add_child(v)
	return v


func configure_event(ev: RaceEventDefinition) -> void:
	if ev == null:
		return
	_event_id = ev.event_id
	if not is_node_ready():
		await ready
	_title_label.text = ev.display_name
	_subtitle_label.text = ev.subtitle
	_location_val.text = String(REGION_LABELS.get(ev.region_id, ev.region_id.capitalize()))
	_category_val.text = "Pro Circuit" if ev.category == "circuit" else "Street Race"
	_laps_val.text = str(ev.laps)
	var max_ai := maxi(1, ev.race_definition.grid_slots.size() - 1) if (ev.race_definition and not ev.race_definition.grid_slots.is_empty()) else 1
	var eff_ai := clampi(ev.ai_count, 1, mini(7, max_ai))
	_opponents_val.text = str(eff_ai)
	_total_cars_val.text = str(eff_ai + 1)
	_desc_label.text = ev.description
	if _start_btn and is_inside_tree():
		_start_btn.grab_focus()


func get_event_id() -> String:
	return _event_id


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel_requested.emit()
