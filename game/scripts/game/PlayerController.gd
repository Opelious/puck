extends CharacterBody3D
class_name PlayerController

signal body_check_landed(victim_name: String)
signal call_for_pass(requester: CharacterBody3D)

const MAX_SKATE_SPEED := 12.8
const GOALIE_SPEED := 9.2
const SKATE_ACCEL := 26.0
const ICE_GLIDE_DRAG := 1.85
const BRAKE_DRAG := 13.5
const JUMP_SPEED := 6.4
const DASH_SPEED := 18.8
const DASH_DURATION := 0.28
const MAX_STAMINA := 2.0
const STAMINA_REGEN := 0.38

var player_id: int = 1
var display_name: String = "Skater"
var team: int = GameConfig.TEAM_BLUE
var color_index: int = 0
var is_local_human: bool = false
var is_bot: bool = false
var is_goalie: bool = false
var is_authoritative: bool = true

var avatar: BubblyAvatar
var stick: StickController
var camera: Camera3D
var camera_pivot: Node3D
var snow_particles: GPUParticles3D

var stamina: float = MAX_STAMINA
var dash_timer: float = 0.0
var stun_timer: float = 0.0
var look_yaw: float = 0.0
var look_pitch: float = -0.14
var blade_loft: float = 0.25
var controls_locked: bool = false

# Input state (populated by local keyboard/mouse, BotAI, or remote peer network input)
var input_move: Vector2 = Vector2.ZERO
var input_stick_offset: Vector2 = Vector2(0.36, 0.0)
var input_charging: bool = false
var input_release_shot: bool = false
var input_dash: bool = false
var input_jump: bool = false
var input_brake: bool = false
var input_poke: bool = false
var _was_charging: bool = false
var _was_braking: bool = false
var _brake_boost_timer: float = 0.0
var _free_stick_active: bool = false
var _bot_ai: Node = null

# Network client interpolation targets
var _net_pos: Vector3 = Vector3.ZERO
var _net_yaw: float = 0.0
var _net_stick: Vector2 = Vector2(0.36, 0.0)
var _net_charge: float = 0.0


func _ready() -> void:
	add_to_group("skaters")
	collision_layer = 2 # Bit 2 = Skater
	collision_mask = 1 | 2 # Collides with arena + other skaters

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.56 if is_goalie else 0.46
	cap.height = 1.62
	col.shape = cap
	col.position = Vector3(0.0, 0.85, 0.0)
	add_child(col)

	avatar = BubblyAvatar.new()
	avatar.name = "BubblyAvatar"
	add_child(avatar)

	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0.0, 1.54, 0.0)
	add_child(camera_pivot)

	camera = Camera3D.new()
	camera.name = "FirstPersonCamera"
	camera.fov = GameConfig.fov
	camera.near = 0.08
	camera.far = 260.0
	camera_pivot.add_child(camera)

	stick = StickController.new()
	stick.name = "StickController"
	add_child(stick)

	_build_snow_particles()


func configure(p_id: int, p_name: String, p_team: int, p_color_idx: int, local: bool, bot: bool, goalie: bool) -> void:
	player_id = p_id
	display_name = p_name
	team = p_team
	color_index = p_color_idx
	is_local_human = local
	is_bot = bot
	is_goalie = goalie

	if avatar != null:
		avatar.setup(display_name, team, color_index, is_goalie)
		avatar.set_first_person(is_local_human and not GameConfig.third_person_camera)
	if stick != null:
		stick.setup(team, is_goalie)
	if camera != null:
		camera.current = is_local_human
	if is_bot and _bot_ai == null:
		var ai_script: GDScript = load("res://scripts/game/BotAI.gd")
		_bot_ai = ai_script.new()
		_bot_ai.name = "BotAI"
		add_child(_bot_ai)


