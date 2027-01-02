extends CharacterBody3D
class_name PlayerController

signal body_check_landed(checker_name: String, checker_team: int, victim_name: String, victim_team: int, hit_type: String)
signal infraction_committed(infraction_type: String, offender: Node, victim: Node, world_pos: Vector3)
signal puck_covered(goalie: PlayerController, world_pos: Vector3)
signal goalie_save_made(goalie: PlayerController)
signal call_for_pass(requester: PlayerController)
signal celebration_triggered(skater: PlayerController, celly_type: int)
signal stamina_action_denied(action_name: String)

enum CellyType {
	NONE = 0,
	FIST_BUMP = 1,
	VICTORY_HOP = 2,
	STICK_SALUTE = 3,
	KNEE_SLIDE = 4,
	TORNADO_SPIN = 5,
	SUPERMAN_SLIDE = 6,
}

const CELLY_NAMES := {
	CellyType.NONE: "",
	CellyType.FIST_BUMP: "FIST BUMP!",
	CellyType.VICTORY_HOP: "VICTORY HOP!",
	CellyType.STICK_SALUTE: "STICK SALUTE!",
	CellyType.KNEE_SLIDE: "KNEE SLIDE!!",
	CellyType.TORNADO_SPIN: "720° TORNADO SPIN!!",
	CellyType.SUPERMAN_SLIDE: "SUPERMAN BELLY DIVE!!",
}

const MAX_SKATE_SPEED := 9.4
const GOALIE_SPEED := 6.8
const SKATE_ACCEL := 17.5
const ICE_GLIDE_DRAG := 1.45
const BRAKE_DECEL := 18.5
const DASH_SPEED := 11.6
const DASH_DURATION := 0.22
const MAX_STAMINA := 2.0
const STAMINA_LOW_THRESHOLD := 0.50 # 25% bar: goalie exhaustion & low-stamina warning band
const CHECK_COST := 0.90
const POKE_COST := 0.35
const SHOT_MIN_STAMINA := 0.30
const SHOT_LOB_COST := 0.30
const SHOT_WRIST_MAX_COST := 0.55
const SHOT_SLAP_COST := 0.70
const STAMINA_REGEN_DELAY := 0.40
const STAMINA_REGEN := 0.42
const GOALIE_DIVE_COST := 0.58
const GOALIE_COVER_COST := 0.22
const GOALIE_MOVE_DRAIN := 0.14
const GOALIE_REGEN_DELAY := 1.15
const GOALIE_STAMINA_REGEN := 0.14 # Charges slowly so continued pressure wears the goalie down!
const CROUCH_ENTRY_COST := 0.08
const CROUCH_STAMINA_DRAIN := 0.46 # Skater crouch drain/sec (~4s max hold from full bar)
const CROUCH_SWEEP_EXTRA_DRAIN := 0.18 # Extra drain/sec while actively sweeping stick on ice
const GOALIE_CROUCH_DRAIN := 0.32 # Goalie butterfly crouch drain/sec
const CROUCH_MIN_START_STAMINA := 0.25 # Hysteresis threshold to prevent empty-bar crouch stutter
const CROUCH_SPEED_MULT := 0.54 # Skater speed cap while crouched
const GOALIE_CROUCH_SPEED_MULT := 0.62 # Goalie crease shuffle speed while crouched
const STANDUP_MAGNET_GRACE := 0.45 # Window after standing up requiring clean unopposed pickup
const SHOOT_HOLD_CHARGE_DELAY := 0.16

var player_id: int = 1
var display_name: String = "Skater"
var team: int = GameConfig.TEAM_BLUE
var color_index: int = 0
var is_local_human: bool = false
var is_bot: bool = false
var is_goalie: bool = false
var is_authoritative: bool = true

var _collider: CollisionShape3D
var avatar: BubblyAvatar
var stick: StickController
var camera: Camera3D
var camera_pivot: Node3D
var vr_rig: Node3D = null
var snow_particles: GPUParticles3D
var _audio_listener: AudioListener3D
var _vr_prev_trig: bool = false
var _vr_prev_grip: bool = false
var _vr_catcher_cd: float = 0.0
var _skate_audio: AudioStreamPlayer3D
var _skate_stream_mode: int = -1 # 0 = normal glide, 1 = opponent approach
var _stride_accum: float = 0.0

var stamina: float = MAX_STAMINA
var team_stamina_regen_mult: float = 1.0 # Driven behind-the-scenes by team sustained pressure (1.0..1.35x, relieved after a goal!)
var opp_pressure_level: float = 0.0 # Opponent sustained pressure (makes defending goalie work slightly harder)
var dash_timer: float = 0.0
var turbo_active: bool = false # Legacy compat (always false for skaters/goalies; only refs hustle)
var _stamina_regen_cd: float = 0.0
var stun_timer: float = 0.0
var knockdown_timer: float = 0.0
var over_boards_phase: int = 0 # 0 = on ice, 1 = launched over boards, 2 = automatically climbing back in
var _over_boards_timer: float = 0.0
var _over_boards_start: Vector3 = Vector3.ZERO
var _over_boards_outside: Vector3 = Vector3.ZERO
var _over_boards_return: Vector3 = Vector3.ZERO
var _over_boards_normal: Vector3 = Vector3.RIGHT
var look_yaw: float = 0.0
var look_pitch: float = -0.14
var input_aim_high: bool = false
var controls_locked: bool = false
var look_locked: bool = false
var in_goal_celebration: bool = false
var is_goal_scorer: bool = false
var celebration_team: int = -1
var celebration_scorer_pos: Vector3 = Vector3.ZERO
var active_celly: int = CellyType.NONE
var _celly_timer: float = 0.0
var _celly_duration: float = 0.0
var _fp_fist_mesh: MeshInstance3D = null
var _celly_hero_cam: bool = false
var in_stoppage_setup: bool = false
var faceoff_setup_target: Vector3 = Vector3.ZERO
var faceoff_setup_look: Vector3 = Vector3.ZERO
var in_penalty_box: bool = false
var penalty_state: int = 0 # 0 = none, 1 = skating to box (called!), 2 = entering/in box, 3 = exiting box back onto ice
var penalty_reason: String = ""
var penalty_box_z: float = -3.2
var penalty_time_left: float = 0.0
var _penalty_gate_timer: float = 0.0
var _penalty_gate_start: Vector3 = Vector3.ZERO
var _penalty_gate_target: Vector3 = Vector3.ZERO
var _penalty_tantrum_timer: float = 0.0
var live_warning_timer: float = 0.0
var live_warning_text: String = ""
var warned_caution_timer: float = 0.0 # Effective ref warning makes bots play cleaner briefly
var recent_rough_timer: float = 0.0 # Tracks recent checks/trips so ref can proactively warn rough play
var faceoff_check_grace_timer: float = 0.0 # Prevents immediate poke/body checks right after a faceoff draw
var _celly_cd: float = 0.0

# Input state (populated by local keyboard/mouse, BotAI, or remote peer network input)
var input_move: Vector2 = Vector2.ZERO
var input_stick_offset: Vector2 = Vector2(0.36, 0.0)
var input_charging: bool = false
var input_release_shot: bool = false
var input_dash: bool = false
var input_turbo: bool = false
var input_poke: bool = false
var input_drop_pass: bool = false
var input_crouch: bool = false
var input_goalie_dive: bool = false
var input_cover_puck: bool = false
var is_crouching: bool = false
var crouch_blend: float = 0.0
var _was_crouching: bool = false
var _standup_pickup_timer: float = 0.0
var _crouch_exhausted_lock: bool = false
var _prev_crouch_stick_x: float = 0.0
var _net_crouching: bool = false
var goalie_dive_timer: float = 0.0
var _goalie_dive_cd: float = 0.0
var _goalie_dive_roll: float = 0.0
var _goalie_dive_windup: float = 0.0
var _goalie_dive_was_laboured: bool = false
var _goalie_pending_dive_dir: Vector3 = Vector3.ZERO
var _goalie_cover_windup: float = 0.0
var _goalie_move_delay: float = 0.0
var _goalie_last_wish_dir: Vector3 = Vector3.ZERO
var _cover_cd: float = 0.0
var _net_exhausted: bool = false
var _was_charging: bool = false
var _poke_from_shoot_held: bool = false
var _charge_cancelled_held: bool = false
var _shoot_pending_poke: bool = false
var _shoot_hold_timer: float = 0.0
var _was_braking: bool = false
var _brake_boost_timer: float = 0.0
var _free_stick_active: bool = false
var _bot_ai: Node = null
var _arena_cache: Node = null
var _ref_cache: Node = null
var _shake_time: float = 0.0
var _shot_kick_shake: float = 0.0

# Network client interpolation targets
var _net_pos: Vector3 = Vector3.ZERO
var _net_yaw: float = 0.0
var _net_stick: Vector2 = Vector2(0.36, 0.0)
var _net_charge: float = 0.0
# Latched one-shot client inputs so 30Hz network sends never drop 60Hz triggers (shots, pokes, checks, drop passes!)
var _net_pending_release_shot: bool = false
var _net_pending_dash: bool = false
var _net_pending_poke: bool = false
var _net_pending_drop_pass: bool = false
var _net_pending_goalie_dive: bool = false
var _net_pending_cover_puck: bool = false


func _ready() -> void:
	add_to_group("skaters")
	collision_layer = 2 # Bit 2 = Skater
	collision_mask = 1 | 2 # Collides with arena + other skaters

	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.56 if is_goalie else 0.46
	cap.height = 1.62
	_collider.shape = cap
	_collider.position = Vector3(0.0, 0.85, 0.0)
	add_child(_collider)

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

	# First-person celebration fist-bump glove (punches forward into view during FIST_BUMP!)
	_fp_fist_mesh = MeshInstance3D.new()
	_fp_fist_mesh.name = "FirstPersonFistGlove"
	var fpm := SphereMesh.new()
	fpm.radius = 0.105
	fpm.height = 0.22
	_fp_fist_mesh.mesh = fpm
	_fp_fist_mesh.position = Vector3(0.22, -0.34, -0.45)
	_fp_fist_mesh.visible = false
	camera_pivot.add_child(_fp_fist_mesh)

	_audio_listener = AudioListener3D.new()
	_audio_listener.name = "AudioListener3D"
	camera_pivot.add_child(_audio_listener)

	_skate_audio = AudioStreamPlayer3D.new()
	_skate_audio.name = "SkateAudio3D"
	_skate_audio.bus = SoundSynth.get_arena_sfx_bus_name()
	_skate_audio.position = Vector3(0.0, 0.14, 0.0)
	_skate_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_skate_audio.unit_size = 4.2
	_skate_audio.max_distance = 18.0
	_skate_audio.max_db = -3.0
	_skate_audio.panning_strength = 1.9
	_skate_audio.attenuation_filter_cutoff_hz = 4200.0
	_skate_audio.attenuation_filter_db = -14.0
	_skate_audio.volume_db = -60.0
	add_child(_skate_audio)

	stick = StickController.new()
	stick.name = "StickController"
	add_child(stick)

	_build_snow_particles()


func configure(p_id: int, p_name: String, p_team: int, p_color_idx: int, local: bool, bot: bool, goalie: bool, style_opts: Dictionary = {}) -> void:
	player_id = p_id
	display_name = p_name
	team = p_team
	color_index = p_color_idx
	is_local_human = local
	is_bot = bot
	is_goalie = goalie

	var opts := style_opts.duplicate()
	if is_local_human:
		var local_opts := GameConfig.appearance_to_style_opts(GameConfig.get_local_appearance_dict(), GameConfig.helmet_color_index)
		for k in local_opts.keys():
			if not opts.has(k):
				opts[k] = local_opts[k]
		color_index = GameConfig.helmet_color_index
	elif opts.has("helmet_color_index"):
		color_index = int(opts["helmet_color_index"])

	var is_left_shot := bool(opts.get("left_handed", false))
	input_stick_offset = Vector2(-0.36 if is_left_shot else 0.36, 0.0)

	if _collider != null and _collider.shape is CapsuleShape3D:
		(_collider.shape as CapsuleShape3D).radius = 0.56 if is_goalie else 0.46

	if avatar != null:
		avatar.setup(display_name, team, color_index, is_goalie, opts)
		avatar.set_first_person(is_local_human and not GameConfig.third_person_camera)
	if _fp_fist_mesh != null:
		_fp_fist_mesh.material_override = GameConfig.make_bubbly_material(GameConfig.get_team_color(team).lightened(0.10), 0.55, 0.22)
	if stick != null:
		var tape_col: Color = opts.get("tape_color", Color(-1.0, -1.0, -1.0))
		stick.setup(team, is_goalie, tape_col, is_left_shot, opts)
		if is_local_human and not stick.shot_fired.is_connected(_on_local_shot_fired):
			stick.shot_fired.connect(_on_local_shot_fired)
		if not stick.trip_committed.is_connected(_on_trip_committed):
			stick.trip_committed.connect(_on_trip_committed)
	if camera != null:
		camera.current = is_local_human
	if _audio_listener != null and is_local_human and DisplayServer.get_name() != "headless":
		_audio_listener.make_current()
	if is_local_human and camera_pivot != null:
		# Detach camera pivot from 60Hz physics ticks so mouse & controller look run at full display refresh rate with zero blur/judder
		camera_pivot.top_level = true
		camera_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if camera != null:
			camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if is_bot and _bot_ai == null:
		var ai_script: GDScript = load("res://scripts/game/BotAI.gd")
		_bot_ai = ai_script.new()
		_bot_ai.name = "BotAI"
		add_child(_bot_ai)


