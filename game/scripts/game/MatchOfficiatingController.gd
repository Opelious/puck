class_name MatchOfficiatingController
extends RefCounted

# Infractions, AI ref sightlines, penalty box management, manual penalty wheel, collusion/fairness, and 1-ref/2-ref authority.

var mc


func _init(controller) -> void:
	mc = controller


func on_infraction_committed(infraction_type: String, offender: Node, victim: Node, world_pos: Vector3) -> void:
	if not mc.penalties_enabled or mc.is_free_skate or mc.phase != mc.Phase.PLAYING:
		return
	var off_pc := offender as PlayerController
	if off_pc == null or not is_instance_valid(off_pc) or off_pc.is_goalie or off_pc.in_penalty_box:
		return

	if mc.is_ref_mode and mc.referee != null and is_instance_valid(mc.referee):
		# Record ground-truth infraction in hidden buffer (invisible to HUD!) so manual wheel calls can be judged valid vs incorrect!
		mc._recent_unseen_infractions.append({
			"type": infraction_type,
			"offender": off_pc,
			"timer": 9.0,
		})
		if mc._recent_unseen_infractions.size() > 16:
			mc._recent_unseen_infractions.pop_front()

		# Checking the ref while Rules are ON grants a diminishing burst of Authority (collusion-tracked!)
		if infraction_type == "ABUSE OF OFFICIAL":
			grant_ref_checked_authority_burst(off_pc)

		# Refs can ONLY confirm-call plays they CLEARLY see with a steady view (no shaking the camera or behind-the-back calls)!
		var sight_range := lerpf(21.0, 30.0, mc.ref_manual_meter)
		var sight_dot := lerpf(0.68, 0.56, mc.ref_manual_meter)
		var clearly_seen := bool(mc.referee.call("can_clearly_see_position", world_pos, sight_range, sight_dot))
		if not clearly_seen:
			if bool(mc.referee.call("is_view_shaking")):
				mc._show_callout("VIEW SHAKING — HOLD STEADY TO READ PLAYS!", Color(1.0, 0.64, 0.28))
			# In 2-Ref mode with an AI partner ref: partner uses realistic sightline, occlusion & imperfect read!
			if mc.is_two_ref_mode and mc.partner_referee != null and is_instance_valid(mc.partner_referee) and not bool(mc.partner_referee.get("is_player_controlled")):
				var p_idx: int = 1 - mc.local_ref_idx
				if mc._ai_partner_call_cd <= 0.0 and can_ref_initiate_call(p_idx):
					var p_clarity := evaluate_ai_ref_sightline(mc.partner_referee, world_pos, off_pc, victim)
					if p_clarity >= 0.34:
						var p_base := get_ai_ref_base_call_chance(infraction_type) * p_clarity * 0.82
						if mc._ai_ref_recent_call_cd > 0.0 and (infraction_type == "INTERFERENCE" or infraction_type == "BOARDING"):
							p_base *= 0.55
						if randf() <= mc.compute_ai_ref_call_chance(p_base, off_pc.team):
							if claim_ref_call(p_idx, "penalty", 2.5):
								mc._ai_partner_call_cd = 9.0
								mc._ai_ref_recent_call_cd = 12.0
								if call_penalty(infraction_type, off_pc, false, false):
									record_ref_unit_good_call(p_idx, 0.24)
									mc._show_callout("PARTNER REF CALLED %s ON %s!" % [infraction_type, off_pc.display_name.to_upper()], Color(0.36, 0.94, 1.0))
			return

		var win_dur := lerpf(2.8, 4.2, mc.ref_manual_meter)
		var ref_kd := maxf(float(mc.referee.get("stun_timer")), float(mc.referee.get("knockdown_timer")))
		var is_kd := ref_kd > 0.05 or int(mc.referee.get("over_boards_phase")) > 0
		mc._seen_infraction_kd_extended = is_kd
		if is_kd:
			# Ref saw the infraction while knocked down -> generous extra grace time to get up & make the call!
			win_dur += maxf(ref_kd, 1.2) + 2.0
		mc._seen_infraction = {
			"type": infraction_type,
			"offender": off_pc,
			"victim_name": str(victim.get("display_name")) if victim != null else "",
			"timer": win_dur,
			"max_timer": win_dur,
			"clean_seen": true,
			"kd_grace": is_kd,
			"boosted": false,
		}
		SoundSynth.play_sfx("countdown", -4.0, 1.38)
		return

	# AI Referee mode: realistic human-like sightline, traffic occlusion, off-puck attention & imperfect precision!
	if not NetworkManager.is_host:
		return
	var best_clarity := 0.0
	var spotting_ref: Node3D = null
	for r_node in mc.referees:
		if r_node == null or not is_instance_valid(r_node) or bool(r_node.get("is_player_controlled")):
			continue
		var c := evaluate_ai_ref_sightline(r_node, world_pos, off_pc, victim)
		if c > best_clarity:
			best_clarity = c
			spotting_ref = r_node
	# If neither AI ref actually had a usable sightline (screened by traffic, behind their back, or too far), they miss it!
	if spotting_ref == null or best_clarity < 0.26:
		return

	var base_chance := get_ai_ref_base_call_chance(infraction_type) * best_clarity
	if mc._ai_ref_recent_call_cd > 0.0 and (infraction_type == "INTERFERENCE" or infraction_type == "BOARDING"):
		base_chance *= 0.55
	var call_chance: float = mc.compute_ai_ref_call_chance(base_chance, off_pc.team)
	var roll := randf()
	if roll <= call_chance:
		mc._ai_ref_recent_call_cd = 12.0
		var favored := int(mc.active_ref_profile.get("favored_team", -1))
		if favored >= 0 and off_pc.team != favored and randf() < 0.45:
			SoundSynth.play_sfx("crowd_boo" if off_pc.team == GameConfig.TEAM_BLUE else "crowd_cheer", -5.0, randf_range(0.95, 1.06))
		call_penalty(infraction_type, off_pc, false)
	elif roll <= call_chance + 0.16 and best_clarity >= 0.48 and (infraction_type == "INTERFERENCE" or infraction_type == "BOARDING"):
		# Borderline play seen by AI ref -> wave play ON with a live caution instead of stopping play!
		off_pc.apply_live_warning(infraction_type, 6.0)
		spotting_ref.call("trigger_live_warning", off_pc.global_position)
	elif base_chance >= 0.65:
		# Swallowed the whistle! (Passive / biased ref lets a clear hit go!)
		var favored := int(mc.active_ref_profile.get("favored_team", -1))
		if favored == off_pc.team and mc.active_ref_behavior != "balanced":
			SoundSynth.play_sfx("crowd_boo" if off_pc.team == GameConfig.TEAM_CORAL else "crowd_cheer", -5.5, 1.0)


func get_ai_ref_base_call_chance(infraction_type: String) -> float:
	match infraction_type:
		"ABUSE OF OFFICIAL":
			return 0.90
		"GOALIE INTERFERENCE":
			return 0.78
		"TRIPPING":
			return 0.72
		"BOARDING":
			return 0.62
		"INTERFERENCE":
			return 0.42
		_:
			return 0.55


