extends CharacterBody3D
class_name RefereeController

enum RefState { FACEOFF_PREP, DROP_RETREAT, FOLLOW_PLAY, WHISTLE, GOAL_SIGNAL, RETRIEVE_PUCK, CARRY_TO_FACEOFF }
enum RefSignal {
	NONE = 0,
	STOP_PLAY = 1,
	WASH_OUT = 2,
	TRIPPING = 3,
	INTERFERENCE = 4,
	GOALIE_INTERFERENCE = 5,
	BOARDING = 6,
	ABUSE_OF_OFFICIAL = 7,
	PENALTY_POINT = 8,
	GOAL_POINT = 9,
}

const SIGNAL_NAMES := {
	RefSignal.NONE: "",
	RefSignal.STOP_PLAY: "PLAY STOPPED",
	RefSignal.WASH_OUT: "DEAD PUCK / WASH-OUT",
	RefSignal.TRIPPING: "TRIPPING",
	RefSignal.INTERFERENCE: "INTERFERENCE",
	RefSignal.GOALIE_INTERFERENCE: "GOALIE INTERFERENCE",
	RefSignal.BOARDING: "BOARDING",
	RefSignal.ABUSE_OF_OFFICIAL: "MISCONDUCT / ABUSE OF OFFICIAL",
	RefSignal.PENALTY_POINT: "PENALTY",
	RefSignal.GOAL_POINT: "GOAL!",
}

const MAX_REF_SPEED := 8.1 # Slightly slower than skaters (9.4)
const TURBO_REF_SPEED := 10.1 # Stamina-powered hustle catch-up speed (beats base skaters 9.4)
const REF_SKATE_ACCEL := 14.2 # Steady skating acceleration (no explosive player check/dash jolt)
const MAX_STAMINA := 3.4 # Longer stamina tank than skaters (2.0) for sustained catch-up hustle
const TURBO_MIN_USE := 0.85 # 25% minimum bar threshold for ref hustle
const TURBO_DRAIN_RATE := 0.46 # ~7.4s sustained catch-up hustle
const TURBO_REGEN_DELAY := 0.55
const STAMINA_REGEN := 0.24 # Slower recharge (~14s full vs skaters' ~4.8s)

var display_name: String = "Referee"
var team: int = GameConfig.TEAM_REFEREE
var is_referee: bool = true
var is_goalie: bool = false
var is_player_controlled: bool = false
var is_local_human: bool = false
var no_rules_mode: bool = false # When rules aren't enforced: no passive puck/player collision, fun low-threshold checks!
var ref_index: int = 0 # 0 = Lead Ref (REF 1), 1 = Back Ref (REF 2 in 5v5 2-Ref mode)
var ref_peer_id: int = -1
var two_ref_mode: bool = false
var partner_ref: Node3D = null
var bot_behavior_id: String = "balanced"
var bot_behavior_profile: Dictionary = {}
var state: int = RefState.FOLLOW_PLAY

var look_yaw: float = 0.0
var look_pitch: float = -0.10
var _prev_look_yaw: float = 0.0
var _prev_look_pitch: float = -0.10
var _look_ang_speed: float = 0.0
var _recent_look_sweep: float = 0.0 # Catches rapid mouse-shake scanning even within a single tick!
var _shake_blur_timer: float = 0.0
var controls_locked: bool = false
var look_locked: bool = false
var stamina: float = MAX_STAMINA
var turbo_active: bool = false
var _turbo_regen_cd: float = 0.0
var _boost_blend: float = 0.0 # Smoothly ramps boost speed without a sudden player-style jolt

var stun_timer: float = 0.0
var knockdown_timer: float = 0.0
var over_boards_phase: int = 0 # 0 = on ice, 1 = launched over boards, 2 = climbing back in
var _over_boards_timer: float = 0.0
var _over_boards_start: Vector3 = Vector3.ZERO
var _over_boards_outside: Vector3 = Vector3.ZERO
var _over_boards_return: Vector3 = Vector3.ZERO
var _over_boards_normal: Vector3 = Vector3.RIGHT

var camera_pivot: Node3D
var camera: Camera3D
var vr_rig: Node3D = null
var _audio_listener: AudioListener3D
var _skate_audio: AudioStreamPlayer3D
var _stride_accum: float = 0.0
var _was_braking: bool = false
var _head_parts: Array[Node3D] = []

var _collider: CollisionShape3D
var _body_pivot: Node3D
var _left_arm: Node3D
var _left_forearm: Node3D
var _right_arm: Node3D
var _right_forearm: Node3D
var _right_hand_anchor: Node3D
var _fp_arms_root: Node3D
var _fp_left_arm: Node3D
var _fp_left_forearm: Node3D
var _fp_right_arm: Node3D
var _fp_right_forearm: Node3D
var _fp_whistle_node: Node3D
var _tp_whistle_node: Node3D
var _mouth_whistle: MeshInstance3D
var _fp_arms_show: float = 0.0
var _is_first_person: bool = false
var _whistle_ring: MeshInstance3D
var _eyes: Array[Node3D] = []
var _name_label: Label3D
var _voice_label: Label3D
var whistle_prep_progress: float = 0.0 # 0..1 manual whistle hold progress (raises whistle to mouth!)
var _whistle_prep_blend: float = 0.0

var active_signal: int = RefSignal.NONE
var _signal_timer: float = 0.0
var _signal_duration: float = 2.65
var _signal_elapsed: float = 0.0

var _target_pos: Vector3 = Vector3(13.5, 0.0, 0.0)
var _faceoff_stand_pos: Vector3 = Vector3.ZERO
var _faceoff_align_yaw: float = 0.0
var _faceoff_aligning: bool = false
var _faceoff_look_ease_timer: float = 0.0
var _look_target: Vector3 = Vector3.ZERO
var _faceoff_spot: Vector3 = Vector3.ZERO
var _retrieve_target: Vector3 = Vector3.ZERO
var _carry_dot_target: Vector3 = Vector3.ZERO
var carrying_puck: bool = false
var _patrol_side: float = 1.0 # +1 = +X boards, -1 = -X boards
var _state_timer: float = 0.0
var _stride_phase: float = 0.0
var _squash: Vector3 = Vector3.ONE
var _drop_arm_anim: float = 0.0
var _whistle_pulse: float = 0.0
var faceoff_telegraph: float = 0.0 # 0..1 subtle arm raise/twitch right before AI ref drops puck
var _fakeout_anim: float = 0.0 # 0..1 quick downward dip-and-yank fakeout pump by player ref
var faceoff_protection_timer: float = 0.0 # Grace window protecting ref from knockdowns during & right after faceoffs!
var _net_pos: Vector3 = Vector3.ZERO
var _net_yaw: float = 0.0
var _net_pitch: float = -0.10
var _net_vel: Vector3 = Vector3.ZERO
var _has_net_pose: bool = false
var preview_mode: bool = false
var _ref_style_opts: Dictionary = {}


func _ready() -> void:
	if preview_mode:
		_build_visuals()
		set_physics_process(false)
		set_process(false)
		set_process_input(false)
		return
	add_to_group("referee")
	add_to_group("skaters")
	collision_layer = 0 if no_rules_mode else 2 # Same layer as skaters when rules are ON; 0 in No-Rules Mode
	collision_mask = 1 if no_rules_mode else (1 | 2) # Collides with arena (+ skaters when rules are ON)

	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.44
	cap.height = 1.62
	_collider.shape = cap
	_collider.position = Vector3(0.0, 0.85, 0.0)
	add_child(_collider)

	_build_visuals()

	camera_pivot = Node3D.new()
	camera_pivot.name = "RefCameraPivot"
	camera_pivot.position = Vector3(0.0, 1.54, 0.0)
	add_child(camera_pivot)

	camera = Camera3D.new()
	camera.name = "RefCamera"
	camera.fov = GameConfig.fov
	camera.near = 0.08
	camera.far = 260.0
	camera_pivot.add_child(camera)

	_audio_listener = AudioListener3D.new()
	_audio_listener.name = "RefAudioListener3D"
	camera_pivot.add_child(_audio_listener)

	_build_fp_arms()

	_skate_audio = AudioStreamPlayer3D.new()
	_skate_audio.name = "RefSkateAudio3D"
	_skate_audio.bus = SoundSynth.get_arena_sfx_bus_name()
	_skate_audio.unit_size = 4.5
	_skate_audio.max_distance = 14.0
	_skate_audio.max_db = -4.0
	_skate_audio.volume_db = -60.0
	_skate_audio.stream = SoundSynth.get_loop_stream("skate_glide_loop")
	add_child(_skate_audio)


func enable_player_control(local: bool) -> void:
	var was_local := is_local_human
	is_player_controlled = true
	is_local_human = local
	if local and not was_local:
		velocity = Vector3.ZERO
		_faceoff_aligning = false
		_faceoff_look_ease_timer = 0.0
		_has_net_pose = false
		controls_locked = false
		look_locked = false
		look_yaw = rotation.y
		_prev_look_yaw = look_yaw
		look_pitch = clampf(look_pitch, -0.78, 0.62)
		_prev_look_pitch = look_pitch
	if camera != null:
		camera.current = is_local_human
	if _audio_listener != null and is_local_human and DisplayServer.get_name() != "headless":
		_audio_listener.make_current()
	if is_local_human and camera_pivot != null:
		camera_pivot.top_level = true
		camera_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if not was_local:
			camera_pivot.global_position = global_position + Vector3(0.0, 1.54, 0.0)
			camera_pivot.rotation = Vector3(look_pitch, look_yaw, 0.0)
		if camera != null:
			camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_set_first_person_visuals(is_local_human and not GameConfig.third_person_camera)


func _set_first_person_visuals(fp: bool) -> void:
	_is_first_person = fp
	if _body_pivot != null:
		_body_pivot.visible = not fp
	for n in _head_parts:
		if n != null and is_instance_valid(n):
			n.visible = not fp
	if _name_label != null:
		_name_label.visible = not fp
	if _fp_arms_root != null:
		_fp_arms_root.visible = fp and is_player_controlled and is_local_human and (vr_rig == null) and _fp_arms_show > 0.03


func set_no_rules_mode(enabled: bool) -> void:
	no_rules_mode = enabled
	if enabled:
		# No passive collision with puck or skaters — only arena boards, while players can still deliberately check the ref for fun!
		collision_layer = 0
		collision_mask = 1
	else:
		collision_layer = 2
		collision_layer = 0 if no_rules_mode else 2
	collision_mask = 1 if no_rules_mode else (1 | 2)


func set_bot_behavior(behavior_id: String) -> void:
	bot_behavior_profile = GameConfig.get_ref_bot_profile(behavior_id)
	bot_behavior_id = str(bot_behavior_profile.get("id", "balanced"))


