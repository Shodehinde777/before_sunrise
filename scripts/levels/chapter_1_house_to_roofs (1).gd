extends Node3D
## Attach to a Node3D named "Chapter1" and save the scene as chapter_1_house_to_roofs.tscn.
## Builds the whole graybox in code so nothing has to be wired by hand.
## Layout runs left to right: house (x 0-28), street/alley (x 28-52), rooftops (x 52-82).

signal chapter_exit_reached

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_PROP: int = 4

const GROUND_Y: float = -2.5
const ROOF_TOP_Y: float = 1.5

@export var debug_unlock_all: bool = false  ## Tick on to test powers without the story.
@export var debug_prints: bool = true  ## Prints creaks, alerts, spotted, pickup (no audio needed).
@export var player_spawn: Vector3 = Vector3(3.6, 0.1, 0.0)
@export var camera_distance: float = 11.0
@export var camera_height_offset: float = 1.3
@export var camera_follow_speed: float = 5.0

@export_group("Respawn Fade")
@export var respawn_fade_out_time: float = 0.5
@export var respawn_hold_time: float = 0.3
@export var respawn_fade_in_time: float = 0.5

@export_group("Sound Hooks (drop audio files here)")
@export var house_ambience_stream: AudioStream  ## Ceiling fan, fridge hum. Loop it.
@export var street_ambience_stream: AudioStream  ## Crickets, distant generator. Loop it.
@export var creak_stream: AudioStream  ## Floorboard creak.
@export var keepsake_pickup_stream: AudioStream

var _player: Player
var _camera: Camera3D
var _world: Node3D
var _fade_rect: ColorRect
var _respawn_tween: Tween
var _respawn_busy: bool = false
var _saved_player_process_mode: ProcessMode = PROCESS_MODE_INHERIT


func _ready() -> void:
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	_build_environment()
	_build_house()
	_build_back_window_and_alley_drop()
	_build_dead_end_alley()
	_build_rooftop_climb()
	_build_ambience()
	_spawn_props()
	_spawn_player()
	_build_camera()
	_build_respawn_fade()


func _process(delta: float) -> void:
	if _player == null or _camera == null:
		return
	var target := Vector3(
		_player.global_position.x,
		_player.global_position.y + camera_height_offset,
		camera_distance
	)
	_camera.global_position = _camera.global_position.lerp(target, 1.0 - exp(-camera_follow_speed * delta))


# ---------------------------------------------------------------- Respawn Fade

func _build_respawn_fade() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RespawnFadeLayer"
	layer.layer = 100
	add_child(layer)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade_rect)


func _play_respawn_fade(player_node: Node3D) -> void:
	if _respawn_busy or _fade_rect == null:
		return
	_respawn_busy = true

	if _respawn_tween and _respawn_tween.is_valid():
		_respawn_tween.kill()

	var target_player: Node3D = player_node if player_node != null else _player
	if target_player != null:
		_saved_player_process_mode = target_player.process_mode
		target_player.process_mode = Node.PROCESS_MODE_DISABLED
		if target_player is CharacterBody3D:
			(target_player as CharacterBody3D).velocity = Vector3.ZERO

	_respawn_tween = create_tween()
	_respawn_tween.tween_property(_fade_rect, "color:a", 1.0, respawn_fade_out_time)\
		.set_trans(Tween.TRANS_SINE)\
		.set_ease(Tween.EASE_IN)
	_respawn_tween.tween_interval(respawn_hold_time)
	_respawn_tween.tween_callback(func() -> void:
		if target_player != null and target_player is CharacterBody3D:
			(target_player as CharacterBody3D).velocity = Vector3.ZERO
	)
	_respawn_tween.tween_property(_fade_rect, "color:a", 0.0, respawn_fade_in_time)\
		.set_trans(Tween.TRANS_SINE)\
		.set_ease(Tween.EASE_OUT)
	_respawn_tween.tween_callback(func() -> void:
		if target_player != null:
			target_player.process_mode = _saved_player_process_mode
		_respawn_busy = false
	)


