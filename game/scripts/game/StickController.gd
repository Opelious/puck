extends Node3D
class_name StickController

signal shot_fired(power: float, is_one_timer: bool)
signal action_feedback(kind: String, color: Color)
signal poke_triggered()
signal trip_committed(offender: Node, victim: Node, world_pos: Vector3)
signal shot_blocked(blocker: Node, shooter_name: String, shooter_team: int, block_kind: String)

const CRADLE_RADIUS := 1.08
const POSSESSION_RADIUS := 1.44
const SHOT_REACH := 1.68
const POKE_REACH := 2.05

# Charged shot phases: Lob (0..0.30) -> Wrist (0.30..0.70) -> Full Slapshot golf-meter (0.70..1.00)
const LOB_MAX := 0.30
const SLAP_ZONE_START := 0.70
const SLAP_TARGET_MIN := 0.76
const SLAP_TARGET_MAX := 0.88
const SLAP_TARGET_CENTER := 0.82

var stick_root: Node3D
var blade_tip: Marker3D
var shaft_heel: Marker3D
var blade_mesh: MeshInstance3D
var _tip_tape_mat: ShaderMaterial
var _team_accent_col: Color = Color(0.54, 0.95, 1.0)
var handedness_sign: float = 1.0 # +1 = Right-handed, -1 = Left-handed

var stick_offset: Vector2 = Vector2(0.36, 0.0) # X = left/right (-0.9..0.9), Y = reach (-0.25..0.55)
var aim_high_mode: bool = false
var _blade_tilt_visual: float = 0.0
var charge_amount: float = 0.0
var is_charging: bool = false
var slap_shake_intensity: float = 0.0
var _charge_dir: float = 1.0
var _entered_slap_zone: bool = false
var _slap_rumble_cd: float = 0.0
var _swing_anim: float = 0.0
var _poke_anim: float = 0.0
var _poke_cooldown: float = 0.0
var _prev_blade_world: Vector3 = Vector3.ZERO
var _blade_vel: Vector3 = Vector3.ZERO
var _shot_lock_timer: float = 0.0
var _last_shot_time_ms: int = 0
var _cradle_sound_cd: float = 0.0
var _sweep_trip_cd: float = 0.0
var _block_feed_cd: float = 0.0
var _foot_poke_heat: Dictionary = {} # victim_id -> {"count": int, "last_ms": int}


func setup(team: int, is_goalie: bool = false, tape_color_override: Color = Color(-1.0, -1.0, -1.0), left_handed_shot: bool = false, stick_opts: Dictionary = {}) -> void:
	for c in get_children():
		c.queue_free()

	handedness_sign = -1.0 if left_handed_shot else 1.0
	stick_offset = Vector2(0.36 * handedness_sign, 0.0)

	stick_root = Node3D.new()
	stick_root.name = "StickRig"
	add_child(stick_root)

	var team_col := GameConfig.get_team_color(team)
	var accent_col := tape_color_override if tape_color_override.r >= 0.0 else GameConfig.get_team_accent(team)
	_team_accent_col = accent_col

	var shaft_idx := clampi(int(stick_opts.get("stick_shaft_style", 0)), 0, GameConfig.STICK_SHAFT_STYLES.size() - 1)
	var raw_shaft_col: Color = GameConfig.STICK_SHAFT_STYLES[shaft_idx]["color"]
	var shaft_col := team_col.darkened(0.18) if raw_shaft_col.r < 0.0 else raw_shaft_col
	var glove_idx := clampi(int(stick_opts.get("glove_style", 0)), 0, GameConfig.GLOVE_STYLES.size() - 1)
	var raw_glove_col: Color = GameConfig.GLOVE_STYLES[glove_idx]["color"]
	var glove_col := team_col.lightened(0.08) if raw_glove_col.r < 0.0 else raw_glove_col

	var shaft_mat := GameConfig.make_bubbly_material(shaft_col, 0.55 if shaft_idx == 4 else 0.5, 0.16 if shaft_idx == 4 else 0.22)
	var tape_mat := GameConfig.make_bubbly_material(accent_col, 0.55, 0.3)
	_tip_tape_mat = tape_mat
	var glove_mat := GameConfig.make_bubbly_material(glove_col, 0.6, 0.24)
	var blade_mat := GameConfig.make_bubbly_material(Color(0.98, 0.98, 1.0), 0.6, 0.16)

	# Shaft angled cleanly from hands down to ice blade
	var shaft := MeshInstance3D.new()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.075, 1.62, 0.065)
	shaft.mesh = smesh
	shaft.material_override = shaft_mat
	shaft.position = Vector3(0.0, 0.58, 0.42)
	shaft.rotation_degrees = Vector3(36.0, 0.0, 0.0)
	stick_root.add_child(shaft)

	# Colourful candy grip stripe
	var grip := MeshInstance3D.new()
	var gmesh := BoxMesh.new()
	gmesh.size = Vector3(0.086, 0.32, 0.078)
	grip.mesh = gmesh
	grip.material_override = tape_mat
	grip.position = Vector3(0.0, 1.04, 0.76)
	grip.rotation_degrees = Vector3(36.0, 0.0, 0.0)
	stick_root.add_child(grip)

	# Bubbly rounded hockey gloves on the shaft (looks great in first-person!)
	for hand_pos in [Vector3(0.0, 1.08, 0.79), Vector3(0.0, 0.68, 0.49)]:
		var glove := MeshInstance3D.new()
		var glmesh := SphereMesh.new()
		glmesh.radius = 0.115
		glmesh.height = 0.21
		glove.mesh = glmesh
		glove.material_override = glove_mat
		glove.position = hand_pos
		stick_root.add_child(glove)

	# Rounded curved blade at ice level (flips cleanly for Left vs Right handedness!)
	blade_mesh = MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.085, 0.20 if is_goalie else 0.15, 0.66 if is_goalie else 0.52)
	blade_mesh.mesh = bmesh
	blade_mesh.material_override = blade_mat
	blade_mesh.position = Vector3(-0.18 * handedness_sign, 0.08, -0.06)
	blade_mesh.rotation_degrees = Vector3(0.0, 74.0 * handedness_sign, 0.0)
	stick_root.add_child(blade_mesh)

	# Bright team / custom tape tip on blade so aiming is super clear
	var tip_tape := MeshInstance3D.new()
	var tmesh := BoxMesh.new()
	tmesh.size = Vector3(0.095, 0.16, 0.18)
	tip_tape.mesh = tmesh
	tip_tape.material_override = tape_mat
	tip_tape.position = Vector3(-0.36 * handedness_sign, 0.08, -0.11)
	tip_tape.rotation_degrees = Vector3(0.0, 74.0 * handedness_sign, 0.0)
	stick_root.add_child(tip_tape)

	blade_tip = Marker3D.new()
	blade_tip.name = "BladeTip"
	blade_tip.position = Vector3(-0.16 * handedness_sign, 0.09, -0.16)
	stick_root.add_child(blade_tip)

	shaft_heel = Marker3D.new()
	shaft_heel.name = "ShaftHeel"
	shaft_heel.position = Vector3(0.06 * handedness_sign, 0.22, 0.18)
	stick_root.add_child(shaft_heel)


func get_blade_world_pos() -> Vector3:
	if blade_tip != null:
		return blade_tip.global_position
	return global_position


func cancel_charge() -> void:
	charge_amount = 0.0
	is_charging = false
	slap_shake_intensity = 0.0
	_charge_dir = 1.0
	_entered_slap_zone = false


