extends Node
class_name BotAI

signal practice_shot_fired()
signal practice_pass_fed()

enum Archetype {
	TWO_WAY = 0,
	AGGRESSIVE = 1,
	DEFENSIVE = 2,
	PASSIVE = 3,
	PLAYMAKER = 4,
	SNIPER = 5,
}

enum GoalieStyle {
	HYBRID = 0,
	CHALLENGER = 1, # Aggressive: comes far out of crease, dives boldly, clears rebounds
	STAY_AT_HOME = 2, # Defensive/Passive: stays deep in paint, conserves stamina, covers pucks quickly
}

const ARCHETYPE_PROFILES := {
	Archetype.TWO_WAY: {
		"id": "two_way",
		"tag": "2WY",
		"label": "Two-Way",
		"throttle": 0.96,
		"check_freq": 1.0,
		"check_range_bonus": 0.0,
		"check_cd_min": 2.2,
		"check_cd_max": 3.8,
		"own_zone_check_mult": 1.0,
		"hunt_hits": false,
		"poke_interval": 0.48,
		"pass_willingness": 1.0,
		"pass_cd_min": 1.6,
		"pass_cd_max": 2.8,
		"pass_urgent_dist": 3.6,
		"pass_min_gain": 3.5,
		"shoot_range_mult": 1.0,
		"shot_charge_min": 0.28,
		"shot_charge_max": 0.74,
		"aim_high_chance": 0.55,
		"turbo_willingness": 1.0,
		"defend_bias": 0.55,
		"offense_depth": 0.72,
		"support_wing_ratio": 0.44,
		"shadow_gap": 0.0,
		"dangle_amp": 0.32,
		"stay_at_home": false,
		"cherry_pick": false,
	},
	Archetype.AGGRESSIVE: {
		"id": "aggressive",
		"tag": "AGG",
		"label": "Aggressive",
		"throttle": 1.0,
		"check_freq": 2.6,
		"check_range_bonus": 1.9,
		"check_cd_min": 1.25,
		"check_cd_max": 2.15,
		"own_zone_check_mult": 2.0,
		"hunt_hits": true,
		"poke_interval": 0.30,
		"pass_willingness": 0.38,
		"pass_cd_min": 2.8,
		"pass_cd_max": 4.4,
		"pass_urgent_dist": 2.4,
		"pass_min_gain": 7.5,
		"shoot_range_mult": 1.12,
		"shot_charge_min": 0.54,
		"shot_charge_max": 0.86,
		"aim_high_chance": 0.62,
		"turbo_willingness": 1.6,
		"defend_bias": 0.36,
		"offense_depth": 0.84,
		"support_wing_ratio": 0.34,
		"shadow_gap": 0.0,
		"dangle_amp": 0.22,
		"stay_at_home": false,
		"cherry_pick": false,
	},
	Archetype.DEFENSIVE: {
		"id": "defensive",
		"tag": "DEF",
		"label": "Defensive",
		"throttle": 0.94,
		"check_freq": 0.85,
		"check_range_bonus": 0.5,
		"check_cd_min": 2.0,
		"check_cd_max": 3.4,
		"own_zone_check_mult": 1.9,
		"hunt_hits": false,
		"poke_interval": 0.34,
		"pass_willingness": 1.55,
		"pass_cd_min": 1.1,
		"pass_cd_max": 2.0,
		"pass_urgent_dist": 5.2,
		"pass_min_gain": 1.5,
		"shoot_range_mult": 0.92,
		"shot_charge_min": 0.36,
		"shot_charge_max": 0.72,
		"aim_high_chance": 0.30,
		"turbo_willingness": 0.85,
		"defend_bias": 0.78,
		"offense_depth": 0.24,
		"support_wing_ratio": 0.32,
		"shadow_gap": 0.4,
		"dangle_amp": 0.24,
		"stay_at_home": true,
		"cherry_pick": false,
	},
	Archetype.PASSIVE: {
		"id": "passive",
		"tag": "PAS",
		"label": "Passive",
		"throttle": 0.82,
		"check_freq": 0.08,
		"check_range_bonus": -1.4,
		"check_cd_min": 6.0,
		"check_cd_max": 9.0,
		"own_zone_check_mult": 0.15,
		"hunt_hits": false,
		"poke_interval": 0.88,
		"pass_willingness": 1.45,
		"pass_cd_min": 1.2,
		"pass_cd_max": 2.2,
		"pass_urgent_dist": 5.8,
		"pass_min_gain": 1.0,
		"shoot_range_mult": 0.84,
		"shot_charge_min": 0.20,
		"shot_charge_max": 0.48,
		"aim_high_chance": 0.26,
		"turbo_willingness": 0.15,
		"defend_bias": 0.66,
		"offense_depth": 0.48,
		"support_wing_ratio": 0.52,
		"shadow_gap": 2.6,
		"dangle_amp": 0.28,
		"stay_at_home": false,
		"cherry_pick": false,
	},
	Archetype.PLAYMAKER: {
		"id": "playmaker",
		"tag": "PLY",
		"label": "Playmaker",
		"throttle": 0.98,
		"check_freq": 0.45,
		"check_range_bonus": -0.4,
		"check_cd_min": 3.4,
		"check_cd_max": 5.2,
		"own_zone_check_mult": 0.6,
		"hunt_hits": false,
		"poke_interval": 0.42,
		"pass_willingness": 2.25,
		"pass_cd_min": 0.85,
		"pass_cd_max": 1.55,
		"pass_urgent_dist": 4.8,
		"pass_min_gain": -1.5,
		"shoot_range_mult": 0.92,
		"shot_charge_min": 0.26,
		"shot_charge_max": 0.58,
		"aim_high_chance": 0.52,
		"turbo_willingness": 1.05,
		"defend_bias": 0.50,
		"offense_depth": 0.78,
		"support_wing_ratio": 0.58,
		"shadow_gap": 0.0,
		"dangle_amp": 0.62,
		"stay_at_home": false,
		"cherry_pick": false,
	},
	Archetype.SNIPER: {
		"id": "sniper",
		"tag": "SNP",
		"label": "Sniper",
		"throttle": 1.0,
		"check_freq": 0.35,
		"check_range_bonus": -0.6,
		"check_cd_min": 3.8,
		"check_cd_max": 5.8,
		"own_zone_check_mult": 0.45,
		"hunt_hits": false,
		"poke_interval": 0.56,
		"pass_willingness": 0.42,
		"pass_cd_min": 2.6,
		"pass_cd_max": 4.0,
		"pass_urgent_dist": 2.5,
		"pass_min_gain": 6.5,
		"shoot_range_mult": 1.24,
		"shot_charge_min": 0.46,
		"shot_charge_max": 0.82,
		"aim_high_chance": 0.84,
		"turbo_willingness": 1.35,
		"defend_bias": 0.34,
		"offense_depth": 0.88,
		"support_wing_ratio": 0.48,
		"shadow_gap": 0.2,
		"dangle_amp": 0.46,
		"stay_at_home": false,
		"cherry_pick": true,
	},
}

const GOALIE_STYLE_PROFILES := {
	GoalieStyle.HYBRID: {
		"id": "hybrid",
		"tag": "HYB",
		"label": "Hybrid",
		"depth_mult": 0.96,
		"dive_gap": 1.32,
		"dive_vel": 12.6,
		"cover_pressure_dist": 3.5,
		"cover_puck_spd": 3.2,
	},
	GoalieStyle.CHALLENGER: {
		"id": "challenger",
		"tag": "AGG",
		"label": "Challenger",
		"depth_mult": 1.20,
		"dive_gap": 1.10,
		"dive_vel": 10.8,
		"cover_pressure_dist": 2.6,
		"cover_puck_spd": 2.2,
	},
	GoalieStyle.STAY_AT_HOME: {
		"id": "stay_at_home",
		"tag": "DEF",
		"label": "Butterfly",
		"depth_mult": 0.74,
		"dive_gap": 1.56,
		"dive_vel": 14.2,
		"cover_pressure_dist": 4.4,
		"cover_puck_spd": 4.2,
	},
}

