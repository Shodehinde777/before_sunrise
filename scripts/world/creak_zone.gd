class_name CreakZone
extends Area3D
## A loose floorboard. A standing kid moving faster than min_speed makes it creak.
## A crouching (sneaking) kid never does. Creaks are broadcast to anything in the
## "noise_listeners" group (for example DetectionZone) and can play a sound.

signal creaked(world_position: Vector3, loudness: float)

@export_flags_3d_physics var detect_mask: int = 2
@export var min_speed: float = 2.0
@export var loudness: float = 1.0
@export var cooldown: float = 1.2
@export var noise_group: StringName = &"noise_listeners"
@export var creak_stream: AudioStream
@export var volume_db: float = 0.0
@export var pitch_variation: float = 0.08

var _cooldown_left: float = 0.0
var _audio: AudioStreamPlayer3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = detect_mask
	monitoring = true
	monitorable = false
	_audio = AudioStreamPlayer3D.new()
	_audio.stream = creak_stream
	_audio.volume_db = volume_db
	add_child(_audio)


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	if _cooldown_left > 0.0:
		return
	for body in get_overlapping_bodies():
		var player := body as Player
		if player == null:
			continue
		# Reads the player's crouch state (private var, read-only here).
		if bool(player.get("_is_crouching")):
			continue
		if not player.is_on_floor() or absf(player.velocity.x) < min_speed:
			continue
		_creak(player.global_position)
		return


func _creak(at: Vector3) -> void:
	_cooldown_left = cooldown
	if creak_stream != null:
		_audio.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
		_audio.play()
	get_tree().call_group(noise_group, "hear_noise", at, loudness)
	creaked.emit(at, loudness)
