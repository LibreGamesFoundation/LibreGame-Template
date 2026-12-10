class_name SubtitleDisplay
extends MarginContainer
## Shows subtitle lines at the bottom of the screen, following the player's
## subtitle settings (on/off and size) from [code]SettingsManager[/code].
##
## Every instance joins the [constant GROUP] group, so any code can show a line
## without a reference to the node:
## [codeblock]
## SubtitleDisplay.say(get_tree(), "Who goes there?", 3.0)
## [/codeblock]

const GROUP = &"subtitle_display"

@export var label : Label
@export var panel : Control
## Seconds a line stays up when no duration is given.
@export var default_duration : float = 3.0

var _timer : Timer


func _ready() -> void:
	add_to_group(GROUP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(clear)
	add_child(_timer)
	SettingsManager.interface_settings_changed.connect(_apply_settings)
	_apply_settings()
	clear()

#----------------#
# Public Methods #
#----------------#

## Shows [param text] on every [SubtitleDisplay] in [param tree].
static func say(tree : SceneTree, text : String, duration : float = -1.0) -> void:
	tree.call_group(GROUP, &"show_line", text, duration)


## Shows [param text] for [param duration] seconds (or [member default_duration]
## if negative). Replaces any line already showing. Ignored while subtitles are off.
func show_line(text : String, duration : float = -1.0) -> void:
	if not SettingsManager.get_subtitles_enabled():
		return
	label.text = text
	panel.visible = not text.is_empty()
	_timer.start(default_duration if duration < 0.0 else duration)


func clear() -> void:
	label.text = ""
	panel.visible = false

#-----------------#
# Private Methods #
#-----------------#

func _apply_settings() -> void:
	label.add_theme_font_size_override(&"font_size", SettingsManager.get_subtitle_font_size())
	if not SettingsManager.get_subtitles_enabled():
		clear()
