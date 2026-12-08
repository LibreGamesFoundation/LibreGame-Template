extends "res://scenes/template/3D/menu_root.gd"
## Pause menu controller. Reuses the main menu's navigation stack (sub-menus,
## Back buttons, [code]ui_cancel[/code]) and adds Resume / Main Menu actions.
##
## Shows itself whenever [code]GamestateManager[/code] enters
## [enum GamestateManager.GameState] PAUSED and hides otherwise. Must live under
## a node with [member Node.process_mode] set to WHEN_PAUSED or ALWAYS so it
## keeps running while the tree is paused.
##
## On the top-level page, the pause action (Escape) is left unhandled so
## [code]GamestateManager[/code] resumes the game. Inside a sub-menu such as
## Settings, Escape goes back a page instead.

## Emitted when the player chooses to quit to the main menu. The owning scene
## is responsible for unloading the level and showing the main menu.
signal main_menu_requested()


func _ready() -> void:
	super._ready()
	GamestateManager.game_state_changed.connect(_on_game_state_changed)
	_set_open(GamestateManager.is_state(GamestateManager.GameState.PAUSED))

#-----------------#
# Private Methods #
#-----------------#

func _set_open(is_open : bool) -> void:
	visible = is_open
	if is_open:
		reset_to_initial()


func _on_game_state_changed(_previous_state : GamestateManager.GameState, new_state : GamestateManager.GameState) -> void:
	_set_open(new_state == GamestateManager.GameState.PAUSED)


func _on_button_pressed(button_name : String) -> void:
	match button_name:
		"ResumeButton":
			GamestateManager.change_state(GamestateManager.GameState.PLAYING)
		"MainMenuButton":
			main_menu_requested.emit()
		_:
			super._on_button_pressed(button_name)
