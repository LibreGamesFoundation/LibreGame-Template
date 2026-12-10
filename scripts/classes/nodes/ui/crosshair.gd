class_name CrosshairComponent
extends CenterContainer

@export var dot_radius : float = 1.0
@export var dot_color : Color = Color.WHITE
@export var outline_enabled : bool = false
@export var outline_color : Color = Color.BLACK
@export var outline_radius : float = .2

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	queue_redraw()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _draw() -> void:
	if outline_enabled: draw_circle(Vector2(0,0), dot_radius+outline_radius, outline_color)
	draw_circle(Vector2(0,0), dot_radius, dot_color)
