class_name Player
extends CharacterBody3D
## Kid controller: 2.5D (Z locked), coyote + buffered jump, crouch-sneak, one energy pool
## recharged by light, and three powers that unlock during the story.
## Physics layers assumed: 1 = world, 2 = player, 3 = props (bit value 4).

signal energy_changed(current: float, max_val: float)
signal cloak_changed(is_cloaked: bool)
signal blinked(from: Vector3, to: Vector3)
signal telekinesis_grabbed(prop: RigidBody3D)
signal telekinesis_released(prop: RigidBody3D)
signal power_unlocked(power_name: String)
signal crouch_changed(is_crouching: bool)
signal exposure_changed(is_exposed: bool)

enum CloakState { OFF, ACTIVE, FLICKERING, LOCKOUT }

@export_group("References")
@export var collision_shape: CollisionShape3D
@export var visual: MeshInstance3D

@export_group("Unlocked Powers")
@export var has_cloak: bool = false
@export var has_blink: bool = false
@export var has_telekinesis: bool = false

@export_group("Energy")
@export var max_energy: float = 100.0
@export var start_energy: float = 100.0
@export var recharge_per_second: float = 14.0
## If false, standing in light does not refill energy while the cloak is active.
@export var recharge_while_cloaked: bool = false

@export_group("Movement")
@export var plane_z: float = 0.0
@export var run_speed: float = 4.2
@export var sneak_speed: float = 1.8
@export var ground_accel: float = 38.0
@export var ground_decel: float = 50.0
@export var air_accel: float = 20.0
@export var jump_velocity: float = 6.5
@export var gravity: float = 20.0
@export var fall_gravity_multiplier: float = 1.4
@export_range(0.0, 1.0) var jump_cut_multiplier: float = 0.5
@export var max_fall_speed: float = 22.0
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12
@export var moving_speed_threshold: float = 0.2

@export_group("Body")
@export var body_radius: float = 0.3
@export var stand_height: float = 1.2
@export var crouch_height: float = 0.7
@export var stand_check_lift: float = 0.05
@export_flags_3d_physics var stand_check_mask: int = 1

@export_group("Cloak")
@export var cloak_drain_still: float = 3.0
@export var cloak_drain_moving: float = 8.0
@export var cloak_min_start_energy: float = 5.0
@export var cloak_flicker_duration: float = 1.0
@export var cloak_flicker_hz: float = 9.0
@export var cloak_lockout_duration: float = 1.5
@export_range(0.0, 1.0) var cloak_transparency: float = 0.75
@export var cloak_glow_multiplier: float = 0.6

@export_group("Blink")
@export var blink_distance: float = 4.0
@export var blink_cost: float = 30.0
@export var blink_cooldown: float = 0.5
@export var blink_min_distance: float = 0.6
@export var blink_skin: float = 0.08
@export var blink_query_lift: float = 0.05
@export_flags_3d_physics var blink_collision_mask: int = 1

@export_group("Telekinesis")
@export var tk_prop_group: StringName = &"tk_prop"
@export var tk_origin_offset: Vector3 = Vector3(0.0, 0.7, 0.0)
@export var tk_range: float = 6.0
@export var tk_break_range: float = 8.0
@export var tk_grab_radius: float = 0.7
@export var tk_max_mass: float = 6.0
@export var tk_grab_cost: float = 6.0
@export var tk_drain_per_second: float = 7.0
@export var tk_throw_cost: float = 10.0
@export var tk_throw_speed: float = 12.0
@export var tk_follow_strength: float = 12.0
@export var tk_max_speed: float = 12.0
@export_range(0.0, 1.0) var tk_release_momentum: float = 0.5
@export_flags_3d_physics var tk_prop_mask: int = 4

@export_group("Diegetic Feedback")
@export var glow_color: Color = Color(0.3, 0.9, 1.0)
@export var glow_max: float = 0.4
@export_range(0.0, 1.0) var low_energy_threshold: float = 0.2
@export var glitch_hz: float = 14.0
@export var unlock_glitch_duration: float = 1.2