var archetype: int = Archetype.TWO_WAY
var goalie_style: int = GoalieStyle.HYBRID
var practice_shooter_mode: bool = false
var practice_feeder_mode: bool = false
var _dangle_phase: float = 0.0

var _decision_timer: float = 0.0
var _shot_charge_timer: float = 0.0
var _bot_shot_target: float = 0.42
var _pass_cooldown: float = 0.0
var _post_pass_yield_timer: float = 0.0
var _check_cooldown: float = 0.0
var _pass_request_target: PlayerController = null
var _pass_request_timer: float = 0.0
var _goalie_react_timer: float = 0.0
var _goalie_cached_target_x: float = 0.0
var _goalie_cover_grace: float = 0.0
var _goalie_prev_stamina: float = 2.0
var _steer_turn_rate: float = 5.6
var _steer_side_pref: float = 1.0
var _smoothed_move_input: Vector2 = Vector2.ZERO
var _refs_cache: Array = []
var _refs_cache_timer: float = 0.0

# Practice shooter drill state (takes varied shots on the human goalie!)
var _drill_state: int = 0 # 0 = approach spot, 1 = windup & shoot, 2 = rebound/reset wait
var _drill_spot: Vector3 = Vector3(0.0, 0.0, -16.0)
var _drill_aim_x: float = 0.0
var _drill_aim_high: bool = false
var _drill_charge_target: float = 0.42
var _drill_timer: float = 0.0
var _drill_rep_idx: int = 0

# Practice One-Timer Feeder state (teammate glides on opposite wing & feeds cross-ice passes!)
var _feeder_state: int = 0 # 0 = carry & line up pass, 1 = wait for shot/rebound
var _feeder_spot: Vector3 = Vector3(-8.5, 0.0, 16.5)
var _feeder_side: float = -1.0
var _feeder_timer: float = 0.0
var _feeder_immediate: bool = false
var _feeder_rep_idx: int = 0


func notify_pass_request(requester: PlayerController) -> void:
	_pass_request_target = requester
	_pass_request_timer = 2.4
	if practice_feeder_mode:
		_feeder_immediate = true


func set_archetype(arch: int) -> void:
	archetype = clampi(arch, Archetype.TWO_WAY, Archetype.SNIPER)
	_dangle_phase = randf_range(0.0, TAU)
	_steer_turn_rate = randf_range(4.8, 6.8)
	_steer_side_pref = -1.0 if randf() < 0.5 else 1.0


func set_goalie_style(style: int) -> void:
	goalie_style = clampi(style, GoalieStyle.HYBRID, GoalieStyle.STAY_AT_HOME)


func get_profile() -> Dictionary:
	return ARCHETYPE_PROFILES.get(archetype, ARCHETYPE_PROFILES[Archetype.TWO_WAY])


func get_goalie_profile() -> Dictionary:
	return GOALIE_STYLE_PROFILES.get(goalie_style, GOALIE_STYLE_PROFILES[GoalieStyle.HYBRID])


static func get_archetype_tag(arch: int) -> String:
	var p: Dictionary = ARCHETYPE_PROFILES.get(arch, ARCHETYPE_PROFILES[Archetype.TWO_WAY])
	return str(p["tag"])


static func get_archetype_label(arch: int) -> String:
	var p: Dictionary = ARCHETYPE_PROFILES.get(arch, ARCHETYPE_PROFILES[Archetype.TWO_WAY])
	return str(p["label"])


static func get_goalie_style_label(style: int) -> String:
	var p: Dictionary = GOALIE_STYLE_PROFILES.get(style, GOALIE_STYLE_PROFILES[GoalieStyle.HYBRID])
	return str(p["label"])


func compute_inputs(delta: float, skater: PlayerController, puck: PuckController, all_skaters: Array) -> void:
	if puck == null or skater.controls_locked:
		skater.input_move = Vector2.ZERO
		skater.input_charging = false
		skater.input_turbo = false
		skater.input_crouch = false
		return

	if _pass_request_timer > 0.0:
		_pass_request_timer = maxf(0.0, _pass_request_timer - delta)
		if _pass_request_timer <= 0.0:
			_pass_request_target = null
	if _pass_cooldown > 0.0:
		_pass_cooldown = maxf(0.0, _pass_cooldown - delta)
	if _post_pass_yield_timer > 0.0:
		_post_pass_yield_timer = maxf(0.0, _post_pass_yield_timer - delta)
	if _check_cooldown > 0.0:
		_check_cooldown = maxf(0.0, _check_cooldown - delta)

	var diff_idx: int = int(GameConfig.match_settings.get("bot_difficulty", 1))
	var skill := 0.72 if diff_idx == 0 else (1.0 if diff_idx == 1 else 1.24)

	if practice_shooter_mode:
		_run_practice_shooter_ai(delta, skater, puck)
	elif practice_feeder_mode:
		_run_practice_feeder_ai(delta, skater, puck, all_skaters)
	elif skater.penalty_state == 1:
		# Penalized bot gets angry and skates straight to the penalty box gate!
		var gate_pos := Vector3(GameConfig.RINK_HALF_WIDTH - 0.65, 0.0, skater.penalty_box_z)
		_steer_toward(delta, skater, gate_pos, gate_pos, 0.94, all_skaters, true, true)
		skater.input_charging = false
		skater.input_release_shot = false
		skater.input_turbo = false
		skater.input_dash = false
		skater.input_poke = false
		skater.input_crouch = false
	elif skater.in_stoppage_setup:
		# Fill the open faceoff position smoothly with obstacle avoidance, forward skating & clean hockey stops!
		var d_slot := Vector2(skater.faceoff_setup_target.x - skater.global_position.x, skater.faceoff_setup_target.z - skater.global_position.z).length()
		var setup_throttle := 0.92 if d_slot > 5.0 else 0.78
		_steer_toward(delta, skater, skater.faceoff_setup_target, skater.faceoff_setup_look, setup_throttle, all_skaters, not skater.is_goalie, true)
		skater.input_turbo = false
		skater.input_charging = false
		skater.input_release_shot = false
		skater.input_dash = false
		skater.input_poke = false
		skater.input_crouch = false
		skater.input_drop_pass = false
		skater.input_crouch = false
		skater.input_goalie_dive = false
		skater.input_cover_puck = false
	elif skater.in_goal_celebration:
		_run_goal_celebration_ai(delta, skater, all_skaters)
	elif skater.is_goalie:
		_run_goalie_ai(delta, skater, puck, all_skaters, skill)
	else:
		_run_skater_ai(delta, skater, puck, all_skaters, skill)


func start_new_drill_rep(skater: PlayerController, puck: PuckController) -> void:
	# Cycle through varied shooting lanes across the Blue offensive zone so goalie reads real angles!
	var lanes := [
		Vector2(0.0, -16.5),   # High slot
		Vector2(-7.6, -18.5),  # Left faceoff circle
		Vector2(7.6, -18.5),   # Right faceoff circle
		Vector2(-2.6, -20.5),  # Low left slot
		Vector2(2.6, -20.5),   # Low right slot
		Vector2(3.8, -12.5),   # Point slapshot
		Vector2(-6.2, -21.2),  # Tight angle left
		Vector2(6.2, -21.2),   # Tight angle right
	]
	var lane: Vector2 = lanes[_drill_rep_idx % lanes.size()]
	_drill_rep_idx += 1

	var jitter_x := randf_range(-1.1, 1.1)
	var jitter_z := randf_range(-1.0, 1.0)
	_drill_spot = GameConfig.clamp_point_inside_rink(Vector3(lane.x + jitter_x, 0.0, lane.y + jitter_z), 2.5)
	var start_pos := GameConfig.clamp_point_inside_rink(_drill_spot + Vector3(randf_range(-1.5, 1.5), 0.1, 4.8), 2.5)
	var goal_pos := Vector3(0.0, 0.0, -GameConfig.GOAL_LINE_Z)
	var to_goal := goal_pos - start_pos
	var start_yaw := atan2(-to_goal.x, -to_goal.z)

	skater.set_spawn(start_pos, start_yaw)
	skater.input_charging = false
	skater.input_release_shot = false
	skater.input_turbo = false
	_shot_charge_timer = 0.0

	var fwd := Vector3(-sin(start_yaw), 0.0, -cos(start_yaw))
	if puck != null and is_instance_valid(puck):
		puck.reset_for_faceoff(start_pos + fwd * 1.15 + Vector3(0.0, 0.12, 0.0))
		puck.register_touch(skater.player_id, skater.display_name, skater.team, false)

	_drill_aim_x = randf_range(-GameConfig.GOAL_HALF_WIDTH + 0.42, GameConfig.GOAL_HALF_WIDTH - 0.42)
	_drill_aim_high = randf() < 0.52
	_drill_charge_target = randf_range(0.32, 0.78)
	_drill_state = 0
	_drill_timer = 0.0