func configure_ref_role(idx: int, is_two_ref: bool, partner: Node3D = null, peer_id: int = -1, player_name: String = "") -> void:
	ref_index = idx
	two_ref_mode = is_two_ref
	partner_ref = partner
	ref_peer_id = peer_id
	_patrol_side = 1.0 if idx == 0 else -1.0
	var clean_name := player_name.strip_edges()
	if peer_id > 0 and not clean_name.is_empty():
		display_name = clean_name
		if _name_label != null:
			_name_label.text = ("[REF %d] %s" % [idx + 1, clean_name]) if is_two_ref else ("[REF] %s" % clean_name)
	else:
		display_name = ("Referee %d" % (idx + 1)) if is_two_ref else "Referee"
		if _name_label != null:
			_name_label.text = ("REF %d" % (idx + 1)) if is_two_ref else "REF"


func serialize_ref_state() -> Dictionary:
	return {
		"x": snappedf(global_position.x, 0.02),
		"y": snappedf(global_position.y, 0.02),
		"z": snappedf(global_position.z, 0.02),
		"yw": snappedf(look_yaw, 0.01),
		"pt": snappedf(look_pitch, 0.01),
		"vx": snappedf(velocity.x, 0.05),
		"vz": snappedf(velocity.z, 0.05),
		"sg": active_signal,
	}


func apply_network_pose(pos: Vector3, yaw: float, pitch: float, vel: Vector3, sig: int = -1) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_pitch = pitch
	_net_vel = vel
	_has_net_pose = true
	if sig >= 0 and sig != active_signal:
		if sig == RefSignal.NONE:
			active_signal = RefSignal.NONE
			_signal_timer = 0.0
		else:
			trigger_hand_signal(sig, 2.2)


func prepare_partner_faceoff_watch(spot: Vector3) -> void:
	# Back Ref (REF 2) takes a clean opposite-wing vantage point during faceoffs without colliding with Lead Ref!
	state = RefState.FOLLOW_PLAY
	carrying_puck = false
	over_boards_phase = 0
	_over_boards_timer = 0.0
	stun_timer = 0.0
	knockdown_timer = 0.0
	faceoff_protection_timer = 3.0
	collision_layer = 0 if no_rules_mode else 2
	collision_mask = 1 if no_rules_mode else (1 | 2)
	var lead_side := 1.0 if spot.x >= 0.0 else -1.0
	_patrol_side = -lead_side
	var watch_x := _patrol_side * clampf(absf(spot.x) + 7.2, 7.2, GameConfig.RINK_HALF_WIDTH - 2.6)
	var z_shift := -3.8 if spot.z >= 0.0 else 3.8
	var watch_pos := GameConfig.clamp_point_inside_rink(Vector3(watch_x, 0.0, clampf(spot.z + z_shift, -22.0, 22.0)), 2.2)
	global_position = Vector3(watch_pos.x, 0.05, watch_pos.z)
	velocity = Vector3.ZERO
	_target_pos = global_position
	_look_target = Vector3(spot.x, 0.4, spot.z)
	var to_dot := _look_target - global_position
	rotation.y = atan2(-to_dot.x, -to_dot.z)
	look_yaw = rotation.y
	look_pitch = -0.10
	reset_physics_interpolation()
	if camera_pivot != null and camera_pivot.top_level:
		camera_pivot.global_position = global_position + Vector3(0.0, 1.54, 0.0)
		camera_pivot.rotation = Vector3(look_pitch, look_yaw, 0.0)


func trigger_faceoff_wave_out(target_pos: Vector3) -> void:
	_look_target = target_pos
	_whistle_pulse = 0.72
	_squash = Vector3(0.90, 1.16, 0.90)
	if _whistle_ring != null:
		_whistle_ring.visible = true
		_whistle_ring.scale = Vector3.ONE * 0.45
	trigger_hand_signal(RefSignal.WASH_OUT, 1.75)
	SoundSynth.play_sfx_3d("whistle", global_position + Vector3(0.0, 1.5, 0.0), -1.0, 1.24, 42.0, 10.0)


func trigger_live_warning(target_pos: Vector3) -> void:
	# Play stays LIVE (no stoppage whistle!) — crisp wave-off hand gesture & sharp vocal chirp!
	_look_target = target_pos
	_squash = Vector3(0.92, 1.12, 0.92)
	trigger_hand_signal(RefSignal.WASH_OUT, 1.55)
	SoundSynth.play_sfx_3d("pass_call", global_position + Vector3(0.0, 1.5, 0.0), -1.5, 1.16, 38.0, 9.0)


func is_turbo_usable() -> bool:
	return turbo_active or stamina >= TURBO_MIN_USE


func get_stamina_ratio() -> float:
	return clampf(stamina / MAX_STAMINA, 0.0, 1.0)


func set_vr_rig(rig: Node3D) -> void:
	vr_rig = rig
	if vr_rig != null:
		_set_first_person_visuals(true)


func get_look_forward() -> Vector3:
	if vr_rig != null and XRManager.is_vr_active() and is_player_controlled:
		var dom := vr_rig.call("get_dominant_controller") as XRController3D
		if dom != null:
			return -dom.global_transform.basis.z.normalized()
		return vr_rig.call("get_head_forward_world")
	if camera != null and is_instance_valid(camera) and is_player_controlled:
		return -camera.global_transform.basis.z
	return -Basis.from_euler(Vector3(look_pitch, rotation.y, 0.0), EULER_ORDER_YXZ).z


func is_view_shaking() -> bool:
	return _shake_blur_timer > 0.0 or _recent_look_sweep > 2.2 or _look_ang_speed > 5.5


func can_clearly_see_position(world_pos: Vector3, max_dist: float = 24.0, min_dot: float = 0.64) -> bool:
	# Prevents shaking the camera rapidly to fish for infractions — requires a steady, direct view!
	if is_view_shaking():
		return false
	var eff_dot := maxf(min_dot, 0.72) if over_boards_phase > 0 else min_dot
	var eff_dist := max_dist * 0.75 if over_boards_phase > 0 else max_dist
	return can_see_position(world_pos, eff_dist, eff_dot)


func can_see_position(world_pos: Vector3, max_dist: float = 26.0, min_dot: float = 0.42) -> bool:
	var origin := camera.global_position if (camera != null and is_instance_valid(camera) and is_player_controlled) else (global_position + Vector3(0.0, 1.54, 0.0))
	var to_p := world_pos - origin
	var dist := to_p.length()
	if dist > max_dist or dist < 0.05:
		return false
	var fwd := get_look_forward().normalized()
	return fwd.dot(to_p / dist) >= min_dot


func get_aimed_skater(all_skaters: Array, max_dist: float = 30.0) -> Node:
	var origin := camera.global_position if (camera != null and is_instance_valid(camera) and is_player_controlled) else (global_position + Vector3(0.0, 1.54, 0.0))
	var fwd := get_look_forward().normalized()
	var best: Node = null
	var best_score := 0.80 # Responsive reticle aiming cone for guessing / manual calls
	for s in all_skaters:
		if s == null or not is_instance_valid(s) or s.is_in_group("referee"):
			continue
		if s.get("is_goalie") == true or s.get("in_penalty_box") == true:
			continue
		var target_pos := (s as Node3D).global_position + Vector3(0.0, 0.95, 0.0)
		var to_s := target_pos - origin
		var d := to_s.length()
		if d < 0.4 or d > max_dist:
			continue
		var dot_val := fwd.dot(to_s / d)
		if dot_val > best_score:
			best_score = dot_val
			best = s
	return best


func _process(delta: float) -> void:
	if not is_player_controlled or not is_local_human:
		return
	_poll_controller_look(delta)
	_update_local_camera(delta)


func _input(event: InputEvent) -> void:
	if not is_player_controlled or not is_local_human or look_locked:
		return
	if DisplayServer.get_name() != "headless" and not DisplayServer.window_is_focused():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		apply_mouse_look((event as InputEventMouseMotion).relative)


func apply_mouse_look(relative: Vector2) -> void:
	if relative.length_squared() > 6.25:
		_faceoff_look_ease_timer = 0.0
	var y_sign := -1.0 if GameConfig.invert_y else 1.0
	var dy := absf(relative.x * GameConfig.mouse_sensitivity)
	var dp := absf(relative.y * GameConfig.mouse_sensitivity)
	var step_ang := sqrt(dy * dy + dp * dp)
	_recent_look_sweep = minf(4.8, _recent_look_sweep + step_ang)
	if _recent_look_sweep > 2.1:
		_shake_blur_timer = 0.45
	look_yaw -= relative.x * GameConfig.mouse_sensitivity
	look_pitch = clampf(look_pitch - relative.y * GameConfig.mouse_sensitivity * y_sign, -0.78, 0.62)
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
	var raw_look := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
	var mag := raw_look.length()
	var dz := GameConfig.controller_deadzone
	if mag <= dz:
		return
	if mag > dz + 0.06:
		_faceoff_look_ease_timer = 0.0
	var norm := clampf((mag - dz) / maxf(0.05, 1.0 - dz), 0.0, 1.0)
	var curved := raw_look.normalized() * pow(norm, 1.55)
	var y_sign := -1.0 if GameConfig.invert_y else 1.0
	look_yaw -= curved.x * GameConfig.controller_sensitivity * delta
	look_pitch = clampf(look_pitch - curved.y * GameConfig.controller_sensitivity * 0.72 * y_sign * delta, -0.78, 0.62)


func _update_local_camera(delta: float) -> void:
	if camera == null or camera_pivot == null:
		return
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var eye_height := 0.62 if knockdown_timer > 0.0 else 1.54
	var kd_roll := 0.34 if knockdown_timer > 0.0 else 0.0
	if camera_pivot.top_level:
		var interp_origin := get_global_transform_interpolated().origin
		var target_pivot_pos := interp_origin + Vector3(0.0, eye_height, 0.0)
		camera_pivot.global_position = Vector3(target_pivot_pos.x, lerpf(camera_pivot.global_position.y, target_pivot_pos.y, clampf(delta * 12.0, 0.0, 1.0)), target_pivot_pos.z)
		camera_pivot.rotation = Vector3(look_pitch, look_yaw, lerpf(camera_pivot.rotation.z, kd_roll, clampf(delta * 14.0, 0.0, 1.0)))
	if GameConfig.third_person_camera:
		camera.position = camera.position.lerp(Vector3(0.0, 1.35, 3.85), clampf(delta * 12.0, 0.0, 1.0))
	else:
		var bob := sin(Time.get_ticks_msec() * 0.0085) * clampf(horiz_speed / 9.4, 0.0, 1.0) * 0.022
		camera.position = camera.position.lerp(Vector3(0.0, bob, 0.0), clampf(delta * 16.0, 0.0, 1.0))
	var target_fov := GameConfig.fov + clampf(horiz_speed * 0.34, 0.0, 5.0) + (2.8 if turbo_active else 0.0)
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 8.5, 0.0, 1.0))