# ---------------------------------------------------------------- Environment
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.022, 0.042)

	# Keep ambient low and cool so practical lights carve the silhouettes.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.22, 0.30, 0.48)
	env.ambient_light_energy = 0.36

	# Restrained depth fog: separates planes without washing out dark values.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.09, 0.13, 0.22)
	env.fog_light_energy = 0.45
	env.fog_density = 0.0085
	env.fog_aerial_perspective = 0.12

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.rotation_degrees = Vector3(-54.0, -38.0, 0.0)
	moon.light_color = Color(0.55, 0.70, 1.0)
	moon.light_energy = 0.85
	moon.shadow_enabled = false
	add_child(moon)
# ------------------------------------------------- A) Bedroom & Hallway (spawn)

func _build_house() -> void:
	var house := Node3D.new()
	house.name = "A_Bedroom_Hallway"
	_world.add_child(house)
	var wall := Color(0.18, 0.2, 0.26)
	var furniture := Color(0.3, 0.27, 0.25)

	_csg(house, "Floor", Vector3(14.0, -0.5, 0.0), Vector3(28.0, 1.0, 4.0), Color(0.22, 0.19, 0.17))
	_csg(house, "Ceiling", Vector3(14.3, 3.5, 0.0), Vector3(28.6, 0.6, 4.0), wall)
	_csg(house, "LeftWall", Vector3(-0.3, 1.4, 0.0), Vector3(0.6, 4.8, 4.0), wall)
	_csg(house, "BedroomDoorLintel", Vector3(6.0, 2.7, 0.0), Vector3(0.4, 1.0, 4.0), wall)
	_csg(house, "LivingRoomLintel", Vector3(16.0, 2.7, 0.0), Vector3(0.4, 1.0, 4.0), wall)

	# Bedroom: half-packed. Bed is background; boxes and suitcase are hop-able clutter.
	_csg(house, "Bed_BG", Vector3(4.5, 0.3, -0.9), Vector3(2.2, 0.6, 1.4), furniture, false)
	_csg(house, "MovingBox_A", Vector3(1.3, 0.4, 0.0), Vector3(0.8, 0.8, 0.8), Color(0.55, 0.42, 0.28))
	_csg(house, "MovingBox_B", Vector3(2.3, 0.4, 0.0), Vector3(0.8, 0.8, 0.8), Color(0.55, 0.42, 0.28))
	_csg(house, "Suitcase", Vector3(5.2, 0.3, 0.0), Vector3(0.9, 0.6, 0.5), Color(0.25, 0.3, 0.4))

	# The keepsake: a worn box tucked in the nook behind the moving boxes. Press F to take it.
	var keepsake := KeepsakePickup.new()
	var keepsake_mesh := MeshInstance3D.new()
	keepsake_mesh.name = "KeepsakeMesh"
	var keepsake_box := BoxMesh.new()
	keepsake_box.size = Vector3(0.35, 0.2, 0.25)
	keepsake_mesh.mesh = keepsake_box
	keepsake_mesh.material_override = _make_material(Color(0.6, 0.5, 0.3))
	keepsake.add_child(keepsake_mesh)
	keepsake.visual = keepsake_mesh
	keepsake.pickup_stream = keepsake_pickup_stream
	keepsake.collected.connect(_on_keepsake_collected)
	_add_box_area(house, keepsake, "Keepsake", Vector3(0.5, 0.15, 0.0), Vector3(0.9, 0.9, 2.0))

	# Hallway: parents' door ajar, a loose floorboard, and a watching zone.
	_csg(house, "ParentsDoor_BG", Vector3(10.0, 1.1, -0.6), Vector3(0.12, 2.2, 1.0), furniture, false)
	var spill := _omni(house, "ParentsDoorSpill", Vector3(10.0, 1.2, -0.3), Color(1.0, 0.8, 0.5), 0.0, 5.0)

	var creak := CreakZone.new()
	creak.creak_stream = creak_stream
	creak.creaked.connect(_on_creaked)
	_add_box_area(house, creak, "CreakZone", Vector3(10.0, 0.3, 0.0), Vector3(2.0, 0.6, 2.0))

	var detection := DetectionZone.new()
	detection.spill_light = spill
	detection.respawn_position = Vector3(7.0, 0.1, 0.0)
	detection.alert_changed.connect(_on_alert_changed)
	detection.player_spotted.connect(_on_player_spotted)
	_add_box_area(house, detection, "ParentsWatchZone", Vector3(11.5, 1.2, 0.0), Vector3(8.0, 2.4, 3.0))

	var hall_light := _omni(house, "HallwayAmber", Vector3(13.5, 2.6, 0.0), Color(1.0, 0.65, 0.3), 1.3, 5.0)
	var hall_zone := LightRechargeZone.new()
	hall_zone.linked_light = hall_light
	_add_box_area(house, hall_zone, "HallwayLightZone", Vector3(13.5, 1.2, 0.0), Vector3(3.0, 2.4, 3.0))

	# Living room: boxes, sofa to hop on, flickering TV glow zone.
	_csg(house, "LivingBox", Vector3(17.4, 0.4, 0.0), Vector3(0.8, 0.8, 0.8), Color(0.55, 0.42, 0.28))
	_csg(house, "Sofa", Vector3(19.4, 0.35, 0.0), Vector3(2.2, 0.7, 0.9), Color(0.3, 0.22, 0.28))
	_csg(house, "TV_BG", Vector3(22.2, 0.6, -1.2), Vector3(1.4, 0.8, 0.2), Color(0.05, 0.05, 0.07), false)
	var tv_light := _omni(house, "TVBlue", Vector3(21.0, 1.2, 0.0), Color(0.45, 0.65, 1.0), 1.1, 5.0)
	var tv_zone := LightRechargeZone.new()
	tv_zone.linked_light = tv_light
	_add_box_area(house, tv_zone, "TVLightZone", Vector3(20.6, 1.2, 0.0), Vector3(4.0, 2.4, 3.0))