func _run_practice_shooter_ai(delta: float, skater: PlayerController, puck: PuckController) -> void:
	var goal_z := -GameConfig.GOAL_LINE_Z
	var aim_target := Vector3(_drill_aim_x, 0.0, goal_z)
	var puck_pos := puck.global_position
	var dist_to_puck := Vector2(puck_pos.x - skater.global_position.x, puck_pos.z - skater.global_position.z).length()

	match _drill_state:
		0:
			# Skate cleanly into shooting spot carrying the puck
			_drill_timer += delta
			skater.input_charging = false
			skater.input_release_shot = false
			skater.input_turbo = false
			if dist_to_puck > 2.2:
				_steer_toward(delta, skater, puck_pos, puck_pos, 0.9)
				if _drill_timer > 3.2:
					start_new_drill_rep(skater, puck)
				return

			_steer_toward(delta, skater, _drill_spot, aim_target, 0.85)
			skater.input_stick_offset = Vector2(0.32 if _drill_aim_x >= 0.0 else -0.32, 0.10)
			var dist_spot := Vector2(_drill_spot.x - skater.global_position.x, _drill_spot.z - skater.global_position.z).length()
			if dist_spot < 1.85 or _drill_timer > 2.2:
				_drill_state = 1
				_shot_charge_timer = 0.0
				_drill_timer = 0.0

		1:
			# Visible windup & shot on goal!
			_steer_toward(delta, skater, _drill_spot, aim_target, 0.35)
			skater.input_aim_high = _drill_aim_high
			skater.look_pitch = randf_range(-0.04, 0.01) if _drill_aim_high else -0.14
			skater.input_charging = true
			_shot_charge_timer += delta
			if _shot_charge_timer >= _drill_charge_target:
				skater.input_charging = false
				skater.input_release_shot = true
				_shot_charge_timer = 0.0
				_drill_state = 2
				_drill_timer = 2.6
				practice_shot_fired.emit()

		2:
			# Watch rebound, then reset cleanly for the next shot rep
			skater.input_move = Vector2.ZERO
			skater.input_charging = false
			skater.input_release_shot = false
			skater.input_turbo = false
			_drill_timer -= delta
			var cleared_out := puck_pos.z > -9.5 and puck.linear_velocity.z > 2.0
			if _drill_timer <= 0.0 or (cleared_out and _drill_timer < 2.0):
				start_new_drill_rep(skater, puck)


func start_new_feeder_rep(skater: PlayerController, puck: PuckController, human_target: PlayerController = null) -> void:
	# Alternate left/right wing (or stay opposite the human skater!) so cross-ice one-timers feel crisp & natural
	if human_target != null and is_instance_valid(human_target) and absf(human_target.global_position.x) > 1.8:
		_feeder_side = -1.0 if human_target.global_position.x > 0.0 else 1.0
	else:
		_feeder_side = -1.0 if (_feeder_rep_idx % 2 == 0) else 1.0
	_feeder_rep_idx += 1

	var target_z := clampf(human_target.global_position.z + 1.8, 12.0, 21.5) if (human_target != null and is_instance_valid(human_target) and human_target.global_position.z > 6.0) else 16.5
	_feeder_spot = GameConfig.clamp_point_inside_rink(Vector3(_feeder_side * 8.4, 0.0, target_z), 2.4)
	var start_pos := GameConfig.clamp_point_inside_rink(_feeder_spot + Vector3(_feeder_side * 1.4, 0.1, -3.6), 2.4)
	var slot_look := Vector3(-_feeder_side * 2.5, 0.0, target_z)
	var to_slot := slot_look - start_pos
	var start_yaw := atan2(-to_slot.x, -to_slot.z)

	skater.set_spawn(start_pos, start_yaw)
	skater.input_charging = false
	skater.input_release_shot = false
	skater.input_turbo = false
	_feeder_state = 0
	_feeder_timer = 0.0
	_feeder_immediate = false

	var fwd := Vector3(-sin(start_yaw), 0.0, -cos(start_yaw))
	if puck != null and is_instance_valid(puck):
		puck.reset_for_faceoff(start_pos + fwd * 1.15 + Vector3(0.0, 0.12, 0.0))
		puck.register_touch(skater.player_id, skater.display_name, skater.team, false)


func request_immediate_feed() -> void:
	_feeder_immediate = true


func _run_practice_feeder_ai(delta: float, skater: PlayerController, puck: PuckController, all_skaters: Array) -> void:
	var human_mate: PlayerController = null
	for s in all_skaters:
		var sp := s as PlayerController
		if sp != null and is_instance_valid(sp) and not sp.is_bot and not sp.is_goalie and sp.team == skater.team:
			human_mate = sp
			break

	var puck_pos := puck.global_position
	var dist_to_puck := Vector2(puck_pos.x - skater.global_position.x, puck_pos.z - skater.global_position.z).length()

	match _feeder_state:
		0:
			_feeder_timer += delta
			skater.input_charging = false
			skater.input_release_shot = false
			skater.input_turbo = false
			if dist_to_puck > 2.4:
				_steer_toward(delta, skater, puck_pos, puck_pos, 0.95)
				if _feeder_timer > 3.2 or _feeder_immediate:
					start_new_feeder_rep(skater, puck, human_mate)
				return

			var look_pt := human_mate.global_position if human_mate != null else Vector3(0.0, 0.0, 17.5)
			_steer_toward(delta, skater, _feeder_spot, look_pt, 0.85)
			skater.input_stick_offset = Vector2(-_feeder_side * 0.35, 0.10)
			var dist_spot := Vector2(_feeder_spot.x - skater.global_position.x, _feeder_spot.z - skater.global_position.z).length()
			var human_in_zone := (human_mate == null) or (human_mate.global_position.z >= 4.0)
			var ready_to_feed := _feeder_immediate or (dist_spot < 2.2 and _feeder_timer >= 0.72 and human_in_zone) or (_feeder_timer >= 2.35)
			if ready_to_feed and human_mate != null:
				var dist_raw := Vector2(human_mate.global_position.x - puck_pos.x, human_mate.global_position.z - puck_pos.z).length()
				var est_spd := StickController.compute_pass_speed(dist_raw, 0.0)
				var lead_t := clampf(dist_raw / maxf(est_spd * 0.88, 9.0), 0.12, 0.55)
				var lead := human_mate.global_position + Vector3(human_mate.velocity.x, 0.0, human_mate.velocity.z) * lead_t
				# Aim slightly toward the skater's stick blade so they can one-time immediately
				var mate_fwd := Vector3(-sin(human_mate.look_yaw), 0.0, -cos(human_mate.look_yaw))
				var pass_target := GameConfig.clamp_point_inside_rink(lead + mate_fwd * 0.75, 1.4)
				var pass_sent := false
				if skater.stick != null:
					pass_sent = skater.stick.execute_pass(skater, puck, pass_target)
				else:
					var to_target := Vector3(pass_target.x - puck_pos.x, 0.0, pass_target.z - puck_pos.z)
					var pass_dist := maxf(0.5, to_target.length())
					var pass_dir := to_target / pass_dist
					var pass_speed := StickController.compute_pass_speed(pass_dist, 0.0)
					puck.apply_hockey_hit(pass_dir * pass_speed + Vector3(0.0, 0.10, 0.0), 0.0, skater.player_id, skater.display_name, skater.team, false)
					SoundSynth.play_sfx_3d("lob_pass", puck_pos, -1.5, 1.08, 34.0, 7.0)
					pass_sent = true
				if pass_sent:
					_feeder_state = 1
					_feeder_timer = 3.6
					_feeder_immediate = false
					practice_pass_fed.emit()

		1:
			# Watch the player's one-timer, then reset for the next cross-ice feed!
			var look_pt := human_mate.global_position if human_mate != null else Vector3(0.0, 0.0, GameConfig.GOAL_LINE_Z)
			_steer_toward(delta, skater, _feeder_spot, look_pt, 0.2)
			skater.input_charging = false
			skater.input_release_shot = false
			skater.input_turbo = false
			_feeder_timer -= delta
			var shot_gone := (puck_pos.z > GameConfig.GOAL_LINE_Z - 0.5) or (puck_pos.z < 3.0)
			if _feeder_timer <= 0.0 or (_feeder_immediate and _feeder_timer < 3.2) or (shot_gone and _feeder_timer < 2.6):
				start_new_feeder_rep(skater, puck, human_mate)


