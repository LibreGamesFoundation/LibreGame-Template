extends Node
## Global manager for audio, video, control, camera and interface settings.
##
## Autoloaded as [code]SettingsManager[/code]. Owns a single [SaveComponent]
## (persistent, category "settings") so [code]SaveManager[/code] persists this
## data to [member SaveManager.settings_directory], shared across all save slots
## and unaffected by [method SaveManager.delete_save].
##
## Every setter applies its change immediately and, when [member auto_save] is
## on, schedules a save [member auto_save_delay] seconds later. Rapid changes
## (dragging a slider) are batched into one write. Pending saves are flushed when
## the game quits.

signal audio_bus_volume_changed(bus_name : StringName, old_volume : float, new_volume : float)
## Emitted when buses are added, removed, renamed or reordered at runtime.
signal audio_buses_changed()
signal video_settings_changed()
signal keybind_changed(action : StringName, events : Array[InputEvent])
signal keybind_conflict(action : StringName, conflicting_action : StringName, event : InputEvent)
signal look_sensitivity_changed()
signal look_invert_changed()
## FOV or head bob changed.
signal camera_settings_changed()
## Controller deadzone or vibration changed.
signal controller_settings_changed()
## UI scale, language, subtitles or focus-loss behaviour changed.
signal interface_settings_changed()
signal settings_applied()
signal settings_reset()

enum WindowMode {
	WINDOWED,
	FULLSCREEN,
	BORDERLESS_WINDOWED,
}

enum SubtitleSize {
	SMALL,
	MEDIUM,
	LARGE,
}

## Settings groups for [method reset_category_to_defaults].
enum Category {
	AUDIO,
	VIDEO,
	CONTROLS,
	GENERAL,
}

@export_category("Saving")
## Save automatically after every change. Turn off to save only through
## [method save_now] / [method apply_and_save].
@export var auto_save : bool = true
## Seconds to wait after the last change before writing, so dragging a slider
## produces one save instead of dozens.
@export var auto_save_delay : float = 0.5

@export_category("Audio Settings")
## Bus names hidden from the settings system (no slider, not saved). Every
## other bus in the active Audio bus layout is exposed automatically.
@export var excluded_audio_buses : Array[StringName] = []

## Buses exposed to the settings system, read live from [AudioServer] in bus
## layout order, minus [member excluded_audio_buses]. Each is saved/loaded and
## controllable via [method set_bus_volume].
var audio_buses : Array[StringName]:
	get = get_audio_buses
@export_range(0.0, 1.0, 0.01) var default_bus_volume : float = 1.0

@export_category("Video Settings")
@export var default_window_mode : WindowMode = WindowMode.WINDOWED
@export var default_vsync_enabled : bool = true
## 0 disables the frame rate cap.
@export var default_max_fps : int = 60
## Window size used in windowed and borderless windowed modes. If it doesn't fit
## the current screen, the largest entry of [member available_resolutions] that
## fits is used instead.
@export var default_resolution : Vector2i = Vector2i(1920, 1080)
## Window sizes offered in the settings menu. Entries larger than the current
## screen are filtered out by [method get_available_resolutions].
@export var available_resolutions : Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

@export_category("Camera Settings")
## Vertical field of view in degrees.
@export_range(40.0, 120.0, 1.0) var default_fov : float = 75.0
@export var fov_min : float = 60.0
@export var fov_max : float = 110.0
## Multiplier on each [CameraController]'s own head bob intensity. 0 disables
## head bob entirely; 1 is "as tuned in the editor".
@export_range(0.0, 1.0, 0.05) var default_headbob_strength : float = 1.0

@export_category("Control Settings")
## Action name prefixes excluded from [method get_remappable_actions]
## (built-in UI actions and developer-only debug actions by default).
@export var excluded_action_prefixes : Array[String] = ["ui_", "debug_"]
## Default look sensitivity multipliers. Applied on top of the base sensitivity
## configured on each [AnalogCaptureNode], so 1.0 means "as tuned in the editor".
@export_range(0.1, 5.0, 0.05) var default_mouse_sensitivity : float = 1.0
@export_range(0.1, 5.0, 0.05) var default_joy_sensitivity : float = 1.0
## Allowed range for the sensitivity multipliers.
@export var sensitivity_min : float = 0.1
@export var sensitivity_max : float = 3.0
## Default invert look toggles. These flip whatever invert setting is configured
## on each [AnalogCaptureNode].
@export var default_invert_look_x : bool = false
@export var default_invert_look_y : bool = false
## Minimum stick displacement (0.0 to 1.0) before look input registers.
@export_range(0.0, 0.9, 0.01) var default_joy_deadzone : float = 0.2
@export var joy_deadzone_min : float = 0.05
@export var joy_deadzone_max : float = 0.5
@export var default_vibration_enabled : bool = true

