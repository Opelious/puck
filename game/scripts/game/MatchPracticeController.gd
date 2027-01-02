class_name MatchPracticeController
extends RefCounted

# Practice, Free Skate, Training lesson setup, drill reps, and target mounting.

var mc


func _init(controller) -> void:
	mc = controller


func uses_faceoff_duel() -> bool:
	return (not mc.is_free_skate) or mc.practice_drill == "faceoff_lab" or mc.practice_drill == "ref_practice"


func sync_practice_scene_nodes() -> void:
	var wants_targets: bool = mc.is_free_skate and (mc.practice_drill == "target_sniping" or mc.practice_drill == "one_timer")
	if wants_targets:
		if mc.practice_targets == null or not is_instance_valid(mc.practice_targets):
			mount_practice_targets()
	else:
		if mc.practice_targets != null and is_instance_valid(mc.practice_targets):
			mc.remove_child(mc.practice_targets)
			mc.practice_targets.queue_free()
		mc.practice_targets = null

	mc.active_team_size = clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, GameConfig.MAX_TEAM_SKATERS)
	var human_ref_peers: Array[int] = []
	var human_ref_names: Dictionary = {}
	var human_ref_apps: Dictionary = {}
	for p_entry in NetworkManager.room_players:
		if int(p_entry.get("team", -1)) == GameConfig.TEAM_REFEREE:
			var rpid := int(p_entry.get("peerId", -1))
			human_ref_peers.append(rpid)
			human_ref_names[rpid] = str(p_entry.get("name", "Referee"))
			human_ref_apps[rpid] = p_entry.get("appearance", {})
	mc.is_two_ref_mode = mc.ref_enabled and (not mc.is_free_skate) and (mc.active_team_size >= 5) and bool(GameConfig.match_settings.get("two_refs", true))

	for old_r in mc.referees:
		if old_r != null and is_instance_valid(old_r):
			mc.remove_child(old_r)
			old_r.queue_free()
	mc.referees.clear()
	mc.referee = null
	mc.partner_referee = null
	mc.local_ref_idx = 0

	if mc.ref_enabled:
		var num_refs := 2 if mc.is_two_ref_mode else 1
		for r_i in range(num_refs):
			var r_node: Node3D = mc.RefereeScript.new()
			r_node.name = "Referee" if r_i == 0 else "PartnerReferee"
			r_node.process_mode = Node.PROCESS_MODE_PAUSABLE
			mc.add_child(r_node)
			mc.referees.append(r_node)

		for r_i in range(mc.referees.size()):
			var r_node: Node3D = mc.referees[r_i]
			var other_r: Node3D = mc.referees[1 - r_i] if mc.referees.size() == 2 else null
			var peer_for_slot := human_ref_peers[r_i] if r_i < human_ref_peers.size() else -1
			var name_for_slot: String = str(human_ref_names.get(peer_for_slot, "")) if peer_for_slot > 0 else ""
			var is_local_slot: bool = mc.is_ref_mode and ((peer_for_slot == NetworkManager.local_peer_id) or (human_ref_peers.is_empty() and r_i == 0))
			if is_local_slot:
				mc.local_ref_idx = r_i
			r_node.call("configure_ref_role", r_i, mc.is_two_ref_mode, other_r, peer_for_slot, name_for_slot)
			if r_node.has_method("apply_ref_appearance"):
				if is_local_slot:
					r_node.call("apply_ref_appearance", GameConfig.appearance_to_style_opts(GameConfig.get_local_appearance_dict()))
				elif peer_for_slot > 0 and typeof(human_ref_apps.get(peer_for_slot, null)) == TYPE_DICTIONARY and not (human_ref_apps[peer_for_slot] as Dictionary).is_empty():
					r_node.call("apply_ref_appearance", GameConfig.appearance_to_style_opts(human_ref_apps[peer_for_slot]))
				else:
					r_node.call("apply_ref_appearance", {})
			if is_local_slot:
				r_node.call("enable_player_control", true)
			else:
				r_node.set("is_player_controlled", peer_for_slot > 0)
				r_node.set("is_local_human", false)
				var rcam := r_node.get("camera") as Camera3D
				if rcam != null:
					rcam.current = false
				if r_node.has_method("_set_first_person_visuals"):
					r_node.call("_set_first_person_visuals", false)
			r_node.call("set_bot_behavior", mc.active_ref_behavior)
			r_node.call("set_no_rules_mode", not mc.penalties_enabled)

		mc.referee = mc.referees[mc.local_ref_idx] if mc.local_ref_idx < mc.referees.size() else mc.referees[0]
		mc.partner_referee = mc.referees[1 - mc.local_ref_idx] if mc.referees.size() == 2 else null

	if mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.set_ref_highlight(mc.is_ref_mode)