func _run_goal_celebration_ai(delta: float, skater: PlayerController, all_skaters: Array = []) -> void:
	skater.input_charging = false
	skater.input_release_shot = false
	skater.input_dash = false
	skater.input_poke = false
	skater.input_drop_pass = false
	skater.input_crouch = false
	skater.input_goalie_dive = false
	skater.input_cover_puck = false
	skater.input_turbo = false

	if skater.team != skater.celebration_team:
		# Defending team glides slowly to a dejected pause during opponent's celly
		skater.input_move = Vector2.ZERO
		return

	if skater.is_goalie:
		# Scoring team goalie cheers joyfully from the crease!
		skater.input_move = Vector2.ZERO
		return

	if skater.is_goal_scorer:
		# Goal scorer glides proudly into open slot/center ice for their over-the-top celebration!
		var show_spot := Vector3(0.0, 0.0, clampf(skater.global_position.z * 0.55, -12.0, 12.0))
		var d_show := Vector2(show_spot.x - skater.global_position.x, show_spot.z - skater.global_position.z).length()
		if d_show > 2.4 and skater.active_celly < PlayerController.CellyType.KNEE_SLIDE:
			_steer_toward(delta, skater, show_spot, show_spot, 0.85, all_skaters, true, true)
		else:
			skater.input_move = Vector2.ZERO
	else:
		# Teammates actively skate straight over to join the Goal Scorer in a celly huddle & fist-bump!
		var scorer_p := skater.celebration_scorer_pos
		var to_s := Vector2(scorer_p.x - skater.global_position.x, scorer_p.z - skater.global_position.z)
		var d_s := to_s.length()
		if d_s > 2.25:
			_steer_toward(delta, skater, scorer_p, scorer_p, 0.95, all_skaters, true, true)
			skater.input_turbo = false
		else:
			# Close enough to huddle & fist bump — slow down and face the scorer!
			skater.input_move = Vector2.ZERO
			if d_s > 0.2:
				var want_yaw := atan2(-to_s.x, -to_s.y)
				skater.look_yaw = lerp_angle(skater.look_yaw, want_yaw, clampf(delta * 8.0, 0.0, 1.0))


func _run_goalie_ai(delta: float, skater: PlayerController, puck: PuckController, all_skaters: Array, skill: float) -> void:
	var gprof := get_goalie_profile()
	var own_goal_z := -GameConfig.GOAL_LINE_Z if skater.team == GameConfig.TEAM_BLUE else GameConfig.GOAL_LINE_Z
	var forward_sign := 1.0 if skater.team == GameConfig.TEAM_BLUE else -1.0
	var exhausted := skater.is_goalie_exhausted()

	# Detect recent save impact via stamina drop -> brief rebound grace so juicy rebounds stay live!
	if skater.stamina < _goalie_prev_stamina - 0.10:
		_goalie_cover_grace = 0.80
	_goalie_prev_stamina = skater.stamina
	if _goalie_cover_grace > 0.0:
		_goalie_cover_grace = maxf(0.0, _goalie_cover_grace - delta)

	# Track puck laterally across the crease with human-like reaction cadence so cross-ice passes & one-timers beat them!
	var pred_puck := puck.global_position + puck.linear_velocity * (0.10 * skill)
	var desired_x := clampf(pred_puck.x * 0.74, -GameConfig.GOAL_HALF_WIDTH + 0.42, GameConfig.GOAL_HALF_WIDTH - 0.42)
	_goalie_react_timer -= delta
	if _goalie_react_timer <= 0.0:
		_goalie_cached_target_x = desired_x
		_goalie_react_timer = 0.28 if exhausted else (0.15 if skill < 1.1 else 0.11)
	var target_x := _goalie_cached_target_x
	var puck_dist_to_goal := absf(puck.global_position.z - own_goal_z)
	var depth_out := lerpf(0.75, 1.55, clampf(puck_dist_to_goal / 15.0, 0.0, 1.0)) * float(gprof["depth_mult"])
	depth_out = clampf(depth_out, 0.55, 2.15)
	var target_pos := Vector3(target_x, 0.0, own_goal_z + forward_sign * depth_out)

	_steer_toward(delta, skater, target_pos, puck.global_position, 0.88 if exhausted else 0.94, [], false, true)
	skater.input_stick_offset = Vector2(clampf((puck.global_position.x - skater.global_position.x) * 0.32, -0.42, 0.42), 0.08)

	# Desperation crease dive on hard cross-ice shots (Challenger dives aggressively; Butterfly conserves stamina!)
	var puck_vel_toward := (puck.linear_velocity.z * -forward_sign)
	var lateral_gap := absf(target_x - skater.global_position.x)
	if puck_dist_to_goal < 10.5 and puck_vel_toward > float(gprof["dive_vel"]) and lateral_gap > float(gprof["dive_gap"]) and skater.goalie_dive_timer <= 0.0:
		skater.input_goalie_dive = true

	# Butterfly Crouch: drop stick & pads on the ice against close low shots when square to the puck!
	var bfly_min_stam := 0.58 if goalie_style == GoalieStyle.STAY_AT_HOME else 0.85
	var low_threat := puck_dist_to_goal < (10.5 if goalie_style == GoalieStyle.STAY_AT_HOME else 8.2) and puck.global_position.y < 0.65 and (puck_vel_toward > 4.2 or puck_dist_to_goal < 5.0)
	skater.input_crouch = low_threat and lateral_gap < 1.15 and skater.stamina > bfly_min_stam and skater.goalie_dive_timer <= 0.0 and not skater.input_goalie_dive

	# Cover loose puck in the crease if pressured by an opposing attacker (after rebound grace!), otherwise clear it!
	var dist_puck := Vector2(puck.global_position.x - skater.global_position.x, puck.global_position.z - skater.global_position.z).length()
	var puck_spd := puck.linear_velocity.length()
	if dist_puck < 1.42 and puck_dist_to_goal < 4.5 and _goalie_cover_grace <= 0.0:
		var opp_pressuring := false
		var pressure_dist := float(gprof["cover_pressure_dist"])
		for other in all_skaters:
			var op := other as PlayerController
			if op != null and is_instance_valid(op) and op.team != skater.team and not op.is_goalie and not op.in_penalty_box:
				if op.global_position.distance_to(skater.global_position) < pressure_dist:
					opp_pressuring = true
					break
		if opp_pressuring and puck_spd < float(gprof["cover_puck_spd"]) and bool(GameConfig.match_settings.get("ref_enabled", true)):
			skater.input_cover_puck = true
			skater.input_charging = false
			skater.input_release_shot = false
		else:
			skater.input_aim_high = false
			skater.input_charging = false
			skater.input_release_shot = true
	else:
		skater.input_charging = false
		skater.input_release_shot = false