func apply_ref_appearance(style_opts: Dictionary) -> void:
	_ref_style_opts = style_opts.duplicate()
	if _body_pivot != null and is_instance_valid(_body_pivot):
		_body_pivot.queue_free()
		_body_pivot = null
	if _whistle_ring != null and is_instance_valid(_whistle_ring):
		_whistle_ring.queue_free()
		_whistle_ring = null
	if _name_label != null and is_instance_valid(_name_label):
		var prev_txt := _name_label.text
		_name_label.queue_free()
		_name_label = null
		if _voice_label != null and is_instance_valid(_voice_label):
			_voice_label.queue_free()
			_voice_label = null
		_build_visuals()
		if _name_label != null:
			_name_label.text = prev_txt
	else:
		if _voice_label != null and is_instance_valid(_voice_label):
			_voice_label.queue_free()
			_voice_label = null
		_build_visuals()
	if _fp_arms_root != null and is_instance_valid(_fp_arms_root):
		_fp_arms_root.queue_free()
		_fp_arms_root = null
		_build_fp_arms()
	_set_first_person_visuals(_is_first_person)


func step_preview_animation(delta: float) -> void:
	if _signal_timer > 0.0:
		_signal_timer = maxf(0.0, _signal_timer - delta)
		_signal_elapsed += delta
		if _signal_timer <= 0.0:
			active_signal = RefSignal.NONE
	_animate_ref(delta)


func _build_visuals() -> void:
	_body_pivot = Node3D.new()
	_body_pivot.name = "RefBodyPivot"
	add_child(_body_pivot)

	var ref_helmet := clampi(int(_ref_style_opts.get("ref_helmet_style", 0)), 0, GameConfig.REF_HELMET_STYLES.size() - 1)
	var ref_band_idx := clampi(int(_ref_style_opts.get("ref_armband_index", 0)), 0, GameConfig.REF_ARMBAND_COLORS.size() - 1)
	var ref_whistle_idx := clampi(int(_ref_style_opts.get("ref_whistle_style", 0)), 0, GameConfig.REF_WHISTLE_STYLES.size() - 1)
	var eye_style := clampi(int(_ref_style_opts.get("eye_style", 0)), 0, GameConfig.EYE_STYLES.size() - 1)
	var skate_idx := clampi(int(_ref_style_opts.get("skate_accent_index", 0)), 0, GameConfig.SKATE_ACCENT_COLORS.size() - 1)
	var jersey_num := int(_ref_style_opts.get("jersey_num", 0))
	var width_scale := clampf(float(_ref_style_opts.get("body_width", 1.0)), 0.88, 1.18)

	var band_col: Color = GameConfig.REF_ARMBAND_COLORS[ref_band_idx]["color"]
	var whistle_col: Color = GameConfig.REF_WHISTLE_STYLES[ref_whistle_idx]["color"]
	var skate_col: Color = GameConfig.SKATE_ACCENT_COLORS[skate_idx]["color"]

	var mat_white := GameConfig.make_bubbly_material(Color(0.95, 0.96, 0.98), 0.35, 0.25)
	var mat_black := GameConfig.make_bubbly_material(Color(0.12, 0.14, 0.18), 0.30, 0.28)
	var mat_orange := GameConfig.make_bubbly_material(band_col, 0.50, 0.22)
	var mat_silver := GameConfig.make_bubbly_material(whistle_col, 0.70, 0.15)
	var mat_skate := GameConfig.make_bubbly_material(skate_col, 0.72, 0.14)
	var mat_skin := GameConfig.make_bubbly_material(Color(0.98, 0.88, 0.76), 0.30, 0.32)

	# Black hockey pants / lower torso
	var pants := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = 0.38 * width_scale
	pmesh.bottom_radius = 0.35 * width_scale
	pmesh.height = 0.46
	pants.mesh = pmesh
	pants.material_override = mat_black
	pants.position = Vector3(0.0, 0.40, 0.0)
	_body_pivot.add_child(pants)

	# Striped referee jersey (white core + crisp black vertical stripes)
	var torso := MeshInstance3D.new()
	var tmesh := CapsuleMesh.new()
	tmesh.radius = 0.39 * width_scale
	tmesh.height = 0.96
	torso.mesh = tmesh
	torso.material_override = mat_white
	torso.position = Vector3(0.0, 0.96, 0.0)
	_body_pivot.add_child(torso)

	# 8 crisp vertical black referee stripes wrapping around torso
	for i in range(8):
		var a := float(i) * (TAU / 8.0)
		var stripe := MeshInstance3D.new()
		var smesh := BoxMesh.new()
		smesh.size = Vector3(0.09, 0.62, 0.06)
		stripe.mesh = smesh
		stripe.material_override = mat_black
		stripe.position = Vector3(sin(a) * (0.37 * width_scale), 0.94, cos(a) * (0.37 * width_scale))
		stripe.rotation.y = a
		_body_pivot.add_child(stripe)

	# Official back jersey number badge (when set!)
	if jersey_num > 0:
		var num_lbl := Label3D.new()
		num_lbl.name = "RefJerseyNumBack"
		num_lbl.text = str(jersey_num)
		num_lbl.font_size = 46
		num_lbl.modulate = band_col.lightened(0.25)
		num_lbl.outline_size = 12
		num_lbl.outline_modulate = Color(0.06, 0.08, 0.12)
		num_lbl.position = Vector3(0.0, 0.96, (0.39 * width_scale) + 0.04)
		_body_pivot.add_child(num_lbl)

	# Cute head + black referee helmet / retro cap + optional visor
	_head_parts.clear()
	var head := MeshInstance3D.new()
	var hmesh := SphereMesh.new()
	hmesh.radius = 0.30
	hmesh.height = 0.58
	head.mesh = hmesh
	head.material_override = mat_skin
	head.position = Vector3(0.0, 1.54, 0.0)
	_body_pivot.add_child(head)
	_head_parts.append(head)

	var helmet := MeshInstance3D.new()
	var hlm := SphereMesh.new()
	hlm.radius = 0.325
	hlm.height = 0.44
	helmet.mesh = hlm
	helmet.material_override = mat_black
	helmet.position = Vector3(0.0, 1.66, 0.02)
	_body_pivot.add_child(helmet)
	_head_parts.append(helmet)

	if ref_helmet == 3:
		# Classic Retro Official Cap brim!
		var brim := MeshInstance3D.new()
		brim.name = "RefCapBrim"
		var brm := BoxMesh.new()
		brm.size = Vector3(0.42, 0.045, 0.24)
		brim.mesh = brm
		brim.material_override = mat_black
		brim.position = Vector3(0.0, 1.66, -0.26)
		brim.rotation_degrees = Vector3(8.0, 0.0, 0.0)
		_body_pivot.add_child(brim)
		_head_parts.append(brim)
	elif ref_helmet == 1 or ref_helmet == 2:
		# Clear or Tinted Referee Visor!
		var rvisor := MeshInstance3D.new()
		rvisor.name = "RefHelmetVisor"
		var rvm := BoxMesh.new()
		rvm.size = Vector3(0.54, 0.14, 0.20)
		rvisor.mesh = rvm
		var rvmat := StandardMaterial3D.new()
		rvmat.albedo_color = Color(0.10, 0.14, 0.20, 0.72) if ref_helmet == 2 else Color(0.62, 0.90, 1.0, 0.44)
		rvmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rvmat.metallic = 0.45 if ref_helmet == 2 else 0.15
		rvmat.roughness = 0.08
		rvisor.material_override = rvmat
		rvisor.position = Vector3(0.0, 1.58, -0.24)
		_body_pivot.add_child(rvisor)
		_head_parts.append(rvisor)

	# Googly eyes facing -Z (forward) with customizable eye expression!
	_eyes.clear()
	for sx in [-1.0, 1.0]:
		var eye_white := MeshInstance3D.new()
		var ewm := SphereMesh.new()
		ewm.radius = 0.078
		ewm.height = 0.09 if eye_style == 2 else 0.156
		eye_white.mesh = ewm
		eye_white.material_override = mat_white
		eye_white.position = Vector3(sx * 0.11, 1.56, -0.25)
		if eye_style == 2:
			eye_white.rotation_degrees = Vector3(0.0, 0.0, -sx * 14.0)
		_body_pivot.add_child(eye_white)
		_head_parts.append(eye_white)

		var pupil := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 0.042
		pm.height = 0.055 if eye_style == 2 else 0.084
		pupil.mesh = pm
		pupil.material_override = mat_black
		pupil.position = Vector3(0.0, 0.0, -0.055)
		eye_white.add_child(pupil)
		_eyes.append(eye_white)

		if eye_style == 1:
			var brow := MeshInstance3D.new()
			var brm := BoxMesh.new()
			brm.size = Vector3(0.15, 0.04, 0.05)
			brow.mesh = brm
			brow.material_override = mat_black
			brow.position = Vector3(sx * 0.11, 1.65, -0.29)
			brow.rotation_degrees = Vector3(0.0, 0.0, sx * 24.0)
			_body_pivot.add_child(brow)
			_head_parts.append(brow)
		elif eye_style == 4:
			var glint := MeshInstance3D.new()
			var gm := SphereMesh.new()
			gm.radius = 0.020
			gm.height = 0.040
			glint.mesh = gm
			glint.material_override = GameConfig.make_bubbly_material(Color(1.0, 0.96, 0.56), 0.2, 0.1, 0.75)
			glint.position = Vector3(0.02, 0.028, -0.078)
			eye_white.add_child(glint)

	if eye_style == 3:
		var rshades_mat := StandardMaterial3D.new()
		rshades_mat.albedo_color = Color(0.06, 0.08, 0.12)
		rshades_mat.metallic = 0.80
		rshades_mat.roughness = 0.08
		var rbridge := MeshInstance3D.new()
		rbridge.name = "RefCoolShades"
		var rbm := BoxMesh.new()
		rbm.size = Vector3(0.42, 0.035, 0.04)
		rbridge.mesh = rbm
		rbridge.material_override = rshades_mat
		rbridge.position = Vector3(0.0, 1.58, -0.315)
		_body_pivot.add_child(rbridge)
		_head_parts.append(rbridge)
		for sx in [-1.0, 1.0]:
			var rlens := MeshInstance3D.new()
			var rlm := BoxMesh.new()
			rlm.size = Vector3(0.16, 0.11, 0.05)
			rlens.mesh = rlm
			rlens.material_override = rshades_mat
			rlens.position = Vector3(sx * 0.11, 1.56, -0.315)
			_body_pivot.add_child(rlens)
			_head_parts.append(rlens)

	# Whistle held near mouth (hidden when hand-held whistle is actively raised)
	_mouth_whistle = MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.032
	wm.bottom_radius = 0.032
	wm.height = 0.12
	_mouth_whistle.mesh = wm
	_mouth_whistle.material_override = mat_silver
	_mouth_whistle.position = Vector3(0.0, 1.43, -0.31)
	_mouth_whistle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_body_pivot.add_child(_mouth_whistle)
	_head_parts.append(_mouth_whistle)

	# Left & Right articulated 2-joint arms with customizable referee armbands!
	var l_rig := _make_ref_arm(-1.0, mat_white, mat_orange, mat_black)
	var r_rig := _make_ref_arm(1.0, mat_white, mat_orange, mat_black)
	_left_arm = l_rig["shoulder"]
	_left_forearm = l_rig["forearm"]
	_right_arm = r_rig["shoulder"]
	_right_forearm = r_rig["forearm"]
	_body_pivot.add_child(_left_arm)
	_body_pivot.add_child(_right_arm)

	_tp_whistle_node = _build_whistle_mesh(whistle_col)
	_tp_whistle_node.name = "ThirdPersonWhistle"
	_tp_whistle_node.position = Vector3(0.0, -0.31, -0.055)
	_tp_whistle_node.visible = false
	_left_forearm.add_child(_tp_whistle_node)

	_right_hand_anchor = Node3D.new()
	_right_hand_anchor.name = "RightHandPuckAnchor"
	_right_hand_anchor.position = Vector3(0.0, -0.28, -0.02)
	_right_forearm.add_child(_right_hand_anchor)

	# Skates
	for sx in [-1.0, 1.0]:
		var boot := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, 0.14, 0.34)
		boot.mesh = bm
		boot.material_override = mat_black
		boot.position = Vector3(sx * 0.18, 0.11, 0.0)
		_body_pivot.add_child(boot)

		var blade := MeshInstance3D.new()
		var blm := BoxMesh.new()
		blm.size = Vector3(0.04, 0.06, 0.38)
		blade.mesh = blm
		blade.material_override = mat_skate
		blade.position = Vector3(sx * 0.18, 0.03, 0.0)
		_body_pivot.add_child(blade)

	# Subtle expanding overhead whistle ring VFX
	_whistle_ring = MeshInstance3D.new()
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 0.30
	rmesh.outer_radius = 0.42
	_whistle_ring.mesh = rmesh
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.88, 0.24, 0.85)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.80, 0.18)
	rmat.emission_energy_multiplier = 1.4
	_whistle_ring.material_override = rmat
	_whistle_ring.position = Vector3(0.0, 2.05, 0.0)
	_whistle_ring.visible = false
	add_child(_whistle_ring)

	# Clean floating REF badge
	_name_label = Label3D.new()
	_name_label.text = "REF"
	_name_label.font_size = 36
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.modulate = Color(1.0, 0.92, 0.42)
	_name_label.outline_size = 8
	_name_label.outline_modulate = Color(0.08, 0.10, 0.14)
	_name_label.position = Vector3(0.0, 2.25, 0.0)
	add_child(_name_label)

	# Overhead proximity voice speaking indicator for human-controlled refs
	_voice_label = Label3D.new()
	_voice_label.name = "RefVoiceSpeakingBadge"
	_voice_label.text = "((•))"
	_voice_label.font_size = 38
	_voice_label.modulate = Color(0.32, 0.96, 1.0)
	_voice_label.outline_size = 10
	_voice_label.outline_modulate = Color(0.06, 0.16, 0.24)
	_voice_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_voice_label.position = Vector3(0.0, 2.62, 0.0)
	_voice_label.visible = false
	add_child(_voice_label)


