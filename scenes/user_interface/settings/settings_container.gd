extends VBoxContainer
## Settings panel UI: reads/writes audio, video, control and general settings
## through SettingsManager. Owns its own controls entirely; only communicates
## upward via [signal back_requested] so the owning menu can pop its stack.
##
## Every change is applied immediately and auto-saved by SettingsManager. Back
## flushes any pending save right away.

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
@export var fov_slider : HSlider
@export var fov_label : Label

@export_category("Keybind References")
@export var keybind_list : VBoxContainer
## Scene for one keybind row, instantiated per remappable action. Must have a
## script exposing [code]setup(action, binding_text)[/code],
## [code]refresh(binding_text)[/code], [code]set_listening(bool)[/code], an
## [code]action[/code] property and a [code]rebind_requested(action)[/code] signal.
@export var keybind_row_scene : PackedScene

@export_category("Control References")
@export var mouse_sensitivity_slider : HSlider
## Optional label showing the current mouse multiplier (e.g. "1.25x").
@export var mouse_sensitivity_label : Label
@export var joy_sensitivity_slider : HSlider
## Optional label showing the current controller multiplier.
@export var joy_sensitivity_label : Label
@export var invert_x_checkbox : CheckBox
@export var invert_y_checkbox : CheckBox
@export var deadzone_slider : HSlider
@export var deadzone_label : Label
@export var vibration_checkbox : CheckBox

@export_category("General References")
## Whole language row; hidden when fewer than two languages are available.
@export var language_row : Control
@export var language_option : OptionButton
@export var ui_scale_option : OptionButton
@export var subtitles_checkbox : CheckBox
@export var subtitle_size_option : OptionButton
@export var headbob_slider : HSlider
@export var headbob_label : Label
@export var pause_on_focus_checkbox : CheckBox
@export var mute_on_focus_checkbox : CheckBox
@export var reduce_fps_on_focus_checkbox : CheckBox

@export_category("Navigation")
@export var audio_button : Button
@export var audio_control : Container
@export var video_button : Button
@export var video_control : Container
@export var keybind_button : Button
@export var keybind_control : Container
@export var general_button : Button
@export var general_control : Container

@export var back_button : Button
## Resets the currently open tab, after confirmation.
@export var reset_button : Button
@export var reset_dialog : ConfirmationDialog
## Asked when a new binding is already used by another action.
@export var conflict_dialog : ConfirmationDialog

@export_category("Debug")
@export var debug : bool = false

var _current_category : SettingsManager.Category = SettingsManager.Category.GENERAL
var _rebinding_action : StringName = &""
var _rebinding_row : Node
## Binding waiting on the conflict dialog: {action, event}.
var _pending_conflict : Dictionary = {}


