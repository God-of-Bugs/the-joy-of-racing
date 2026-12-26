## Code-built World & Destination Select Screen for THE JOY OF RACING (H8-C).
## Adapts destinations dynamically from WorldRegionRegistry and RaceEventRegistry.
## Uses a lightweight 2D schematic from WorldMapDatabase (zero 3D previews or world loading).
## Future regions are display-only COMING SOON / LOCKED entries and are never passed to LaunchContext.
## Race events always launch through GameMain -> StreetCityWorld -> H7 RaceEventPanel.
class_name WorldSelectScreen
extends Control

const LaunchContextScript := preload("res://game/core/launch_context.gd")
const WorldRegionRegistryScript := preload("res://game/world/regions/world_region_registry.gd")
const RaceEventRegistryScript := preload("res://game/race/race_event_registry.gd")
const WorldMapDatabaseScript := preload("res://game/world/map/world_map_database.gd")

signal destination_selected(context)
signal back_requested

const MODE_TITLES := {
	"city_free_roam": "CITY FREE ROAM",
	"city_street_racing": "CITY STREET RACING",
	"gp_motorsport": "GP MOTORSPORT",
	"explore_regions": "EXPLORE REGIONS",
}

const MODE_EYEBROWS := {
	"city_free_roam": "NAYAGARH // SELECT STARTING DISTRICT",
	"city_street_racing": "NAYAGARH // SELECT STREET EVENT",
	"gp_motorsport": "NAYAGARH // CIRCUIT & PADDOCK",
	"explore_regions": "NAYAGARH // CONNECTED & PLANNED REGIONS",
}

## Display-only planned future destinations (NEVER registered in WorldRegionRegistry).
const PLANNED_FUTURE_REGIONS: Array[Dictionary] = [
	{
		"entry_id": "future_mountain",
		"title": "Mountain Region",
		"region_label": "Planned Expansion",
		"tag": "COMING SOON",
		"description": "High-elevation switchbacks and scenic mountain routes. Planned for a future milestone; not yet implemented.",
	},
	{
		"entry_id": "future_coastal",
		"title": "Coastal Region",
		"region_label": "Planned Expansion",
		"tag": "COMING SOON",
		"description": "Coastal highway corridors and sweeping shoreline roads. Planned for a future milestone; not yet implemented.",
	},
	{
		"entry_id": "future_desert",
		"title": "Desert Region",
		"region_label": "Planned Expansion",
		"tag": "COMING SOON",
		"description": "Wide desert straights and endurance driving routes. Planned for a future milestone; not yet implemented.",
	},
]

const COL_BG := Color(0.039, 0.051, 0.071, 1.0)
const COL_SURFACE := Color(0.067, 0.086, 0.122, 0.96)
const COL_SURFACE_HOVER := Color(0.094, 0.125, 0.176, 0.98)
const COL_SURFACE_SELECTED := Color(0.110, 0.152, 0.215, 0.98)
const COL_BORDER := Color(0.165, 0.204, 0.267, 0.90)
const COL_RED := Color(0.878, 0.180, 0.180, 1.0)
const COL_CYAN := Color(0.220, 0.776, 0.878, 1.0)
const COL_AMBER := Color(0.950, 0.680, 0.200, 1.0)
const COL_WHITE := Color(0.957, 0.965, 0.976, 1.0)
const COL_MUTED := Color(0.580, 0.635, 0.710, 1.0)
const COL_LOCKED_BG := Color(0.055, 0.063, 0.078, 0.92)
const COL_LOCKED_TEXT := Color(0.490, 0.540, 0.610, 0.92)
const COL_NOTICE_BG := Color(0.145, 0.075, 0.075, 0.95)
const COL_NOTICE_BORDER := Color(0.878, 0.280, 0.260, 0.90)

var _mode_category: String = "city_free_roam"
var _region_registry: WorldRegionRegistry = null
var _event_registry: RaceEventRegistry = null
var _map_db: WorldMapDatabase = null

var _entries: Array[Dictionary] = []
var _entry_buttons: Dictionary = {} # String entry_id -> Button
var _selected_entry_id: String = ""
var _start_in_vehicle: bool = false