func reset_motion() -> void:
	_prev_blade_world = Vector3.ZERO
	_blade_vel = Vector3.ZERO
	charge_amount = 0.0
	is_charging = false
	slap_shake_intensity = 0.0
	_charge_dir = 1.0
	_entered_slap_zone = false
	_swing_anim = 0.0
	_poke_anim = 0.0
	_shot_lock_timer = 0.0
	_last_shot_time_ms = 0
	_sweep_trip_cd = 0.0
	_block_feed_cd = 0.0
	_foot_poke_heat.clear()


func step_stick(
	delta: float,
	owner_player: CharacterBody3D,
	puck: PuckController,
	target_offset: Vector2,
	aim_high: bool,
	aim_pitch: float,
	charging: bool,
	just_released_shot: bool,
	just_poked: bool,
	aim_forward: Vector3,
	allow_physics: bool,
	turbo_active: bool = false,
	actively_skating: bool = false,
	all_skaters: Array = [],
	is_crouching: bool = false,
	crouch_blend: float = 0.0,
	standup_pickup_guard: bool = false
) -> void:
	aim_high_mode = aim_high
	_blade_tilt_visual = lerpf(_blade_tilt_visual, 1.0 if aim_high else 0.0, clampf(delta * 14.0, 0.0, 1.0))
	stick_offset = stick_offset.lerp(target_offset, clampf(delta * 18.0, 0.0, 1.0))

	if _poke_cooldown > 0.0:
		_poke_cooldown = maxf(0.0, _poke_cooldown - delta)
	if _shot_lock_timer > 0.0:
		_shot_lock_timer = maxf(0.0, _shot_lock_timer - delta)
	if _cradle_sound_cd > 0.0:
		_cradle_sound_cd = maxf(0.0, _cradle_sound_cd - delta)
	if _sweep_trip_cd > 0.0:
		_sweep_trip_cd = maxf(0.0, _sweep_trip_cd - delta)
	if _block_feed_cd > 0.0:
		_block_feed_cd = maxf(0.0, _block_feed_cd - delta)
	if _swing_anim > 0.0:
		_swing_anim = maxf(0.0, _swing_anim - delta * 3.8)
	if _poke_anim > 0.0:
		_poke_anim = maxf(0.0, _poke_anim - delta * 4.4)

	if _slap_rumble_cd > 0.0:
		_slap_rumble_cd = maxf(0.0, _slap_rumble_cd - delta)

	is_charging = charging
	if charging:
		var base_rate := 0.92 if not _entered_slap_zone else 0.78
		# Coasting or planted (not actively skating) lets you load your shot faster!
		var glide_bonus := 1.0 if actively_skating else (1.42 if not _entered_slap_zone else 1.10)
		var charge_rate := base_rate * glide_bonus
		charge_amount += delta * charge_rate * _charge_dir
		if charge_amount >= 1.0:
			charge_amount = 1.0
			_charge_dir = -1.0
			_entered_slap_zone = true
		elif _entered_slap_zone and charge_amount <= 0.66:
			charge_amount = 0.66
			_charge_dir = 1.0
		if charge_amount >= SLAP_ZONE_START:
			_entered_slap_zone = true

		# Escalate screen shake & subtle rumble once in the Full Slapshot golf-meter zone!
		if _entered_slap_zone:
			var over_t := clampf((charge_amount - 0.66) / 0.34, 0.0, 1.0)
			var redline_extra := 0.45 if charge_amount > SLAP_TARGET_MAX else 0.0
			slap_shake_intensity = clampf(0.28 + over_t * 0.52 + redline_extra, 0.0, 1.0)
			if bool(owner_player.get("is_local_human")) and _slap_rumble_cd <= 0.0:
				GameConfig.rumble(0.14 + over_t * 0.20, 0.08 + redline_extra * 0.25, 0.09)
				_slap_rumble_cd = 0.08
		else:
			slap_shake_intensity = lerpf(slap_shake_intensity, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	else:
		slap_shake_intensity = lerpf(slap_shake_intensity, 0.0, clampf(delta * 16.0, 0.0, 1.0))

	# Visual rig placement relative to skater: dramatic, unmistakable hockey shot windup visible in 1st & 3rd person!
	var base_pos := Vector3(stick_offset.x, 0.05, -1.05 - stick_offset.y)
	var side_sign := -1.0 if stick_offset.x < -0.1 else 1.0
	var wind_curve := pow(clampf(charge_amount, 0.0, 1.0), 1.15)
	var slap_lift := clampf((charge_amount - 0.55) / 0.45, 0.0, 1.0)
	var windup_back := wind_curve * 0.95
	var windup_up := wind_curve * 0.52 + slap_lift * 0.46
	var windup_side := wind_curve * 0.48 * side_sign
	var tremor := sin(Time.get_ticks_msec() * 0.055) * 0.03 * slap_shake_intensity
	var swing_arc := sin(_swing_anim * PI)
	var swing_fwd := swing_arc * 0.92
	var poke_fwd := sin(_poke_anim * PI) * 0.85

	if stick_root != null:
		var stand_pos := base_pos + Vector3(
			windup_side + tremor,
			windup_up + swing_arc * 0.24,
			windup_back - swing_fwd - poke_fwd
		)
		# Cock stick high back over hip/shoulder during windup, then snap crisply forward through the follow-through!
		var pitch_back := -(wind_curve * 0.62 + slap_lift * 0.62) + swing_arc * 0.48
		var swing_yaw := -(wind_curve * 1.08) * side_sign + swing_arc * 1.28 * side_sign
		var roll_cock := -stick_offset.x * 0.22 - (wind_curve * 0.46) * side_sign + swing_arc * 0.32 * side_sign
		var stand_rot := Vector3(pitch_back, swing_yaw, roll_cock)
		if crouch_blend > 0.001:
			var c_side := handedness_sign if absf(stick_offset.x) < 0.06 else (1.0 if stick_offset.x >= 0.0 else -1.0)
			var crouch_pos := Vector3(stick_offset.x * 1.05, 0.02, -0.92 - stick_offset.y * 0.65)
			var crouch_rot := Vector3(0.28, -stick_offset.x * 0.26, -0.98 * c_side)
			stick_root.position = stand_pos.lerp(crouch_pos, crouch_blend)
			stick_root.rotation = stand_rot.lerp(crouch_rot, crouch_blend)
		else:
			stick_root.position = stand_pos
			stick_root.rotation = stand_rot
		if blade_mesh != null:
			# Visibly open the blade face when holding Aim High!
			blade_mesh.rotation_degrees = Vector3(_blade_tilt_visual * 28.0, 74.0 if side_sign > 0.0 else -74.0, 0.0)
		if _tip_tape_mat != null:
			if charge_amount > 0.06:
				var glow_col := Color(1.0, 0.86, 0.18) if charge_amount >= SLAP_TARGET_MIN else (Color(1.0, 0.44, 0.32) if charge_amount >= LOB_MAX else Color(0.32, 0.94, 1.0))
				_tip_tape_mat.set_shader_parameter("base_color", glow_col)
				_tip_tape_mat.set_shader_parameter("emission_boost", clampf(charge_amount * 1.85, 0.2, 1.85))
			else:
				_tip_tape_mat.set_shader_parameter("base_color", _team_accent_col)
				_tip_tape_mat.set_shader_parameter("emission_boost", 0.0)

	var curr_blade := get_blade_world_pos()
	if _prev_blade_world != Vector3.ZERO and delta > 0.0001:
		_blade_vel = (curr_blade - _prev_blade_world) / delta
	_prev_blade_world = curr_blade

	var can_hit_puck := allow_physics and puck != null and not puck.held_for_faceoff

	# Handle Poke Check!
	if just_poked and _poke_cooldown <= 0.0:
		_poke_anim = 1.0
		_poke_cooldown = 0.45
		poke_triggered.emit()
		if can_hit_puck:
			_try_poke_puck(owner_player, puck, aim_forward, all_skaters)

	# Handle Shot Release!
	if just_released_shot:
		var power := maxf(charge_amount, 0.14)
		var was_slap_phase := _entered_slap_zone or power >= SLAP_ZONE_START
		charge_amount = 0.0
		_charge_dir = 1.0
		_entered_slap_zone = false
		slap_shake_intensity = 0.0
		is_charging = false
		_swing_anim = 1.0
		if can_hit_puck:
			_try_shoot_puck(owner_player, puck, aim_forward, aim_pitch, aim_high, power, turbo_active, was_slap_phase)
	elif not charging:
		charge_amount = maxf(0.0, charge_amount - delta * 4.0)
		if charge_amount <= 0.01:
			_charge_dir = 1.0
			_entered_slap_zone = false

	# Soft-cradle & sticky possession physics — disabled while crouched (replaced by physical stick-on-ice barrier & RMB sweep!)
	if can_hit_puck and _shot_lock_timer <= 0.0:
		if is_crouching:
			_handle_crouch_block_physics(delta, owner_player, puck, all_skaters)
		elif is_charging:
			if puck.last_touch_id == int(owner_player.get("player_id")):
				var carry_spot := owner_player.global_position + aim_forward * 1.10 + owner_player.global_transform.basis.x * (stick_offset.x * 0.65)
				_handle_dribble_physics(delta, owner_player, puck, carry_spot, true, all_skaters, false)
		else:
			_handle_dribble_physics(delta, owner_player, puck, curr_blade, false, all_skaters, standup_pickup_guard)


func _try_shoot_puck(owner_player: CharacterBody3D, puck: PuckController, aim_forward: Vector3, aim_pitch: float, aim_high: bool, power: float, turbo_active: bool = false, is_slap_phase: bool = false) -> void:
	var blade_pos := get_blade_world_pos()
	var to_puck := puck.global_position - blade_pos
	var flat_dist := Vector2(to_puck.x, to_puck.z).length()
	var height_diff := absf(to_puck.y)

	# Also allow hitting puck slightly in front of skater center so shots & one-timers feel crisp & forgiving
	var skater_to_puck := puck.global_position - (owner_player.global_position + aim_forward * 1.15)
	var alt_dist := Vector2(skater_to_puck.x, skater_to_puck.z).length()

	var incoming_speed := puck.linear_velocity.length()
	var is_one_timer_window: bool = incoming_speed > 5.0 and power >= 0.30 and puck.last_touch_id != int(owner_player.get("player_id"))
	var reach_limit := 1.96 if is_one_timer_window else SHOT_REACH

	if minf(flat_dist, alt_dist) > reach_limit or height_diff > 1.20:
		SoundSynth.play_sfx_3d("stick_whiff", blade_pos, -4.5, randf_range(0.95, 1.12), 18.0, 4.0)
		return

	# Check One-Timer! (Fast incoming puck from teammate pass or rebound)
	var is_one_timer: bool = is_one_timer_window

	# Shot phases: Lob (0..0.30) -> Wrist Shot (0.30..0.70) -> Full Slapshot (0.70..1.00)
	var is_lob := (not is_slap_phase) and power < LOB_MAX
	var is_perfect_slap := is_slap_phase and power >= SLAP_TARGET_MIN and power <= SLAP_TARGET_MAX
	var slap_miss_err := 0.0
	if is_slap_phase and not is_perfect_slap:
		var dist_outside := minf(absf(power - SLAP_TARGET_MIN), absf(power - SLAP_TARGET_MAX))
		slap_miss_err = clampf(0.28 + (dist_outside / 0.14) * 0.72, 0.28, 1.0)

	var speed: float
	if is_lob:
		speed = lerpf(10.0, 14.2, clampf(power / LOB_MAX, 0.0, 1.0))
	elif not is_slap_phase:
		speed = lerpf(14.2, 21.8, clampf((power - LOB_MAX) / (SLAP_ZONE_START - LOB_MAX), 0.0, 1.0))
	else:
		speed = 25.5 if is_perfect_slap else lerpf(22.5, 26.8, clampf((power - 0.66) / 0.34, 0.0, 1.0))

	if is_one_timer:
		speed *= 1.20

	var horiz_dir := Vector3(aim_forward.x, 0.0, aim_forward.z).normalized()
	var blade_flat := Vector3(_blade_vel.x, 0.0, _blade_vel.z)
	# Guarantee clean separation ahead of forward-skating speed so the shot never re-magnets onto the blade!
	var fwd_skater_spd := maxf(0.0, owner_player.velocity.dot(horiz_dir))
	var launch_speed := maxf(speed, fwd_skater_spd + 5.5)
	var shot_vel: Vector3

	if not aim_high:
		# On-ice shot: soft chip/pass in Lob phase, crisp laser in Wrist/Slap
		if blade_flat.length() > 1.5:
			horiz_dir = (horiz_dir + blade_flat.normalized() * 0.12).normalized()
		if slap_miss_err > 0.0:
			var yaw_err := randf_range(-1.0, 1.0) * slap_miss_err * 0.21 # Up to ~±12 deg pull when missing golf target
			horiz_dir = horiz_dir.rotated(Vector3.UP, yaw_err).normalized()
		var lob_hop := 0.55 if is_lob else (0.22 + (randf_range(0.0, 1.1) * slap_miss_err if slap_miss_err > 0.0 else 0.0))
		shot_vel = horiz_dir * launch_speed + Vector3(0.0, lob_hop, 0.0) + owner_player.velocity * 0.15
	else:
		# Holding Aim Target: Lob arcs gently, Wrist & Perfect Slap hit target cleanly, missed Slap / Redline scatters & overshoots!
		var ray_origin := owner_player.global_position + Vector3(0.0, 1.54, 0.0)
		var ray_dir := -Basis.from_euler(Vector3(aim_pitch, float(owner_player.get("look_yaw")), 0.0), EULER_ORDER_YXZ).z
		if bool(owner_player.get("is_local_human")):
			var cam: Camera3D = owner_player.get("camera") as Camera3D
			if cam != null and is_instance_valid(cam):
				ray_origin = cam.global_position
				ray_dir = -cam.global_transform.basis.z

		var target_point := ray_origin + ray_dir * 18.0
		var space_state := get_world_3d().direct_space_state
		if space_state != null:
			var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * 42.0, 1)
			var hit := space_state.intersect_ray(query)
			if not hit.is_empty():
				target_point = hit["position"]

		var to_target := target_point - puck.global_position
		var horiz_vec := Vector3(to_target.x, 0.0, to_target.z)
		var horiz_dist := horiz_vec.length()
		if horiz_dist > 0.6:
			horiz_dir = horiz_vec.normalized()
		if blade_flat.length() > 1.5:
			horiz_dir = (horiz_dir + blade_flat.normalized() * 0.05).normalized()

		if slap_miss_err > 0.0:
			var yaw_err := randf_range(-1.0, 1.0) * slap_miss_err * 0.21
			horiz_dir = horiz_dir.rotated(Vector3.UP, yaw_err).normalized()

		# Match each shot phase's distinct arc while still allowing full elevation when aiming above the net/glass:
		# - Lob: slow speed + full gravity (18.0) -> true rainbow lob arc
		# - Wrist Shot: snappy speed + medium lift (g_eff ~11.5) -> direct crisp rising shot
		# - Full Slapshot: rocket speed + strong aerodynamic lift (g_eff ~7.5) -> flat laser straight along aim line (no lob!)
		var g_eff: float
		var min_vy: float
		var max_vy: float
		var lob_arc_bonus: float = 0.0
		if is_lob:
			g_eff = 18.0
			min_vy = 4.2
			max_vy = 12.5
			lob_arc_bonus = 0.95
		elif not is_slap_phase:
			g_eff = 11.5
			min_vy = 1.0
			max_vy = 14.5
		else:
			g_eff = 7.5
			min_vy = 0.8
			max_vy = 16.0

		var max_solve_dist := 18.0 if is_lob else 24.0
		var eff_dist := clampf(horiz_dist, 2.8, max_solve_dist)
		var t_flight := clampf(eff_dist / maxf(launch_speed, 8.0), 0.14, 1.35)
		var target_y := clampf(target_point.y + lob_arc_bonus, 0.14, 14.0)
		var vy_sweet := (target_y - puck.global_position.y + 0.5 * g_eff * t_flight * t_flight) / t_flight
		# When explicitly pitching upward into open air, preserve true upward launch angle!
		if ray_dir.y > 0.04:
			var flat_ray := maxf(Vector2(ray_dir.x, ray_dir.z).length(), 0.25)
			var direct_vy := launch_speed * (ray_dir.y / flat_ray)
			vy_sweet = maxf(vy_sweet, direct_vy)
		vy_sweet = clampf(vy_sweet, min_vy, max_vy)

		var overpower_lift := 0.0
		if not is_perfect_slap and power > SLAP_TARGET_MAX:
			overpower_lift = (power - SLAP_TARGET_MAX) * 16.0
		elif is_slap_phase and slap_miss_err > 0.0:
			overpower_lift = randf_range(-0.6, 1.5) * slap_miss_err
		if is_one_timer and power > 0.72 and not is_perfect_slap:
			overpower_lift += 0.9

		var vy := clampf(vy_sweet + overpower_lift, min_vy, max_vy + 2.0)
		shot_vel = horiz_dir * launch_speed + Vector3(0.0, vy, 0.0) + owner_player.velocity * 0.14

	var spin := clampf(_blade_vel.dot(horiz_dir.cross(Vector3.UP)) * 0.65, -14.0, 14.0)
	var is_power: bool = is_slap_phase or is_one_timer
	var owner_id := int(owner_player.get("player_id"))
	var owner_name := str(owner_player.get("display_name"))
	var owner_team := int(owner_player.get("team"))
	puck.apply_hockey_hit(shot_vel, spin, owner_id, owner_name, owner_team, is_power)

	_shot_lock_timer = 0.48
	_last_shot_time_ms = Time.get_ticks_msec()
	shot_fired.emit(power, is_one_timer)
	if bool(owner_player.get("is_local_human")):
		GameConfig.rumble(0.35 + power * 0.45, 0.3 + power * 0.6, 0.28 if (is_one_timer or is_perfect_slap) else 0.16)
		if is_perfect_slap and not is_one_timer:
			action_feedback.emit("perfect", Color(1.0, 0.86, 0.22))
		elif slap_miss_err > 0.55 and not is_one_timer:
			action_feedback.emit("wild", Color(1.0, 0.42, 0.26))

	if is_one_timer:
		SoundSynth.play_sfx_3d("one_timer", blade_pos, 0.5, 1.04, 38.0, 7.5)
	elif is_perfect_slap:
		SoundSynth.play_sfx_3d("perfect_slap", blade_pos, 0.5, 1.04, 38.0, 7.5)
	elif is_slap_phase:
		SoundSynth.play_sfx_3d("slapshot", blade_pos, 0.0, randf_range(0.94, 1.06), 36.0, 7.0)
	elif is_lob:
		SoundSynth.play_sfx_3d("lob_pass", blade_pos, -2.5, randf_range(0.96, 1.10), 28.0, 5.5)
	else:
		SoundSynth.play_sfx_3d("wrist_shot", blade_pos, -1.5, randf_range(0.95, 1.10), 32.0, 6.0)