var energy: float = 0.0
var is_in_light: bool = false
var is_cloaked: bool = false  ## Currently invisible to enemies.
var is_exposed: bool = false  ## In light and not cloaked. Enemy AI should read this later.

var _light_sources: int = 0
var _cloak_state: CloakState = CloakState.OFF
var _cloak_timer: float = 0.0
var _flicker_clock: float = 0.0
var _blink_cooldown_left: float = 0.0
var _coyote_left: float = 0.0
var _jump_buffer_left: float = 0.0
var _is_crouching: bool = false
var _facing: float = 1.0

var _capsule: CapsuleShape3D
var _stand_probe: CapsuleShape3D
var _grab_probe: SphereShape3D
var _held_prop: RigidBody3D = null
var _held_prev_gravity: float = 1.0

var _material: StandardMaterial3D
var _visual_base_scale_y: float = 1.0
var _glitch_clock: float = 0.0
var _glitch_roll: float = 1.0
var _glitch_burst_left: float = 0.0


func _ready() -> void:
	_ensure_input_actions()
	axis_lock_linear_z = true
	if collision_shape == null:
		collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if visual == null:
		visual = get_node_or_null("Visual") as MeshInstance3D
	assert(collision_shape != null and collision_shape.shape is CapsuleShape3D,
		"Player needs a CollisionShape3D holding a CapsuleShape3D.")
	_capsule = (collision_shape.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	collision_shape.shape = _capsule
	_capsule.radius = body_radius
	_stand_probe = CapsuleShape3D.new()
	_stand_probe.radius = body_radius
	_stand_probe.height = stand_height - 2.0 * stand_check_lift
	_grab_probe = SphereShape3D.new()
	_grab_probe.radius = tk_grab_radius
	if visual != null:
		_visual_base_scale_y = visual.scale.y
		var existing := visual.material_override as StandardMaterial3D
		_material = existing.duplicate() as StandardMaterial3D if existing != null else StandardMaterial3D.new()
		_material.emission_enabled = true
		_material.emission = glow_color
		_material.emission_energy_multiplier = 0.0
		visual.material_override = _material
	_apply_body_height(stand_height)
	energy = clampf(start_energy, 0.0, max_energy)
	global_position.z = plane_z
	energy_changed.emit(energy, max_energy)


func _physics_process(delta: float) -> void:
	_update_movement(delta)
	_update_cloak(delta)
	_update_blink(delta)
	_update_telekinesis(delta)
	_update_energy(delta)
	_refresh_exposure()


func _process(delta: float) -> void:
	_update_visuals(delta)


# ------------------------------------------------------------ Public helpers

## Returns true only if the power was newly unlocked.
func unlock_power(power_name: String) -> bool:
	match power_name.to_lower():
		"cloak":
			if has_cloak:
				return false
			has_cloak = true
		"blink":
			if has_blink:
				return false
			has_blink = true
		"telekinesis":
			if has_telekinesis:
				return false
			has_telekinesis = true
		_:
			push_warning("Player.unlock_power: unknown power '%s'" % power_name)
			return false
	_glitch_burst_left = unlock_glitch_duration
	power_unlocked.emit(power_name)
	return true


## Reference-counted, so overlapping light zones work. Call true on enter, false on exit.
func set_in_light(active: bool) -> void:
	_light_sources = maxi(_light_sources + (1 if active else -1), 0)
	is_in_light = _light_sources > 0


# ------------------------------------------------------------------ Movement

func _update_movement(delta: float) -> void:
	var input_x: float = Input.get_axis("move_left", "move_right")
	if absf(input_x) > 0.01:
		_facing = signf(input_x)
	_update_crouch()

	var top_speed: float = sneak_speed if _is_crouching else run_speed
	var accel: float = ground_decel
	if not is_on_floor():
		accel = air_accel
	elif absf(input_x) > 0.01:
		accel = ground_accel
	velocity.x = move_toward(velocity.x, input_x * top_speed, accel * delta)

	if is_on_floor():
		_coyote_left = coyote_time
	else:
		_coyote_left = maxf(_coyote_left - delta, 0.0)
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_left = jump_buffer_time
	else:
		_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)

	if _jump_buffer_left > 0.0 and _coyote_left > 0.0 and (not _is_crouching or _can_stand()):
		velocity.y = jump_velocity
		_jump_buffer_left = 0.0
		_coyote_left = 0.0
		if _is_crouching:
			_set_crouching(false)

	if not is_on_floor():
		var g: float = gravity * (fall_gravity_multiplier if velocity.y < 0.0 else 1.0)
		velocity.y = maxf(velocity.y - g * delta, -max_fall_speed)
		if Input.is_action_just_released("jump") and velocity.y > 0.0:
			velocity.y *= jump_cut_multiplier
	elif velocity.y < 0.0:
		velocity.y = 0.0

	velocity.z = 0.0
	move_and_slide()
	global_position.z = plane_z


