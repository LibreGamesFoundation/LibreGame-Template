extends Node
## Persistent shell scene. Levels are loaded into [member level_root] while the
## menu, pause, transition and debug UI layers stay alive across level changes.

@export var player_scene : PackedScene

# Game World Root Nodes
@onready var level_root : Node3D = %LevelRoot
@onready var entity_root : Node3D = %EntityRoot

# UI Root Nodes
@onready var menu_root : Control = %MenuRoot
@onready var pause_root : Control = %PauseRoot
@onready var transition_root : Control = %TransitionRoot
@onready var debug_root : Control = %DebugRoot

func _ready() -> void:
	menu_root.play_requested.connect(_on_play_requested)
	pause_root.main_menu_requested.connect(_on_main_menu_requested)
	_init_level()
	#_init_player()

#-----------------#
# Private Methods #
#-----------------#

func _init_player() -> void:
	if player_scene == null:
		push_error("Player Scene Invalid: " + str(player_scene))
		return
	
	var player_node : PlayerCharacter3D = player_scene.instantiate()
	if player_node == null:
		push_error("Could not load player scene: " + str(player_scene))
		return
	
	entity_root.add_child(player_node)

func _init_level() -> void:
	pass


func _on_play_requested(scene_path : String) -> void:
	if SceneManager.is_loading():
		return
	await SceneManager.fade_out()
	menu_root.hide()
	await SceneManager.change_scene_in(level_root, scene_path, {}, GamestateManager.GameState.PLAYING)


func _on_main_menu_requested() -> void:
	if SceneManager.is_loading():
		return
	# Leave PAUSED first so the tree is running for the fade and the level frees cleanly.
	GamestateManager.change_state(GamestateManager.GameState.MENU)
	await SceneManager.fade_out()
	_clear_children(level_root)
	_clear_children(entity_root)
	menu_root.show()
	menu_root.reset_to_initial()
	await SceneManager.fade_in()


func _clear_children(node : Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
