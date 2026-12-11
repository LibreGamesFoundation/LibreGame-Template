class_name PlayerHUD
extends Control
## In-game HUD for an [EntityBody3D]: health and stamina bars, a red damage
## flash / low-health vignette, the crosshair and the interaction prompt.
##
## The prompt shows the key currently bound to the interact action (e.g.
## "[E] Open", or "[X / Square] Open" after using a controller) and updates
## when the player rebinds it or switches device.

## Entity whose health/stamina are shown. Defaults to the first node in the
## "player" group.
@export var entity : EntityBody3D
## Source of the interaction prompt. Defaults to the entity's
## "InteractionComponent3D" child.
@export var interaction_component : InteractionComponent3D

@export_group("Stamina Bar")
## Hide the stamina bar after it has been full for this many seconds. 0 = always show.
@export var stamina_hide_delay : float = 2.0

@export_group("Damage Feedback")
## Peak opacity of the red flash when taking damage.
@export_range(0.0, 1.0, 0.05) var damage_flash_strength : float = 0.45
## Health fraction below which the screen edges pulse red.
@export_range(0.0, 1.0, 0.05) var low_health_threshold : float = 0.25

@export_group("References")
## Holds both bars; faded out on death.
@export var bars_container : Control
@export var crosshair : Control
@export var health_row : Control
@export var health_bar : ProgressBar
@export var health_label : Label
@export var stamina_bar : ProgressBar
@export var stamina_label : Label
@export var stamina_row : Control
@export var prompt_label : Label
@export var damage_overlay : ColorRect

var _stamina_full_time : float = 0.0
var _flash_amount : float = 0.0
var _low_health_time : float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.hide()
	_set_damage_overlay(0.0)
	SettingsManager.keybind_changed.connect(func(_a : StringName, _e : Array[InputEvent]) -> void: _refresh_prompt())
	GamestateManager.game_state_changed.connect(_on_game_state_changed)
	if entity == null:
		# The player may be added after the HUD; bind on the next frame.
		_bind_deferred.call_deferred()
	else:
		_bind(entity)


func _input(event : InputEvent) -> void:
	if InputPrompt.track_device(event):
		_refresh_prompt()


func _process(delta : float) -> void:
	_update_stamina_visibility(delta)
	_update_damage_overlay(delta)

#-----------------#
# Private Methods #
#-----------------#

func _bind_deferred() -> void:
	var player : EntityBody3D = get_tree().get_first_node_in_group(&"player") as EntityBody3D
	if player != null:
		_bind(player)


func _bind(new_entity : EntityBody3D) -> void:
	entity = new_entity

	if entity.health_resource != null:
		entity.health_resource.current_resource_quantity_changed.connect(_on_health_changed)
		entity.health_resource.max_resource_quantity_changed.connect(func(_o : float, _n : float) -> void: _sync_bar(health_bar, health_label, entity.health_resource))
		_sync_bar(health_bar, health_label, entity.health_resource)
	else:
		health_row.hide()

	if entity.stamina_resource != null:
		entity.stamina_resource.current_resource_quantity_changed.connect(_on_stamina_changed)
		_sync_bar(stamina_bar, stamina_label, entity.stamina_resource)
	else:
		stamina_row.hide()

	entity.died.connect(_on_entity_died)
	entity.revived.connect(func() -> void: _fade_hud(true))

	if interaction_component == null:
		interaction_component = entity.get_node_or_null(^"InteractionComponent3D") as InteractionComponent3D
	if interaction_component != null:
		interaction_component.focus_changed.connect(_on_focus_changed)
		_on_focus_changed(null, interaction_component.current_target)


func _sync_bar(bar : ProgressBar, label : Label, resource : ResourceNode) -> void:
	bar.max_value = resource.max_resource_quantity
	bar.value = resource.current_resource_quantity
	label.text = "%d / %d" % [ceili(resource.current_resource_quantity), roundi(resource.max_resource_quantity)]