func _ready() -> void:
	back_button.pressed.connect(_on_back_pressed)
	reset_button.pressed.connect(_on_reset_pressed)
	reset_dialog.confirmed.connect(_on_reset_confirmed)
	conflict_dialog.confirmed.connect(_on_conflict_swap)
	conflict_dialog.canceled.connect(_on_conflict_cancel)

	# Audio
	SettingsManager.audio_buses_changed.connect(_populate_audio_list)
	SettingsManager.audio_bus_volume_changed.connect(_on_external_volume_changed)

	# Video
	window_mode_option.item_selected.connect(_on_window_mode_selected)
	vsync_checkbox.toggled.connect(SettingsManager.set_vsync_enabled)
	max_fps_spinbox.value_changed.connect(func(value : float) -> void: SettingsManager.set_max_fps(int(value)))
	resolution_option.item_selected.connect(_on_resolution_selected)
	_setup_slider(fov_slider, SettingsManager.fov_min, SettingsManager.fov_max, 1.0, SettingsManager.set_fov)
	SettingsManager.video_settings_changed.connect(_sync_video_controls)

	# Controls
	_setup_slider(mouse_sensitivity_slider, SettingsManager.sensitivity_min, SettingsManager.sensitivity_max, 0.05, SettingsManager.set_mouse_sensitivity)
	_setup_slider(joy_sensitivity_slider, SettingsManager.sensitivity_min, SettingsManager.sensitivity_max, 0.05, SettingsManager.set_joy_sensitivity)
	_setup_slider(deadzone_slider, SettingsManager.joy_deadzone_min, SettingsManager.joy_deadzone_max, 0.01, SettingsManager.set_joy_deadzone)
	invert_x_checkbox.toggled.connect(SettingsManager.set_invert_look_x)
	invert_y_checkbox.toggled.connect(SettingsManager.set_invert_look_y)
	vibration_checkbox.toggled.connect(SettingsManager.set_vibration_enabled)
	SettingsManager.keybind_changed.connect(_on_external_keybind_changed)

	# General
	language_option.item_selected.connect(_on_language_selected)
	ui_scale_option.item_selected.connect(_on_ui_scale_selected)
	subtitles_checkbox.toggled.connect(SettingsManager.set_subtitles_enabled)
	subtitle_size_option.item_selected.connect(_on_subtitle_size_selected)
	_setup_slider(headbob_slider, 0.0, 1.0, 0.05, SettingsManager.set_headbob_strength)
	pause_on_focus_checkbox.toggled.connect(SettingsManager.set_pause_on_focus_loss)
	mute_on_focus_checkbox.toggled.connect(SettingsManager.set_mute_on_focus_loss)
	reduce_fps_on_focus_checkbox.toggled.connect(SettingsManager.set_reduce_fps_on_focus_loss)
	reduce_fps_on_focus_checkbox.tooltip_text = "Limits the game to %d FPS while another window is focused." % SettingsManager.unfocused_max_fps

	# Anything else that changes from outside (load, reset, other menu) resyncs.
	for sig : Signal in [
		SettingsManager.look_sensitivity_changed,
		SettingsManager.look_invert_changed,
		SettingsManager.camera_settings_changed,
		SettingsManager.controller_settings_changed,
		SettingsManager.interface_settings_changed,
		SettingsManager.settings_applied,
		SettingsManager.settings_reset,
	]:
		sig.connect(_sync_all_controls)

	audio_button.pressed.connect(_show_tab.bind(SettingsManager.Category.AUDIO))
	video_button.pressed.connect(_show_tab.bind(SettingsManager.Category.VIDEO))
	keybind_button.pressed.connect(_show_tab.bind(SettingsManager.Category.CONTROLS))
	general_button.pressed.connect(_show_tab.bind(SettingsManager.Category.GENERAL))

	_populate_audio_list()
	_populate_window_mode_options()
	_populate_ui_scale_options()
	_populate_language_options()
	_populate_subtitle_size_options()
	_populate_keybind_list()
	_sync_all_controls()


func _notification(what : int) -> void:
	# Leaving the settings page (Back, Escape, pause menu closing) stops any
	# rebind in progress so it can't capture input later.
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_cancel_rebind()


## Captures the next key / mouse button / controller input while rebinding.
## Uses _input (not _unhandled_input) so focused buttons can't swallow Enter or
## Space first.
func _input(event : InputEvent) -> void:
	if _rebinding_action == &"":
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		return
	if event is InputEventJoypadMotion and absf(event.axis_value) < 0.5:
		return
	if not event.is_pressed() or event.is_echo():
		return

	get_viewport().set_input_as_handled()

	if event is InputEventKey and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE):
		if debug: print("SettingsContainer: rebind cancelled")
		_cancel_rebind()
		return

	var clean_event : InputEvent = _make_binding_event(event)
	if clean_event != null:
		_finish_rebind(clean_event)

#-----------------#
# Private Methods #
#-----------------#

func _setup_slider(slider : HSlider, min_value : float, max_value : float, step : float, setter : Callable) -> void:
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value_changed.connect(setter)


