## Standalone Garage & 3D Vehicle Showcase (`game/ui/garage_screen.tscn`).
## Uses VehicleCatalog, VehicleDefinition, and PlayerProfile cleanly in an isolated SubViewport.
class_name GarageScreen
extends Control

const StreetInput := preload("res://game/core/street_input.gd")

signal back_requested
signal vehicle_confirmed(vehicle_id: String)

const ORBIT_TARGET := Vector3(0.0, 0.54, 0.0)
const DEFAULT_ORBIT_YAW := deg_to_rad(-142.0)
const DEFAULT_ORBIT_PITCH := deg_to_rad(14.0)
const DEFAULT_ORBIT_DIST := 6.0

const MIN_ORBIT_PITCH := deg_to_rad(5.0)
const MAX_ORBIT_PITCH := deg_to_rad(36.0)
const MIN_ORBIT_DIST := 4.4
const MAX_ORBIT_DIST := 8.2

const KEY_ORBIT_SPEED := 1.75
const JOY_ORBIT_SPEED := 2.1
const MOUSE_ORBIT_SENS := 0.0085
const WHEEL_ZOOM_STEP := 0.45

@onready var saved_label: Label = $SafeMargin/RootVBox/HeaderBar/SavedBadge/SavedLabel
@onready var back_btn: Button = $SafeMargin/RootVBox/HeaderBar/BackButton

@onready var viewport_container: SubViewportContainer = $SafeMargin/RootVBox/ContentSplit/ShowcasePane/ViewportFrame/ShowcaseViewportContainer
@onready var showcase_viewport: SubViewport = $SafeMargin/RootVBox/ContentSplit/ShowcasePane/ViewportFrame/ShowcaseViewportContainer/ShowcaseViewport
@onready var vehicle_mount: Node3D = $SafeMargin/RootVBox/ContentSplit/ShowcasePane/ViewportFrame/ShowcaseViewportContainer/ShowcaseViewport/VehicleMount
@onready var showcase_camera: Camera3D = $SafeMargin/RootVBox/ContentSplit/ShowcasePane/ViewportFrame/ShowcaseViewportContainer/ShowcaseViewport/ShowcaseCamera
@onready var fallback_box: PanelContainer = $SafeMargin/RootVBox/ContentSplit/ShowcasePane/ShowcaseOverlay/OverlayVBox/FallbackBox
@onready var fallback_label: Label = $SafeMargin/RootVBox/ContentSplit/ShowcasePane/ShowcaseOverlay/OverlayVBox/FallbackBox/FallbackLabel
@onready var reset_view_btn: Button = $SafeMargin/RootVBox/ContentSplit/ShowcasePane/ShowcaseOverlay/OverlayVBox/BottomBar/ResetViewButton

@onready var manufacturer_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/MetaRow/ManufacturerLabel
@onready var class_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/MetaRow/ClassLabel
@onready var vehicle_name_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/VehicleNameLabel
@onready var ownership_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/StatusRow/OwnershipLabel
@onready var selection_state_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/StatusRow/SelectionStateLabel
@onready var tagline_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/TaglineLabel

@onready var speed_val_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/SpeedBlock/Row/Val
@onready var speed_bar: ProgressBar = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/SpeedBlock/Bar
@onready var accel_val_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/AccelBlock/Row/Val
@onready var accel_bar: ProgressBar = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/AccelBlock/Bar
@onready var handling_val_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/HandlingBlock/Row/Val
@onready var handling_bar: ProgressBar = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/HandlingBlock/Bar
@onready var braking_val_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/BrakingBlock/Row/Val
@onready var braking_bar: ProgressBar = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/BrakingBlock/Bar
@onready var notice_label: Label = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/NoticeLabel

@onready var prev_btn: Button = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/NavRow/PrevButton
@onready var next_btn: Button = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/NavRow/NextButton
@onready var confirm_btn: Button = $SafeMargin/RootVBox/ContentSplit/DetailsPane/Margin/VBox/ConfirmButton
@onready var roster_strip: HBoxContainer = $SafeMargin/RootVBox/RosterStrip