func _make_ref_arm(side_x: float, sleeve_mat: Material, band_mat: Material, glove_mat: Material) -> Dictionary:
	var pivot := Node3D.new()
	pivot.position = Vector3(side_x * 0.44, 1.24, 0.0)

	# Upper arm + iconic bright orange referee armband
	var upper := MeshInstance3D.new()
	var um := CapsuleMesh.new()
	um.radius = 0.095
	um.height = 0.34
	upper.mesh = um
	upper.material_override = sleeve_mat
	upper.position = Vector3(0.0, -0.14, 0.0)
	pivot.add_child(upper)

	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.108
	bm.bottom_radius = 0.108
	bm.height = 0.13
	band.mesh = bm
	band.material_override = band_mat
	band.position = Vector3(0.0, -0.16, 0.0)
	pivot.add_child(band)

	# Articulated elbow pivot -> lower striped forearm + bubbly black ref glove/hand
	var forearm := Node3D.new()
	forearm.name = "ForearmPivot"
	forearm.position = Vector3(0.0, -0.27, 0.0)
	pivot.add_child(forearm)

	var lower := MeshInstance3D.new()
	var lm := CapsuleMesh.new()
	lm.radius = 0.084
	lm.height = 0.30
	lower.mesh = lm
	lower.material_override = sleeve_mat
	lower.position = Vector3(0.0, -0.12, 0.0)
	forearm.add_child(lower)

	var cuff := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.090
	cm.bottom_radius = 0.086
	cm.height = 0.075
	cuff.mesh = cm
	cuff.material_override = glove_mat
	cuff.position = Vector3(0.0, -0.21, 0.0)
	forearm.add_child(cuff)

	var hand := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.14, 0.15, 0.09)
	hand.mesh = hm
	hand.material_override = glove_mat
	hand.position = Vector3(0.0, -0.29, -0.01)
	forearm.add_child(hand)
	return {"shoulder": pivot, "forearm": forearm}


func _build_whistle_mesh(whistle_col: Color = Color(0.88, 0.92, 0.96)) -> Node3D:
	# Authentic metallic hockey finger-grip referee whistle!
	var root := Node3D.new()
	var mat_silver := StandardMaterial3D.new()
	mat_silver.albedo_color = whistle_col
	mat_silver.metallic = 0.88
	mat_silver.roughness = 0.18
	var mat_grip := GameConfig.make_bubbly_material(Color(0.10, 0.12, 0.15), 0.25, 0.35)

	# Round pea-whistle chamber
	var barrel := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.036
	bm.bottom_radius = 0.036
	bm.height = 0.072
	barrel.mesh = bm
	barrel.material_override = mat_silver
	barrel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	root.add_child(barrel)

	# Flattened mouthpiece angled toward the ref's lips
	var mouth := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.044, 0.024, 0.092)
	mouth.mesh = mm
	mouth.material_override = mat_silver
	mouth.position = Vector3(0.0, 0.012, 0.056)
	root.add_child(mouth)

	# Classic black finger-grip ring wrapping the ref's gloved fingers
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.018
	rm.outer_radius = 0.030
	ring.mesh = rm
	ring.material_override = mat_grip
	ring.position = Vector3(0.0, -0.024, -0.014)
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(ring)

	return root


func _build_fp_arms() -> void:
	# First-person viewmodel arms mounted cleanly to camera_pivot (zero torso clipping!)
	# so playing as the Ref clearly shows your own official hockey hand signals!
	if camera_pivot == null:
		return
	var ref_band_idx := clampi(int(_ref_style_opts.get("ref_armband_index", 0)), 0, GameConfig.REF_ARMBAND_COLORS.size() - 1)
	var ref_whistle_idx := clampi(int(_ref_style_opts.get("ref_whistle_style", 0)), 0, GameConfig.REF_WHISTLE_STYLES.size() - 1)
	var band_col: Color = GameConfig.REF_ARMBAND_COLORS[ref_band_idx]["color"]
	var whistle_col: Color = GameConfig.REF_WHISTLE_STYLES[ref_whistle_idx]["color"]

	var mat_white := GameConfig.make_bubbly_material(Color(0.95, 0.96, 0.98), 0.35, 0.25)
	var mat_orange := GameConfig.make_bubbly_material(band_col, 0.50, 0.22)
	var mat_black := GameConfig.make_bubbly_material(Color(0.12, 0.14, 0.18), 0.30, 0.28)

	_fp_arms_root = Node3D.new()
	_fp_arms_root.name = "FirstPersonRefArms"
	_fp_arms_root.position = Vector3(0.0, -0.78, -0.26)
	_fp_arms_root.scale = Vector3.ONE * 0.82
	_fp_arms_root.visible = false
	camera_pivot.add_child(_fp_arms_root)

	var fl := _make_ref_arm(-1.0, mat_white, mat_orange, mat_black)
	var fr := _make_ref_arm(1.0, mat_white, mat_orange, mat_black)
	_fp_left_arm = fl["shoulder"]
	_fp_left_forearm = fl["forearm"]
	_fp_right_arm = fr["shoulder"]
	_fp_right_forearm = fr["forearm"]
	_fp_left_arm.position = Vector3(-0.38, 0.0, 0.0)
	_fp_right_arm.position = Vector3(0.38, 0.0, 0.0)
	_fp_arms_root.add_child(_fp_left_arm)
	_fp_arms_root.add_child(_fp_right_arm)

	_fp_whistle_node = _build_whistle_mesh(whistle_col)
	_fp_whistle_node.name = "FirstPersonWhistle"
	_fp_whistle_node.position = Vector3(0.0, -0.30, -0.065)
	_fp_whistle_node.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	_fp_whistle_node.scale = Vector3.ONE * 1.15
	_fp_whistle_node.visible = false
	_fp_left_forearm.add_child(_fp_whistle_node)


func trigger_squash(scale_vec: Vector3) -> void:
	_squash = scale_vec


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
	stun_timer = 2.05
	knockdown_timer = 1.05
	velocity = Vector3.ZERO
	collision_mask = 0


func prepare_faceoff(spot: Vector3, smooth_align: bool = false) -> void:
	var already_here := smooth_align and state == RefState.FACEOFF_PREP and Vector2(_faceoff_spot.x - spot.x, _faceoff_spot.z - spot.z).length() < 0.65
	state = RefState.FACEOFF_PREP
	carrying_puck = true
	over_boards_phase = 0
	_over_boards_timer = 0.0
	stun_timer = 0.0
	knockdown_timer = 0.0
	faceoff_telegraph = 0.0
	_fakeout_anim = 0.0
	faceoff_protection_timer = maxf(faceoff_protection_timer, 3.0)
	collision_layer = 0 if no_rules_mode else 2
	collision_mask = 1 if no_rules_mode else (1 | 2)
	if already_here:
		return

	_faceoff_spot = Vector3(spot.x, 0.4, spot.z)
	_look_target = _faceoff_spot
	if smooth_align:
		# Pick the side of the faceoff dot matching the ref's approach & facing direction — no jarring 180° flip or snap!
		var rel_x := global_position.x - spot.x
		var rel_z := global_position.z - spot.z
		var fwd_x := -sin(look_yaw if is_player_controlled else rotation.y)
		if absf(rel_x) >= 0.45:
			_patrol_side = 1.0 if rel_x >= 0.0 else -1.0
		else:
			_patrol_side = -1.0 if fwd_x >= 0.0 else 1.0
		var z_nudge := clampf(rel_z * 0.14, -0.22, 0.22)
		var stand_offset := Vector3(_patrol_side * 0.98, 0.0, z_nudge)
		var stand_pos := GameConfig.clamp_point_inside_rink(Vector3(spot.x, 0.0, spot.z) + stand_offset, 1.8)
		_faceoff_stand_pos = Vector3(stand_pos.x, 0.05, stand_pos.z)
		_target_pos = _faceoff_stand_pos
		var to_dot_s := _faceoff_spot - _faceoff_stand_pos
		_faceoff_align_yaw = atan2(-to_dot_s.x, -to_dot_s.z)
		_faceoff_aligning = true
		_faceoff_look_ease_timer = 0.72
	else:
		_patrol_side = 1.0 if spot.x >= 0.0 else -1.0
		# Stand close beside the faceoff dot so the ref's extended right hand holds the puck right over the dot!
		var stand_offset := Vector3(_patrol_side * 0.96, 0.0, 0.0)
		var stand_pos := GameConfig.clamp_point_inside_rink(Vector3(spot.x, 0.0, spot.z) + stand_offset, 1.8)
		_faceoff_stand_pos = Vector3(stand_pos.x, 0.05, stand_pos.z)
		global_position = _faceoff_stand_pos
		velocity = Vector3.ZERO
		_target_pos = global_position
		_faceoff_aligning = false
		_faceoff_look_ease_timer = 0.0
		var to_dot := _look_target - global_position
		rotation.y = atan2(-to_dot.x, -to_dot.z)
		look_yaw = rotation.y
		look_pitch = -0.14
		reset_physics_interpolation()
		if camera_pivot != null and camera_pivot.top_level:
			camera_pivot.global_position = global_position + Vector3(0.0, 1.54, 0.0)
			camera_pivot.rotation = Vector3(look_pitch, look_yaw, 0.0)
	if _right_arm != null:
		_right_arm.rotation = Vector3(1.60, 0.36, -0.10)
	if _right_forearm != null:
		_right_forearm.rotation = Vector3.ZERO
	_drop_arm_anim = 0.0
	_whistle_pulse = 0.0
	active_signal = RefSignal.NONE
	_signal_timer = 0.0
	_signal_elapsed = 0.0
	if _whistle_ring != null:
		_whistle_ring.visible = false
	_squash = Vector3.ONE