func evaluate_ai_ref_sightline(ref_node: Node3D, world_pos: Vector3, offender: Node, victim: Node) -> float:
	if ref_node == null or not is_instance_valid(ref_node):
		return 0.0
	if float(ref_node.get("stun_timer")) > 0.0 or float(ref_node.get("knockdown_timer")) > 0.0 or int(ref_node.get("over_boards_phase")) > 0:
		return 0.0
	var r_state := int(ref_node.get("state"))
	if r_state == RefereeController.RefState.WHISTLE or r_state == RefereeController.RefState.GOAL_SIGNAL:
		return 0.0

	var eye := ref_node.global_position + Vector3(0.0, 1.54, 0.0)
	var to_p := world_pos - eye
	var dist := to_p.length()
	if dist > 26.5:
		return 0.0
	if dist < 0.05:
		return 0.95

	# Facing cone check (AI ref can miss plays outside their field of view / behind their back!)
	var fwd: Vector3 = ref_node.call("get_look_forward").normalized()
	var dot_val := fwd.dot(to_p / dist)
	if dot_val < 0.36:
		return 0.0

	var dist_clarity := 1.0 if dist <= 13.5 else lerpf(1.0, 0.34, clampf((dist - 13.5) / 13.0, 0.0, 1.0))
	var fov_clarity := lerpf(0.28, 1.0, clampf((dot_val - 0.36) / 0.42, 0.0, 1.0))
	var clarity := dist_clarity * fov_clarity

	# Traffic screening: skaters standing between the AI ref and the foul partially or fully obstruct their view!
	var seg_2d := Vector2(world_pos.x - eye.x, world_pos.z - eye.z)
	var seg_len := seg_2d.length()
	if seg_len > 1.2:
		var seg_dir := seg_2d / seg_len
		for s in mc._skaters_cache:
			if s == null or s == offender or s == victim or not is_instance_valid(s):
				continue
			if bool(s.get("in_penalty_box")):
				continue
			var sp := (s as Node3D).global_position
			var rel := Vector2(sp.x - eye.x, sp.z - eye.z)
			var proj := rel.dot(seg_dir)
			if proj > 0.9 and proj < seg_len - 0.9:
				var perp := (rel - seg_dir * proj).length()
				if perp < 1.05:
					clarity -= 0.28

	# Harder to read subtle fouls while sprinting hard or when the foul happens far off the puck!
	if ref_node is CharacterBody3D:
		var rspd := Vector2((ref_node as CharacterBody3D).velocity.x, (ref_node as CharacterBody3D).velocity.z).length()
		if rspd > 6.5:
			clarity *= 0.85
	if mc.puck != null and is_instance_valid(mc.puck) and not mc.puck.held_for_faceoff:
		var off_puck_d := Vector2(world_pos.x - mc.puck.global_position.x, world_pos.z - mc.puck.global_position.z).length()
		if off_puck_d > 8.5:
			clarity *= 0.52

	return clampf(clarity, 0.0, 1.0)


func on_goalie_puck_covered(goalie: PlayerController, world_pos: Vector3) -> void:
	if mc.phase != mc.Phase.PLAYING or mc.puck == null or not is_instance_valid(mc.puck):
		return
	var g_fwd := Vector3(-sin(goalie.look_yaw), 0.0, -cos(goalie.look_yaw)).normalized()
	if not mc.ref_enabled:
		# Without a Referee to blow a stoppage whistle, goalie quickly traps & clears the puck to the corner!
		var side_sign := 1.0 if goalie.global_position.x >= 0.0 else -1.0
		var clear_dir := (g_fwd * 0.55 + Vector3(side_sign * 0.85, 0.0, 0.0)).normalized()
		mc.puck.apply_hockey_hit(clear_dir * 12.5 + Vector3(0.0, 0.6, 0.0), 0.0, goalie.player_id, goalie.display_name, goalie.team, false)
		SoundSynth.play_sfx_3d("pad_save", world_pos, 0.0, 1.0, 32.0, 6.5)
		mc._show_callout("GOALIE TRAP & CLEAR!", Color(0.32, 0.94, 1.0))
		return

	# Freeze the puck under the goalie's glove!
	mc.puck.hold_for_faceoff(goalie.global_position + g_fwd * 0.65 + Vector3(0.0, 0.14, 0.0))
	SoundSynth.play_sfx_3d("pad_save", world_pos, 0.5, 0.92, 34.0, 7.0)
	if mc.is_ref_mode:
		if not mc._ref_stoppage_pending:
			mc._ref_stoppage_pending = true
			mc._ref_stoppage_reason = "PUCK COVERED BY %s!" % goalie.display_name.to_upper()
			mc._ref_stoppage_pos = world_pos
			mc._ref_stoppage_timer = mc.REF_STOPPAGE_DEADLINE
			SoundSynth.play_sfx("countdown", -4.0, 1.25)
	else:
		mc._trigger_stoppage("PUCK COVERED BY %s!" % goalie.display_name.to_upper(), world_pos)


func call_penalty(infraction_type: String, offender: PlayerController, is_manual: bool = false, is_auto_missed: bool = false, keep_current_faceoff: bool = false) -> bool:
	if offender == null or not is_instance_valid(offender) or offender.is_goalie or offender.in_penalty_box or offender.penalty_state == 1:
		return false
	if not mc.penalties_enabled:
		return false

	mc.penalty_box_timers[offender.player_id] = {
		"timer": mc.PENALTY_DURATION,
		"team": offender.team,
		"reason": infraction_type,
		"name": offender.display_name,
	}
	# Taking a penalty immediately cools down that team's sustained pressure!
	mc.add_team_pressure(offender.team, -0.25)
	if not mc.is_free_skate:
		mc._inc_player_stat(offender, "pim", 2)
	# Don't make the offender disappear right away! Flag them overhead and let bots angrily skate to the penalty box!
	var z_box := -3.2 if offender.team == GameConfig.TEAM_BLUE else 3.2
	offender.start_penalty_skate(infraction_type, z_box, mc.PENALTY_DURATION)
	mc._seen_infraction.clear()

	var spot_info := GameConfig.get_nearest_faceoff_spot(offender.global_position)
	var spot_pos: Vector3 = spot_info["pos"]
	var spot_lbl: String = str(spot_info["name"])
	mc._stuck_net_timer = 0.0
	mc._ref_stoppage_pending = false
	if keep_current_faceoff and mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.LINEUP_WAIT:
		# Ref is already standing at the faceoff circle holding the puck — blow whistle, signal penalty, and stay at dot!
		if mc.referee != null and is_instance_valid(mc.referee):
			mc.referee.trigger_whistle(offender.global_position, infraction_type, true)
			mc.referee.set("state", mc.referee.RefState.FACEOFF_PREP)
			mc.referee.set("carrying_puck", true)
		mc._faceoff_delay_active = false
		mc._faceoff_delay_timer = 0.0
		mc._stoppage_lineup_timer = 1.6
		mc._assign_dynamic_faceoff_slots(mc._stoppage_chosen_spot)
	elif mc.referee != null and is_instance_valid(mc.referee):
		mc.referee.trigger_whistle(offender.global_position, infraction_type, true)
		mc._enter_live_stoppage_setup(infraction_type, mc.puck.global_position if mc.puck != null else offender.global_position, spot_pos, spot_lbl)
	else:
		mc._pending_faceoff_spot = spot_pos
		mc._pending_faceoff_label = spot_lbl
		mc.phase = mc.Phase.STOPPAGE
		mc.stoppage_stage = mc.StoppageStage.NONE
		mc._phase_timer = 3.25
		SoundSynth.play_sfx("whistle", -0.5, 1.0)
	if mc.hud != null:
		var pen_tag := "AUTO PENALTY • %s" % infraction_type if is_auto_missed else ("MANUAL PENALTY • %s" % infraction_type if is_manual else "PENALTY • %s" % infraction_type)
		mc.hud.add_kill_feed_entry("REFEREE", GameConfig.TEAM_REFEREE, offender.display_name, offender.team, pen_tag)
	mc._broadcast_event("stoppage", {"reason": "%s — %s" % [infraction_type, offender.display_name.to_upper()], "label": spot_lbl, "pen": true})
	return true