func set_spawn(pos: Vector3, yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	look_yaw = yaw
	look_pitch = -0.14
	rotation.y = yaw
	stamina = MAX_STAMINA
	dash_timer = 0.0
	stun_timer = 0.0
	_net_pos = pos
	_net_yaw = yaw


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_human or controls_locked:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.is_action_pressed("free_stick"):
			# Right-click Free-Stick Dangle Mode! Sweeps blade directly for slick dekes!
			_free_stick_active = true
			input_stick_offset.x = clampf(input_stick_offset.x + mm.relative.x * 0.0042, -0.92, 0.92)
			input_stick_offset.y = clampf(input_stick_offset.y - mm.relative.y * 0.0032, -0.25, 0.56)
			look_yaw -= mm.relative.x * GameConfig.mouse_sensitivity * 0.25
		else:
			_free_stick_active = false
			look_yaw -= mm.relative.x * GameConfig.mouse_sensitivity
			look_pitch = clampf(look_pitch - mm.relative.y * GameConfig.mouse_sensitivity, -0.78, 0.62)
			# Subtle automatic forehand/backhand drift matching turn direction
			input_stick_offset.x = clampf(input_stick_offset.x + mm.relative.x * 0.0012, -0.58, 0.58)
			input_stick_offset.y = lerpf(input_stick_offset.y, 0.05, 0.12)

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				blade_loft = clampf(blade_loft + 0.12, 0.0, 1.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				blade_loft = clampf(blade_loft - 0.12, 0.0, 1.0)


func poll_local_input(delta: float) -> void:
	if controls_locked:
		input_move = Vector2.ZERO
		input_charging = false
		input_release_shot = false
		input_dash = false
		input_jump = false
		input_brake = false
		input_poke = false
		return

	input_move = Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	)
	if input_move.length() > 1.0:
		input_move = input_move.normalized()

	if Input.is_action_pressed("blade_open"):
		blade_loft = clampf(blade_loft + delta * 1.15, 0.0, 1.0)
	if Input.is_action_pressed("blade_close"):
		blade_loft = clampf(blade_loft - delta * 1.15, 0.0, 1.0)

	if Input.is_action_just_pressed("toggle_camera"):
		GameConfig.third_person_camera = not GameConfig.third_person_camera
		if avatar != null:
			avatar.set_first_person(not GameConfig.third_person_camera)
		SoundSynth.play_sfx("ui_pop", -6.0)

	if Input.is_action_just_pressed("call_pass"):
		call_for_pass.emit(self)
		SoundSynth.play_sfx("ui_pop", -4.0, 1.25)

	var now_charging := Input.is_action_pressed("shoot")
	input_release_shot = _was_charging and not now_charging
	input_charging = now_charging
	_was_charging = now_charging

	input_dash = Input.is_action_just_pressed("dash")
	input_jump = Input.is_action_just_pressed("jump")
	input_brake = Input.is_action_pressed("brake")
	input_poke = Input.is_action_just_pressed("poke_check")

	if not Input.is_action_pressed("free_stick"):
		# Gently recenter stick reach toward comfy forehand when not dangling
		input_stick_offset.y = lerpf(input_stick_offset.y, 0.02, clampf(delta * 4.5, 0.0, 1.0))


func step_simulation(delta: float, puck: PuckController, all_skaters: Array) -> void:
	if is_local_human:
		poll_local_input(delta)
	elif is_bot and is_authoritative and _bot_ai != null:
		_bot_ai.compute_inputs(delta, self, puck, all_skaters)

	if not is_authoritative:
		# Remote client interpolates authoritative snapshot from host
		global_position = global_position.lerp(_net_pos, clampf(delta * 18.0, 0.0, 1.0))
		if not is_local_human:
			look_yaw = lerp_angle(look_yaw, _net_yaw, clampf(delta * 18.0, 0.0, 1.0))
		rotation.y = look_yaw
		var aim_fwd := -global_transform.basis.z
		if stick != null:
			stick.step_stick(delta, self, puck, _net_stick if not is_local_human else input_stick_offset, blade_loft, _net_charge > 0.05 if not is_local_human else input_charging, false, false, aim_fwd, false)
		_update_camera_and_avatar(delta, puck)
		return

	# Authoritative skating simulation
	rotation.y = look_yaw
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
	if dash_timer > 0.0:
		dash_timer = maxf(0.0, dash_timer - delta)
	if _brake_boost_timer > 0.0:
		_brake_boost_timer = maxf(0.0, _brake_boost_timer - delta)
	stamina = minf(MAX_STAMINA, stamina + STAMINA_REGEN * delta)

	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish_dir := (right * input_move.x - forward * input_move.y)
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	var max_spd := GOALIE_SPEED if is_goalie else MAX_SKATE_SPEED
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)

	if stun_timer > 0.0:
		# Sliding after getting body-checked!
		horiz_vel = horiz_vel.lerp(Vector3.ZERO, clampf(delta * 3.2, 0.0, 1.0))
	elif input_brake and is_on_floor():
		# Hockey Stop! Crisp carve + snow spray + edge-pop boost ready!
		horiz_vel = horiz_vel.lerp(Vector3.ZERO, clampf(delta * BRAKE_DRAG, 0.0, 1.0))
		if not _was_braking and horiz_vel.length() > 5.0:
			SoundSynth.play_sfx("brake", -6.0, randf_range(0.92, 1.08))
			_brake_boost_timer = 0.45
		if snow_particles != null:
			snow_particles.emitting = horiz_vel.length() > 2.5
	else:
		if snow_particles != null:
			snow_particles.emitting = false
		if wish_dir.length() > 0.05:
			var accel := SKATE_ACCEL * (1.42 if _brake_boost_timer > 0.0 else 1.0)
			horiz_vel += wish_dir * accel * delta
			if dash_timer <= 0.0 and horiz_vel.length() > max_spd:
				horiz_vel = horiz_vel.lerp(horiz_vel.normalized() * max_spd, clampf(delta * 6.5, 0.0, 1.0))
		else:
			horiz_vel = horiz_vel.lerp(Vector3.ZERO, clampf(delta * ICE_GLIDE_DRAG, 0.0, 1.0))

	_was_braking = input_brake

	# Skate Dash / Body Check Burst!
	if input_dash and stamina >= 1.0 and stun_timer <= 0.0 and not controls_locked:
		stamina -= 1.0
		dash_timer = DASH_DURATION
		var dash_dir := wish_dir if wish_dir.length() > 0.1 else forward
		horiz_vel = dash_dir.normalized() * DASH_SPEED
		if avatar != null:
			avatar.trigger_squash(Vector3(0.76, 1.28, 1.22))
		SoundSynth.play_sfx("dash", -3.5, randf_range(0.95, 1.12))

	# Hop!
	if input_jump and is_on_floor() and stun_timer <= 0.0 and not controls_locked:
		velocity.y = JUMP_SPEED
		if avatar != null:
			avatar.trigger_squash(Vector3(0.82, 1.32, 0.82))
		SoundSynth.play_sfx("hop", -6.0, randf_range(0.96, 1.1))

	# Gravity
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	move_and_slide()

	# Bouncy Body-Check collision detection!
	if dash_timer > 0.0:
		_check_body_checks(all_skaters)

	# Step 3D Hockey Stick & Puck interaction
	var aim_fwd := -global_transform.basis.z
	if stick != null:
		stick.step_stick(
			delta,
			self,
			puck,
			input_stick_offset,
			blade_loft,
			input_charging,
			input_release_shot,
			input_poke,
			aim_fwd,
			true
		)

	# Reset one-shot remote flags
	input_release_shot = false
	input_dash = false
	input_jump = false
	input_poke = false

	_update_camera_and_avatar(delta, puck)