func is_goalie_exhausted() -> bool:
	return is_goalie and stamina < STAMINA_LOW_THRESHOLD


func get_goalie_freshness() -> float:
	# 1.0 when fresh (>= 25% stamina), scales smoothly down to 0.0 when empty
	if not is_goalie:
		return 1.0
	return clampf(stamina / STAMINA_LOW_THRESHOLD, 0.0, 1.0)


func get_stamina_ratio() -> float:
	return clampf(stamina / MAX_STAMINA, 0.0, 1.0)


func _compute_shot_stamina_cost(power: float, is_slap_phase: bool) -> float:
	if is_slap_phase or power >= StickController.SLAP_ZONE_START:
		return SHOT_SLAP_COST
	if power < StickController.LOB_MAX:
		return SHOT_LOB_COST
	var t := clampf((power - StickController.LOB_MAX) / (StickController.SLAP_ZONE_START - StickController.LOB_MAX), 0.0, 1.0)
	return lerpf(SHOT_LOB_COST, SHOT_WRIST_MAX_COST, t)


func _notify_stamina_denied(action_name: String) -> void:
	stamina_action_denied.emit(action_name)
	if is_local_human:
		SoundSynth.play_sfx("stamina_low", -4.0)
		GameConfig.rumble(0.14, 0.08, 0.08)


func on_goalie_save_impact(impact_speed: float, power_shot: bool = false) -> void:
	if not is_goalie:
		return
	var cost := clampf(0.16 + impact_speed * 0.010 + (0.14 if power_shot else 0.0), 0.18, 0.42)
	stamina = maxf(0.0, stamina - cost)
	_stamina_regen_cd = maxf(_stamina_regen_cd, GOALIE_REGEN_DELAY)
	goalie_save_made.emit(self)


func set_spawn(pos: Vector3, yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	look_yaw = yaw
	look_pitch = -0.14
	rotation.y = yaw
	stamina = MAX_STAMINA
	dash_timer = 0.0
	turbo_active = false
	_stamina_regen_cd = 0.0
	stun_timer = 0.0
	knockdown_timer = 0.0
	over_boards_phase = 0
	_over_boards_timer = 0.0
	in_penalty_box = false
	penalty_state = 0
	penalty_reason = ""
	penalty_time_left = 0.0
	_penalty_gate_timer = 0.0
	_penalty_tantrum_timer = 0.0
	live_warning_timer = 0.0
	live_warning_text = ""
	warned_caution_timer = 0.0
	recent_rough_timer = 0.0
	if avatar != null:
		avatar.set_penalty_indicator("", false)
	goalie_dive_timer = 0.0
	_goalie_dive_cd = 0.0
	_goalie_dive_roll = 0.0
	_goalie_dive_windup = 0.0
	_goalie_dive_was_laboured = false
	_goalie_cover_windup = 0.0
	_goalie_move_delay = 0.0
	_goalie_last_wish_dir = Vector3.ZERO
	_cover_cd = 0.0
	collision_mask = 1 | 2
	_was_charging = false
	_poke_from_shoot_held = false
	_charge_cancelled_held = false
	_shoot_pending_poke = false
	_shoot_hold_timer = 0.0
	input_crouch = false
	is_crouching = false
	crouch_blend = 0.0
	_was_crouching = false
	_standup_pickup_timer = 0.0
	_crouch_exhausted_lock = false
	_prev_crouch_stick_x = input_stick_offset.x
	_net_crouching = false
	_celly_cd = 0.0
	_net_pos = pos
	_net_yaw = yaw
	reset_physics_interpolation()
	if stick != null:
		stick.reset_motion()
	if camera_pivot != null and camera_pivot.top_level:
		camera_pivot.global_position = pos + Vector3(0.0, 1.54, 0.0)
		camera_pivot.rotation = Vector3(look_pitch, look_yaw, 0.0)


func _process(delta: float) -> void:
	if not is_local_human:
		return
	_poll_controller_look(delta)
	_update_local_camera(delta)


func _input(event: InputEvent) -> void:
	if not is_local_human or look_locked:
		return
	if DisplayServer.get_name() != "headless" and not DisplayServer.window_is_focused():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		apply_mouse_look(mm.relative)


func apply_mouse_look(relative: Vector2) -> void:
	var y_sign := -1.0 if GameConfig.invert_y else 1.0
	if Input.is_action_pressed("free_stick") and not controls_locked:
		# Right-click / LT Free-Stick Dangle Mode (or Crouch Stick-on-Ice Sweep!)
		_free_stick_active = true
		var x_lim := 1.05 if is_crouching else 0.92
		var y_min := -0.18 if is_crouching else -0.25
		var y_max := 0.48 if is_crouching else 0.56
		input_stick_offset.x = clampf(input_stick_offset.x + relative.x * 0.0044, -x_lim, x_lim)
		input_stick_offset.y = clampf(input_stick_offset.y - relative.y * 0.0032, y_min, y_max)
		look_yaw -= relative.x * GameConfig.mouse_sensitivity * (0.18 if is_crouching else 0.25)
	else:
		_free_stick_active = false
		look_yaw -= relative.x * GameConfig.mouse_sensitivity
		look_pitch = clampf(look_pitch - relative.y * GameConfig.mouse_sensitivity * y_sign, -0.78, 0.62)
		if not controls_locked and not is_crouching:
			# Subtle automatic forehand/backhand drift matching turn direction (while standing)
			input_stick_offset.x = clampf(input_stick_offset.x + relative.x * 0.0010, -0.58, 0.58)
			input_stick_offset.y = lerpf(input_stick_offset.y, 0.05, 0.12)
	if camera_pivot != null:
		if camera_pivot.top_level:
			camera_pivot.rotation = Vector3(look_pitch, look_yaw, 0.0)
		else:
			camera_pivot.rotation.x = look_pitch


func _poll_controller_look(delta: float) -> void:
	if look_locked:
		return
	var dev := GameConfig.get_active_joy_device()
	if dev < 0:
		return
	var raw_look := Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
	)
	var mag := raw_look.length()
	var dz := GameConfig.controller_deadzone
	if mag <= dz:
		return
	var norm := clampf((mag - dz) / maxf(0.05, 1.0 - dz), 0.0, 1.0)
	var curved := raw_look.normalized() * pow(norm, 1.55)
	var y_sign := -1.0 if GameConfig.invert_y else 1.0

	if Input.is_action_pressed("free_stick") and not controls_locked:
		_free_stick_active = true
		var x_lim := 1.05 if is_crouching else 0.92
		var y_min := -0.18 if is_crouching else -0.25
		var y_max := 0.48 if is_crouching else 0.56
		input_stick_offset.x = clampf(input_stick_offset.x + curved.x * 2.6 * delta, -x_lim, x_lim)
		input_stick_offset.y = clampf(input_stick_offset.y - curved.y * 1.9 * delta, y_min, y_max)
		look_yaw -= curved.x * GameConfig.controller_sensitivity * (0.20 if is_crouching else 0.28) * delta
	else:
		_free_stick_active = false
		look_yaw -= curved.x * GameConfig.controller_sensitivity * delta
		look_pitch = clampf(look_pitch - curved.y * GameConfig.controller_sensitivity * 0.72 * y_sign * delta, -0.78, 0.62)
		if not controls_locked and not is_crouching:
			input_stick_offset.x = clampf(input_stick_offset.x + curved.x * 0.85 * delta, -0.58, 0.58)
			input_stick_offset.y = lerpf(input_stick_offset.y, 0.05, clampf(delta * 5.0, 0.0, 1.0))


func has_shot_possession(puck: PuckController, all_skaters: Array = []) -> bool:
	if puck == null or not is_instance_valid(puck) or puck.held_for_faceoff:
		return false
	if puck.global_position.y > 1.35:
		return false

	var blade_pos := stick.get_blade_world_pos() if stick != null else (global_position - global_transform.basis.z * 1.1)
	var dist_blade := Vector2(puck.global_position.x - blade_pos.x, puck.global_position.z - blade_pos.z).length()
	var dist_body := Vector2(puck.global_position.x - global_position.x, puck.global_position.z - global_position.z).length()

	# 1. Player currently possesses the puck within stick reach
	if puck.last_touch_id == player_id and (dist_blade <= 1.85 or dist_body <= 2.35):
		return true

	# 2. If an opponent is actively carrying the puck, pressing Shoot should Poke Check them instead of shooting
	if puck.last_touch_team >= 0 and puck.last_touch_team != team:
		for other in all_skaters:
			var other_pc := other as PlayerController
			if other_pc == null or other_pc == self or not is_instance_valid(other_pc):
				continue
			if other_pc.player_id == puck.last_touch_id:
				var od := Vector2(puck.global_position.x - other_pc.global_position.x, puck.global_position.z - other_pc.global_position.z).length()
				if od <= 1.85:
					return false
				break

	# 3. Loose puck right on our blade / front wheelhouse
	if dist_blade <= 1.25 or dist_body <= 1.55:
		return true

	# 4. Incoming pass from a teammate heading toward us -> allow winding up a Golden One-Timer!
	if puck.last_touch_team == team and puck.last_touch_id != player_id and dist_body <= 6.0:
		var flat_v := Vector3(puck.linear_velocity.x, 0.0, puck.linear_velocity.z)
		if flat_v.length() > 4.0:
			var to_me := Vector3(global_position.x - puck.global_position.x, 0.0, global_position.z - puck.global_position.z).normalized()
			if flat_v.normalized().dot(to_me) > 0.55:
				return true

	return false


func set_vr_rig(rig: Node3D) -> void:
	vr_rig = rig
	if vr_rig != null and avatar != null:
		avatar.set_first_person(true)