func _try_poke_puck(owner_player: CharacterBody3D, puck: PuckController, aim_forward: Vector3, all_skaters: Array = []) -> void:
	var poke_center := owner_player.global_position + aim_forward * 1.45
	var flat_dist := Vector2(puck.global_position.x - poke_center.x, puck.global_position.z - poke_center.z).length()
	var hit_puck := flat_dist <= POKE_REACH and puck.global_position.y < 1.35
	if hit_puck:
		var push_dir := Vector3(aim_forward.x, 0.06, aim_forward.z).normalized()
		var base_impulse := push_dir * maxf(10.0, owner_player.velocity.length() + 6.5)
		# Account for incoming puck momentum when poking a moving puck!
		var carry_vel := Vector3(puck.linear_velocity.x, 0.0, puck.linear_velocity.z) * 0.30
		var poke_vel := base_impulse + carry_vel
		var owner_id := int(owner_player.get("player_id"))
		var owner_name := str(owner_player.get("display_name"))
		var owner_team := int(owner_player.get("team"))
		puck.apply_hockey_hit(poke_vel, randf_range(-4.0, 4.0), owner_id, owner_name, owner_team, false)
		_shot_lock_timer = 0.28
		_last_shot_time_ms = Time.get_ticks_msec()
		SoundSynth.play_sfx_3d("poke_hit", puck.global_position, -2.0, randf_range(0.95, 1.10), 28.0, 5.5)
		if bool(owner_player.get("is_local_human")):
			GameConfig.rumble(0.3, 0.2, 0.1)
	else:
		SoundSynth.play_sfx_3d("poke_miss", get_blade_world_pos(), -5.5, randf_range(0.95, 1.12), 16.0, 3.8)

	# Foot poke tripping check: poking repeatedly at someone's feet (or bad luck!) can trip them!
	_check_poke_trip(owner_player, poke_center, aim_forward, hit_puck, all_skaters)


