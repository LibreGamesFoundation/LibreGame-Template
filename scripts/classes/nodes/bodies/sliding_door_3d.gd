class_name SlidingDoor3D
extends AnimatableBody3D
## A door that slides by [member open_offset] when opened. Optionally locked
## behind an [InventoryItem] (keycard) that the opener must carry.

signal opened()
signal closed()
signal access_denied(entity : EntityBody3D)

@export var open_offset : Vector3 = Vector3(0, 3.2, 0)
@export var duration : float = 0.8
@export var start_open : bool = false
## If set, only entities whose Inventory holds this item can open the door.
@export var required_item : InventoryItem
## Close again automatically after this many seconds. 0 = stay open.
@export var auto_close_delay : float = 0.0

var is_open : bool = false

var _closed_position : Vector3
var _tween : Tween


func _ready() -> void:
	_closed_position = position
	if start_open:
		position = _closed_position + open_offset
		is_open = true


## True if [param entity] may open this door (has the key, or none is needed).
func can_open(entity : EntityBody3D) -> bool:
	if required_item == null:
		return true
	return entity != null and entity.inventory != null and entity.inventory.has_item(required_item)


## Opens the door if [param entity] is allowed to. Returns false when denied.
func try_open(entity : EntityBody3D) -> bool:
	if not can_open(entity):
		access_denied.emit(entity)
		return false
	open()
	return true


func open() -> void:
	if is_open:
		return
	is_open = true
	_move_to(_closed_position + open_offset)
	opened.emit()
	if auto_close_delay > 0.0:
		await get_tree().create_timer(auto_close_delay).timeout
		if is_open:
			close()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_move_to(_closed_position)
	closed.emit()


func _move_to(target_position : Vector3) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(self, ^"position", target_position, duration)