func poll_local_input(delta: float, puck: PuckController = null, all_skaters: Array = []) -> void:
	if vr_rig != null and XRManager.is_vr_active():
		_poll_vr_local_input(delta, puck, all_skaters)
		return
	if not look_locked and Input.is_action_just_pressed("toggle_camera"):
		GameConfig.third_person_camera = not GameConfig.third_person_camera
		GameConfig.save_settings()
		if avatar != null:
			avatar.set_first_person(not GameConfig.third_person_camera)
		SoundSynth.play_sfx("cam_toggle", -5.0)

	if controls_locked or not GameConfig.is_gameplay_input_focused():
		input_move = Vector2.ZERO
		input_charging = false
		input_release_shot = false
		input_aim_high = false
		input_dash = false
		input_turbo = false
		input_poke = false
		input_drop_pass = false
		input_crouch = false
		input_goalie_dive = false
		input_cover_puck = false
		_was_charging = false
		_poke_from_shoot_held = false
		_charge_cancelled_held = false
		_shoot_pending_poke = false
		_shoot_hold_timer = 0.0
		return

	input_move = GameConfig.get_movement_input()

	input_aim_high = Input.is_action_pressed("aim_high")

	if in_stoppage_setup:
		# During live faceoff setup, skaters skate freely to claim a faceoff spot (center or wing!) without shooting/checking
		input_charging = false
		input_release_shot = false
		input_dash = false
		input_poke = false
		input_drop_pass = false
		input_crouch = false
		input_goalie_dive = false
		input_cover_puck = false
		input_turbo = false
		return

	input_crouch = Input.is_action_pressed("crouch") and not in_goal_celebration

	var can_shoot := has_shot_possession(puck, all_skaters)
	var is_free_skate_mode := str(GameConfig.match_settings.get("mode", "quick")) in ["free_skate", "practice"]

	if Input.is_action_just_pressed("drop_pass"):
		input_drop_pass = true

	if Input.is_action_just_pressed("call_pass"):
		if can_shoot and not is_free_skate_mode:
			input_drop_pass = true
		else:
			call_for_pass.emit(self)
			SoundSynth.play_sfx("pass_call", -3.0)

	if in_goal_celebration and team == celebration_team and _celly_cd <= 0.0:
		# Basic celebrations (available to ALL scoring teammates!)
		if Input.is_key_pressed(KEY_1) or Input.is_action_just_pressed("poke_check"):
			trigger_celebration(CellyType.FIST_BUMP)
		elif Input.is_key_pressed(KEY_2) or Input.is_action_just_pressed("aim_high"):
			trigger_celebration(CellyType.VICTORY_HOP)
		elif Input.is_key_pressed(KEY_3) or Input.is_action_just_pressed("call_pass"):
			trigger_celebration(CellyType.STICK_SALUTE)
		# Over-the-top Goal Scorer Exclusives!
		elif is_goal_scorer:
			var dev_cel := GameConfig.get_active_joy_device()
			if Input.is_key_pressed(KEY_4) or (dev_cel >= 0 and Input.is_joy_button_pressed(dev_cel, JOY_BUTTON_B)):
				trigger_celebration(CellyType.KNEE_SLIDE)
			elif Input.is_key_pressed(KEY_5) or Input.is_action_just_pressed("drop_pass") or Input.is_action_just_pressed("free_stick"):
				trigger_celebration(CellyType.TORNADO_SPIN)
			elif Input.is_key_pressed(KEY_6) or Input.is_action_just_pressed("dash"):
				trigger_celebration(CellyType.SUPERMAN_SLIDE)

	var shoot_just_pressed := Input.is_action_just_pressed("shoot")
	var shoot_held := Input.is_action_pressed("shoot")
	var cancel_charge_pressed := Input.is_action_just_pressed("free_stick")
	if not shoot_held:
		_poke_from_shoot_held = false
		_charge_cancelled_held = false

	var poke_via_shoot := false
	var has_shot_stamina := is_goalie or stamina >= SHOT_MIN_STAMINA

	if _was_charging:
		if cancel_charge_pressed:
			# Pressing RMB / LT cancels a charged shot cleanly so the player can resume skating/dangling!
			input_charging = false
			input_release_shot = false
			_was_charging = false
			_charge_cancelled_held = true
			if stick != null:
				stick.cancel_charge()
				SoundSynth.play_sfx_3d("puck_cradle", stick.get_blade_world_pos(), -3.0, 1.15, 16.0, 4.0)
		elif not shoot_held:
			# Swing / release shot (connects as a Golden One-Timer if a pass just arrived!)
			input_release_shot = true
			input_charging = false
			_was_charging = false
		else:
			# Stay wound up even before the pass arrives so slapshot one-timers feel crisp!
			input_charging = true
			input_release_shot = false
	elif _shoot_pending_poke:
		input_release_shot = false
		if cancel_charge_pressed:
			_shoot_pending_poke = false
			_shoot_hold_timer = 0.0
			_charge_cancelled_held = true
			input_charging = false
		elif can_shoot:
			# Puck arrived during hold -> immediately begin charging if enough stamina!
			_shoot_pending_poke = false
			_shoot_hold_timer = 0.0
			if has_shot_stamina:
				input_charging = true
				_was_charging = true
			else:
				input_charging = false
				_charge_cancelled_held = true
				_notify_stamina_denied("shot")
		elif shoot_held:
			_shoot_hold_timer += delta
			if _shoot_hold_timer >= SHOOT_HOLD_CHARGE_DELAY:
				# Holding LMB without the puck winds up a charged shot for one-timers!
				_shoot_pending_poke = false
				_shoot_hold_timer = 0.0
				if has_shot_stamina:
					input_charging = true
					_was_charging = true
				else:
					input_charging = false
					_charge_cancelled_held = true
					_notify_stamina_denied("shot")
			else:
				input_charging = false
		else:
			# Quick LMB tap without the puck performs a Poke Check!
			_shoot_pending_poke = false
			_shoot_hold_timer = 0.0
			input_charging = false
			poke_via_shoot = true
	else:
		input_release_shot = false
		if shoot_just_pressed:
			if can_shoot:
				if has_shot_stamina:
					input_charging = true
					_was_charging = true
					_charge_cancelled_held = false
				else:
					input_charging = false
					_charge_cancelled_held = true
					_notify_stamina_denied("shot")
			else:
				# Wait briefly: quick tap pokes, holding winds up a charged shot for one-timers!
				_shoot_pending_poke = true
				_shoot_hold_timer = 0.0
				_charge_cancelled_held = false
				input_charging = false
		elif shoot_held and can_shoot and not _poke_from_shoot_held and not _charge_cancelled_held:
			if has_shot_stamina:
				input_charging = true
				_was_charging = true
			else:
				input_charging = false
				_charge_cancelled_held = true
				_notify_stamina_denied("shot")
		else:
			input_charging = false

	input_dash = Input.is_action_just_pressed("dash") and not is_crouching
	input_turbo = false
	input_poke = Input.is_action_just_pressed("poke_check") or poke_via_shoot

	if is_crouching:
		input_charging = false
		input_release_shot = false
		_was_charging = false
		_shoot_pending_poke = false
		_shoot_hold_timer = 0.0
		if stick != null and stick.is_charging:
			stick.cancel_charge()

	# Goalie-specific moves: directional crease dive/jump (Space/E when not charging) & Cover Puck (F/Q near puck)
	if is_goalie:
		if Input.is_action_just_pressed("aim_high") and not input_charging and not in_goal_celebration:
			input_goalie_dive = true
		var wants_cover := Input.is_action_just_pressed("poke_check") or Input.is_action_just_pressed("drop_pass")
		if wants_cover and puck != null and is_instance_valid(puck) and not puck.held_for_faceoff:
			var dp := Vector2(puck.global_position.x - global_position.x, puck.global_position.z - global_position.z).length()
			if dp <= 2.35 and puck.global_position.y < 1.25:
				input_cover_puck = true
				input_poke = false
				input_drop_pass = false

	# Latch one-shot actions for non-authoritative clients until serialized & sent to the host!
	if not is_authoritative:
		if input_release_shot:
			_net_pending_release_shot = true
		if input_dash:
			_net_pending_dash = true
		if input_poke:
			_net_pending_poke = true
		if input_drop_pass:
			_net_pending_drop_pass = true
		if input_goalie_dive:
			_net_pending_goalie_dive = true
		if input_cover_puck:
			_net_pending_cover_puck = true

	if not Input.is_action_pressed("free_stick"):
		if not is_crouching:
			# While standing, gently gravitate stick back toward skater's dominant hand side & comfy reach
			var dom_x := 0.36 * (stick.handedness_sign if stick != null else 1.0)
			input_stick_offset.x = lerpf(input_stick_offset.x, dom_x, clampf(delta * 3.2, 0.0, 1.0))
			input_stick_offset.y = lerpf(input_stick_offset.y, 0.02, clampf(delta * 4.5, 0.0, 1.0))


