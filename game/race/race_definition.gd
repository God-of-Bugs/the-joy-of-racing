## Reusable race route & rules definition for THE JOY OF RACING.
## Encapsulates track identity, lap count, staggered grid slots, ordered checkpoints, and AI waypoints.
class_name RaceDefinition
extends Resource

@export var race_id: String = "nayagarh_downtown_circuit"
@export var race_name: String = "Vikas Marg Grand Loop"
@export var subtitle: String = "Nayagarh Downtown Circuit"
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
	def.race_name = "Vikas Marg Grand Loop"
	def.subtitle = "2-Lap Nayagarh Downtown Street Circuit"
	def.total_laps = 2
	def.countdown_seconds = 3

	# Staggered 2-car grid inside the 7.9m Vikas Marg West carriageway (x in [-8.5, -0.6]), facing South (+Z, yaw = PI)
	var player_slot := Transform3D(Basis(Vector3.UP, PI), Vector3(-6.1, 0.05, 16.0))
	var ai_slot := Transform3D(Basis(Vector3.UP, PI), Vector3(-2.9, 0.05, 12.5))
	def.start_transform = player_slot
	def.grid_slots = [player_slot, ai_slot]

	def.start_gate_pos = Vector3(-4.5, 0.0, 24.0)
	def.start_gate_yaw = 0.0
	def.start_gate_size = Vector3(8.2, 4.5, 4.2)
	def.off_route_warning_distance = 42.0

	def.checkpoints = [
		{
			"pos": Vector3(-4.5, 0.0, 64.0),
			"yaw": 0.0,
			"size": Vector3(8.5, 4.5, 4.5),
			"label": "South Intersection",
		},
		{
			"pos": Vector3(28.0, 0.0, 128.0),
			"yaw": PI * 0.5,
			"size": Vector3(11.5, 4.5, 4.5),
			"label": "South Gateway East",
		},
		{
			"pos": Vector3(64.0, 0.0, 64.0),
			"yaw": 0.0,
			"size": Vector3(10.0, 4.5, 4.5),
			"label": "East Corridor South",
		},
		{
			"pos": Vector3(64.0, 0.0, -64.0),
			"yaw": 0.0,
			"size": Vector3(10.0, 4.5, 4.5),
			"label": "East Corridor North",
		},
		{
			"pos": Vector3(28.0, 0.0, -128.0),
			"yaw": PI * 0.5,
			"size": Vector3(11.5, 4.5, 4.5),
			"label": "North Hub Plaza",
		},
		{
			"pos": Vector3(-4.5, 0.0, -64.0),
			"yaw": 0.0,
			"size": Vector3(8.5, 4.5, 4.5),
			"label": "North Intersection",
		},
	]

	# Closed-loop road centerline & smoothed corner-apex waypoints (all on paved asphalt)
	def.ai_waypoints = [
		{"pos": Vector3(-4.5, 0.0, 24.0), "speed": 20.0},
		{"pos": Vector3(-4.5, 0.0, 64.0), "speed": 20.0},
		{"pos": Vector3(-4.5, 0.0, 102.0), "speed": 12.0},
		# Corner 1: Vikas Marg South -> South Gateway East (median ends at z = 116.5)
		{"pos": Vector3(-3.5, 0.0, 118.0), "speed": 9.2},
		{"pos": Vector3(0.5, 0.0, 125.5), "speed": 9.2},
		{"pos": Vector3(9.5, 0.0, 128.0), "speed": 14.5},
		{"pos": Vector3(28.0, 0.0, 128.0), "speed": 18.0},
		{"pos": Vector3(48.0, 0.0, 128.0), "speed": 12.0},
		# Corner 2: South Gateway East -> East Avenue North (x = 64.5 avoids west-gutter props)
		{"pos": Vector3(57.5, 0.0, 127.0), "speed": 9.2},
		{"pos": Vector3(63.2, 0.0, 122.0), "speed": 9.2},
		{"pos": Vector3(64.5, 0.0, 112.0), "speed": 16.0},
		{"pos": Vector3(64.5, 0.0, 64.0), "speed": 20.5},
		{"pos": Vector3(64.5, 0.0, 0.0), "speed": 20.5},
		{"pos": Vector3(64.5, 0.0, -64.0), "speed": 20.5},
		{"pos": Vector3(64.5, 0.0, -104.0), "speed": 12.0},
		# Corner 3: East Avenue North -> North Hub West
		{"pos": Vector3(63.5, 0.0, -120.0), "speed": 9.2},
		{"pos": Vector3(58.5, 0.0, -126.8), "speed": 9.2},
		{"pos": Vector3(48.0, 0.0, -128.0), "speed": 15.5},
		{"pos": Vector3(28.0, 0.0, -128.0), "speed": 18.0},
		{"pos": Vector3(9.0, 0.0, -128.0), "speed": 12.0},
		# Corner 4: North Hub West -> Vikas Marg South (median starts at z = -116.5)
		{"pos": Vector3(0.0, 0.0, -126.5), "speed": 9.2},
		{"pos": Vector3(-4.2, 0.0, -119.0), "speed": 9.2},
		{"pos": Vector3(-4.5, 0.0, -106.0), "speed": 16.5},
		{"pos": Vector3(-4.5, 0.0, -64.0), "speed": 20.5},
		{"pos": Vector3(-4.5, 0.0, -18.0), "speed": 20.5},
		{"pos": Vector3(-4.5, 0.0, 8.0), "speed": 20.5},
	]
	return def