func place_in_penalty_box(skater: PlayerController) -> void:
	var z_box := -3.2 if skater.team == GameConfig.TEAM_BLUE else 3.2
	if mc.penalty_box_timers.has(skater.player_id):
		skater.penalty_reason = str(mc.penalty_box_timers[skater.player_id].get("reason", "PENALTY"))
		skater.penalty_time_left = float(mc.penalty_box_timers[skater.player_id].get("timer", mc.PENALTY_DURATION))
	skater.enter_penalty_box_smooth(z_box, true)


func release_from_penalty_box(pid: int, power_play_goal: bool = false) -> void:
	if not mc.penalty_box_timers.has(pid):
		return
	var info: Dictionary = mc.penalty_box_timers[pid]
	mc.penalty_box_timers.erase(pid)
	if mc.skaters.has(pid):
		var s: PlayerController = mc.skaters[pid]
		if is_instance_valid(s):
			s.start_penalty_box_exit()
	if mc.hud != null:
		var pname := str(info.get("name", "Skater"))
		var pteam := int(info.get("team", GameConfig.TEAM_BLUE))
		if power_play_goal:
			mc.hud.add_kill_feed_entry(pname, pteam, "", GameConfig.TEAM_SPECTATOR, "PP RELEASED")
		else:
			mc.hud.add_kill_feed_entry(pname, pteam, "", GameConfig.TEAM_SPECTATOR, "PENALTY OVER")


func step_penalties(delta: float) -> void:
	if mc.penalty_box_timers.is_empty():
		return
	var expired: Array[int] = []
	for pid in mc.penalty_box_timers.keys():
		var info: Dictionary = mc.penalty_box_timers[pid]
		var rem := float(info["timer"]) - delta
		info["timer"] = rem
		if mc.skaters.has(pid) and is_instance_valid(mc.skaters[pid]):
			(mc.skaters[pid] as PlayerController).penalty_time_left = maxf(0.0, rem)
		if rem <= 0.0:
			expired.append(int(pid))
	for pid in expired:
		release_from_penalty_box(pid, false)


func on_referee_hit_by_puck(impact_speed: float, _world_pos: Vector3) -> void:
	if not mc.is_ref_mode or mc.phase != mc.Phase.PLAYING:
		return
	if mc.referee != null and is_instance_valid(mc.referee) and mc.referee.has_method("is_faceoff_protected") and bool(mc.referee.call("is_faceoff_protected")):
		return
	var loss := clampf(0.10 + impact_speed * 0.006, 0.10, 0.22)
	mc.ref_manual_meter = maxf(0.0, mc.ref_manual_meter - loss)
	sync_local_meter_to_ref_state()
	notify_ref_authority_delta(-loss)
	mc.ref_stats["puck_hits"] = int(mc.ref_stats.get("puck_hits", 0)) + 1
	SoundSynth.play_sfx("crowd_boo", -4.5, 1.02)
	GameConfig.rumble(0.32, 0.28, 0.16)
	mc._show_callout("HIT BY PUCK! STAY OUT OF PLAY!", Color(1.0, 0.36, 0.26))


func grant_ref_checked_authority_burst(offender: PlayerController) -> float:
	if offender == null or not is_instance_valid(offender) or not mc.penalties_enabled or mc.ref_authority_revoked:
		return 0.0
	var tid := offender.team
	var info: Dictionary = mc._ref_check_team_hits.get(tid, {"count": 0, "timer": 0.0})
	var hits := int(info.get("count", 0))
	# Diminishing returns per team over 25s so nobody can farm authority by repeatedly hitting the ref!
	var base_burst := 0.28 if hits == 0 else (0.10 if hits == 1 else 0.0)
	mc._ref_check_team_hits[tid] = {"count": hits + 1, "timer": 25.0}
	if base_burst <= 0.001:
		mc._show_callout("CHECKED BY %s!" % offender.display_name.to_upper(), Color(1.0, 0.56, 0.30))
		return 0.0
	var gained := add_ref_authority(base_burst, false)
	if gained > 0.001:
		if mc._ref_check_burst_team != tid:
			mc._ref_check_burst_amount = gained
		else:
			mc._ref_check_burst_amount = minf(1.0, mc._ref_check_burst_amount + gained)
		mc._ref_check_burst_team = tid
		mc._ref_check_burst_timer = 20.0
		mc._show_callout("REF CHECKED BY %s!" % offender.display_name.to_upper(), Color(1.0, 0.78, 0.24))
	return gained


func is_penalty_collusion_suspect(target_team: int) -> bool:
	return mc._ref_check_burst_timer > 0.0 and mc._ref_check_burst_amount > 0.01 and mc._ref_check_burst_team >= 0 and target_team != mc._ref_check_burst_team


func register_ref_clean_control_call() -> void:
	if not mc.ref_collusion_stunted or mc.ref_authority_revoked:
		return
	mc.ref_collusion_recover_calls = maxi(0, mc.ref_collusion_recover_calls - 1)
	if mc.ref_collusion_recover_calls <= 0:
		mc.ref_collusion_stunted = false
		notify_ref_authority_delta(0.15)
		mc._show_callout("CONTROL REGAINED!", Color(0.28, 0.96, 0.72))


func handle_ref_collusion_check(target: PlayerController) -> bool:
	# Always allows the call (no hard block!), but applies escalating collusion consequences:
	# Strike 1 -> Authority growth stunted until the ref regains control with 3 clean calls!
	# Strike 2 -> Ref loses ALL authority permanently and cannot gain it back (zero teeth remaining)!
	if target == null or not is_instance_valid(target):
		return false
	if mc._ref_check_burst_timer <= 0.0 or mc._ref_check_burst_amount <= 0.01 or mc._ref_check_burst_team < 0:
		return true
	if target.team == mc._ref_check_burst_team:
		# Legitimate call against the team that checked the ref -> clear tracking cleanly!
		mc._ref_check_burst_amount = 0.0
		mc._ref_check_burst_timer = 0.0
		mc._ref_check_burst_team = -1
		return true

	# Collusion detected: Team A hit the ref for an authority burst -> ref penalized Team B!
	mc._ref_check_burst_amount = 0.0
	mc._ref_check_burst_timer = 0.0
	mc._ref_check_burst_team = -1
	mc.ref_collusion_strikes += 1
	mc.ref_stats["collusion_strikes"] = mc.ref_collusion_strikes
	SoundSynth.play_sfx("crowd_boo", -2.0, 0.94)
	if mc.ref_collusion_strikes == 1:
		mc.ref_collusion_stunted = true
		mc.ref_collusion_recover_calls = 3
		notify_ref_authority_delta(-0.18)
		mc._show_callout("SUSPICIOUS CALL — 3 CLEAN CALLS TO REGAIN CONTROL!", Color(1.0, 0.56, 0.24))
	else:
		mc.ref_authority_revoked = true
		mc.ref_collusion_stunted = false
		mc.ref_collusion_recover_calls = 0
		mc.ref_manual_meter = 0.0
		notify_ref_authority_delta(-0.50)
		SoundSynth.play_sfx("bonk", -1.5, 0.68)
		mc._show_callout("COLLUSION EXPOSED! CREDIBILITY REVOKED!", Color(1.0, 0.24, 0.24))
		if mc.hud != null:
			mc.hud.add_kill_feed_entry("REFEREE", GameConfig.TEAM_REFEREE, "REPEAT COLLUSION", GameConfig.TEAM_CORAL, "CREDIBILITY LOST")
	return true


