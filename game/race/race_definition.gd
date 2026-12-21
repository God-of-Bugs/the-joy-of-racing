## Reusable race route & rules definition for THE JOY OF RACING.
## Encapsulates track identity, lap count, staggered grid slots, ordered checkpoints, and AI waypoints.
class_name RaceDefinition
extends Resource

@export var race_id: String = "nayagarh_downtown_circuit"
@export var race_name: String = "Vikas Marg Grand Loop"
@export var subtitle: String = "Nayagarh Downtown Circuit"
@export var region_id: String = "downtown"
@export_range(1, 10) var total_laps: int = 2
@export_range(1, 5) var countdown_seconds: int = 3
@export var start_transform: Transform3D = Transform3D(Basis(Vector3.UP, PI), Vector3(-6.1, 0.05, 16.0))
## Staggered multi-car start grid slots (Slot 0 = Player, Slot 1+ = AI rivals).
@export var grid_slots: Array[Transform3D] = []
@export var start_gate_pos: Vector3 = Vector3(-4.5, 0.0, 24.0)
@export var start_gate_yaw: float = 0.0
@export var start_gate_size: Vector3 = Vector3(8.2, 4.5, 4.0)
@export var off_route_warning_distance: float = 42.0
@export var start_retrigger_cooldown: float = 2.5

@export_group("H4 Event & Circuit Metadata")
@export var event_category: String = "street" # "street" or "circuit"
@export var is_clockwise: bool = true
@export_range(1, 7) var default_ai_count: int = 1
@export var vehicle_class_filter: String = "" # "", "street", "sport", "track"
@export var track_half_width: float = 4.2
@export var dnf_timeout_sec: float = 0.0 # 0 = no auto-DNF while racing
@export var post_player_finish_grace_sec: float = 18.0
@export var corner_board_placements: Array[Dictionary] = []
@export var road_arrow_samples: Array[Dictionary] = []

@export_group("Pit Lane (Foundation Ready)")
@export var pit_enabled: bool = false
@export var pit_speed_limit_mps: float = 16.7
@export var pit_entry_pos: Vector3 = Vector3.ZERO
@export var pit_exit_pos: Vector3 = Vector3.ZERO
@export var pit_box_positions: Array[Transform3D] = []
@export var pit_lane_waypoints: Array[Vector3] = []

## Ordered array of checkpoint Dictionaries:
## { "pos": Vector3, "yaw": float, "size": Vector3, "label": String }
@export var checkpoints: Array[Dictionary] = []

## Closed-loop road waypoints for AI navigation:
## { "pos": Vector3, "speed": float }
@export var ai_waypoints: Array[Dictionary] = []


func get_grid_slot(slot_idx: int) -> Transform3D:
	if slot_idx >= 0 and slot_idx < grid_slots.size():
		return grid_slots[slot_idx]
	return start_transform