func _is_moving() -> bool:
	return absf(velocity.x) > moving_speed_threshold


func _update_crouch() -> void:
	var want_crouch: bool = Input.is_action_pressed("crouch")
	if want_crouch and not _is_crouching and is_on_floor():
		_set_crouching(true)
	elif not want_crouch and _is_crouching and _can_stand():
		_set_crouching(false)


func _set_crouching(value: bool) -> void:
	if _is_crouching == value:
		return
	_is_crouching = value
	_apply_body_height(crouch_height if value else stand_height)
	crouch_changed.emit(value)


func _apply_body_height(h: float) -> void:
	var height: float = maxf(h, body_radius * 2.0 + 0.01)
	_capsule.height = height
	collision_shape.position.y = height * 0.5
	if visual != null:
		visual.scale.y = _visual_base_scale_y * height / stand_height
		visual.position.y = height * 0.5


func _can_stand() -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _stand_probe
	params.transform = Transform3D(
		Basis.IDENTITY,
		global_position + Vector3(0.0, stand_height * 0.5 + stand_check_lift, 0.0)
	)
	params.collision_mask = stand_check_mask
	params.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


# -------------------------------------------------------------------- Energy

func _set_energy(value: float) -> void:
	var clamped: float = clampf(value, 0.0, max_energy)
	if is_equal_approx(clamped, energy):
		return
	energy = clamped
	energy_changed.emit(energy, max_energy)


func _try_spend(amount: float) -> bool:
	if energy < amount:
		return false
	_set_energy(energy - amount)
	return true


## Continuous cost (rate * delta). Returns false once the pool cannot cover it.
func _drain(amount: float) -> bool:
	var paid: float = minf(amount, energy)
	_set_energy(energy - paid)
	return paid >= amount


func _update_energy(delta: float) -> void:
	if not is_in_light:
		return
	if _cloak_state == CloakState.ACTIVE and not recharge_while_cloaked:
		return
	if _held_prop != null:
		return
	_set_energy(energy + recharge_per_second * delta)


func _refresh_exposure() -> void:
	var now_exposed: bool = is_in_light and not is_cloaked
	if now_exposed != is_exposed:
		is_exposed = now_exposed
		exposure_changed.emit(is_exposed)


# --------------------------------------------------------------------- Cloak

func _update_cloak(delta: float) -> void:
	var held: bool = has_cloak and Input.is_action_pressed("cloak")
	match _cloak_state:
		CloakState.OFF:
			if held and energy >= cloak_min_start_energy and energy > 0.0:
				_set_cloak_state(CloakState.ACTIVE)
		CloakState.ACTIVE:
			if not held:
				_set_cloak_state(CloakState.OFF)
			else:
				var rate: float = cloak_drain_moving if _is_moving() else cloak_drain_still
				if not _drain(rate * delta):
					_set_cloak_state(CloakState.FLICKERING)
		CloakState.FLICKERING:
			_cloak_timer -= delta
			_flicker_clock += delta
			_set_cloaked(int(_flicker_clock * cloak_flicker_hz * 2.0) % 2 == 0)
			if _cloak_timer <= 0.0:
				_set_cloak_state(CloakState.LOCKOUT)
		CloakState.LOCKOUT:
			_cloak_timer -= delta
			if _cloak_timer <= 0.0:
				_set_cloak_state(CloakState.OFF)