func get_manual_penalty_cost(idx: int) -> float:
	if idx < 0 or idx >= mc.MANUAL_PENALTY_COSTS.size():
		return 0.75
	return float(mc.MANUAL_PENALTY_COSTS[idx])


func consume_matching_ground_truth_infraction(target: PlayerController, pen_type: String) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	# Check currently seen infraction first
	if not mc._seen_infraction.is_empty():
		var s_off := mc._seen_infraction.get("offender", null) as PlayerController
		var s_type := str(mc._seen_infraction.get("type", ""))
		if s_off == target and (s_type == pen_type or pen_type == "REF'S DISCRETION"):
			mc._seen_infraction.clear()
			return true
	# Check hidden recent real infractions buffer (catches unseen plays like getting knocked through the glass from behind!)
	for i in range(mc._recent_unseen_infractions.size() - 1, -1, -1):
		var rec: Dictionary = mc._recent_unseen_infractions[i]
		var r_off := rec.get("offender", null) as PlayerController
		var r_type := str(rec.get("type", ""))
		if r_off == target and (r_type == pen_type or pen_type == "REF'S DISCRETION"):
			mc._recent_unseen_infractions.remove_at(i)
			return true
	return false


func open_manual_penalty_wheel(target: PlayerController, click_mode: bool = false) -> bool:
	var phase_ok: bool = (mc.phase == mc.Phase.PLAYING) or (mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.MANUAL_CALL_SELECT)
	if not mc.is_ref_mode or not mc.penalties_enabled or not phase_ok:
		return false
	if not can_ref_initiate_call(mc.local_ref_idx):
		mc._show_callout("PARTNER REF MAKING CALL — STAND BY (NO INTERFERENCE)!", Color(1.0, 0.72, 0.24))
		return false
	if mc.ref_manual_meter < mc.MANUAL_PENALTY_MIN_COST - 0.005:
		mc._show_callout("NEED AT LEAST %d%% AUTHORITY TO OPEN PENALTY WHEEL!" % int(round(mc.MANUAL_PENALTY_MIN_COST * 100.0)), Color(1.0, 0.55, 0.30))
		return false
	if target == null or not is_instance_valid(target) or target.is_goalie or target.in_penalty_box:
		mc._show_callout("AIM AT A SKATER TO OPEN THE PENALTY WHEEL!", Color(1.0, 0.84, 0.28))
		return false
	claim_ref_call(mc.local_ref_idx, "penalty_wheel", 3.5)
	mc._penalty_wheel_open = true
	mc._penalty_wheel_click_mode = click_mode
	mc._penalty_wheel_target = target
	mc._penalty_wheel_vec = Vector2.ZERO
	mc._penalty_wheel_idx = -1
	SoundSynth.play_sfx("ui_pop", -4.0, 1.15)
	if mc.hud != null:
		var t_tag := "%s (%s)" % [target.display_name, GameConfig.get_team_name(target.team)]
		mc.hud.set_penalty_wheel_ui(true, -1, t_tag, Vector2.ZERO, mc.ref_manual_meter)
	return true


func update_penalty_wheel_selection(delta_vec: Vector2) -> int:
	if not mc._penalty_wheel_open:
		return -1
	mc._penalty_wheel_vec += delta_vec * 0.85
	if mc._penalty_wheel_vec.length() > 115.0:
		mc._penalty_wheel_vec = mc._penalty_wheel_vec.normalized() * 115.0
	var prev: int = mc._penalty_wheel_idx
	if mc._penalty_wheel_vec.length() < 22.0:
		mc._penalty_wheel_idx = -1
	else:
		# 6 wedges starting at top (-PI/2), clockwise!
		var ang := atan2(mc._penalty_wheel_vec.y, mc._penalty_wheel_vec.x) + PI * 0.5 + (PI / 6.0)
		while ang < 0.0:
			ang += TAU
		mc._penalty_wheel_idx = int(floor(fmod(ang, TAU) / (TAU / 6.0))) % 6
	if mc._penalty_wheel_idx != prev and mc._penalty_wheel_idx >= 0:
		SoundSynth.play_sfx("ui_pop", -7.0, 1.05 + float(mc._penalty_wheel_idx) * 0.04)
	if mc.hud != null and mc._penalty_wheel_target != null and is_instance_valid(mc._penalty_wheel_target):
		var t_tag := "%s (%s)" % [mc._penalty_wheel_target.display_name, GameConfig.get_team_name(mc._penalty_wheel_target.team)]
		mc.hud.set_penalty_wheel_ui(true, mc._penalty_wheel_idx, t_tag, mc._penalty_wheel_vec, mc.ref_manual_meter)
	return mc._penalty_wheel_idx


func select_penalty_wheel_index(idx: int) -> int:
	if not mc._penalty_wheel_open:
		return -1
	var clamped := clampi(idx, 0, 5)
	var ang := -PI * 0.5 + float(clamped) * (TAU / 6.0)
	mc._penalty_wheel_vec = Vector2(cos(ang), sin(ang)) * 75.0
	mc._penalty_wheel_idx = clamped
	SoundSynth.play_sfx("ui_pop", -7.0, 1.05 + float(clamped) * 0.04)
	if mc.hud != null and mc._penalty_wheel_target != null and is_instance_valid(mc._penalty_wheel_target):
		var t_tag := "%s (%s)" % [mc._penalty_wheel_target.display_name, GameConfig.get_team_name(mc._penalty_wheel_target.team)]
		mc.hud.set_penalty_wheel_ui(true, mc._penalty_wheel_idx, t_tag, mc._penalty_wheel_vec, mc.ref_manual_meter)
	return mc._penalty_wheel_idx


func close_manual_penalty_wheel() -> void:
	var was_open: bool = mc._penalty_wheel_open
	mc._penalty_wheel_open = false
	mc._penalty_wheel_click_mode = false
	mc._penalty_wheel_target = null
	mc._penalty_wheel_vec = Vector2.ZERO
	mc._penalty_wheel_idx = -1
	if was_open and not (mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.MANUAL_CALL_SELECT):
		release_ref_call(mc.local_ref_idx)
	if mc.hud != null:
		mc.hud.set_penalty_wheel_ui(false)