var _eyebrow_lbl: Label = null
var _title_lbl: Label = null
var _back_btn: Button = null
var _list_vbox: VBoxContainer = null
var _map_canvas: Control = null
var _detail_status_lbl: Label = null
var _detail_type_lbl: Label = null
var _detail_title_lbl: Label = null
var _detail_meta_grid: GridContainer = null
var _detail_desc_lbl: Label = null
var _in_vehicle_check: CheckButton = null
var _launch_note_lbl: Label = null
var _launch_btn: Button = null
var _status_panel: PanelContainer = null
var _status_lbl: Label = null
var _status_message: String = ""
var _ui_built: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_ensure_ui()
	_rebuild_entries()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not is_inside_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		back_requested.emit()


func configure(
	mode_category: String,
	region_reg: WorldRegionRegistry,
	event_reg: RaceEventRegistry
) -> void:
	var clean_mode := mode_category.strip_edges()
	_mode_category = clean_mode if MODE_TITLES.has(clean_mode) else "city_free_roam"
	_region_registry = region_reg if region_reg != null else WorldRegionRegistryScript.create_default_registry()
	_event_registry = event_reg if event_reg != null else RaceEventRegistryScript.create_default_registry()
	_map_db = WorldMapDatabaseScript.new()
	if _region_registry != null:
		_map_db.build_from_registry(_region_registry)
	if is_node_ready():
		_ensure_ui()
		_rebuild_entries()


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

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
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(root_vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	_eyebrow_lbl = Label.new()
	_eyebrow_lbl.add_theme_font_size_override("font_size", 11)
	_eyebrow_lbl.add_theme_color_override("font_color", COL_CYAN)
	title_box.add_child(_eyebrow_lbl)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 28)
	_title_lbl.add_theme_color_override("font_color", COL_WHITE)
	title_box.add_child(_title_lbl)

	_back_btn = Button.new()
	_back_btn.name = "BackButton"
	_back_btn.text = "BACK [ESC]"
	_back_btn.custom_minimum_size = Vector2(142.0, 38.0)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_btn_styles(_back_btn, COL_SURFACE, COL_SURFACE_HOVER, COL_BORDER, COL_CYAN, 1)
	_back_btn.pressed.connect(func(): back_requested.emit())
	header.add_child(_back_btn)

	# 3-pane content area
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	root_vbox.add_child(split)

	# Left pane: Scrollable destination / event list
	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(310.0, 0.0)
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_stretch_ratio = 1.0
	list_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_SURFACE, COL_BORDER, 1, 6, 12, 12))
	split.add_child(list_panel)

	var list_outer := VBoxContainer.new()
	list_outer.add_theme_constant_override("separation", 8)
	list_panel.add_child(list_outer)

	var list_head := Label.new()
	list_head.text = "AVAILABLE DESTINATIONS"
	list_head.add_theme_font_size_override("font_size", 11)
	list_head.add_theme_color_override("font_color", COL_MUTED)
	list_outer.add_child(list_head)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_outer.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_vbox)

	# Center pane: Lightweight 2D schematic from WorldMapDatabase
	var map_panel := PanelContainer.new()
	map_panel.custom_minimum_size = Vector2(280.0, 0.0)
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_stretch_ratio = 1.15
	map_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_SURFACE, COL_BORDER, 1, 6, 10, 10))
	split.add_child(map_panel)

	var map_vbox := VBoxContainer.new()
	map_vbox.add_theme_constant_override("separation", 6)
	map_panel.add_child(map_vbox)

	var map_head := Label.new()
	map_head.text = "NAYAGARH ROAD SCHEMATIC (2D)"
	map_head.add_theme_font_size_override("font_size", 11)
	map_head.add_theme_color_override("font_color", COL_MUTED)
	map_vbox.add_child(map_head)

	_map_canvas = Control.new()
	_map_canvas.name = "WorldSchematicCanvas"
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.clip_contents = true
	_map_canvas.draw.connect(_on_map_draw)
	map_vbox.add_child(_map_canvas)

	# Right pane: Selected destination details + launch
	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size = Vector2(315.0, 0.0)
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_stretch_ratio = 1.05
	detail_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_SURFACE, COL_BORDER, 1, 6, 20, 18))
	split.add_child(detail_panel)

	var detail_vb := VBoxContainer.new()
	detail_vb.add_theme_constant_override("separation", 10)
	detail_panel.add_child(detail_vb)

	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 10)
	detail_vb.add_child(badge_row)

	_detail_type_lbl = Label.new()
	_detail_type_lbl.add_theme_font_size_override("font_size", 11)
	badge_row.add_child(_detail_type_lbl)

	_detail_status_lbl = Label.new()
	_detail_status_lbl.add_theme_font_size_override("font_size", 11)
	badge_row.add_child(_detail_status_lbl)

	_detail_title_lbl = Label.new()
	_detail_title_lbl.add_theme_font_size_override("font_size", 22)
	_detail_title_lbl.add_theme_color_override("font_color", COL_WHITE)
	_detail_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_vb.add_child(_detail_title_lbl)

	detail_vb.add_child(HSeparator.new())

	_detail_meta_grid = GridContainer.new()
	_detail_meta_grid.columns = 2
	_detail_meta_grid.add_theme_constant_override("h_separation", 16)
	_detail_meta_grid.add_theme_constant_override("v_separation", 6)
	detail_vb.add_child(_detail_meta_grid)

	_detail_desc_lbl = Label.new()
	_detail_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_desc_lbl.add_theme_font_size_override("font_size", 13)
	_detail_desc_lbl.add_theme_color_override("font_color", COL_MUTED)
	detail_vb.add_child(_detail_desc_lbl)

	_in_vehicle_check = CheckButton.new()
	_in_vehicle_check.name = "StartInVehicleCheck"
	_in_vehicle_check.text = "Start Inside Equipped Vehicle"
	_in_vehicle_check.toggled.connect(func(pressed: bool): _start_in_vehicle = pressed)
	detail_vb.add_child(_in_vehicle_check)

	_launch_note_lbl = Label.new()
	_launch_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_launch_note_lbl.add_theme_font_size_override("font_size", 11)
	_launch_note_lbl.add_theme_color_override("font_color", COL_CYAN)
	detail_vb.add_child(_launch_note_lbl)

	_launch_btn = Button.new()
	_launch_btn.name = "LaunchDestinationButton"
	_launch_btn.custom_minimum_size = Vector2(0.0, 44.0)
	_apply_btn_styles(_launch_btn, COL_RED, Color(0.95, 0.24, 0.22, 1.0), Color(1.0, 0.42, 0.40, 0.95), COL_WHITE, 1)
	_launch_btn.pressed.connect(launch_selected)
	detail_vb.add_child(_launch_btn)

	# Bottom status bar
	_status_panel = PanelContainer.new()
	_status_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_SURFACE, COL_BORDER, 1, 6, 16, 8))
	root_vbox.add_child(_status_panel)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", COL_MUTED)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_panel.add_child(_status_lbl)
	_set_status("Select a destination or event and press Launch.  |  ESC / Back to return to Mode Select.", false)


