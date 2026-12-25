class_name KeepsakePickup
extends Area3D
## A small glowing object the kid picks up with the interact key (F).
## No text prompt: it pulses softly and glows brighter when the kid is close.

signal collected(collector: Node3D)

@export var action_name: StringName = &"interact"
@export_flags_3d_physics var detect_mask: int = 2
@export var visual: MeshInstance3D
@export var glow_color: Color = Color(1.0, 0.85, 0.4)
@export var idle_glow: float = 0.6
@export var near_glow: float = 1.8
@export var pulse_hz: float = 0.5
@export_range(0.0, 1.0) var pulse_depth: float = 0.25
@export var glow_lerp_speed: float = 6.0
## Written onto the player with set_meta so later chapters can check it.
@export var player_meta_key: StringName = &"has_keepsake"
@export var pickup_stream: AudioStream
@export var pickup_volume_db: float = -4.0

var _player_in_range: Node3D = null
var _material: StandardMaterial3D
var _glow: float = 0.0
var _collected: bool = false
var _audio: AudioStreamPlayer


func _ready() -> void:
	collision_layer = 0
	collision_mask = detect_mask
	monitoring = true
	monitorable = false
	_ensure_action()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if visual != null:
		var existing := visual.material_override as StandardMaterial3D
		if existing != null:
			_material = existing.duplicate() as StandardMaterial3D
		else:
			_material = StandardMaterial3D.new()
		_material.emission_enabled = true
		_material.emission = glow_color
		visual.material_override = _material
	_glow = idle_glow

	if pickup_stream != null:
		_audio = AudioStreamPlayer.new()
		_audio.stream = pickup_stream
		_audio.volume_db = pickup_volume_db
		add_child(_audio)



func _process(delta: float) -> void:
	if _collected or _material == null:
		return
	var target: float = near_glow if _player_in_range != null else idle_glow
	_glow = lerpf(_glow, target, 1.0 - exp(-glow_lerp_speed * delta))
	var t: float = Time.get_ticks_msec() / 1000.0
	var pulse: float = 1.0 + sin(t * TAU * pulse_hz) * pulse_depth
	_material.emission_energy_multiplier = _glow * pulse


func _physics_process(_delta: float) -> void:
	if _collected or _player_in_range == null:
		return
	if Input.is_action_just_pressed(action_name):
		_collect()


func _collect() -> void:
	_collected = true
	var collector: Node3D = _player_in_range
	collector.set_meta(player_meta_key, true)
	if visual != null:
		visual.visible = false
	set_deferred("monitoring", false)
	if _audio != null:
		_audio.play()
	collected.emit(collector)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_player_in_range = body


func _on_body_exited(body: Node3D) -> void:
	if body == _player_in_range:
		_player_in_range = null


func _ensure_action() -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.25)
	if InputMap.action_get_events(action_name).is_empty():
		var e := InputEventKey.new()
		e.physical_keycode = KEY_F
		InputMap.action_add_event(action_name, e)