static func create_downtown_circuit() -> RaceDefinition:
	var def := RaceDefinition.new()
	def.race_id = "nayagarh_downtown_circuit"
	def.race_name = "Nayagarh Grand Circuit"
	def.subtitle = "3-Lap Formula-Style Street Circuit"
	def.total_laps = 3
	def.countdown_seconds = 3

	# Staggered 2-car grid inside the 7.9m Vikas Marg West carriageway (x in [-8.5, -0.6]), facing South (+Z, yaw = PI)
	var player_slot := Transform3D(Basis(Vector3.UP, PI), Vector3(-6.1, 0.05, 16.0))
	var ai_slot := Transform3D(Basis(Vector3.UP, PI), Vector3(-2.9, 0.05, 12.5))
	def.start_transform = player_slot
	def.grid_slots = [player_slot, ai_slot]

	def.start_gate_pos = Vector3(-4.5, 0.0, 24.0)
	def.start_gate_yaw = 0.0
	def.start_gate_size = Vector3(8.5, 4.5, 4.2)
	def.off_route_warning_distance = 44.0
	def.event_category = "street"
	def.is_clockwise = true
	def.default_ai_count = 3
	def.track_half_width = 3.9

	def.checkpoints = [
		{
			"pos": Vector3(-4.5, 0.0, 64.0),
			"yaw": 0.0,
			"size": Vector3(8.5, 4.5, 4.5),
			"label": "Vikas South Straight",
		},
		{
			"pos": Vector3(-34.0, 0.0, 128.0),
			"yaw": PI * 0.5,
			"size": Vector3(11.5, 4.5, 4.5),
			"label": "South Gateway West",
		},
		{
			"pos": Vector3(-65.0, 0.0, 64.0),
			"yaw": 0.0,
			"size": Vector3(10.0, 4.5, 4.5),
			"label": "West Corridor South",
		},
		{
			"pos": Vector3(-65.0, 0.0, -64.0),
			"yaw": 0.0,
			"size": Vector3(10.0, 4.5, 4.5),
			"label": "West Corridor North",
		},
		{
			"pos": Vector3(0.0, 0.0, -128.0),
			"yaw": PI * 0.5,
			"size": Vector3(11.5, 4.5, 4.5),
			"label": "North Hub Boulevard",
		},
		{
			"pos": Vector3(64.5, 0.0, -92.0),
			"yaw": 0.0,
			"size": Vector3(10.0, 4.5, 4.5),
			"label": "East Chicane Entry",
		},
		{
			"pos": Vector3(28.0, 0.0, -64.0),
			"yaw": PI * 0.5,
			"size": Vector3(11.5, 4.5, 4.5),
			"label": "North Cross Chicane",
		},
		{
			"pos": Vector3(-4.5, 0.0, -24.0),
			"yaw": 0.0,
			"size": Vector3(8.5, 4.5, 4.5),
			"label": "Vikas Final Sprint",
		},
	]

	# Closed-loop Formula-style street circuit (~771m/lap) with smooth wide apex arcs
	def.ai_waypoints = [
		{"pos": Vector3(-4.5, 0.0, 24.0), "speed": 26.5},
		{"pos": Vector3(-4.5, 0.0, 64.0), "speed": 26.5},
		{"pos": Vector3(-4.5, 0.0, 98.0), "speed": 21.0},
		{"pos": Vector3(-4.5, 0.0, 114.0), "speed": 15.0},
		# Turn 1 Right: Vikas Marg South -> South Gateway West (road corridor z in [122, 134])
		{"pos": Vector3(-5.0, 0.0, 123.5), "speed": 12.8},
		{"pos": Vector3(-10.5, 0.0, 127.5), "speed": 12.8},
		{"pos": Vector3(-20.0, 0.0, 128.0), "speed": 20.5},
		{"pos": Vector3(-34.0, 0.0, 128.0), "speed": 25.0},
		{"pos": Vector3(-50.0, 0.0, 128.0), "speed": 18.0},
		# Turn 2 Right: South Gateway West -> West Ave North (x = -65.0)
		{"pos": Vector3(-58.5, 0.0, 127.0), "speed": 13.5},
		{"pos": Vector3(-64.0, 0.0, 122.0), "speed": 13.5},
		{"pos": Vector3(-65.0, 0.0, 111.0), "speed": 21.0},
		{"pos": Vector3(-65.0, 0.0, 64.0), "speed": 26.5},
		{"pos": Vector3(-65.0, 0.0, 0.0), "speed": 26.5},
		{"pos": Vector3(-65.0, 0.0, -64.0), "speed": 26.5},
		{"pos": Vector3(-65.0, 0.0, -102.0), "speed": 21.0},
		# Turn 3 Right: West Ave North -> North Hub East
		{"pos": Vector3(-64.2, 0.0, -117.5), "speed": 13.5},
		{"pos": Vector3(-59.5, 0.0, -125.5), "speed": 13.5},
		{"pos": Vector3(-48.0, 0.0, -128.0), "speed": 21.0},
		{"pos": Vector3(-24.0, 0.0, -128.0), "speed": 26.5},
		{"pos": Vector3(0.0, 0.0, -128.0), "speed": 26.5},
		{"pos": Vector3(28.0, 0.0, -128.0), "speed": 26.5},
		{"pos": Vector3(48.0, 0.0, -128.0), "speed": 19.0},
		# Turn 4 Right: North Hub East -> East Ave South
		{"pos": Vector3(58.0, 0.0, -126.8), "speed": 13.5},
		{"pos": Vector3(63.5, 0.0, -121.0), "speed": 13.5},
		{"pos": Vector3(64.5, 0.0, -110.0), "speed": 19.5},
		{"pos": Vector3(64.5, 0.0, -92.0), "speed": 19.5},
		{"pos": Vector3(64.5, 0.0, -77.0), "speed": 15.0},
		# Turn 5 Right: East Ave -> North Cross Chicane West
		{"pos": Vector3(63.0, 0.0, -69.5), "speed": 12.5},
		{"pos": Vector3(57.5, 0.0, -64.5), "speed": 12.5},
		{"pos": Vector3(46.0, 0.0, -64.0), "speed": 21.0},
		{"pos": Vector3(28.0, 0.0, -64.0), "speed": 23.0},
		{"pos": Vector3(10.0, 0.0, -64.0), "speed": 16.5},
		# Turn 6 Left (S-bend): North Cross Chicane -> Vikas Marg South (median gap z in [-75.5, -52.5])
		{"pos": Vector3(-0.5, 0.0, -63.0), "speed": 12.8},
		{"pos": Vector3(-4.2, 0.0, -56.0), "speed": 13.5},
		{"pos": Vector3(-4.5, 0.0, -42.0), "speed": 21.5},
		{"pos": Vector3(-4.5, 0.0, -24.0), "speed": 26.5},
		{"pos": Vector3(-4.5, 0.0, 0.0), "speed": 26.5},
	]

	return def