func _sync_all_controls() -> void:
	for row in audio_list.get_children():
		row.set_volume(SettingsManager.get_bus_volume(row.bus_name))

	_sync_video_controls()

	_set_slider(mouse_sensitivity_slider, mouse_sensitivity_label, SettingsManager.get_mouse_sensitivity(), "%.2fx")
	_set_slider(joy_sensitivity_slider, joy_sensitivity_label, SettingsManager.get_joy_sensitivity(), "%.2fx")
	_set_slider(deadzone_slider, deadzone_label, SettingsManager.get_joy_deadzone(), "%.2f")
	invert_x_checkbox.set_pressed_no_signal(SettingsManager.get_invert_look_x())
	invert_y_checkbox.set_pressed_no_signal(SettingsManager.get_invert_look_y())
	vibration_checkbox.set_pressed_no_signal(SettingsManager.get_vibration_enabled())

	_select_by_metadata(language_option, SettingsManager.get_locale())
	_select_closest_scale(SettingsManager.get_ui_scale())
	subtitles_checkbox.set_pressed_no_signal(SettingsManager.get_subtitles_enabled())
	subtitle_size_option.select(subtitle_size_option.get_item_index(SettingsManager.get_subtitle_size()))
	subtitle_size_option.disabled = not SettingsManager.get_subtitles_enabled()
	var headbob : float = SettingsManager.get_headbob_strength()
	headbob_slider.set_value_no_signal(headbob)
	headbob_label.text = "Off" if is_zero_approx(headbob) else "%d%%" % roundi(headbob * 100.0)
	pause_on_focus_checkbox.set_pressed_no_signal(SettingsManager.get_pause_on_focus_loss())
	mute_on_focus_checkbox.set_pressed_no_signal(SettingsManager.get_mute_on_focus_loss())
	reduce_fps_on_focus_checkbox.set_pressed_no_signal(SettingsManager.get_reduce_fps_on_focus_loss())


func _set_slider(slider : HSlider, label : Label, value : float, format : String) -> void:
	slider.set_value_no_signal(value)
	if label != null:
		label.text = format % value


func _sync_video_controls() -> void:
	window_mode_option.select(window_mode_option.get_item_index(SettingsManager.get_window_mode()))
	vsync_checkbox.set_pressed_no_signal(SettingsManager.get_vsync_enabled())
	max_fps_spinbox.set_value_no_signal(SettingsManager.get_max_fps())
	_set_slider(fov_slider, fov_label, SettingsManager.get_fov(), "%d°")
	_populate_resolution_options()


# --- Tabs / footer ---

func _show_tab(category : SettingsManager.Category) -> void:
	_cancel_rebind()
	_current_category = category
	audio_control.visible = category == SettingsManager.Category.AUDIO
	video_control.visible = category == SettingsManager.Category.VIDEO
	keybind_control.visible = category == SettingsManager.Category.CONTROLS
	general_control.visible = category == SettingsManager.Category.GENERAL


func _on_back_pressed() -> void:
	_cancel_rebind()
	SettingsManager.flush_pending_save()
	back_requested.emit()


func _on_reset_pressed() -> void:
	_cancel_rebind()
	var tab_name : String = String(SettingsManager.Category.keys()[_current_category]).capitalize()
	var extra : String = "\nThis includes all key bindings." if _current_category == SettingsManager.Category.CONTROLS else ""
	reset_dialog.dialog_text = "Reset %s settings to their defaults?%s" % [tab_name, extra]
	reset_dialog.popup_centered()


func _on_reset_confirmed() -> void:
	SettingsManager.reset_category_to_defaults(_current_category)
	SettingsManager.flush_pending_save()


# --- Audio ---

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


func _find_audio_row(bus_name : StringName) -> Node:
	for row in audio_list.get_children():
		if row.bus_name == bus_name:
			return row
	return null


func _on_bus_volume_changed(bus_name : StringName, value : float) -> void:
	SettingsManager.set_bus_volume(bus_name, value)


func _on_external_volume_changed(bus_name : StringName, _old_volume : float, new_volume : float) -> void:
	var row : Node = _find_audio_row(bus_name)
	if row != null:
		row.set_volume(new_volume)


# --- Video ---

func _populate_window_mode_options() -> void:
	window_mode_option.clear()
	window_mode_option.add_item("Windowed", SettingsManager.WindowMode.WINDOWED)
	window_mode_option.add_item("Fullscreen", SettingsManager.WindowMode.FULLSCREEN)
	window_mode_option.add_item("Borderless Windowed", SettingsManager.WindowMode.BORDERLESS_WINDOWED)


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


func _on_window_mode_selected(index : int) -> void:
	SettingsManager.set_window_mode(window_mode_option.get_item_id(index) as SettingsManager.WindowMode)


func _on_resolution_selected(index : int) -> void:
	SettingsManager.set_resolution(resolution_option.get_item_metadata(index))


# --- General ---

func _populate_ui_scale_options() -> void:
	ui_scale_option.clear()
	for scale_option in SettingsManager.ui_scale_options:
		ui_scale_option.add_item("%d%%" % roundi(scale_option * 100.0))
		ui_scale_option.set_item_metadata(ui_scale_option.item_count - 1, scale_option)