func _rebuild_entries() -> void:
	if not _ui_built:
		return
	if _region_registry == null:
		_region_registry = WorldRegionRegistryScript.create_default_registry()
	if _event_registry == null:
		_event_registry = RaceEventRegistryScript.create_default_registry()
	if _map_db == null:
		_map_db = WorldMapDatabaseScript.new()
		_map_db.build_from_registry(_region_registry)

	_eyebrow_lbl.text = String(MODE_EYEBROWS.get(_mode_category, "NAYAGARH // SELECT DESTINATION"))
	_title_lbl.text = String(MODE_TITLES.get(_mode_category, "WORLD SELECT"))

	_entries.clear()
	_entry_buttons.clear()
	for child in _list_vbox.get_children():
		_list_vbox.remove_child(child)
		child.queue_free()

	match _mode_category:
		"city_free_roam":
			_populate_free_roam_region("downtown")
		"city_street_racing":
			_populate_events_by_category("street")
		"gp_motorsport":
			_populate_free_roam_region("circuit_nayagarh")
			_populate_events_by_category("circuit")
		"explore_regions":
			_populate_explore_regions()
		_:
			_populate_free_roam_region("downtown")

	var ordered_btns: Array[Button] = []
	for entry in _entries:
		var btn := _build_entry_button(entry)
		_list_vbox.add_child(btn)
		_entry_buttons[String(entry["entry_id"])] = btn
		ordered_btns.append(btn)

	_wire_focus_neighbors(ordered_btns)
	_set_status("Select a destination or event and press Launch.  |  ESC / Back to return to Mode Select.", false)

	if not _entries.is_empty():
		select_entry(String(_entries[0]["entry_id"]))
		_queue_focus_safe(_entry_buttons.get(_selected_entry_id) as Control)
	else:
		_selected_entry_id = ""
		_launch_btn.disabled = true
		_launch_btn.text = "UNAVAILABLE"


