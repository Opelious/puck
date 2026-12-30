extends Node
class_name BotAI

var _decision_timer: float = 0.0
var _shot_charge_timer: float = 0.0
var _pass_request_target: CharacterBody3D = null
var _pass_request_timer: float = 0.0


func notify_pass_request(requester: CharacterBody3D) -> void:
	_pass_request_target = requester
	_pass_request_timer = 1.6


func compute_inputs(delta: float, skater: PlayerController, puck: PuckController, all_skaters: Array) -> void:
	if puck == null or skater.controls_locked:
		skater.input_move = Vector2.ZERO
		skater.input_charging = false
		return

	if _pass_request_timer > 0.0:
		_pass_request_timer = maxf(0.0, _pass_request_timer - delta)
		if _pass_request_timer <= 0.0:
			_pass_request_target = null

	var diff_idx: int = int(GameConfig.match_settings.get("bot_difficulty", 1))
	var skill := 0.72 if diff_idx == 0 else (1.0 if diff_idx == 1 else 1.24)

	if skater.is_goalie:
		_run_goalie_ai(delta, skater, puck, skill)
	else:
		_run_skater_ai(delta, skater, puck, all_skaters, skill)


func _run_goalie_ai(delta: float, skater: PlayerController, puck: PuckController, skill: float) -> void:
	var own_goal_z := -GameConfig.GOAL_LINE_Z if skater.team == GameConfig.TEAM_BLUE else GameConfig.GOAL_LINE_Z
	var forward_sign := 1.0 if skater.team == GameConfig.TEAM_BLUE else -1.0

	# Track puck laterally across the crease, stepping slightly forward to cut angles!
	var pred_puck := puck.global_position + puck.linear_velocity * (0.18 * skill)
	var target_x := clampf(pred_puck.x * 0.78, -GameConfig.GOAL_HALF_WIDTH + 0.32, GameConfig.GOAL_HALF_WIDTH - 0.32)
	var puck_dist_to_goal := absf(puck.global_position.z - own_goal_z)
	var depth_out := lerpf(0.85, 1.85, clampf(puck_dist_to_goal / 14.0, 0.0, 1.0))
	var target_pos := Vector3(target_x, 0.0, own_goal_z + forward_sign * depth_out)

	_steer_toward(delta, skater, target_pos, puck.global_position, 1.0)
	skater.input_stick_offset = Vector2(clampf((puck.global_position.x - skater.global_position.x) * 0.4, -0.5, 0.5), 0.1)

	# Clear loose puck out of the crease!
	var dist_puck := Vector2(puck.global_position.x - skater.global_position.x, puck.global_position.z - skater.global_position.z).length()
	if dist_puck < 1.55 and puck_dist_to_goal < 4.5:
		skater.blade_loft = 0.25
		skater.input_charging = false
		skater.input_release_shot = true
	else:
		skater.input_charging = false
		skater.input_release_shot = false


