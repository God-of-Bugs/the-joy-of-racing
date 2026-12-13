## Reusable race route & rules definition for THE JOY OF RACING.
## Encapsulates track identity, lap count, start grid transform, ordered checkpoints, and route bounds.
class_name RaceDefinition
extends Resource

@export var race_id: String = "nayagarh_downtown_circuit"
@export var race_name: String = "Vikas Marg Grand Loop"
@export var subtitle: String = "Nayagarh Downtown Circuit"
@export_range(1, 10) var total_laps: int = 2
@export_range(1, 5) var countdown_seconds: int = 3
@export var start_transform: Transform3D = Transform3D(Basis(Vector3.UP, PI), Vector3(-4.5, 0.05, 16.0))
@export var start_gate_pos: Vector3 = Vector3(-4.5, 0.0, 24.0)
@export var start_gate_yaw: float = 0.0
@export var start_gate_size: Vector3 = Vector3(8.2, 4.5, 4.0)
@export var off_route_warning_distance: float = 42.0
@export var start_retrigger_cooldown: float = 2.5

## Ordered array of checkpoint Dictionaries:
## { "pos": Vector3, "yaw": float, "size": Vector3, "label": String }
@export var checkpoints: Array[Dictionary] = []


static func create_downtown_circuit() -> RaceDefinition:
	var def := RaceDefinition.new()
	def.race_id = "nayagarh_downtown_circuit"
	def.race_name = "Vikas Marg Grand Loop"
	def.subtitle = "2-Lap Nayagarh Downtown Street Circuit"
	def.total_laps = 2
	def.countdown_seconds = 3
	# Positioned on Vikas Marg West carriageway (-X), facing South (+Z, yaw = PI) toward Start Gate at z = +24
	def.start_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-4.5, 0.05, 16.0))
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
	return def