func _populate_free_roam_region(region_id: String) -> void:
	var reg := _region_registry.get_region(region_id)
	if reg == null:
		return
	for sp in reg.spawns:
		if sp == null:
			continue
		var default_in_veh := (region_id != "downtown")
		_entries.append({
			"entry_id": "fr:%s:%s" % [reg.region_id, sp.spawn_id],
			"kind": "free_roam",
			"available": true,
			"title": sp.display_name if not sp.display_name.is_empty() else sp.spawn_id,
			"region_id": reg.region_id,
			"region_label": reg.display_name,
			"spawn_id": sp.spawn_id,
			"default_in_vehicle": default_in_veh,
			"role": sp.role if not sp.role.is_empty() else "Free Roam Spawn",
			"description": sp.summary if not sp.summary.is_empty() else "Free roam starting location in %s." % reg.display_name,
			"world_pos": sp.car_pos,
			"accent": COL_CYAN,
			"tag": "FREE ROAM",
		})


func _populate_events_by_category(category: String) -> void:
	for ev in _event_registry.get_all_events():
		if ev == null or ev.category != category:
			continue
		var reg := _region_registry.get_region(ev.region_id)
		var region_label := reg.display_name if reg != null else ev.region_id.capitalize()
		var max_ai := maxi(1, ev.race_definition.grid_slots.size() - 1) if (ev.race_definition and not ev.race_definition.grid_slots.is_empty()) else 1
		var eff_ai := clampi(ev.ai_count, 1, mini(7, max_ai))
		_entries.append({
			"entry_id": "ev:%s" % ev.event_id,
			"kind": "race_event",
			"available": true,
			"title": ev.display_name,
			"subtitle": ev.subtitle,
			"event_id": ev.event_id,
			"region_id": ev.region_id,
			"region_label": region_label,
			"category_label": "Pro Circuit" if ev.category == "circuit" else "Street Race",
			"laps": ev.laps,
			"ai_count": eff_ai,
			"total_cars": eff_ai + 1,
			"description": ev.description,
			"world_pos": ev.entry_pos,
			"accent": COL_RED,
			"tag": "RACE EVENT",
		})


func _populate_explore_regions() -> void:
	for reg_id in ["downtown", "highway_south", "circuit_nayagarh"]:
		var reg := _region_registry.get_region(reg_id)
		if reg == null:
			continue
		var sp := reg.get_spawn(reg.default_spawn_id)
		if sp == null and not reg.spawns.is_empty():
			sp = reg.spawns[0]
		if sp == null:
			continue
		_entries.append({
			"entry_id": "reg:%s" % reg.region_id,
			"kind": "free_roam",
			"available": true,
			"title": reg.display_name,
			"region_id": reg.region_id,
			"region_label": reg.region_type.capitalize() + " Region",
			"spawn_id": sp.spawn_id,
			"default_in_vehicle": (reg.region_id != "downtown"),
			"role": sp.display_name if not sp.display_name.is_empty() else sp.spawn_id,
			"description": sp.summary if not sp.summary.is_empty() else "Connected playable region in Nayagarh.",
			"world_pos": sp.car_pos,
			"accent": COL_CYAN,
			"tag": "AVAILABLE",
		})

	for future in PLANNED_FUTURE_REGIONS:
		_entries.append({
			"entry_id": String(future["entry_id"]),
			"kind": "coming_soon",
			"available": false,
			"title": String(future["title"]),
			"region_label": String(future["region_label"]),
			"description": String(future["description"]),
			"accent": COL_LOCKED_TEXT,
			"tag": String(future["tag"]),
		})