func confirm_manual_penalty_wheel() -> bool:
	if not mc._penalty_wheel_open:
		return false
	var target: PlayerController = mc._penalty_wheel_target
	var idx: int = mc._penalty_wheel_idx
	close_manual_penalty_wheel()
	if idx < 0 or target == null or not is_instance_valid(target) or target.in_penalty_box:
		return false
	var pen_type := str(mc.MANUAL_PENALTY_IDS[idx % mc.MANUAL_PENALTY_IDS.size()])
	var pen_cost := get_manual_penalty_cost(idx)
	if mc.ref_manual_meter < pen_cost - 0.005:
		mc._show_callout("NEED %d%% AUTHORITY FOR %s!" % [int(round(pen_cost * 100.0)), pen_type], Color(1.0, 0.55, 0.30))
		return false
	var was_collusion := is_penalty_collusion_suspect(target.team)
	handle_ref_collusion_check(target)
	mc.ref_manual_meter = maxf(0.0, mc.ref_manual_meter - pen_cost)
	notify_ref_authority_delta(-pen_cost)
	var is_valid := consume_matching_ground_truth_infraction(target, pen_type)
	var ok := call_penalty(pen_type, target, true, false)
	if not ok:
		return false
	record_ref_penalty_called(target.team)
	if is_valid:
		mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
		record_ref_unit_good_call(mc.local_ref_idx, 0.0)
		if not mc.ref_authority_revoked:
			mc.ref_fast_regen_timer = mc.REF_FAST_REGEN_DURATION
		if not was_collusion:
			mc._show_callout("VALID MANUAL CALL: %s!" % pen_type, Color(0.28, 0.96, 0.72))
	else:
		mc.ref_stats["bad_calls"] = int(mc.ref_stats.get("bad_calls", 0)) + 1
		mc.ref_fast_regen_timer = 0.0
		record_ref_unit_bad_call(mc.local_ref_idx, 0.85, false)
		if not was_collusion:
			mc._show_callout("INCORRECT MANUAL CALL: %s!" % pen_type, Color(1.0, 0.54, 0.30))
	claim_ref_call(mc.local_ref_idx, "penalty", 2.4)
	sync_local_meter_to_ref_state()
	return true


func get_ref_fairness_multiplier() -> float:
	# Dwindles authority gain continuously (down to 15%) if the ref selectively penalizes one team while ignoring the other!
	if mc.ref_bias_score <= 0.15:
		return 1.0
	return clampf(1.0 - (mc.ref_bias_score - 0.15) * 0.72, 0.15, 1.0)


func record_ref_infraction_ignored(offender_team: int, clean_seen: bool) -> void:
	if offender_team != GameConfig.TEAM_BLUE and offender_team != GameConfig.TEAM_CORAL:
		return
	# Uncalled penalties never stop play — they only impact the referee's authority & fairness record!
	var miss_pen := 0.06 if clean_seen else 0.025
	if clean_seen:
		mc.ref_stats["missed_calls"] = int(mc.ref_stats.get("missed_calls", 0)) + 1
	mc.ref_manual_meter = maxf(0.0, mc.ref_manual_meter - miss_pen)
	sync_local_meter_to_ref_state()
	notify_ref_authority_delta(-miss_pen)

	mc.ref_team_infractions_ignored[offender_team] = int(mc.ref_team_infractions_ignored.get(offender_team, 0)) + 1
	var opp := GameConfig.TEAM_CORAL if offender_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
	var pen_this := int(mc.ref_team_penalties_called.get(offender_team, 0))
	var pen_opp := int(mc.ref_team_penalties_called.get(opp, 0))
	if pen_opp > pen_this:
		# Ref has been penalizing the opponent while letting THIS team's infractions slide!
		mc.ref_bias_score = minf(1.5, mc.ref_bias_score + (0.34 if clean_seen else 0.18))
		mc.ref_favored_team = offender_team
		var f_pct := int(round(get_ref_fairness_multiplier() * 100.0))
		if f_pct < 92:
			SoundSynth.play_sfx("crowd_boo", -4.5, randf_range(0.95, 1.04))
			notify_ref_authority_delta(-0.10)
			mc._show_callout("ONE-SIDED CALLING! LET %s SLIDE!" % GameConfig.get_team_name(offender_team), Color(1.0, 0.60, 0.26))


func get_ref_warning_effectiveness() -> float:
	# Weighted warning credibility: spamming warnings or issuing many in a row without backing them up weakens them!
	var eff: float = 1.0 - mc.ref_warn_heat * 0.24 - float(maxi(0, mc.ref_consec_warns - 1)) * 0.20
	if mc.ref_consec_pens >= 1 and mc.ref_warn_heat < 0.45:
		eff += 0.15 # Balanced official bonus: mixing a live warning after a real penalty commands high respect!
	return clampf(eff, 0.20, 1.15)


func get_ref_penalty_effectiveness() -> float:
	# Weighted penalty credibility: calling penalties too frequently (whistle-happy) dulls authority gains & crowd respect!
	var eff: float = 1.0 - mc.ref_pen_heat * 0.22 - float(maxi(0, mc.ref_consec_pens - 1)) * 0.18
	if mc.ref_consec_warns >= 1 and mc.ref_pen_heat < 0.45:
		eff += 0.15 # Balanced official bonus: backing up warnings with a clean penalty!
	return clampf(eff, 0.20, 1.15)


func record_ref_penalty_called(penalized_team: int = -1) -> void:
	mc.ref_pen_heat = minf(3.5, mc.ref_pen_heat + 0.85)
	mc.ref_consec_pens += 1
	mc.ref_consec_warns = 0
	mc.ref_warn_heat = maxf(0.0, mc.ref_warn_heat - 0.55)
	if penalized_team == GameConfig.TEAM_BLUE or penalized_team == GameConfig.TEAM_CORAL:
		mc.ref_team_penalties_called[penalized_team] = int(mc.ref_team_penalties_called.get(penalized_team, 0)) + 1
		var opp := GameConfig.TEAM_CORAL if penalized_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
		var pen_this := int(mc.ref_team_penalties_called.get(penalized_team, 0))
		var pen_opp := int(mc.ref_team_penalties_called.get(opp, 0))
		var ign_opp := int(mc.ref_team_infractions_ignored.get(opp, 0))
		if penalized_team == mc.ref_favored_team or (pen_this <= pen_opp and mc.ref_bias_score > 0.0):
			# Calling a fair penalty on the previously favored team restores fairness credibility!
			var was_biased: bool = mc.ref_bias_score >= 0.30
			mc.ref_bias_score = maxf(0.0, mc.ref_bias_score - 0.55)
			if mc.ref_bias_score < 0.15:
				mc.ref_favored_team = -1
				if was_biased:
					notify_ref_authority_delta(0.12)
					mc._show_callout("FAIR OFFICIATING — CALLING IT BOTH WAYS!", Color(0.28, 0.96, 0.72))
		elif ign_opp > 0 and pen_this > pen_opp:
			# Piling penalties onto one team while ignoring the other team's infractions dwindles authority gain!
			mc.ref_bias_score = minf(1.5, mc.ref_bias_score + 0.30)
			mc.ref_favored_team = opp
			var f_pct := int(round(get_ref_fairness_multiplier() * 100.0))
			if f_pct < 90:
				SoundSynth.play_sfx("crowd_boo", -4.0, randf_range(0.94, 1.04))
				notify_ref_authority_delta(-0.10)
				mc._show_callout("CALL IT BOTH WAYS! ONE-SIDED OFFICIATING!", Color(1.0, 0.56, 0.26))