func mount_training_mode() -> void:
	mc.training_guide = mc.TrainingGuideWindowScript.new()
	mc.training_guide.name = "TrainingGuideWindow"
	mc.add_child(mc.training_guide)

	mc.training_manager = mc.TrainingManagerScript.new()
	mc.training_manager.name = "TrainingManager"
	mc.add_child(mc.training_manager)
	mc.training_manager.call("attach", mc, mc.training_guide)

	mc.training_guide.start_drill_requested.connect(func() -> void:
		mc._set_mouse_captured(true)
	)
	mc.training_guide.select_lesson_requested.connect(func(idx: int) -> void:
		mc.training_manager.start_lesson(idx, true)
	)
	mc.training_guide.next_lesson_requested.connect(func() -> void:
		mc.training_manager.advance_to_next_lesson(true)
	)
	mc.training_guide.switch_track_requested.connect(func(new_track: String) -> void:
		mc.training_manager.start_track(new_track, 0, true)
	)
	mc.training_guide.exit_training_requested.connect(func() -> void:
		mc._set_mouse_captured(false)
		mc.return_to_menu_requested.emit()
	)

	var track := str(GameConfig.match_settings.get("training_track", "general"))
	var start_idx := int(GameConfig.match_settings.get("training_lesson_idx", 0))
	mc.training_manager.start_track(track, start_idx, true)
	if XRManager.is_vr_active():
		mc._setup_vr_match_rig()