var _definitions: Array[VehicleDefinition] = []
var _roster_buttons: Array[Button] = []
var _preview_index: int = 0
var _active_vehicle: StreetVehicle = null
var _current_preview_valid: bool = false

var _orbit_yaw: float = DEFAULT_ORBIT_YAW
var _orbit_pitch: float = DEFAULT_ORBIT_PITCH
var _orbit_dist: float = DEFAULT_ORBIT_DIST
var _dragging_orbit: bool = false

var _style_card_normal: StyleBoxFlat = null
var _style_card_preview: StyleBoxFlat = null
var _style_card_selected: StyleBoxFlat = null
var _back_button_text_override: String = ""


func _ready() -> void:
	_build_roster_styles()
	if not _back_button_text_override.is_empty():
		back_btn.text = _back_button_text_override
	back_btn.pressed.connect(func(): back_requested.emit())
	prev_btn.pressed.connect(func(): step_preview(-1))
	next_btn.pressed.connect(func(): step_preview(1))
	confirm_btn.pressed.connect(confirm_selection)
	reset_view_btn.pressed.connect(reset_view)
	viewport_container.gui_input.connect(_on_viewport_gui_input)

	_update_orbit_camera()
	_refresh_catalog_and_initial_selection()
	_queue_focus_safe(next_btn if confirm_btn.disabled else confirm_btn)


func _exit_tree() -> void:
	_clear_showcase_vehicle()
	_definitions.clear()
	_roster_buttons.clear()


func _process(delta: float) -> void:
	if not visible:
		return

	var yaw_in := 0.0
	var pitch_in := 0.0

	if Input.is_physical_key_pressed(KEY_Q):
		yaw_in -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		yaw_in += 1.0

	var joy_x := _read_right_stick_axis(JOY_AXIS_RIGHT_X)
	var joy_y := _read_right_stick_axis(JOY_AXIS_RIGHT_Y)
	if absf(joy_x) > StreetInput.STICK_DEADZONE:
		yaw_in += joy_x
	if absf(joy_y) > StreetInput.STICK_DEADZONE:
		pitch_in += joy_y

	if absf(yaw_in) > 0.001 or absf(pitch_in) > 0.001:
		orbit_by(yaw_in * KEY_ORBIT_SPEED * delta, pitch_in * JOY_ORBIT_SPEED * delta)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not is_inside_tree():
		return

	if event.is_action_pressed("ui_cancel"):
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		back_requested.emit()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_R or kev.physical_keycode == KEY_R:
			reset_view()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventJoypadButton and event.pressed:
		var jbev := event as InputEventJoypadButton
		if jbev.button_index == JOY_BUTTON_LEFT_SHOULDER:
			step_preview(-1)
			get_viewport().set_input_as_handled()
		elif jbev.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			step_preview(1)
			get_viewport().set_input_as_handled()
		elif jbev.button_index == JOY_BUTTON_Y:
			reset_view()
			get_viewport().set_input_as_handled()


func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_orbit = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(-WHEEL_ZOOM_STEP)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(WHEEL_ZOOM_STEP)
	elif event is InputEventMouseMotion and _dragging_orbit:
		var mm := event as InputEventMouseMotion
		orbit_by(-mm.relative.x * MOUSE_ORBIT_SENS, mm.relative.y * MOUSE_ORBIT_SENS)


func _read_right_stick_axis(axis: JoyAxis) -> float:
	var best := Input.get_joy_axis(0, axis)
	for dev in Input.get_connected_joypads():
		var val := Input.get_joy_axis(int(dev), axis)
		if absf(val) > absf(best):
			best = val
	return best