func is_skater_in_rough_play(target: PlayerController, skater_list: Array) -> bool:
	if target == null or not is_instance_valid(target) or target.is_goalie or target.in_penalty_box:
		return false
	if target.recent_rough_timer > 0.0 or target.dash_timer > 0.0 or target.input_poke:
		return true
	for s in skater_list:
		var other := s as PlayerController
		if other == null or other == target or not is_instance_valid(other) or other.in_penalty_box:
			continue
		if other.team != target.team and target.global_position.distance_to(other.global_position) <= 3.8:
			return true
	return false


func try_ref_issue_live_warning(skater_list: Array) -> bool:
	if not mc.is_ref_mode or mc.phase != mc.Phase.PLAYING or mc.referee == null or not is_instance_valid(mc.referee):
		return false
	if not can_ref_initiate_call(mc.local_ref_idx):
		mc._show_callout("PARTNER REF MAKING CALL — STAND BY (NO INTERFERENCE)!", Color(1.0, 0.72, 0.24))
		return false

	# Path A: Seen infraction active -> warn the offender & wave play ON (no stoppage!) while earning weighted Authority!
	if not mc._seen_infraction.is_empty():
		var off_pc := mc._seen_infraction.get("offender", null) as PlayerController
		var inf_type := str(mc._seen_infraction.get("type", "ROUGH PLAY"))
		if off_pc == null or not is_instance_valid(off_pc) or off_pc.in_penalty_box:
			mc._seen_infraction.clear()
			return false
		mc._seen_infraction.clear()
		var base_eff := get_ref_warning_effectiveness()
		var repeat_same: bool = mc._skater_live_warnings.has(off_pc.player_id)
		var eff := base_eff * (0.55 if repeat_same else 1.0)
		add_ref_authority(0.20 * eff)
		var caution_s := 7.5 * eff if eff >= 0.55 else 0.0
		off_pc.apply_live_warning(inf_type, caution_s)
		mc.referee.call("trigger_live_warning", off_pc.global_position)
		mc.ref_warn_heat = minf(3.5, mc.ref_warn_heat + 0.80)
		mc.ref_consec_warns += 1
		mc.ref_consec_pens = 0
		mc.ref_pen_heat = maxf(0.0, mc.ref_pen_heat - 0.50)
		mc._skater_live_warnings[off_pc.player_id] = 28.0
		mc.ref_stats["warnings_issued"] = int(mc.ref_stats.get("warnings_issued", 0)) + 1
		mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
		if eff < 0.55:
			mc._show_callout("WEAK WARNING: %s — BACK IT UP WITH A PENALTY!" % off_pc.display_name.to_upper(), Color(1.0, 0.56, 0.30))
		else:
			mc._show_callout("LIVE WARNING (%s): %s — PLAY ON!" % [inf_type, off_pc.display_name.to_upper()], Color(0.32, 0.96, 0.80))
		return true

	# Path B: Proactive live warning on an aimed skater engaged in rough / physical play (no stoppage!)
	var aimed := mc.referee.call("get_aimed_skater", skater_list, 30.0) as PlayerController
	if aimed == null or not is_instance_valid(aimed):
		mc._show_callout("AIM AT A SKATER TO ISSUE A LIVE WARNING!", Color(1.0, 0.78, 0.30))
		return false
	if not is_skater_in_rough_play(aimed, skater_list):
		mc.ref_warn_heat = minf(3.5, mc.ref_warn_heat + 0.45)
		mc._show_callout("NO ROUGH PLAY TO WARN %s — SAVE WARNINGS FOR BATTLES & INFRACTIONS!" % aimed.display_name.to_upper(), Color(1.0, 0.58, 0.30))
		return false

	var base_eff := get_ref_warning_effectiveness()
	var repeat_same: bool = mc._skater_live_warnings.has(aimed.player_id)
	var eff := base_eff * (0.55 if repeat_same else 1.0)
	add_ref_authority(0.11 * eff)
	var caution_s := 6.0 * eff if eff >= 0.55 else 0.0
	aimed.apply_live_warning("KEEP IT CLEAN", caution_s)
	mc.referee.call("trigger_live_warning", aimed.global_position)
	mc.ref_warn_heat = minf(3.5, mc.ref_warn_heat + 0.72)
	mc.ref_consec_warns += 1
	mc.ref_consec_pens = 0
	mc.ref_pen_heat = maxf(0.0, mc.ref_pen_heat - 0.35)
	mc._skater_live_warnings[aimed.player_id] = 28.0
	mc.ref_stats["warnings_issued"] = int(mc.ref_stats.get("warnings_issued", 0)) + 1
	if eff < 0.55:
		mc._show_callout("EMPTY WARNING — PLAYERS IGNORING WARNINGS!", Color(1.0, 0.54, 0.30))
	else:
		mc._show_callout("LIVE CAUTION: %s — PLAY ON!" % aimed.display_name.to_upper(), Color(0.32, 0.96, 0.80))
	return true


func get_ref_call_confidence(clean_seen: bool, boosted: bool = false) -> float:
	# Higher authority -> significantly higher likelihood of making a correct call; being whistle-happy slightly erodes credibility!
	var base: float = (0.62 + mc.ref_manual_meter * 0.36) if clean_seen else (0.52 + mc.ref_manual_meter * 0.42)
	var pen_eff := get_ref_penalty_effectiveness()
	if pen_eff < 0.65:
		base -= clampf((0.65 - pen_eff) * 0.28, 0.0, 0.14)
	if boosted:
		base += mc.REF_CONFIDENCE_BOOST_BONUS
	return clampf(base, 0.42, 1.0)


func try_boost_ref_call_confidence() -> bool:
	if mc._seen_infraction.is_empty():
		return false
	if bool(mc._seen_infraction.get("boosted", false)):
		return true
	if mc.ref_manual_meter < mc.REF_CONFIDENCE_BOOST_COST:
		return false
	mc.ref_manual_meter = maxf(0.0, mc.ref_manual_meter - mc.REF_CONFIDENCE_BOOST_COST)
	sync_local_meter_to_ref_state()
	notify_ref_authority_delta(-mc.REF_CONFIDENCE_BOOST_COST)
	mc._seen_infraction["boosted"] = true
	mc.ref_stats["boosts_used"] = int(mc.ref_stats.get("boosts_used", 0)) + 1
	mc._seen_infraction["timer"] = minf(float(mc._seen_infraction.get("max_timer", 3.5)), float(mc._seen_infraction.get("timer", 1.0)) + 0.45)
	SoundSynth.play_sfx("turbo_channel", -3.0, 1.15)
	var conf_pct := int(round(get_ref_call_confidence(bool(mc._seen_infraction.get("clean_seen", false)), true) * 100.0))
	mc._show_callout("CONFIDENCE BOOSTED! (%d%%)" % conf_pct, Color(0.34, 0.96, 1.0))
	return true


func notify_ref_authority_delta(delta_amount: float) -> void:
	if mc.is_ref_mode and mc.hud != null and absf(delta_amount) > 0.001:
		mc.hud.spawn_ref_authority_delta(delta_amount, mc.ref_manual_meter)