func _check_poke_trip(owner_player: CharacterBody3D, poke_center: Vector3, aim_forward: Vector3, hit_puck: bool, all_skaters: Array) -> void:
	if all_skaters.is_empty():
		return
	var owner_team := int(owner_player.get("team"))
	var now_ms := Time.get_ticks_msec()

	for s in all_skaters:
		var victim := s as CharacterBody3D
		if victim == null or victim == owner_player or not is_instance_valid(victim):
			continue
		if victim.is_in_group("referee") or victim.get("is_goalie") == true:
			continue
		if int(victim.get("team")) == owner_team:
			continue
		if float(victim.get("stun_timer")) > 0.0 or int(victim.get("over_boards_phase")) > 0 or victim.get("in_penalty_box") == true:
			continue

		var d := Vector2(victim.global_position.x - poke_center.x, victim.global_position.z - poke_center.z).length()
		if d > 1.38 or absf(victim.global_position.y - owner_player.global_position.y) > 0.95:
			continue

		var vid := int(victim.get("player_id"))
		var entry: Dictionary = _foot_poke_heat.get(vid, {"count": 0, "last_ms": 0})
		if now_ms - int(entry["last_ms"]) > 6500:
			entry["count"] = 0
		entry["count"] = int(entry["count"]) + (0 if hit_puck else 1)
		entry["last_ms"] = now_ms
		_foot_poke_heat[vid] = entry

		var count := int(entry["count"])
		var trip_chance := 0.04 if hit_puck else (0.14 if count <= 1 else (0.46 if count == 2 else 0.88))
		if randf() < trip_chance:
			entry["count"] = 0
			_foot_poke_heat[vid] = entry
			var slide_dir := Vector3(victim.velocity.x, 0.0, victim.velocity.z)
			if slide_dir.length() < 1.5:
				slide_dir = Vector3(aim_forward.x, 0.0, aim_forward.z)
			slide_dir = slide_dir.normalized() if slide_dir.length_squared() > 0.01 else Vector3.FORWARD
			victim.velocity = slide_dir * maxf(5.5, Vector2(victim.velocity.x, victim.velocity.z).length() * 0.85) + Vector3(0.0, 2.2, 0.0)
			victim.set("stun_timer", 1.35)
			victim.set("knockdown_timer", 1.35)
			var v_stick: Node = victim.get("stick")
			if v_stick != null:
				v_stick.call("cancel_charge")
			var v_av: Node = victim.get("avatar")
			if v_av != null:
				v_av.call("trigger_squash", Vector3(1.42, 0.54, 1.42))
			if victim.get("is_local_human") == true:
				victim.set("_shot_kick_shake", 0.36)
				GameConfig.rumble(0.65, 0.85, 0.28)
			SoundSynth.play_sfx_3d("bonk", victim.global_position, -1.0, randf_range(1.04, 1.22), 30.0, 6.0)
			trip_committed.emit(owner_player, victim, victim.global_position)
			break


