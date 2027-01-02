class_name MatchRefModeController
extends RefCounted

# Player Referee Mode input loop, manual whistle hold/selection, faceoff drop execution, and penalty/ref HUD updates.

var mc


func _init(controller) -> void:
	mc = controller


func step_manual_whistle_hold(delta: float, held: bool, just_pressed: bool = false) -> bool:
	# Requires holding the whistle button for 1.0s to prevent misclicks, raising the whistle to the ref's mouth!
	if not mc.is_ref_mode or mc.phase != mc.Phase.PLAYING or mc._ref_stoppage_pending:
		if mc._ref_whistle_holding:
			mc.release_ref_call(mc.local_ref_idx)
		mc._ref_whistle_hold_timer = 0.0
		mc._ref_whistle_holding = false
		if mc.referee != null and is_instance_valid(mc.referee):
			mc.referee.set("whistle_prep_progress", 0.0)
		return false

	if not held:
		if mc._ref_whistle_holding:
			mc.release_ref_call(mc.local_ref_idx)
		mc._ref_whistle_hold_timer = 0.0
		mc._ref_whistle_holding = false
		if mc.referee != null and is_instance_valid(mc.referee):
			mc.referee.set("whistle_prep_progress", 0.0)
		return false

	if not mc.can_ref_initiate_call(mc.local_ref_idx):
		mc._ref_whistle_hold_timer = 0.0
		mc._ref_whistle_holding = false
		if mc.referee != null and is_instance_valid(mc.referee):
			mc.referee.set("whistle_prep_progress", 0.0)
		if just_pressed:
			mc._show_callout("PARTNER REF MAKING CALL — STAND BY (NO INTERFERENCE)!", Color(1.0, 0.72, 0.24))
		return false

	if mc.ref_manual_meter < 0.995:
		mc._ref_whistle_hold_timer = 0.0
		mc._ref_whistle_holding = false
		if mc.referee != null and is_instance_valid(mc.referee):
			mc.referee.set("whistle_prep_progress", 0.0)
		if just_pressed:
			mc._show_callout("NEED 100% AUTHORITY FOR MANUAL WHISTLE!", Color(1.0, 0.55, 0.30))
		return false

	if not mc._ref_whistle_holding:
		if not mc.claim_ref_call(mc.local_ref_idx, "whistle_hold", 2.0):
			return false
		mc._ref_whistle_holding = true
		SoundSynth.play_sfx("ui_pop", -11.0, 0.92)
	mc._ref_whistle_hold_timer = minf(mc.REF_MANUAL_WHISTLE_HOLD, mc._ref_whistle_hold_timer + delta)
	var prog := clampf(mc._ref_whistle_hold_timer / mc.REF_MANUAL_WHISTLE_HOLD, 0.0, 1.0)
	if mc.referee != null and is_instance_valid(mc.referee):
		mc.referee.set("whistle_prep_progress", prog)

	if mc._ref_whistle_hold_timer >= mc.REF_MANUAL_WHISTLE_HOLD:
		mc._ref_whistle_hold_timer = 0.0
		mc._ref_whistle_holding = false
		if mc.referee != null and is_instance_valid(mc.referee):
			mc.referee.set("whistle_prep_progress", 0.0)
		var ppos: Vector3 = mc.puck.global_position if mc.puck != null else Vector3.ZERO
		if mc.penalties_enabled and mc.referee != null and is_instance_valid(mc.referee):
			mc.claim_ref_call(mc.local_ref_idx, "manual_select", mc.STOPPAGE_MANUAL_CALL_TIMEOUT + 1.0)
			# Give the ref a calm dead-play window to find the exact player to penalize (avoids penalizing the wrong skater!)
			enter_manual_whistle_select(ppos)
		else:
			mc.claim_ref_call(mc.local_ref_idx, "stoppage", 2.4)
			var spent: float = mc.ref_manual_meter
			mc.ref_manual_meter = 0.0
			mc._sync_local_meter_to_ref_state()
			mc._notify_ref_authority_delta(-maxf(spent, 0.30))
			mc._trigger_stoppage("REF MANUAL WHISTLE!", ppos)
		return true
	return false


func enter_manual_whistle_select(last_puck_pos: Vector3) -> void:
	mc._ref_stoppage_pending = false
	mc._ref_stoppage_timer = 0.0
	mc._stuck_net_timer = 0.0
	var spot_info := GameConfig.get_nearest_faceoff_spot(last_puck_pos)
	var spot_pos: Vector3 = spot_info["pos"]
	var spot_lbl: String = str(spot_info["name"])
	mc._pending_faceoff_spot = Vector3(spot_pos.x, 0.0, spot_pos.z)
	mc._pending_faceoff_label = spot_lbl
	mc._stoppage_chosen_spot = mc._pending_faceoff_spot
	mc._stoppage_chosen_label = spot_lbl
	mc._bot_faceoff_slot_cache.clear()
	mc._manual_whistle_puck_pos = mc._get_live_stoppage_puck_target(last_puck_pos)
	mc._stoppage_puck_pos = mc._manual_whistle_puck_pos
	mc.phase = mc.Phase.STOPPAGE
	mc.stoppage_stage = mc.StoppageStage.MANUAL_CALL_SELECT
	mc._stoppage_timer = mc.STOPPAGE_MANUAL_CALL_TIMEOUT
	mc._stoppage_puck_frozen = (mc.puck != null and is_instance_valid(mc.puck) and mc.puck.held_for_faceoff)
	if mc.puck != null and is_instance_valid(mc.puck) and not mc._stoppage_puck_frozen:
		# Keep the puck's live momentum after the whistle instead of stopping it dead!
		mc.puck.is_power_shot = false
	if mc.referee != null and is_instance_valid(mc.referee):
		mc.referee.trigger_whistle(last_puck_pos, "MANUAL WHISTLE", false)
		mc.referee.set("carrying_puck", false)
		mc.referee.set("controls_locked", false)
		mc.referee.set("look_locked", false)
	mc._assign_dynamic_faceoff_slots(mc._stoppage_chosen_spot)
	mc._update_stoppage_markers()
	if mc.hud != null:
		mc.hud.add_kill_feed_entry("REFEREE", GameConfig.TEAM_REFEREE, spot_lbl, GameConfig.TEAM_SPECTATOR, "MANUAL WHISTLE")
	mc._broadcast_event("stoppage", {"reason": "REF MANUAL WHISTLE!", "label": spot_lbl})


