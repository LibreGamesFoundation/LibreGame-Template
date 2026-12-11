class_name EntityBody3D
extends CharacterBody3D
## Base body for players, enemies and NPCs.
##
## Wires [member health_resource] to a death flow: when health reaches zero,
## [method die] runs once, [member is_dead] becomes true and [signal died] fires.
## Override [method _on_died] / [method _on_revived] for entity-specific
## behaviour (ragdoll, drop loot, game over screen, ...).

signal died()
signal revived()
## Emitted whenever health drops, with the amount lost (positive number).
signal damaged(amount : float)

@export_group("Resources")
@export var health_resource : ResourceNode
@export var stamina_resource : ResourceNode
## Optional item storage (keys, pickups). Used by pickups and locked doors.
@export var inventory : Inventory

@export_group("State Machine")
@export var movement_state_machine : MovementStateMachine
@export var action_state_machine : ActionStateMachine

@export_category("Debug")
@export var debug : bool = false

var is_dead : bool = false


func _ready() -> void:
	if health_resource != null:
		health_resource.current_resource_quantity_changed.connect(_on_health_changed)
		health_resource.current_resource_quantity_at_min.connect(die)

#----------------#
# Public Methods #
#----------------#

## Walks up from [param node] (e.g. an InteractionComponent3D or Hurtbox3D) to
## the EntityBody3D that owns it. Returns null if there is none.
static func find_owning_entity(node : Node) -> EntityBody3D:
	while node != null and not node is EntityBody3D:
		node = node.get_parent()
	return node as EntityBody3D


## Kills this entity. Safe to call more than once; only the first call counts.
func die() -> void:
	if is_dead:
		return
	is_dead = true
	if debug: print("%s: died" % name)
	_set_state_machines_enabled(false)
	_on_died()
	died.emit()


## Brings this entity back with [param health_fraction] of its max health.
func revive(health_fraction : float = 1.0) -> void:
	if not is_dead:
		return
	is_dead = false
	if health_resource != null:
		# At least a sliver of health so the entity doesn't immediately die again.
		var fraction : float = clampf(health_fraction, 0.01, 1.0)
		health_resource.set_current_resource_quantity(health_resource.max_resource_quantity * fraction)
	if debug: print("%s: revived" % name)
	_set_state_machines_enabled(true)
	_on_revived()
	revived.emit()


## Deals [param amount] damage straight to [member health_resource].
func take_damage(amount : float) -> void:
	if is_dead or health_resource == null:
		return
	health_resource.change_current_resource_quantity(-absf(amount))

#-----------------------#
# Overridable callbacks #
#-----------------------#

## Called once when the entity dies, before [signal died] is emitted.
func _on_died() -> void:
	pass


## Called when the entity is revived, before [signal revived] is emitted.
func _on_revived() -> void:
	pass

#-----------------#
# Private Methods #
#-----------------#

func _on_health_changed(old_quantity : float, new_quantity : float) -> void:
	if new_quantity < old_quantity and not is_dead:
		damaged.emit(old_quantity - new_quantity)


func _set_state_machines_enabled(enabled : bool) -> void:
	for machine : Node in [movement_state_machine, action_state_machine]:
		if machine != null:
			machine.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