func _run_skater_ai(delta: float, skater: PlayerController, puck: PuckController, all_skaters: Array, skill: float) -> void:
	var prof := get_profile()
	skater.input_crouch = false
	var base_throttle := float(prof["throttle"])
	var check_freq := float(prof["check_freq"])
	var check_range_bonus := float(prof["check_range_bonus"])
	var check_cd_min := float(prof["check_cd_min"])
	var check_cd_max := float(prof["check_cd_max"])
	var own_zone_check_mult := float(prof["own_zone_check_mult"])
	var hunt_hits := bool(prof["hunt_hits"])
	var poke_interval := float(prof["poke_interval"])
	if skater.warned_caution_timer > 0.0:
		# Bot respected an effective live Ref warning — eases off rough hits & risky pokes briefly!
		check_freq *= 0.35
		poke_interval *= 1.65
		hunt_hits = false
	var pass_willingness := float(prof["pass_willingness"])
	var pass_cd_min := float(prof["pass_cd_min"])
	var pass_cd_max := float(prof["pass_cd_max"])
	var pass_urgent_dist := float(prof["pass_urgent_dist"])
	var pass_min_gain := float(prof["pass_min_gain"])
	var shoot_range_mult := float(prof["shoot_range_mult"])
	var shot_charge_min := float(prof["shot_charge_min"])
	var shot_charge_max := float(prof["shot_charge_max"])
	var aim_high_chance := float(prof["aim_high_chance"])
	var turbo_willingness := float(prof["turbo_willingness"])
	var defend_bias := float(prof["defend_bias"])
	var offense_depth := float(prof["offense_depth"])
	var support_wing_ratio := float(prof["support_wing_ratio"])
	var shadow_gap := float(prof["shadow_gap"])
	var dangle_amp := float(prof["dangle_amp"])
	var stay_at_home := bool(prof["stay_at_home"])
	var cherry_pick := bool(prof["cherry_pick"])

	_dangle_phase += delta * 4.2

	var attack_goal_z := GameConfig.GOAL_LINE_Z if skater.team == GameConfig.TEAM_BLUE else -GameConfig.GOAL_LINE_Z
	var defend_goal_z := -attack_goal_z
	var attack_goal := Vector3(0.0, 0.0, attack_goal_z)
	var attack_sign := 1.0 if skater.team == GameConfig.TEAM_BLUE else -1.0

	var puck_pos := puck.global_position
	var dist_to_puck := Vector2(puck_pos.x - skater.global_position.x, puck_pos.z - skater.global_position.z).length()

	# Am I the closest non-goalie on my team to the puck?
	var am_closest := true
	var has_teammate_skater := false
	var nearest_opp: PlayerController = null
	var nearest_opp_dist := 999.0
	var puck_carrier_opp: PlayerController = null
	var opp_goalie: PlayerController = null
	for other in all_skaters:
		var other_pc := other as PlayerController
		if other_pc == null or other_pc == skater or not is_instance_valid(other_pc) or other_pc.in_penalty_box:
			continue
		if other_pc.team != skater.team and other_pc.is_goalie:
			opp_goalie = other_pc
			continue
		if other_pc.team == skater.team and not other_pc.is_goalie:
			has_teammate_skater = true
			var od := Vector2(puck_pos.x - other_pc.global_position.x, puck_pos.z - other_pc.global_position.z).length()
			# Aggressive forecheckers push in even if slightly behind; Defensive/Passive defer to teammates further up-ice!
			var chase_margin := -1.8 if hunt_hits else (2.4 if (stay_at_home or shadow_gap > 1.5) else 1.2)
			if od + chase_margin < dist_to_puck:
				am_closest = false
		elif other_pc.team != skater.team and not other_pc.is_goalie:
			var d_me := Vector2(other_pc.global_position.x - skater.global_position.x, other_pc.global_position.z - skater.global_position.z).length()
			if d_me < nearest_opp_dist:
				nearest_opp_dist = d_me
				nearest_opp = other_pc
			if puck.last_touch_id == other_pc.player_id:
				var d_op_puck := Vector2(puck_pos.x - other_pc.global_position.x, puck_pos.z - other_pc.global_position.z).length()
				if d_op_puck < 2.2:
					puck_carrier_opp = other_pc

	# Stay-at-home Defensive bots won't chase deep into the opponent's corners when a teammate can forecheck!
	if stay_at_home and has_teammate_skater and (puck_pos.z * attack_sign) > 13.0 and dist_to_puck > 5.5:
		am_closest = false

	# Cherry-picking Snipers let defensive teammates handle deep defensive-zone board battles when far away!
	if cherry_pick and has_teammate_skater and (puck_pos.z * -attack_sign) > 14.0 and dist_to_puck > 8.5:
		am_closest = false

	var stick_ready := skater.stick == null or skater.stick._shot_lock_timer <= 0.0
	var has_puck := stick_ready and dist_to_puck < 2.05 and puck.last_touch_id == skater.player_id and not puck.is_power_shot

	# After releasing a pass, yield pursuit briefly so the bot transitions to support instead of chasing/re-grabbing its own pass!
	if _post_pass_yield_timer > 0.0 and puck.last_touch_id == skater.player_id and puck.linear_velocity.length() > 3.0:
		am_closest = false

	if has_puck:
		skater.input_turbo = false

		# 1. Immediately honor a human teammate calling for a pass!
		if _pass_request_target != null and is_instance_valid(_pass_request_target) and _pass_request_target.team == skater.team:
			if _try_bot_pass_to(delta, skater, puck, _pass_request_target):
				_pass_request_target = null
				_pass_cooldown = 1.4
				_post_pass_yield_timer = 1.15
			return

		# 2. Look for an open teammate to pass to (Playmakers, Defensive & Passive bots move the puck readily!)
		var near_boards := GameConfig.rink_signed_distance(skater.global_position) > -3.0
		var pressured := nearest_opp_dist < pass_urgent_dist
		var in_own_zone := (skater.global_position.z * -attack_sign) > 5.0
		var wants_pass_check := near_boards or pressured or (stay_at_home and in_own_zone) or (pass_willingness >= 1.8)
		if _pass_cooldown <= 0.0 and (wants_pass_check or randf() < (0.04 * pass_willingness)):
			var best_mate := _find_open_teammate(skater, all_skaters, attack_sign, wants_pass_check, pass_min_gain)
			if best_mate != null:
				if _try_bot_pass_to(delta, skater, puck, best_mate):
					_pass_cooldown = randf_range(pass_cd_min, pass_cd_max)
					_post_pass_yield_timer = 1.15
				return

		# 3. Drive toward a clean shooting lane in the slot and pick the open corner opposite the goalie!
		var aim_edge := GameConfig.GOAL_HALF_WIDTH - 0.36
		var corner_x: float
		if opp_goalie != null and is_instance_valid(opp_goalie):
			corner_x = -aim_edge if opp_goalie.global_position.x >= 0.0 else aim_edge
		else:
			corner_x = -aim_edge if skater.global_position.x >= 0.0 else aim_edge
		var aim_target := Vector3(corner_x, 0.0, attack_goal_z)
		var slot_depth := 12.5 if stay_at_home else (8.2 if cherry_pick else 10.0)
		var drive_target := Vector3(clampf(skater.global_position.x * 0.65, -8.5, 8.5), 0.0, attack_goal_z - attack_sign * slot_depth)
		drive_target = GameConfig.clamp_point_inside_rink(drive_target, 2.8)

		var dist_to_net := Vector2(attack_goal.x - skater.global_position.x, attack_goal.z - skater.global_position.z).length()
		var to_net_dir := Vector3(aim_target.x - skater.global_position.x, 0.0, aim_target.z - skater.global_position.z).normalized()
		var facing_net := (-skater.global_transform.basis.z).dot(to_net_dir) > 0.68

		_steer_toward(delta, skater, drive_target, aim_target if dist_to_net < 23.0 else drive_target, base_throttle, all_skaters, false, false)
		var dangle_x := (sin(_dangle_phase) * dangle_amp) if dangle_amp >= 0.44 else (dangle_amp if corner_x > 0.0 else -dangle_amp)
		skater.input_stick_offset = Vector2(dangle_x, 0.12)

		var effective_shoot_range := 22.0 * skill * shoot_range_mult
		var can_afford_shot := skater.stamina >= PlayerController.SHOT_MIN_STAMINA or skater.input_charging
		if dist_to_net < effective_shoot_range and facing_net and can_afford_shot:
			if not skater.input_charging:
				var high_prob := clampf(aim_high_chance + (0.20 if dist_to_net < 14.5 else 0.08), 0.25, 0.94)
				skater.input_aim_high = randf() < high_prob
				# Quick crisp snap-shot release in the low slot so bots beat defenders & goalies in 5v5 traffic!
				if dist_to_net < 12.0:
					_bot_shot_target = randf_range(0.16, minf(0.38, shot_charge_max))
				else:
					_bot_shot_target = randf_range(shot_charge_min * 0.80, shot_charge_max * 0.88)
				_shot_charge_timer = 0.0
			skater.look_pitch = randf_range(-0.02, 0.04) if skater.input_aim_high else -0.14
			_shot_charge_timer += delta
			skater.input_charging = true
			if _shot_charge_timer >= _bot_shot_target:
				skater.input_charging = false
				skater.input_release_shot = true
				_shot_charge_timer = 0.0
		else:
			if not can_afford_shot and pressured and _pass_cooldown <= 0.0:
				# Low on stamina under pressure -> dish a free Drop Pass!
				skater.input_drop_pass = true
				_pass_cooldown = 1.2
			skater.input_charging = false
			_shot_charge_timer = 0.0
	elif am_closest:
		# Go for a Body Check if an opponent has the puck within check range (Aggressive bots hunt big hits; Passive bots avoid checking!)
		if puck_carrier_opp != null and puck_carrier_opp.stun_timer <= 0.0 and check_freq > 0.05:
			var to_opp := puck_carrier_opp.global_position - skater.global_position
			to_opp.y = 0.0
			var opp_dist := to_opp.length()
			var opp_near_boards := GameConfig.rink_signed_distance(puck_carrier_opp.global_position) > -3.2
			var check_range := (6.0 if opp_near_boards else 4.8) + check_range_bonus
			if _check_cooldown <= 0.0 and skater.stamina >= PlayerController.CHECK_COST and opp_dist > 1.4 and opp_dist < check_range:
				var aim_dot := (-skater.global_transform.basis.z).dot(to_opp.normalized())
				var board_bonus := 1.0 if (opp_near_boards and check_freq >= 0.75) else 0.0
				if aim_dot > 0.74 and (board_bonus > 0.5 or randf() < (0.045 * skill * check_freq)):
					skater.input_dash = true
					_check_cooldown = randf_range(check_cd_min, check_cd_max)

		# Chase intercept point (Passive bots keep a cautious shadow gap between puck and own net instead of diving in!)
		var from_goal := (puck_pos - attack_goal)
		from_goal.y = 0.0
		var behind_dir := from_goal.normalized() if from_goal.length() > 0.5 else Vector3(0.0, 0.0, -attack_sign)
		var intercept: Vector3
		if shadow_gap > 1.5 and puck_carrier_opp != null:
			var to_own := Vector3(0.0 - puck_pos.x, 0.0, defend_goal_z - puck_pos.z).normalized()
			intercept = puck_pos + to_own * shadow_gap
		elif hunt_hits and puck_carrier_opp != null and puck_carrier_opp.stun_timer <= 0.0 and skater.stamina >= PlayerController.CHECK_COST:
			# Aggressive enforcer skates directly through the puck carrier's body!
			intercept = puck_carrier_opp.global_position + puck_carrier_opp.velocity * 0.14
		else:
			intercept = puck_pos + puck.linear_velocity * (0.18 * skill) + behind_dir * 0.45
		intercept = GameConfig.clamp_point_inside_rink(intercept, 1.55)

		_steer_toward(delta, skater, intercept, puck_pos, base_throttle, all_skaters, dist_to_puck > 8.5, false)
		skater.input_charging = false
		_shot_charge_timer = 0.0

		# Poke check if opponent is carrying right in front (requires POKE_COST stamina!)
		if dist_to_puck < 2.15 and puck.last_touch_team != skater.team and puck.last_touch_team >= 0 and skater.stamina >= PlayerController.POKE_COST:
			_decision_timer += delta
			if _decision_timer > poke_interval:
				_decision_timer = 0.0
				skater.input_poke = true

		skater.input_turbo = false
	else:
		skater.input_turbo = false
		# Support / Defender positioning — Aggressive bots & Defensive slot guardians clear opposing skaters!
		var team_has_puck := puck.last_touch_team == skater.team
		if not team_has_puck and nearest_opp != null and nearest_opp.stun_timer <= 0.0 and _check_cooldown <= 0.0 and skater.stamina >= PlayerController.CHECK_COST:
			var to_opp := nearest_opp.global_position - skater.global_position
			to_opp.y = 0.0
			var opp_dist := to_opp.length()
			var opp_puck_dist := Vector2(nearest_opp.global_position.x - puck_pos.x, nearest_opp.global_position.z - puck_pos.z).length()
			var opp_near_crease := Vector2(nearest_opp.global_position.x, nearest_opp.global_position.z - defend_goal_z).length() < 6.2
			var opp_in_my_zone := (nearest_opp.global_position.z * -attack_sign) > 4.0
			var effective_off_puck_check := own_zone_check_mult * check_freq
			# Only hunt off-puck hits near the play/crease (with occasional spicy hits by Aggressive enforcers!)
			var can_hunt := hunt_hits and opp_dist < 5.2 and (opp_puck_dist < 7.2 or randf() < 0.015)
			var can_guard_zone := opp_in_my_zone and effective_off_puck_check >= 0.55 and opp_dist < (4.2 + maxf(0.0, check_range_bonus)) and (opp_puck_dist < 6.5 or opp_near_crease)
			if (can_hunt or can_guard_zone) and opp_dist > 1.35:
				_steer_toward(delta, skater, nearest_opp.global_position, nearest_opp.global_position, base_throttle)
				if (-skater.global_transform.basis.z).dot(to_opp.normalized()) > 0.76:
					skater.input_dash = true
					_check_cooldown = randf_range(check_cd_min, check_cd_max)
				return

		var support_pos: Vector3
		var dist_to_net_sup := Vector2(attack_goal.x - skater.global_position.x, attack_goal.z - skater.global_position.z).length()
		# Offensive One-Timer: if a fast teammate pass is arriving in the attacking zone, wind up and rip a one-timer!
		var flat_pvel := Vector2(puck.linear_velocity.x, puck.linear_velocity.z)
		var pvel_spd := flat_pvel.length()
		if team_has_puck and puck.last_touch_id != skater.player_id and pvel_spd > 5.2 and dist_to_net_sup < 19.5 and dist_to_puck < 7.8:
			var to_me_2d := Vector2(skater.global_position.x - puck_pos.x, skater.global_position.z - puck_pos.z)
			var incoming_align := (flat_pvel / pvel_spd).dot(to_me_2d.normalized()) if to_me_2d.length() > 0.25 else 1.0
			if incoming_align > 0.65:
				var ot_edge := GameConfig.GOAL_HALF_WIDTH - 0.36
				var ot_x := (-ot_edge if opp_goalie.global_position.x >= 0.0 else ot_edge) if (opp_goalie != null and is_instance_valid(opp_goalie)) else (-ot_edge if skater.global_position.x >= 0.0 else ot_edge)
				var ot_aim := Vector3(ot_x, 0.0, attack_goal_z)
				_steer_toward(delta, skater, puck_pos + puck.linear_velocity * 0.14, ot_aim, 0.72)
				skater.input_aim_high = true
				skater.look_pitch = 0.01
				skater.input_charging = true
				if dist_to_puck < 2.15:
					skater.input_charging = false
					skater.input_release_shot = true
					_shot_charge_timer = 0.0
				return

		if team_has_puck:
			var lane_slot := skater.player_id % 3
			var opp_side := -1.0 if puck_pos.x >= 0.0 else 1.0
			var z_lim := GameConfig.GOAL_LINE_Z - 4.2
			if stay_at_home:
				# Stay-at-home defenseman holds the offensive blue line / high point ready to stop counter-attacks!
				var point_fwd := clampf(puck_pos.z * attack_sign - 12.0, -z_lim, GameConfig.GOAL_LINE_Z * offense_depth)
				support_pos = Vector3(opp_side * 4.5 + puck_pos.x * 0.25, 0.0, point_fwd * attack_sign)
			elif lane_slot == 0:
				# Backdoor / opposite-wing one-timer lane!
				var bd_x := opp_side * GameConfig.RINK_HALF_WIDTH * clampf(support_wing_ratio + 0.08, 0.38, 0.62)
				var bd_z := lerpf(puck_pos.z, attack_goal_z * 0.82, 0.65)
				support_pos = Vector3(bd_x, 0.0, clampf(bd_z, -z_lim, z_lim))
			elif lane_slot == 1:
				# High slot / weak-side circle shooting pocket!
				var hs_x := opp_side * 4.2
				var hs_z := lerpf(puck_pos.z, attack_goal_z * 0.64, 0.55)
				support_pos = Vector3(hs_x, 0.0, clampf(hs_z, -z_lim, z_lim))
			else:
				# Strong-side trailing support / high circle!
				var wing_x := -opp_side * GameConfig.RINK_HALF_WIDTH * support_wing_ratio
				var wing_z := lerpf(puck_pos.z, attack_goal_z * offense_depth, 0.45) - attack_sign * 3.5
				support_pos = Vector3(wing_x, 0.0, clampf(wing_z, -z_lim, z_lim))
		else:
			if cherry_pick and (puck_pos.z * -attack_sign) < 16.0:
				# Sniper lurks near center ice / opponent blue line waiting for a quick stretch pass!
				var lurk_x := -GameConfig.RINK_HALF_WIDTH * 0.40 if puck_pos.x >= 0.0 else GameConfig.RINK_HALF_WIDTH * 0.40
				support_pos = Vector3(lurk_x, 0.0, attack_sign * 5.5)
			else:
				# Guard the defensive slot between puck and own net (Defensive bots sit deepest & tightest to the slot!)
				var slot_x_scale := 0.30 if stay_at_home else (0.55 if shadow_gap > 1.5 else 0.45)
				support_pos = Vector3(puck_pos.x * slot_x_scale, 0.0, lerpf(puck_pos.z, defend_goal_z, defend_bias))

		support_pos = GameConfig.clamp_point_inside_rink(support_pos, 2.2)
		var sup_dist := Vector2(support_pos.x - skater.global_position.x, support_pos.z - skater.global_position.z).length()
		_steer_toward(delta, skater, support_pos, puck_pos, base_throttle * 0.94, all_skaters, sup_dist > 5.8, true)
		skater.input_charging = false
		_shot_charge_timer = 0.0
		# Defensive slot lane-block: crouch stick-on-ice when planted in own slot facing an opposing threat!
		if not team_has_puck and (stay_at_home or defend_bias >= 0.60) and sup_dist < 2.2 and skater.stamina > 0.90:
			var puck_own_dist := absf(puck_pos.z - defend_goal_z)
			if puck_own_dist < 14.5 and puck_pos.y < 0.65 and dist_to_puck < 9.5 and (puck_carrier_opp != null or puck.linear_velocity.length() > 5.5):
				skater.input_crouch = true


