class_name ActionStateMachine
extends StateMachine
## State machine for actions such as equipping and attacking.
##
## Collects the entity's components once so every [ActionState] can reach them.

@export_group("Animation")
@export var animation_player : AnimationPlayer
