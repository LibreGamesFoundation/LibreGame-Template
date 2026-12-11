class_name InputPrompt
extends RefCounted
## Turns input actions and events into player-facing text such as "E",
## "Left Mouse" or "A / Cross", following the player's current bindings.
##
## [codeblock]
## InputPrompt.get_action_text(&"interact")          # "E"
## InputPrompt.get_action_text(&"interact", true)    # "X / Square" (controller)
## InputPrompt.format(&"interact", "Open")           # "[E] Open"
## [/codeblock]
##
## [member last_device_was_controller] is kept up to date by anything that sees
## raw input (the player HUD does this via [method track_device]), so prompts
## can switch between keyboard and controller automatically.

const _BUTTON_NAMES = {
	JOY_BUTTON_A: "A / Cross", JOY_BUTTON_B: "B / Circle", JOY_BUTTON_X: "X / Square",
	JOY_BUTTON_Y: "Y / Triangle", JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB / L1", JOY_BUTTON_RIGHT_SHOULDER: "RB / R1",
	JOY_BUTTON_DPAD_UP: "D-Pad Up", JOY_BUTTON_DPAD_DOWN: "D-Pad Down",
	JOY_BUTTON_DPAD_LEFT: "D-Pad Left", JOY_BUTTON_DPAD_RIGHT: "D-Pad Right",
}

## True if the most recent meaningful input came from a controller.
static var last_device_was_controller : bool = false


## Updates [member last_device_was_controller] from [param event]. Returns true
## if the device type changed (so callers know to refresh their prompts).
static func track_device(event : InputEvent) -> bool:
	var is_controller : bool
	if event is InputEventJoypadButton:
		is_controller = true
	elif event is InputEventJoypadMotion:
		# Ignore stick noise / drift.
		if absf(event.axis_value) < 0.5:
			return false
		is_controller = true
	elif event is InputEventKey or event is InputEventMouseButton:
		is_controller = false
	elif event is InputEventMouseMotion and event.relative.length_squared() > 4.0:
		is_controller = false
	else:
		return false

	if is_controller == last_device_was_controller:
		return false
	last_device_was_controller = is_controller
	return true


static func is_controller_event(event : InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


## Text for the first binding of [param action] on the given device type
## (defaults to the last used device). Falls back to the other device type,
## then to "Unbound".
static func get_action_text(action : StringName, use_controller : Variant = null) -> String:
	if not InputMap.has_action(action):
		return "Unbound"
	var want_controller : bool = last_device_was_controller if use_controller == null else bool(use_controller)
	var fallback : String = ""
	for event in InputMap.action_get_events(action):
		if is_controller_event(event) == want_controller:
			return event_to_text(event)
		if fallback.is_empty():
			fallback = event_to_text(event)
	return fallback if not fallback.is_empty() else "Unbound"


## "[E] Open" style prompt for [param action] followed by [param verb].
static func format(action : StringName, verb : String, use_controller : Variant = null) -> String:
	return "[%s] %s" % [get_action_text(action, use_controller), verb]


## Player-facing name for a single input event.
static func event_to_text(event : InputEvent) -> String:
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
		return _BUTTON_NAMES.get(event.button_index, "Button %d" % event.button_index)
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