# ------------------------------------------------ B) Back Window & Alley Drop

func _build_back_window_and_alley_drop() -> void:
	var sec := Node3D.new()
	sec.name = "B_BackWindow_AlleyDrop"
	_world.add_child(sec)
	var wall := Color(0.18, 0.2, 0.26)

	_csg(sec, "KitchenStool", Vector3(26.2, 0.25, 0.0), Vector3(0.7, 0.5, 0.7), Color(0.4, 0.3, 0.2))
	# Window gap is y 0.9 to 2.2 (clear of the kid's 1.2 m height).
	_csg(sec, "WallBelowWindow", Vector3(28.3, -0.8, 0.0), Vector3(0.6, 3.4, 4.0), wall)
	_csg(sec, "WallAboveWindow", Vector3(28.3, 3.0, 0.0), Vector3(0.6, 1.6, 4.0), wall)
	_csg(sec, "StreetGround", Vector3(54.6, GROUND_Y - 0.5, 0.0), Vector3(52.0, 1.0, 4.0), Color(0.12, 0.13, 0.15))
	_csg(sec, "CrateStep", Vector3(33.0, GROUND_Y + 0.35, 0.0), Vector3(0.7, 0.7, 0.7), Color(0.5, 0.38, 0.25))

	# Streetlamp: pole, downward spotlight, recharge zone.
	_csg(sec, "LampPole_BG", Vector3(36.0, -0.25, -0.3), Vector3(0.15, 4.5, 0.15), Color(0.1, 0.1, 0.12), false)
	var lamp := _spot(sec, "StreetlampSpot", Vector3(36.0, 2.0, 0.0), Vector3(-90.0, 0.0, 0.0),
		Color(1.0, 0.75, 0.4), 6.0, 8.0, 35.0)
	var lamp_zone := LightRechargeZone.new()
	lamp_zone.linked_light = lamp
	_add_box_area(sec, lamp_zone, "StreetlampLightZone", Vector3(36.0, -1.1, 0.0), Vector3(3.5, 2.8, 3.0))


# -------------------------------------------- C) Dead-End Alley (Cloak Discovery)

