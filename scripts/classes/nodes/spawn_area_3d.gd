#@icon("res://assets/components/SpawnArea3DNode.svg")
class_name SpawnArea3D
extends Area3DExt
## An area that hands out random spawn positions inside its collision shapes.
##
## Supports [CylinderShape3D], [SphereShape3D], [CapsuleShape3D] and [BoxShape3D].
## Positions are picked on the horizontal plane through each shape's center, in the
## shape's own space, so rotated and scaled shapes work too.

@export var default_spawn_difference : float = 1.0
@export_range(1, 32, 1) var spawn_attempts : int = 10

var collision_shapes : Array[CollisionShape3D]


func _ready() -> void:
	add_to_group("spawn_area")
	for child in get_children():
		if child is CollisionShape3D:
			collision_shapes.append(child)
	if collision_shapes.is_empty():
		push_warning("%s: SpawnArea3D has no CollisionShape3D children" % name)

#----------------#
# Public Methods #
#----------------#

## Returns a random position that is at least [param difference] away from every body
## currently inside the area. Falls back to a plain random position when no such spot
## is found within [member spawn_attempts].
func get_spawn_global_position(difference : float = default_spawn_difference) -> Vector3:
	var entity_positions := _get_all_entity_positions()
	if entity_positions.is_empty():
		return get_random_position_inbounds()

	for i in spawn_attempts:
		var attempt_position := get_random_position_inbounds()
		if _is_clear_of(attempt_position, entity_positions, difference):
			if debug: print("%s: spawn position %s after %d attempt(s)" % [name, attempt_position, i + 1])
			return attempt_position

	if debug: print("%s: no clear spawn position found, using a random one" % name)
	return get_random_position_inbounds()


## Returns a random global position inside one of the collision shapes.
func get_random_position_inbounds() -> Vector3:
	if collision_shapes.is_empty():
		return global_position

	var collision_node : CollisionShape3D = collision_shapes.pick_random()
	var local_point := _get_random_local_point(collision_node.shape)
	return collision_node.global_transform * local_point

#-----------------#
# Private Methods #
#-----------------#

# Returns a random point in the shape's local space, on the plane through its center.
func _get_random_local_point(shape : Shape3D) -> Vector3:
	if shape is BoxShape3D:
		var half_size : Vector3 = shape.size / 2.0
		return Vector3(randf_range(-half_size.x, half_size.x), 0.0, randf_range(-half_size.z, half_size.z))

	var radius := 0.0
	if shape is CylinderShape3D or shape is SphereShape3D or shape is CapsuleShape3D:
		radius = shape.radius
	else:
		push_warning("%s: unsupported spawn shape %s, using its center" % [name, shape])
		return Vector3.ZERO

	# Square root keeps points evenly spread over the disc instead of bunched in the middle.
	var distance := sqrt(randf()) * radius
	var angle := randf() * TAU
	return Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)


func _is_clear_of(point : Vector3, entity_positions : Array[Vector3], difference : float) -> bool:
	for entity_position in entity_positions:
		if entity_position.distance_to(point) <= difference:
			return false
	return true


func _get_all_entity_positions() -> Array[Vector3]:
	var entity_positions : Array[Vector3] = []
	if not monitoring:
		return entity_positions
	for entity in get_overlapping_bodies():
		entity_positions.append(entity.global_position)
	return entity_positions
