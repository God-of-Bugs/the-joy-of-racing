class_name Interactable
extends Area3D

signal interacted(by: Node)

@export var prompt_text := "Inspect"
@export_multiline var inspect_text := "Kuch khaas nahi mila."
@export var show_narrative_feedback: bool = true


func _ready() -> void:
	collision_layer = 2   # interactables layer 2 pe
	collision_mask = 0


func interact(by: Node) -> void:
	interacted.emit(by)
	# If this is a generic inspectable prop without custom interaction handlers,
	# present legitimate player-facing feedback via the HUD dialogue box.
	if interacted.get_connections().is_empty():
		if by and by.has_method("play_interaction_anim"):
			by.play_interaction_anim("inspect")
	if show_narrative_feedback and not inspect_text.is_empty():
		if interacted.get_connections().is_empty():
			_show_player_feedback()


func _show_player_feedback() -> void:
	if not is_inside_tree():
		return
	var root := get_tree().root
	if not root:
		return
	var dbox = root.find_child("DialogueBox", true, false)
	if dbox and dbox.has_method("show_transient_line"):
		dbox.show_transient_line("AARAV", "\"" + inspect_text + "\"", Color(0.85, 0.88, 0.95), 2.5)