func _check_body_checks(all_skaters: Array) -> void:
	for other in all_skaters:
		if other == self or not is_instance_valid(other):
			continue
		if other.team == team or other.stun_timer > 0.0:
			continue
		var diff: Vector3 = other.global_position - global_position
		if Vector2(diff.x, diff.z).length() < 1.25 and absf(diff.y) < 1.2:
			var push := Vector3(diff.x, 0.0, diff.z).normalized()
			other.velocity = push * 13.5 + Vector3(0.0, 3.8, 0.0)
			other.stun_timer = 0.65
			if other.avatar != null:
				other.avatar.trigger_squash(Vector3(1.38, 0.62, 1.38))
			if avatar != null:
				avatar.trigger_squash(Vector3(1.22, 0.85, 1.22))
			dash_timer = 0.0
			SoundSynth.play_sfx("bonk", 0.0, randf_range(0.9, 1.15))
			body_check_landed.emit(other.display_name)
			break


func _update_camera_and_avatar(delta: float, puck: PuckController) -> void:
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if avatar != null:
		var puck_pos := puck.global_position if puck != null else Vector3.ZERO
		avatar.update_animation(delta, horiz_speed, puck_pos)

	if is_local_human and camera != null and camera_pivot != null:
		camera_pivot.rotation.x = look_pitch
		if GameConfig.third_person_camera:
			camera.position = camera.position.lerp(Vector3(0.0, 1.35, 3.85), clampf(delta * 12.0, 0.0, 1.0))
		else:
			var bob := sin(Time.get_ticks_msec() * 0.011) * clampf(horiz_speed / 12.0, 0.0, 1.0) * 0.032
			camera.position = camera.position.lerp(Vector3(0.0, bob, 0.0), clampf(delta * 16.0, 0.0, 1.0))
		var target_fov := GameConfig.fov + clampf(horiz_speed * 0.55, 0.0, 10.0) + (7.5 if dash_timer > 0.0 else 0.0)
		camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 10.0, 0.0, 1.0))


