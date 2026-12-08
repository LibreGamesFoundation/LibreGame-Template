extends VBoxContainer
## Settings panel UI: reads/writes audio, video, and control settings through
## SettingsManager. Owns its own controls entirely; only communicates upward
## via [signal back_requested] so MainMenu can pop the navigation stack.

signal back_requested()

@export_category("Audio References")
## Container that receives one row per audio bus. Rebuilt whenever the bus
## layout changes.
@export var audio_list : VBoxContainer
## Scene for one audio bus row. Must have a script exposing
## [code]setup(bus_name : StringName, linear_volume : float)[/code],
## [code]set_volume(linear_volume : float)[/code], a [code]bus_name[/code]
## property and a [code]volume_changed(bus_name, linear_volume)[/code] signal.
@export var audio_row_scene : PackedScene

@export_category("Video References")
@export var window_mode_option : OptionButton
@export var vsync_checkbox : CheckBox
@export var max_fps_spinbox : SpinBox
## Disabled while in fullscreen, where the window size is the screen size.
@export var resolution_option : OptionButton

@export_category("Keybind References")
@export var keybind_list : VBoxContainer
## Scene for one keybind row, instantiated per remappable action. Must have a
## script exposing [code]setup(action : StringName, prompt_text : String)[/code]
## and a [code]rebind_requested(action : StringName)[/code] signal.
@export var keybind_row_scene : PackedScene

@export_category("Sensitivity References")
@export var mouse_sensitivity_slider : HSlider
## Optional label showing the current mouse multiplier (e.g. "1.25x").
@export var mouse_sensitivity_label : Label
@export var joy_sensitivity_slider : HSlider
## Optional label showing the current controller multiplier.
@export var joy_sensitivity_label : Label
@export var invert_x_checkbox : CheckBox
@export var invert_y_checkbox : CheckBox

@export_category("Navigation")
@export var audio_button : Button
@export var audio_control : Container
@export var video_button : Button
@export var video_control : Container
@export var keybind_button : Button
@export var keybind_control : Container

@export var back_button : Button

@export_category("Debug")
@export var debug : bool = false

var _rebinding_action : StringName = &""


func _ready() -> void:
	back_button.pressed.connect(func(): back_requested.emit())

	SettingsManager.audio_buses_changed.connect(_populate_audio_list)

	window_mode_option.item_selected.connect(_on_window_mode_selected)
	vsync_checkbox.toggled.connect(_on_vsync_toggled)
	max_fps_spinbox.value_changed.connect(_on_max_fps_changed)
	resolution_option.item_selected.connect(_on_resolution_selected)
	invert_x_checkbox.toggled.connect(SettingsManager.set_invert_look_x)
	invert_y_checkbox.toggled.connect(SettingsManager.set_invert_look_y)
	SettingsManager.look_invert_changed.connect(_sync_invert_controls)

	mouse_sensitivity_slider.min_value = SettingsManager.sensitivity_min
	mouse_sensitivity_slider.max_value = SettingsManager.sensitivity_max
	joy_sensitivity_slider.min_value = SettingsManager.sensitivity_min
	joy_sensitivity_slider.max_value = SettingsManager.sensitivity_max
	mouse_sensitivity_slider.value_changed.connect(_on_mouse_sensitivity_changed)
	joy_sensitivity_slider.value_changed.connect(_on_joy_sensitivity_changed)
	SettingsManager.look_sensitivity_changed.connect(_sync_sensitivity_controls)

	SettingsManager.audio_bus_volume_changed.connect(_on_external_volume_changed)
	SettingsManager.video_settings_changed.connect(_sync_video_controls)
	SettingsManager.keybind_changed.connect(_on_external_keybind_changed)
	SettingsManager.keybind_conflict.connect(_on_keybind_conflict)
	
	audio_button.pressed.connect(_on_nav_button_pressed.bind(audio_button.name))
	video_button.pressed.connect(_on_nav_button_pressed.bind(video_button.name))
	keybind_button.pressed.connect(_on_nav_button_pressed.bind(keybind_button.name))

	_populate_audio_list()
	_populate_window_mode_options()
	_populate_keybind_list()
	_sync_all_controls()


func _unhandled_input(event : InputEvent) -> void:
	if _rebinding_action == &"":
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return

	SettingsManager.rebind_action(_rebinding_action, event)
	_rebinding_action = &""
	_rebinding_row = null
	get_viewport().set_input_as_handled()

#-----------------#
# Private Methods #
#-----------------#

func _sync_all_controls() -> void:
	for row in audio_list.get_children():
		row.set_volume(SettingsManager.get_bus_volume(row.bus_name))
	_sync_video_controls()
	_sync_sensitivity_controls()
	_sync_invert_controls()


func _sync_invert_controls() -> void:
	invert_x_checkbox.set_pressed_no_signal(SettingsManager.get_invert_look_x())
	invert_y_checkbox.set_pressed_no_signal(SettingsManager.get_invert_look_y())


func _sync_sensitivity_controls() -> void:
	var mouse_value : float = SettingsManager.get_mouse_sensitivity()
	var joy_value : float = SettingsManager.get_joy_sensitivity()
	mouse_sensitivity_slider.set_value_no_signal(mouse_value)
	joy_sensitivity_slider.set_value_no_signal(joy_value)
	_update_sensitivity_label(mouse_sensitivity_label, mouse_value)
	_update_sensitivity_label(joy_sensitivity_label, joy_value)


func _update_sensitivity_label(label : Label, value : float) -> void:
	if label != null:
		label.text = "%.2fx" % value