func step_simulation(delta: float, puck: PuckController, all_skaters: Array) -> void:
	if is_local_human:
		poll_local_input(delta, puck, all_skaters)
	elif is_bot and is_authoritative and _bot_ai != null:
		_bot_ai.compute_inputs(delta, self, puck, all_skaters)

	if not is_authoritative:
		# Remote client interpolates authoritative snapshot from host
		var prev_pos := global_position
		global_position = global_position.lerp(_net_pos, clampf(delta * 18.0, 0.0, 1.0))
		if delta > 0.0001:
			velocity = (global_position - prev_pos) / delta
		if not is_local_human:
			look_yaw = lerp_angle(look_yaw, _net_yaw, clampf(delta * 18.0, 0.0, 1.0))
			is_crouching = _net_crouching
		else:
			is_crouching = input_crouch and not _crouch_exhausted_lock and stamina > 0.02
		crouch_blend = lerpf(crouch_blend, 1.0 if is_crouching else 0.0, clampf(delta * 13.0, 0.0, 1.0))
		rotation.y = look_yaw
		var aim_fwd := -global_transform.basis.z
		if stick != null:
			if not is_local_human:
				stick.charge_amount = lerpf(stick.charge_amount, _net_charge, clampf(delta * 18.0, 0.0, 1.0))
			stick.step_stick(delta, self, puck, _net_stick if not is_local_human else input_stick_offset, input_aim_high, look_pitch, _net_charge > 0.05 if not is_local_human else input_charging, false, false, aim_fwd, false, input_turbo, input_move.length() > 0.1, [], is_crouching, crouch_blend, false)
		_update_camera_and_avatar(delta, puck)
		return

	# Authoritative skating simulation
	rotation.y = look_yaw
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
	if knockdown_timer > 0.0:
		knockdown_timer = maxf(0.0, knockdown_timer - delta)
	if dash_timer > 0.0:
		dash_timer = maxf(0.0, dash_timer - delta)
	if _brake_boost_timer > 0.0:
		_brake_boost_timer = maxf(0.0, _brake_boost_timer - delta)
	if _stamina_regen_cd > 0.0:
		_stamina_regen_cd = maxf(0.0, _stamina_regen_cd - delta)
	if _celly_cd > 0.0:
		_celly_cd = maxf(0.0, _celly_cd - delta)
	if live_warning_timer > 0.0:
		live_warning_timer = maxf(0.0, live_warning_timer - delta)
		if live_warning_timer <= 0.0:
			live_warning_text = ""
	if warned_caution_timer > 0.0:
		warned_caution_timer = maxf(0.0, warned_caution_timer - delta)
	if recent_rough_timer > 0.0:
		recent_rough_timer = maxf(0.0, recent_rough_timer - delta)
	if faceoff_check_grace_timer > 0.0:
		faceoff_check_grace_timer = maxf(0.0, faceoff_check_grace_timer - delta)
	if _standup_pickup_timer > 0.0:
		_standup_pickup_timer = maxf(0.0, _standup_pickup_timer - delta)
	if _celly_timer > 0.0:
		_celly_timer = maxf(0.0, _celly_timer - delta)
		if _celly_timer <= 0.0:
			active_celly = CellyType.NONE
			if _celly_hero_cam:
				_celly_hero_cam = false
				if is_local_human and avatar != null and vr_rig == null:
					avatar.set_first_person(not GameConfig.third_person_camera)
	elif not in_goal_celebration and active_celly != CellyType.NONE:
		active_celly = CellyType.NONE
		_celly_hero_cam = false
		if is_local_human and avatar != null and vr_rig == null:
			avatar.set_first_person(not GameConfig.third_person_camera)
	if goalie_dive_timer > 0.0:
		goalie_dive_timer = maxf(0.0, goalie_dive_timer - delta)
		if goalie_dive_timer <= 0.0:
			_goalie_dive_roll = 0.0
			if _goalie_dive_was_laboured and avatar != null:
				# Heavy laboured landing thud when getting back up from an exhausted dive!
				avatar.trigger_squash(Vector3(1.28, 0.72, 1.28))
			_goalie_dive_was_laboured = false
	if _goalie_dive_cd > 0.0:
		_goalie_dive_cd = maxf(0.0, _goalie_dive_cd - delta)
	if _goalie_move_delay > 0.0:
		_goalie_move_delay = maxf(0.0, _goalie_move_delay - delta)
	if _cover_cd > 0.0:
		_cover_cd = maxf(0.0, _cover_cd - delta)

	if penalty_state == 2 or in_penalty_box:
		# Smoothly step through the penalty box door into the seat, then fume inside!
		if _penalty_gate_timer > 0.0:
			_penalty_gate_timer = maxf(0.0, _penalty_gate_timer - delta)
			var u := 1.0 - clampf(_penalty_gate_timer / 0.48, 0.0, 1.0)
			var s := u * u * (3.0 - 2.0 * u)
			global_position = _penalty_gate_start.lerp(_penalty_gate_target, s)
			look_yaw = lerp_angle(look_yaw, PI * 0.5, clampf(delta * 8.0, 0.0, 1.0))
			rotation.y = look_yaw
		else:
			global_position = _penalty_gate_target
			look_yaw = PI * 0.5
			rotation.y = PI * 0.5
		velocity = Vector3.ZERO
		if snow_particles != null:
			snow_particles.emitting = false
		if stick != null:
			stick.cancel_charge()
		_update_camera_and_avatar(delta, puck)
		return

	if penalty_state == 3:
		# Penalty is up! Visibly skate OUT of the penalty box gate back onto the ice!
		_penalty_gate_timer = maxf(0.0, _penalty_gate_timer - delta)
		var u := 1.0 - clampf(_penalty_gate_timer / 0.55, 0.0, 1.0)
		var s := u * u * (3.0 - 2.0 * u)
		global_position = _penalty_gate_start.lerp(_penalty_gate_target, s)
		look_yaw = PI * 0.5
		rotation.y = PI * 0.5
		velocity = Vector3(-4.8, 0.0, 0.0)
		if _penalty_gate_timer <= 0.0:
			global_position = _penalty_gate_target
			velocity = Vector3(-5.2, 0.0, 0.0)
			collision_layer = 2
			collision_mask = 1 | 2
			in_penalty_box = false
			penalty_state = 0
			penalty_reason = ""
			penalty_time_left = 0.0
			reset_physics_interpolation()
			if avatar != null:
				avatar.set_penalty_indicator("", false)
				avatar.trigger_squash(Vector3(0.84, 1.24, 0.84))
			SoundSynth.play_sfx_3d("skate_stride", global_position, -4.0, 1.12, 24.0, 5.5)
		_update_camera_and_avatar(delta, puck)
		return

	if penalty_state == 1:
		# Penalized skater skating to the box: if a bot, act angry (hops, stick shakes!) and step into box on arrival!
		if is_bot:
			_penalty_tantrum_timer -= delta
			if _penalty_tantrum_timer <= 0.0:
				_penalty_tantrum_timer = randf_range(0.55, 0.95)
				if is_on_floor():
					velocity.y = 3.2
				if avatar != null:
					avatar.trigger_squash(Vector3(1.24, 0.78, 1.24))
				if stick != null:
					stick.set("_swing_anim", 0.85)
				SoundSynth.play_sfx_3d("celly_pop", global_position, -5.0, randf_range(0.62, 0.78), 26.0, 5.5)
		var gate_spot := Vector3(GameConfig.RINK_HALF_WIDTH - 0.85, 0.10, penalty_box_z)
		var gate_dist := Vector2(global_position.x - gate_spot.x, global_position.z - gate_spot.z).length()
		if gate_dist < 1.35:
			enter_penalty_box_smooth(penalty_box_z)
			_update_camera_and_avatar(delta, puck)
			return

	if over_boards_phase > 0:
		_step_over_boards(delta, puck)
		return

	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish_dir := (right * input_move.x - forward * input_move.y)
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	# Crouch / Stick-on-Ice / Goalie Butterfly Stance (drains stamina, cannot be held indefinitely!)
	if _crouch_exhausted_lock and stamina >= CROUCH_MIN_START_STAMINA:
		_crouch_exhausted_lock = false
	var wants_crouch := input_crouch and stun_timer <= 0.0 and knockdown_timer <= 0.0 and over_boards_phase == 0 and not controls_locked and not in_stoppage_setup and not in_goal_celebration and goalie_dive_timer <= 0.0 and dash_timer <= 0.0
	if wants_crouch:
		if is_crouching:
			if stamina <= 0.01:
				is_crouching = false
				_crouch_exhausted_lock = true
				_notify_stamina_denied("crouch")
		elif not _crouch_exhausted_lock and stamina >= CROUCH_MIN_START_STAMINA:
			is_crouching = true
			stamina = maxf(0.0, stamina - CROUCH_ENTRY_COST)
			_stamina_regen_cd = maxf(_stamina_regen_cd, GOALIE_REGEN_DELAY if is_goalie else STAMINA_REGEN_DELAY)
			if stick != null and stick.is_charging:
				stick.cancel_charge()
			input_charging = false
			input_release_shot = false
			_was_charging = false
	else:
		is_crouching = false

	if _was_crouching and not is_crouching:
		_standup_pickup_timer = STANDUP_MAGNET_GRACE
	_was_crouching = is_crouching
	crouch_blend = lerpf(crouch_blend, 1.0 if is_crouching else 0.0, clampf(delta * 13.0, 0.0, 1.0))

	# Body Check lunge for skaters (requires CHECK_COST stamina; disabled while crouched!)
	var fired_check := false
	if not is_goalie and not is_crouching and input_dash and stun_timer <= 0.0 and not controls_locked:
		if not input_charging and faceoff_check_grace_timer <= 0.0:
			if stamina >= CHECK_COST:
				stamina = maxf(0.0, stamina - CHECK_COST)
				dash_timer = DASH_DURATION
				_stamina_regen_cd = STAMINA_REGEN_DELAY
				fired_check = true
				if avatar != null:
					avatar.trigger_squash(Vector3(0.76, 1.28, 1.22))
				SoundSynth.play_sfx_3d("dash", global_position, -3.0, randf_range(0.94, 1.08), 24.0, 5.0)
				if is_local_human:
					GameConfig.rumble(0.25, 0.15, 0.12)
			else:
				_notify_stamina_denied("check")

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var goalie_fresh := get_goalie_freshness()
	turbo_active = false
	var stick_sweep_spd := absf(input_stick_offset.x - _prev_crouch_stick_x) / maxf(delta, 0.001)
	_prev_crouch_stick_x = input_stick_offset.x
	if is_crouching:
		var base_crouch_drain := GOALIE_CROUCH_DRAIN if is_goalie else CROUCH_STAMINA_DRAIN
		var sweep_extra := CROUCH_SWEEP_EXTRA_DRAIN if stick_sweep_spd > 0.55 else 0.0
		stamina = maxf(0.0, stamina - (base_crouch_drain + sweep_extra) * delta)
		_stamina_regen_cd = maxf(_stamina_regen_cd, GOALIE_REGEN_DELAY if is_goalie else STAMINA_REGEN_DELAY)
		if stamina <= 0.01:
			is_crouching = false
			_was_crouching = false
			_crouch_exhausted_lock = true
			_standup_pickup_timer = STANDUP_MAGNET_GRACE
			_notify_stamina_denied("crouch")
	elif is_goalie:
		var pushing_crease := wish_dir.length() > 0.22 and stun_timer <= 0.0 and not controls_locked
		if pushing_crease and horiz_vel.length() > 1.8:
			stamina = maxf(0.0, stamina - GOALIE_MOVE_DRAIN * delta)
			_stamina_regen_cd = maxf(_stamina_regen_cd, 0.45)
		elif _stamina_regen_cd <= 0.0:
			# Under continued offensive pressure (puck in defensive zone), stamina recovers even slower!
			var under_pressure := false
			var own_goal_z := -GameConfig.GOAL_LINE_Z if team == GameConfig.TEAM_BLUE else GameConfig.GOAL_LINE_Z
			if puck != null and is_instance_valid(puck) and absf(puck.global_position.z - own_goal_z) < 15.0:
				under_pressure = true
			var regen_rate := GOALIE_STAMINA_REGEN * (0.55 if under_pressure else 1.0) * lerpf(1.0, 0.85, clampf(opp_pressure_level, 0.0, 1.0)) * minf(team_stamina_regen_mult, 1.15)
			stamina = minf(MAX_STAMINA, stamina + regen_rate * delta)
	else:
		# Skater Stamina regenerates smoothly after the brief post-action delay!
		if _stamina_regen_cd <= 0.0 and dash_timer <= 0.0:
			stamina = minf(MAX_STAMINA, stamina + STAMINA_REGEN * team_stamina_regen_mult * delta)

	var max_spd := (GOALIE_SPEED if is_goalie else MAX_SKATE_SPEED) * ((GOALIE_CROUCH_SPEED_MULT if is_goalie else CROUCH_SPEED_MULT) if is_crouching else 1.0)
	var goalie_tired := is_goalie_exhausted()

	var is_stopping := false
	if stun_timer > 0.0:
		# Sliding after getting body-checked!
		horiz_vel = horiz_vel.lerp(Vector3.ZERO, clampf(delta * 3.2, 0.0, 1.0))
	else:
		var spd := horiz_vel.length()
		var wish_mag := wish_dir.length()
		# Exhausted goalie: movements stay full speed, but initiating or reversing a crease push is slow to execute & laboured!
		if is_goalie:
			if wish_mag > 0.25:
				var wn := wish_dir / wish_mag
				if goalie_tired and _goalie_move_delay <= 0.0:
					var fresh_start := _goalie_last_wish_dir.length_squared() < 0.04 and spd < 1.2
					var sharp_cut := _goalie_last_wish_dir.length_squared() >= 0.04 and wn.dot(_goalie_last_wish_dir) < 0.25
					if fresh_start or sharp_cut:
						_goalie_move_delay = 0.22
						if avatar != null:
							avatar.trigger_squash(Vector3(1.16, 0.84, 1.16))
				_goalie_last_wish_dir = wn
			else:
				_goalie_last_wish_dir = Vector3.ZERO
				_goalie_move_delay = 0.0

		var alignment := (horiz_vel / spd).dot(wish_dir / wish_mag) if (spd > 0.2 and wish_mag > 0.05) else 1.0
		is_stopping = is_on_floor() and spd > 2.4 and wish_mag > 0.35 and alignment < -0.45

		if is_goalie and _goalie_move_delay > 0.0:
			# Brief laboured hesitation before the exhausted goalie pushes off at full speed
			horiz_vel = horiz_vel.lerp(Vector3.ZERO, clampf(delta * 3.4, 0.0, 1.0))
		elif is_stopping:
			# Hockey Stop! Snapping into reverse cuts edges into the ice, bleeding off momentum realistically
			var vel_dir := horiz_vel / spd
			var bite_strength := clampf((-alignment - 0.35) / 0.65, 0.35, 1.0) * wish_mag
			var decel := BRAKE_DECEL * bite_strength
			var next_spd := maxf(0.0, spd - decel * delta)
			var lateral_wish := wish_dir - vel_dir * wish_dir.dot(vel_dir)
			horiz_vel = vel_dir * next_spd + lateral_wish * (SKATE_ACCEL * 0.45 * delta)
			if not _was_braking and spd > 4.2:
				SoundSynth.play_sfx_3d("brake", global_position, clampf(-7.5 + spd * 0.35, -7.5, -2.0), clampf(0.90 + spd * 0.018, 0.90, 1.16), 24.0, 4.8)
				_brake_boost_timer = 0.42
				if is_goalie:
					stamina = maxf(0.0, stamina - 0.08)
					_stamina_regen_cd = maxf(_stamina_regen_cd, 0.65)
				if is_local_human:
					GameConfig.rumble(0.18, 0.12, 0.14)
		elif wish_mag > 0.05:
			var accel := SKATE_ACCEL * (1.42 if _brake_boost_timer > 0.0 else 1.0) * (0.58 if (is_crouching and not is_goalie) else 1.0)
			horiz_vel += wish_dir * accel * delta
			if dash_timer <= 0.0 and horiz_vel.length() > max_spd:
				horiz_vel = horiz_vel.lerp(horiz_vel.normalized() * max_spd, clampf(delta * 6.5, 0.0, 1.0))
		else:
			horiz_vel = horiz_vel.lerp(Vector3.ZERO, clampf(delta * ICE_GLIDE_DRAG, 0.0, 1.0))

	if snow_particles != null:
		snow_particles.emitting = is_stopping and horiz_vel.length() > 2.2
	_was_braking = is_stopping

	if fired_check:
		var dash_dir := wish_dir if wish_dir.length() > 0.1 else forward
		var check_spd := clampf(maxf(horiz_vel.length() + 2.4, 9.8), 9.8, DASH_SPEED)
		horiz_vel = dash_dir.normalized() * check_spd

	# Goalie Directional Dive / Jump (full dive speed even when tired, but slow to execute with laboured heave & recovery!)
	if is_goalie and _goalie_dive_windup > 0.0:
		if stun_timer > 0.0 or controls_locked:
			_goalie_dive_windup = 0.0
		else:
			_goalie_dive_windup -= delta
			if _goalie_dive_windup <= 0.0:
				stamina = maxf(0.0, stamina - GOALIE_DIVE_COST)
				_stamina_regen_cd = GOALIE_REGEN_DELAY
				goalie_dive_timer = 0.36
				_goalie_dive_was_laboured = true
				_goalie_dive_cd = 1.65
				var dive_dir := _goalie_pending_dive_dir if _goalie_pending_dive_dir.length_squared() > 0.01 else forward
				horiz_vel = dive_dir * 10.2
				velocity.y = 4.0
				var lat := dive_dir.dot(right)
				_goalie_dive_roll = clampf(-lat * 1.15, -1.15, 1.15) if absf(lat) > 0.18 else 0.75
				if avatar != null:
					avatar.trigger_squash(Vector3(1.46, 0.58, 1.38))
				SoundSynth.play_sfx_3d("dash", global_position, -1.5, 0.72, 26.0, 5.5)
				if is_local_human:
					GameConfig.rumble(0.36, 0.32, 0.18)
	elif is_goalie and input_goalie_dive and _goalie_dive_cd <= 0.0 and stun_timer <= 0.0 and not controls_locked:
		var dive_dir := wish_dir.normalized() if wish_dir.length() > 0.1 else forward
		if goalie_tired:
			# Out of stamina -> takes noticeably longer to execute, then performs a full-distance laboured dive!
			_goalie_pending_dive_dir = dive_dir
			_goalie_dive_windup = lerpf(0.30, 0.14, goalie_fresh)
			if avatar != null:
				avatar.trigger_squash(Vector3(1.18, 0.80, 1.18))
		else:
			stamina = maxf(0.0, stamina - GOALIE_DIVE_COST)
			_stamina_regen_cd = GOALIE_REGEN_DELAY
			goalie_dive_timer = 0.36
			_goalie_dive_was_laboured = false
			_goalie_dive_cd = 0.85
			horiz_vel = dive_dir * 10.4
			velocity.y = 4.1
			var lat := dive_dir.dot(right)
			_goalie_dive_roll = clampf(-lat * 1.15, -1.15, 1.15) if absf(lat) > 0.18 else 0.75
			if avatar != null:
				avatar.trigger_squash(Vector3(1.38, 0.66, 1.30))
			SoundSynth.play_sfx_3d("dash", global_position, -2.0, 0.94, 26.0, 5.5)
			if is_local_human:
				GameConfig.rumble(0.28, 0.22, 0.14)

	# Goalie Cover Puck (fresh = instant glove smother; out of stamina = slow to execute & laboured flop!)
	if is_goalie and _goalie_cover_windup > 0.0:
		if stun_timer > 0.0 or controls_locked:
			_goalie_cover_windup = 0.0
		else:
			_goalie_cover_windup -= delta
			if _goalie_cover_windup <= 0.0 and puck != null and is_instance_valid(puck) and not puck.held_for_faceoff:
				var dp := Vector2(puck.global_position.x - global_position.x, puck.global_position.z - global_position.z).length()
				if dp <= 2.35 and puck.global_position.y < 1.25:
					stamina = maxf(0.0, stamina - GOALIE_COVER_COST)
					_stamina_regen_cd = GOALIE_REGEN_DELAY
					_cover_cd = 1.95
					if avatar != null:
						avatar.trigger_squash(Vector3(1.42, 0.56, 1.42))
					puck_covered.emit(self, puck.global_position)
	elif is_goalie and not in_stoppage_setup and input_cover_puck and _cover_cd <= 0.0 and stun_timer <= 0.0 and not controls_locked and puck != null and is_instance_valid(puck) and not puck.held_for_faceoff:
		var dp := Vector2(puck.global_position.x - global_position.x, puck.global_position.z - global_position.z).length()
		if dp <= 2.35 and puck.global_position.y < 1.25:
			if goalie_tired:
				_goalie_cover_windup = lerpf(0.34, 0.16, goalie_fresh)
				if avatar != null:
					avatar.trigger_squash(Vector3(1.18, 0.80, 1.18))
			else:
				stamina = maxf(0.0, stamina - GOALIE_COVER_COST)
				_stamina_regen_cd = GOALIE_REGEN_DELAY
				_cover_cd = 1.20
				if avatar != null:
					avatar.trigger_squash(Vector3(1.34, 0.62, 1.34))
				puck_covered.emit(self, puck.global_position)

	# Gravity
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	var pre_slide_vel := velocity
	move_and_slide()

	# Body-check collision detection (during Check lunge; suppressed during post-faceoff grace!)
	if not in_stoppage_setup and faceoff_check_grace_timer <= 0.0 and dash_timer > 0.0:
		_check_body_checks(all_skaters, puck, pre_slide_vel)

	# Step 3D Hockey Stick & Puck interaction (Drop Passes are always free; Shots & Pokes consume Stamina!)
	var aim_fwd := -global_transform.basis.z
	if not in_stoppage_setup and input_drop_pass and stick != null and not controls_locked and stun_timer <= 0.0:
		if stick.try_drop_pass(self, puck, aim_fwd, all_skaters):
			input_charging = false
			input_release_shot = false
			_was_charging = false

	var allow_charging := input_charging and not is_crouching
	var allow_release_shot := input_release_shot and not is_crouching
	var allow_poke := input_poke and not is_crouching and faceoff_check_grace_timer <= 0.0 and not controls_locked and stun_timer <= 0.0
	if not is_goalie and stick != null:
		# Gate authoritative shot start/release on SHOT_MIN_STAMINA and deduct scaled shot stamina on release
		if allow_charging and not stick.is_charging and stamina < SHOT_MIN_STAMINA:
			allow_charging = false
			input_charging = false
			_was_charging = false
		if allow_release_shot:
			if stick.is_charging or stamina >= SHOT_MIN_STAMINA:
				var rel_power := maxf(stick.charge_amount, 0.14)
				var rel_slap := stick._entered_slap_zone or rel_power >= StickController.SLAP_ZONE_START
				var shot_cost := _compute_shot_stamina_cost(rel_power, rel_slap)
				stamina = maxf(0.0, stamina - shot_cost)
				_stamina_regen_cd = STAMINA_REGEN_DELAY
			else:
				allow_release_shot = false
				_notify_stamina_denied("shot")
		# Gate Poke Check on POKE_COST stamina
		if allow_poke and stick._poke_cooldown <= 0.0:
			if stamina >= POKE_COST:
				stamina = maxf(0.0, stamina - POKE_COST)
				_stamina_regen_cd = STAMINA_REGEN_DELAY
			else:
				allow_poke = false
				_notify_stamina_denied("poke")

	var actively_skating := wish_dir.length() > 0.1
	if stick != null:
		stick.step_stick(
			delta,
			self,
			puck,
			input_stick_offset,
			input_aim_high,
			look_pitch,
			allow_charging,
			allow_release_shot,
			allow_poke,
			aim_fwd,
			not in_stoppage_setup,
			false,
			actively_skating,
			all_skaters,
			is_crouching,
			crouch_blend,
			_standup_pickup_timer > 0.0
		)
		if is_local_human and vr_rig != null and XRManager.is_vr_active():
			var vr_pose: Dictionary = vr_rig.call("compute_two_hand_stick_pose", delta, is_goalie)
			stick.apply_vr_stick_tracking(vr_pose, self, null if in_stoppage_setup else puck, delta)
			# VR Goalie physical catching glove block/snag!
			if _vr_catcher_cd > 0.0:
				_vr_catcher_cd = maxf(0.0, _vr_catcher_cd - delta)
			if is_goalie and not in_stoppage_setup and puck != null and is_instance_valid(puck) and not puck.held_for_faceoff and _vr_catcher_cd <= 0.0:
				var cpos: Vector3 = vr_rig.call("get_catcher_world_pos")
				if cpos.distance_to(puck.global_position) <= 0.56 and puck.linear_velocity.length() > 3.2:
					_vr_catcher_cd = 0.28
					var deflect_dir := (-global_transform.basis.z + Vector3(randf_range(-0.35, 0.35), 0.15, 0.0)).normalized()
					puck.apply_hockey_hit(deflect_dir * 4.5, 0.0, player_id, display_name, team, false)
					SoundSynth.play_sfx_3d("pad_save", cpos, -0.5, 1.08, 36.0, 7.5)
					XRManager.trigger_haptic("left" if not GameConfig.left_handed else "right", 140.0, 0.85, 0.16)
					goalie_save_made.emit(self)
			# Smooth configurable VR comfort vignette (off / moving / turning / moving+turning / checks+turning / always)
			var spd_ratio := clampf(Vector2(velocity.x, velocity.z).length() / 11.5, 0.0, 1.0)
			var is_intense := knockdown_timer > 0.0 or dash_timer > 0.0
			vr_rig.call("update_comfort_vignette", spd_ratio, is_intense, delta)

	# Reset one-shot remote flags
	input_release_shot = false
	input_dash = false
	input_poke = false
	input_drop_pass = false
	input_goalie_dive = false
	input_cover_puck = false

	_update_camera_and_avatar(delta, puck)