func _select_closest_scale(value : float) -> void:
	var best_index : int = -1
	var best_distance : float = INF
	for i in ui_scale_option.item_count:
		var distance : float = absf(float(ui_scale_option.get_item_metadata(i)) - value)
		if distance < best_distance:
			best_distance = distance
			best_index = i
	if best_index >= 0:
		ui_scale_option.select(best_index)


func _on_ui_scale_selected(index : int) -> void:
	SettingsManager.set_ui_scale(float(ui_scale_option.get_item_metadata(index)))


func _populate_language_options() -> void:
	language_option.clear()
	language_option.add_item("System Default")
	language_option.set_item_metadata(0, "")
	var locales : PackedStringArray = SettingsManager.get_available_locales()
	for locale in locales:
		language_option.add_item(TranslationServer.get_locale_name(locale))
		language_option.set_item_metadata(language_option.item_count - 1, locale)
	# Nothing to choose between until the project has translations.
	language_row.visible = locales.size() >= 2


func _on_language_selected(index : int) -> void:
	SettingsManager.set_locale(str(language_option.get_item_metadata(index)))


func _populate_subtitle_size_options() -> void:
	subtitle_size_option.clear()
	subtitle_size_option.add_item("Small", SettingsManager.SubtitleSize.SMALL)
	subtitle_size_option.add_item("Medium", SettingsManager.SubtitleSize.MEDIUM)
	subtitle_size_option.add_item("Large", SettingsManager.SubtitleSize.LARGE)


func _on_subtitle_size_selected(index : int) -> void:
	SettingsManager.set_subtitle_size(subtitle_size_option.get_item_id(index) as SettingsManager.SubtitleSize)


func _select_by_metadata(option : OptionButton, value : Variant) -> void:
	for i in option.item_count:
		if option.get_item_metadata(i) == value:
			option.select(i)
			return
	if option.item_count > 0:
		option.select(0)


# --- Keybinds ---

func _populate_keybind_list() -> void:
	for action in SettingsManager.get_remappable_actions():
		var row : Node = keybind_row_scene.instantiate()
		keybind_list.add_child(row)
		row.setup(action, _display_name_for_events(SettingsManager.get_events_for_action(action)))
		row.rebind_requested.connect(_on_rebind_requested)


func _find_row_for_action(target_action : StringName) -> Node:
	for row in keybind_list.get_children():
		if row.action == target_action:
			return row
	return null


func _on_rebind_requested(action : StringName) -> void:
	_cancel_rebind()
	if debug: print("SettingsContainer: waiting for input to rebind '%s'" % action)
	_rebinding_action = action
	_rebinding_row = _find_row_for_action(action)
	if _rebinding_row != null:
		_rebinding_row.set_listening(true)


func _finish_rebind(event : InputEvent) -> void:
	var action : StringName = _rebinding_action
	_stop_listening()

	var conflicting : StringName = SettingsManager.find_conflicting_action(event, action)
	if conflicting == &"":
		SettingsManager.rebind_action(action, event)
		return

	_pending_conflict = {"action": action, "event": event}
	conflict_dialog.dialog_text = "%s is already used by \"%s\".\n\nSwap the bindings of \"%s\" and \"%s\"?" % [
		_event_to_text(event),
		_action_display_name(conflicting),
		_action_display_name(action),
		_action_display_name(conflicting),
	]
	conflict_dialog.popup_centered()


func _on_conflict_swap() -> void:
	if _pending_conflict.is_empty():
		return
	SettingsManager.rebind_action_with_swap(_pending_conflict.action, _pending_conflict.event)
	_pending_conflict = {}


func _on_conflict_cancel() -> void:
	_pending_conflict = {}


## Stops listening and restores the row's normal text.
func _cancel_rebind() -> void:
	if _rebinding_action == &"":
		return
	var action : StringName = _rebinding_action
	_stop_listening()
	var row : Node = _find_row_for_action(action)
	if row != null:
		row.refresh(_display_name_for_events(SettingsManager.get_events_for_action(action)))


func _stop_listening() -> void:
	if _rebinding_row != null:
		_rebinding_row.set_listening(false)
		_rebinding_row.rebind_button.grab_focus.call_deferred()
	_rebinding_action = &""
	_rebinding_row = null