func _run_skater_ai(delta: float, skater: PlayerController, puck: PuckController, all_skaters: Array, skill: float) -> void:
	var attack_goal_z := GameConfig.GOAL_LINE_Z if skater.team == GameConfig.TEAM_BLUE else -GameConfig.GOAL_LINE_Z
	var defend_goal_z := -attack_goal_z
	var attack_goal := Vector3(0.0, 0.0, attack_goal_z)

	var puck_pos := puck.global_position
	var dist_to_puck := Vector2(puck_pos.x - skater.global_position.x, puck_pos.z - skater.global_position.z).length()

	# Am I the closest non-goalie on my team to the puck?
	var am_closest := true
	for other in all_skaters:
		if other == skater or not is_instance_valid(other):
			continue
		if other.team == skater.team and not other.is_goalie:
			var od := Vector2(puck_pos.x - other.global_position.x, puck_pos.z - other.global_position.z).length()
			if od + 1.2 < dist_to_puck:
				am_closest = false
				break

	var has_puck := dist_to_puck < 1.45 and puck.last_touch_id == skater.player_id

	if has_puck:
		# Check if a human teammate called for a pass!
		if _pass_request_target != null and is_instance_valid(_pass_request_target) and _pass_request_target.team == skater.team:
			var lead_pos := _pass_request_target.global_position + _pass_request_target.velocity * 0.35
			_steer_toward(delta, skater, lead_pos, lead_pos, 0.9)
			skater.blade_loft = 0.14
			skater.input_charging = false
			skater.input_release_shot = true
			_pass_request_target = null
			return

		# Drive toward opponent's net & aim for open corner!
		var corner_x := -1.15 if skater.global_position.x >= 0.0 else 1.15
		var aim_target := Vector3(corner_x, 0.0, attack_goal_z)
		_steer_toward(delta, skater, aim_target, aim_target, 1.0)
		skater.input_stick_offset = Vector2(0.32 if corner_x > 0.0 else -0.32, 0.12)

		var dist_to_net := Vector2(attack_goal.x - skater.global_position.x, attack_goal.z - skater.global_position.z).length()
		var facing_net := (-skater.global_transform.basis.z).dot((aim_target - skater.global_position).normalized()) > 0.78

		if dist_to_net < (13.5 * skill) and facing_net:
			skater.blade_loft = randf_range(0.18, 0.58)
			_shot_charge_timer += delta
			skater.input_charging = true
			if _shot_charge_timer >= randf_range(0.22, 0.45):
				skater.input_charging = false
				skater.input_release_shot = true
				_shot_charge_timer = 0.0
		else:
			skater.input_charging = false
			_shot_charge_timer = 0.0
	elif am_closest:
		# Chase intercept point slightly behind puck relative to attack goal so we approach on-side!
		var from_goal := (puck_pos - attack_goal)
		from_goal.y = 0.0
		var behind_dir := from_goal.normalized() if from_goal.length() > 0.5 else Vector3(0.0, 0.0, -signf(attack_goal_z))
		var intercept := puck_pos + puck.linear_velocity * (0.22 * skill) + behind_dir * 0.55
		intercept.x = clampf(intercept.x, -GameConfig.RINK_HALF_WIDTH + 1.2, GameConfig.RINK_HALF_WIDTH - 1.2)
		intercept.z = clampf(intercept.z, -GameConfig.RINK_HALF_LENGTH + 1.5, GameConfig.RINK_HALF_LENGTH - 1.5)

		_steer_toward(delta, skater, intercept, puck_pos, 1.0)
		skater.input_charging = false
		_shot_charge_timer = 0.0

		# Occasional poke check if opponent is carrying right in front!
		if dist_to_puck < 2.0 and puck.last_touch_team != skater.team and puck.last_touch_team >= 0:
			_decision_timer += delta
			if _decision_timer > 0.55:
				_decision_timer = 0.0
				skater.input_poke = true
		# Dash to win loose puck races on higher difficulty
		if dist_to_puck > 5.5 and dist_to_puck < 13.0 and skater.stamina >= 1.8 and skill >= 1.0:
			skater.input_dash = true
	else:
		# Support / Defender positioning!
		var team_has_puck := puck.last_touch_team == skater.team
		var support_pos: Vector3
		if team_has_puck:
			# Get open on the opposite wing for a juicy one-timer!
			var wing_x := -5.2 if puck_pos.x >= 0.0 else 5.2
			var wing_z := lerpf(puck_pos.z, attack_goal_z * 0.65, 0.5)
			support_pos = Vector3(wing_x, 0.0, clampf(wing_z, -16.0, 16.0))
		else:
			# Guard the defensive slot between puck and own net
			support_pos = Vector3(puck_pos.x * 0.45, 0.0, lerpf(puck_pos.z, defend_goal_z, 0.55))

		_steer_toward(delta, skater, support_pos, puck_pos, 0.88)
		skater.input_charging = false
		_shot_charge_timer = 0.0


func _steer_toward(delta: float, skater: PlayerController, move_target: Vector3, look_target: Vector3, throttle: float) -> void:
	var to_look := look_target - skater.global_position
	to_look.y = 0.0
	if to_look.length() > 0.2:
		var desired_yaw := atan2(-to_look.x, -to_look.z)
		skater.look_yaw = lerp_angle(skater.look_yaw, desired_yaw, clampf(delta * 8.5, 0.0, 1.0))

	var to_move := move_target - skater.global_position
	to_move.y = 0.0
	if to_move.length() < 0.65:
		skater.input_move = Vector2.ZERO
		skater.input_brake = skater.velocity.length() > 3.0
		return

	skater.input_brake = false
	var world_dir := to_move.normalized() * throttle
	var fwd := -skater.global_transform.basis.z
	var right := skater.global_transform.basis.x
	skater.input_move = Vector2(world_dir.dot(right), -world_dir.dot(fwd))
	if skater.input_move.length() > 1.0:
		skater.input_move = skater.input_move.normalized()