func finish_manual_whistle_no_penalty(timed_out: bool = false) -> void:
	if mc.phase != mc.Phase.STOPPAGE or mc.stoppage_stage != mc.StoppageStage.MANUAL_CALL_SELECT:
		return
	mc.close_manual_penalty_wheel()
	mc.release_ref_call(mc.local_ref_idx)
	var spent: float = mc.ref_manual_meter
	mc.ref_manual_meter = 0.0
	mc._sync_local_meter_to_ref_state()
	mc._notify_ref_authority_delta(-maxf(spent, 0.30))
	var live_puck_pos: Vector3 = mc.puck.global_position if (mc.puck != null and is_instance_valid(mc.puck)) else mc._manual_whistle_puck_pos
	mc._enter_live_stoppage_setup("REF MANUAL WHISTLE!", live_puck_pos, mc._pending_faceoff_spot, mc._pending_faceoff_label)
	if timed_out:
		mc._show_callout("CALL WINDOW ENDED — RETRIEVE PUCK & SET FACEOFF!", Color(1.0, 0.76, 0.28))
	else:
		mc._show_callout("NO PENALTY CALLED — RETRIEVE PUCK & SET FACEOFF!", Color(0.36, 0.94, 1.0))


func step_ref_mode_logic(delta: float, skater_list: Array) -> void:
	if mc._is_paused or mc.phase == mc.Phase.GAME_OVER:
		return

	if mc.phase == mc.Phase.PLAYING:
		if mc.ref_bad_call_timer > 0.0:
			mc.ref_bad_call_timer = maxf(0.0, mc.ref_bad_call_timer - delta)
		if mc.ref_fast_regen_timer > 0.0:
			mc.ref_fast_regen_timer = maxf(0.0, mc.ref_fast_regen_timer - delta)
		if not mc._recent_unseen_infractions.is_empty():
			for ri in range(mc._recent_unseen_infractions.size() - 1, -1, -1):
				var rt := float(mc._recent_unseen_infractions[ri].get("timer", 0.0)) - delta
				if rt <= 0.0:
					mc._recent_unseen_infractions.remove_at(ri)
				else:
					mc._recent_unseen_infractions[ri]["timer"] = rt
		if mc.ref_warn_heat > 0.0:
			mc.ref_warn_heat = maxf(0.0, mc.ref_warn_heat - delta * 0.045)
		if mc.ref_pen_heat > 0.0:
			mc.ref_pen_heat = maxf(0.0, mc.ref_pen_heat - delta * 0.040)
		if mc._ref_check_burst_timer > 0.0:
			mc._ref_check_burst_timer = maxf(0.0, mc._ref_check_burst_timer - delta)
			if mc._ref_check_burst_timer <= 0.0:
				mc._ref_check_burst_team = -1
				mc._ref_check_burst_amount = 0.0
		if not mc._ref_check_team_hits.is_empty():
			var exp_ht: Array[int] = []
			for h_tid in mc._ref_check_team_hits.keys():
				var hinfo: Dictionary = mc._ref_check_team_hits[h_tid]
				var ht := float(hinfo.get("timer", 0.0)) - delta
				if ht <= 0.0:
					exp_ht.append(int(h_tid))
				else:
					hinfo["timer"] = ht
			for h_tid in exp_ht:
				mc._ref_check_team_hits.erase(h_tid)
		if not mc._skater_live_warnings.is_empty():
			var expired_w: Array[int] = []
			for w_pid in mc._skater_live_warnings.keys():
				var wr := float(mc._skater_live_warnings[w_pid]) - delta
				if wr <= 0.0:
					expired_w.append(int(w_pid))
				else:
					mc._skater_live_warnings[w_pid] = wr
			for w_pid in expired_w:
				mc._skater_live_warnings.erase(w_pid)

	# Infraction call window: ONLY populated when clearly seen! Paused during MANUAL_CALL_SELECT so ref can calmly locate the offender!
	if not mc._seen_infraction.is_empty() and not (mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.MANUAL_CALL_SELECT):
		var ref_is_down := mc.referee != null and is_instance_valid(mc.referee) and (float(mc.referee.get("knockdown_timer")) > 0.0 or float(mc.referee.get("stun_timer")) > 0.0 or int(mc.referee.get("over_boards_phase")) > 0)
		if ref_is_down and not mc._seen_infraction_kd_extended:
			mc._seen_infraction_kd_extended = true
			mc._seen_infraction["timer"] = float(mc._seen_infraction["timer"]) + 2.4
			mc._seen_infraction["max_timer"] = float(mc._seen_infraction["max_timer"]) + 2.4
			mc._seen_infraction["kd_grace"] = true
		var tick_rate := 0.25 if ref_is_down else 1.0
		var rem := float(mc._seen_infraction["timer"]) - delta * tick_rate
		mc._seen_infraction["timer"] = rem
		var off: Node = mc._seen_infraction["offender"]
		if off == null or not is_instance_valid(off) or off.get("in_penalty_box") == true:
			mc._seen_infraction.clear()
			mc._seen_infraction_kd_extended = false
		elif rem <= 0.0:
			var ign_team := int(off.get("team"))
			var was_clean := bool(mc._seen_infraction.get("clean_seen", false))
			mc._seen_infraction.clear()
			mc._seen_infraction_kd_extended = false
			mc._record_ref_infraction_ignored(ign_team, was_clean)

	# Pending stoppage window: ONLY stoppages auto-call after a slight delay (giving ref a chance to call it first, 0 authority if missed!)
	if mc._ref_stoppage_pending:
		if mc.phase != mc.Phase.PLAYING:
			mc._ref_stoppage_pending = false
			mc._ref_stoppage_timer = 0.0
		else:
			mc._ref_stoppage_timer -= delta
			if mc._ref_stoppage_timer <= 0.0:
				mc.ref_stats["missed_calls"] = int(mc.ref_stats.get("missed_calls", 0)) + 1
				mc._trigger_stoppage(mc._ref_stoppage_reason, mc._ref_stoppage_pos)
				mc._notify_ref_authority_delta(-0.08)
				mc._show_callout("MISSED STOPPAGE — AUTO-WHISTLE", Color(1.0, 0.56, 0.28))

	# Update individual + shared unit Authority regen & decay (halved base regen in 2-Ref 5v5 mode!)
	mc.step_two_ref_authority(delta, skater_list)

	# 1. Faceoff: Ref controls puck position (look/move + RMB fakeout pump!) and drops with LMB / Space!
	if mc.phase == mc.Phase.COUNTDOWN and not mc._faceoff_dropping:
		if Input.is_action_just_pressed("free_stick"):
			mc.referee.call("trigger_fakeout")
			# AI centermen near the dot can visibly flinch / bite on the ref's fakeout!
			var bit_any := false
			for c_skater in [mc._faceoff_blue_center, mc._faceoff_coral_center]:
				if c_skater != null and is_instance_valid(c_skater) and c_skater.is_bot and randf() < 0.72:
					if c_skater.stick != null:
						c_skater.stick.set("_swing_anim", 0.65)
					if c_skater.avatar != null:
						c_skater.avatar.trigger_squash(Vector3(1.18, 0.84, 1.18))
					bit_any = true
			if bit_any:
				mc._show_callout("FAKEOUT! CENTERMAN FLINCHED!", Color(0.55, 0.94, 1.0))
		if mc._ref_drop_elapsed >= mc.REF_DROP_MIN_HOLD and (Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("aim_high") or mc._vr_ref_trig_just):
			begin_faceoff_drop(true)
			mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
			mc._add_ref_authority(0.12)
			mc._show_callout("CLEAN PUCK DROP!", Color(0.32, 0.94, 0.72))
			return

	# While the Manual Penalty Wheel is open: steer with mouse/stick/[1-6] and confirm or cancel cleanly!
	if mc._penalty_wheel_open:
		var dev_pw := GameConfig.get_active_joy_device()
		if dev_pw >= 0:
			var rstick := Vector2(Input.get_joy_axis(dev_pw, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev_pw, JOY_AXIS_RIGHT_Y))
			if rstick.length() > 0.25:
				mc.update_penalty_wheel_selection(rstick * 28.0)
		if mc._penalty_wheel_click_mode:
			# Opened via LMB during post-whistle player selection: LMB confirms, RMB cancels so ref can pick a different player!
			if Input.is_action_just_pressed("free_stick"):
				mc.close_manual_penalty_wheel()
				mc._show_callout("WHEEL CANCELLED — AIM AT ANOTHER PLAYER!", Color(0.55, 0.94, 1.0))
			elif Input.is_action_just_pressed("shoot") or mc._vr_ref_trig_just:
				mc.confirm_manual_penalty_wheel()
		else:
			if not Input.is_action_pressed("free_stick") or Input.is_action_just_pressed("shoot") or mc._vr_ref_trig_just:
				mc.confirm_manual_penalty_wheel()
		return

	# Post-Manual-Whistle Player Selection Window: skate/look around calmly to find the exact offender before opening the Penalty Wheel!
	if mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.MANUAL_CALL_SELECT:
		if Input.is_action_just_pressed("poke_check") or Input.is_action_just_pressed("aim_high"):
			finish_manual_whistle_no_penalty(false)
			return
		if Input.is_action_just_pressed("free_stick"):
			var target_rmb := mc.referee.call("get_aimed_skater", skater_list, 36.0) as PlayerController
			mc.open_manual_penalty_wheel(target_rmb, false)
			return
		if Input.is_action_just_pressed("shoot") or mc._vr_ref_trig_just:
			var target_lmb := mc.referee.call("get_aimed_skater", skater_list, 36.0) as PlayerController
			mc.open_manual_penalty_wheel(target_lmb, true)
			return
		return

	# Live Warning (Q / R / Y): warn on an active infraction or rough play WITHOUT stopping play to earn weighted Authority!
	if mc.phase == mc.Phase.PLAYING and (Input.is_action_just_pressed("drop_pass") or Input.is_action_just_pressed("call_pass")):
		mc.try_ref_issue_live_warning(skater_list)
		return

	# Confidence Boost: pressing Boost (Shift / L3) during an active infraction call spends some authority for higher call confidence!
	if mc.phase == mc.Phase.PLAYING and not mc._seen_infraction.is_empty() and (Input.is_action_just_pressed("dash") or mc._vr_ref_grip_just):
		if not bool(mc._seen_infraction.get("boosted", false)):
			if not mc.try_boost_ref_call_confidence():
				mc._show_callout("NEED %d%% AUTHORITY TO BOOST CALL CONFIDENCE!" % int(round(mc.REF_CONFIDENCE_BOOST_COST * 100.0)), Color(1.0, 0.56, 0.30))

	# 2. LMB / RT -> Call Penalty, Guess on Red Reticle, OR Execute Pending Stoppage (auto-whistle!)
	if mc.phase == mc.Phase.PLAYING and (Input.is_action_just_pressed("shoot") or mc._vr_ref_trig_just):
		if not mc.can_ref_initiate_call(mc.local_ref_idx):
			mc._show_callout("PARTNER REF MAKING CALL — STAND BY (NO INTERFERENCE)!", Color(1.0, 0.72, 0.24))
			return
		if not mc._seen_infraction.is_empty():
			# Holding Boost (Shift) while clicking LMB also channels Confidence Boost automatically!
			if Input.is_action_pressed("dash") and not bool(mc._seen_infraction.get("boosted", false)):
				mc.try_boost_ref_call_confidence()
			var off_pc := mc._seen_infraction["offender"] as PlayerController
			var inf_type := str(mc._seen_infraction["type"])
			var clean_seen := bool(mc._seen_infraction.get("clean_seen", false))
			var boosted := bool(mc._seen_infraction.get("boosted", false))
			var conf: float = mc.get_ref_call_confidence(clean_seen, boosted)
			if clean_seen:
				if randf() <= conf:
					var was_collusion: bool = mc.is_penalty_collusion_suspect(off_pc.team)
					mc._handle_ref_collusion_check(off_pc)
					var pen_eff: float = mc.get_ref_penalty_effectiveness()
					if mc.call_penalty(inf_type, off_pc, false, false):
						mc._record_ref_penalty_called(off_pc.team)
						mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
						mc._add_ref_authority(0.35 * pen_eff, not was_collusion)
						if not was_collusion:
							if pen_eff < 0.55:
								SoundSynth.play_sfx("crowd_boo", -4.5, randf_range(0.95, 1.05))
								mc._show_callout("WHISTLE-HAPPY: %s — MIX IN WARNINGS!" % inf_type, Color(1.0, 0.72, 0.26))
							else:
								mc._show_callout("GOOD CALL: %s!" % inf_type, Color(0.28, 0.96, 0.68))
				else:
					mc._seen_infraction.clear()
					mc._apply_ref_bad_call("CALL WAVED OFF!")
			else:
				# Red unseen reticle: Ref guesses which skater committed the infraction!
				var guessed := mc.referee.call("get_aimed_skater", skater_list, 30.0) as PlayerController
				if guessed == null:
					mc._show_callout("AIM AT A SKATER TO GUESS!", Color(1.0, 0.48, 0.32))
				elif guessed == off_pc:
					if randf() <= conf:
						var was_collusion: bool = mc.is_penalty_collusion_suspect(off_pc.team)
						mc._handle_ref_collusion_check(off_pc)
						var pen_eff: float = mc.get_ref_penalty_effectiveness()
						if mc.call_penalty(inf_type, off_pc, false, false):
							mc._record_ref_penalty_called(off_pc.team)
							mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
							mc.ref_stats["blind_guesses_won"] = int(mc.ref_stats.get("blind_guesses_won", 0)) + 1
							mc._add_ref_authority(0.28 * pen_eff, not was_collusion)
							if not was_collusion:
								mc._show_callout("GREAT GUESS: %s!" % off_pc.display_name.to_upper(), Color(0.28, 0.96, 0.68))
					else:
						mc._seen_infraction.clear()
						mc._apply_ref_bad_call("SHAKY GUESS WAVED OFF!")
				else:
					mc._seen_infraction.clear()
					mc._apply_ref_bad_call("BAD CALL — WRONG SKATER!")
			return
		elif mc._ref_stoppage_pending:
			# Executing a pending stoppage with LMB automatically blows the whistle & awards authority!
			mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
			mc._add_ref_authority(0.25)
			mc._trigger_stoppage(mc._ref_stoppage_reason, mc._ref_stoppage_pos)
			mc._show_callout("SHARP WHISTLE!", Color(0.28, 0.96, 0.68))
			return
		else:
			# Calling a penalty on a skater when no infraction happened is a bad call!
			var phantom := mc.referee.call("get_aimed_skater", skater_list, 24.0) as PlayerController
			if phantom != null:
				mc._apply_ref_bad_call("BAD CALL — NO INFRACTION!")
			return

	# 3. Dedicated Whistle Button (F / RB):
	#    - Pending stoppage target: instant crisp whistle WITHOUT consuming authority (+25% auth)
	#    - Manual whistle (100% Authority): HOLD for 1.0s (raises whistle to mouth + closing wheel around reticle) to prevent misclicks!
	if mc.phase == mc.Phase.PLAYING and mc._ref_stoppage_pending and Input.is_action_just_pressed("poke_check"):
		mc._ref_whistle_hold_timer = 0.0
		mc._ref_whistle_holding = false
		if mc.referee != null and is_instance_valid(mc.referee):
			mc.referee.set("whistle_prep_progress", 0.0)
		mc.ref_stats["good_calls"] = int(mc.ref_stats.get("good_calls", 0)) + 1
		mc._add_ref_authority(0.25)
		mc._trigger_stoppage(mc._ref_stoppage_reason, mc._ref_stoppage_pos)
		mc._show_callout("SHARP WHISTLE!", Color(0.28, 0.96, 0.68))
		return
	var whistle_btn_held: bool = (mc.phase == mc.Phase.PLAYING) and (not mc._ref_stoppage_pending) and (Input.is_action_pressed("poke_check") or mc._vr_ref_whistle_held)
	var whistle_btn_just: bool = (mc.phase == mc.Phase.PLAYING) and (not mc._ref_stoppage_pending) and (Input.is_action_just_pressed("poke_check") or mc._vr_ref_whistle_just)
	if step_manual_whistle_hold(delta, whistle_btn_held, whistle_btn_just):
		return

	# 4. Hold RMB / LT (free_stick) -> Open Center-Screen Manual Penalty Wheel (55%-95% Authority per penalty!)
	if mc.phase == mc.Phase.PLAYING and Input.is_action_just_pressed("free_stick"):
		if mc.ref_manual_meter < mc.MANUAL_PENALTY_MIN_COST - 0.005:
			mc._show_callout("NEED AT LEAST %d%% AUTHORITY FOR MANUAL PENALTY WHEEL!" % int(round(mc.MANUAL_PENALTY_MIN_COST * 100.0)), Color(1.0, 0.55, 0.30))
			return
		var target := mc.referee.call("get_aimed_skater", skater_list, 30.0) as PlayerController
		mc.open_manual_penalty_wheel(target)


