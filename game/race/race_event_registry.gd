## Deterministic data-driven registry of playable race events for H4.
class_name RaceEventRegistry
extends RefCounted

const RaceDefScript := preload("res://game/race/race_definition.gd")
const RaceEventDefinition := preload("res://game/race/race_event_definition.gd")
const RaceEventDefScript := RaceEventDefinition
const CircuitCatalogScript := preload("res://game/world/circuit/circuit_catalog.gd")

const DEFAULT_EVENT_ID := "street_downtown"

var _events_by_id: Dictionary = {} # String -> RaceEventDefinition
var _order: Array[String] = []


static func create_default_registry():
	var reg := new()

	# 1. Existing Downtown Formula-Style Street Circuit (preserved default!)
	var street_ev := RaceEventDefScript.new()
	street_ev.event_id = "street_downtown"
	street_ev.display_name = "Nayagarh Grand Circuit"
	street_ev.subtitle = "Downtown Formula-Style Street Race"
	street_ev.category = "street"
	street_ev.region_id = "downtown"
	street_ev.laps = 3
	street_ev.ai_count = 3
	street_ev.difficulty = 1
	street_ev.vehicle_class_filter = ""
	street_ev.race_definition = RaceDefScript.create_downtown_circuit()
	street_ev.entry_pos = Vector3(-4.5, 0.0, 24.0)
	street_ev.description = "Dense multi-lane street loop through Vikas Marg, West Bazaar, and North Hub."
	reg.register_event(street_ev)

	# 2. New Dedicated Hybrid Formula + GT Venue
	var gp_ev := RaceEventDefScript.new()
	gp_ev.event_id = "gp_international"
	gp_ev.display_name = "Nayagarh International GP"
	gp_ev.subtitle = "Hybrid Formula + GT Circuit (Pit Lane & 8-Car Grid)"
	gp_ev.category = "circuit"
	gp_ev.region_id = "circuit_nayagarh"
	gp_ev.laps = 3
	gp_ev.ai_count = 7
	gp_ev.difficulty = 1
	gp_ev.vehicle_class_filter = ""
	gp_ev.race_definition = CircuitCatalogScript.create_gp_race_definition()
	gp_ev.entry_pos = Vector3(132.0, 0.0, 384.0)
	gp_ev.description = "15m-wide clockwise Grand Prix circuit featuring heavy braking hairpins, S-bends, fast sweeper, and pit lane."
	reg.register_event(gp_ev)

	return reg


func register_event(ev: RaceEventDefinition) -> bool:
	if ev == null or not ev.is_valid():
		return false
	var eid := ev.event_id.strip_edges()
	if _events_by_id.has(eid):
		return false
	_events_by_id[eid] = ev
	_order.append(eid)
	return true


func get_event(event_id: String) -> RaceEventDefinition:
	return _events_by_id.get(event_id.strip_edges(), null) as RaceEventDefinition


func get_default_event() -> RaceEventDefinition:
	return get_event(DEFAULT_EVENT_ID)


func get_all_events() -> Array[RaceEventDefinition]:
	var out: Array[RaceEventDefinition] = []
	for eid in _order:
		var ev: RaceEventDefinition = _events_by_id[eid]
		if ev:
			out.append(ev)
	return out


func get_event_count() -> int:
	return _order.size()


func get_event_ids() -> Array[String]:
	return _order.duplicate()