func trigger_fakeout() -> void:
	if state != RefState.FACEOFF_PREP:
		return
	_fakeout_anim = 1.0
	_squash = Vector3(1.10, 0.92, 1.10)
	SoundSynth.play_sfx_3d("stick_whiff", get_puck_hand_world_pos(), -6.0, 1.24, 22.0, 5.0)


func get_puck_hand_world_pos() -> Vector3:
	if is_player_controlled:
		if vr_rig != null and XRManager.is_vr_active():
			var hp_vr: Vector3 = vr_rig.call("get_ref_hand_world_pos")
			hp_vr.y = maxf(0.26, hp_vr.y)
			return GameConfig.clamp_point_inside_rink(hp_vr, 0.9)
		var eye := camera.global_position if (camera != null and is_instance_valid(camera)) else (global_position + Vector3(0.0, 1.54, 0.0))
		var basis_look := camera.global_transform.basis if (camera != null and is_instance_valid(camera)) else Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0), EULER_ORDER_YXZ)
		var fwd := -basis_look.z
		var right_v := basis_look.x
		var up_v := basis_look.y
		var fake_dip := -sin(_fakeout_anim * PI) * 0.36
		var pos := eye + fwd * 0.94 + right_v * 0.16 + up_v * (-0.22 + fake_dip)
		pos.y = maxf(0.26, pos.y)
		return GameConfig.clamp_point_inside_rink(pos, 0.9)
	if _right_hand_anchor != null and is_instance_valid(_right_hand_anchor):
		var hp := _right_hand_anchor.global_position
		hp.y = maxf(0.26, hp.y)
		return hp
	return global_position + Vector3(0.0, 1.24, 0.0)


func is_faceoff_protected() -> bool:
	return state == RefState.FACEOFF_PREP \
		or state == RefState.DROP_RETREAT \
		or state == RefState.RETRIEVE_PUCK \
		or state == RefState.CARRY_TO_FACEOFF \
		or faceoff_protection_timer > 0.0


func trigger_puck_drop() -> void:
	state = RefState.DROP_RETREAT
	carrying_puck = false
	_faceoff_aligning = false
	_faceoff_look_ease_timer = 0.0
	_state_timer = 0.95
	faceoff_protection_timer = 2.8
	_drop_arm_anim = 1.0
	faceoff_telegraph = 0.0
	_fakeout_anim = 0.0
	_squash = Vector3(1.18, 0.84, 1.18)
	var retreat_x := _patrol_side * (GameConfig.RINK_HALF_WIDTH - 2.6)
	_target_pos = GameConfig.clamp_point_inside_rink(Vector3(retreat_x, 0.0, global_position.z), 2.2)


func get_active_signal_name() -> String:
	return str(SIGNAL_NAMES.get(active_signal, ""))


static func resolve_signal_from_reason(reason: String, is_penalty: bool = false) -> int:
	var r := reason.to_upper()
	if r.contains("TRIPPING"):
		return RefSignal.TRIPPING
	if r.contains("GOALIE INTERFERENCE"):
		return RefSignal.GOALIE_INTERFERENCE
	if r.contains("INTERFERENCE"):
		return RefSignal.INTERFERENCE
	if r.contains("BOARDING"):
		return RefSignal.BOARDING
	if r.contains("ABUSE") or r.contains("OFFICIAL") or r.contains("MISCONDUCT"):
		return RefSignal.ABUSE_OF_OFFICIAL
	if is_penalty or r.contains("DISCRETION") or r.contains("PENALTY"):
		return RefSignal.PENALTY_POINT
	if r.contains("COVERED") or r.contains("FROZEN"):
		return RefSignal.STOP_PLAY
	if r.contains("OUT OF PLAY") or r.contains("GLASS") or r.contains("INACCESSIBLE") or r.contains("WASH"):
		return RefSignal.WASH_OUT
	if r == "GOAL" or r.contains("GOAL!"):
		return RefSignal.GOAL_POINT
	return RefSignal.STOP_PLAY


func trigger_hand_signal(signal_type: int, duration: float = 2.65) -> void:
	active_signal = signal_type
	_signal_duration = maxf(0.8, duration)
	_signal_timer = _signal_duration
	_signal_elapsed = 0.0


func trigger_whistle(play_pos: Vector3, reason: String = "", is_penalty: bool = false) -> void:
	state = RefState.WHISTLE
	_state_timer = 2.5
	_look_target = play_pos
	_whistle_pulse = 1.0
	_squash = Vector3(0.84, 1.24, 0.84)
	if _whistle_ring != null:
		_whistle_ring.visible = true
		_whistle_ring.scale = Vector3.ONE * 0.5
	var sig := resolve_signal_from_reason(reason, is_penalty)
	trigger_hand_signal(sig, 2.75 if is_penalty else 2.35)
	SoundSynth.play_sfx_3d("whistle", global_position + Vector3(0.0, 1.5, 0.0), 1.0, 1.0, 48.0, 12.0)


func begin_retrieve_puck(puck_target: Vector3) -> void:
	state = RefState.RETRIEVE_PUCK
	carrying_puck = false
	_retrieve_target = GameConfig.clamp_point_inside_rink(Vector3(puck_target.x, 0.0, puck_target.z), 1.55)
	_look_target = _retrieve_target


func begin_carry_to_faceoff(faceoff_spot: Vector3) -> void:
	state = RefState.CARRY_TO_FACEOFF
	carrying_puck = true
	_faceoff_spot = Vector3(faceoff_spot.x, 0.4, faceoff_spot.z)
	_patrol_side = 1.0 if faceoff_spot.x >= 0.0 else -1.0
	var stand_offset := Vector3(_patrol_side * 0.96, 0.0, 0.0)
	_carry_dot_target = GameConfig.clamp_point_inside_rink(Vector3(faceoff_spot.x, 0.0, faceoff_spot.z) + stand_offset, 1.8)
	_look_target = _faceoff_spot


func get_carry_stand_pos() -> Vector3:
	return _carry_dot_target


func trigger_goal_signal(goal_pos: Vector3) -> void:
	state = RefState.GOAL_SIGNAL
	_state_timer = 4.4
	_look_target = goal_pos
	var side_x := 6.0 if global_position.x >= 0.0 else -6.0
	var gz := clampf(goal_pos.z * 0.82, -GameConfig.GOAL_LINE_Z + 3.0, GameConfig.GOAL_LINE_Z - 3.0)
	_target_pos = GameConfig.clamp_point_inside_rink(Vector3(side_x, 0.0, gz), 2.4)
	_squash = Vector3(0.80, 1.28, 0.80)
	trigger_hand_signal(RefSignal.GOAL_POINT, 3.0)