func apply_live_warning(reason: String, caution_secs: float = 0.0) -> void:
	live_warning_timer = 2.8
	live_warning_text = "⚠ WARNING! %s" % reason if not reason.is_empty() else "⚠ REF WARNING!"
	if caution_secs > 0.0:
		warned_caution_timer = maxf(warned_caution_timer, caution_secs)
	if avatar != null:
		avatar.trigger_squash(Vector3(1.12, 0.90, 1.12))


func start_penalty_skate(reason: String, box_z: float, duration: float) -> void:
	penalty_state = 1
	in_penalty_box = false
	penalty_reason = reason
	penalty_box_z = box_z
	penalty_time_left = duration
	_penalty_tantrum_timer = 0.25
	stun_timer = 0.0
	knockdown_timer = 0.0
	if stick != null:
		stick.cancel_charge()
	if avatar != null:
		avatar.trigger_squash(Vector3(1.26, 0.76, 1.26))
		avatar.set_penalty_indicator("PENALTY!  %s" % reason, true)


func enter_penalty_box_smooth(box_z: float, immediate: bool = false) -> void:
	penalty_state = 2
	in_penalty_box = true
	penalty_box_z = box_z
	collision_layer = 0
	collision_mask = 0
	stun_timer = 0.0
	knockdown_timer = 0.0
	over_boards_phase = 0
	velocity = Vector3.ZERO
	if stick != null:
		stick.cancel_charge()
	_penalty_gate_target = Vector3(GameConfig.RINK_HALF_WIDTH + 1.85, 0.18, box_z)
	if immediate:
		_penalty_gate_start = _penalty_gate_target
		_penalty_gate_timer = 0.0
		global_position = _penalty_gate_target
		look_yaw = PI * 0.5
		rotation.y = PI * 0.5
		reset_physics_interpolation()
	else:
		_penalty_gate_start = global_position
		_penalty_gate_timer = 0.48


func start_penalty_box_exit() -> void:
	penalty_state = 3
	in_penalty_box = false
	collision_layer = 0
	collision_mask = 0
	_penalty_gate_start = Vector3(GameConfig.RINK_HALF_WIDTH + 1.85, 0.18, penalty_box_z)
	_penalty_gate_target = Vector3(GameConfig.RINK_HALF_WIDTH - 2.15, 0.12, penalty_box_z)
	_penalty_gate_timer = 0.55
	global_position = _penalty_gate_start
	look_yaw = PI * 0.5
	rotation.y = PI * 0.5
	if avatar != null:
		avatar.set_penalty_indicator("RELEASED!", false)
		avatar.trigger_squash(Vector3(0.84, 1.24, 0.84))


func trigger_celebration_hop() -> void:
	if (not is_on_floor() and global_position.y > 0.22) or over_boards_phase > 0:
		return
	trigger_celebration(CellyType.VICTORY_HOP, true)


func trigger_celebration(celly_type: int, emit_signal: bool = true) -> bool:
	if celly_type <= CellyType.NONE or celly_type > CellyType.SUPERMAN_SLIDE or over_boards_phase > 0:
		return false
	# Over-the-top scorer exclusives require having scored the goal!
	if celly_type >= CellyType.KNEE_SLIDE and not is_goal_scorer:
		return false
	active_celly = celly_type
	var fwd := -global_transform.basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3(0.0, 0.0, 1.0)

	match celly_type:
		CellyType.FIST_BUMP:
			_celly_duration = 0.68
			_celly_cd = 0.55
			if avatar != null:
				avatar.trigger_squash(Vector3(1.16, 0.90, 1.16))
				avatar.trigger_celly_sparks(Vector3(0.20, 1.24, -0.85))
			SoundSynth.play_sfx_3d("celly_pop", global_position, -2.0, randf_range(1.06, 1.20), 28.0, 6.0)
			if is_local_human:
				GameConfig.rumble(0.32, 0.25, 0.12)
		CellyType.VICTORY_HOP:
			_celly_duration = 0.72
			_celly_cd = 0.55
			if is_on_floor() or global_position.y <= 0.22:
				velocity.y = 5.8
			if avatar != null:
				avatar.trigger_squash(Vector3(0.76, 1.38, 0.76))
			if stick != null:
				stick.set("_swing_anim", 0.95)
			SoundSynth.play_sfx_3d("celly_pop", global_position, -2.5, randf_range(0.94, 1.14), 28.0, 6.0)
		CellyType.STICK_SALUTE:
			_celly_duration = 1.05
			_celly_cd = 0.85
			if avatar != null:
				avatar.trigger_squash(Vector3(0.90, 1.18, 0.90))
			if stick != null:
				stick.set("_swing_anim", 1.25)
			SoundSynth.play_sfx_3d("celly_pop", global_position, -3.0, randf_range(0.88, 1.04), 28.0, 6.0)
		CellyType.KNEE_SLIDE:
			_celly_duration = 1.65
			_celly_cd = 1.40
			velocity.x = flat_fwd.x * 10.6
			velocity.z = flat_fwd.z * 10.6
			if avatar != null:
				avatar.trigger_squash(Vector3(1.24, 0.78, 1.24))
				avatar.trigger_celly_sparks(Vector3(0.0, 0.55, 0.2))
			if stick != null:
				stick.set("_swing_anim", 1.35)
			SoundSynth.play_sfx_3d("brake", global_position, -0.5, 0.92, 34.0, 7.5)
			SoundSynth.play_sfx_3d("celly_pop", global_position, -1.5, 1.15, 34.0, 7.0)
		CellyType.TORNADO_SPIN:
			_celly_duration = 1.35
			_celly_cd = 1.20
			velocity.y = 7.2
			if avatar != null:
				avatar.trigger_squash(Vector3(0.72, 1.44, 0.72))
				avatar.trigger_celly_sparks(Vector3(0.0, 1.4, 0.0))
			if stick != null:
				stick.set("_swing_anim", 1.50)
			SoundSynth.play_sfx_3d("dash", global_position, -1.0, 1.22, 34.0, 7.5)
			SoundSynth.play_sfx_3d("celly_pop", global_position, -1.0, 1.24, 34.0, 7.5)
		CellyType.SUPERMAN_SLIDE:
			_celly_duration = 1.65
			_celly_cd = 1.40
			velocity.x = flat_fwd.x * 12.0
			velocity.z = flat_fwd.z * 12.0
			velocity.y = 2.6
			if avatar != null:
				avatar.trigger_squash(Vector3(0.84, 0.84, 1.36))
				avatar.trigger_celly_sparks(Vector3(0.0, 0.65, -0.3))
			SoundSynth.play_sfx_3d("dash", global_position, -0.5, 1.05, 34.0, 7.5)
			SoundSynth.play_sfx_3d("brake", global_position, -1.5, 0.86, 34.0, 7.0)

	_celly_timer = _celly_duration
	# Stay continuously in 1st-person (never force-snap to 3rd-person!); 3rd-person & teammates see full avatar anims
	if emit_signal:
		celebration_triggered.emit(self, celly_type)
	return true


