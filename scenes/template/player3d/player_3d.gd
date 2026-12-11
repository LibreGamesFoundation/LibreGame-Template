class_name PlayerBody3D
extends EntityBody3D
## First-person player body. Movement is driven by its MovementStateMachine;
## death disables input, plays a short camera collapse and then switches the
## game to [enum GamestateManager.GameState] GAME_OVER (which shows the death screen).

@export_group("Death")
## Falling below this world height kills the player (out-of-bounds safety net).
@export var fall_death_height : float = -50.0
## Seconds of the camera collapse before the death screen appears.
@export var death_screen_delay : float = 1.2
## How far the camera drops on death (metres).
@export var death_camera_drop : float = 0.9
## Camera roll on death (degrees).
@export var death_camera_roll : float = 35.0

@export_group("Pushing")
## How quickly pushed [RigidBody3D]s catch up to their target speed (0-1 per
## physics frame). 0 disables pushing.
@export_range(0.0, 1.0, 0.05) var push_strength : float = 0.35
## The player's "weight" when pushing. A body of the same mass moves at half
## the player's speed; lighter bodies keep up, heavier ones crawl.
@export var push_mass : float = 80.0
## Bodies heavier than this (kg) are treated as immovable by the player.
@export var max_push_mass : float = 200.0

@export_group("References")
## Camera rig animated on death. Defaults to the "CameraController3D" child.
@export var camera_controller : CameraController3D
## Look input, disabled on death. Defaults to the "AnalogCapture" child.
@export var analog_capture : AnalogCaptureNode
## Interaction, disabled on death. Defaults to the "InteractionComponent3D" child.
@export var interaction_component : InteractionComponent3D

var _input_dir : Vector2 = Vector2.ZERO
var _movement_velocity : Vector3 = Vector3.ZERO


func _ready() -> void:
	super._ready()
	# Lets other systems (e.g. DebugOverlay, PlayerHUD) find the player without a reference.
	add_to_group(&"player")
	if camera_controller == null:
		camera_controller = get_node_or_null(^"CameraController3D")
	if analog_capture == null:
		analog_capture = get_node_or_null(^"AnalogCapture")
	if interaction_component == null:
		interaction_component = get_node_or_null(^"InteractionComponent3D")
	GamestateManager.change_state(GamestateManager.GameState.PLAYING)


func _physics_process(_delta : float) -> void:
	if not is_dead and global_position.y < fall_death_height:
		if debug: print("%s: fell out of the world" % name)
		die()

#----------------#
# Public Methods #
#----------------#

func update_rotation(rotation_input : Vector3) -> void:
	global_transform.basis = Basis.from_euler(rotation_input)


func update_gravity(delta : float) -> void:
	velocity += get_gravity() * delta


func update_input(speed : float, acceleration : float, deceleration : float) -> void:
	# Get Direction based on Input
	_input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")

	var direction : Vector3
	var current_velocity : Vector2

	current_velocity = Vector2(_movement_velocity.x, _movement_velocity.z)
	direction = (transform.basis * Vector3(_input_dir.x, 0, _input_dir.y)).normalized()

	if direction:
		current_velocity = lerp(current_velocity, Vector2(direction.x, direction.z) * speed, acceleration)
	else:
		current_velocity = current_velocity.move_toward(Vector2.ZERO, deceleration)

	_movement_velocity = Vector3(current_velocity.x, velocity.y, current_velocity.y)
	velocity = _movement_velocity

	# Doesn't Print if Velocity == 0
	if debug && velocity: print("Player Velocity: ", velocity)


func update_velocity() -> void:
	# CharacterBody3D treats rigid bodies like walls; remember how fast we were
	# going so the push reflects the intended movement, not the blocked result.
	var intended_velocity : Vector3 = velocity
	move_and_slide()
	_push_rigid_bodies(intended_velocity)

#-----------------#
# Private Methods #
#-----------------#

## Pushes every RigidBody3D hit during the last move_and_slide(). Instead of a
## fixed impulse (which launches light objects), each body is nudged toward a
## target speed: the player's speed, scaled down by the body's mass. Bodies we
## are standing on (upward normals) aren't pushed.
func _push_rigid_bodies(intended_velocity : Vector3) -> void:
	if push_strength <= 0.0:
		return
	var horizontal_speed : float = Vector2(intended_velocity.x, intended_velocity.z).length()
	if horizontal_speed < 0.1:
		return
	var pushed : Array[RigidBody3D] = []
	for i in get_slide_collision_count():
		var collision : KinematicCollision3D = get_slide_collision(i)
		var body : RigidBody3D = collision.get_collider() as RigidBody3D
		if body == null or pushed.has(body) or body.freeze or body.mass > max_push_mass:
			continue
		var normal : Vector3 = collision.get_normal()
		if normal.y > 0.7:
			continue # Standing on it.
		pushed.append(body)
		var direction : Vector3 = Vector3(-normal.x, 0.0, -normal.z).normalized()
		var target_speed : float = horizontal_speed * push_mass / (push_mass + body.mass)
		var current_speed : float = body.linear_velocity.dot(direction)
		if current_speed >= target_speed:
			continue
		var impulse : Vector3 = direction * (target_speed - current_speed) * body.mass * push_strength
		# Push slightly below the centre so tall objects slide rather than topple.
		var offset : Vector3 = collision.get_position() - body.global_position
		offset.y = minf(offset.y, 0.0)
		body.apply_impulse(impulse, offset)

#-----------------------#
# EntityBody3D overrides #
#-----------------------#

func _on_died() -> void:
	velocity = Vector3.ZERO
	_movement_velocity = Vector3.ZERO
	for node : Node in [camera_controller, analog_capture, interaction_component]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED

	if camera_controller != null:
		var tween : Tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(camera_controller, ^"position:y", camera_controller.position.y - death_camera_drop, death_screen_delay * 0.7)
		tween.tween_property(camera_controller, ^"rotation:z", deg_to_rad(death_camera_roll), death_screen_delay * 0.7)

	await get_tree().create_timer(death_screen_delay).timeout
	if is_dead and is_inside_tree():
		GamestateManager.change_state(GamestateManager.GameState.GAME_OVER)


func _on_revived() -> void:
	for node : Node in [camera_controller, analog_capture, interaction_component]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_INHERIT
	if camera_controller != null:
		camera_controller.rotation.z = 0.0
		camera_controller.position.y += death_camera_drop