func _build_roster_styles() -> void:
	_style_card_normal = StyleBoxFlat.new()
	_style_card_normal.bg_color = Color(0.07, 0.1, 0.15, 0.94)
	_style_card_normal.border_color = Color(0.24, 0.4, 0.56, 0.65)
	_style_card_normal.set_border_width_all(1)
	_style_card_normal.set_corner_radius_all(6)
	_style_card_normal.set_content_margin_all(6)

	_style_card_preview = _style_card_normal.duplicate() as StyleBoxFlat
	_style_card_preview.bg_color = Color(0.09, 0.16, 0.24, 0.98)
	_style_card_preview.border_color = Color(0.32, 0.85, 0.95, 0.95)
	_style_card_preview.set_border_width_all(2)

	_style_card_selected = _style_card_normal.duplicate() as StyleBoxFlat
	_style_card_selected.bg_color = Color(0.18, 0.13, 0.06, 0.98)
	_style_card_selected.border_color = Color(0.95, 0.64, 0.18, 1.0)
	_style_card_selected.set_border_width_all(2)


func _refresh_catalog_and_initial_selection() -> void:
	_definitions = VehicleCatalog.get_all_definitions()
	_rebuild_roster_buttons()

	if _definitions.is_empty():
		_show_fallback("No valid vehicles found in VehicleCatalog.")
		confirm_btn.disabled = true
		prev_btn.disabled = true
		next_btn.disabled = true
		return

	var saved_id := PlayerProfile.selected_vehicle_id
	var start_idx := 0
	for i in range(_definitions.size()):
		if _definitions[i].vehicle_id == saved_id:
			start_idx = i
			break
	select_preview_index(start_idx)


func _rebuild_roster_buttons() -> void:
	for b in _roster_buttons:
		if is_instance_valid(b):
			b.queue_free()
	_roster_buttons.clear()
	for child in roster_strip.get_children():
		child.queue_free()

	for i in range(_definitions.size()):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_font_size_override("font_size", 11)
		var idx := i
		btn.pressed.connect(func(): select_preview_index(idx))
		roster_strip.add_child(btn)
		_roster_buttons.append(btn)


func step_preview(delta_idx: int) -> void:
	if _definitions.is_empty():
		return
	var next_idx := wrapi(_preview_index + delta_idx, 0, _definitions.size())
	select_preview_index(next_idx)


func select_preview_by_id(vehicle_id: String) -> bool:
	var clean := vehicle_id.strip_edges()
	for i in range(_definitions.size()):
		if _definitions[i].vehicle_id == clean:
			select_preview_index(i)
			return true
	return false


func select_preview_index(idx: int) -> void:
	if _definitions.is_empty():
		return
	_preview_index = clampi(idx, 0, _definitions.size() - 1)
	var vdef := _definitions[_preview_index]
	notice_label.text = ""
	_spawn_showcase_vehicle(vdef)
	_refresh_details_ui(vdef)
	_refresh_roster_buttons()


func get_preview_definition() -> VehicleDefinition:
	if _preview_index < 0 or _preview_index >= _definitions.size():
		return null
	return _definitions[_preview_index]


func _clear_showcase_vehicle() -> void:
	if _active_vehicle and is_instance_valid(_active_vehicle):
		if _active_vehicle.get_parent() == vehicle_mount:
			vehicle_mount.remove_child(_active_vehicle)
		_active_vehicle.queue_free()
	_active_vehicle = null
	for child in vehicle_mount.get_children():
		vehicle_mount.remove_child(child)
		child.queue_free()