func step_referee(delta: float, puck: PuckController, all_skaters: Array) -> void:
	if _voice_label != null:
		var ref_talking := (ref_peer_id > 0) and (not is_local_human) and VoiceChatManager.is_peer_speaking(ref_peer_id)
		_voice_label.visible = ref_talking and (not _is_first_person)
		if ref_talking:
			var lvl := VoiceChatManager.get_peer_speaking_level(ref_peer_id)
			var pulse := 1.0 + lvl * 0.28 + sin(Time.get_ticks_msec() * 0.018) * 0.06
			_voice_label.scale = Vector3.ONE * pulse
		if _name_label != null:
			_name_label.modulate = Color(0.45, 1.0, 0.92) if ref_talking else Color(1.0, 0.92, 0.42)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
	if knockdown_timer > 0.0:
		knockdown_timer = maxf(0.0, knockdown_timer - delta)
	if state == RefState.FACEOFF_PREP or state == RefState.RETRIEVE_PUCK or state == RefState.CARRY_TO_FACEOFF:
		faceoff_protection_timer = maxf(faceoff_protection_timer, 2.8)
	elif faceoff_protection_timer > 0.0:
		faceoff_protection_timer = maxf(0.0, faceoff_protection_timer - delta)
	if _drop_arm_anim > 0.0:
		_drop_arm_anim = maxf(0.0, _drop_arm_anim - delta * 2.2)
	if _fakeout_anim > 0.0:
		_fakeout_anim = maxf(0.0, _fakeout_anim - delta * 3.8)
	if _whistle_pulse > 0.0:
		_whistle_pulse = maxf(0.0, _whistle_pulse - delta * 1.4)
		if _whistle_ring != null:
			var prog := 1.0 - _whistle_pulse
			_whistle_ring.scale = Vector3.ONE * lerpf(0.5, 2.3, prog)
			_whistle_ring.visible = _whistle_pulse > 0.02
	elif _whistle_ring != null:
		_whistle_ring.visible = false
	if _signal_timer > 0.0:
		_signal_timer = maxf(0.0, _signal_timer - delta)
		_signal_elapsed += delta
		if _signal_timer <= 0.0:
			active_signal = RefSignal.NONE

	if over_boards_phase > 0:
		_step_over_boards(delta)
		_animate_ref(delta)
		_update_ref_skate_audio(delta)
		return

	var puck_pos := puck.global_position if (puck != null and is_instance_valid(puck)) else Vector3.ZERO

	if stun_timer > 0.0:
		# Sliding on ice after getting body-checked!
		var hv := Vector3(velocity.x, 0.0, velocity.z).lerp(Vector3.ZERO, clampf(delta * 3.2, 0.0, 1.0))
		velocity.x = hv.x
		velocity.z = hv.z
	elif is_player_controlled:
		if is_local_human:
			_step_player_ref_skating(delta)
		else:
			# Remote human referee: never poll local keyboard/mouse! Interpolate from their network pose.
			if _has_net_pose:
				global_position = global_position.lerp(_net_pos, clampf(delta * 18.0, 0.0, 1.0))
				look_yaw = lerp_angle(look_yaw, _net_yaw, clampf(delta * 18.0, 0.0, 1.0))
				look_pitch = lerpf(look_pitch, _net_pitch, clampf(delta * 18.0, 0.0, 1.0))
				rotation.y = look_yaw
				velocity = _net_vel
			_animate_ref(delta)
			_update_ref_skate_audio(delta)
			return
	elif not NetworkManager.is_host and _has_net_pose:
		# Non-host client viewing an AI referee: interpolate from host snapshot
		global_position = global_position.lerp(_net_pos, clampf(delta * 16.0, 0.0, 1.0))
		look_yaw = lerp_angle(look_yaw, _net_yaw, clampf(delta * 16.0, 0.0, 1.0))
		look_pitch = lerpf(look_pitch, _net_pitch, clampf(delta * 16.0, 0.0, 1.0))
		rotation.y = look_yaw
		velocity = _net_vel
		_animate_ref(delta)
		_update_ref_skate_audio(delta)
		return
	else:
		match state:
			RefState.FACEOFF_PREP:
				if _faceoff_aligning:
					var d_fo := Vector2(_faceoff_stand_pos.x - global_position.x, _faceoff_stand_pos.z - global_position.z).length()
					if d_fo > 0.10:
						_steer_to(_faceoff_stand_pos, delta, 5.8)
					else:
						velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))
						velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 10.0, 0.0, 1.0))
						if Vector2(velocity.x, velocity.z).length() < 0.08:
							_faceoff_aligning = false
				else:
					velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))
					velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 10.0, 0.0, 1.0))
				_look_target = _faceoff_spot
			RefState.DROP_RETREAT:
				_state_timer -= delta
				_steer_to(_target_pos, delta, 8.0)
				_look_target = puck_pos
				if _state_timer <= 0.0:
					state = RefState.FOLLOW_PLAY
			RefState.FOLLOW_PLAY:
				_look_target = puck_pos
				var dist_to_puck := Vector2(puck_pos.x - global_position.x, puck_pos.z - global_position.z).length()
				var lane_x: float
				var lane_z: float
				if two_ref_mode:
					# Classic NHL 2-Referee Zone Split: Lead Ref (0) tracks deep +X, Back Ref (1) trails on opposite -X wing!
					_patrol_side = 1.0 if ref_index == 0 else -1.0
					lane_x = _patrol_side * (GameConfig.RINK_HALF_WIDTH - 2.6)
					if ref_index == 0:
						lane_z = clampf(puck_pos.z * 0.90, -GameConfig.GOAL_LINE_Z + 2.5, GameConfig.GOAL_LINE_Z - 2.5)
					else:
						var z_sign := 1.0 if puck_pos.z >= 0.0 else -1.0
						lane_z = clampf(puck_pos.z * 0.45 - z_sign * 4.5, -18.5, 18.5)
				else:
					if dist_to_puck < 4.4 and absf(puck_pos.x) > GameConfig.RINK_HALF_WIDTH - 6.0:
						_patrol_side = -signf(puck_pos.x)
					lane_x = _patrol_side * (GameConfig.RINK_HALF_WIDTH - 2.6)
					lane_z = clampf(puck_pos.z * 0.85, -GameConfig.GOAL_LINE_Z + 2.5, GameConfig.GOAL_LINE_Z - 2.5)
				var desired := GameConfig.clamp_point_inside_rink(Vector3(lane_x, 0.0, lane_z), 2.3)

				if partner_ref != null and is_instance_valid(partner_ref):
					var p_away := Vector3(global_position.x - partner_ref.global_position.x, 0.0, global_position.z - partner_ref.global_position.z)
					var pd := p_away.length()
					if pd > 0.01 and pd < 5.0:
						desired += p_away.normalized() * (5.0 - pd) * 1.35

				for s in all_skaters:
					if s == null or not is_instance_valid(s):
						continue
					var away := Vector3(global_position.x - s.global_position.x, 0.0, global_position.z - s.global_position.z)
					var d := away.length()
					if d > 0.01 and d < 2.8:
						desired += away.normalized() * (2.8 - d) * 1.4
				_target_pos = GameConfig.clamp_point_inside_rink(desired, 2.1)
				var spd_mult := float(bot_behavior_profile.get("skate_speed_mult", 1.0))
				var ai_spd := (9.2 if dist_to_puck > 14.0 else 7.8) * spd_mult
				_steer_to(_target_pos, delta, ai_spd)
			RefState.WHISTLE:
				_state_timer -= delta
				velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 7.5, 0.0, 1.0))
				velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 7.5, 0.0, 1.0))
				if _state_timer <= 0.0:
					state = RefState.FOLLOW_PLAY
			RefState.GOAL_SIGNAL:
				_state_timer -= delta
				_steer_to(_target_pos, delta, 7.2)
				if _state_timer <= 0.0:
					state = RefState.FOLLOW_PLAY
			RefState.RETRIEVE_PUCK:
				var rt := _apply_ref_avoidance(_retrieve_target, all_skaters)
				_look_target = _retrieve_target
				_steer_to(rt, delta, 9.6)
			RefState.CARRY_TO_FACEOFF:
				var ct := _apply_ref_avoidance(_carry_dot_target, all_skaters)
				_look_target = _faceoff_spot
				_steer_to(ct, delta, 9.4)

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()

	if stun_timer <= 0.0:
		if is_player_controlled:
			rotation.y = look_yaw
		else:
			var look_dir := Vector3(_look_target.x - global_position.x, 0.0, _look_target.z - global_position.z)
			if look_dir.length_squared() > 0.04:
				var target_yaw := atan2(-look_dir.x, -look_dir.z)
				rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))

	_animate_ref(delta)
	_update_ref_skate_audio(delta)