func configure_for_training_lesson(lesson: Dictionary) -> void:
	# Reconfigures skaters, goalies, and 1-or-2 Referees cleanly for the chosen Training lesson!
	var role := str(lesson.get("role", "skater"))
	var setup: Dictionary = lesson.get("setup", {})
	var bots_blue := int(setup.get("bots_blue", 0))
	var bots_coral := int(setup.get("bots_coral", 0))
	var use_goalies := bool(setup.get("goalies", false))
	var want_two_refs := bool(setup.get("two_refs", false))
	var want_ref := bool(setup.get("ref_on", false)) or (role == "referee") or want_two_refs
	var want_feeder := bool(setup.get("feeder", false))
	var want_shooter := bool(setup.get("shooter", false))
	var want_faceoff := bool(setup.get("faceoff_start", false))

	mc.solo_role = role
	mc.is_ref_mode = (role == "referee")
	mc.is_spectator = false
	mc.ref_enabled = want_ref
	mc.penalties_enabled = (role == "referee")
	mc.active_team_size = 5 if want_two_refs else maxi(1, maxi(bots_blue + (1 if role == "skater" else 0), bots_coral))
	GameConfig.match_settings["team_size"] = mc.active_team_size
	GameConfig.match_settings["two_refs"] = want_two_refs
	GameConfig.match_settings["goalie_bots"] = use_goalies
	GameConfig.match_settings["penalties"] = mc.penalties_enabled

	if role == "referee":
		NetworkManager.set_local_meta(GameConfig.TEAM_REFEREE, true, 0, false)
	elif role == "goalie":
		NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0, true)
	else:
		NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0, false)

	# Clear existing skaters & match transient states
	for s in mc.skaters.values():
		if is_instance_valid(s):
			mc.remove_child(s)
			s.queue_free()
	mc.skaters.clear()
	mc._skaters_cache.clear()
	mc.local_player = null
	mc._shooter_bot = null
	mc._feeder_bot = null
	mc.penalty_box_timers.clear()
	mc._seen_infraction.clear()
	mc._recent_unseen_infractions.clear()
	mc._ref_stoppage_pending = false
	mc._ref_whistle_hold_timer = 0.0
	mc._ref_whistle_holding = false
	mc.close_manual_penalty_wheel()
	mc.ref_manual_meter = 0.0
	mc.ref_bad_call_timer = 0.0
	mc.ref_fast_regen_timer = 0.0
	mc._init_ref_authority_states()
	mc.relieve_all_team_pressure()
	mc._reset_match_stats()

	sync_practice_scene_nodes()

	# Spawn exact roster needed for this lesson!
	var entries: Array = []
	if role == "skater":
		entries.append({"id": NetworkManager.local_peer_id, "name": GameConfig.player_name, "team": GameConfig.TEAM_BLUE, "color": GameConfig.helmet_color_index, "bot": false, "goalie": false})
	elif role == "goalie":
		entries.append({"id": NetworkManager.local_peer_id, "name": GameConfig.player_name, "team": GameConfig.TEAM_BLUE, "color": GameConfig.helmet_color_index, "bot": false, "goalie": true})

	var next_bid := 100
	var b_archs: Array[int] = mc._pick_team_bot_archetypes(bots_blue)
	for i in range(bots_blue):
		var ent := {"id": next_bid, "name": mc._make_bot_name(b_archs[i], i), "team": GameConfig.TEAM_BLUE, "color": i % 6, "bot": true, "goalie": false, "archetype": b_archs[i]}
		if want_feeder and i == 0:
			ent["practice_feeder"] = true
			ent["name"] = "[BOT] Feeder"
		entries.append(ent)
		next_bid += 1
	var c_archs: Array[int] = mc._pick_team_bot_archetypes(bots_coral)
	for i in range(bots_coral):
		var ent := {"id": next_bid, "name": mc._make_bot_name(c_archs[i], i + 4), "team": GameConfig.TEAM_CORAL, "color": (i + 3) % 6, "bot": true, "goalie": false, "archetype": c_archs[i]}
		if want_shooter and i == 0:
			ent["practice_shooter"] = true
			ent["name"] = "[BOT] Shooter"
		entries.append(ent)
		next_bid += 1

	if use_goalies:
		if role != "goalie":
			entries.append({"id": 900, "name": "Goalie Berry", "team": GameConfig.TEAM_BLUE, "color": 0, "bot": true, "goalie": true, "goalie_style": BotAI.GoalieStyle.HYBRID})
		entries.append({"id": 901, "name": "Goalie Peach", "team": GameConfig.TEAM_CORAL, "color": 1, "bot": true, "goalie": true, "goalie_style": BotAI.GoalieStyle.HYBRID})

	for ent in entries:
		mc._spawn_skater_from_entry(ent)
	mc._skaters_cache = mc.skaters.values()

	# Position everyone cleanly at faceoff or live play
	mc._start_faceoff(Vector3.ZERO, "CENTER ICE", want_faceoff)
	if not want_faceoff:
		mc.phase = mc.Phase.PLAYING
		if mc.puck != null:
			mc.puck.held_for_faceoff = false
			mc.puck.freeze = false
	if want_shooter:
		start_practice_goalie_rep()
	elif want_feeder:
		start_practice_feeder_rep()

	# Ensure active camera matches the lesson role cleanly
	if mc.is_ref_mode and mc.referee != null and is_instance_valid(mc.referee):
		var rcam := mc.referee.get("camera") as Camera3D
		if rcam != null:
			rcam.current = true
	elif mc.local_player != null and is_instance_valid(mc.local_player) and mc.local_player.camera != null:
		mc.local_player.camera.current = true