func add_ref_authority(base_amount: float, counts_as_clean_control: bool = true) -> float:
	if mc.ref_authority_revoked:
		mc.ref_manual_meter = 0.0
		sync_local_meter_to_ref_state()
		return 0.0
	var mult: float = mc.REF_BAD_CALL_GAIN_MULT if mc.ref_bad_call_timer > 0.0 else 1.0
	if mc.ref_collusion_stunted:
		mult *= 0.22
	if mc.ref_fast_regen_timer > 0.0:
		mult *= 1.45
	if mc.is_two_ref_mode:
		mult *= mc.ref_unit_regen_mult
	mult *= get_ref_fairness_multiplier()
	var actual := base_amount * mult
	var prev: float = mc.ref_manual_meter
	mc.ref_manual_meter = minf(1.0, mc.ref_manual_meter + actual)
	if mc.ref_manual_meter > float(mc.ref_stats.get("peak_authority", 0.0)):
		mc.ref_stats["peak_authority"] = mc.ref_manual_meter
	if counts_as_clean_control and base_amount > 0.0:
		register_ref_clean_control_call()
		record_ref_unit_good_call(mc.local_ref_idx, 0.0)
	sync_local_meter_to_ref_state()
	if actual > 0.001:
		notify_ref_authority_delta(actual)
	return mc.ref_manual_meter - prev


func apply_ref_bad_call(message: String) -> void:
	mc.ref_bad_call_timer = minf(26.0, mc.ref_bad_call_timer + mc.REF_BAD_CALL_SLOW_DURATION)
	mc.ref_manual_meter = maxf(0.0, mc.ref_manual_meter - 0.12)
	mc.ref_stats["bad_calls"] = int(mc.ref_stats.get("bad_calls", 0)) + 1
	record_ref_unit_bad_call(mc.local_ref_idx, 1.0, false)
	sync_local_meter_to_ref_state()
	notify_ref_authority_delta(-0.12)
	SoundSynth.play_sfx("bonk", -2.5, 0.72)
	SoundSynth.play_sfx("crowd_boo", -3.0, randf_range(0.94, 1.04))
	mc._show_callout(message, Color(1.0, 0.34, 0.28))


# ==============================================================================
# 2-REFEREE CREW (5v5) — CALL NON-INTERFERENCE & INDIVIDUAL + UNIT AUTHORITY
# ==============================================================================

func get_lead_referee() -> Node3D:
	if not mc.referees.is_empty() and mc.referees[0] != null and is_instance_valid(mc.referees[0]):
		return mc.referees[0]
	return mc.referee


func init_ref_authority_states() -> void:
	mc.ref_authority_states.clear()
	for idx in [0, 1]:
		mc.ref_authority_states[idx] = {
			"meter": 0.0,
			"regen_mult": 1.0,
			"decay_rate": 0.0,
			"bad_call_timer": 0.0,
			"fast_regen_timer": 0.0,
			"in_traffic": false,
			"good_calls": 0,
			"bad_calls": 0,
			"peak_authority": 0.0,
		}
	mc.ref_unit_credibility = 1.0
	mc.ref_unit_regen_mult = 1.0
	mc.ref_unit_decay_rate = 0.0
	mc.active_call_ref_idx = -1
	mc.active_call_kind = ""
	mc.active_call_lock_timer = 0.0
	mc._ai_partner_call_cd = 0.0
	mc._ai_ref_recent_call_cd = 0.0


func sync_local_meter_to_ref_state() -> void:
	if not mc.ref_authority_states.has(mc.local_ref_idx):
		init_ref_authority_states()
	var st: Dictionary = mc.ref_authority_states[mc.local_ref_idx]
	st["meter"] = mc.ref_manual_meter
	st["bad_call_timer"] = mc.ref_bad_call_timer
	st["fast_regen_timer"] = mc.ref_fast_regen_timer
	st["in_traffic"] = mc.ref_in_traffic
	st["peak_authority"] = maxf(float(st.get("peak_authority", 0.0)), mc.ref_manual_meter)


func get_ref_authority_state(ref_idx: int) -> Dictionary:
	if not mc.ref_authority_states.has(ref_idx):
		init_ref_authority_states()
	if ref_idx == mc.local_ref_idx and mc.is_ref_mode:
		sync_local_meter_to_ref_state()
	return mc.ref_authority_states[ref_idx]


func get_ref_unit_state() -> Dictionary:
	return {
		"two_ref_mode": mc.is_two_ref_mode,
		"credibility": mc.ref_unit_credibility,
		"regen_mult": mc.ref_unit_regen_mult,
		"decay_rate": mc.ref_unit_decay_rate,
		"base_regen_halved": mc.is_two_ref_mode,
		"active_call_ref": mc.active_call_ref_idx,
		"active_call_kind": mc.active_call_kind,
	}


func recompute_ref_unit_rates() -> void:
	mc.ref_unit_credibility = clampf(mc.ref_unit_credibility, 0.30, 1.25)
	if not mc.is_two_ref_mode:
		mc.ref_unit_regen_mult = 1.0
		mc.ref_unit_decay_rate = 0.0
		return
	mc.ref_unit_regen_mult = clampf(mc.ref_unit_credibility, 0.30, 1.25)
	mc.ref_unit_decay_rate = clampf((0.88 - mc.ref_unit_credibility) * 0.052, 0.0, 0.030) if mc.ref_unit_credibility < 0.88 else 0.0


func can_ref_initiate_call(ref_idx: int) -> bool:
	if not mc.is_two_ref_mode:
		return true
	if mc.active_call_ref_idx >= 0 and mc.active_call_ref_idx != ref_idx:
		return false
	return true


func claim_ref_call(ref_idx: int, kind: String, duration: float = 2.4) -> bool:
	if not can_ref_initiate_call(ref_idx):
		if ref_idx == mc.local_ref_idx and mc.is_ref_mode:
			mc._show_callout("PARTNER REF MAKING CALL — STAND BY (NO INTERFERENCE)!", Color(1.0, 0.72, 0.24))
		return false
	mc.active_call_ref_idx = ref_idx
	mc.active_call_kind = kind
	mc.active_call_lock_timer = maxf(0.4, duration)
	if NetworkManager.is_online:
		mc._broadcast_event("ref_call_lock", {"ref": ref_idx, "ck": kind, "dur": mc.active_call_lock_timer})
	return true


func release_ref_call(ref_idx: int = -1) -> void:
	if ref_idx < 0 or mc.active_call_ref_idx == ref_idx:
		mc.active_call_ref_idx = -1
		mc.active_call_kind = ""
		mc.active_call_lock_timer = 0.0
		if NetworkManager.is_online:
			mc._broadcast_event("ref_call_lock", {"ref": -1})