func _find_open_teammate(skater: PlayerController, all_skaters: Array, attack_sign: float, urgent: bool, min_gain: float = 3.5) -> PlayerController:
	var best: PlayerController = null
	var best_score := -999.0
	for mate in all_skaters:
		var mate_pc := mate as PlayerController
		if mate_pc == null or mate_pc == skater or not is_instance_valid(mate_pc):
			continue
		if mate_pc.team != skater.team or mate_pc.is_goalie or mate_pc.stun_timer > 0.0 or mate_pc.in_penalty_box:
			continue
		var diff := mate_pc.global_position - skater.global_position
		diff.y = 0.0
		var dist := diff.length()
		if dist < 4.5 or dist > 26.0:
			continue
		# Check if mate is further up-ice or open while we are under pressure / pinned on boards
		var up_ice_gain := (mate_pc.global_position.z - skater.global_position.z) * attack_sign
		if not urgent and up_ice_gain < min_gain:
			continue
		# Check that no opponent is standing directly in the passing lane
		var lane_dir := diff / dist
		var blocked := false
		for opp in all_skaters:
			var opp_pc := opp as PlayerController
			if opp_pc == null or not is_instance_valid(opp_pc) or opp_pc.team == skater.team or opp_pc.is_goalie:
				continue
			var to_opp := opp_pc.global_position - skater.global_position
			to_opp.y = 0.0
			var proj := to_opp.dot(lane_dir)
			if proj > 1.0 and proj < dist - 1.0:
				var perp := (to_opp - lane_dir * proj).length()
				if perp < 1.65:
					blocked = true
					break
		if blocked:
			continue
		var score := up_ice_gain + (5.0 if not mate_pc.is_bot else 0.0) - dist * 0.15
		if score > best_score:
			best_score = score
			best = mate_pc
	return best