func try_drop_pass(owner_player: CharacterBody3D, puck: PuckController, aim_forward: Vector3, all_skaters: Array) -> bool:
	if puck == null or not is_instance_valid(puck) or puck.held_for_faceoff:
		return false
	var blade_pos := get_blade_world_pos()
	var to_puck := puck.global_position - blade_pos
	var flat_dist := Vector2(to_puck.x, to_puck.z).length()
	var skater_to_puck := puck.global_position - (owner_player.global_position + aim_forward * 1.15)
	var alt_dist := Vector2(skater_to_puck.x, skater_to_puck.z).length()
	if minf(flat_dist, alt_dist) > 1.88 or absf(to_puck.y) > 1.15:
		return false

	cancel_charge()
	var horiz_fwd := Vector3(aim_forward.x, 0.0, aim_forward.z).normalized()
	if horiz_fwd.length_squared() < 0.01:
		horiz_fwd = Vector3(0.0, 0.0, 1.0)

	var owner_team := int(owner_player.get("team"))
	var owner_id := int(owner_player.get("player_id"))
	var owner_name := str(owner_player.get("display_name"))

	# Look for a trailing teammate behind or beside us to feed softly into their stride
	var best_mate: Node3D = null
	var best_score := -INF
	for s in all_skaters:
		if s == null or s == owner_player or not is_instance_valid(s):
			continue
		if s.get("is_goalie") == true or s.is_in_group("referee"):
			continue
		if int(s.get("team")) != owner_team:
			continue
		var to_mate := Vector3(s.global_position.x - owner_player.global_position.x, 0.0, s.global_position.z - owner_player.global_position.z)
		var d := to_mate.length()
		if d < 1.2 or d > 16.5:
			continue
		var align := horiz_fwd.dot(to_mate / d)
		if align > 0.35:
			continue # Teammate is ahead of us, not trailing
		var sc := -align * 2.0 - d * 0.14
		if sc > best_score:
			best_score = sc
			best_mate = s

	var drop_vel: Vector3
	if best_mate != null:
		var to_mate := Vector3(best_mate.global_position.x - puck.global_position.x, 0.0, best_mate.global_position.z - puck.global_position.z)
		var d := maxf(to_mate.length(), 0.2)
		var pass_dir := to_mate / d
		var drop_spd := clampf(d * 0.72, 3.2, 6.8)
		drop_vel = pass_dir * drop_spd + Vector3(0.0, 0.08, 0.0)
	else:
		# No trailing teammate nearby -> leave a crisp soft drop right behind your skates!
		drop_vel = -horiz_fwd * 2.1 + Vector3(0.0, 0.08, 0.0)

	puck.apply_hockey_hit(drop_vel, 0.0, owner_id, owner_name, owner_team, false)
	_shot_lock_timer = 0.58
	_last_shot_time_ms = Time.get_ticks_msec()
	_poke_anim = 0.45
	SoundSynth.play_sfx_3d("lob_pass", blade_pos, -3.0, 0.92, 26.0, 5.0)
	if bool(owner_player.get("is_local_human")):
		GameConfig.rumble(0.18, 0.12, 0.09)
		action_feedback.emit("pass", Color(0.45, 0.96, 1.0))
	return true


static func compute_pass_speed(dist: float, passer_fwd_speed: float = 0.0) -> float:
	# Physically calibrated to PuckController ice friction (decel = 1.65 + 0.12 * v)
	# so passes arrive crisply (~7.5..9.8 m/s) without stalling or deflecting off the receiver's blade.
	var d := maxf(0.0, dist)
	var arrive_spd := clampf(7.5 + d * 0.06, 7.5, 9.8)
	var avg_v := arrive_spd + d * 0.14
	var eff_decel := 1.65 + 0.12 * avg_v
	var needed := sqrt(arrive_spd * arrive_spd + 2.0 * eff_decel * d)
	var min_clear := maxf(10.5, maxf(0.0, passer_fwd_speed) + 6.5)
	return clampf(maxf(needed, min_clear), 10.5, 24.0)


func execute_pass(owner_player: CharacterBody3D, puck: PuckController, target_pos: Vector3, speed_override: float = -1.0) -> bool:
	if owner_player == null or puck == null or not is_instance_valid(puck) or puck.held_for_faceoff:
		return false

	var blade_pos := get_blade_world_pos()
	var to_puck := puck.global_position - blade_pos
	var flat_blade_dist := Vector2(to_puck.x, to_puck.z).length()
	var skater_flat_dist := Vector2(puck.global_position.x - owner_player.global_position.x, puck.global_position.z - owner_player.global_position.z).length()
	if minf(flat_blade_dist, skater_flat_dist) > 2.25 or absf(puck.global_position.y - owner_player.global_position.y) > 1.20:
		return false

	cancel_charge()

	var to_target := Vector3(target_pos.x - puck.global_position.x, 0.0, target_pos.z - puck.global_position.z)
	var pass_dist := to_target.length()
	var pass_dir: Vector3
	if pass_dist > 0.15:
		pass_dir = to_target / pass_dist
	else:
		var fwd := -owner_player.global_transform.basis.z
		pass_dir = Vector3(fwd.x, 0.0, fwd.z).normalized()
		if pass_dir.length_squared() < 0.01:
			pass_dir = Vector3.FORWARD

	# Ensure the puck clears the passer's own body capsule along the pass vector so it cannot clip & rebound off the passer.
	var rel_puck := Vector3(puck.global_position.x - owner_player.global_position.x, 0.0, puck.global_position.z - owner_player.global_position.z)
	var proj_along := rel_puck.dot(pass_dir)
	var perp_dist := (rel_puck - pass_dir * proj_along).length()
	if proj_along < 0.85 and perp_dist < 0.86:
		var clear_pos := GameConfig.clamp_point_inside_rink(
			owner_player.global_position + pass_dir * 0.96,
			0.55
		)
		puck.global_position = Vector3(clear_pos.x, maxf(puck.global_position.y, 0.09), clear_pos.z)
		puck.reset_physics_interpolation()
		to_target = Vector3(target_pos.x - puck.global_position.x, 0.0, target_pos.z - puck.global_position.z)
		pass_dist = to_target.length()
		if pass_dist > 0.15:
			pass_dir = to_target / pass_dist

	var fwd_skater_spd := maxf(0.0, owner_player.velocity.dot(pass_dir))
	var pass_speed := speed_override if speed_override > 0.0 else compute_pass_speed(pass_dist, fwd_skater_spd)
	pass_speed = clampf(maxf(pass_speed, fwd_skater_spd + 6.5), 10.5, 24.0)

	var pass_vel := pass_dir * pass_speed + Vector3(0.0, 0.10, 0.0)
	var owner_id := int(owner_player.get("player_id"))
	var owner_name := str(owner_player.get("display_name"))
	var owner_team := int(owner_player.get("team"))
	puck.apply_hockey_hit(pass_vel, 0.0, owner_id, owner_name, owner_team, false)

	_shot_lock_timer = 0.55
	_last_shot_time_ms = Time.get_ticks_msec()
	_swing_anim = 0.85
	SoundSynth.play_sfx_3d("wrist_shot" if pass_speed >= 15.5 else "lob_pass", puck.global_position, -2.0, randf_range(0.98, 1.08), 32.0, 6.5)
	return true


