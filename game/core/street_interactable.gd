## Decoupled Area3D interactable contract for THE JOY OF RACING.
## Preserves interaction signals, prompt text, and collision layer contract
## without Detective-specific DialogueBox or narrative dependencies.
class_name StreetInteractable
extends Area3D

signal interacted(by: Node)

@export var prompt_text: String = "Interact"
@export var interaction_anim_kind: String = "inspect"


func _ready() -> void:
	collision_layer = 2  # Interactables live on physics layer 2
	collision_mask = 0


func interact(by: Node) -> void:
	interacted.emit(by)
	if interacted.get_connections().is_empty():
		if by and by.has_method("play_interaction_anim"):
			by.play_interaction_anim(interaction_anim_kind)