func trigger_over_boards(board_point: Vector3, outward_normal: Vector3, is_bench: bool = false) -> void:
	over_boards_phase = 1
	_over_boards_timer = 0.0
	_over_boards_normal = Vector3(outward_normal.x, 0.0, outward_normal.z).normalized()
	if _over_boards_normal.length_squared() < 0.01:
		_over_boards_normal = Vector3(-1.0, 0.0, 0.0)
	_over_boards_start = global_position
	var out_dist := 1.70 if is_bench else 2.05
	var out_y := 0.22 if is_bench else 0.08
	_over_boards_outside = Vector3(board_point.x, out_y, board_point.z) + _over_boards_normal * out_dist
	_over_boards_return = GameConfig.clamp_point_inside_rink(Vector3(board_point.x, 0.10, board_point.z) - _over_boards_normal * 1.45, 1.4)
	# Total sequence is ~2.05s (1.00s launch & tumble outside + 1.05s automatic climb back over boards)
	stun_timer = 2.05
	knockdown_timer = 1.05
	dash_timer = 0.0
	turbo_active = false
	velocity = Vector3.ZERO
	collision_mask = 0
	if stick != null:
		stick.cancel_charge()
	if is_local_human:
		_shot_kick_shake = 0.48


func _step_over_boards(delta: float, puck: PuckController) -> void:
	_over_boards_timer += delta
	if snow_particles != null:
		snow_particles.emitting = false

	if over_boards_phase == 1:
		var fly_time := 0.56
		var phase_end := 1.00
		if _over_boards_timer <= fly_time:
			var u := clampf(_over_boards_timer / fly_time, 0.0, 1.0)
			var pos := _over_boards_start.lerp(_over_boards_outside, u)
			pos.y = lerpf(_over_boards_start.y, _over_boards_outside.y, u) + sin(u * PI) * 1.95
			global_position = pos
		else:
			global_position = _over_boards_outside
		velocity = Vector3.ZERO
		if _over_boards_timer >= phase_end:
			over_boards_phase = 2
			_over_boards_timer = 0.0
			knockdown_timer = 0.0
			if avatar != null:
				avatar.trigger_squash(Vector3(0.82, 1.24, 0.82))
			SoundSynth.play_sfx_3d("dash", global_position, -4.0, 1.08, 22.0, 4.5)
	elif over_boards_phase == 2:
		var climb_time := 1.05
		var u := clampf(_over_boards_timer / climb_time, 0.0, 1.0)
		var s := u * u * (3.0 - 2.0 * u)
		var pos := _over_boards_outside.lerp(_over_boards_return, s)
		pos.y = lerpf(_over_boards_outside.y, _over_boards_return.y, s) + sin(s * PI) * 1.65
		global_position = pos
		velocity = Vector3.ZERO
		if u >= 1.0:
			global_position = _over_boards_return
			velocity = -_over_boards_normal * 2.2
			collision_mask = 1 | 2
			over_boards_phase = 0
			_over_boards_timer = 0.0
			stun_timer = 0.0
			knockdown_timer = 0.0
			reset_physics_interpolation()
			if avatar != null:
				avatar.trigger_squash(Vector3(1.18, 0.84, 1.18))
			SoundSynth.play_sfx_3d("brake", global_position, -5.0, 1.06, 20.0, 4.5)

	input_release_shot = false
	input_dash = false
	input_poke = false
	input_drop_pass = false
	_update_camera_and_avatar(delta, puck)


func _check_body_checks(all_skaters: Array, puck: PuckController = null, check_vel: Vector3 = Vector3.ZERO) -> void:
	var is_active_lunge := dash_timer > 0.0
	var eff_vel := check_vel if check_vel.length_squared() > velocity.length_squared() else velocity
	var facing_fwd := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()
	var horiz_vel := Vector3(eff_vel.x, 0.0, eff_vel.z)
	var horiz_spd := horiz_vel.length()
	var horiz_dir := (horiz_vel / horiz_spd) if horiz_spd > 0.1 else facing_fwd

	if _ref_cache == null or not is_instance_valid(_ref_cache):
		_ref_cache = get_tree().get_first_node_in_group("referee")
	var ref_body: CharacterBody3D = _ref_cache as CharacterBody3D if (_ref_cache != null and _ref_cache is CharacterBody3D) else null
	var skater_count := all_skaters.size()
	var total_targets := skater_count + (1 if ref_body != null else 0)

	for ti in range(total_targets):
		var other: Variant = all_skaters[ti] if ti < skater_count else ref_body
		var other_body := other as CharacterBody3D
		if other_body == null or other_body == self or not is_instance_valid(other_body):
			continue
		if float(other_body.get("stun_timer")) > 0.0 or int(other_body.get("over_boards_phase")) > 0:
			continue
		var is_ref := other_body.is_in_group("referee")
		var ref_faceoff_protected: bool = is_ref and (
			(other_body.has_method("is_faceoff_protected") and bool(other_body.call("is_faceoff_protected")))
			or float(other_body.get("faceoff_protection_timer")) > 0.0
		)
		if ref_faceoff_protected:
			continue
		var ref_no_rules: bool = is_ref and bool(other_body.get("no_rules_mode"))
		# When Rules are ON, detect if the ref wandered too close to the play (near puck or opposing battle -> vulnerable to a stray check!)
		var ref_in_play_traffic: bool = false
		if is_ref and not ref_no_rules:
			if puck != null and is_instance_valid(puck) and not puck.held_for_faceoff:
				if other_body.global_position.distance_to(puck.global_position) <= 4.2:
					ref_in_play_traffic = true
			if not ref_in_play_traffic:
				for sk in all_skaters:
					var spc := sk as PlayerController
					if spc == null or spc == self or not is_instance_valid(spc) or spc.in_penalty_box:
						continue
					if spc.team != team and other_body.global_position.distance_to(spc.global_position) <= 2.65:
						ref_in_play_traffic = true
						break
		var ref_stray_vulnerable: bool = is_ref and not ref_no_rules and ref_in_play_traffic
		var other_is_goalie: bool = (not is_ref) and (other_body.get("is_goalie") == true)
		var is_teammate := (not is_ref) and (int(other_body.get("team")) == team)
		var requires_deliberate := is_teammate or (is_ref and not ref_no_rules and not ref_stray_vulnerable)
		# Bots never deliberately hunt teammates or an out-of-play ref, but a ref standing right in play CAN catch a stray check!
		if is_teammate and (is_bot or not is_active_lunge):
			continue
		if is_ref and not ref_stray_vulnerable and (is_bot or (not is_active_lunge and not ref_no_rules)):
			continue

		var diff := other_body.global_position - global_position
		var flat_dist := Vector2(diff.x, diff.z).length()
		var max_hit_dist := 1.28 if ref_no_rules else (1.26 if ref_stray_vulnerable else (1.06 if requires_deliberate else (1.24 if other_is_goalie else 1.32)))
		if flat_dist < max_hit_dist and absf(diff.y) < 1.25:
			var push := Vector3(diff.x, 0.0, diff.z).normalized()
			var rel_closing := (eff_vel - other_body.velocity).dot(push)

			if ref_no_rules:
				# No Rules Mode: Ref has no passive collision, but checking them has a much lower threshold for a big hilarious hit!
				if (not is_active_lunge and rel_closing < 5.2) or facing_fwd.dot(push) < 0.38 or horiz_spd < 4.0 or rel_closing < 3.4:
					continue
			elif ref_stray_vulnerable:
				# Ref wandered too close to the play -> vulnerable to a stray check from a live collision!
				if (not is_active_lunge and rel_closing < 10.0) or rel_closing < 5.2:
					continue
			elif requires_deliberate:
				# High directional resistance so brushing past a teammate or deliberately targeting a braced ref requires clear intent
				if facing_fwd.dot(push) < 0.65 or horiz_spd < 6.0 or horiz_dir.dot(push) < 0.72 or rel_closing < 6.0:
					continue
			elif other_is_goalie:
				# Goalies have heavy pad resistance: ignore soft brushes, require strong impact!
				if (not is_active_lunge and rel_closing < 13.5) or rel_closing < 5.8:
					continue
			elif not is_active_lunge and rel_closing < 11.2:
				continue

			var check_power := maxf(rel_closing, 8.5 if is_active_lunge else rel_closing) + (2.5 if turbo_active else 0.0)
			if ref_no_rules:
				check_power = maxf(check_power * 1.25, 11.5) # Big fun launch on ref in No-Rules Mode!
			elif ref_stray_vulnerable:
				check_power *= 0.94 # Caught off-guard in the middle of play!
			elif requires_deliberate:
				check_power *= 0.72 # High resistance when being deliberately targeted!
			elif other_is_goalie:
				check_power *= 0.65
			elif other_body.get("is_crouching") == true:
				check_power *= 1.24 # Crouched skaters are off-balance and easier to knock over!
			var victim_near_boards := GameConfig.rink_signed_distance(other_body.global_position) > -2.6
			if _arena_cache == null or not is_instance_valid(_arena_cache):
				_arena_cache = get_tree().get_first_node_in_group("arena")
			var arena_node := _arena_cache
			var perim: Dictionary = {}
			if victim_near_boards and arena_node != null and arena_node.has_method("get_perimeter_status"):
				perim = arena_node.call("get_perimeter_status", other_body.global_position)
			var outward_board: Vector3 = (perim["normal"] as Vector3) if perim.has("normal") else Vector3(other_body.global_position.x, 0.0, other_body.global_position.z).normalized()
			var driving_into_boards := victim_near_boards and push.dot(outward_board) > 0.25

			var is_board_hit := driving_into_boards and check_power >= (7.2 if ref_no_rules else (8.8 if requires_deliberate else 8.2))
			var is_knockdown := is_board_hit or check_power >= (6.8 if ref_no_rules else (11.2 if is_ref else (12.2 if (is_teammate or other_is_goalie) else 11.5)))
			var knocked_over := false
			var hit_type := ("LAUNCHED THE REF" if ref_no_rules else ("STRAY CHECK ON REF" if ref_stray_vulnerable else "CHECKED THE REF")) if is_ref else ("FRIENDLY BONK" if is_teammate else ("GOALIE INTERFERENCE" if other_is_goalie else ("BOARDED" if is_board_hit else ("LAID OUT" if is_knockdown else "CHECKED"))))

			if is_board_hit and not perim.is_empty():
				if not bool(perim.get("has_glass", true)):
					knocked_over = true
					var into_bench := bool(perim.get("is_bench", false))
					if is_ref:
						hit_type = "REF INTO THE BENCH" if into_bench else "REF OVER THE BOARDS"
					elif is_teammate:
						hit_type = "FRIENDLY BENCHED" if into_bench else "FRIENDLY OVER"
					else:
						hit_type = "INTO THE BENCH" if into_bench else "OVER THE BOARDS"
					other_body.call("trigger_over_boards", perim["board_point"], outward_board, into_bench)
				elif int(perim.get("pane_id", -1)) >= 0:
					# Glass break rules:
					# - No-Rules ref: NEVER breaks glass (fun mode, no glass exploit!)
					# - Teammate friendly check: NEVER breaks glass
					# - Rules-ON ref: possible! Vulnerable to stray check in traffic (>=10.4), strong resistance if deliberately targeted (>=10.2 AFTER 0.72x bracing -> requires extreme max-turbo slam!)
					var can_break_glass := false
					if not ref_no_rules and not is_teammate:
						if ref_stray_vulnerable:
							can_break_glass = check_power >= 10.4
						elif is_ref:
							can_break_glass = check_power >= 10.2
						else:
							can_break_glass = check_power >= 10.2
					if can_break_glass:
						if arena_node.call("shatter_glass_pane", int(perim["pane_id"]), other_body.global_position + Vector3(0.0, 1.85, 0.0), push):
							hit_type = "REF THROUGH THE GLASS" if is_ref else "SHATTERED GLASS"

			if not knocked_over:
				var launch_scale := 1.05 if ref_no_rules else (0.90 if ref_stray_vulnerable else (0.68 if other_is_goalie else (0.78 if requires_deliberate else 0.92)))
				var launch_max := 15.2 if ref_no_rules else (13.2 if ref_stray_vulnerable else (9.2 if other_is_goalie else (11.0 if requires_deliberate else 14.0)))
				var launch_spd := clampf(check_power * launch_scale, 10.2 if ref_no_rules else (8.0 if ref_stray_vulnerable else (5.5 if other_is_goalie else (6.5 if requires_deliberate else 8.5))), launch_max)
				other_body.velocity = push * launch_spd + Vector3(0.0, (3.6 if ref_no_rules else (3.1 if ref_stray_vulnerable else (2.2 if other_is_goalie else (2.6 if requires_deliberate else 3.4)))) if is_knockdown else 1.6, 0.0)
				if other_is_goalie:
					# Heavy goalie pads push back slightly on the checker!
					velocity = -push * 3.5 + Vector3(0.0, velocity.y, 0.0)
				var stun_dur := (1.35 if ref_no_rules else (1.25 if ref_stray_vulnerable else ((0.85 if is_knockdown else 0.55) if other_is_goalie else ((1.10 if is_board_hit else (0.95 if is_ref else 0.52)) if requires_deliberate else (1.55 if is_board_hit else (1.30 if is_knockdown else 0.65))))))
				other_body.set("stun_timer", stun_dur)
				if is_knockdown or is_ref:
					other_body.set("knockdown_timer", stun_dur)
					if other_body.get("is_local_human") == true:
						other_body.set("_shot_kick_shake", 0.34 if requires_deliberate else 0.42)

			# Jar the puck loose if a skater victim was carrying it!
			if not is_ref and puck != null and is_instance_valid(puck) and puck.last_touch_id == int(other_body.get("player_id")):
				var dp := Vector2(puck.global_position.x - other_body.global_position.x, puck.global_position.z - other_body.global_position.z).length()
				if dp < 2.2:
					var loose_dir := (push.rotated(Vector3.UP, randf_range(-0.6, 0.6))).normalized()
					puck.apply_hockey_hit(loose_dir * randf_range(5.5, 9.5) + Vector3(0.0, 0.8, 0.0), randf_range(-6.0, 6.0), player_id, display_name, team, false)
					var other_stick: Node = other_body.get("stick")
					if other_stick != null:
						other_stick.call("cancel_charge")

			var squash_vec := Vector3(1.45, 0.52, 1.45) if (is_knockdown or is_ref) else Vector3(1.32, 0.68, 1.32)
			if is_ref:
				other_body.call("trigger_squash", squash_vec)
				SoundSynth.play_sfx_3d("whistle", other_body.global_position + Vector3(0.0, 1.4, 0.0), -3.5, 1.28, 32.0, 7.0)
			else:
				var other_avatar: Node = other_body.get("avatar")
				if other_avatar != null:
					other_avatar.call("trigger_squash", squash_vec)
			if avatar != null:
				avatar.trigger_squash(Vector3(1.22, 0.85, 1.22))
			dash_timer = 0.0
			var hit_pos := (global_position + other_body.global_position) * 0.5
			SoundSynth.play_sfx_3d("heavy_hit" if is_knockdown else "bonk", hit_pos, 0.5 if is_knockdown else -1.5, randf_range(0.90, 1.08), 32.0, 6.5)
			if is_board_hit:
				SoundSynth.play_sfx_3d("board_crash", other_body.global_position, 1.0, randf_range(0.88, 1.02), 34.0, 7.0)
			if is_local_human:
				GameConfig.rumble(0.75 if is_knockdown else 0.55, 1.0 if is_knockdown else 0.8, 0.32 if is_knockdown else 0.22)
				_shot_kick_shake = maxf(_shot_kick_shake, 0.24 if is_knockdown else 0.12)
			elif other_body.get("is_local_human") == true:
				GameConfig.rumble(0.85 if is_knockdown else 0.65, 1.0 if is_knockdown else 0.85, 0.40 if is_knockdown else 0.25)
			body_check_landed.emit(display_name, team, str(other_body.get("display_name")), int(other_body.get("team")), hit_type)
			recent_rough_timer = 6.5

			# Report potential hockey infractions (stray accidental contact in traffic is NOT deliberate Abuse of Official!)
			if is_ref:
				if not ref_no_rules and not ref_stray_vulnerable:
					infraction_committed.emit("ABUSE OF OFFICIAL", self, other_body, hit_pos)
			elif other_is_goalie and not is_teammate:
				infraction_committed.emit("GOALIE INTERFERENCE", self, other_body, hit_pos)
			elif not is_teammate:
				if is_board_hit:
					infraction_committed.emit("BOARDING", self, other_body, hit_pos)
				elif puck != null and is_instance_valid(puck):
					var victim_id := int(other_body.get("player_id"))
					var puck_dist := puck.global_position.distance_to(other_body.global_position)
					var victim_had_puck := (puck.last_touch_id == victim_id) or (puck.prev_touch_id == victim_id)
					var clear_off_puck_hit := is_knockdown or is_active_lunge or check_power >= 10.5
					if not victim_had_puck and clear_off_puck_hit and puck_dist > 7.5:
						infraction_committed.emit("INTERFERENCE", self, other_body, hit_pos)
			break


