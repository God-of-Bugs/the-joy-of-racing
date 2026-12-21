## Typed Race Event descriptor for H4 data-driven event selection.
class_name RaceEventDefinition
extends Resource

const RaceDefScript := preload("res://game/race/race_definition.gd")

@export var event_id: String = ""
@export var display_name: String = ""
@export var subtitle: String = ""
@export var category: String = "street" # "street" or "circuit"
@export var region_id: String = "downtown"
@export_range(1, 10) var laps: int = 3
@export_range(1, 7) var ai_count: int = 3
@export_range(0, 2) var difficulty: int = 1
@export var vehicle_class_filter: String = "" # "", "street", "sport", "track"
@export var race_definition: RaceDefinition = null
@export var entry_pos: Vector3 = Vector3.ZERO
@export var description: String = ""


func is_valid() -> bool:
	return (
		not event_id.strip_edges().is_empty()
		and not display_name.strip_edges().is_empty()
		and race_definition != null
		and laps >= 1
		and ai_count >= 1
		and ai_count <= 7
	)


func build_configured_race_definition(lap_override: int = -1, ai_override: int = -1) -> RaceDefinition:
	if race_definition == null:
		return null
	var copy := race_definition.duplicate(true) as RaceDefinition
	copy.total_laps = clampi(lap_override if lap_override > 0 else laps, 1, 10)
	copy.default_ai_count = clampi(ai_override if ai_override > 0 else ai_count, 1, 7)
	copy.region_id = region_id
	copy.event_category = category
	copy.vehicle_class_filter = vehicle_class_filter
	return copy
