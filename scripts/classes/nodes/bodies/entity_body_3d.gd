class_name EntityBody3D
extends CharacterBody3D

@export_group("Resources")
@export var health_resource : ResourceNode
@export var stamina_resource : ResourceNode

@export_group("State Machine")
@export var movement_state_machine : MovementStateMachine

@export_category("Debug")
@export var debug : bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
