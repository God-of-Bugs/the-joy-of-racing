## Typed AI driver personality, skill, and vehicle assignment Resource for H4 multi-AI racing.
class_name AIDriverProfile
extends Resource

enum Personality { BALANCED, AGGRESSIVE, DEFENSIVE, TECHNICAL }

@export var driver_id: String = "rival_1"
@export var display_name: String = "Rival Racer"
@export var vehicle_id: String = "vikas_street_sedan"
@export var livery_color: Color = Color(0.86, 0.22, 0.14, 1.0)
@export var difficulty: int = 1 # Matches RaceAIController.Difficulty (0=EASY, 1=MEDIUM, 2=HARD)
@export var personality: Personality = Personality.BALANCED

@export_group("Tuning (No Rubber-Banding)")
@export_range(0.75, 1.08, 0.01) var pace_scale: float = 0.96
@export_range(0.80, 1.15, 0.01) var braking_aggression: float = 1.00
@export_range(0.80, 1.10, 0.01) var corner_speed_scale: float = 1.00
@export_range(0.0, 1.5, 0.05) var overtake_eagerness: float = 1.00
@export_range(0.0, 1.0, 0.05) var defensive_strength: float = 0.35
@export_range(-0.6, 0.6, 0.05) var corner_apex_bias: float = 0.0
@export_range(0.0, 0.08, 0.005) var consistency_jitter: float = 0.015


func get_personality_label() -> String:
	match personality:
		Personality.AGGRESSIVE: return "Aggressive"
		Personality.DEFENSIVE: return "Defensive"
		Personality.TECHNICAL: return "Technical"
		_: return "Balanced"


static func create_default_roster(count: int = 7, preferred_vehicle_id: String = "vikas_street_sedan", base_difficulty: int = 1) -> Array[AIDriverProfile]:
	var specs: Array[Dictionary] = [
		{"id": "rival_arjun", "name": "A. Deshmukh", "pers": Personality.AGGRESSIVE, "col": Color(0.88, 0.22, 0.16, 1.0), "pace": 1.00, "brake": 1.08, "corner": 1.01, "over": 1.35, "def": 0.30, "bias": -0.15, "jit": 0.020},
		{"id": "rival_meera", "name": "M. Kulkarni", "pers": Personality.TECHNICAL, "col": Color(0.16, 0.56, 0.92, 1.0), "pace": 0.98, "brake": 1.02, "corner": 1.03, "over": 0.95, "def": 0.45, "bias": 0.00, "jit": 0.005},
		{"id": "rival_vikram", "name": "V. Nair", "pers": Personality.DEFENSIVE, "col": Color(0.95, 0.68, 0.14, 1.0), "pace": 0.95, "brake": 0.96, "corner": 0.98, "over": 0.80, "def": 0.85, "bias": 0.18, "jit": 0.012},
		{"id": "rival_priya", "name": "P. Chatterjee", "pers": Personality.BALANCED, "col": Color(0.18, 0.78, 0.52, 1.0), "pace": 0.96, "brake": 1.00, "corner": 1.00, "over": 1.05, "def": 0.40, "bias": -0.08, "jit": 0.015},
		{"id": "rival_kabir", "name": "K. Rathore", "pers": Personality.AGGRESSIVE, "col": Color(0.72, 0.26, 0.88, 1.0), "pace": 0.94, "brake": 1.05, "corner": 0.97, "over": 1.25, "def": 0.25, "bias": 0.12, "jit": 0.028},
		{"id": "rival_ananya", "name": "A. Subramanian", "pers": Personality.TECHNICAL, "col": Color(0.94, 0.42, 0.18, 1.0), "pace": 0.92, "brake": 0.98, "corner": 1.01, "over": 0.90, "def": 0.50, "bias": 0.05, "jit": 0.008},
		{"id": "rival_rohan", "name": "R. Malhotra", "pers": Personality.DEFENSIVE, "col": Color(0.86, 0.88, 0.92, 1.0), "pace": 0.90, "brake": 0.94, "corner": 0.96, "over": 0.72, "def": 0.78, "bias": -0.10, "jit": 0.018},
	]
	var clamped_n := clampi(count, 1, specs.size())
	var out: Array[AIDriverProfile] = []
	for i in range(clamped_n):
		var sp: Dictionary = specs[i]
		var p := new()
		p.driver_id = String(sp["id"])
		p.display_name = String(sp["name"])
		p.vehicle_id = preferred_vehicle_id
		p.livery_color = sp["col"] as Color
		p.difficulty = clampi(base_difficulty, 0, 2)
		p.personality = sp["pers"] as Personality
		p.pace_scale = float(sp["pace"])
		p.braking_aggression = float(sp["brake"])
		p.corner_speed_scale = float(sp["corner"])
		p.overtake_eagerness = float(sp["over"])
		p.defensive_strength = float(sp["def"])
		p.corner_apex_bias = float(sp["bias"])
		p.consistency_jitter = float(sp["jit"])
		out.append(p)
	return out
