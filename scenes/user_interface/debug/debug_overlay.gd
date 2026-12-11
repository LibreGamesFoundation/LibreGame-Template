class_name DebugOverlay
extends MarginContainer
## On-screen debug overlay: performance, game state, player and system info.
##
## Press the [code]debug_toggle_overlay[/code] action (F3 by default) to cycle
## Hidden -> FPS only -> Full. Works while paused. Disabled in release builds
## unless [member enabled_in_release] is on.
##
## Any script can add its own lines, even before the overlay exists:
## [codeblock]
## DebugOverlay.watch("Ammo", func() -> Variant: return ammo)   # polled
## DebugOverlay.set_value("Last hit", "Goblin (12 dmg)")        # one-off value
## DebugOverlay.unwatch("Ammo")
## [/codeblock]
## Watches whose callable's object has been freed are removed automatically.

enum Mode {
	HIDDEN,
	FPS_ONLY,
	FULL,
}

const TOGGLE_ACTION = &"debug_toggle_overlay"
## Group the player body is expected to be in. [PlayerBody3D] joins it.
const PLAYER_GROUP = &"player"

@export var start_mode : Mode = Mode.HIDDEN
## Remember the last mode between runs (stored in user://debug_overlay.cfg).
@export var remember_mode : bool = true
## Allow the overlay in exported release builds.
@export var enabled_in_release : bool = false
## Seconds between text refreshes. The frame-time graph updates every frame.
@export var update_interval : float = 0.1
@export var font_size : int = 17
@export_group("Sections")
@export var show_performance : bool = true
@export var show_game : bool = true
@export var show_player : bool = true
@export var show_system : bool = true
@export var show_custom : bool = true

@export_group("References")
@export var info_label : RichTextLabel
@export var graph : Control
@export var panel : Control

## Custom lines: label -> Callable (polled) or any other value (shown as-is).
static var _watches : Dictionary = {}

var mode : Mode = Mode.HIDDEN:
	set = set_mode

var _time_until_update : float = 0.0
var _frame_times : PackedFloat32Array = []
var _player : Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_mouse_ignore_recursive(self)
	_apply_font()
	graph.draw.connect(_draw_graph)
	if not OS.is_debug_build() and not enabled_in_release:
		mode = Mode.HIDDEN
		set_process(false)
		set_process_unhandled_input(false)
		return
	mode = _load_mode() if remember_mode else start_mode


func _unhandled_input(event : InputEvent) -> void:
	if InputMap.has_action(TOGGLE_ACTION) and event.is_action_pressed(TOGGLE_ACTION):
		mode = ((mode + 1) % Mode.size()) as Mode
		if remember_mode:
			_save_mode()
		get_viewport().set_input_as_handled()


func _process(delta : float) -> void:
	if mode == Mode.HIDDEN:
		return

	_frame_times.append(delta * 1000.0)
	var max_samples : int = 180
	if _frame_times.size() > max_samples:
		_frame_times = _frame_times.slice(_frame_times.size() - max_samples)
	graph.queue_redraw()

	_time_until_update -= delta
	if _time_until_update > 0.0:
		return
	_time_until_update = update_interval
	info_label.text = _build_text()

#----------------#
# Public Methods #
#----------------#

## Adds or replaces a custom line. [param source] may be a [Callable] (called
## on every refresh) or any value (shown as-is until changed or unwatched).
static func watch(label : String, source : Variant) -> void:
	_watches[label] = source


## Shorthand for a one-off value, e.g. the last event that happened.
static func set_value(label : String, value : Variant) -> void:
	_watches[label] = value


static func unwatch(label : String) -> void:
	_watches.erase(label)


static func clear_watches() -> void:
	_watches.clear()


func set_mode(new_mode : Mode) -> void:
	mode = new_mode
	visible = mode != Mode.HIDDEN
	if graph != null:
		graph.visible = mode == Mode.FULL
	_frame_times.clear()
	_time_until_update = 0.0
	if info_label != null and visible:
		info_label.text = _build_text()

#-----------------#
# Private Methods #
#-----------------#