func _try_bot_pass_to(delta: float, skater: PlayerController, puck: PuckController, target: PlayerController) -> bool:
	skater.input_charging = false
	skater.input_release_shot = false
	skater.input_turbo = false
	_shot_charge_timer = 0.0
	var puck_pos := puck.global_position if (puck != null and is_instance_valid(puck)) else skater.global_position
	var raw_dist := Vector2(target.global_position.x - puck_pos.x, target.global_position.z - puck_pos.z).length()
	var est_speed := StickController.compute_pass_speed(raw_dist, 0.0)
	var avg_speed := maxf(8.5, est_speed * 0.85)
	var lead_time := clampf(raw_dist / avg_speed, 0.08, 0.85)
	var target_vel_flat := Vector3(target.velocity.x, 0.0, target.velocity.z)
	var lead_pos := GameConfig.clamp_point_inside_rink(target.global_position + target_vel_flat * lead_time, 1.5)
	# Ease off forward stride while squaring up to pass so the bot doesn't skate into its own pass
	_steer_toward(delta, skater, lead_pos, lead_pos, 0.25)
	var to_lead := Vector3(lead_pos.x - skater.global_position.x, 0.0, lead_pos.z - skater.global_position.z)
	if to_lead.length_squared() < 0.01:
		return false
	to_lead = to_lead.normalized()
	if (-skater.global_transform.basis.z).dot(to_lead) > 0.84:
		skater.input_aim_high = false
		if skater.stick != null:
			return skater.stick.execute_pass(skater, puck, lead_pos)
	return false


func _route_around_goal_nets(from_pos: Vector3, target_pos: Vector3) -> Vector3:
	# Prevent skaters from pushing head-on into the back or sides of either goal net
	var net_hw := GameConfig.GOAL_HALF_WIDTH + 1.10
	for gz_sign: float in [-1.0, 1.0]:
		var z_front := gz_sign * (GameConfig.GOAL_LINE_Z - 0.70)
		var z_back := gz_sign * (GameConfig.GOAL_LINE_Z + GameConfig.GOAL_DEPTH + 1.05)
		var z_min := minf(z_front, z_back)
		var z_max := maxf(z_front, z_back)
		# Quick segment-AABB overlap check in XZ
		if maxf(from_pos.x, target_pos.x) < -net_hw or minf(from_pos.x, target_pos.x) > net_hw:
			continue
		if maxf(from_pos.z, target_pos.z) < z_min or minf(from_pos.z, target_pos.z) > z_max:
			continue
		# Check 3 points along segment to see if straight line enters the net box
		var hits_net := false
		for t: float in [0.22, 0.50, 0.78]:
			var sp := from_pos.lerp(target_pos, t)
			if absf(sp.x) < net_hw and sp.z >= z_min and sp.z <= z_max:
				hits_net = true
				break
		if not hits_net:
			continue
		# Curve around the closer post side!
		var side_sign := 1.0 if (from_pos.x + target_pos.x) >= 0.0 else -1.0
		if absf(from_pos.x) > 0.6:
			side_sign = 1.0 if from_pos.x >= 0.0 else -1.0
		var corner_x := side_sign * (GameConfig.GOAL_HALF_WIDTH + 1.85)
		var corner_z := gz_sign * (GameConfig.GOAL_LINE_Z - 1.35) if (from_pos.z * gz_sign > GameConfig.GOAL_LINE_Z - 0.2) else gz_sign * (GameConfig.GOAL_LINE_Z - 1.15)
		return GameConfig.clamp_point_inside_rink(Vector3(corner_x, 0.0, corner_z), 1.75)
	return target_pos