func _build_entry_button(entry: Dictionary) -> Button:
	var eid := String(entry["entry_id"])
	var available := bool(entry.get("available", false))
	var accent: Color = entry.get("accent", COL_CYAN) as Color

	var btn := Button.new()
	btn.name = "DestCard_" + eid.replace(":", "_")
	btn.custom_minimum_size = Vector2(0.0, 66.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_contents = true
	btn.text = ""
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_btn_styles(btn, COL_SURFACE if available else COL_LOCKED_BG, COL_SURFACE_HOVER if available else COL_LOCKED_BG, COL_BORDER, COL_CYAN, 1)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 0)
	btn.add_child(hbox)

	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(4.0, 0.0)
	stripe.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stripe.color = accent
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(stripe)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_bottom", 10)
	hbox.add_child(pad)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	pad.add_child(vb)

	var tag_lbl := Label.new()
	tag_lbl.text = String(entry.get("tag", ""))
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_lbl.add_theme_font_size_override("font_size", 10)
	tag_lbl.add_theme_color_override("font_color", accent)
	vb.add_child(tag_lbl)

	var t_lbl := Label.new()
	t_lbl.text = String(entry.get("title", ""))
	t_lbl.clip_text = true
	t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", COL_WHITE if available else COL_LOCKED_TEXT)
	vb.add_child(t_lbl)

	btn.pressed.connect(func(): select_entry(eid))
	return btn


func _wire_focus_neighbors(ordered_btns: Array[Button]) -> void:
	if _back_btn == null or _launch_btn == null:
		return
	for i in range(ordered_btns.size()):
		var cur := ordered_btns[i]
		if i > 0:
			cur.focus_neighbor_top = ordered_btns[i - 1].get_path()
		else:
			cur.focus_neighbor_top = _back_btn.get_path()
		if i < ordered_btns.size() - 1:
			cur.focus_neighbor_bottom = ordered_btns[i + 1].get_path()
		cur.focus_neighbor_right = (_in_vehicle_check.get_path() if _in_vehicle_check.visible else _launch_btn.get_path())
	if not ordered_btns.is_empty():
		_back_btn.focus_neighbor_bottom = ordered_btns[0].get_path()
		_launch_btn.focus_neighbor_left = ordered_btns[0].get_path()
		_in_vehicle_check.focus_neighbor_left = ordered_btns[0].get_path()
	_in_vehicle_check.focus_neighbor_bottom = _launch_btn.get_path()
	_launch_btn.focus_neighbor_top = _in_vehicle_check.get_path()


func _find_entry(entry_id: String) -> Dictionary:
	for entry in _entries:
		if String(entry["entry_id"]) == entry_id:
			return entry
	return {}


func select_entry(entry_id: String) -> bool:
	var entry := _find_entry(entry_id)
	if entry.is_empty():
		return false
	_selected_entry_id = entry_id

	for k in _entry_buttons:
		var b := _entry_buttons[k] as Button
		var e := _find_entry(String(k))
		var avail := bool(e.get("available", false))
		var is_sel := (String(k) == _selected_entry_id)
		var bg := (COL_SURFACE_SELECTED if avail else COL_LOCKED_BG) if is_sel else (COL_SURFACE if avail else COL_LOCKED_BG)
		var border := (COL_CYAN if avail else COL_AMBER) if is_sel else COL_BORDER
		var bw := 2 if is_sel else 1
		_apply_btn_styles(b, bg, COL_SURFACE_HOVER if avail else COL_LOCKED_BG, border, COL_CYAN, bw)

	_refresh_details(entry)
	if _map_canvas:
		_map_canvas.queue_redraw()
	return true