func _build_text() -> String:
	var fps : float = Performance.get_monitor(Performance.TIME_FPS)
	var fps_line : String = "[b][color=%s]%d FPS[/color][/b]  %.2f ms" % [_fps_color(fps), roundi(fps), 1000.0 / maxf(fps, 1.0)]
	if mode == Mode.FPS_ONLY:
		return fps_line

	var lines : PackedStringArray = [fps_line]

	if show_performance:
		lines.append(_header("Performance"))
		lines.append(_row("Process", "%.2f ms" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)))
		lines.append(_row("Physics", "%.2f ms" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)))
		lines.append(_row("Draw calls", str(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))))
		lines.append(_row("Objects", str(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))))
		lines.append(_row("Primitives", _format_count(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))))
		lines.append(_row("VRAM", String.humanize_size(int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))))
		lines.append(_row("RAM (static)", String.humanize_size(int(Performance.get_monitor(Performance.MEMORY_STATIC)))))
		var orphans : int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var orphan_text : String = "" if orphans == 0 else "  [color=orange](%d orphan)[/color]" % orphans
		lines.append(_row("Nodes", str(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))) + orphan_text))
		lines.append(_row("Physics bodies", str(int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))))

	if show_game:
		lines.append(_header("Game"))
		lines.append(_row("State", GamestateManager.GameState.keys()[GamestateManager.current_state]))
		lines.append(_row("Tree paused", _yes_no(get_tree().paused)))
		lines.append(_row("Level", _get_level_name()))
		lines.append(_row("Time scale", "%.2fx" % Engine.time_scale))
		lines.append(_row("Mouse", ["Visible", "Hidden", "Captured", "Confined", "Confined hidden"][Input.mouse_mode]))
		var window : Window = get_tree().root
		lines.append(_row("Window", "%d × %d  (UI %d%%)" % [window.size.x, window.size.y, roundi(window.content_scale_factor * 100.0)]))

	if show_player:
		lines.append(_header("Player"))
		var player : Node3D = _get_player()
		if player == null:
			lines.append("[color=gray]No player in the scene[/color]")
		else:
			lines.append_array(_player_lines(player))

	if show_custom and not _watches.is_empty():
		lines.append(_header("Watches"))
		lines.append_array(_watch_lines())

	if show_system:
		lines.append(_header("System"))
		lines.append(_row("Godot", Engine.get_version_info().string))
		lines.append(_row("Renderer", RenderingServer.get_current_rendering_method()))
		lines.append(_row("GPU", RenderingServer.get_video_adapter_name()))
		lines.append(_row("OS", "%s%s" % [OS.get_name(), " (debug)" if OS.is_debug_build() else ""]))

	return "\n".join(lines)


func _player_lines(player : Node3D) -> PackedStringArray:
	var lines : PackedStringArray = []
	var pos : Vector3 = player.global_position
	lines.append(_row("Position", "%.2f, %.2f, %.2f" % [pos.x, pos.y, pos.z]))

	if player is CharacterBody3D:
		var body : CharacterBody3D = player
		var vel : Vector3 = body.velocity
		var horizontal : float = Vector2(vel.x, vel.z).length()
		lines.append(_row("Velocity", "%.2f, %.2f, %.2f" % [vel.x, vel.y, vel.z]))
		lines.append(_row("Speed", "%.2f m/s  (vertical %.2f)" % [horizontal, vel.y]))
		lines.append(_row("On floor", _yes_no(body.is_on_floor())))

	if player is EntityBody3D:
		var entity : EntityBody3D = player
		if entity.movement_state_machine != null and entity.movement_state_machine.current_state != null:
			lines.append(_row("Move state", entity.movement_state_machine.current_state.name))
		if entity.action_state_machine != null and entity.action_state_machine.current_state != null:
			lines.append(_row("Action state", entity.action_state_machine.current_state.name))
		if entity.health_resource != null:
			lines.append(_row("Health", _resource_text(entity.health_resource)))
		if entity.stamina_resource != null:
			lines.append(_row("Stamina", _resource_text(entity.stamina_resource)))
	return lines


func _watch_lines() -> PackedStringArray:
	var lines : PackedStringArray = []
	for label in _watches.keys():
		var source : Variant = _watches[label]
		var value : Variant = source
		if source is Callable:
			var callable : Callable = source
			if not callable.is_valid():
				_watches.erase(label)
				continue
			value = callable.call()
		lines.append(_row(str(label), _format_value(value)))
	return lines