func _set_cloak_state(new_state: CloakState) -> void:
	_cloak_state = new_state
	match new_state:
		CloakState.ACTIVE:
			_set_cloaked(true)
		CloakState.FLICKERING:
			_cloak_timer = cloak_flicker_duration
			_flicker_clock = 0.0
		CloakState.LOCKOUT:
			_set_cloaked(false)
			_cloak_timer = cloak_lockout_duration
		CloakState.OFF:
			_set_cloaked(false)


func _set_cloaked(value: bool) -> void:
	if is_cloaked == value:
		return
	is_cloaked = value
	cloak_changed.emit(value)


# --------------------------------------------------------------------- Blink

func _update_blink(delta: float) -> void:
	_blink_cooldown_left = maxf(_blink_cooldown_left - delta, 0.0)
	if not has_blink or not Input.is_action_just_pressed("blink"):
		return
	if _blink_cooldown_left > 0.0 or energy < blink_cost:
		return
	var input_x: float = Input.get_axis("move_left", "move_right")
	var dir_x: float = signf(input_x) if absf(input_x) > 0.01 else _facing
	var dir: Vector3 = Vector3(dir_x, 0.0, 0.0)
	var distance: float = _compute_safe_blink_distance(dir)
	if distance < blink_min_distance:
		return
	if not _try_spend(blink_cost):
		return
	var from: Vector3 = global_position
	global_position += dir * distance
	global_position.z = plane_z
	_blink_cooldown_left = blink_cooldown
	blinked.emit(from, global_position)


