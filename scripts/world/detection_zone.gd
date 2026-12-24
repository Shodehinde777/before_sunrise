class_name DetectionZone
extends Area3D
## "Someone might see you here." Awareness only rises while the zone is WATCHING
## (always, or for alert_duration seconds after hearing a noise) AND the kid is exposed
## (standing in light and not cloaked). Reach 1.0 and the kid is spotted and sent back.
## Diegetic feedback: an optional light (e.g. light spilling from under a door) that
## brightens when alert and flares as awareness builds. No UI.

signal alert_changed(active: bool)
signal awareness_changed(value: float)
signal player_spotted(player: Node3D)

@export_flags_3d_physics var detect_mask: int = 2
@export var always_watching: bool = false
@export var hearing_range: float = 12.0
@export var alert_duration: float = 5.0
@export var awareness_rise_per_second: float = 0.7
@export var awareness_fall_per_second: float = 0.5
## World-space position the kid is returned to when spotted (instant, INSIDE-style).
@export var respawn_position: Vector3 = Vector3.ZERO
@export var spill_light: Light3D
@export var spill_energy_idle: float = 0.0
@export var spill_energy_alert: float = 0.7
@export var spill_energy_spotted: float = 4.0
@export var spill_lerp_speed: float = 8.0

var awareness: float = 0.0

var _alert_left: float = 0.0
var _was_watching: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = detect_mask
	monitoring = true
	monitorable = false
	add_to_group("noise_listeners")
	if spill_light != null:
		spill_light.light_energy = spill_energy_idle


## Called by CreakZone (or any future noise source) through the "noise_listeners" group.
func hear_noise(source_position: Vector3, loudness: float) -> void:
	if global_position.distance_to(source_position) <= hearing_range * loudness:
		_alert_left = alert_duration


func _physics_process(delta: float) -> void:
	_alert_left = maxf(_alert_left - delta, 0.0)
	var watching: bool = always_watching or _alert_left > 0.0
	if watching != _was_watching:
		_was_watching = watching
		alert_changed.emit(watching)

	var seen_player: Player = null
	if watching:
		for body in get_overlapping_bodies():
			var candidate := body as Player
			if candidate != null and candidate.is_exposed:
				seen_player = candidate
				break

	var previous: float = awareness
	if seen_player != null:
		awareness = minf(awareness + awareness_rise_per_second * delta, 1.0)
	else:
		awareness = maxf(awareness - awareness_fall_per_second * delta, 0.0)
	if not is_equal_approx(previous, awareness):
		awareness_changed.emit(awareness)

	_update_spill(delta, watching)

	if seen_player != null and awareness >= 1.0:
		_spot(seen_player)


func _update_spill(delta: float, watching: bool) -> void:
	if spill_light == null:
		return
	var base: float = spill_energy_alert if watching else spill_energy_idle
	var target: float = lerpf(base, spill_energy_spotted, awareness)
	spill_light.light_energy = lerpf(
		spill_light.light_energy, target, 1.0 - exp(-spill_lerp_speed * delta)
	)


func _spot(player: Player) -> void:
	player_spotted.emit(player)
	awareness = 0.0
	_alert_left = 0.0
	awareness_changed.emit(awareness)
	player.global_position = respawn_position
	player.velocity = Vector3.ZERO