func _format_value(value : Variant) -> String:
	match typeof(value):
		TYPE_FLOAT:
			return "%.3f" % value
		TYPE_VECTOR2:
			return "%.2f, %.2f" % [value.x, value.y]
		TYPE_VECTOR3:
			return "%.2f, %.2f, %.2f" % [value.x, value.y, value.z]
		TYPE_BOOL:
			return _yes_no(value)
	return str(value)


func _resource_text(resource : ResourceNode) -> String:
	var pct : float = resource.get_percentage()
	var color : String = "lime" if pct > 0.5 else ("yellow" if pct > 0.25 else "red")
	return "[color=%s]%.0f / %.0f[/color]" % [color, resource.current_resource_quantity, resource.max_resource_quantity]


func _get_player() -> Node3D:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	_player = get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
	return _player


func _get_level_name() -> String:
	for root : Node in [Ref.level_root_3d, Ref.level_root_2d]:
		if root != null and root.get_child_count() > 0:
			var level : Node = root.get_child(0)
			return level.scene_file_path.get_file() if not level.scene_file_path.is_empty() else String(level.name)
	return "—"


func _header(title : String) -> String:
	return "\n[b][color=#8ab4f8]%s[/color][/b]" % title


## Key padded to a fixed width so values line up in the monospace font.
func _row(key : String, value : String) -> String:
	return "[color=#bbbbbb]%s[/color] %s" % [(key + ":").rpad(15), value]


func _yes_no(value : bool) -> String:
	return "[color=lime]yes[/color]" if value else "[color=gray]no[/color]"


func _fps_color(fps : float) -> String:
	if fps >= 55.0:
		return "lime"
	if fps >= 30.0:
		return "yellow"
	return "red"


func _format_count(value : float) -> String:
	if value >= 1_000_000.0:
		return "%.2fM" % (value / 1_000_000.0)
	if value >= 1_000.0:
		return "%.1fk" % (value / 1_000.0)
	return str(int(value))


## Frame-time graph. Guide lines at 60 FPS (16.7 ms) and 30 FPS (33.3 ms).
func _draw_graph() -> void:
	var graph_size : Vector2 = graph.size
	graph.draw_rect(Rect2(Vector2.ZERO, graph_size), Color(0, 0, 0, 0.35))
	var max_ms : float = 50.0
	for target_ms : float in [16.67, 33.33]:
		var y : float = graph_size.y - (target_ms / max_ms) * graph_size.y
		graph.draw_line(Vector2(0, y), Vector2(graph_size.x, y), Color(1, 1, 1, 0.25), 1.0)

	var count : int = _frame_times.size()
	if count < 2:
		return
	var step : float = graph_size.x / float(maxi(count - 1, 1))
	var points : PackedVector2Array = []
	var colors : PackedColorArray = []
	for i in count:
		var ms : float = _frame_times[i]
		points.append(Vector2(i * step, graph_size.y - clampf(ms / max_ms, 0.0, 1.0) * graph_size.y))
		colors.append(Color.LIME if ms <= 18.0 else (Color.YELLOW if ms <= 34.0 else Color.RED))
	graph.draw_polyline_colors(points, colors, 2.0)


const _CONFIG_PATH = "user://debug_overlay.cfg"


func _load_mode() -> Mode:
	var config := ConfigFile.new()
	if config.load(_CONFIG_PATH) != OK:
		return start_mode
	return clampi(int(config.get_value("overlay", "mode", start_mode)), 0, Mode.size() - 1) as Mode


func _save_mode() -> void:
	var config := ConfigFile.new()
	config.set_value("overlay", "mode", mode)
	config.save(_CONFIG_PATH)


func _apply_font() -> void:
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["monospace", "DejaVu Sans Mono", "Consolas", "Menlo", "Courier New"])
	var bold := SystemFont.new()
	bold.font_names = mono.font_names
	bold.font_weight = 700
	info_label.add_theme_font_override(&"normal_font", mono)
	info_label.add_theme_font_override(&"bold_font", bold)
	info_label.add_theme_font_size_override(&"normal_font_size", font_size)
	info_label.add_theme_font_size_override(&"bold_font_size", font_size)


func _set_mouse_ignore_recursive(node : Node) -> void:
	for child in node.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_mouse_ignore_recursive(child)