func begin_faceoff_drop(_by_ref_player: bool = false) -> void:
	if mc._faceoff_dropping:
		return
	mc._faceoff_dropping = true
	mc._faceoff_drop_timer = mc.FACEOFF_FALL_DURATION
	mc._faceoff_drop_elapsed = 0.0
	var drop_pos: Vector3 = mc._current_faceoff_spot + Vector3(0.0, 1.24, 0.0)
	if mc.referee != null and is_instance_valid(mc.referee):
		drop_pos = mc.referee.call("get_puck_hand_world_pos")
		mc.referee.trigger_puck_drop()
	if mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.drop_for_faceoff(drop_pos)
	SoundSynth.play_sfx_3d("ui_pop", drop_pos, -5.0, 1.35, 28.0, 6.0)
	mc._broadcast_event("faceoff_drop", {
		"label": mc._current_faceoff_label,
		"dx": snappedf(drop_pos.x, 0.02),
		"dy": snappedf(drop_pos.y, 0.02),
		"dz": snappedf(drop_pos.z, 0.02),
	})


func update_penalty_and_ref_hud() -> void:
	if mc.hud == null:
		return
	# Power play / penalty box status pill
	if mc.penalty_box_timers.is_empty():
		mc.hud.set_penalty_status("")
	else:
		var parts: Array[String] = []
		var col := Color(1.0, 0.82, 0.24)
		for pid in mc.penalty_box_timers.keys():
			var info: Dictionary = mc.penalty_box_timers[pid]
			var rem := int(ceil(float(info["timer"])))
			if mc.local_player != null and int(pid) == mc.local_player.player_id:
				parts.append("IN PENALTY BOX: %ds (%s)" % [rem, str(info["reason"])])
				col = Color(1.0, 0.42, 0.34)
			else:
				var pp_team := GameConfig.TEAM_CORAL if int(info["team"]) == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
				parts.append("%s PP: %ds (%s)" % [GameConfig.get_team_name(pp_team), rem, str(info["name"])])
				col = GameConfig.get_team_color(pp_team).lightened(0.18)
		mc.hud.set_penalty_status("   |   ".join(parts), col)

	# Live Stoppage Setup HUD pill for skaters (shows target dot, readiness, claimed role & cherry-pick warning!)
	if not mc.is_ref_mode and mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage != mc.StoppageStage.NONE and mc.local_player != null:
		var role_str := "GOALIE (CREASE)" if mc.local_player.is_goalie else ("CENTER — TAKING FACEOFF!" if mc._stoppage_local_slot == 0 else "WING / SUPPORT (BOT ON DOT)")
		if mc.stoppage_stage == mc.StoppageStage.LINEUP_WAIT:
			var local_viol: Dictionary = mc._faceoff_violations.get(mc.local_player.player_id, {})
			var vkind := str(local_viol.get("kind", ""))
			var local_unready := not local_viol.is_empty()
			if vkind == "OFFSIDE_LINE":
				var warn_msg := "⚠ OFFSIDE OF FACEOFF LINE! SKATE BACK TO YOUR SIDE OF %s (RULE 76 VIOLATION)!" % mc._stoppage_chosen_label
				mc.hud.set_stoppage_setup_ui(true, warn_msg, Color(1.0, 0.34, 0.30))
			elif vkind == "CIRCLE_ENCROACH":
				var warn_msg := "⚠ CIRCLE ENCROACHMENT! NON-CENTERMEN MUST STAY OUTSIDE THE FACEOFF CIRCLE!"
				mc.hud.set_stoppage_setup_ui(true, warn_msg, Color(1.0, 0.42, 0.26))
			elif vkind == "DOT_CROWD":
				var warn_msg := "⚠ STEP BACK OFF THE FACEOFF DOT — SQUARE UP ON YOUR SIDE!"
				mc.hud.set_stoppage_setup_ui(true, warn_msg, Color(1.0, 0.72, 0.24))
			elif mc._faceoff_delay_active and local_unready:
				var delay_msg := "⚠ GET IN POSITION AT %s! (%d/%d READY)  •  REF MAY WARN, PENALIZE, OR START AS-IS!" % [mc._stoppage_chosen_label, mc._faceoff_ready_count, mc._faceoff_total_count]
				mc.hud.set_stoppage_setup_ui(true, delay_msg, Color(1.0, 0.74, 0.24))
			elif not local_unready:
				var wait_msg := "✓ LEGAL POSITION (%s)  •  WAITING FOR LINEUP (%d/%d READY)" % [role_str, mc._faceoff_ready_count, mc._faceoff_total_count]
				mc.hud.set_stoppage_setup_ui(true, wait_msg, Color(0.28, 0.96, 0.74))
			else:
				var setup_msg := "LINE UP AT %s (%d/%d READY)   •   %s   (%.1fs)" % [mc._stoppage_chosen_label, mc._faceoff_ready_count, mc._faceoff_total_count, role_str, maxf(0.0, mc._stoppage_lineup_timer)]
				mc.hud.set_stoppage_setup_ui(true, setup_msg, Color(0.36, 0.88, 1.0))
		else:
			var setup_msg := "FACEOFF SETUP: %s   •   YOUR ROLE: %s   (%.1fs)" % [mc._stoppage_chosen_label, role_str, maxf(0.0, mc._stoppage_timer)]
			mc.hud.set_stoppage_setup_ui(true, setup_msg, Color(0.28, 0.96, 0.74) if mc._stoppage_local_slot == 0 else Color(0.36, 0.88, 1.0))
	else:
		mc.hud.set_stoppage_setup_ui(false)

	# Ref Mode HUD panel & spinning call target reticle
	if not mc.is_ref_mode:
		mc.hud.set_ref_mode_ui(false, 0.0, "", Color.WHITE, {})
		return

	var aimed_skater: Node = mc.referee.call("get_aimed_skater", mc._skaters_cache, 36.0 if (mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.MANUAL_CALL_SELECT) else 30.0) if mc.referee != null else null
	var target_state: Dictionary = {
		"active": false,
		"kind": "none",
		"ratio": 0.0,
		"locked": false,
		"inner_timer_active": false,
		"inner_timer_ratio": 0.0,
		"inner_timer_color": Color(0.45, 0.94, 1.0),
		"slowed": mc.ref_bad_call_timer > 0.0,
		"whistle_hold": clampf(mc._ref_whistle_hold_timer / mc.REF_MANUAL_WHISTLE_HOLD, 0.0, 1.0) if mc._ref_whistle_holding else 0.0,
	}
	var warn_pct := int(round(mc.get_ref_warning_effectiveness() * 100.0))
	var pen_pct := int(round(mc.get_ref_penalty_effectiveness() * 100.0))
	var regen_tag := "  •  ⚡ FAST REGEN (%.0fs)" % ceilf(mc.ref_fast_regen_timer) if mc.ref_fast_regen_timer > 0.0 else ""
	var unit_tag := ""
	if mc.is_two_ref_mode:
		var partner_st: Dictionary = mc.get_ref_authority_state(1 - mc.local_ref_idx)
		unit_tag = "  •  2-REF UNIT: %d%% (REF %d: %d%%)" % [int(round(mc.ref_unit_credibility * 100.0)), (2 - mc.local_ref_idx), int(round(float(partner_st.get("meter", 0.0)) * 100.0))]
	var g_shoot := GameConfig.get_glyph("shoot")
	var g_rmb := GameConfig.get_glyph("free_stick")
	var g_poke := GameConfig.get_glyph("poke_check")
	var g_warn := GameConfig.get_glyph("warn")
	var g_dash := GameConfig.get_glyph("dash")
	var g_drop := GameConfig.get_glyph("ref_drop")
	var g_whistle := GameConfig.get_glyph("ref_whistle")
	var g_nopen := GameConfig.get_glyph("ref_no_pen")
	var g_wheel := GameConfig.get_glyph("ref_wheel")
	var g_wheel_open := GameConfig.get_glyph("ref_wheel_open")

	var prompt := "%s: Seen Call / Drop  •  %s: Warn (%d%%)  •  %s: Penalty Wheel (>=55%%)%s%s" % [g_shoot, g_warn, warn_pct, g_wheel, regen_tag, unit_tag]
	var pcol := Color(0.86, 0.92, 0.98)

	if mc.is_two_ref_mode and mc.active_call_ref_idx >= 0 and mc.active_call_ref_idx != mc.local_ref_idx:
		prompt = "PARTNER REF MAKING CALL — STAND BY (CANNOT INTERFERE)%s" % unit_tag
		pcol = Color(1.0, 0.74, 0.24)
	elif mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.MANUAL_CALL_SELECT:
		var sel_ratio := clampf(mc._stoppage_timer / mc.STOPPAGE_MANUAL_CALL_TIMEOUT, 0.0, 1.0)
		target_state["active"] = true
		target_state["kind"] = "clean_seen" if aimed_skater != null else "stoppage"
		target_state["ratio"] = sel_ratio
		target_state["locked"] = aimed_skater != null
		target_state["inner_timer_active"] = true
		target_state["inner_timer_ratio"] = sel_ratio
		if aimed_skater != null:
			var a_team := GameConfig.get_team_name(int(aimed_skater.get("team")))
			prompt = "TARGET: %s (%s) — [%s] PENALTY WHEEL  •  [%s] NO PENALTY" % [str(aimed_skater.get("display_name")).to_upper(), a_team, g_wheel_open, g_nopen]
			pcol = Color(0.32, 0.96, 0.72)
		else:
			prompt = "FIND THE OFFENDER — AIM AT SKATER & [%s]  •  [%s] SKIP TO FACEOFF" % [g_wheel_open, g_nopen]
			pcol = Color(1.0, 0.84, 0.26)
		target_state["inner_timer_color"] = pcol
	elif mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.RETRIEVE_PUCK:
		var d_puck: float = mc.referee.global_position.distance_to(mc._stoppage_puck_pos) if mc.referee != null else 99.0
		var ret_ratio := clampf(mc._stoppage_timer / mc.STOPPAGE_REF_RETRIEVE_TIMEOUT, 0.0, 1.0)
		target_state["active"] = true
		target_state["kind"] = "stoppage"
		target_state["ratio"] = ret_ratio
		target_state["locked"] = d_puck <= 2.85
		target_state["inner_timer_active"] = true
		target_state["inner_timer_ratio"] = ret_ratio
		prompt = ("[%s] PICK UP PUCK!" % g_drop) if d_puck <= 2.85 else "RETRIEVE THE PUCK!  SKATE TO PUCK"
		pcol = Color(0.32, 0.96, 0.72) if d_puck <= 2.85 else Color(1.0, 0.78, 0.24)
		target_state["inner_timer_color"] = pcol
	elif mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.BRING_TO_DOT:
		var near_dot: Dictionary = mc._get_nearest_faceoff_dot_to(mc.referee.global_position if mc.referee != null else Vector3.ZERO)
		var at_dot := float(near_dot["dist"]) <= 3.45
		var dot_ratio := clampf(mc._stoppage_timer / mc.STOPPAGE_REF_SETUP_TIMEOUT, 0.0, 1.0)
		target_state["active"] = true
		target_state["kind"] = "faceoff_drop" if at_dot else "stoppage"
		target_state["ratio"] = dot_ratio
		target_state["locked"] = at_dot
		target_state["inner_timer_active"] = true
		target_state["inner_timer_ratio"] = dot_ratio
		if at_dot:
			prompt = "ENTERING %s..." % str(near_dot["name"])
			pcol = Color(0.32, 0.96, 0.72)
		else:
			prompt = "SKATE INTO THE CORRECT FACEOFF CIRCLE"
			pcol = Color(1.0, 0.84, 0.26)
		target_state["inner_timer_color"] = pcol
	elif mc.phase == mc.Phase.STOPPAGE and mc.stoppage_stage == mc.StoppageStage.LINEUP_WAIT:
		if mc._faceoff_delay_active and not mc._faceoff_unready_skaters.is_empty():
			var unready_n: int = mc._faceoff_unready_skaters.size()
			var worst_info: Dictionary = mc._pick_faceoff_violation_target()
			var worst_pc: PlayerController = worst_info.get("skater", null)
			var worst_v: Dictionary = worst_info.get("violation", {})
			var vlabel := str(worst_v.get("label", "NOT IN POSITION"))
			var can_minor: bool = mc._can_ref_call_faceoff_minor(worst_pc, worst_v)
			if can_minor:
				target_state["active"] = true
				target_state["kind"] = "clean_seen"
				target_state["ratio"] = 1.0
				target_state["locked"] = true
				prompt = "%d %s — [%s] 2-MIN MINOR (-45%% AUTH)  •  [%s] START AS-IS!" % [unready_n, vlabel, g_rmb, g_shoot]
				pcol = Color(1.0, 0.86, 0.22)
			elif mc.ref_manual_meter >= mc.REF_AUTH_FACEOFF_WARN:
				target_state["active"] = true
				target_state["kind"] = "stoppage"
				target_state["ratio"] = clampf(mc.ref_manual_meter / mc.REF_AUTH_FACEOFF_MINOR_BLATANT, 0.0, 1.0)
				target_state["locked"] = true
				prompt = "%d %s — [%s] WAVE-OUT WARNING (+12%% AUTH)  •  [%s] START AS-IS!" % [unready_n, vlabel, g_rmb, g_shoot]
				pcol = Color(0.34, 0.96, 0.82)
			else:
				target_state["active"] = true
				target_state["kind"] = "faceoff_drop"
				target_state["ratio"] = clampf(mc.ref_manual_meter / mc.REF_AUTH_FACEOFF_WARN, 0.0, 1.0)
				target_state["locked"] = true
				prompt = "%d %s — AUTH CLIMBING (%d%% / 35%% WARN)  •  [%s] START AS-IS!" % [unready_n, vlabel, int(round(mc.ref_manual_meter * 100.0)), g_shoot]
				pcol = Color(1.0, 0.72, 0.26)
			target_state["inner_timer_active"] = true
			target_state["inner_timer_ratio"] = clampf(1.0 - (mc._faceoff_delay_timer / mc.FACEOFF_DELAY_REF_SAFETY_CAP), 0.0, 1.0)
			target_state["inner_timer_color"] = pcol
		else:
			var grace_total := maxf(0.1, float(mc._get_effective_lineup_grace()))
			target_state["inner_timer_active"] = mc._stoppage_lineup_timer > 0.01
			target_state["inner_timer_ratio"] = clampf(mc._stoppage_lineup_timer / grace_total, 0.0, 1.0)
			target_state["inner_timer_color"] = Color(0.45, 0.94, 1.0)
			prompt = "HOLD PUCK AT %s — FAIR FACEOFF LINEUP (%d/%d READY)" % [mc._stoppage_chosen_label, mc._faceoff_ready_count, mc._faceoff_total_count]
			pcol = Color(0.45, 0.94, 1.0)
	elif mc.phase == mc.Phase.COUNTDOWN and not mc._faceoff_dropping:
		var drop_ratio := clampf(mc._phase_timer / mc.REF_DROP_DEADLINE, 0.0, 1.0)
		if mc._ref_drop_elapsed >= mc.REF_DROP_MIN_HOLD:
			target_state["active"] = true
			target_state["kind"] = "faceoff_drop"
			target_state["ratio"] = drop_ratio
			target_state["locked"] = true
		pcol = Color(0.32, 0.96, 0.72) if mc._phase_timer > 1.2 else Color(1.0, 0.62, 0.26)
		target_state["inner_timer_active"] = true
		target_state["inner_timer_ratio"] = drop_ratio
		target_state["inner_timer_color"] = pcol
		prompt = "[%s] DROP PUCK  •  AIM / [%s] FAKEOUT" % [g_drop, g_rmb]
	elif mc.phase == mc.Phase.COUNTDOWN and mc._faceoff_dropping:
		prompt = "PUCK DROPPED!"
		pcol = Color(0.32, 0.96, 0.72)
	elif not mc._seen_infraction.is_empty():
		var off: Node = mc._seen_infraction["offender"]
		var oname := str(off.get("display_name")).to_upper() if (off != null and is_instance_valid(off)) else "SKATER"
		var rem_s := maxf(0.0, float(mc._seen_infraction.get("timer", 0.0)))
		var max_s := maxf(0.1, float(mc._seen_infraction.get("max_timer", mc.REF_SEEN_CALL_DEADLINE)))
		var clean_seen := bool(mc._seen_infraction.get("clean_seen", false))
		var boosted := bool(mc._seen_infraction.get("boosted", false))
		var conf_pct := int(round(mc.get_ref_call_confidence(clean_seen, boosted) * 100.0))
		var boost_hint := "  ★ BOOSTED" if boosted else (("  •  [%s] BOOST" % g_dash) if mc.ref_manual_meter >= mc.REF_CONFIDENCE_BOOST_COST else "")
		var inf_ratio := clampf(rem_s / max_s, 0.0, 1.0)
		target_state["active"] = true
		target_state["ratio"] = inf_ratio
		if clean_seen:
			target_state["kind"] = "clean_seen"
			target_state["locked"] = true
			var kd_tag := " • GETTING UP" if bool(mc._seen_infraction.get("kd_grace", false)) else ""
			prompt = "SEEN: %s (%s)%s — [%s] PENALTY (%d%% CONF)  •  [%s] WARN (%d%%)%s" % [str(mc._seen_infraction["type"]), oname, kd_tag, g_shoot, conf_pct, g_warn, warn_pct, boost_hint]
			pcol = Color(0.36, 0.98, 0.88) if boosted else Color(1.0, 0.86, 0.24)
		else:
			target_state["kind"] = "blind_guess"
			target_state["locked"] = (aimed_skater != null)
			if aimed_skater != null:
				prompt = "GUESS %s? — [%s]  (%d%% CONF%s)" % [str(aimed_skater.get("display_name")).to_upper(), g_shoot, conf_pct, boost_hint]
			else:
				prompt = "UNSEEN PENALTY! AIM & [%s]  (%d%% CONF%s)" % [g_shoot, conf_pct, boost_hint]
			pcol = Color(1.0, 0.54, 0.34) if boosted else Color(1.0, 0.34, 0.30)
		# Inner circle shows simultaneous pending stoppage timer if one exists, otherwise the call countdown!
		if mc._ref_stoppage_pending:
			target_state["inner_timer_active"] = true
			target_state["inner_timer_ratio"] = clampf(mc._ref_stoppage_timer / mc.REF_STOPPAGE_DEADLINE, 0.0, 1.0)
			target_state["inner_timer_color"] = Color(1.0, 0.64, 0.18)
		else:
			target_state["inner_timer_active"] = true
			target_state["inner_timer_ratio"] = inf_ratio
			target_state["inner_timer_color"] = pcol
	elif mc._ref_stoppage_pending:
		var stop_ratio := clampf(mc._ref_stoppage_timer / mc.REF_STOPPAGE_DEADLINE, 0.0, 1.0)
		target_state["active"] = true
		target_state["kind"] = "stoppage"
		target_state["ratio"] = stop_ratio
		target_state["locked"] = true
		target_state["inner_timer_active"] = true
		target_state["inner_timer_ratio"] = stop_ratio
		target_state["inner_timer_color"] = Color(1.0, 0.74, 0.24)
		prompt = "STOPPAGE (%s) — [%s] WHISTLE!" % [mc._ref_stoppage_reason, g_whistle]
		pcol = Color(1.0, 0.74, 0.24)
	elif mc._ref_whistle_holding:
		prompt = "RAISING WHISTLE... HOLD [%s] — RELEASE TO CANCEL!" % g_poke
		pcol = Color(0.34, 0.98, 1.0)
	elif mc.ref_authority_revoked:
		prompt = "AUTHORITY PERMANENTLY REVOKED (COLLUSION) — NO MANUAL CALLS OR BOOSTS!"
		pcol = Color(1.0, 0.28, 0.28)
	elif mc.ref_collusion_stunted:
		prompt = "AUTHORITY STUNTED (SUSPICIOUS CALL) — MAKE %d CLEAN CALLS TO REGAIN CONTROL!" % maxi(1, mc.ref_collusion_recover_calls)
		pcol = Color(1.0, 0.56, 0.26)
	elif mc.get_ref_fairness_multiplier() < 0.85:
		prompt = "ONE-SIDED OFFICIATING — AUTH GAIN AT %d%% (CALL IT BOTH WAYS!)" % int(round(mc.get_ref_fairness_multiplier() * 100.0))
		pcol = Color(1.0, 0.62, 0.26)
	elif mc.ref_bad_call_timer > 0.0:
		prompt = "AUTHORITY SLOWED (BAD CALL)  •  MAKE GOOD CALLS TO RECOVER"
		pcol = Color(1.0, 0.46, 0.36)
	elif mc.ref_manual_meter >= mc.MANUAL_PENALTY_MIN_COST - 0.005 and aimed_skater != null and mc.phase == mc.Phase.PLAYING:
		var wh_tag := ("  •  HOLD [%s] WHISTLE" % g_poke) if mc.ref_manual_meter >= 0.995 else ""
		prompt = "[%s] PENALTY WHEEL ON %s (55%%-95%% AUTH)%s%s" % [g_wheel, str(aimed_skater.get("display_name")).to_upper(), wh_tag, regen_tag]
		pcol = Color(1.0, 0.84, 0.26)
	elif mc.ref_manual_meter >= 0.995:
		prompt = "MAX AUTHORITY (100%%) — HOLD [%s] MANUAL WHISTLE  •  AIM + [%s] PENALTY WHEEL" % [g_poke, g_wheel]
		pcol = Color(1.0, 0.88, 0.28)
	elif aimed_skater != null and mc.phase == mc.Phase.PLAYING and mc._is_skater_in_rough_play(aimed_skater as PlayerController, mc._skaters_cache):
		prompt = "ROUGH PLAY: %s — [%s] LIVE WARN (PLAY ON • %d%% EFF)  •  PEN EFF: %d%%%s" % [str(aimed_skater.get("display_name")).to_upper(), g_warn, warn_pct, pen_pct, regen_tag]
		pcol = Color(0.36, 0.96, 0.84) if warn_pct >= 55 else Color(1.0, 0.62, 0.30)

	# If no primary action timer claimed the inner reticle circle, show secondary background timer (e.g. bad-call recovery cooldown)
	if not bool(target_state["inner_timer_active"]) and mc.ref_bad_call_timer > 0.0:
		target_state["inner_timer_active"] = true
		target_state["inner_timer_ratio"] = clampf(mc.ref_bad_call_timer / mc.REF_BAD_CALL_SLOW_DURATION, 0.0, 1.0)
		target_state["inner_timer_color"] = Color(1.0, 0.42, 0.34)
	mc.hud.set_ref_mode_ui(true, mc.ref_manual_meter, prompt, pcol, target_state)
	var pw_name := ("%s (%s)" % [mc._penalty_wheel_target.display_name, GameConfig.get_team_name(mc._penalty_wheel_target.team)]) if (mc._penalty_wheel_target != null and is_instance_valid(mc._penalty_wheel_target)) else ""
	mc.hud.set_penalty_wheel_ui(mc._penalty_wheel_open, mc._penalty_wheel_idx, pw_name, mc._penalty_wheel_vec, mc.ref_manual_meter)
