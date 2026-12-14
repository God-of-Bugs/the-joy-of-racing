## Reusable vehicle specification Resource for THE JOY OF RACING.
## Stores identity, class, scene reference, baseline physics parameters matching StreetVehicle,
## normalized UI ratings, and future progression metadata. Treat shared instances as read-only at runtime.
class_name VehicleDefinition
extends Resource

enum VehicleClass { STREET, SPORT, TRACK }

@export_group("Identity")
@export var vehicle_id: String = ""
@export var display_name: String = ""
@export var manufacturer: String = "Nayagarh Motors"
@export var tagline: String = ""
@export var vehicle_class: VehicleClass = VehicleClass.STREET
@export var vehicle_scene: PackedScene = null
@export var default_paint_color: Color = Color(0.11, 0.13, 0.16, 1.0)

@export_group("Physics Specification")
@export var max_forward_speed: float = 26.5
@export var max_reverse_speed: float = 8.0
@export var accel_rate: float = 16.0
@export var reverse_accel_rate: float = 9.0
@export var brake_rate: float = 28.0
@export var handbrake_rate: float = 31.0
@export var coast_drag: float = 2.1
@export var max_steer_rad: float = 0.44
@export var steer_speed: float = 6.2
@export var steer_return_speed: float = 10.0
@export var turn_response: float = 1.88
@export var high_speed_turn_response: float = 0.86
@export var yaw_damping: float = 12.0
@export var handbrake_turn_boost: float = 1.18
@export var lateral_grip: float = 18.5
@export var handbrake_lateral_grip: float = 9.2
@export var reverse_engage_delay: float = 0.25
@export var max_exit_speed: float = 1.6

@export_group("UI Ratings")
@export_range(0.0, 1.0, 0.01) var rating_top_speed: float = 0.65
@export_range(0.0, 1.0, 0.01) var rating_acceleration: float = 0.62
@export_range(0.0, 1.0, 0.01) var rating_handling: float = 0.68
@export_range(0.0, 1.0, 0.01) var rating_braking: float = 0.70

@export_group("Catalog Metadata")
@export var price_credits: int = 0
@export var unlocked_by_default: bool = true


func validate() -> Dictionary:
	var errors: Array[String] = []
	if vehicle_id.strip_edges().is_empty():
		errors.append("Missing required vehicle_id.")
	if display_name.strip_edges().is_empty():
		errors.append("Missing required display_name.")
	if vehicle_scene == null:
		errors.append("Missing required vehicle_scene.")
	if max_forward_speed <= 0.0 or accel_rate <= 0.0 or brake_rate <= 0.0 or lateral_grip <= 0.0:
		errors.append("Physics parameters must remain positive.")
	if rating_top_speed < 0.0 or rating_top_speed > 1.0 \
		or rating_acceleration < 0.0 or rating_acceleration > 1.0 \
		or rating_handling < 0.0 or rating_handling > 1.0 \
		or rating_braking < 0.0 or rating_braking > 1.0:
		errors.append("UI ratings must stay within 0.0..1.0.")
	return {
		"valid": errors.is_empty(),
		"errors": errors,
	}


func is_valid_definition() -> bool:
	return bool(validate()["valid"])


func get_class_label() -> String:
	match vehicle_class:
		VehicleClass.STREET:
			return "Street"
		VehicleClass.SPORT:
			return "Sport"
		VehicleClass.TRACK:
			return "Track"
	return "Street"