func _on_trip_committed(offender: Node, victim: Node, world_pos: Vector3) -> void:
	recent_rough_timer = 6.5
	body_check_landed.emit(display_name, team, str(victim.get("display_name")), int(victim.get("team")), "TRIPPED")
	infraction_committed.emit("TRIPPING", offender, victim, world_pos)


func _update_camera_and_avatar(delta: float, puck: PuckController) -> void:
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if avatar != null:
		if not is_bot and not is_local_human:
			avatar.set_speaking_indicator(
				VoiceChatManager.is_peer_speaking(player_id),
				VoiceChatManager.get_peer_speaking_level(player_id)
			)
		var puck_pos := puck.global_position if puck != null else Vector3.ZERO
		var ch_amt := stick.charge_amount if stick != null else 0.0
		var ch_side := (-1.0 if stick.stick_offset.x < -0.1 else 1.0) if stick != null else 1.0
		var exh := is_goalie_exhausted() if is_authoritative else _net_exhausted
		var angry := (penalty_state == 1 or penalty_state == 2)
		if penalty_state == 1:
			avatar.set_penalty_indicator("PENALTY! %s" % penalty_reason, true)
		elif penalty_state == 2:
			var rem_s := maxi(1, int(ceil(penalty_time_left)))
			avatar.set_penalty_indicator("BOX: %ds" % rem_s, true)
		elif penalty_state == 3:
			avatar.set_penalty_indicator("BACK ON ICE!", false)
		elif live_warning_timer > 0.0 and not live_warning_text.is_empty():
			avatar.set_penalty_indicator(live_warning_text, false)
		else:
			avatar.set_penalty_indicator("", false)
		var celly_prog := (1.0 - clampf(_celly_timer / maxf(_celly_duration, 0.01), 0.0, 1.0)) if active_celly > 0 else 0.0
		if snow_particles != null and (active_celly == CellyType.KNEE_SLIDE or active_celly == CellyType.SUPERMAN_SLIDE) and horiz_speed > 2.2:
			snow_particles.emitting = true
		avatar.update_animation(delta, horiz_speed, puck_pos, knockdown_timer > 0.0, ch_amt, ch_side, _goalie_dive_roll, exh, angry, active_celly, celly_prog, crouch_blend)