func apply_remote_input(data: Dictionary) -> void:
	input_move = Vector2(float(data.get("mx", 0.0)), float(data.get("my", 0.0)))
	look_yaw = float(data.get("y", look_yaw))
	input_stick_offset = Vector2(float(data.get("sx", 0.36)), float(data.get("sy", 0.0)))
	blade_loft = float(data.get("l", 0.25))
	input_charging = bool(data.get("c", false))
	if bool(data.get("rs", false)):
		input_release_shot = true
	if bool(data.get("d", false)):
		input_dash = true
	if bool(data.get("j", false)):
		input_jump = true
	input_brake = bool(data.get("b", false))
	if bool(data.get("p", false)):
		input_poke = true


func serialize_input_packet() -> Dictionary:
	return {
		"mx": snappedf(input_move.x, 0.01),
		"my": snappedf(input_move.y, 0.01),
		"y": snappedf(look_yaw, 0.005),
		"sx": snappedf(input_stick_offset.x, 0.01),
		"sy": snappedf(input_stick_offset.y, 0.01),
		"l": snappedf(blade_loft, 0.02),
		"c": input_charging,
		"rs": input_release_shot,
		"d": input_dash,
		"j": input_jump,
		"b": input_brake,
		"p": input_poke,
	}


func apply_network_snapshot(pos: Vector3, yaw: float, st_off: Vector2, chg: float) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_stick = st_off
	_net_charge = chg


func _build_snow_particles() -> void:
	snow_particles = GPUParticles3D.new()
	snow_particles.amount = 24
	snow_particles.lifetime = 0.35
	snow_particles.emitting = false
	snow_particles.position = Vector3(0.0, 0.12, 0.0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 50.0
	pm.initial_velocity_min = 1.8
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.scale_min = 0.4
	pm.scale_max = 0.9
	snow_particles.process_material = pm

	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.99, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = mat
	snow_particles.draw_pass_1 = sm
	add_child(snow_particles)