func _refresh_details(entry: Dictionary) -> void:
	for c in _detail_meta_grid.get_children():
		_detail_meta_grid.remove_child(c)
		c.queue_free()

	var kind := String(entry.get("kind", "coming_soon"))
	var available := bool(entry.get("available", false))
	_detail_title_lbl.text = String(entry.get("title", ""))
	_detail_desc_lbl.text = String(entry.get("description", ""))

	if kind == "free_roam" and available:
		_detail_type_lbl.text = "FREE ROAM"
		_detail_type_lbl.add_theme_color_override("font_color", COL_CYAN)
		_detail_status_lbl.text = "AVAILABLE"
		_detail_status_lbl.add_theme_color_override("font_color", Color(0.36, 0.90, 0.60, 1.0))
		_add_meta_row("Region", String(entry.get("region_label", "")))
		_add_meta_row("Spawn Point", String(entry.get("role", entry.get("spawn_id", ""))))
		_add_meta_row("Race State", "Free Roam (IDLE)")
		_start_in_vehicle = bool(entry.get("default_in_vehicle", false))
		_in_vehicle_check.visible = true
		_in_vehicle_check.set_pressed_no_signal(_start_in_vehicle)
		_launch_note_lbl.text = "Explore freely. No race countdown starts on launch."
		_launch_btn.disabled = false
		_launch_btn.text = "ENTER DESTINATION"
		_apply_btn_styles(_launch_btn, COL_RED, Color(0.95, 0.24, 0.22, 1.0), Color(1.0, 0.42, 0.40, 0.95), COL_WHITE, 1)
	elif kind == "race_event" and available:
		_detail_type_lbl.text = "RACE EVENT"
		_detail_type_lbl.add_theme_color_override("font_color", COL_RED)
		_detail_status_lbl.text = "AVAILABLE"
		_detail_status_lbl.add_theme_color_override("font_color", Color(0.36, 0.90, 0.60, 1.0))
		_add_meta_row("Location", String(entry.get("region_label", "")))
		_add_meta_row("Format", String(entry.get("category_label", "")))
		_add_meta_row("Laps", str(int(entry.get("laps", 3))))
		_add_meta_row("AI Opponents", str(int(entry.get("ai_count", 1))))
		_add_meta_row("Total Cars", str(int(entry.get("total_cars", 2))))
		_in_vehicle_check.visible = false
		_launch_note_lbl.text = "Launches seated at event entry and opens Event Details (START RACE / CANCEL)."
		_launch_btn.disabled = false
		_launch_btn.text = "ENTER EVENT"
		_apply_btn_styles(_launch_btn, COL_RED, Color(0.95, 0.24, 0.22, 1.0), Color(1.0, 0.42, 0.40, 0.95), COL_WHITE, 1)
	else:
		_detail_type_lbl.text = "PLANNED REGION"
		_detail_type_lbl.add_theme_color_override("font_color", COL_LOCKED_TEXT)
		_detail_status_lbl.text = "COMING SOON // LOCKED"
		_detail_status_lbl.add_theme_color_override("font_color", COL_AMBER)
		_add_meta_row("Status", "Not yet implemented")
		_add_meta_row("Availability", "Future Expansion")
		_in_vehicle_check.visible = false
		_launch_note_lbl.text = "Future region is locked and cannot be launched yet."
		_launch_btn.disabled = true
		_launch_btn.text = "COMING SOON — LOCKED"
		_apply_btn_styles(_launch_btn, COL_LOCKED_BG, COL_LOCKED_BG, COL_BORDER, COL_BORDER, 1)


func _add_meta_row(label_text: String, value_text: String) -> void:
	var k := Label.new()
	k.text = label_text
	k.add_theme_font_size_override("font_size", 12)
	k.add_theme_color_override("font_color", COL_MUTED)
	_detail_meta_grid.add_child(k)

	var v := Label.new()
	v.text = value_text
	v.add_theme_font_size_override("font_size", 12)
	v.add_theme_color_override("font_color", COL_WHITE)
	_detail_meta_grid.add_child(v)


func build_context_for_selected():
	var entry := _find_entry(_selected_entry_id)
	if entry.is_empty() or not bool(entry.get("available", false)):
		return null
	var kind := String(entry.get("kind", ""))
	if kind == "free_roam":
		var ctx = LaunchContextScript.create_free_roam(
			String(entry.get("region_id", "")),
			String(entry.get("spawn_id", "")),
			_start_in_vehicle,
			"world_select"
		)
		var res: Dictionary = ctx.resolve(_region_registry, _event_registry)
		return res["context"] if bool(res["valid"]) else null
	elif kind == "race_event":
		var ctx = LaunchContextScript.create_race_event(
			String(entry.get("event_id", "")),
			true,
			"world_select"
		)
		var res: Dictionary = ctx.resolve(_region_registry, _event_registry)
		return res["context"] if bool(res["valid"]) else null
	return null


func launch_selected() -> bool:
	var entry := _find_entry(_selected_entry_id)
	if entry.is_empty():
		_set_status("No destination selected.", true)
		return false
	if not bool(entry.get("available", false)):
		_set_status("Destination '%s' is locked (COMING SOON) and cannot be launched." % String(entry.get("title", "")), true)
		return false
	var ctx = build_context_for_selected()
	if ctx == null:
		_set_status("Selected destination failed registry validation and was rejected.", true)
		return false
	destination_selected.emit(ctx)
	return true