@export_category("General Settings")
@export var default_ui_scale : float = 1.0
## UI scale choices offered in the settings menu. Applied as
## [member Window.content_scale_factor] on the root window.
@export var ui_scale_options : Array[float] = [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]
@export var default_subtitles_enabled : bool = true
@export var default_subtitle_size : SubtitleSize = SubtitleSize.MEDIUM
## Font size used for each [enum SubtitleSize], in base (1080p) pixels.
@export var subtitle_font_sizes : Array[int] = [32, 40, 52]
## Pause the game (PLAYING -> PAUSED) when the window loses focus.
@export var default_pause_on_focus_loss : bool = true
## Mute all audio while the window is unfocused.
@export var default_mute_on_focus_loss : bool = false
## Cap the frame rate at [member unfocused_max_fps] while the window is
## unfocused, to save power and GPU time in the background.
@export var default_reduce_fps_on_focus_loss : bool = true
## Frame rate cap used while unfocused (when the option is on).
@export var unfocused_max_fps : int = 20

@export_category("Debug")
@export var debug : bool = false

var _bus_volumes : Dictionary = {}
var _window_mode : WindowMode
var _vsync_enabled : bool
var _max_fps : int
var _resolution : Vector2i
var _fov : float
var _headbob_strength : float
var _mouse_sensitivity : float
var _joy_sensitivity : float
var _invert_look_x : bool
var _invert_look_y : bool
var _joy_deadzone : float
var _vibration_enabled : bool
var _ui_scale : float
## Empty string means "follow the OS language".
var _locale : String
var _subtitles_enabled : bool
var _subtitle_size : SubtitleSize
var _pause_on_focus_loss : bool
var _mute_on_focus_loss : bool
var _reduce_fps_on_focus_loss : bool

var _default_bindings : Dictionary = {}
var _saveable : SaveComponent
var _save_timer : Timer
## True while loading/initialising, so applying values doesn't schedule saves.
var _suppress_save : bool = true
var _muted_for_focus : bool = false
## True while the window is unfocused; used to pick the active FPS cap.
var _is_unfocused : bool = false


func _ready() -> void:
	# Keep running while the tree is paused so pending saves still flush when
	# settings are changed from the pause menu.
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Snapshot defaults BEFORE anything (including a loaded save) can change them.
	_capture_default_bindings()
	_set_all_to_defaults()
	AudioServer.bus_layout_changed.connect(_on_bus_layout_changed)
	AudioServer.bus_renamed.connect(_on_bus_renamed)

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = maxf(auto_save_delay, 0.01)
	_save_timer.timeout.connect(save_now)
	add_child(_save_timer)

	_saveable = SaveComponent.new()
	_saveable.target = self
	_saveable.save_id = "settings_manager"
	_saveable.save_category = &"settings"
	_saveable.persistent = true
	add_child(_saveable)

	apply_all_settings()
	load_and_apply()
	_suppress_save = false