func set_practice_drill(drill_id: String, enable_shooter_bot: bool = true) -> void:
	if not mc.is_free_skate:
		return
	mc.practice_drill = drill_id
	GameConfig.match_settings["practice_drill"] = drill_id
	mc.practice_as_goalie = (drill_id == "goalie_drill")
	mc.practice_shooter_bot = (drill_id == "goalie_drill") and enable_shooter_bot
	mc.is_ref_mode = (drill_id == "ref_practice")
	mc.ref_enabled = (drill_id == "faceoff_lab" or drill_id == "ref_practice")
	mc.penalties_enabled = (drill_id == "ref_practice")
	GameConfig.match_settings["solo_role"] = "referee" if mc.is_ref_mode else ("goalie" if mc.practice_as_goalie else "skater")
	NetworkManager.set_local_meta(GameConfig.TEAM_REFEREE if mc.is_ref_mode else GameConfig.TEAM_BLUE, true, 0)

	mc.blue_score = 0
	mc.coral_score = 0
	mc.penalty_box_timers.clear()
	mc.ref_manual_meter = 0.0
	mc.ref_bad_call_timer = 0.0
	mc.ref_warn_heat = 0.0
	mc.ref_pen_heat = 0.0
	mc.ref_consec_warns = 0
	mc.ref_consec_pens = 0
	mc._skater_live_warnings.clear()
	mc._ref_check_burst_team = -1
	mc._ref_check_burst_amount = 0.0
	mc._ref_check_burst_timer = 0.0
	mc._ref_check_team_hits.clear()
	mc.ref_collusion_strikes = 0
	mc.ref_collusion_stunted = false
	mc.ref_collusion_recover_calls = 0
	mc.ref_authority_revoked = false
	mc.ref_team_penalties_called = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
	mc.ref_team_infractions_ignored = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_CORAL: 0}
	mc.ref_bias_score = 0.0
	mc.ref_favored_team = -1
	mc.ref_fast_regen_timer = 0.0
	mc._init_ref_authority_states()
	mc.relieve_all_team_pressure()
	mc._recent_unseen_infractions.clear()
	mc._seen_infraction_kd_extended = false
	mc._ref_whistle_hold_timer = 0.0
	mc._ref_whistle_holding = false
	mc.close_manual_penalty_wheel()
	mc._seen_infraction.clear()
	mc._ref_stoppage_pending = false
	mc._faceoff_lab_reset_timer = -1.0
	mc._faceoff_lab_spot_idx = 0
	mc._breakaway_reset_timer = -1.0

	sync_practice_scene_nodes()
	rebuild_free_skate_session()
	SoundSynth.play_sfx("ui_pop", -2.0, 1.1)
	show_practice_drill_banner()


func reset_practice_rep() -> void:
	if not mc.is_free_skate:
		return
	match mc.practice_drill:
		"goalie_drill":
			start_practice_goalie_rep()
		"one_timer":
			if mc.local_player != null and is_instance_valid(mc.local_player):
				mc.local_player.set_spawn(Vector3(4.2, 0.1, 14.5), PI)
			start_practice_feeder_rep()
		"breakaway":
			start_practice_breakaway_rep()
		"faceoff_lab":
			start_next_faceoff_lab_rep()
		"ref_practice":
			mc._start_faceoff(Vector3.ZERO, "CENTER ICE")
		_:
			if mc.local_player != null and is_instance_valid(mc.local_player) and mc.puck != null:
				var fwd: Vector3 = -mc.local_player.global_transform.basis.z
				mc.puck.reset_for_faceoff(mc.local_player.global_position + fwd * 1.25 + Vector3(0.0, 0.14, 0.0))
	SoundSynth.play_sfx("ui_pop", -3.0, 1.05)


func show_practice_drill_banner() -> void:
	if mc.hud == null:
		return
	for d in GameConfig.PRACTICE_DRILLS:
		if str(d["id"]) == mc.practice_drill:
			mc.hud.add_kill_feed_entry(str(d["name"]), GameConfig.TEAM_SPECTATOR, str(d["desc"]), GameConfig.TEAM_SPECTATOR, "DRILL")
			return


func toggle_practice_goalie() -> void:
	if not mc.is_free_skate:
		return
	if mc.practice_drill == "goalie_drill":
		set_practice_drill("target_sniping", false)
	else:
		set_practice_drill("goalie_drill", false)


func toggle_practice_shooter_bot() -> void:
	if not mc.is_free_skate:
		return
	if mc.practice_drill != "goalie_drill":
		set_practice_drill("goalie_drill")
		return
	mc.practice_shooter_bot = not mc.practice_shooter_bot
	rebuild_free_skate_session()
	SoundSynth.play_sfx("faceoff" if mc.practice_shooter_bot else "ui_pop", -3.0)


func rebuild_free_skate_session() -> void:
	mc._spawn_roster()
	mc._start_faceoff(Vector3.ZERO, "CENTER ICE", false)
	if mc.hud != null:
		mc.hud.set_free_skate_options(mc.is_free_skate, mc.practice_as_goalie, mc.practice_shooter_bot, mc.practice_drill)
	mc._sync_pause_state()