func _build_dead_end_alley() -> void:
	var sec := Node3D.new()
	sec.name = "C_DeadEndAlley"
	_world.add_child(sec)

	_csg(sec, "AlleyBackWall_BG", Vector3(46.0, 0.0, -2.2), Vector3(22.0, 10.0, 0.3), Color(0.1, 0.11, 0.14), false)
	# Stray dog placeholder (no AI yet) and a harsh light raking the alley mouth.
	_csg(sec, "StrayDog_Placeholder", Vector3(40.0, GROUND_Y + 0.3, 0.0), Vector3(0.9, 0.6, 0.4), Color(0.3, 0.2, 0.15), false)
	_spot(sec, "CornerLight", Vector3(38.5, -1.0, 0.0), Vector3(-8.0, -90.0, 0.0),
		Color(0.9, 0.95, 1.0), 5.0, 14.0, 25.0)

	var trigger := PowerUnlockTrigger.new()
	trigger.power_to_unlock = "cloak"
	trigger.one_shot = true
	_add_box_area(sec, trigger, "CloakDiscoveryTrigger", Vector3(44.6, -1.7, 0.0), Vector3(1.6, 1.6, 3.0))


# -------------------------------------------------------- D) Rooftop Climb

func _build_rooftop_climb() -> void:
	var sec := Node3D.new()
	sec.name = "D_RooftopClimb"
	_world.add_child(sec)
	var metal := Color(0.3, 0.32, 0.36)

	# Dumpster (+0.8), then zig-zag ledges each 0.8 m higher, then the roof (+0.8).
	_csg(sec, "Dumpster", Vector3(47.5, GROUND_Y + 0.4, 0.0), Vector3(3.0, 0.8, 3.0), Color(0.2, 0.3, 0.22))
	_csg(sec, "Ledge_P2", Vector3(50.5, -1.05, 0.0), Vector3(3.0, 0.3, 4.0), metal)
	_csg(sec, "Ledge_P3", Vector3(47.5, -0.25, 0.0), Vector3(3.0, 0.3, 4.0), metal)
	_csg(sec, "Ledge_P4", Vector3(50.5, 0.55, 0.0), Vector3(3.0, 0.3, 4.0), metal)
	_csg(sec, "DeadEndWall", Vector3(52.3, -0.5, 0.0), Vector3(0.6, 4.0, 4.0), Color(0.16, 0.17, 0.21))
	_csg(sec, "Roof", Vector3(67.0, ROOF_TOP_Y - 0.3, 0.0), Vector3(30.0, 0.6, 4.0), Color(0.2, 0.2, 0.24))
	_csg(sec, "Chimney", Vector3(60.0, ROOF_TOP_Y + 0.45, 0.0), Vector3(0.8, 0.9, 0.8), Color(0.3, 0.2, 0.2))

	var exit_zone := Area3D.new()
	_add_box_area(sec, exit_zone, "ChapterExit_To_Chapter2", Vector3(79.0, 2.75, 0.0), Vector3(1.5, 2.5, 3.0))
	exit_zone.collision_layer = 0
	exit_zone.collision_mask = LAYER_PLAYER
	exit_zone.body_entered.connect(_on_exit_entered)


func _on_exit_entered(body: Node3D) -> void:
	if body is Player:
		chapter_exit_reached.emit()
		var has_keepsake: bool = _player.get_meta("has_keepsake", false)
		print("Chapter 1 complete. Keepsake collected: ", has_keepsake)


# ------------------------------------------------------------------ Sound hooks

func _build_ambience() -> void:
	var house_ambience := AmbienceZone.new()
	house_ambience.stream = house_ambience_stream
	house_ambience.volume_db_on = -4.0  # up from -12.0; try -6.0 to -2.0
	_add_box_area(_world, house_ambience, "HouseAmbience", Vector3(14.0, 1.2, 0.0), Vector3(28.0, 4.0, 4.0))
	var street_ambience := AmbienceZone.new()
	street_ambience.stream = street_ambience_stream
	_add_box_area(_world, street_ambience, "StreetAmbience", Vector3(55.3, 0.0, 0.0), Vector3(53.4, 12.0, 6.0))


# ------------------------------------------------------------ Props & player