func _notification(what : int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_on_focus_lost()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_on_focus_gained()
		NOTIFICATION_WM_CLOSE_REQUEST:
			flush_pending_save()


func _exit_tree() -> void:
	flush_pending_save()

#----------------#
# Public Methods #
#----------------#

## Loads persisted settings via [code]SaveManager[/code] and applies them. If no
## settings file exists yet (first launch), current defaults remain applied.
func load_and_apply() -> void:
	SaveManager.load_settings()


## Re-applies all current in-memory settings to the engine. Useful after changing
## values without going through the setters, or to force a re-apply.
func apply_all_settings() -> void:
	var was_suppressed : bool = _suppress_save
	_suppress_save = true
	for bus_name in audio_buses:
		set_bus_volume(bus_name, _bus_volumes.get(bus_name, default_bus_volume))
	_apply_video_settings()
	_apply_interface_settings()
	camera_settings_changed.emit()
	controller_settings_changed.emit()
	_suppress_save = was_suppressed


## Applies all current settings and immediately persists them.
func apply_and_save() -> void:
	apply_all_settings()
	save_now()


## Writes settings to disk right away and cancels any pending auto-save.
func save_now() -> bool:
	if _save_timer != null:
		_save_timer.stop()
	var ok : bool = SaveManager.save_settings()
	if debug: print("SettingsManager: saved (%s)" % ("ok" if ok else "FAILED"))
	return ok


## Saves now if an auto-save is waiting. Called automatically on quit.
func flush_pending_save() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		save_now()


## True if a change hasn't been written to disk yet.
func has_pending_save() -> bool:
	return _save_timer != null and not _save_timer.is_stopped()


# --- Audio ---

## Sets [param bus_name]'s volume (linear 0.0–1.0) and applies it immediately.
func set_bus_volume(bus_name : StringName, linear_volume : float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index == -1:
		push_warning("SettingsManager: no audio bus named '%s'." % bus_name)
		return

	linear_volume = clampf(linear_volume, 0.0, 1.0)
	var old_volume : float = _bus_volumes.get(bus_name, default_bus_volume)

	AudioServer.set_bus_volume_db(bus_index, linear_to_db(linear_volume))
	# Don't unmute the master bus while it's muted for focus loss.
	if not (bus_index == 0 and _muted_for_focus):
		AudioServer.set_bus_mute(bus_index, is_zero_approx(linear_volume))
	_bus_volumes[bus_name] = linear_volume

	if debug: print("SettingsManager: bus '%s' volume %.2f -> %.2f" % [bus_name, old_volume, linear_volume])
	audio_bus_volume_changed.emit(bus_name, old_volume, linear_volume)
	_queue_save()


## Returns every bus in the active layout, in order, except
## [member excluded_audio_buses].
func get_audio_buses() -> Array[StringName]:
	var buses : Array[StringName] = []
	for i in AudioServer.bus_count:
		var bus_name : StringName = AudioServer.get_bus_name(i)
		if not excluded_audio_buses.has(bus_name):
			buses.append(bus_name)
	return buses


## Returns the current linear volume (0.0–1.0) for [param bus_name].
func get_bus_volume(bus_name : StringName) -> float:
	return _bus_volumes.get(bus_name, default_bus_volume)


# --- Video ---

func set_window_mode(mode : WindowMode) -> void:
	_window_mode = mode
	_apply_video_settings()
	_queue_save()


func set_vsync_enabled(enabled : bool) -> void:
	_vsync_enabled = enabled
	_apply_video_settings()
	_queue_save()


## [param fps] of 0 disables the cap.
func set_max_fps(fps : int) -> void:
	_max_fps = maxi(fps, 0)
	_apply_video_settings()
	_queue_save()


## Sets the window size used in windowed and borderless windowed modes. Has no
## visible effect in fullscreen until the window mode changes back.
func set_resolution(size : Vector2i) -> void:
	_resolution = _fit_resolution(size)
	_apply_video_settings()
	_queue_save()


## Returns [member available_resolutions] filtered to sizes that fit the screen
## the window is on. Always returns at least the smallest entry.
func get_available_resolutions() -> Array[Vector2i]:
	var screen_size : Vector2i = _get_screen_size()
	var result : Array[Vector2i] = []
	for res in available_resolutions:
		if res.x <= screen_size.x and res.y <= screen_size.y:
			result.append(res)
	if result.is_empty() and not available_resolutions.is_empty():
		result.append(available_resolutions[0])
	return result


func get_resolution() -> Vector2i:
	return _resolution

func get_window_mode() -> WindowMode:
	return _window_mode

func get_vsync_enabled() -> bool:
	return _vsync_enabled

func get_max_fps() -> int:
	return _max_fps


# --- Camera ---

## Vertical field of view in degrees, clamped to [member fov_min]..[member fov_max].
func set_fov(degrees : float) -> void:
	_fov = clampf(degrees, fov_min, fov_max)
	camera_settings_changed.emit()
	_queue_save()


## Head bob multiplier, 0.0 (off) to 1.0.
func set_headbob_strength(value : float) -> void:
	_headbob_strength = clampf(value, 0.0, 1.0)
	camera_settings_changed.emit()
	_queue_save()


func get_fov() -> float:
	return _fov

func get_headbob_strength() -> float:
	return _headbob_strength


# --- Controls ---

## Sets the mouse look sensitivity multiplier (clamped to
## [member sensitivity_min]..[member sensitivity_max]).
func set_mouse_sensitivity(value : float) -> void:
	_mouse_sensitivity = clampf(value, sensitivity_min, sensitivity_max)
	if debug: print("SettingsManager: mouse sensitivity %.2f" % _mouse_sensitivity)
	look_sensitivity_changed.emit()
	_queue_save()


## Sets the controller look sensitivity multiplier (clamped to
## [member sensitivity_min]..[member sensitivity_max]).
func set_joy_sensitivity(value : float) -> void:
	_joy_sensitivity = clampf(value, sensitivity_min, sensitivity_max)
	if debug: print("SettingsManager: controller sensitivity %.2f" % _joy_sensitivity)
	look_sensitivity_changed.emit()
	_queue_save()


func get_mouse_sensitivity() -> float:
	return _mouse_sensitivity

func get_joy_sensitivity() -> float:
	return _joy_sensitivity


## Inverts horizontal look (mouse and controller).
func set_invert_look_x(enabled : bool) -> void:
	_invert_look_x = enabled
	look_invert_changed.emit()
	_queue_save()


## Inverts vertical look (mouse and controller).
func set_invert_look_y(enabled : bool) -> void:
	_invert_look_y = enabled
	look_invert_changed.emit()
	_queue_save()


func get_invert_look_x() -> bool:
	return _invert_look_x

func get_invert_look_y() -> bool:
	return _invert_look_y


## Controller stick deadzone, clamped to [member joy_deadzone_min]..[member joy_deadzone_max].
func set_joy_deadzone(value : float) -> void:
	_joy_deadzone = clampf(value, joy_deadzone_min, joy_deadzone_max)
	controller_settings_changed.emit()
	_queue_save()


func set_vibration_enabled(enabled : bool) -> void:
	_vibration_enabled = enabled
	if not enabled:
		for device in Input.get_connected_joypads():
			Input.stop_joy_vibration(device)
	controller_settings_changed.emit()
	_queue_save()


func get_joy_deadzone() -> float:
	return _joy_deadzone

func get_vibration_enabled() -> bool:
	return _vibration_enabled


## Returns all remappable action names (excludes [member excluded_action_prefixes]).
func get_remappable_actions() -> Array[StringName]:
	var actions : Array[StringName] = []
	for action in InputMap.get_actions():
		var excluded := false
		for prefix in excluded_action_prefixes:
			if String(action).begins_with(prefix):
				excluded = true
				break
		if not excluded:
			actions.append(action)
	return actions


## Returns the [InputEvent]s currently bound to [param action].
func get_events_for_action(action : StringName) -> Array[InputEvent]:
	return InputMap.action_get_events(action)


## Rebinds [param action] to [param new_event]. By default ([param slot_index]
## of -1) it replaces the action's existing binding from the same device family
## (keyboard/mouse or controller), so rebinding a key never removes the
## controller binding. Event order is preserved.
##
## Returns false (and emits [signal keybind_conflict]) if [param new_event] is
## already bound to a different action, unless [param allow_conflict] is true.
func rebind_action(action : StringName, new_event : InputEvent, slot_index : int = -1, allow_conflict : bool = false) -> bool:
	if not allow_conflict:
		var conflicting_action := find_conflicting_action(new_event, action)
		if conflicting_action != &"":
			if debug: print("SettingsManager: rebind of '%s' conflicts with '%s'" % [action, conflicting_action])
			keybind_conflict.emit(action, conflicting_action, new_event)
			return false

	if slot_index < 0:
		slot_index = _find_slot_for_event(action, new_event)
	_set_event_at(action, slot_index, new_event)

	if debug: print("SettingsManager: rebound '%s' slot %d to %s" % [action, slot_index, new_event.as_text()])
	keybind_changed.emit(action, InputMap.action_get_events(action))
	_queue_save()
	return true


## Binds [param new_event] to [param action] and gives the action that was
## using it [param action]'s previous binding from the same device family, so
## neither action ends up unbound.
func rebind_action_with_swap(action : StringName, new_event : InputEvent) -> void:
	var other_action : StringName = find_conflicting_action(new_event, action)
	if other_action != &"":
		var own_slot : int = _find_slot_for_event(action, new_event)
		var own_events : Array[InputEvent] = InputMap.action_get_events(action)
		var old_event : InputEvent = own_events[own_slot] if own_slot < own_events.size() else null

		var other_events : Array[InputEvent] = InputMap.action_get_events(other_action)
		for i in other_events.size():
			if events_conflict(other_events[i], new_event):
				if old_event != null:
					_set_event_at(other_action, i, old_event)
				else:
					InputMap.action_erase_event(other_action, other_events[i])
				break
		keybind_changed.emit(other_action, InputMap.action_get_events(other_action))

	rebind_action(action, new_event, -1, true)


## Returns the remappable action (other than [param ignore_action]) already
## using an input equivalent to [param event], or an empty StringName.
func find_conflicting_action(event : InputEvent, ignore_action : StringName = &"") -> StringName:
	for action in get_remappable_actions():
		if action == ignore_action:
			continue
		for existing_event in InputMap.action_get_events(action):
			if events_conflict(existing_event, event):
				return action
	return &""


## True if [param a] and [param b] would trigger on the same physical input.
func events_conflict(a : InputEvent, b : InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return _key_code(a) == _key_code(b) and _key_code(a) != KEY_NONE
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadMotion and b is InputEventJoypadMotion:
		return a.axis == b.axis and signf(a.axis_value) == signf(b.axis_value)
	return false


## Restores [param action]'s bindings to their project-default events.
func reset_action_to_default(action : StringName) -> void:
	if not _default_bindings.has(action):
		return

	InputMap.action_erase_events(action)
	for event in _default_bindings[action]:
		InputMap.action_add_event(action, event)

	if debug: print("SettingsManager: reset '%s' to default bindings" % action)
	keybind_changed.emit(action, InputMap.action_get_events(action))
	_queue_save()


## Restores every remappable action to its project-default bindings.
func reset_all_keybinds_to_default() -> void:
	for action in get_remappable_actions():
		reset_action_to_default(action)


# --- General / Interface ---

## Sets the UI scale (root window [member Window.content_scale_factor]).
func set_ui_scale(value : float) -> void:
	_ui_scale = clampf(value, 0.5, 2.0)
	_apply_interface_settings()
	interface_settings_changed.emit()
	_queue_save()


## Sets the game language. Pass an empty string to follow the OS language.
func set_locale(locale : String) -> void:
	_locale = locale
	_apply_interface_settings()
	interface_settings_changed.emit()
	_queue_save()


## Locales the player can choose from: every locale with a loaded translation.
## The settings menu hides the language option when there's fewer than two.
func get_available_locales() -> PackedStringArray:
	var locales : PackedStringArray = []
	for locale in TranslationServer.get_loaded_locales():
		if not locales.has(locale):
			locales.append(locale)
	locales.sort()
	return locales


func set_subtitles_enabled(enabled : bool) -> void:
	_subtitles_enabled = enabled
	interface_settings_changed.emit()
	_queue_save()


func set_subtitle_size(size : SubtitleSize) -> void:
	_subtitle_size = size
	interface_settings_changed.emit()
	_queue_save()


func set_pause_on_focus_loss(enabled : bool) -> void:
	_pause_on_focus_loss = enabled
	interface_settings_changed.emit()
	_queue_save()


func set_mute_on_focus_loss(enabled : bool) -> void:
	_mute_on_focus_loss = enabled
	if not enabled and _muted_for_focus:
		_restore_focus_mute()
	interface_settings_changed.emit()
	_queue_save()


func set_reduce_fps_on_focus_loss(enabled : bool) -> void:
	_reduce_fps_on_focus_loss = enabled
	_apply_fps_cap()
	interface_settings_changed.emit()
	_queue_save()


func get_reduce_fps_on_focus_loss() -> bool:
	return _reduce_fps_on_focus_loss

func get_ui_scale() -> float:
	return _ui_scale

## Empty string means "follow the OS language".
func get_locale() -> String:
	return _locale

func get_subtitles_enabled() -> bool:
	return _subtitles_enabled

func get_subtitle_size() -> SubtitleSize:
	return _subtitle_size

## Font size for the current [enum SubtitleSize].
func get_subtitle_font_size() -> int:
	var index : int = clampi(_subtitle_size, 0, subtitle_font_sizes.size() - 1)
	return subtitle_font_sizes[index] if not subtitle_font_sizes.is_empty() else 40

func get_pause_on_focus_loss() -> bool:
	return _pause_on_focus_loss

func get_mute_on_focus_loss() -> bool:
	return _mute_on_focus_loss


# --- Resets ---

## Resets one settings group to its defaults and applies it.
func reset_category_to_defaults(category : Category) -> void:
	match category:
		Category.AUDIO:
			for bus_name in audio_buses:
				set_bus_volume(bus_name, default_bus_volume)
		Category.VIDEO:
			_window_mode = default_window_mode
			_vsync_enabled = default_vsync_enabled
			_max_fps = default_max_fps
			_resolution = _fit_resolution(default_resolution)
			_apply_video_settings()
			set_fov(default_fov)
		Category.CONTROLS:
			set_mouse_sensitivity(default_mouse_sensitivity)
			set_joy_sensitivity(default_joy_sensitivity)
			set_invert_look_x(default_invert_look_x)
			set_invert_look_y(default_invert_look_y)
			set_joy_deadzone(default_joy_deadzone)
			set_vibration_enabled(default_vibration_enabled)
			reset_all_keybinds_to_default()
		Category.GENERAL:
			set_locale("")
			set_ui_scale(default_ui_scale)
			set_subtitles_enabled(default_subtitles_enabled)
			set_subtitle_size(default_subtitle_size)
			set_headbob_strength(default_headbob_strength)
			set_pause_on_focus_loss(default_pause_on_focus_loss)
			set_mute_on_focus_loss(default_mute_on_focus_loss)
			set_reduce_fps_on_focus_loss(default_reduce_fps_on_focus_loss)

	if debug: print("SettingsManager: reset %s to defaults" % Category.keys()[category])
	_queue_save()
	settings_reset.emit()


## Resets every settings group to its defaults and applies them.
func reset_all_to_defaults() -> void:
	for category in Category.values():
		reset_category_to_defaults(category)


# --- SaveComponent target contract ---
# These two are called by SaveComponent, not meant to be called directly.

func get_save_data() -> Dictionary:
	var audio_out : Dictionary = {}
	for bus_name in audio_buses:
		audio_out[String(bus_name)] = get_bus_volume(bus_name)

	return {
		"audio": audio_out,
		"video": {
			"window_mode": _window_mode,
			"vsync_enabled": _vsync_enabled,
			"max_fps": _max_fps,
			"resolution_width": _resolution.x,
			"resolution_height": _resolution.y,
		},
		"camera": {
			"fov": _fov,
			"headbob_strength": _headbob_strength,
		},
		"controls": _serialize_all_bindings(),
		"look": {
			"mouse_sensitivity": _mouse_sensitivity,
			"joy_sensitivity": _joy_sensitivity,
			"invert_x": _invert_look_x,
			"invert_y": _invert_look_y,
		},
		"controller": {
			"deadzone": _joy_deadzone,
			"vibration": _vibration_enabled,
		},
		"general": {
			"ui_scale": _ui_scale,
			"locale": _locale,
			"subtitles_enabled": _subtitles_enabled,
			"subtitle_size": _subtitle_size,
			"pause_on_focus_loss": _pause_on_focus_loss,
			"mute_on_focus_loss": _mute_on_focus_loss,
			"reduce_fps_on_focus_loss": _reduce_fps_on_focus_loss,
		},
	}


## JSON stores every number as a float, so everything is cast back to its real
## type here. Missing keys (older settings files) fall back to defaults.
func load_save_data(data : Dictionary) -> void:
	var was_suppressed : bool = _suppress_save
	_suppress_save = true

	var audio_data : Dictionary = data.get("audio", {})
	for bus_name in audio_buses:
		set_bus_volume(bus_name, float(audio_data.get(String(bus_name), default_bus_volume)))

	var video_data : Dictionary = data.get("video", {})
	_window_mode = clampi(int(video_data.get("window_mode", default_window_mode)), 0, WindowMode.size() - 1) as WindowMode
	_vsync_enabled = bool(video_data.get("vsync_enabled", default_vsync_enabled))
	_max_fps = maxi(int(video_data.get("max_fps", default_max_fps)), 0)
	_resolution = _fit_resolution(Vector2i(
		int(video_data.get("resolution_width", default_resolution.x)),
		int(video_data.get("resolution_height", default_resolution.y))
	))
	_apply_video_settings()

	var camera_data : Dictionary = data.get("camera", {})
	set_fov(float(camera_data.get("fov", default_fov)))
	set_headbob_strength(float(camera_data.get("headbob_strength", default_headbob_strength)))

	_deserialize_all_bindings(data.get("controls", {}))

	var look_data : Dictionary = data.get("look", {})
	set_mouse_sensitivity(float(look_data.get("mouse_sensitivity", default_mouse_sensitivity)))
	set_joy_sensitivity(float(look_data.get("joy_sensitivity", default_joy_sensitivity)))
	set_invert_look_x(bool(look_data.get("invert_x", default_invert_look_x)))
	set_invert_look_y(bool(look_data.get("invert_y", default_invert_look_y)))

	var controller_data : Dictionary = data.get("controller", {})
	set_joy_deadzone(float(controller_data.get("deadzone", default_joy_deadzone)))
	set_vibration_enabled(bool(controller_data.get("vibration", default_vibration_enabled)))

	var general_data : Dictionary = data.get("general", {})
	set_ui_scale(float(general_data.get("ui_scale", default_ui_scale)))
	set_locale(str(general_data.get("locale", "")))
	set_subtitles_enabled(bool(general_data.get("subtitles_enabled", default_subtitles_enabled)))
	set_subtitle_size(clampi(int(general_data.get("subtitle_size", default_subtitle_size)), 0, SubtitleSize.size() - 1) as SubtitleSize)
	set_pause_on_focus_loss(bool(general_data.get("pause_on_focus_loss", default_pause_on_focus_loss)))
	set_mute_on_focus_loss(bool(general_data.get("mute_on_focus_loss", default_mute_on_focus_loss)))
	set_reduce_fps_on_focus_loss(bool(general_data.get("reduce_fps_on_focus_loss", default_reduce_fps_on_focus_loss)))

	_suppress_save = was_suppressed
	if debug: print("SettingsManager: loaded and applied saved settings")
	settings_applied.emit()

#-----------------#
# Private Methods #
#-----------------#

func _set_all_to_defaults() -> void:
	_window_mode = default_window_mode
	_vsync_enabled = default_vsync_enabled
	_max_fps = default_max_fps
	_resolution = _fit_resolution(default_resolution)
	_fov = default_fov
	_headbob_strength = default_headbob_strength
	_mouse_sensitivity = default_mouse_sensitivity
	_joy_sensitivity = default_joy_sensitivity
	_invert_look_x = default_invert_look_x
	_invert_look_y = default_invert_look_y
	_joy_deadzone = default_joy_deadzone
	_vibration_enabled = default_vibration_enabled
	_ui_scale = default_ui_scale
	_locale = ""
	_subtitles_enabled = default_subtitles_enabled
	_subtitle_size = default_subtitle_size
	_pause_on_focus_loss = default_pause_on_focus_loss
	_mute_on_focus_loss = default_mute_on_focus_loss
	_reduce_fps_on_focus_loss = default_reduce_fps_on_focus_loss
	for bus_name in audio_buses:
		_bus_volumes[bus_name] = default_bus_volume


func _queue_save() -> void:
	if _suppress_save or not auto_save or _save_timer == null:
		return
	_save_timer.start(maxf(auto_save_delay, 0.01))


func _apply_video_settings() -> void:
	match _window_mode:
		WindowMode.WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			_apply_window_size()
		WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WindowMode.BORDERLESS_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			_apply_window_size()

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if _vsync_enabled else DisplayServer.VSYNC_DISABLED
	)
	_apply_fps_cap()

	if debug: print("SettingsManager: applied video (mode %s, vsync %s, max_fps %d)" % [WindowMode.keys()[_window_mode], _vsync_enabled, _max_fps])
	video_settings_changed.emit()


func _apply_interface_settings() -> void:
	get_tree().root.content_scale_factor = _ui_scale
	TranslationServer.set_locale(_locale if not _locale.is_empty() else OS.get_locale())


## Applies the player's Max FPS, or [member unfocused_max_fps] while unfocused
## with the option on. Never raises the cap: if Max FPS is already lower (and
## not 0 = unlimited), that lower value is kept.
func _apply_fps_cap() -> void:
	var cap : int = _max_fps
	if _is_unfocused and _reduce_fps_on_focus_loss and unfocused_max_fps > 0:
		cap = unfocused_max_fps if _max_fps == 0 else mini(_max_fps, unfocused_max_fps)
	Engine.max_fps = cap


func _on_focus_lost() -> void:
	_is_unfocused = true
	_apply_fps_cap()
	if _pause_on_focus_loss and GamestateManager.is_state(GamestateManager.GameState.PLAYING):
		if debug: print("SettingsManager: focus lost, pausing")
		GamestateManager.change_state(GamestateManager.GameState.PAUSED)
	if _mute_on_focus_loss and AudioServer.bus_count > 0:
		_muted_for_focus = true
		AudioServer.set_bus_mute(0, true)


func _on_focus_gained() -> void:
	_is_unfocused = false
	_apply_fps_cap()
	if _muted_for_focus:
		_restore_focus_mute()


func _restore_focus_mute() -> void:
	_muted_for_focus = false
	if AudioServer.bus_count > 0:
		var master_volume : float = get_bus_volume(AudioServer.get_bus_name(0))
		AudioServer.set_bus_mute(0, is_zero_approx(master_volume))


func _on_bus_layout_changed() -> void:
	# Re-apply stored volumes so newly added buses pick up a value and any
	# bus whose volume was reset by the layout change gets it back.
	var was_suppressed : bool = _suppress_save
	_suppress_save = true
	for bus_name in audio_buses:
		set_bus_volume(bus_name, _bus_volumes.get(bus_name, default_bus_volume))
	_suppress_save = was_suppressed
	audio_buses_changed.emit()


func _on_bus_renamed(_bus_index : int, old_name : StringName, new_name : StringName) -> void:
	if _bus_volumes.has(old_name):
		_bus_volumes[new_name] = _bus_volumes[old_name]
		_bus_volumes.erase(old_name)
	audio_buses_changed.emit()


## Resizes and re-centers the window, but only when the size actually changes,
## so toggling unrelated video settings doesn't make the window jump.
func _apply_window_size() -> void:
	var window : Window = get_tree().root
	if window.size == _resolution:
		return
	window.size = _resolution
	var screen : int = window.current_screen
	var screen_rect : Rect2i = DisplayServer.screen_get_usable_rect(screen)
	window.position = screen_rect.position + Vector2i((Vector2(screen_rect.size - _resolution) * 0.5).floor())


## Usable size of the window's screen. Falls back to a huge size when the
## screen is unknown (headless), so nothing gets filtered out.
func _get_screen_size() -> Vector2i:
	var size : Vector2i = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	if size.x <= 0 or size.y <= 0:
		return Vector2i(1 << 30, 1 << 30)
	return size


## Returns [param size] if it fits the screen, otherwise the largest
## [member available_resolutions] entry that does.
func _fit_resolution(size : Vector2i) -> Vector2i:
	var screen_size : Vector2i = _get_screen_size()
	if size.x > 0 and size.y > 0 and size.x <= screen_size.x and size.y <= screen_size.y:
		return size
	var fitting : Array[Vector2i] = get_available_resolutions()
	return fitting.back() if not fitting.is_empty() else size


func _capture_default_bindings() -> void:
	for action in InputMap.get_actions():
		_default_bindings[action] = InputMap.action_get_events(action).duplicate()


func _key_code(event : InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode


func _is_controller_event(event : InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


## Index of [param action]'s first event from the same device family as
## [param event], or the end of the list if it has none.
func _find_slot_for_event(action : StringName, event : InputEvent) -> int:
	var events : Array[InputEvent] = InputMap.action_get_events(action)
	var wants_controller : bool = _is_controller_event(event)
	for i in events.size():
		if _is_controller_event(events[i]) == wants_controller:
			return i
	return events.size()


## Replaces (or appends) the event at [param slot_index] while keeping the
## order of every other event.
func _set_event_at(action : StringName, slot_index : int, event : InputEvent) -> void:
	var events : Array[InputEvent] = InputMap.action_get_events(action)
	if slot_index < events.size():
		events[slot_index] = event
	else:
		events.append(event)
	InputMap.action_erase_events(action)
	for e in events:
		InputMap.action_add_event(action, e)


func _serialize_all_bindings() -> Dictionary:
	var serialized : Dictionary = {}
	for action in get_remappable_actions():
		var events_data : Array = []
		for event in InputMap.action_get_events(action):
			var event_data := _serialize_input_event(event)
			if not event_data.is_empty():
				events_data.append(event_data)
		serialized[String(action)] = events_data
	return serialized


func _deserialize_all_bindings(data : Dictionary) -> void:
	for action_key in data.keys():
		var action := StringName(action_key)
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		for event_data in data[action_key]:
			if not event_data is Dictionary:
				continue
			var event := _deserialize_input_event(event_data)
			if event != null:
				InputMap.action_add_event(action, event)
		keybind_changed.emit(action, InputMap.action_get_events(action))


func _serialize_input_event(event : InputEvent) -> Dictionary:
	if event is InputEventKey:
		return {"type": "key", "physical_keycode": _key_code(event)}
	if event is InputEventMouseButton:
		return {"type": "mouse_button", "button_index": event.button_index}
	if event is InputEventJoypadButton:
		return {"type": "joy_button", "button_index": event.button_index}
	if event is InputEventJoypadMotion:
		return {"type": "joy_motion", "axis": event.axis, "axis_value": event.axis_value}
	# Unsupported event type — extend this method to serialize additional types.
	return {}


func _deserialize_input_event(data : Dictionary) -> InputEvent:
	match str(data.get("type", "")):
		"key":
			var event := InputEventKey.new()
			event.physical_keycode = int(data.get("physical_keycode", KEY_NONE)) as Key
			return event
		"mouse_button":
			var event := InputEventMouseButton.new()
			event.button_index = int(data.get("button_index", MOUSE_BUTTON_NONE)) as MouseButton
			return event
		"joy_button":
			var event := InputEventJoypadButton.new()
			event.button_index = int(data.get("button_index", 0)) as JoyButton
			return event
		"joy_motion":
			var event := InputEventJoypadMotion.new()
			event.axis = int(data.get("axis", 0)) as JoyAxis
			event.axis_value = float(data.get("axis_value", 1.0))
			return event
	return null