func record_ref_unit_good_call(ref_idx: int, indiv_gain: float = 0.0) -> void:
	if not mc.ref_authority_states.has(ref_idx):
		init_ref_authority_states()
	var st: Dictionary = mc.ref_authority_states[ref_idx]
	st["good_calls"] = int(st.get("good_calls", 0)) + 1
	st["decay_rate"] = maxf(0.0, float(st.get("decay_rate", 0.0)) - 0.006)
	if indiv_gain > 0.0:
		var gain_mult: float = mc.ref_unit_regen_mult if mc.is_two_ref_mode else 1.0
		st["meter"] = clampf(float(st.get("meter", 0.0)) + indiv_gain * gain_mult, 0.0, 1.0)
		st["peak_authority"] = maxf(float(st.get("peak_authority", 0.0)), float(st["meter"]))
		if ref_idx == mc.local_ref_idx and mc.is_ref_mode:
			mc.ref_manual_meter = float(st["meter"])
	if mc.is_two_ref_mode:
		mc.ref_unit_credibility = minf(1.25, mc.ref_unit_credibility + 0.08)
		recompute_ref_unit_rates()
		if NetworkManager.is_online and NetworkManager.is_host:
			mc._broadcast_event("ref_unit_sync", {"cred": snappedf(mc.ref_unit_credibility, 0.01)})


func record_ref_unit_bad_call(ref_idx: int, severity: float = 1.0, apply_meter_drop: bool = true) -> void:
	if not mc.ref_authority_states.has(ref_idx):
		init_ref_authority_states()
	var st: Dictionary = mc.ref_authority_states[ref_idx]
	st["bad_calls"] = int(st.get("bad_calls", 0)) + 1
	st["bad_call_timer"] = minf(26.0, float(st.get("bad_call_timer", 0.0)) + mc.REF_BAD_CALL_SLOW_DURATION * severity)
	st["decay_rate"] = minf(0.025, float(st.get("decay_rate", 0.0)) + 0.008 * severity)
	if apply_meter_drop:
		st["meter"] = maxf(0.0, float(st.get("meter", 0.0)) - 0.12 * severity)
		if ref_idx == mc.local_ref_idx and mc.is_ref_mode:
			mc.ref_manual_meter = float(st["meter"])
			mc.ref_bad_call_timer = float(st["bad_call_timer"])
	if mc.is_two_ref_mode:
		# Both refs are judged as one officiating unit: a bad call by EITHER ref lowers unit credibility,
		# slowing regen and adding gentle Authority decay for BOTH refs!
		mc.ref_unit_credibility = maxf(0.30, mc.ref_unit_credibility - 0.22 * severity)
		recompute_ref_unit_rates()
		if ref_idx != mc.local_ref_idx and mc.is_ref_mode:
			mc._show_callout("PARTNER REF BAD CALL! UNIT CREDIBILITY AT %d%% (REGEN SLOWED / DECAY ACTIVE)" % int(round(mc.ref_unit_credibility * 100.0)), Color(1.0, 0.46, 0.30))
		if NetworkManager.is_online and NetworkManager.is_host:
			mc._broadcast_event("ref_unit_sync", {"cred": snappedf(mc.ref_unit_credibility, 0.01)})


func step_two_ref_authority(delta: float, skater_list: Array) -> void:
	if mc._ai_partner_call_cd > 0.0:
		mc._ai_partner_call_cd = maxf(0.0, mc._ai_partner_call_cd - delta)
	if mc.ref_authority_states.is_empty():
		init_ref_authority_states()
	recompute_ref_unit_rates()
	if mc.phase != mc.Phase.PLAYING:
		return

	var base_scale: float = mc.REF_TWO_REF_REGEN_MULT if mc.is_two_ref_mode else 1.0
	var count_to_step: int = mc.referees.size() if mc.is_two_ref_mode else 1
	for idx in range(count_to_step):
		if idx >= mc.referees.size() or mc.referees[idx] == null or not is_instance_valid(mc.referees[idx]):
			continue
		var r_node: Node3D = mc.referees[idx]
		var st: Dictionary = mc.ref_authority_states[idx]
		var is_local_slot: bool = mc.is_ref_mode and (idx == mc.local_ref_idx)

		if is_local_slot:
			st["meter"] = mc.ref_manual_meter
			st["bad_call_timer"] = mc.ref_bad_call_timer
			st["fast_regen_timer"] = mc.ref_fast_regen_timer
		else:
			if float(st["bad_call_timer"]) > 0.0:
				st["bad_call_timer"] = maxf(0.0, float(st["bad_call_timer"]) - delta)
			if float(st["fast_regen_timer"]) > 0.0:
				st["fast_regen_timer"] = maxf(0.0, float(st["fast_regen_timer"]) - delta)

		# Individual positioning & traffic evaluation for THIS ref
		var ref_pos := r_node.global_position
		var dist_puck := ref_pos.distance_to(mc.puck.global_position) if (mc.puck != null and is_instance_valid(mc.puck)) else 15.0
		var nearest_skater := 99.0
		for s in skater_list:
			var pc := s as PlayerController
			if pc == null or not is_instance_valid(pc) or pc.is_goalie or pc.in_penalty_box:
				continue
			nearest_skater = minf(nearest_skater, ref_pos.distance_to(pc.global_position))

		var in_traff := (dist_puck < 7.0 or nearest_skater < 4.0)
		var passive_base := 0.016
		if in_traff:
			passive_base = 0.007
		elif dist_puck >= 9.0 and dist_puck <= 27.0 and nearest_skater >= 4.5:
			var watching := mc.puck != null and is_instance_valid(mc.puck) and bool(r_node.call("can_see_position", mc.puck.global_position, 32.0, 0.20))
			passive_base = 0.032 if watching else 0.016
		st["in_traffic"] = in_traff

		# Individual regen multiplier & individual decay rate
		var indiv_regen := 1.0
		if float(st["bad_call_timer"]) > 0.0:
			indiv_regen *= mc.REF_BAD_CALL_GAIN_MULT
		if float(st["fast_regen_timer"]) > 0.0:
			indiv_regen *= mc.REF_FAST_REGEN_MULT
		if is_local_slot:
			mc.ref_in_traffic = in_traff
			if mc.ref_collusion_stunted:
				indiv_regen *= 0.22
			indiv_regen *= get_ref_fairness_multiplier()
		st["regen_mult"] = indiv_regen

		var indiv_decay := float(st.get("decay_rate", 0.0))
		if mc.is_two_ref_mode:
			if in_traff:
				indiv_decay = minf(0.020, indiv_decay + delta * 0.0028)
			elif float(st["bad_call_timer"]) <= 0.0:
				indiv_decay = maxf(0.0, indiv_decay - delta * 0.0022)
		else:
			indiv_decay = 0.0
		st["decay_rate"] = indiv_decay

		var pause_local_regen: bool = is_local_slot and (mc._ref_stoppage_pending or not mc._seen_infraction.is_empty())
		if is_local_slot and mc.ref_authority_revoked:
			st["meter"] = 0.0
		else:
			var gain: float = 0.0 if pause_local_regen else (passive_base * base_scale * indiv_regen * mc.ref_unit_regen_mult * delta)
			var total_decay: float = (indiv_decay + mc.ref_unit_decay_rate) * delta if mc.is_two_ref_mode else 0.0
			st["meter"] = clampf(float(st["meter"]) + gain - total_decay, 0.0, 1.0)
			st["peak_authority"] = maxf(float(st.get("peak_authority", 0.0)), float(st["meter"]))

		if is_local_slot:
			mc.ref_manual_meter = float(st["meter"])
			if mc.ref_manual_meter > float(mc.ref_stats.get("peak_authority", 0.0)):
				mc.ref_stats["peak_authority"] = mc.ref_manual_meter