func _on_health_changed(old_quantity : float, new_quantity : float) -> void:
	_sync_bar(health_bar, health_label, entity.health_resource)
	if new_quantity < old_quantity:
		# Bigger hits flash harder.
		var fraction_lost : float = (old_quantity - new_quantity) / maxf(entity.health_resource.max_resource_quantity, 1.0)
		_flash_amount = clampf(0.35 + fraction_lost * 3.0, 0.35, 1.0)


func _on_stamina_changed(_old_quantity : float, _new_quantity : float) -> void:
	_sync_bar(stamina_bar, stamina_label, entity.stamina_resource)


func _update_stamina_visibility(delta : float) -> void:
	if entity == null or entity.stamina_resource == null or stamina_hide_delay <= 0.0:
		return
	var is_full : bool = entity.stamina_resource.get_percentage() >= 0.999
	_stamina_full_time = _stamina_full_time + delta if is_full else 0.0
	var target_alpha : float = 0.0 if _stamina_full_time > stamina_hide_delay else 1.0
	stamina_row.modulate.a = move_toward(stamina_row.modulate.a, target_alpha, delta * 4.0)


func _update_damage_overlay(delta : float) -> void:
	_flash_amount = move_toward(_flash_amount, 0.0, delta * 1.5)
	var low_health : float = 0.0
	if entity != null and entity.health_resource != null and not entity.is_dead:
		var pct : float = entity.health_resource.get_percentage()
		if pct < low_health_threshold:
			_low_health_time += delta
			# Pulse harder the closer to zero.
			var severity : float = 1.0 - pct / maxf(low_health_threshold, 0.001)
			low_health = (0.25 + 0.15 * sin(_low_health_time * 4.0)) * (0.5 + 0.5 * severity)
	_set_damage_overlay(maxf(_flash_amount * damage_flash_strength, low_health))


func _set_damage_overlay(amount : float) -> void:
	var overlay_material : ShaderMaterial = damage_overlay.material as ShaderMaterial
	if overlay_material != null:
		overlay_material.set_shader_parameter(&"intensity", amount)
	damage_overlay.visible = amount > 0.001


# --- Interaction prompt ---

func _on_focus_changed(old_target : InteractionArea3D, new_target : InteractionArea3D) -> void:
	if old_target != null and old_target.prompt_changed.is_connected(_on_prompt_changed):
		old_target.prompt_changed.disconnect(_on_prompt_changed)
	if new_target != null and not new_target.prompt_changed.is_connected(_on_prompt_changed):
		new_target.prompt_changed.connect(_on_prompt_changed)
	_refresh_prompt()


func _on_prompt_changed(_new_prompt : String) -> void:
	_refresh_prompt()


func _refresh_prompt() -> void:
	var target : InteractionArea3D = interaction_component.current_target if interaction_component != null else null
	if target == null or (entity != null and entity.is_dead):
		prompt_label.hide()
		return
	if target.interaction_enabled:
		prompt_label.text = InputPrompt.format(interaction_component.interact_action, target.interact_prompt)
	else:
		# Used up / disabled: show the text without a key so it doesn't look usable.
		prompt_label.text = target.interact_prompt
	prompt_label.visible = not prompt_label.text.is_empty()


# --- Visibility ---

func _on_entity_died() -> void:
	prompt_label.hide()
	_fade_hud(false)


func _on_game_state_changed(_previous : GamestateManager.GameState, new_state : GamestateManager.GameState) -> void:
	# Keep the HUD out of the way of full-screen menus.
	visible = new_state != GamestateManager.GameState.GAME_OVER


func _fade_hud(fade_in : bool) -> void:
	var tween : Tween = create_tween().set_parallel()
	for child : Control in [bars_container, crosshair]:
		tween.tween_property(child, ^"modulate:a", 1.0 if fade_in else 0.0, 0.4)