func _on_mouse_sensitivity_changed(value : float) -> void:
	SettingsManager.set_mouse_sensitivity(value)


func _on_joy_sensitivity_changed(value : float) -> void:
	SettingsManager.set_joy_sensitivity(value)


func _sync_video_controls() -> void:
	window_mode_option.select(SettingsManager.get_window_mode())
	vsync_checkbox.set_pressed_no_signal(SettingsManager.get_vsync_enabled())
	max_fps_spinbox.set_value_no_signal(SettingsManager.get_max_fps())
	_populate_resolution_options()


## Rebuilt on every video change so the list always matches the screen the
## window is currently on, and so a custom saved size still shows up.
func _populate_resolution_options() -> void:
	var resolutions : Array[Vector2i] = SettingsManager.get_available_resolutions()
	var current : Vector2i = SettingsManager.get_resolution()
	if not resolutions.has(current):
		resolutions.append(current)
		resolutions.sort_custom(func(a : Vector2i, b : Vector2i) -> bool: return a.x * a.y < b.x * b.y)

	resolution_option.clear()
	for res in resolutions:
		resolution_option.add_item("%d × %d" % [res.x, res.y])
		resolution_option.set_item_metadata(resolution_option.item_count - 1, res)
		if res == current:
			resolution_option.select(resolution_option.item_count - 1)

	var is_fullscreen : bool = SettingsManager.get_window_mode() == SettingsManager.WindowMode.FULLSCREEN
	resolution_option.disabled = is_fullscreen
	resolution_option.tooltip_text = "Fullscreen uses the screen's resolution." if is_fullscreen else ""


func _on_resolution_selected(index : int) -> void:
	SettingsManager.set_resolution(resolution_option.get_item_metadata(index))


func _populate_window_mode_options() -> void:
	window_mode_option.clear()
	window_mode_option.add_item("Windowed", SettingsManager.WindowMode.WINDOWED)
	window_mode_option.add_item("Fullscreen", SettingsManager.WindowMode.FULLSCREEN)
	window_mode_option.add_item("Borderless Windowed", SettingsManager.WindowMode.BORDERLESS_WINDOWED)


func _populate_keybind_list() -> void:
	for action in SettingsManager.get_remappable_actions():
		var row := keybind_row_scene.instantiate()
		keybind_list.add_child(row)
		row.setup(action, _display_name_for_events(SettingsManager.get_events_for_action(action)))
		row.rebind_requested.connect(_on_rebind_requested)


func _display_name_for_events(events : Array[InputEvent]) -> String:
	if events.is_empty():
		return "Unbound"
	return events[0].as_text()


## One row per bus exposed by SettingsManager, in bus layout order.
func _populate_audio_list() -> void:
	for row in audio_list.get_children():
		audio_list.remove_child(row)
		row.queue_free()

	for bus_name in SettingsManager.get_audio_buses():
		var row : Node = audio_row_scene.instantiate()
		audio_list.add_child(row)
		row.setup(bus_name, SettingsManager.get_bus_volume(bus_name))
		row.volume_changed.connect(_on_bus_volume_changed)

	if debug: print("SettingsContainer: built %d audio rows" % audio_list.get_child_count())


func _find_audio_row(bus_name : StringName) -> Node:
	for row in audio_list.get_children():
		if row.bus_name == bus_name:
			return row
	return null


func _on_bus_volume_changed(bus_name : StringName, value : float) -> void:
	SettingsManager.set_bus_volume(bus_name, value)


func _on_window_mode_selected(index : int) -> void:
	SettingsManager.set_window_mode(window_mode_option.get_item_id(index) as SettingsManager.WindowMode)


func _on_vsync_toggled(enabled : bool) -> void:
	SettingsManager.set_vsync_enabled(enabled)


func _on_max_fps_changed(value : float) -> void:
	SettingsManager.set_max_fps(int(value))


# SettingsContainer — replace _on_rebind_requested and _on_external_keybind_changed

var _rebinding_row : Node


func _on_rebind_requested(action : StringName) -> void:
	if _rebinding_row != null:
		_rebinding_row.set_listening(false)

	if debug: print("SettingsContainer: waiting for input to rebind '%s'" % action)
	_rebinding_action = action
	_rebinding_row = _find_row_for_action(action)
	if _rebinding_row != null:
		_rebinding_row.set_listening(true)


func _find_row_for_action(target_action : StringName) -> Node:
	for row in keybind_list.get_children():
		if row.action == target_action:
			return row
	return null


func _on_external_keybind_changed(changed_action : StringName, events : Array[InputEvent]) -> void:
	var row := _find_row_for_action(changed_action)
	if row != null:
		row.refresh(_display_name_for_events(events))


func _on_external_volume_changed(bus_name : StringName, _old_volume : float, new_volume : float) -> void:
	var row : Node = _find_audio_row(bus_name)
	if row != null:
		row.set_volume(new_volume)


func _on_keybind_conflict(action : StringName, conflicting_action : StringName, _event : InputEvent) -> void:
	push_warning("SettingsContainer: '%s' conflicts with '%s'" % [action, conflicting_action])
	# Hook a toast/dialog here if you want the conflict surfaced in the UI.

func _on_nav_button_pressed(name : StringName) -> void:
	audio_control.hide()
	video_control.hide()
	keybind_control.hide()
	
	match name:
		&'AudioButton':
			audio_control.show()
		&'VideoButton':
			video_control.show()
		&'KeybindButton':
			keybind_control.show()