func _spawn_showcase_vehicle(vdef: VehicleDefinition) -> void:
	_clear_showcase_vehicle()
	_current_preview_valid = false
	_hide_fallback()

	# 1. Validate definition and PackedScene before instantiation
	if vdef == null or not vdef.is_valid_definition() or vdef.vehicle_scene == null or not vdef.vehicle_scene.can_instantiate():
		_show_fallback("Vehicle preview unavailable: invalid or missing vehicle scene.")
		return

	# 2. Instantiate scene
	var inst := vdef.vehicle_scene.instantiate()
	# 3. Verify valid StreetVehicle instance
	if not (inst is StreetVehicle):
		if is_instance_valid(inst):
			inst.queue_free()
		_show_fallback("Vehicle preview unavailable: scene root is not StreetVehicle.")
		return

	var car := inst as StreetVehicle
	# 4. Configure showcase mode BEFORE entering SceneTree
	car.set_showcase_mode(true)
	# 5. Apply definition via public API only (never mutate .tres or call private methods)
	if not car.apply_vehicle_definition(vdef, true):
		car.queue_free()
		_show_fallback("Vehicle preview unavailable: failed to apply VehicleDefinition.")
		return

	var profile_paint := PlayerProfile.get_vehicle_paint(vdef.vehicle_id)
	if not profile_paint.is_equal_approx(vdef.default_paint_color):
		car.apply_paint_color(profile_paint)

	# 6. Add configured instance to VehicleMount
	vehicle_mount.add_child(car)
	_active_vehicle = car
	_current_preview_valid = true


func _show_fallback(msg: String) -> void:
	fallback_label.text = msg
	fallback_box.visible = true


func _hide_fallback() -> void:
	fallback_box.visible = false


func _refresh_details_ui(vdef: VehicleDefinition) -> void:
	var saved_def := PlayerProfile.get_selected_definition()
	saved_label.text = "EQUIPPED: %s" % (saved_def.display_name.to_upper() if saved_def else PlayerProfile.selected_vehicle_id.to_upper())

	manufacturer_label.text = vdef.manufacturer.to_upper()
	class_label.text = "%s CLASS" % vdef.get_class_label().to_upper()
	vehicle_name_label.text = vdef.display_name
	tagline_label.text = vdef.tagline

	var top_kmh := roundi(vdef.max_forward_speed * 3.6)
	speed_val_label.text = "%d km/h" % top_kmh
	speed_bar.value = vdef.rating_top_speed
	accel_val_label.text = "%d%%" % roundi(vdef.rating_acceleration * 100.0)
	accel_bar.value = vdef.rating_acceleration
	handling_val_label.text = "%d%%" % roundi(vdef.rating_handling * 100.0)
	handling_bar.value = vdef.rating_handling
	braking_val_label.text = "%d%%" % roundi(vdef.rating_braking * 100.0)
	braking_bar.value = vdef.rating_braking

	var is_owned := PlayerProfile.owned_vehicle_ids.has(vdef.vehicle_id)
	var is_selected := (PlayerProfile.selected_vehicle_id == vdef.vehicle_id)

	if is_owned:
		ownership_label.text = "OWNED"
		ownership_label.add_theme_color_override("font_color", Color(0.45, 0.9, 0.65, 1.0))
	else:
		ownership_label.text = "LOCKED"
		ownership_label.add_theme_color_override("font_color", Color(0.95, 0.44, 0.42, 1.0))

	if is_selected:
		selection_state_label.text = "CURRENTLY SELECTED"
		selection_state_label.add_theme_color_override("font_color", Color(0.98, 0.72, 0.26, 1.0))
	else:
		selection_state_label.text = "PREVIEW ONLY"
		selection_state_label.add_theme_color_override("font_color", Color(0.32, 0.85, 0.95, 1.0))

	if not _current_preview_valid:
		confirm_btn.text = "UNAVAILABLE"
		confirm_btn.disabled = true
	elif not is_owned:
		confirm_btn.text = "LOCKED"
		confirm_btn.disabled = true
	elif is_selected:
		confirm_btn.text = "SELECTED"
		confirm_btn.disabled = true
	else:
		confirm_btn.text = "SELECT VEHICLE"
		confirm_btn.disabled = false