func _closest_point_on_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return a
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t


func _handle_crouch_block_physics(_delta: float, owner_player: CharacterBody3D, puck: PuckController, all_skaters: Array) -> void:
	if float(owner_player.get("stun_timer")) > 0.0:
		return

	var owner_id := int(owner_player.get("player_id"))
	var owner_name := str(owner_player.get("display_name"))
	var owner_team := int(owner_player.get("team"))
	var owner_is_goalie := bool(owner_player.get("is_goalie"))

	var tip_world := get_blade_world_pos()
	var heel_world := shaft_heel.global_position if shaft_heel != null else (owner_player.global_position - owner_player.global_transform.basis.z * 0.65)
	var player_fwd := -owner_player.global_transform.basis.z
	var flat_fwd := Vector3(player_fwd.x, 0.0, player_fwd.z)
	flat_fwd = flat_fwd.normalized() if flat_fwd.length_squared() > 0.01 else Vector3.FORWARD
	var player_right := owner_player.global_transform.basis.x
	var flat_right := Vector3(player_right.x, 0.0, player_right.z)
	flat_right = flat_right.normalized() if flat_right.length_squared() > 0.01 else Vector3.RIGHT

	# Build ice-level stick-on-ice segment (blade + lower shaft); extend slightly across blade width
	var seg_a := Vector2(heel_world.x, heel_world.z)
	var seg_b := Vector2(tip_world.x, tip_world.z)
	var seg_dir := seg_b - seg_a
	if seg_dir.length() > 0.05:
		var sn := seg_dir.normalized()
		seg_b += sn * (0.48 if owner_is_goalie else 0.36)
		seg_a -= sn * 0.24
	else:
		var r2 := Vector2(flat_right.x, flat_right.z)
		seg_a = Vector2(tip_world.x, tip_world.z) - r2 * 0.45
		seg_b = Vector2(tip_world.x, tip_world.z) + r2 * 0.45

	var puck_2d := Vector2(puck.global_position.x, puck.global_position.z)
	var closest_stick := _closest_point_on_segment_2d(puck_2d, seg_a, seg_b)
	var stick_dist := puck_2d.distance_to(closest_stick)
	var max_h := 0.46 if owner_is_goalie else 0.34
	var hit_r := PuckController.PUCK_RADIUS + (0.20 if owner_is_goalie else 0.14)
	var hit_stick := (puck.global_position.y <= max_h) and (stick_dist <= hit_r)

	# Goalie Butterfly Pad Flare: wide low-ice seal across the crease (leaves top shelf open to Aim High!)
	var hit_butterfly_pad := false
	if owner_is_goalie and not hit_stick and puck.global_position.y <= 0.48:
		var pad_center := Vector2(owner_player.global_position.x, owner_player.global_position.z) + Vector2(flat_fwd.x, flat_fwd.z) * 0.34
		var pad_half := Vector2(flat_right.x, flat_right.z) * 0.88
		var closest_pad := _closest_point_on_segment_2d(puck_2d, pad_center - pad_half, pad_center + pad_half)
		if puck_2d.distance_to(closest_pad) <= PuckController.PUCK_RADIUS + 0.18:
			hit_butterfly_pad = true

	var blade_flat_vel := Vector3(_blade_vel.x, 0.0, _blade_vel.z)
	var sweep_spd := blade_flat_vel.length()

	if hit_stick or hit_butterfly_pad:
		var prev_shooter_name := puck.last_touch_name
		var prev_shooter_team := puck.last_touch_team
		var was_opp_puck := (prev_shooter_team >= 0 and prev_shooter_team != owner_team)
		var was_power := puck.is_power_shot

		var rel_v := Vector3(puck.linear_velocity.x - owner_player.velocity.x, 0.0, puck.linear_velocity.z - owner_player.velocity.z)
		var incoming_spd := rel_v.length()
		var out_vec := Vector3(puck.global_position.x - owner_player.global_position.x, 0.0, puck.global_position.z - owner_player.global_position.z)
		var out_dir := out_vec.normalized() if out_vec.length_squared() > 0.01 else flat_fwd
		if out_dir.dot(flat_fwd) < -0.2:
			out_dir = flat_fwd

		if hit_stick and sweep_spd > 2.2:
			# Active RMB Stick-on-Ice Sweep: bat the puck crisply away along the sweep direction!
			var sweep_dir := (blade_flat_vel.normalized() * 0.72 + out_dir * 0.28).normalized()
			var launch_spd := clampf(sweep_spd * 0.85 + 3.5, 5.5, 13.5)
			var sweep_vel := sweep_dir * launch_spd + Vector3(0.0, 0.14, 0.0)
			puck.apply_hockey_hit(sweep_vel, randf_range(-5.0, 5.0), owner_id, owner_name, owner_team, false)
			_shot_lock_timer = 0.22
			SoundSynth.play_sfx_3d("poke_hit", puck.global_position, -2.0, randf_range(0.92, 1.08), 28.0, 5.5)
			if owner_is_goalie and incoming_spd > 7.0 and owner_player.has_method("on_goalie_save_impact"):
				owner_player.call("on_goalie_save_impact", incoming_spd, was_power)
			if bool(owner_player.get("is_local_human")):
				GameConfig.rumble(0.26, 0.22, 0.10)
			if was_opp_puck and incoming_spd >= 11.5 and _block_feed_cd <= 0.0:
				_block_feed_cd = 0.65
				shot_blocked.emit(owner_player, prev_shooter_name, prev_shooter_team, "BUTTERFLY SAVE" if owner_is_goalie else "BLOCKED SHOT")
			return

		# Passive Stick-on-Ice / Butterfly Block: deaden & deflect without magnetizing!
		var vn := rel_v.dot(out_dir)
		if vn < -0.35 or incoming_spd > 1.2:
			var rest := 0.36 if owner_is_goalie else 0.28
			var v_n := out_dir * minf(vn, -1.2)
			var v_t := rel_v - out_dir * vn
			var block_vel := Vector3(owner_player.velocity.x, 0.0, owner_player.velocity.z) + v_t * 0.52 - v_n * rest + Vector3(0.0, clampf(incoming_spd * 0.04, 0.08, 0.65), 0.0)
			puck.apply_hockey_hit(block_vel, randf_range(-4.0, 4.0), owner_id, owner_name, owner_team, false)
			_shot_lock_timer = 0.16
			if owner_is_goalie and incoming_spd > 6.5 and owner_player.has_method("on_goalie_save_impact"):
				owner_player.call("on_goalie_save_impact", incoming_spd, was_power)
			SoundSynth.play_sfx_3d("pad_save" if owner_is_goalie else "puck_deflect", puck.global_position, -2.0, randf_range(0.90, 1.08), 32.0, 6.0)
			if bool(owner_player.get("is_local_human")):
				GameConfig.rumble(0.24, 0.34 if incoming_spd >= 11.5 else 0.16, 0.12)
			if was_opp_puck and incoming_spd >= 11.5 and _block_feed_cd <= 0.0:
				_block_feed_cd = 0.65
				shot_blocked.emit(owner_player, prev_shooter_name, prev_shooter_team, "BUTTERFLY SAVE" if owner_is_goalie else "BLOCKED SHOT")
		return

	# Reckless Crouch-Sweep Tripping Risk: fast RMB sweeps through an opponent's skates without hitting the puck!
	if not owner_is_goalie and sweep_spd > 4.2 and _sweep_trip_cd <= 0.0 and not all_skaters.is_empty():
		var now_ms := Time.get_ticks_msec()
		for s in all_skaters:
			var victim := s as CharacterBody3D
			if victim == null or victim == owner_player or not is_instance_valid(victim):
				continue
			if victim.is_in_group("referee") or victim.get("is_goalie") == true:
				continue
			if int(victim.get("team")) == owner_team:
				continue
			if float(victim.get("stun_timer")) > 0.0 or int(victim.get("over_boards_phase")) > 0 or victim.get("in_penalty_box") == true:
				continue
			var v2 := Vector2(victim.global_position.x, victim.global_position.z)
			var d_seg := v2.distance_to(_closest_point_on_segment_2d(v2, seg_a, seg_b))
			if d_seg > 0.92 or absf(victim.global_position.y - owner_player.global_position.y) > 0.85:
				continue
			_sweep_trip_cd = 0.55
			var vid := int(victim.get("player_id"))
			var entry: Dictionary = _foot_poke_heat.get(vid, {"count": 0, "last_ms": 0})
			if now_ms - int(entry["last_ms"]) > 6500:
				entry["count"] = 0
			entry["count"] = int(entry["count"]) + 1
			entry["last_ms"] = now_ms
			_foot_poke_heat[vid] = entry
			var cnt := int(entry["count"])
			var trip_chance := 0.12 if cnt <= 1 else (0.36 if cnt == 2 else 0.72)
			if randf() < trip_chance:
				entry["count"] = 0
				_foot_poke_heat[vid] = entry
				var slide_dir := Vector3(victim.velocity.x, 0.0, victim.velocity.z)
				if slide_dir.length() < 1.5:
					slide_dir = blade_flat_vel.normalized()
				slide_dir = slide_dir.normalized() if slide_dir.length_squared() > 0.01 else Vector3.FORWARD
				victim.velocity = slide_dir * maxf(5.2, Vector2(victim.velocity.x, victim.velocity.z).length() * 0.85) + Vector3(0.0, 2.1, 0.0)
				victim.set("stun_timer", 1.30)
				victim.set("knockdown_timer", 1.30)
				var v_stick: Node = victim.get("stick")
				if v_stick != null:
					v_stick.call("cancel_charge")
				var v_av: Node = victim.get("avatar")
				if v_av != null:
					v_av.call("trigger_squash", Vector3(1.40, 0.56, 1.40))
				if victim.get("is_local_human") == true:
					victim.set("_shot_kick_shake", 0.34)
					GameConfig.rumble(0.60, 0.80, 0.25)
				SoundSynth.play_sfx_3d("bonk", victim.global_position, -1.0, randf_range(1.04, 1.22), 30.0, 6.0)
				trip_committed.emit(owner_player, victim, victim.global_position)
			break