func _on_external_keybind_changed(changed_action : StringName, events : Array[InputEvent]) -> void:
	var row : Node = _find_row_for_action(changed_action)
	if row != null:
		row.refresh(_display_name_for_events(events))


## A fresh, device-agnostic copy of [param event] containing only what a
## binding needs (no modifiers, no device id, stick direction normalised).
func _make_binding_event(event : InputEvent) -> InputEvent:
	if event is InputEventKey:
		var key := InputEventKey.new()
		key.physical_keycode = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		return key
	if event is InputEventMouseButton:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = event.button_index
		return mouse
	if event is InputEventJoypadButton:
		var button := InputEventJoypadButton.new()
		button.button_index = event.button_index
		return button
	if event is InputEventJoypadMotion:
		var motion := InputEventJoypadMotion.new()
		motion.axis = event.axis
		motion.axis_value = signf(event.axis_value)
		return motion
	return null


## "W / Left Stick Up": first keyboard/mouse binding, then first controller one.
func _display_name_for_events(events : Array[InputEvent]) -> String:
	var keyboard_text : String = ""
	var controller_text : String = ""
	for event in events:
		var is_controller : bool = event is InputEventJoypadButton or event is InputEventJoypadMotion
		if is_controller and controller_text.is_empty():
			controller_text = _event_to_text(event)
		elif not is_controller and keyboard_text.is_empty():
			keyboard_text = _event_to_text(event)
	var parts : PackedStringArray = []
	if not keyboard_text.is_empty():
		parts.append(keyboard_text)
	if not controller_text.is_empty():
		parts.append(controller_text)
	return "Unbound" if parts.is_empty() else "  /  ".join(parts)


func _event_to_text(event : InputEvent) -> String:
	if event is InputEventKey:
		var physical : Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		# Show the key as labelled on the player's layout (e.g. Z on AZERTY for
		# the physical W position). The headless display server can't map layouts.
		var keycode : Key = KEY_NONE
		if DisplayServer.get_name() != "headless":
			keycode = DisplayServer.keyboard_get_keycode_from_physical(physical)
		return OS.get_keycode_string(keycode if keycode != KEY_NONE else physical)
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT: return "Left Mouse"
			MOUSE_BUTTON_RIGHT: return "Right Mouse"
			MOUSE_BUTTON_MIDDLE: return "Middle Mouse"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel Down"
			MOUSE_BUTTON_XBUTTON1: return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "Mouse 5"
		return "Mouse %d" % event.button_index
	if event is InputEventJoypadButton:
		const BUTTON_NAMES = {
			JOY_BUTTON_A: "A / Cross", JOY_BUTTON_B: "B / Circle", JOY_BUTTON_X: "X / Square",
			JOY_BUTTON_Y: "Y / Triangle", JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide",
			JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
			JOY_BUTTON_LEFT_SHOULDER: "LB / L1", JOY_BUTTON_RIGHT_SHOULDER: "RB / R1",
			JOY_BUTTON_DPAD_UP: "D-Pad Up", JOY_BUTTON_DPAD_DOWN: "D-Pad Down",
			JOY_BUTTON_DPAD_LEFT: "D-Pad Left", JOY_BUTTON_DPAD_RIGHT: "D-Pad Right",
		}
		return BUTTON_NAMES.get(event.button_index, "Button %d" % event.button_index)
	if event is InputEventJoypadMotion:
		var positive : bool = event.axis_value > 0.0
		match event.axis:
			JOY_AXIS_LEFT_X: return "Left Stick " + ("Right" if positive else "Left")
			JOY_AXIS_LEFT_Y: return "Left Stick " + ("Down" if positive else "Up")
			JOY_AXIS_RIGHT_X: return "Right Stick " + ("Right" if positive else "Left")
			JOY_AXIS_RIGHT_Y: return "Right Stick " + ("Down" if positive else "Up")
			JOY_AXIS_TRIGGER_LEFT: return "LT / L2"
			JOY_AXIS_TRIGGER_RIGHT: return "RT / R2"
		return "Axis %d %s" % [event.axis, "+" if positive else "-"]
	return event.as_text()


func _action_display_name(action : StringName) -> String:
	return String(action).capitalize()