func _refresh_roster_buttons() -> void:
	for i in range(_definitions.size()):
		if i >= _roster_buttons.size():
			break
		var vdef := _definitions[i]
		var btn := _roster_buttons[i]
		var is_owned := PlayerProfile.owned_vehicle_ids.has(vdef.vehicle_id)
		var is_selected := (PlayerProfile.selected_vehicle_id == vdef.vehicle_id)
		var is_preview := (i == _preview_index)

		var tag := "LOCKED"
		if is_selected:
			tag = "SELECTED"
		elif is_owned:
			tag = "PREVIEW" if is_preview else "OWNED"

		btn.text = "%s\n%s  •  %s" % [vdef.display_name, vdef.get_class_label().to_upper(), tag]
		var sb := _style_card_selected if is_selected else (_style_card_preview if is_preview else _style_card_normal)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", _style_card_preview if not is_selected else _style_card_selected)
		btn.add_theme_stylebox_override("focus", _style_card_preview if not is_selected else _style_card_selected)
		btn.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99, 1.0) if is_owned else Color(0.55, 0.62, 0.7, 0.85))


func confirm_selection() -> bool:
	var vdef := get_preview_definition()
	if vdef == null or not vdef.is_valid_definition() or not _current_preview_valid:
		notice_label.text = "Cannot equip unavailable vehicle."
		return false
	if not PlayerProfile.owned_vehicle_ids.has(vdef.vehicle_id):
		notice_label.text = "%s is locked." % vdef.display_name
		_refresh_details_ui(vdef)
		_refresh_roster_buttons()
		return false
	if not PlayerProfile.select_vehicle(vdef.vehicle_id):
		notice_label.text = "Unable to select %s." % vdef.display_name
		return false

	var saved := PlayerProfile.save_profile()
	if saved or PlayerProfile.is_automated_cli():
		notice_label.text = "Equipped %s." % vdef.display_name
	else:
		notice_label.text = "Equipped %s (profile file write failed)." % vdef.display_name

	_refresh_details_ui(vdef)
	_refresh_roster_buttons()
	vehicle_confirmed.emit(vdef.vehicle_id)
	return true


func set_back_button_text(text_str: String) -> void:
	_back_button_text_override = text_str
	if is_node_ready() and back_btn:
		back_btn.text = text_str


func orbit_by(delta_yaw: float, delta_pitch: float) -> void:
	_orbit_yaw = wrapf(_orbit_yaw + delta_yaw, -PI, PI)
	_orbit_pitch = clampf(_orbit_pitch + delta_pitch, MIN_ORBIT_PITCH, MAX_ORBIT_PITCH)
	_update_orbit_camera()


func zoom_by(delta_dist: float) -> void:
	_orbit_dist = clampf(_orbit_dist + delta_dist, MIN_ORBIT_DIST, MAX_ORBIT_DIST)
	_update_orbit_camera()


func reset_view() -> void:
	_orbit_yaw = DEFAULT_ORBIT_YAW
	_orbit_pitch = DEFAULT_ORBIT_PITCH
	_orbit_dist = DEFAULT_ORBIT_DIST
	_update_orbit_camera()


func _update_orbit_camera() -> void:
	if not showcase_camera:
		return
	var cp := cos(_orbit_pitch)
	var offset := Vector3(
		sin(_orbit_yaw) * cp,
		sin(_orbit_pitch),
		cos(_orbit_yaw) * cp
	) * _orbit_dist
	showcase_camera.look_at_from_position(ORBIT_TARGET + offset, ORBIT_TARGET, Vector3.UP)


func get_orbit_state() -> Dictionary:
	return {
		"yaw": _orbit_yaw,
		"pitch": _orbit_pitch,
		"dist": _orbit_dist,
	}


func get_active_showcase_vehicle() -> StreetVehicle:
	return _active_vehicle


static func _apply_deferred_focus(ctrl: Control) -> void:
	if is_instance_valid(ctrl) and ctrl.is_inside_tree() and ctrl.is_visible_in_tree() and ctrl.focus_mode != Control.FOCUS_NONE:
		ctrl.grab_focus()


func _queue_focus_safe(ctrl: Control) -> void:
	_apply_deferred_focus.bind(ctrl).call_deferred()