func _spawn_props() -> void:
	# Telekinesis targets for later: tin can (light) and crate (medium). Locked until unlocked.
	_add_prop(Vector3(52.0 + 6.0, ROOF_TOP_Y + 0.2, 0.0), 0.3, 0.4, Color(0.7, 0.7, 0.75))
	_add_prop(Vector3(52.0 + 9.0, ROOF_TOP_Y + 0.4, 0.0), 0.8, 4.0, Color(0.5, 0.38, 0.25))


func _add_prop(pos: Vector3, side: float, mass_kg: float, color: Color) -> void:
	var prop := RigidBody3D.new()
	prop.name = "TKProp"
	prop.mass = mass_kg
	prop.collision_layer = LAYER_PROP
	prop.collision_mask = LAYER_WORLD | LAYER_PROP
	prop.axis_lock_linear_z = true
	prop.axis_lock_angular_x = true
	prop.axis_lock_angular_y = true
	prop.position = pos
	prop.add_to_group("tk_prop")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(side, side, side)
	shape.shape = box
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(side, side, side)
	mesh.mesh = box_mesh
	mesh.material_override = _make_material(color)
	prop.add_child(shape)
	prop.add_child(mesh)
	_world.add_child(prop)


func _spawn_player() -> void:
	_player = Player.new()
	_player.name = "Player"
	_player.collision_layer = LAYER_PLAYER
	_player.collision_mask = LAYER_WORLD | LAYER_PROP
	_player.position = player_spawn
	if debug_unlock_all:
		_player.has_cloak = true
		_player.has_blink = true
		_player.has_telekinesis = true

	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.2
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.6, 0.0)

	var mesh := MeshInstance3D.new()
	mesh.name = "Visual"
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.3
	capsule_mesh.height = 1.2
	mesh.mesh = capsule_mesh
	mesh.position = Vector3(0.0, 0.6, 0.0)
	mesh.material_override = _make_material(Color(0.75, 0.2, 0.17))  # the one accent colour

	_player.add_child(shape)
	_player.add_child(mesh)
	_player.energy_changed.connect(_on_energy_changed)
	_player.power_unlocked.connect(_on_power_unlocked)
	add_child(_player)


func _on_energy_changed(_current: float, _max_val: float) -> void:
	pass  # Hook for audio/VFX later. No HUD by design.


func _on_power_unlocked(power_name: String) -> void:
	_debug("Unlocked: " + power_name)


func _on_keepsake_collected(_collector: Node3D) -> void:
	_debug("Keepsake collected")


func _on_creaked(world_position: Vector3, _loudness: float) -> void:
	_debug("Creak at x=%.1f" % world_position.x)


func _on_alert_changed(active: bool) -> void:
	_debug("Parents alert: " + str(active))


func _on_player_spotted(player_node: Node3D) -> void:
	_debug("Spotted! Back to the hallway.")
	_play_respawn_fade(player_node)


func _debug(message: String) -> void:
	if debug_prints:
		print(message)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = 55.0
	_camera.position = Vector3(player_spawn.x, player_spawn.y + camera_height_offset, camera_distance)
	add_child(_camera)
	_camera.current = true


# ------------------------------------------------------------------- Helpers

func _csg(parent: Node, node_name: String, center: Vector3, size: Vector3, color: Color,
		collide: bool = true) -> CSGBox3D:
	var box := CSGBox3D.new()
	box.name = node_name
	box.size = size
	box.position = center
	box.use_collision = collide
	box.collision_layer = LAYER_WORLD
	box.collision_mask = 0
	box.material = _make_material(color)
	parent.add_child(box)
	return box


func _add_box_area(parent: Node, area: Area3D, node_name: String, center: Vector3, size: Vector3) -> void:
	area.name = node_name
	area.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	parent.add_child(area)


func _omni(parent: Node, node_name: String, pos: Vector3, color: Color, energy: float, light_range: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	parent.add_child(light)
	return light


func _spot(parent: Node, node_name: String, pos: Vector3, rot_deg: Vector3, color: Color,
		energy: float, light_range: float, angle_deg: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.name = node_name
	light.position = pos
	light.rotation_degrees = rot_deg
	light.light_color = color
	light.light_energy = energy
	light.spot_range = light_range
	light.spot_angle = angle_deg
	parent.add_child(light)
	return light


func _make_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat
