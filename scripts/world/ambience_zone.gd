class_name AmbienceZone
extends Area3D
## Looping background sound that fades in while the kid is inside the zone and out when he
## leaves (ceiling fan inside the house, crickets in the street). Assign a stream in the
## Inspector (or from the level script). With no stream assigned it does nothing.

@export var stream: AudioStream
@export_flags_3d_physics var detect_mask: int = 2
@export var bus: StringName = &"Master"
@export var volume_db_on: float = -12.0
@export var volume_db_off: float = -60.0
@export var fade_time: float = 1.5

var _player_audio: AudioStreamPlayer
var _tween: Tween
var _inside_count: int = 0


func _ready() -> void:
	collision_layer = 0
	collision_mask = detect_mask
	monitoring = true
	monitorable = false
	if stream == null:
		return
	_player_audio = AudioStreamPlayer.new()
	_player_audio.stream = stream
	_player_audio.bus = bus
	_player_audio.volume_db = volume_db_off
	_player_audio.finished.connect(_player_audio.play)  # simple loop
	add_child(_player_audio)
	_player_audio.play()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_inside_count += 1
		_fade_to(volume_db_on)


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		_inside_count = maxi(_inside_count - 1, 0)
		if _inside_count == 0:
			_fade_to(volume_db_off)


func _fade_to(target_db: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_player_audio, "volume_db", target_db, fade_time)