func start_practice_goalie_rep() -> void:
	mc._drill_shot_live = false
	if mc._shooter_bot != null and is_instance_valid(mc._shooter_bot):
		var ai_bot := mc._shooter_bot.get_node_or_null("BotAI") as BotAI
		if ai_bot != null:
			ai_bot.start_new_drill_rep(mc._shooter_bot, mc.puck)
			return
	if mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.reset_for_faceoff(Vector3(0.0, 0.14, -GameConfig.GOAL_LINE_Z + 3.4))


func start_practice_feeder_rep() -> void:
	if mc._feeder_bot != null and is_instance_valid(mc._feeder_bot):
		var ai_feed := mc._feeder_bot.get_node_or_null("BotAI") as BotAI
		if ai_feed != null:
			ai_feed.start_new_feeder_rep(mc._feeder_bot, mc.puck, mc.local_player)


func on_practice_feeder_pass() -> void:
	pass


func start_practice_breakaway_rep() -> void:
	mc._breakaway_reset_timer = -1.0
	mc._breakaway_save_counted = false
	mc.phase = mc.Phase.PLAYING
	if mc.local_player != null and is_instance_valid(mc.local_player):
		mc.local_player.set_spawn(Vector3(0.0, 0.1, 2.5), PI)
	if mc.skaters.has(901) and is_instance_valid(mc.skaters[901]):
		var cg: PlayerController = mc.skaters[901]
		cg.set_spawn(Vector3(0.0, 0.1, GameConfig.GOAL_LINE_Z - 1.4), 0.0)
	if mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.reset_for_faceoff(Vector3(0.0, 0.14, 3.85))
		if mc.local_player != null:
			mc.puck.register_touch(mc.local_player.player_id, mc.local_player.display_name, mc.local_player.team, false)


func start_next_faceoff_lab_rep() -> void:
	var spots := [
		{"pos": Vector3.ZERO, "name": "CENTER ICE"},
		{"pos": Vector3(GameConfig.FACEOFF_ZONE_X, 0.0, GameConfig.FACEOFF_ZONE_Z), "name": "OFFENSIVE LEFT DOT"},
		{"pos": Vector3(-GameConfig.FACEOFF_ZONE_X, 0.0, GameConfig.FACEOFF_ZONE_Z), "name": "OFFENSIVE RIGHT DOT"},
		{"pos": Vector3(GameConfig.FACEOFF_ZONE_X, 0.0, -GameConfig.FACEOFF_ZONE_Z), "name": "DEFENSIVE RIGHT DOT"},
		{"pos": Vector3(-GameConfig.FACEOFF_ZONE_X, 0.0, -GameConfig.FACEOFF_ZONE_Z), "name": "DEFENSIVE LEFT DOT"},
	]
	var sp: Dictionary = spots[mc._faceoff_lab_spot_idx % spots.size()]
	mc._faceoff_lab_spot_idx += 1
	mc._start_faceoff(sp["pos"], str(sp["name"]), true)


func on_practice_bot_shot() -> void:
	mc._drill_shot_live = true
	mc._drill_shot_timer = 3.5


func mount_practice_targets() -> void:
	mc.practice_targets = PracticeTargets.new()
	mc.practice_targets.name = "PracticeTargets"
	mc.practice_targets.process_mode = Node.PROCESS_MODE_PAUSABLE
	mc.add_child(mc.practice_targets)
	mc.practice_targets.setup(mc.puck)
	mc.practice_targets.target_hit.connect(func(hit_count: int, total: int, target_label: String) -> void:
		mc.blue_score += 1
		if mc.hud != null:
			mc.hud.add_kill_feed_entry("TARGET", GameConfig.TEAM_BLUE, target_label, GameConfig.TEAM_SPECTATOR, "HIT %d/%d" % [hit_count, total])
	)
	mc.practice_targets.all_targets_cleared.connect(func() -> void:
		SoundSynth.play_sfx("goal_horn", -1.0, 1.12)
		GameConfig.rumble(0.55, 0.75, 0.32)
		mc.arena.trigger_goal_celebration(GameConfig.TEAM_BLUE, Vector3(0.0, 0.0, GameConfig.GOAL_LINE_Z))
		if mc.hud != null:
			mc.hud.add_kill_feed_entry("TARGETS", GameConfig.TEAM_BLUE, "RESETTING RACK...", GameConfig.TEAM_SPECTATOR, "ALL 5 HIT!")
	)