func _update_ref_skate_audio(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or _skate_audio == null or _skate_audio.stream == null:
		return
	if not is_player_controlled or not is_local_human:
		if _skate_audio.playing:
			_skate_audio.stop()
		return
	var master_db := linear_to_db(maxf(GameConfig.master_volume, 0.001))
	var spd := Vector2(velocity.x, velocity.z).length()
	var target_db := -60.0
	var target_pitch := 1.0
	if spd > 1.0 and is_on_floor() and over_boards_phase == 0:
		var spd_t := clampf((spd - 1.0) / 9.5, 0.0, 1.0)
		target_db = lerpf(-33.0, -21.5, spd_t) + (1.8 if turbo_active else 0.0)
		target_pitch = lerpf(0.88, 1.14, spd_t)
		if spd > 2.8:
			_stride_accum += delta * clampf(0.9 + spd * 0.22, 0.9, 3.0)
			if _stride_accum >= 1.0:
				_stride_accum = 0.0
				SoundSynth.play_sfx_3d("skate_stride", global_position + Vector3(0.0, 0.12, 0.0), lerpf(-16.5, -10.5, spd_t), clampf(0.88 + spd * 0.02, 0.88, 1.12), 14.0, 4.5)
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


func _step_player_ref_skating(delta: float) -> void:
	if _turbo_regen_cd > 0.0:
		_turbo_regen_cd = maxf(0.0, _turbo_regen_cd - delta)
	if not look_locked and Input.is_action_just_pressed("toggle_camera"):
		GameConfig.third_person_camera = not GameConfig.third_person_camera
		GameConfig.save_settings()
		_set_first_person_visuals(is_local_human and not GameConfig.third_person_camera)
		SoundSynth.play_sfx("cam_toggle", -5.0)

	var move_in := Vector2.ZERO
	var wants_turbo := false
	if vr_rig != null and XRManager.is_vr_active():
		if not look_locked:
			look_yaw += float(vr_rig.call("poll_turn_yaw_delta", delta))
		if not controls_locked:
			move_in = vr_rig.call("get_locomotion_vector")
			var off := vr_rig.call("get_off_controller") as XRController3D
			wants_turbo = off != null and (off.get_float("grip") > 0.55 or off.is_button_pressed("grip_click"))
		var rspd_ratio := clampf(Vector2(velocity.x, velocity.z).length() / 9.5, 0.0, 1.0)
		vr_rig.call("update_comfort_vignette", rspd_ratio, turbo_active or knockdown_timer > 0.0, delta)
	elif not controls_locked and GameConfig.is_gameplay_input_focused():
		move_in = GameConfig.get_movement_input()
		wants_turbo = Input.is_action_pressed("dash")

	var has_usable := (stamina > 0.0) if turbo_active else (stamina >= TURBO_MIN_USE)
	if wants_turbo and has_usable and not controls_locked:
		turbo_active = true
		_turbo_regen_cd = TURBO_REGEN_DELAY
		stamina = maxf(0.0, stamina - TURBO_DRAIN_RATE * delta)
		if stamina <= 0.0:
			turbo_active = false
	else:
		turbo_active = false
		if _turbo_regen_cd <= 0.0:
			stamina = minf(MAX_STAMINA, stamina + STAMINA_REGEN * delta)

	# Gradual catch-up ramp instead of an instant player-style speed jolt
	_boost_blend = lerpf(_boost_blend, 1.0 if turbo_active else 0.0, clampf(delta * 2.8, 0.0, 1.0))

	rotation.y = look_yaw
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish_dir := right * move_in.x - forward * move_in.y
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	var max_spd := lerpf(MAX_REF_SPEED, TURBO_REF_SPEED, _boost_blend)
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var is_stopping := false
	if controls_locked and state == RefState.FACEOFF_PREP:
		if _faceoff_aligning:
			var to_stand := Vector3(_faceoff_stand_pos.x - global_position.x, 0.0, _faceoff_stand_pos.z - global_position.z)
			var d_stand := to_stand.length()
			if d_stand > 0.07:
				var target_spd := minf(6.6, d_stand * 3.8)
				var target_v := (to_stand / d_stand) * target_spd
				hv = hv.lerp(target_v, clampf(delta * 7.2, 0.0, 1.0))
			else:
				hv = hv.lerp(Vector3.ZERO, clampf(delta * 10.0, 0.0, 1.0))
				if hv.length() < 0.08:
					hv = Vector3.ZERO
					_faceoff_aligning = false
		else:
			hv = hv.lerp(Vector3.ZERO, clampf(delta * 10.0, 0.0, 1.0))
		if _faceoff_look_ease_timer > 0.0:
			_faceoff_look_ease_timer = maxf(0.0, _faceoff_look_ease_timer - delta)
			look_yaw = lerp_angle(look_yaw, _faceoff_align_yaw, clampf(delta * 5.2, 0.0, 1.0))
			look_pitch = lerpf(look_pitch, -0.14, clampf(delta * 4.2, 0.0, 1.0))
			rotation.y = look_yaw
	elif wish_dir.length() > 0.05:
		var prev_spd := hv.length()
		var align := (hv / prev_spd).dot(wish_dir.normalized()) if prev_spd > 0.25 else 1.0
		is_stopping = is_on_floor() and prev_spd > 3.2 and align < -0.45
		if is_stopping and not _was_braking:
			SoundSynth.play_sfx_3d("brake", global_position, clampf(-9.0 + prev_spd * 0.35, -9.0, -3.5), clampf(0.90 + prev_spd * 0.016, 0.90, 1.12), 20.0, 4.5)
		var accel := REF_SKATE_ACCEL * lerpf(1.0, 1.06, _boost_blend)
		hv += wish_dir * accel * delta
		var cap_spd := maxf(max_spd, prev_spd)
		if hv.length() > cap_spd:
			hv = hv.normalized() * cap_spd
		if hv.length() > max_spd:
			hv = hv.lerp(hv.normalized() * max_spd, clampf(delta * 6.5, 0.0, 1.0))
	else:
		hv = hv.lerp(Vector3.ZERO, clampf(delta * 1.8, 0.0, 1.0))
	_was_braking = is_stopping
	velocity.x = hv.x
	velocity.z = hv.z


func _step_over_boards(delta: float) -> void:
	_over_boards_timer += delta
	if over_boards_phase == 1:
		var fly_time := 0.56
		if _over_boards_timer <= fly_time:
			var u := clampf(_over_boards_timer / fly_time, 0.0, 1.0)
			var pos := _over_boards_start.lerp(_over_boards_outside, u)
			pos.y = lerpf(_over_boards_start.y, _over_boards_outside.y, u) + sin(u * PI) * 1.95
			global_position = pos
		else:
			global_position = _over_boards_outside
		velocity = Vector3.ZERO
		if _over_boards_timer >= 1.00:
			over_boards_phase = 2
			_over_boards_timer = 0.0
			knockdown_timer = 0.0
			_squash = Vector3(0.82, 1.24, 0.82)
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
			collision_mask = 1 if no_rules_mode else (1 | 2)
			over_boards_phase = 0
			_over_boards_timer = 0.0
			stun_timer = 0.0
			knockdown_timer = 0.0
			reset_physics_interpolation()
			_squash = Vector3(1.18, 0.84, 1.18)
			SoundSynth.play_sfx_3d("brake", global_position, -5.0, 1.06, 20.0, 4.5)


func _apply_ref_avoidance(target: Vector3, all_skaters: Array) -> Vector3:
	var diff := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if diff.length() < 1.2:
		return target
	var desired := target
	for s in all_skaters:
		if s == null or not is_instance_valid(s):
			continue
		var away := Vector3(global_position.x - s.global_position.x, 0.0, global_position.z - s.global_position.z)
		var d := away.length()
		if d > 0.01 and d < 2.2:
			desired += away.normalized() * (2.2 - d) * 1.35
	return GameConfig.clamp_point_inside_rink(desired, 1.55)


func _steer_to(target: Vector3, delta: float, max_spd: float) -> void:
	var diff := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var dist := diff.length()
	if dist < 0.35:
		velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 7.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 7.0, 0.0, 1.0))
		return
	var desired_spd := minf(max_spd, dist * 2.8)
	var desired_vel := (diff / dist) * desired_spd
	velocity.x = lerpf(velocity.x, desired_vel.x, clampf(delta * 6.5, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, desired_vel.z, clampf(delta * 6.5, 0.0, 1.0))


func _animate_ref(delta: float) -> void:
	var spd := Vector2(velocity.x, velocity.z).length()
	_stride_phase += delta * clampf(2.0 + spd * 1.1, 2.0, 10.0)
	_squash = _squash.lerp(Vector3.ONE, clampf(delta * 10.0, 0.0, 1.0))
	# Track angular camera sweep so shaking the view to fish for plays blurs confirmed sightlines!
	var step_dy := absf(wrapf(look_yaw - _prev_look_yaw, -PI, PI))
	var step_dp := absf(look_pitch - _prev_look_pitch)
	var step_ang := sqrt(step_dy * step_dy + step_dp * step_dp)
	_prev_look_yaw = look_yaw
	_prev_look_pitch = look_pitch
	_recent_look_sweep = maxf(0.0, _recent_look_sweep - delta * 5.0) + step_ang * 0.5
	var inst_ang_spd := step_ang / maxf(delta, 0.001)
	_look_ang_speed = lerpf(_look_ang_speed, inst_ang_spd, clampf(delta * 14.0, 0.0, 1.0))
	if _look_ang_speed > 5.5 or _recent_look_sweep > 2.1:
		_shake_blur_timer = 0.45
	elif _shake_blur_timer > 0.0:
		_shake_blur_timer = maxf(0.0, _shake_blur_timer - delta)

	if _body_pivot != null:
		var is_kd := knockdown_timer > 0.0
		var bob := 0.0 if is_kd else (absf(sin(_stride_phase)) * clampf(spd / 8.0, 0.0, 1.0) * 0.09)
		if not is_kd and state == RefState.GOAL_SIGNAL:
			bob += absf(sin(_stride_phase * 1.6)) * 0.14
		_body_pivot.position.y = lerpf(_body_pivot.position.y, -0.35 if is_kd else bob, clampf(delta * 12.0, 0.0, 1.0))
		_body_pivot.scale = _squash
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, -1.25 if is_kd else 0.0, clampf(delta * 11.0, 0.0, 1.0))
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.45 if is_kd else (sin(_stride_phase) * clampf(spd / 9.0, 0.0, 1.0) * 0.08), clampf(delta * 11.0, 0.0, 1.0))

	var l_rot := Vector3(sin(_stride_phase) * clampf(spd / 9.0, 0.0, 1.0) * 0.45, 0.0, 0.18)
	var r_rot := Vector3(-sin(_stride_phase) * clampf(spd / 9.0, 0.0, 1.0) * 0.45, 0.0, -0.18)
	var lf_rot := Vector3(0.28, 0.0, 0.0)
	var rf_rot := Vector3(0.28, 0.0, 0.0)

	if knockdown_timer > 0.0:
		l_rot = Vector3(1.1, 0.0, 0.9)
		r_rot = Vector3(1.1, 0.0, -0.9)
		lf_rot = Vector3(0.35, 0.0, 0.0)
		rf_rot = Vector3(0.35, 0.0, 0.0)
	elif active_signal != RefSignal.NONE and _signal_timer > 0.0:
		var poses := _compute_signal_arm_poses(active_signal, _signal_elapsed, false)
		l_rot = poses["l_arm"]
		lf_rot = poses["l_fore"]
		r_rot = poses["r_arm"]
		rf_rot = poses["r_fore"]
	else:
		match state:
			RefState.FACEOFF_PREP:
				# Right arm extended cleanly holding the puck (tracks player pitch/fakeout or AI pre-drop telegraph!)
				if is_player_controlled:
					var fake_rot := -sin(_fakeout_anim * PI) * 0.58
					r_rot = Vector3(1.56 + look_pitch * 0.85 + fake_rot, 0.24, -0.10)
					l_rot = Vector3(0.45, 0.0, 0.26)
					rf_rot = Vector3(0.18, 0.0, 0.0)
				else:
					var tele := clampf(faceoff_telegraph, 0.0, 1.0)
					r_rot = Vector3(1.60 + tele * 0.34, 0.36, -0.10)
					l_rot = Vector3(0.55 + tele * 0.14, 0.0, 0.28)
					rf_rot = Vector3(0.18, 0.0, 0.0)
			RefState.DROP_RETREAT:
				var snap := _drop_arm_anim
				r_rot = Vector3(lerpf(0.0, 0.18, snap), 0.0, lerpf(-0.18, -0.45, snap))
			RefState.WHISTLE:
				var wp := _compute_signal_arm_poses(RefSignal.STOP_PLAY, _stride_phase * 0.3, false)
				l_rot = wp["l_arm"]
				lf_rot = wp["l_fore"]
				r_rot = wp["r_arm"]
				rf_rot = wp["r_fore"]
			RefState.GOAL_SIGNAL:
				var gp := _compute_signal_arm_poses(RefSignal.GOAL_POINT, _stride_phase * 0.3, false)
				l_rot = gp["l_arm"]
				lf_rot = gp["l_fore"]
				r_rot = gp["r_arm"]
				rf_rot = gp["r_fore"]
			RefState.CARRY_TO_FACEOFF:
				# Hold retrieved puck cleanly out in front while skating to the faceoff dot
				r_rot = Vector3(1.38, 0.24, -0.12)
				rf_rot = Vector3(0.24, 0.0, 0.0)
				l_rot = Vector3(sin(_stride_phase) * clampf(spd / 9.0, 0.0, 1.0) * 0.40, 0.0, 0.22)

	var target_whistle := clampf(whistle_prep_progress, 0.0, 1.0)
	_whistle_prep_blend = lerpf(_whistle_prep_blend, target_whistle, clampf(delta * 14.0, 0.0, 1.0))
	if target_whistle <= 0.001 and _whistle_prep_blend < 0.004:
		_whistle_prep_blend = 0.0
	var show_hand_whistle := _whistle_prep_blend > 0.03 or state == RefState.WHISTLE or active_signal == RefSignal.STOP_PLAY
	if _tp_whistle_node != null:
		_tp_whistle_node.visible = show_hand_whistle
	if _mouth_whistle != null:
		_mouth_whistle.visible = (not _is_first_person) and (not show_hand_whistle)

	if knockdown_timer <= 0.0 and _whistle_prep_blend > 0.02 and active_signal == RefSignal.NONE:
		var wb := 1.0 - pow(1.0 - _whistle_prep_blend, 2.0)
		var tremor := sin(_stride_phase * 5.2) * 0.026 * clampf((_whistle_prep_blend - 0.65) / 0.35, 0.0, 1.0)
		l_rot = l_rot.lerp(Vector3(1.28 + tremor, -0.38, -0.26), wb)
		lf_rot = lf_rot.lerp(Vector3(1.62, 0.0, -0.46), wb)

	var anim_k := clampf(delta * 16.0, 0.0, 1.0)
	if _left_arm != null:
		_left_arm.rotation = _left_arm.rotation.lerp(l_rot, anim_k)
	if _left_forearm != null:
		_left_forearm.rotation = _left_forearm.rotation.lerp(lf_rot, anim_k)
	if _right_arm != null:
		_right_arm.rotation = _right_arm.rotation.lerp(r_rot, anim_k)
	if _right_forearm != null:
		_right_forearm.rotation = _right_forearm.rotation.lerp(rf_rot, anim_k)

	# Animate 1st-person Ref viewmodel arms so YOU clearly see every hand signal while playing as the Ref!
	_animate_fp_arms(delta, l_rot, lf_rot, r_rot, rf_rot)