func _steer_toward(
	delta: float,
	skater: PlayerController,
	move_target: Vector3,
	look_target: Vector3,
	throttle: float,
	all_skaters: Array = [],
	face_travel: bool = false,
	precise_stop: bool = false
) -> void:
	var pos := skater.global_position
	var nav_target := move_target if skater.is_goalie else _route_around_goal_nets(pos, move_target)
	var to_move := nav_target - pos
	to_move.y = 0.0
	var dist := to_move.length()
	var true_dist := Vector2(move_target.x - pos.x, move_target.z - pos.z).length()
	var flat_v := Vector3(skater.velocity.x, 0.0, skater.velocity.z)
	var flat_spd := flat_v.length()

	var desired_dir := to_move / dist if dist > 0.05 else Vector3.ZERO

	# 1. Smooth tangential + radial obstacle avoidance (skaters, refs, and faceoff circle during setup)
	if not skater.is_goalie and dist > 0.45:
		var avoid := Vector3.ZERO
		var setup_mode := skater.in_stoppage_setup
		var avoid_r := 2.75 if setup_mode else 2.05
		var avoid_r_sq := avoid_r * avoid_r
		for other in all_skaters:
			var op := other as PlayerController
			if op == null or op == skater or not is_instance_valid(op) or op.in_penalty_box:
				continue
			var away_x := pos.x - op.global_position.x
			var away_z := pos.z - op.global_position.z
			var od_sq := away_x * away_x + away_z * away_z
			if od_sq <= 0.0001 or od_sq >= avoid_r_sq:
				continue
			# Don't shy away from an opponent we're intentionally skating right at in live play
			if not setup_mode and op.team != skater.team:
				var dx_t := op.global_position.x - move_target.x
				var dz_t := op.global_position.z - move_target.z
				if dx_t * dx_t + dz_t * dz_t < 3.24:
					continue
			var od := sqrt(od_sq)
			var strength := clampf((avoid_r - od) / avoid_r, 0.0, 1.0)
			strength = strength * strength
			var away_n := Vector3(away_x / od, 0.0, away_z / od)
			# Tangential pass-around direction (consistent right-hand rule prevents head-on deadlock!)
			var tang := Vector3(-away_n.z, 0.0, away_n.x)
			var tang_dot := tang.dot(desired_dir)
			var tang_sign := (1.0 if tang_dot >= 0.0 else -1.0) if absf(tang_dot) >= 0.22 else _steer_side_pref
			avoid += (away_n * 0.72 + tang * tang_sign * 0.95) * strength * (1.45 if setup_mode else 0.95)

		if setup_mode:
			# Curve politely around referees during stoppage/faceoff setup (cached group lookup!)
			_refs_cache_timer -= delta
			if _refs_cache_timer <= 0.0 or _refs_cache.is_empty():
				var tree := get_tree()
				if tree != null:
					_refs_cache = tree.get_nodes_in_group("referee")
				_refs_cache_timer = 0.5
			for r_node in _refs_cache:
				var r3 := r_node as Node3D
				if r3 == null or not is_instance_valid(r3):
					continue
				var rx := pos.x - r3.global_position.x
				var rz := pos.z - r3.global_position.z
				var rd_sq := rx * rx + rz * rz
				if rd_sq > 0.0001 and rd_sq < 6.0025:
					var rd := sqrt(rd_sq)
					var rs := clampf((2.45 - rd) / 2.45, 0.0, 1.0)
					var rn := Vector3(rx / rd, 0.0, rz / rd)
					var rtang := Vector3(-rn.z, 0.0, rn.x)
					var rsign := 1.0 if rtang.dot(desired_dir) >= 0.0 else -1.0
					avoid += (rn * 0.8 + rtang * rsign * 1.1) * rs * 1.5
			# Non-centermen sweep cleanly around the faceoff dot instead of cutting straight through the centermen!
			var target_dot_d := Vector2(move_target.x - look_target.x, move_target.z - look_target.z).length()
			if target_dot_d > 3.6 and true_dist > 1.8:
				var from_dot := Vector3(pos.x - look_target.x, 0.0, pos.z - look_target.z)
				var dd := from_dot.length()
				if dd > 0.05 and dd < 3.4:
					var dn := from_dot / dd
					var dtang := Vector3(-dn.z, 0.0, dn.x)
					var dsign := 1.0 if dtang.dot(desired_dir) >= 0.0 else -1.0
					var ds := clampf((3.4 - dd) / 3.4, 0.0, 1.0)
					avoid += (dn * 0.75 + dtang * dsign * 0.95) * ds * 1.35

		if avoid.length_squared() > 0.001:
			var avoid_fade := clampf((true_dist - 0.45) / 1.55, 0.15, 1.0) if setup_mode else 1.0
			desired_dir = (desired_dir + avoid * avoid_fade).normalized()

	# 2. Natural skating facing: face travel direction when striding across ice, square up to look_target on arrival!
	var face_vec := Vector3(look_target.x - pos.x, 0.0, look_target.z - pos.z)
	if face_travel and true_dist > 3.2 and (flat_spd > 1.4 or dist > 4.2):
		var travel_dir := desired_dir
		if flat_spd > 1.8:
			travel_dir = desired_dir.lerp(flat_v / flat_spd, 0.45).normalized()
		face_vec = travel_dir
	if face_vec.length_squared() > 0.04:
		var desired_yaw := atan2(-face_vec.x, -face_vec.z)
		var turn_spd := 9.0 if skater.is_goalie else _steer_turn_rate
		if face_travel and true_dist <= 3.2:
			turn_spd = maxf(turn_spd, 6.8) # Crisp square-up as the skater glides onto their faceoff spot
		skater.look_yaw = lerp_angle(skater.look_yaw, desired_yaw, clampf(delta * turn_spd, 0.0, 1.0))

	# 3. Kinematic velocity-aware steering & smooth hockey-stop arrival (eliminates overshoot & robotic oscillation!)
	var fwd := -skater.global_transform.basis.z
	var right := skater.global_transform.basis.x
	var raw_input := Vector2.ZERO

	if precise_stop:
		if true_dist < 0.36 and flat_spd < 0.95:
			raw_input = Vector2.ZERO
		else:
			var max_spd := PlayerController.GOALIE_SPEED if skater.is_goalie else PlayerController.MAX_SKATE_SPEED
			var brake_a := 8.5 if skater.is_goalie else 10.2
			var arrival_spd := minf(max_spd * throttle, sqrt(2.0 * brake_a * maxf(0.0, dist - 0.12)))
			# Slight organic gliding ease near the final meter so bots settle gracefully on their edges
			if dist < 1.15 and not skater.is_goalie:
				arrival_spd *= lerpf(0.55, 1.0, clampf(dist / 1.15, 0.0, 1.0))
			var desired_vel := desired_dir * arrival_spd
			var accel_need := desired_vel - flat_v
			var norm_scale := 3.2 if skater.is_goalie else 4.2
			var cmd_world := accel_need / norm_scale
			if cmd_world.length() > 1.0:
				cmd_world = cmd_world.normalized()
			raw_input = Vector2(cmd_world.dot(right), -cmd_world.dot(fwd))
	else:
		if dist < 0.65:
			if flat_spd > 2.8:
				var rev := -flat_v / flat_spd
				raw_input = Vector2(rev.dot(right), -rev.dot(fwd)) * clampf(flat_spd / 5.5, 0.35, 1.0)
			else:
				raw_input = Vector2.ZERO
		else:
			var max_spd := PlayerController.MAX_SKATE_SPEED
			var desired_vel := desired_dir * (max_spd * throttle)
			# Carve cleanly into turns by gently counteracting sideways drift
			var carve_vec := desired_vel - flat_v * 0.42
			var world_cmd := carve_vec.normalized() * throttle if carve_vec.length() > 0.25 else desired_dir * throttle
			raw_input = Vector2(world_cmd.dot(right), -world_cmd.dot(fwd))

	if raw_input.length() > 1.0:
		raw_input = raw_input.normalized()

	var smooth_rate := 18.0 if skater.is_goalie else (9.5 if precise_stop else 13.0)
	_smoothed_move_input = _smoothed_move_input.lerp(raw_input, clampf(delta * smooth_rate, 0.0, 1.0))
	if _smoothed_move_input.length() < 0.03 and raw_input == Vector2.ZERO:
		_smoothed_move_input = Vector2.ZERO
	skater.input_move = _smoothed_move_input
