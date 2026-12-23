class_name PowerUnlockTrigger
extends Area3D
## Walk in, gain a power. Place it where the story "forces" the discovery.

signal power_unlocked(power_name: String)

@export_enum("cloak", "blink", "telekinesis") var power_to_unlock: String = "cloak"
@export var one_shot: bool = true
@export_flags_3d_physics var detect_mask: int = 2

var _fired: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = detect_mask
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _fired and one_shot:
		return
	if not body.has_method("unlock_power"):
		return
	var newly_unlocked: bool = body.unlock_power(power_to_unlock)
	if newly_unlocked:
		power_unlocked.emit(power_to_unlock)
	if one_shot:
		_fired = true
		set_deferred("monitoring", false)