func _on_map_draw() -> void:
	if not _map_canvas or not _map_db:
		return
	var sz := _map_canvas.size
	if sz.x <= 4.0 or sz.y <= 4.0:
		return
	_map_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.032, 0.045, 0.068, 1.0))

	var wmin := _map_db.world_min
	var wmax := _map_db.world_max
	var span := wmax - wmin
	if span.x <= 1.0 or span.y <= 1.0:
		return
	var pad := 18.0
	var scale := minf((sz.x - pad * 2.0) / span.x, (sz.y - pad * 2.0) / span.y)
	var offset := (sz - span * scale) * 0.5 - wmin * scale

	var to_scr := func(p: Vector2) -> Vector2:
		return p * scale + offset

	# Registered playable region outlines (real bounds from WorldRegionRegistry)
	for reg in _region_registry.get_all_regions():
		var rr := reg.world_bounds_xz
		var tl: Vector2 = to_scr.call(rr.position)
		var br: Vector2 = to_scr.call(rr.end)
		_map_canvas.draw_rect(Rect2(tl, br - tl), Color(0.22, 0.78, 0.88, 0.06))
		_map_canvas.draw_rect(Rect2(tl, br - tl), Color(0.22, 0.78, 0.88, 0.30), false, 1.0)

	# Real road segments from WorldMapDatabase
	for seg: Dictionary in _map_db.road_segments:
		var pa: Vector2 = to_scr.call(seg["a"] as Vector2)
		var pb: Vector2 = to_scr.call(seg["b"] as Vector2)
		var w := maxf(1.5, float(seg.get("width", 8.0)) * scale)
		_map_canvas.draw_line(pa, pb, Color(0.36, 0.43, 0.52, 0.90), w)

	var entry := _find_entry(_selected_entry_id)
	var font := ThemeDB.fallback_font
	if entry.is_empty() or not bool(entry.get("available", false)):
		var msg := "EXPANSION REGION — NOT YET MAPPED"
		_map_canvas.draw_string(font, Vector2(14.0, sz.y - 16.0), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_AMBER)
		return

	var wp3 := entry.get("world_pos", Vector3.ZERO) as Vector3
	var sp: Vector2 = to_scr.call(Vector2(wp3.x, wp3.z))
	var pin_col := COL_RED if String(entry.get("kind", "")) == "race_event" else COL_CYAN
	_map_canvas.draw_circle(sp, 9.0, Color(pin_col.r, pin_col.g, pin_col.b, 0.25))
	_map_canvas.draw_circle(sp, 5.0, pin_col)
	_map_canvas.draw_circle(sp, 2.0, COL_WHITE)
	_map_canvas.draw_string(font, Vector2(12.0, sz.y - 14.0), String(entry.get("region_label", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_MUTED)


func _set_status(msg: String, is_error: bool) -> void:
	_status_message = msg
	if not _status_lbl or not _status_panel:
		return
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", COL_WHITE if is_error else COL_MUTED)
	_status_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_NOTICE_BG if is_error else COL_SURFACE, COL_NOTICE_BORDER if is_error else COL_BORDER, 1, 6, 16, 8))


func get_mode_category() -> String:
	return _mode_category


func get_entry_ids() -> Array[String]:
	var ids: Array[String] = []
	for e in _entries:
		ids.append(String(e["entry_id"]))
	return ids


func get_entry_button(entry_id: String) -> Button:
	return _entry_buttons.get(entry_id, null) as Button


func get_entry_data(entry_id: String) -> Dictionary:
	return _find_entry(entry_id).duplicate(true)


func get_selected_entry_id() -> String:
	return _selected_entry_id


func get_launch_button() -> Button:
	return _launch_btn


func get_back_button() -> Button:
	return _back_btn


func get_status_message() -> String:
	return _status_message


func set_start_in_vehicle(enabled: bool) -> void:
	_start_in_vehicle = enabled
	if _in_vehicle_check:
		_in_vehicle_check.set_pressed_no_signal(enabled)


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
	var normal := _make_stylebox(bg, border, border_w, 5, 10, 8)
	var hover := _make_stylebox(bg_hover, focus_border, border_w, 5, 10, 8)
	var focus := _make_stylebox(bg_hover, focus_border, maxi(2, border_w), 5, 10, 8)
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