func _compute_signal_arm_poses(sig: int, t: float, fp_view: bool) -> Dictionary:
	var l_arm := Vector3(0.35, 0.0, 0.22)
	var l_fore := Vector3(0.25, 0.0, 0.0)
	var r_arm := Vector3(0.35, 0.0, -0.22)
	var r_fore := Vector3(0.25, 0.0, 0.0)

	match sig:
		RefSignal.STOP_PLAY:
			# Authentic NHL Stoppage: left hand raised to mouth blowing whistle + right arm raised straight overhead with open palm!
			var pulse := sin(t * 7.5) * 0.06
			l_arm = Vector3(1.22, -0.35, -0.28)
			l_fore = Vector3(1.55, 0.0, -0.45)
			r_arm = Vector3(2.86 + pulse, 0.0, -0.14) if not fp_view else Vector3(2.25 + pulse, -0.10, -0.18)
			r_fore = Vector3(0.18, 0.0, 0.0) if not fp_view else Vector3(0.45, 0.0, 0.0)

		RefSignal.WASH_OUT:
			# Authentic NHL Wash-Out / Dead Puck (Out of play / Shattered glass / Inaccessible):
			# Wide horizontal outward wave across chest (0..1.55s), then crisp overhead stop palm!
			if t < 1.55:
				var wave := 0.5 - 0.5 * cos(t * TAU * 1.45) # 0 = crossed in front -> 1 = swept wide outward!
				l_arm = Vector3(1.48, lerpf(-0.42, 0.78, wave), lerpf(-0.22, 0.62, wave))
				l_fore = Vector3(lerpf(0.75, 0.12, wave), 0.0, lerpf(-0.45, 0.0, wave))
				r_arm = Vector3(1.48, lerpf(0.42, -0.78, wave), lerpf(0.22, -0.62, wave))
				r_fore = Vector3(lerpf(0.75, 0.12, wave), 0.0, lerpf(0.45, 0.0, wave))
			else:
				var pulse := sin((t - 1.55) * 7.0) * 0.06
				l_arm = Vector3(1.15, -0.30, -0.22)
				l_fore = Vector3(1.45, 0.0, -0.40)
				r_arm = Vector3(2.84 + pulse, 0.0, -0.14) if not fp_view else Vector3(2.22 + pulse, -0.10, -0.16)
				r_fore = Vector3(0.18, 0.0, 0.0) if not fp_view else Vector3(0.42, 0.0, 0.0)

		RefSignal.TRIPPING:
			# Authentic NHL Tripping: right arm chops sharply & repeatedly downward across side of leg/knee!
			var chop := sin(t * TAU * 2.2) # rhythmic crisp downward/inward chops
			l_arm = Vector3(0.65, 0.0, 0.34)
			l_fore = Vector3(0.55, 0.0, 0.0)
			if fp_view:
				# Framed clearly in lower-center of 1st-person view so each sharp leg-chop reads immediately!
				r_arm = Vector3(1.08 + chop * 0.32, 0.38, 0.28 + chop * 0.18)
				r_fore = Vector3(0.48 - chop * 0.26, 0.0, 0.35)
			else:
				r_arm = Vector3(0.72 + chop * 0.34, 0.22, 0.14 + chop * 0.16)
				r_fore = Vector3(0.42 - chop * 0.24, 0.0, 0.24)

		RefSignal.INTERFERENCE:
			# Authentic NHL Interference: crisp "X" crossed arms directly across chest!
			var settle := minf(t * 4.5, 1.0)
			var lock := sin(t * 5.0) * 0.03
			l_arm = Vector3(lerpf(0.7, 1.32, settle), -0.32, -0.46)
			l_fore = Vector3(lerpf(0.5, 1.18 + lock, settle), 0.0, -0.88)
			r_arm = Vector3(lerpf(0.7, 1.40, settle), 0.32, 0.46)
			r_fore = Vector3(lerpf(0.5, 1.22 - lock, settle), 0.0, 0.88)

		RefSignal.GOALIE_INTERFERENCE:
			# Authentic NHL Goalie Interference: Crossed "X" arms (0..1.45s) -> authoritative point down to crease!
			if t < 1.45:
				var settle := minf(t * 4.8, 1.0)
				l_arm = Vector3(lerpf(0.7, 1.32, settle), -0.32, -0.46)
				l_fore = Vector3(lerpf(0.5, 1.18, settle), 0.0, -0.88)
				r_arm = Vector3(lerpf(0.7, 1.40, settle), 0.32, 0.46)
				r_fore = Vector3(lerpf(0.5, 1.22, settle), 0.0, 0.88)
			else:
				var pump := sin((t - 1.45) * TAU * 1.8) * 0.12
				l_arm = Vector3(0.45, 0.0, 0.28)
				l_fore = Vector3(0.35, 0.0, 0.0)
				r_arm = Vector3(1.22 + pump, 0.08, -0.10)
				r_fore = Vector3(0.12, 0.0, 0.0)

		RefSignal.BOARDING:
			# Authentic NHL Boarding: right clenched fist repeatedly striking open palm of left hand in front of chest!
			var strike := 0.5 + 0.5 * sin(t * TAU * 2.5) # 0 = cocked back -> 1 = firm punch into left palm!
			l_arm = Vector3(1.38, -0.48, -0.24)
			l_fore = Vector3(0.95, 0.0, -0.58)
			r_arm = Vector3(lerpf(1.26, 1.44, strike), lerpf(-0.18, 0.52, strike), lerpf(-0.28, 0.38, strike))
			r_fore = Vector3(lerpf(0.55, 1.05, strike), 0.0, lerpf(0.22, 0.68, strike))

		RefSignal.ABUSE_OF_OFFICIAL:
			# Authentic NHL Misconduct / Abuse of Official: both hands planted firmly on hips!
			var lean := sin(t * 4.0) * 0.03
			if fp_view:
				# Slightly raised forward framing in 1st-person so both akimbo orange-banded elbows & hip hands show clearly!
				l_arm = Vector3(0.86 + lean, 0.18, 0.72)
				l_fore = Vector3(0.85, 0.0, -1.25)
				r_arm = Vector3(0.86 + lean, -0.18, -0.72)
				r_fore = Vector3(0.85, 0.0, 1.25)
			else:
				l_arm = Vector3(0.28 + lean, 0.12, 0.82)
				l_fore = Vector3(0.35, 0.0, -1.35)
				r_arm = Vector3(0.28 + lean, -0.12, -0.82)
				r_fore = Vector3(0.35, 0.0, 1.35)

		RefSignal.PENALTY_POINT:
			# Authentic NHL Penalty Call: arm raised straight overhead (0..0.95s) -> sharp authoritative point forward!
			if t < 0.95:
				l_arm = Vector3(1.18, -0.32, -0.25)
				l_fore = Vector3(1.50, 0.0, -0.42)
				r_arm = Vector3(2.88, 0.0, -0.12) if not fp_view else Vector3(2.26, -0.08, -0.16)
				r_fore = Vector3(0.14, 0.0, 0.0) if not fp_view else Vector3(0.38, 0.0, 0.0)
			else:
				var pt_pump := sin((t - 0.95) * TAU * 1.6) * 0.10
				l_arm = Vector3(0.45, 0.0, 0.25)
				l_fore = Vector3(0.32, 0.0, 0.0)
				r_arm = Vector3(1.58 + pt_pump, 0.06, -0.08)
				r_fore = Vector3(0.08, 0.0, 0.0)

		RefSignal.GOAL_POINT:
			# Authentic NHL Goal Signal: crisp authoritative right-arm point pumping at the net!
			var pump := sin(t * TAU * 2.0) * 0.14
			l_arm = Vector3(0.42, 0.0, 0.30)
			l_fore = Vector3(0.35, 0.0, 0.0)
			r_arm = Vector3(1.62 + pump, 0.04, -0.10)
			r_fore = Vector3(0.10, 0.0, 0.0)

	return {"l_arm": l_arm, "l_fore": l_fore, "r_arm": r_arm, "r_fore": r_fore}


func _animate_fp_arms(delta: float, l_rot: Vector3, lf_rot: Vector3, r_rot: Vector3, rf_rot: Vector3) -> void:
	if _fp_arms_root == null:
		return
	var can_fp := _is_first_person and is_player_controlled and is_local_human and (vr_rig == null)
	var showing_signal := active_signal != RefSignal.NONE and _signal_timer > 0.0
	var holding_puck_fp := state == RefState.FACEOFF_PREP or state == RefState.CARRY_TO_FACEOFF
	var raising_whistle := _whistle_prep_blend > 0.03
	var want_show := 1.0 if (can_fp and (showing_signal or holding_puck_fp or raising_whistle)) else 0.0
	_fp_arms_show = lerpf(_fp_arms_show, want_show, clampf(delta * 10.0, 0.0, 1.0))
	_fp_arms_root.visible = can_fp and _fp_arms_show > 0.03
	if _fp_whistle_node != null:
		_fp_whistle_node.visible = raising_whistle or state == RefState.WHISTLE or active_signal == RefSignal.STOP_PLAY
	if not _fp_arms_root.visible:
		return

	# Smoothly glide 1st-person ref arms into clear foreground view when signaling, raising whistle, or holding puck!
	var wb_fp := 1.0 - pow(1.0 - clampf(_whistle_prep_blend, 0.0, 1.0), 2.0)
	var active_y := -0.26 if showing_signal else (lerpf(-0.44, -0.21, wb_fp) if raising_whistle else -0.34)
	var active_z := -0.36 if showing_signal else (lerpf(-0.34, -0.26, wb_fp) if raising_whistle else -0.24)
	_fp_arms_root.position = Vector3(
		0.0,
		lerpf(-0.78, active_y, _fp_arms_show),
		lerpf(-0.18, active_z, _fp_arms_show)
	)

	var fl_r := l_rot
	var flf_r := lf_rot
	var fr_r := r_rot
	var frf_r := rf_rot
	if showing_signal:
		var fp_poses := _compute_signal_arm_poses(active_signal, _signal_elapsed, true)
		fl_r = fp_poses["l_arm"]
		flf_r = fp_poses["l_fore"]
		fr_r = fp_poses["r_arm"]
		frf_r = fp_poses["r_fore"]
	elif raising_whistle:
		# Smoothly lift the left hand & metallic whistle right up toward the mouth ready to blow!
		var tremor := sin(_stride_phase * 5.2) * 0.030 * clampf((_whistle_prep_blend - 0.65) / 0.35, 0.0, 1.0)
		fl_r = Vector3(lerpf(0.88, 1.36, wb_fp) + tremor, lerpf(-0.18, -0.48, wb_fp), lerpf(0.10, -0.30, wb_fp))
		flf_r = Vector3(lerpf(0.62, 1.68, wb_fp), 0.0, lerpf(-0.15, -0.48, wb_fp))
		fr_r = Vector3(0.22, 0.0, -0.28)
		frf_r = Vector3(0.25, 0.0, 0.0)
	elif state == RefState.FACEOFF_PREP:
		var fake_rot := -sin(_fakeout_anim * PI) * 0.52
		fl_r = Vector3(0.45, 0.0, 0.28)
		flf_r = Vector3(0.35, 0.0, 0.0)
		fr_r = Vector3(1.52 + fake_rot, 0.18, -0.08)
		frf_r = Vector3(0.22, 0.0, 0.0)

	var k := clampf(delta * 18.0, 0.0, 1.0)
	if _fp_left_arm != null:
		_fp_left_arm.rotation = _fp_left_arm.rotation.lerp(fl_r, k)
	if _fp_left_forearm != null:
		_fp_left_forearm.rotation = _fp_left_forearm.rotation.lerp(flf_r, k)
	if _fp_right_arm != null:
		_fp_right_arm.rotation = _fp_right_arm.rotation.lerp(fr_r, k)
	if _fp_right_forearm != null:
		_fp_right_forearm.rotation = _fp_right_forearm.rotation.lerp(frf_r, k)