func _handle_dribble_physics(delta: float, owner_player: CharacterBody3D, puck: PuckController, blade_pos: Vector3, while_charging: bool = false, all_skaters: Array = [], standup_pickup_guard: bool = false) -> void:
	if float(owner_player.get("stun_timer")) > 0.0:
		return

	var owner_id := int(owner_player.get("player_id"))
	var owner_name := str(owner_player.get("display_name"))
	var owner_team := int(owner_player.get("team"))
	var owner_is_goalie := bool(owner_player.get("is_goalie"))

	# Prevent accidentally re-magnetizing your own shot while skating forward after releasing!
	if puck.last_touch_id == owner_id and (Time.get_ticks_msec() - _last_shot_time_ms) < 850:
		var from_skater := Vector3(puck.global_position.x - owner_player.global_position.x, 0.0, puck.global_position.z - owner_player.global_position.z)
		var rel_flat_v := Vector3(puck.linear_velocity.x - owner_player.velocity.x, 0.0, puck.linear_velocity.z - owner_player.velocity.z)
		if from_skater.length() > 0.05 and rel_flat_v.dot(from_skater.normalized()) > -1.0:
			return

	# Clamp stick target slightly inside the boards so board battles never pull the puck through the dashers!
	var safe_blade := GameConfig.clamp_point_inside_rink(blade_pos, 0.55)
	var has_possession: bool = (puck.last_touch_id == owner_id) and not puck.is_power_shot
	var rel_vel := puck.linear_velocity - owner_player.velocity
	var rel_speed := rel_vel.length()
	var is_fast_incoming := (not has_possession) and rel_speed > (11.5 if owner_is_goalie else 13.5)
	var max_reach := POSSESSION_RADIUS if has_possession else (0.76 if owner_is_goalie else (0.62 if is_fast_incoming else CRADLE_RADIUS))
	var max_height := 0.48 if (owner_is_goalie and not has_possession) else (0.56 if is_fast_incoming else 0.78)
	var diff := Vector3(safe_blade.x - puck.global_position.x, 0.0, safe_blade.z - puck.global_position.z)
	var dist := diff.length()
	if dist > max_reach or puck.global_position.y > max_height:
		return

	# Stand-up pickup guard: after rising from crouch, only magnetize the puck if it's clearly right on the blade & unopposed!
	if standup_pickup_guard and not has_possession:
		if dist > 0.58 or puck.global_position.y > 0.34 or rel_speed > 4.5:
			return
		for other in all_skaters:
			var opp := other as CharacterBody3D
			if opp == null or opp == owner_player or not is_instance_valid(opp):
				continue
			if opp.is_in_group("referee") or int(opp.get("team")) == owner_team:
				continue
			if opp.get("in_penalty_box") == true or float(opp.get("stun_timer")) > 0.0 or int(opp.get("over_boards_phase")) > 0:
				continue
			var opp_d := Vector2(opp.global_position.x - puck.global_position.x, opp.global_position.z - puck.global_position.z).length()
			if opp_d <= 2.15:
				return

	# 1. Goalie stick/pad rebound on fast incoming shots (scales directly with shot momentum & goalie freshness!)
	if owner_is_goalie and not has_possession and rel_speed > 11.5:
		var goalie_fwd := -owner_player.global_transform.basis.z
		var goalie_right := owner_player.global_transform.basis.x
		var side_sign := 1.0 if (puck.global_position - owner_player.global_position).dot(goalie_right) >= 0.0 else -1.0
		var freshness := float(owner_player.call("get_goalie_freshness")) if owner_player.has_method("get_goalie_freshness") else 1.0
		var kick_spread := lerpf(0.22, 0.45, freshness) # Fatigued goalies kick juicier rebounds back toward the slot!
		var kick_dir := (Vector3(goalie_fwd.x, 0.0, goalie_fwd.z).normalized() + Vector3(goalie_right.x, 0.0, goalie_right.z).normalized() * (kick_spread * side_sign)).normalized()
		var rebound_spd := clampf(rel_speed * lerpf(0.52, 0.42, freshness) + owner_player.velocity.length() * 0.28, 4.8, 14.5)
		var rebound_vel := kick_dir * rebound_spd + Vector3(0.0, clampf(rel_speed * 0.07, 0.2, 1.8), 0.0)
		puck.apply_hockey_hit(rebound_vel, randf_range(-6.0, 6.0), owner_id, owner_name, owner_team, false)
		if owner_player.has_method("on_goalie_save_impact"):
			owner_player.call("on_goalie_save_impact", rel_speed, puck.is_power_shot)
		_shot_lock_timer = 0.28
		SoundSynth.play_sfx_3d("pad_save", puck.global_position, -1.5, randf_range(0.92, 1.10), 34.0, 6.5)
		return

	# 2. Skater stick deflection / tip-in on fast shots (preserves & redirects incoming momentum!)
	if not owner_is_goalie and not has_possession and rel_speed > 13.5:
		var incoming_flat := Vector3(puck.linear_velocity.x, 0.0, puck.linear_velocity.z)
		var incoming_dir := incoming_flat.normalized() if incoming_flat.length() > 0.1 else -owner_player.global_transform.basis.z
		var blade_fwd := -owner_player.global_transform.basis.z
		var blade_flat_dir := Vector3(blade_fwd.x, 0.0, blade_fwd.z).normalized()
		var deflect_dir := (incoming_dir * 0.72 + blade_flat_dir * 0.28).normalized()
		var deflect_spd := clampf(incoming_flat.length() * 0.62, 5.5, 22.0)
		var deflect_vel := deflect_dir * deflect_spd + owner_player.velocity * 0.40 + Vector3(0.0, clampf(absf(puck.linear_velocity.y) * 0.55 + 0.4, 0.3, 2.2), 0.0)
		puck.apply_hockey_hit(deflect_vel, randf_range(-8.0, 8.0), owner_id, owner_name, owner_team, false)
		_shot_lock_timer = 0.20
		SoundSynth.play_sfx_3d("puck_deflect", puck.global_position, -2.5, randf_range(0.92, 1.12), 28.0, 5.5)
		return

	# Sticky cradle when in possession so carving, dangling, and winding up feel glued to the blade!
	var blade_follow := 0.0 if while_charging else (0.56 if has_possession else 0.40)
	var spring_k := 16.5 if while_charging else (21.5 if has_possession else 13.5)
	var desired_vel := owner_player.velocity + Vector3(_blade_vel.x, 0.0, _blade_vel.z) * blade_follow + diff * spring_k
	desired_vel.y = puck.linear_velocity.y
	var blend_rate := 18.0 if while_charging else (24.0 if has_possession else (16.0 if owner_is_goalie else 14.0))
	var blend := clampf(delta * blend_rate, 0.0, 1.0)
	puck.linear_velocity = puck.linear_velocity.lerp(desired_vel, blend)
	if has_possession:
		puck.angular_velocity.y = lerpf(puck.angular_velocity.y, 0.0, clampf(delta * 8.0, 0.0, 1.0))

	if puck.last_touch_id != owner_id and _cradle_sound_cd <= 0.0:
		SoundSynth.play_sfx_3d("puck_cradle", puck.global_position, -4.5, randf_range(0.95, 1.10), 20.0, 4.2)
		_cradle_sound_cd = 0.34
	puck.register_touch(owner_id, owner_name, owner_team, false)


