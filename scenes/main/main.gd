extends Node
## Persistent shell scene. Levels are loaded into [member level_root] while the
## menu, pause, transition and debug UI layers stay alive across level changes.

@export var player_scene : PackedScene
@export var is_game_3d : bool = true

## Scene path of the level currently loaded, used by Respawn.
var _current_level_path : String = ""

func _ready() -> void:
	Ref.menu_root = %MenuRoot
	Ref.pause_root = %PauseRoot
	Ref.transition_root = %TransitionRoot
	Ref.debug_root = %DebugRoot
	
	Ref.level_root_2d = $World2D/LevelRoot
	Ref.entity_root_2d = $World2D/EntityRoot
	
	Ref.level_root_3d = $World3D/LevelRoot
	Ref.entity_root_3d = $World3D/EntityRoot
	
	Ref.menu_root.play_requested.connect(_on_play_requested)
	Ref.pause_root.main_menu_requested.connect(_on_main_menu_requested)
	%GameOverScreen.respawn_requested.connect(_on_respawn_requested)
	%GameOverScreen.main_menu_requested.connect(_on_main_menu_requested)
	_init_level()
	#_init_player()

#-----------------#
# Private Methods #
#-----------------#

func _init_player() -> void:
	pass

func _init_level() -> void:
	pass


func _on_play_requested(scene_path : String) -> void:
	if SceneManager.is_loading():
		return
	await SceneManager.fade_out()
	Ref.menu_root.hide()
	await _load_level(scene_path)


## Reloads the current level from scratch (fresh player, enemies, pickups).
## Swap this for checkpoint logic if your game needs it.
func _on_respawn_requested() -> void:
	if SceneManager.is_loading() or _current_level_path.is_empty():
		return
	await SceneManager.fade_out()
	%GameOverScreen.hide()
	_clear_children(Ref.entity_root_2d)
	_clear_children(Ref.entity_root_3d)
	await _load_level(_current_level_path)


func _load_level(scene_path : String) -> void:
	_current_level_path = scene_path
	var level_root : Node = Ref.level_root_2d
	if is_game_3d:
		level_root = Ref.level_root_3d
	await SceneManager.change_scene_in(level_root, scene_path, {}, GamestateManager.GameState.PLAYING)


func _on_main_menu_requested() -> void:
	if SceneManager.is_loading():
		return
	# Leave PAUSED first so the tree is running for the fade and the level frees cleanly.
	GamestateManager.change_state(GamestateManager.GameState.MENU)
	await SceneManager.fade_out()
	_clear_children(Ref.level_root_2d)
	_clear_children(Ref.level_root_3d)
	_clear_children(Ref.entity_root_2d)
	_clear_children(Ref.entity_root_3d)
	Ref.menu_root.show()
	Ref.menu_root.reset_to_initial()
	await SceneManager.fade_in()


func _clear_children(node : Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