func _compute_safe_blink_distance(dir: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var lift := Vector3(0.0, blink_query_lift, 0.0)
	var start: Transform3D = collision_shape.global_transform
	start.origin += lift
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = collision_shape.shape
	params.transform = start
	params.motion = dir * blink_distance
	params.collision_mask = blink_collision_mask
	params.exclude = [get_rid()]
	var result: PackedFloat32Array = space.cast_motion(params)
	if result.size() < 2:
		return 0.0
	var distance: float = maxf(blink_distance * result[0] - blink_skin, 0.0)
	# Destination must be free of overlaps.
	params.motion = Vector3.ZERO
	params.transform = Transform3D(start.basis, start.origin + dir * distance)
	if not space.intersect_shape(params, 1).is_empty():
		return 0.0
	return distance


# ---------------------------------------------------------------- Telekinesis

func _tk_origin() -> Vector3:
	return global_position + tk_origin_offset


func _update_telekinesis(delta: float) -> void:
	if _held_prop != null and not is_instance_valid(_held_prop):
		_held_prop = null
	if _held_prop == null:
		if has_telekinesis and Input.is_action_just_pressed("telekinesis"):
			_try_grab()
		return
	if not Input.is_action_pressed("telekinesis"):
		_release_prop(_held_prop.linear_velocity * tk_release_momentum)
		return
	if not _drain(tk_drain_per_second * delta):
		_release_prop(Vector3.ZERO)
		return
	if _tk_origin().distance_to(_held_prop.global_position) > tk_break_range:
		_release_prop(Vector3.ZERO)
		return
	var aim: Vector3 = _get_aim_point()
	var offset: Vector3 = (aim - _tk_origin()).limit_length(tk_range)
	var target: Vector3 = _tk_origin() + offset
	target.z = plane_z
	var desired: Vector3 = (target - _held_prop.global_position) * tk_follow_strength
	_held_prop.linear_velocity = desired.limit_length(tk_max_speed)
	if Input.is_action_just_pressed("tk_throw") and _try_spend(tk_throw_cost):
		var throw_dir: Vector3 = aim - _tk_origin()
		throw_dir.z = 0.0
		if throw_dir.length() < 0.01:
			throw_dir = Vector3(_facing, 0.0, 0.0)
		_release_prop(throw_dir.normalized() * tk_throw_speed)


func _try_grab() -> void:
	var aim: Vector3 = _get_aim_point()
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _grab_probe
	params.transform = Transform3D(Basis.IDENTITY, aim)
	params.collision_mask = tk_prop_mask
	var hits: Array = get_world_3d().direct_space_state.intersect_shape(params, 8)
	var best: RigidBody3D = null
	var best_dist: float = INF
	for hit in hits:
		var prop := hit["collider"] as RigidBody3D
		if prop == null or not prop.is_in_group(tk_prop_group) or prop.mass > tk_max_mass:
			continue
		if _tk_origin().distance_to(prop.global_position) > tk_range:
			continue
		var d: float = prop.global_position.distance_to(aim)
		if d < best_dist:
			best_dist = d
			best = prop
	if best == null or not _try_spend(tk_grab_cost):
		return
	_held_prop = best
	_held_prev_gravity = best.gravity_scale
	best.gravity_scale = 0.0
	best.axis_lock_linear_z = true
	best.axis_lock_angular_x = true
	best.axis_lock_angular_y = true
	best.sleeping = false
	add_collision_exception_with(best)
	best.add_collision_exception_with(self)
	telekinesis_grabbed.emit(best)


func _release_prop(release_velocity: Vector3) -> void:
	if _held_prop == null:
		return
	var prop: RigidBody3D = _held_prop
	_held_prop = null
	remove_collision_exception_with(prop)
	prop.remove_collision_exception_with(self)
	prop.gravity_scale = _held_prev_gravity
	prop.linear_velocity = release_velocity
	telekinesis_released.emit(prop)


## Mouse cursor projected onto the Z = plane_z play plane.
func _get_aim_point() -> Vector3:
	var fallback: Vector3 = _tk_origin() + Vector3(_facing, 0.0, 0.0) * tk_range * 0.5
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return fallback
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var ray_origin: Vector3 = cam.project_ray_origin(mouse)
	var ray_dir: Vector3 = cam.project_ray_normal(mouse)
	var hit: Variant = Plane(Vector3.BACK, plane_z).intersects_ray(ray_origin, ray_dir)
	if hit is Vector3:
		return hit
	return fallback


# ------------------------------------------------------------ Diegetic visuals

func _update_visuals(delta: float) -> void:
	if _material == null or visual == null:
		return
	var any_power: bool = has_cloak or has_blink or has_telekinesis
	var fraction: float = energy / max_energy if max_energy > 0.0 else 0.0
	var glow: float = fraction * glow_max if any_power else 0.0
	var glitching: bool = any_power and fraction <= low_energy_threshold
	if _glitch_burst_left > 0.0:
		_glitch_burst_left -= delta
		glitching = true
		glow = glow_max * 1.5
	if glitching:
		_glitch_clock -= delta
		if _glitch_clock <= 0.0:
			_glitch_clock = 1.0 / glitch_hz
			_glitch_roll = randf()
		glow *= lerpf(0.15, 1.0, _glitch_roll)
	if is_cloaked:
		glow *= cloak_glow_multiplier
	var transparency: float = cloak_transparency if is_cloaked else 0.0
	if glitching and _glitch_roll < 0.25:
		transparency = maxf(transparency, 0.55)
	_material.emission_energy_multiplier = glow
	visual.transparency = transparency


# --------------------------------------------------------------------- Input

func _ensure_input_actions() -> void:
	_ensure_action(&"move_left", [_key(KEY_A), _key(KEY_LEFT)])
	_ensure_action(&"move_right", [_key(KEY_D), _key(KEY_RIGHT)])
	_ensure_action(&"jump", [_key(KEY_SPACE), _key(KEY_W), _key(KEY_UP)])
	_ensure_action(&"crouch", [_key(KEY_S), _key(KEY_DOWN), _key(KEY_C)])
	_ensure_action(&"cloak", [_key(KEY_Q), _key(KEY_CTRL)])
	_ensure_action(&"blink", [_key(KEY_SHIFT)])
	_ensure_action(&"telekinesis", [_key(KEY_E), _mouse(MOUSE_BUTTON_RIGHT)])
	_ensure_action(&"tk_throw", [_mouse(MOUSE_BUTTON_LEFT)])


## Only fills in actions you have not already defined in Project Settings > Input Map.
func _ensure_action(action: StringName, events: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)
	if not InputMap.action_get_events(action).is_empty():
		return
	for event in events:
		InputMap.action_add_event(action, event)


static func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


static func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e