func apply_vr_stick_tracking(vr_pose: Dictionary, owner_player: Node3D, puck: RigidBody3D, delta: float) -> void:
	# Tracks the 3D hockey stick directly from two OpenXR controllers and supports physical VR swings!
	if not bool(vr_pose.get("valid", false)) or stick_root == null or not is_instance_valid(stick_root):
		return
	var blade_w: Vector3 = vr_pose["blade_world"]
	var top_w: Vector3 = vr_pose["top_hand"]
	var blade_v: Vector3 = vr_pose["blade_vel"]
	_blade_vel = blade_v

	# Position stick_root so its blade tip aligns smoothly with the physical VR blade position
	var to_blade := blade_w - top_w
	if to_blade.length_squared() > 0.002:
		var stick_mid := top_w.lerp(blade_w, 0.52)
		stick_root.global_position = blade_w + Vector3(0.0, 0.06, 0.0)
		var flat_dir := Vector3(to_blade.x, 0.0, to_blade.z)
		if flat_dir.length_squared() > 0.001:
			var yaw := atan2(-flat_dir.x, -flat_dir.z)
			var tilt := clampf(-to_blade.normalized().y * 0.45, -0.45, 0.35)
			stick_root.global_rotation = Vector3(tilt, yaw, 0.0)
		if blade_tip != null:
			blade_tip.global_position = blade_w
		var _unused_mid := stick_mid

	# Physical VR swing impulse (passes, wrist flicks, poke clears & slapshots directly from hand speed!)
	if puck == null or not is_instance_valid(puck) or puck.held_for_faceoff or is_charging or _shot_lock_timer > 0.0:
		return
	var dist := blade_w.distance_to(puck.global_position)
	var swing_spd := Vector2(blade_v.x, blade_v.z).length()
	if dist <= 0.72 and swing_spd >= 3.4:
		var owner_id := int(owner_player.get("player_id"))
		var owner_name := str(owner_player.get("display_name"))
		var owner_team := int(owner_player.get("team"))
		var hit_spd := clampf(swing_spd * 2.05, 7.5, 27.5)
		var hit_dir := Vector3(blade_v.x, 0.0, blade_v.z).normalized()
		var lift_y := clampf(maxf(0.0, blade_v.y) * 0.65 + (1.8 if aim_high_mode else 0.25), 0.15, 6.2)
		var vel_out := hit_dir * hit_spd + Vector3(0.0, lift_y, 0.0)
		var is_power := hit_spd >= 18.0
		puck.apply_hockey_hit(vel_out, clampf(swing_spd * 0.45 * handedness_sign, -12.0, 12.0), owner_id, owner_name, owner_team, is_power)
		_shot_lock_timer = 0.22
		SoundSynth.play_sfx_3d("slapshot" if is_power else "wrist_shot", puck.global_position, -1.0 if is_power else -2.5, randf_range(0.95, 1.07), 38.0, 7.5)
		XRManager.trigger_haptic("both", 125.0 if is_power else 90.0, clampf(hit_spd / 26.0, 0.25, 0.85), 0.10)
		shot_fired.emit(clampf(hit_spd / 28.0, 0.2, 1.0), false)
	elif dist <= CRADLE_RADIUS:
		# Gentle tactile buzz when cradling the puck on the VR blade
		var _d_unused := delta
