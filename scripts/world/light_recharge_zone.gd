class_name LightRechargeZone
extends Area3D
## A patch of light (streetlamp, TV glow, hallway light, sunlight). While the player stands in it
## they recharge AND are exposed. Overlapping zones are reference-counted by the player.

@export var zone_active: bool = true : set = set_zone_active
@export_flags_3d_physics var detect_mask: int = 2
## Optional: a Light3D that is shown/hidden together with the zone (flickering lamps, TV off).
@export var linked_light: Light3D

var _inside: Array[Node3D] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = detect_mask
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_apply_linked_light()


func set_zone_active(value: bool) -> void:
	if value == zone_active:
		return
	zone_active = value
	if not is_node_ready():
		return
	for body in _inside:
		if is_instance_valid(body) and body.has_method("set_in_light"):
			body.set_in_light(value)
	_apply_linked_light()


func _on_body_entered(body: Node3D) -> void:
	if not body.has_method("set_in_light"):
		return
	_inside.append(body)
	if zone_active:
		body.set_in_light(true)


func _on_body_exited(body: Node3D) -> void:
	if not _inside.has(body):
		return
	_inside.erase(body)
	if zone_active and is_instance_valid(body):
		body.set_in_light(false)


func _apply_linked_light() -> void:
	if linked_light != null:
		linked_light.visible = zone_active
