extends HBoxContainer
## A single row in the audio settings list: the bus name, a volume slider and
## a percentage readout.
##
## Instantiated per-bus by SettingsContainer via [method setup]. Communicates
## upward only via [signal volume_changed]; it has no knowledge of
## SettingsManager or AudioServer.

signal volume_changed(bus_name : StringName, linear_volume : float)

@export var name_label : Label
@export var volume_slider : HSlider
@export var value_label : Label

## Optional display-name overrides, e.g. [code]{&"SFX": "Sound Effects"}[/code].
## Buses not listed get " Volume" appended to their name.
@export var display_names : Dictionary = {}

var bus_name : StringName


func _ready() -> void:
	volume_slider.value_changed.connect(_on_slider_value_changed)

#----------------#
# Public Methods #
#----------------#

## Initializes this row for [param new_bus_name] at [param linear_volume] (0.0–1.0).
func setup(new_bus_name : StringName, linear_volume : float) -> void:
	bus_name = new_bus_name
	name = "%sHBox" % String(bus_name).validate_node_name()
	name_label.text = display_names.get(bus_name, "%s Volume" % bus_name)
	set_volume(linear_volume)


## Updates the slider and readout without emitting [signal volume_changed].
func set_volume(linear_volume : float) -> void:
	volume_slider.set_value_no_signal(linear_volume)
	_update_value_label(linear_volume)

#-----------------#
# Private Methods #
#-----------------#

func _on_slider_value_changed(value : float) -> void:
	_update_value_label(value)
	volume_changed.emit(bus_name, value)


func _update_value_label(value : float) -> void:
	if value_label != null:
		value_label.text = "%d%%" % roundi(value * 100.0)