func update_spatial_audio(delta: float, listener_node: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or _skate_audio == null:
		return

	var master_db := linear_to_db(maxf(GameConfig.master_volume, 0.001))
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var spd := horiz_vel.length()

	var is_ref_listener := (listener_node != null and is_instance_valid(listener_node) and listener_node.is_in_group("referee"))
	var listener_player := listener_node as PlayerController
	var is_opponent := (not is_ref_listener) and (listener_player != null and is_instance_valid(listener_player) and listener_player != self and team != listener_player.team)
	var desired_mode := 1 if is_opponent else 0
	if _skate_stream_mode != desired_mode:
		_skate_stream_mode = desired_mode
		var stream_name := "opponent_approach_loop" if is_opponent else "skate_glide_loop"
		_skate_audio.stream = SoundSynth.get_loop_stream(stream_name)
		_skate_audio.stop()

	if _skate_audio.stream == null:
		return

	var target_db := -60.0
	var target_pitch := 1.0

	if is_local_human:
		_skate_audio.unit_size = 4.0
		_skate_audio.max_distance = 12.0
		if spd > 1.2 and is_on_floor():
			var spd_t := clampf((spd - 1.2) / 11.0, 0.0, 1.0)
			target_db = lerpf(-34.0, -23.0, spd_t) + (2.5 if turbo_active else 0.0)
			target_pitch = lerpf(0.88, 1.16, spd_t)
	elif is_ref_listener:
		# Neutral Referee on-ice perspective: balanced, natural mixed-in ice carving & blade strides for BOTH teams!
		var to_me := global_position - listener_node.global_position
		var dist := Vector2(to_me.x, to_me.z).length()
		var prox := clampf(1.0 - (dist - 1.8) / 21.2, 0.0, 1.0)
		var spd_t := clampf((spd - 0.8) / 10.5, 0.0, 1.0)

		_skate_audio.unit_size = 5.4
		_skate_audio.max_distance = 25.0
		_skate_audio.panning_strength = 1.65

		if dist < 23.0 and spd > 0.9 and is_on_floor():
			target_db = lerpf(-31.0, -18.0, prox * (0.42 + 0.58 * spd_t))
			target_pitch = lerpf(0.88, 1.16, spd_t)

			# Blended ice-blade stride cuts as skaters carve around the rink (softer & more neutral than opponent warning!)
			if spd > 2.6 and dist < 19.5:
				_stride_accum += delta * clampf(0.95 + spd * 0.20, 0.95, 3.2)
				if _stride_accum >= 1.0:
					_stride_accum = 0.0
					var stride_db := lerpf(-18.5, -10.0, prox * (0.45 + 0.55 * spd_t))
					SoundSynth.play_sfx_3d(
						"skate_stride",
						global_position + Vector3(0.0, 0.12, 0.0),
						stride_db,
						clampf(0.88 + spd * 0.022, 0.88, 1.18),
						21.0,
						5.0
					)
	elif is_opponent:
		var to_me := global_position - listener_player.global_position
		var flat_to_me := Vector3(to_me.x, 0.0, to_me.z)
		var dist := flat_to_me.length()
		var dir_from_listener := flat_to_me / maxf(dist, 0.001)
		var listener_fwd := Vector3(-sin(listener_player.look_yaw), 0.0, -cos(listener_player.look_yaw)).normalized()
		var forward_dot := listener_fwd.dot(dir_from_listener) # +1 = ahead, 0 = beside, -1 = behind
		var flank_or_rear := clampf((0.45 - forward_dot) / 1.10, 0.0, 1.0)
		var prox := clampf(1.0 - (dist - 1.4) / 13.6, 0.0, 1.0)
		var closing_spd := maxf(0.0, horiz_vel.dot(-dir_from_listener))
		var spd_t := clampf((spd - 0.6) / 10.5, 0.0, 1.0)

		_skate_audio.unit_size = lerpf(3.8, 7.6, flank_or_rear * prox)
		_skate_audio.max_distance = 18.0
		_skate_audio.panning_strength = 1.95

		if dist < 16.5 and (spd > 0.7 or closing_spd > 0.5):
			var front_db := lerpf(-31.0, -21.0, spd_t * prox)
			var approach_curve := prox * prox
			var flank_db := lerpf(-25.0, -7.5, approach_curve * (0.55 + 0.45 * spd_t))
			var rush_bonus := (2.2 if (turbo_active or dash_timer > 0.0) else 0.0) + clampf(closing_spd * 0.22, 0.0, 2.2)
			target_db = lerpf(front_db, flank_db + rush_bonus, flank_or_rear)
			target_pitch = lerpf(0.86, 1.24, clampf(spd_t * 0.7 + prox * 0.3, 0.0, 1.0))

			# Rhythmic directional ice-blade strides when an opposing skater is closing in nearby or flanking!
			if is_on_floor() and spd > 2.4 and dist < 14.5 and (flank_or_rear > 0.15 or dist < 8.0):
				_stride_accum += delta * clampf(1.2 + spd * 0.26, 1.2, 4.2)
				if _stride_accum >= 1.0:
					_stride_accum = 0.0
					var stride_db := lerpf(-13.5, -2.0, approach_curve * (0.45 + 0.55 * flank_or_rear)) + (1.5 if (turbo_active or dash_timer > 0.0) else 0.0)
					SoundSynth.play_sfx_3d(
						"skate_stride",
						global_position + Vector3(0.0, 0.12, 0.0),
						stride_db,
						clampf(0.88 + spd * 0.025, 0.88, 1.24),
						16.5,
						lerpf(4.2, 6.8, flank_or_rear)
					)
	else:
		# Teammate skater: keep very subtle so opposing skaters stand out clearly
		_skate_audio.unit_size = 3.0
		_skate_audio.max_distance = 11.0
		if spd > 1.8 and is_on_floor():
			var spd_t := clampf((spd - 1.8) / 10.0, 0.0, 1.0)
			target_db = lerpf(-38.0, -28.0, spd_t)
			target_pitch = lerpf(0.92, 1.12, spd_t)

	if target_db <= -55.0:
		if _skate_audio.playing:
			_skate_audio.volume_db = lerpf(_skate_audio.volume_db, -60.0, clampf(delta * 10.0, 0.0, 1.0))
			if _skate_audio.volume_db <= -56.0:
				_skate_audio.stop()
	else:
		if not _skate_audio.playing:
			_skate_audio.volume_db = -50.0
			_skate_audio.play()
		_skate_audio.volume_db = lerpf(_skate_audio.volume_db, target_db + master_db, clampf(delta * 9.0, 0.0, 1.0))
		_skate_audio.pitch_scale = lerpf(_skate_audio.pitch_scale, target_pitch, clampf(delta * 8.0, 0.0, 1.0))


func is_stamina_usable() -> bool:
	if is_goalie:
		return stamina >= STAMINA_LOW_THRESHOLD
	return dash_timer > 0.0 or stamina >= SHOT_MIN_STAMINA


func is_turbo_usable() -> bool:
	return is_stamina_usable()


func _on_local_shot_fired(power: float, is_one_timer: bool) -> void:
	if power >= 0.70 or is_one_timer:
		_shot_kick_shake = 0.20 if is_one_timer else 0.14


func _poll_vr_local_input(delta: float, puck: PuckController, all_skaters: Array) -> void:
	if vr_rig == null:
		return
	# Snap or smooth yaw turning via right thumbstick
	if not look_locked:
		var turn_d: float = float(vr_rig.call("poll_turn_yaw_delta", delta))
		if absf(turn_d) > 0.0001:
			look_yaw += turn_d
		var xcam := vr_rig.get("xr_camera") as Node3D
		if xcam != null:
			var h_fwd := -xcam.transform.basis.z
			look_pitch = clampf(asin(clampf(h_fwd.y, -0.9, 0.9)), -0.78, 0.62)

	if controls_locked:
		input_move = Vector2.ZERO
		input_charging = false
		input_release_shot = false
		input_aim_high = false
		input_dash = false
		input_turbo = false
		input_poke = false
		input_drop_pass = false
		input_crouch = false
		input_goalie_dive = false
		input_cover_puck = false
		_was_charging = false
		return

	# Left thumbstick drives locomotion using chosen VR Move Direction (Head, Left Hand, or Body)!
	input_move = vr_rig.call("get_locomotion_vector")

	var dom := vr_rig.call("get_dominant_controller") as XRController3D
	var off := vr_rig.call("get_off_controller") as XRController3D
	var trig_held := dom != null and (dom.get_float("trigger") > 0.55 or dom.is_button_pressed("trigger_click"))
	var trig_just := trig_held and not _vr_prev_trig
	_vr_prev_trig = trig_held
	var grip_held := off != null and (off.get_float("grip") > 0.55 or off.is_button_pressed("grip_click"))
	var grip_just := grip_held and not _vr_prev_grip
	_vr_prev_grip = grip_held

	var ax_held := (dom != null and dom.is_button_pressed("ax_button")) or (off != null and off.is_button_pressed("ax_button"))
	var ax_just := bool(vr_rig.call("is_action_just_pressed", dom, "ax_button")) or bool(vr_rig.call("is_action_just_pressed", off, "ax_button"))
	var by_just := bool(vr_rig.call("is_action_just_pressed", dom, "by_button")) or bool(vr_rig.call("is_action_just_pressed", off, "by_button"))

	input_aim_high = ax_held
	input_dash = grip_just
	input_turbo = false
	input_goalie_dive = is_goalie and grip_just
	input_cover_puck = is_goalie and ax_just
	input_drop_pass = false

	if in_stoppage_setup:
		input_charging = false
		input_release_shot = false
		input_poke = false
		return

	if in_goal_celebration and team == celebration_team and ax_just and _celly_cd <= 0.0:
		trigger_celebration(CellyType.FIST_BUMP)
	elif in_goal_celebration and team == celebration_team and by_just and _celly_cd <= 0.0:
		trigger_celebration(CellyType.KNEE_SLIDE if is_goal_scorer else CellyType.VICTORY_HOP)

	var can_shoot := has_shot_possession(puck, all_skaters)
	if by_just and not _was_charging:
		if can_shoot:
			input_drop_pass = true
		else:
			call_for_pass.emit(self)
			SoundSynth.play_sfx("pass_call", -3.0)

	var poke_via_trig := false
	var has_shot_stamina := is_goalie or stamina >= SHOT_MIN_STAMINA
	if _was_charging:
		if by_just:
			input_charging = false
			input_release_shot = false
			_was_charging = false
			if stick != null:
				stick.cancel_charge()
		elif not trig_held:
			input_release_shot = true
			input_charging = false
			_was_charging = false
		else:
			input_charging = true
			input_release_shot = false
	elif trig_just:
		if can_shoot:
			if has_shot_stamina:
				input_charging = true
				_was_charging = true
				input_release_shot = false
			else:
				input_charging = false
				input_release_shot = false
				_notify_stamina_denied("shot")
		else:
			poke_via_trig = true
			input_charging = false
			input_release_shot = false
	else:
		input_charging = false
		input_release_shot = false

	input_poke = poke_via_trig


func _update_local_camera(delta: float) -> void:
	if camera == null or camera_pivot == null:
		return
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if _shot_kick_shake > 0.0:
		_shot_kick_shake = maxf(0.0, _shot_kick_shake - delta * 1.1)

	# Screen shake while holding a full slapshot (golf-meter tension!) or right after ripping one
	var tension_shake := stick.slap_shake_intensity if stick != null else 0.0
	var total_shake := clampf(tension_shake + _shot_kick_shake * 3.5, 0.0, 1.2)
	var shake_off := Vector3.ZERO
	var shake_roll := 0.0
	if total_shake > 0.001:
		_shake_time += delta * 48.0
		var amp := total_shake * 0.026
		shake_off = Vector3(
			sin(_shake_time * 1.13) * amp,
			cos(_shake_time * 1.47) * amp * 0.85,
			0.0
		)
		shake_roll = sin(_shake_time * 0.91) * total_shake * 0.015

	var standing_eye := lerpf(1.54, 0.98 if is_goalie else 1.04, crouch_blend)
	var eye_height := 0.62 if knockdown_timer > 0.0 else standing_eye
	var kd_roll := 0.34 if knockdown_timer > 0.0 else 0.0
	var celly_yaw_extra := 0.0
	var celly_pitch_extra := 0.0
	var celly_fov_extra := 0.0
	if active_celly != CellyType.NONE and _celly_timer > 0.0 and not GameConfig.third_person_camera and vr_rig == null:
		var cp := 1.0 - clampf(_celly_timer / maxf(_celly_duration, 0.01), 0.0, 1.0)
		var env := sin(cp * PI)
		if active_celly == CellyType.KNEE_SLIDE:
			eye_height = lerpf(eye_height, 0.84, env)
			celly_pitch_extra = 0.14 * env
			kd_roll += 0.10 * env
			celly_fov_extra = 6.0 * env
		elif active_celly == CellyType.TORNADO_SPIN:
			eye_height += 0.24 * env
			celly_yaw_extra = cp * TAU * 2.0
			celly_fov_extra = 5.0 * env
		elif active_celly == CellyType.SUPERMAN_SLIDE:
			eye_height = lerpf(eye_height, 0.50, env)
			celly_pitch_extra = -0.06 * env
			kd_roll += sin(cp * TAU) * 0.12
			celly_fov_extra = 8.0 * env

	if camera_pivot.top_level:
		var interp_origin := get_global_transform_interpolated().origin
		var target_pivot_pos := interp_origin + Vector3(0.0, eye_height, 0.0)
		camera_pivot.global_position = Vector3(target_pivot_pos.x, lerpf(camera_pivot.global_position.y, target_pivot_pos.y, clampf(delta * 12.0, 0.0, 1.0)), target_pivot_pos.z)
		camera_pivot.rotation = Vector3(clampf(look_pitch + celly_pitch_extra, -0.85, 0.72), look_yaw + celly_yaw_extra, lerpf(camera_pivot.rotation.z, shake_roll + kd_roll, clampf(delta * 14.0, 0.0, 1.0)))
	else:
		camera_pivot.rotation.x = clampf(look_pitch + celly_pitch_extra, -0.85, 0.72)
		camera_pivot.rotation.y = celly_yaw_extra
		camera_pivot.rotation.z = shake_roll + kd_roll
	if GameConfig.third_person_camera:
		camera.position = camera.position.lerp(Vector3(0.0, 1.35, 3.95) + shake_off, clampf(delta * 10.0, 0.0, 1.0))
	else:
		var bob := sin(Time.get_ticks_msec() * 0.0085) * clampf(horiz_speed / 9.4, 0.0, 1.0) * 0.024
		camera.position = camera.position.lerp(Vector3(0.0, bob, 0.0), clampf(delta * 16.0, 0.0, 1.0)) + shake_off
	# Animate 1st-person gloved Fist Bump punch cleanly in foreground!
	if _fp_fist_mesh != null:
		var show_fp_fist := (active_celly == CellyType.FIST_BUMP) and _celly_timer > 0.0 and not GameConfig.third_person_camera and vr_rig == null
		_fp_fist_mesh.visible = show_fp_fist
		if show_fp_fist:
			var fp_p := 1.0 - clampf(_celly_timer / maxf(_celly_duration, 0.01), 0.0, 1.0)
			var punch := sin(fp_p * PI)
			_fp_fist_mesh.position = Vector3(lerpf(0.28, 0.04, punch), lerpf(-0.34, -0.14, punch), lerpf(-0.38, -0.78, punch))
			_fp_fist_mesh.scale = Vector3.ONE * (1.0 + punch * 0.22)
	var target_fov := GameConfig.fov + clampf(horiz_speed * 0.36, 0.0, 5.2) + (3.0 if dash_timer > 0.0 else 0.0) + celly_fov_extra
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 8.5, 0.0, 1.0))


func apply_remote_input(data: Dictionary) -> void:
	input_move = Vector2(float(data.get("mx", 0.0)), float(data.get("my", 0.0)))
	look_yaw = float(data.get("y", look_yaw))
	look_pitch = float(data.get("lp", look_pitch))
	input_stick_offset = Vector2(float(data.get("sx", 0.36)), float(data.get("sy", 0.0)))
	input_aim_high = bool(data.get("ah", false))
	input_charging = bool(data.get("c", false))
	if bool(data.get("rs", false)):
		input_release_shot = true
	if bool(data.get("d", false)):
		input_dash = true
	input_turbo = bool(data.get("tb", false))
	if bool(data.get("p", false)):
		input_poke = true
	if bool(data.get("dp", false)):
		input_drop_pass = true
	input_crouch = bool(data.get("cr", false))
	if bool(data.get("gd", false)):
		input_goalie_dive = true
	if bool(data.get("cp", false)):
		input_cover_puck = true


func has_pending_network_action() -> bool:
	return _net_pending_release_shot or _net_pending_dash or _net_pending_poke or _net_pending_drop_pass or _net_pending_goalie_dive or _net_pending_cover_puck


func serialize_input_packet() -> Dictionary:
	var rs := input_release_shot or _net_pending_release_shot
	var d := input_dash or _net_pending_dash
	var p := input_poke or _net_pending_poke
	var dp := input_drop_pass or _net_pending_drop_pass
	var gd := input_goalie_dive or _net_pending_goalie_dive
	var cp := input_cover_puck or _net_pending_cover_puck
	_net_pending_release_shot = false
	_net_pending_dash = false
	_net_pending_poke = false
	_net_pending_drop_pass = false
	_net_pending_goalie_dive = false
	_net_pending_cover_puck = false
	return {
		"mx": snappedf(input_move.x, 0.01),
		"my": snappedf(input_move.y, 0.01),
		"y": snappedf(look_yaw, 0.005),
		"lp": snappedf(look_pitch, 0.005),
		"sx": snappedf(input_stick_offset.x, 0.01),
		"sy": snappedf(input_stick_offset.y, 0.01),
		"ah": input_aim_high,
		"c": input_charging,
		"rs": rs,
		"d": d,
		"tb": input_turbo,
		"p": p,
		"dp": dp,
		"cr": input_crouch,
		"gd": gd,
		"cp": cp,
	}


func apply_network_snapshot(pos: Vector3, yaw: float, st_off: Vector2, chg: float, exhausted: bool = false, net_stamina: float = -1.0, net_turbo: bool = false, net_crouching: bool = false) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_stick = st_off
	_net_charge = chg
	_net_exhausted = exhausted
	_net_crouching = net_crouching
	if net_stamina >= 0.0:
		stamina = net_stamina
		turbo_active = net_turbo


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
