class_name GameOverScreen
extends Control
## Death screen. Appears (with a fade) whenever [code]GamestateManager[/code]
## enters GAME_OVER and hides again when the state changes.
##
## Respawn and Main Menu are only requested via signals; the owning scene
## decides what they do (Main reloads the current level / returns to the menu).
## Quit is handled here.

signal respawn_requested()
signal main_menu_requested()

@export var fade_duration : float = 0.6
@export var respawn_button : Button
@export var main_menu_button : Button
@export var quit_button : Button
@export var content : Control

var _tween : Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	respawn_button.pressed.connect(func() -> void: respawn_requested.emit())
	main_menu_button.pressed.connect(func() -> void: main_menu_requested.emit())
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	GamestateManager.game_state_changed.connect(_on_game_state_changed)
	hide()


func _on_game_state_changed(_previous : GamestateManager.GameState, new_state : GamestateManager.GameState) -> void:
	if new_state == GamestateManager.GameState.GAME_OVER:
		_open()
	elif visible:
		hide()


func _open() -> void:
	show()
	modulate.a = 0.0
	content.modulate.a = 0.0
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, ^"modulate:a", 1.0, fade_duration)
	_tween.tween_property(content, ^"modulate:a", 1.0, fade_duration * 0.6)
	respawn_button.grab_focus()
