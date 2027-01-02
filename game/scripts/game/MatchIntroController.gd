class_name MatchIntroController
extends RefCounted

# Pre-match broadcast intro sequence: team/official skate-outs, stage banners, and camera choreography.

var mc
var _user_looking: bool = false
var _free_yaw: float = 0.0
var _free_pitch: float = -0.18


func _init(controller) -> void:
	mc = controller


func handle_intro_input(event: InputEvent) -> bool:
	if not mc._intro_active or mc.phase != mc.Phase.INTRO or mc._is_paused:
		return false
	if event is InputEventMouseMotion:
		if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm := event as InputEventMouseMotion
			if not _user_looking and mc.intro_camera != null:
				var fwd: Vector3 = -mc.intro_camera.global_transform.basis.z
				_free_yaw = atan2(-fwd.x, -fwd.z)
				_free_pitch = clampf(asin(clampf(fwd.y, -0.98, 0.98)), -1.30, 1.30)
			_user_looking = true
			var sens := 0.0024 * GameConfig.mouse_sensitivity
			var y_sign := 1.0 if GameConfig.invert_y else -1.0
			_free_yaw -= mm.relative.x * sens
			_free_pitch = clampf(_free_pitch + mm.relative.y * sens * y_sign, -1.30, 1.30)
			return true
	return false


func start_match_intro() -> void:
	mc.phase = mc.Phase.INTRO
	mc._intro_active = true
	mc._intro_elapsed = 0.0
	mc._intro_stage = -1
	_user_looking = false
	_free_yaw = 0.0
	_free_pitch = -0.18
	mc._intro_targets.clear()
	mc._last_skate_pos.clear()

	if mc._skaters_cache.size() != mc.skaters.size():
		mc._skaters_cache = mc.skaters.values()

	# Temporarily reveal local skater & ref models so the player visibly skates out in the broadcast!
	if mc.local_player != null and is_instance_valid(mc.local_player) and mc.local_player.avatar != null:
		mc.local_player.avatar.set_first_person(false)
	if mc.referee != null and is_instance_valid(mc.referee) and mc.referee.has_method("_set_first_person_visuals"):
		mc.referee.call("_set_first_person_visuals", false)

	if mc.vr_rig != null and XRManager.is_vr_active():
		mc.vr_rig.activate_camera()
	elif mc.intro_camera != null:
		mc.intro_camera.current = true

	# Stage Away (Peach Pops) at the Coral bench (+Z side) and Home (Blue Berries) at the Blue bench (-Z side)
	var away_idx := 0
	var home_idx := 0
	var away_spots := [Vector3(-2.4, 0.1, 7.2), Vector3(2.4, 0.1, 7.6), Vector3(0.0, 0.1, 12.2), Vector3(-4.2, 0.1, 11.2), Vector3(4.2, 0.1, 11.2)]
	var home_spots := [Vector3(-2.4, 0.1, -7.2), Vector3(2.4, 0.1, -7.6), Vector3(0.0, 0.1, -12.2), Vector3(4.2, 0.1, -11.2), Vector3(-4.2, 0.1, -11.2)]

	for s in mc._skaters_cache:
		var pc := s as PlayerController
		if pc == null or not is_instance_valid(pc):
			continue
		pc.controls_locked = true
		pc.look_locked = true
		if pc.team == GameConfig.TEAM_CORAL:
			var st := Vector3(-(GameConfig.RINK_HALF_WIDTH - 1.3), 0.1, 3.8 + float(away_idx) * 2.1)
			var ed: Vector3 = Vector3(0.0, 0.1, GameConfig.GOAL_LINE_Z - 3.6) if pc.is_goalie else away_spots[away_idx % away_spots.size()]
			pc.set_spawn(st, -PI * 0.5)
			mc._intro_targets[pc.get_instance_id()] = {"node": pc, "start": st, "end": ed, "team": GameConfig.TEAM_CORAL, "yaw": 0.0, "hopped": false}
			away_idx += 1
		else:
			var st := Vector3(-(GameConfig.RINK_HALF_WIDTH - 1.3), 0.1, -3.8 - float(home_idx) * 2.1)
			var ed: Vector3 = Vector3(0.0, 0.1, -(GameConfig.GOAL_LINE_Z - 3.6)) if pc.is_goalie else home_spots[home_idx % home_spots.size()]
			pc.set_spawn(st, -PI * 0.5)
			mc._intro_targets[pc.get_instance_id()] = {"node": pc, "start": st, "end": ed, "team": GameConfig.TEAM_BLUE, "yaw": PI, "hopped": false}
			home_idx += 1

	if mc.referee != null and is_instance_valid(mc.referee):
		var ref_start := Vector3(GameConfig.RINK_HALF_WIDTH - 1.4, 0.1, 0.0)
		var ref_end := Vector3(2.3, 0.1, 0.0)
		mc.referee.global_position = ref_start
		mc.referee.rotation.y = PI * 0.5
		if mc.referee is CharacterBody3D:
			(mc.referee as CharacterBody3D).velocity = Vector3.ZERO
		mc._intro_targets[mc.referee.get_instance_id()] = {"node": mc.referee, "start": ref_start, "end": ref_end, "team": GameConfig.TEAM_REFEREE, "yaw": PI * 0.5, "hopped": false}
		if mc.partner_referee != null and is_instance_valid(mc.partner_referee):
			var pref_start := Vector3(GameConfig.RINK_HALF_WIDTH - 1.4, 0.1, -2.4)
			var pref_end := Vector3(4.4, 0.1, -2.6)
			mc.partner_referee.global_position = pref_start
			mc.partner_referee.rotation.y = PI * 0.5
			if mc.partner_referee is CharacterBody3D:
				(mc.partner_referee as CharacterBody3D).velocity = Vector3.ZERO
			mc._intro_targets[mc.partner_referee.get_instance_id()] = {"node": mc.partner_referee, "start": pref_start, "end": pref_end, "team": GameConfig.TEAM_REFEREE, "yaw": PI * 0.5, "hopped": false}
		if mc.puck != null and is_instance_valid(mc.puck):
			mc.puck.hold_for_faceoff(mc.referee.call("get_puck_hand_world_pos"))
	elif mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.hold_for_faceoff(Vector3(0.0, 0.16, 0.0))

	if mc.arena != null:
		mc.arena.update_jumbotron(mc.blue_score, mc.coral_score, mc._format_clock(mc.time_remaining))

	enter_intro_stage(0)


func skip_match_intro(broadcast: bool = true) -> void:
	if not mc._intro_active:
		return
	mc._intro_active = false
	_user_looking = false
	mc._intro_targets.clear()
	mc._last_skate_pos.clear()

	if mc.hud != null:
		mc.hud.set_intro_overlay(false)

	if mc.vr_rig != null and XRManager.is_vr_active():
		mc.vr_rig.activate_camera()
	else:
		# Restore first-person body hiding and gameplay camera
		if mc.local_player != null and is_instance_valid(mc.local_player):
			if mc.local_player.avatar != null:
				mc.local_player.avatar.set_first_person(mc.local_player.is_local_human and not GameConfig.third_person_camera)
			if not mc.is_ref_mode and mc.local_player.camera != null:
				mc.local_player.camera.current = true
		if mc.referee != null and is_instance_valid(mc.referee):
			if mc.referee.has_method("_set_first_person_visuals"):
				mc.referee.call("_set_first_person_visuals", mc.is_ref_mode and not GameConfig.third_person_camera)
			if mc.is_ref_mode and mc.referee.get("camera") != null:
				(mc.referee.get("camera") as Camera3D).current = true
		if mc.local_player == null and not mc.is_ref_mode:
			mc.is_spectator = true
			if mc.spectator_camera != null:
				mc.spectator_camera.current = true
			if mc._spectator_listener != null and DisplayServer.get_name() != "headless":
				mc._spectator_listener.make_current()

	if broadcast and NetworkManager.is_online and NetworkManager.is_host:
		mc._broadcast_event("skip_intro", {})

	mc._start_faceoff(Vector3.ZERO, "CENTER ICE")


func format_team_roster_line(team_id: int) -> String:
	var parts: Array[String] = []
	var goalie_part := ""
	for s in mc._skaters_cache:
		var pc := s as PlayerController
		if pc == null or not is_instance_valid(pc) or pc.team != team_id:
			continue
		var tag := pc.display_name
		if pc.is_local_human:
			tag += " (YOU)"
		if pc.is_goalie:
			goalie_part = tag
		else:
			parts.append(tag)
	if not goalie_part.is_empty():
		parts.append(goalie_part)
	return "   •   ".join(parts)


func enter_intro_stage(stage: int) -> void:
	mc._intro_stage = stage
	if mc.hud == null:
		return
	var score_lim := int(GameConfig.match_settings.get("score_limit", 5))
	var mins := int(GameConfig.match_settings.get("match_minutes", 4))
	match stage:
		0:
			var role_tag := "YOU: SPECTATOR" if mc.is_spectator else ("YOU: REFEREE" if mc.is_ref_mode else ("YOU: BLUE GOALIE" if (mc.local_player != null and mc.local_player.is_goalie) else ("YOU: %s" % (mc.local_player.display_name.to_upper() if mc.local_player != null else "SPECTATOR"))))
			var sub := "FIRST TO %d GOALS   •   %d:00 PERIOD   •   %s" % [score_lim, mins, role_tag]
			mc.hud.set_intro_overlay(true, "TONIGHT'S MATCHUP", "PEACH POPS  (AWAY)   VS   BLUE BERRIES  (HOME)", sub, Color(0.28, 0.88, 1.0))
			SoundSynth.play_sfx("ambient_distant_organ", -5.5, 1.0)
		1:
			var away_roster := format_team_roster_line(GameConfig.TEAM_CORAL)
			mc.hud.set_intro_overlay(true, "VISITING TEAM   •   AWAY", "PEACH POPS", away_roster, GameConfig.TEAM_COLORS[GameConfig.TEAM_CORAL])
			SoundSynth.play_sfx("crowd_ooh", -5.5, 1.05)
			SoundSynth.play_sfx_3d("ambient_clap", Vector3(GameConfig.RINK_HALF_WIDTH + 2.0, 3.6, 8.0), -6.5, 1.0, 56.0, 14.0)
		2:
			var home_roster := format_team_roster_line(GameConfig.TEAM_BLUE)
			mc.hud.set_intro_overlay(true, "HOME TEAM   •   MAKE SOME NOISE!", "BLUE BERRIES", home_roster, GameConfig.TEAM_COLORS[GameConfig.TEAM_BLUE])
			SoundSynth.play_sfx("crowd_cheer", -1.5, 1.02)
			SoundSynth.play_sfx("organ_charge", -3.0, 1.0)
			if mc.arena != null:
				mc.arena.trigger_crowd_react(3.4)
		3:
			if mc.referee != null and is_instance_valid(mc.referee):
				var style_tag := str(mc.active_ref_profile.get("intro_tag", "BALANCED  •  BY THE BOOK"))
				var ref_title := "REFEREE  •  %s (YOU)" % GameConfig.player_name.to_upper() if mc.is_ref_mode else (("HEAD REFEREE  •  %s" % style_tag) if mc.penalties_enabled else "HEAD REFEREE  •  NO RULES (STOPPAGES ONLY)")
				var ref_sub := "YOU CALL THE SHOTS!   •   BUILD AUTHORITY TO ENFORCE FAIR FACEOFFS & CALLS" if mc.is_ref_mode else ("PENALTIES ACTIVE   •   WATCH THE REF'S HAND FOR THE PUCK DROP!" if mc.penalties_enabled else "NO PENALTIES — REF CALLS STOPPAGES & FACEOFFS ONLY!")
				mc.hud.set_intro_overlay(true, "TONIGHT'S OFFICIAL", ref_title, ref_sub, Color(1.0, 0.84, 0.24))
				SoundSynth.play_sfx("whistle", -4.5, 1.08)
				SoundSynth.play_sfx_3d("ambient_clap", Vector3(GameConfig.RINK_HALF_WIDTH + 2.0, 3.6, 0.0), -6.0, 1.02, 56.0, 14.0)
			else:
				mc.hud.set_intro_overlay(true, "STREET RULES   •   NO PENALTIES", "OPENING FACEOFF", "FIRST TO %d GOALS WINS — GET READY!" % score_lim, Color(1.0, 0.84, 0.24))


func step_match_intro(delta: float) -> void:
	mc._intro_elapsed += delta
	var total_dur: float = mc.INTRO_REF_END if (mc.referee != null and is_instance_valid(mc.referee)) else (mc.INTRO_HOME_END + 0.9)
	if mc._intro_elapsed >= total_dur:
		skip_match_intro()
		return

	var want_stage := 0
	if mc._intro_elapsed >= mc.INTRO_HOME_END:
		want_stage = 3
	elif mc._intro_elapsed >= mc.INTRO_AWAY_END:
		want_stage = 2
	elif mc._intro_elapsed >= mc.INTRO_ESTABLISH_END:
		want_stage = 1
	if want_stage != mc._intro_stage:
		enter_intro_stage(want_stage)

	# Move Away team onto the ice in Stage 1, Home team in Stage 2, Referee in Stage 3!
	for key in mc._intro_targets.keys():
		var info: Dictionary = mc._intro_targets[key]
		var n: Node3D = info["node"] as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var team_id: int = int(info["team"])
		var start_t: float = mc.INTRO_ESTABLISH_END
		var move_dur := 2.2
		if team_id == GameConfig.TEAM_BLUE:
			start_t = mc.INTRO_AWAY_END
			move_dur = 2.3
		elif team_id == GameConfig.TEAM_REFEREE:
			start_t = mc.INTRO_HOME_END
			move_dur = 1.9
		if mc._intro_elapsed >= start_t:
			var u := clampf((mc._intro_elapsed - start_t) / move_dur, 0.0, 1.0)
			var ease_u := 1.0 - pow(1.0 - u, 2.4)
			var st: Vector3 = info["start"]
			var ed: Vector3 = info["end"]
			var arc_z := sin(u * PI) * (1.8 if team_id == GameConfig.TEAM_CORAL else (-1.8 if team_id == GameConfig.TEAM_BLUE else 0.0))
			var new_pos := st.lerp(ed, ease_u) + Vector3(0.0, 0.0, arc_z)
			var move_dir := Vector2(new_pos.x - n.global_position.x, new_pos.z - n.global_position.z)
			if move_dir.length_squared() > 0.0004:
				var move_yaw := atan2(-move_dir.x, -move_dir.y)
				n.rotation.y = lerp_angle(n.rotation.y, move_yaw, clampf(delta * 8.0, 0.0, 1.0))
			else:
				n.rotation.y = lerp_angle(n.rotation.y, float(info["yaw"]), clampf(delta * 5.0, 0.0, 1.0))
			n.global_position = new_pos
			if n is PlayerController:
				var pc := n as PlayerController
				if pc.avatar != null:
					var intro_spd := move_dir.length() / maxf(delta, 0.005) if u < 0.96 else 0.0
					pc.avatar.update_animation(delta, intro_spd, Vector3.ZERO)
					if u > 0.72 and not bool(info["hopped"]):
						info["hopped"] = true
						pc.avatar.trigger_squash(Vector3(0.80, 1.32, 0.80))
						if team_id == GameConfig.TEAM_BLUE:
							SoundSynth.play_sfx_3d("celly_pop", new_pos, -4.5, randf_range(0.96, 1.10), 42.0, 9.0)
			elif n == mc.referee and mc.puck != null and is_instance_valid(mc.puck):
				mc.puck.set_faceoff_hold_position(mc.referee.call("get_puck_hand_world_pos"))

	# Stamp real skate blade trails as teams & officials glide out onto the ice!
	mc._step_skate_trails(mc._skaters_cache)

	# Smooth broadcast camera choreography across all 4 stages, with free mouse/stick look-around!
	if mc.intro_camera != null:
		# Poll controller right stick for free look during intro
		var joy_dev := GameConfig.get_active_joy_device()
		if joy_dev >= 0 and not mc._is_paused:
			var rx := Input.get_joy_axis(joy_dev, JOY_AXIS_RIGHT_X)
			var ry := Input.get_joy_axis(joy_dev, JOY_AXIS_RIGHT_Y)
			var dz := GameConfig.controller_deadzone
			if absf(rx) > dz or absf(ry) > dz:
				if not _user_looking:
					var cur_fwd: Vector3 = -mc.intro_camera.global_transform.basis.z
					_free_yaw = atan2(-cur_fwd.x, -cur_fwd.z)
					_free_pitch = clampf(asin(clampf(cur_fwd.y, -0.98, 0.98)), -1.30, 1.30)
				_user_looking = true
				if absf(rx) > dz:
					_free_yaw -= rx * delta * 2.2
				if absf(ry) > dz:
					var ys := 1.0 if GameConfig.invert_y else -1.0
					_free_pitch = clampf(_free_pitch + ry * delta * 1.9 * ys, -1.30, 1.30)

		var cam_pos := Vector3.ZERO
		var cam_look := Vector3.ZERO
		if mc._intro_stage == 0:
			# Sweeping high establishing shot showcasing the small wooden-truss arena & ice surface
			var u := clampf(mc._intro_elapsed / mc.INTRO_ESTABLISH_END, 0.0, 1.0)
			var ang := lerpf(-2.45, -0.65, u)
			cam_pos = Vector3(cos(ang) * 16.5, lerpf(11.4, 7.6, u), sin(ang) * 23.5)
			cam_look = Vector3(0.0, 1.4, lerpf(6.0, 0.0, u))
		elif mc._intro_stage == 1:
			# Low tracking shot framing the Away team (Peach Pops) skating out from their bench!
			var u := clampf((mc._intro_elapsed - mc.INTRO_ESTABLISH_END) / (mc.INTRO_AWAY_END - mc.INTRO_ESTABLISH_END), 0.0, 1.0)
			cam_pos = Vector3(lerpf(-4.5, 6.2, u), lerpf(3.4, 3.8, u), lerpf(2.5, 13.5, u))
			cam_look = Vector3(lerpf(-8.5, 0.0, u), 1.2, lerpf(6.2, 9.5, u))
		elif mc._intro_stage == 2:
			# Hero tracking sweep framing the Home team (Blue Berries) skating out to roaring cheers!
			var u := clampf((mc._intro_elapsed - mc.INTRO_AWAY_END) / (mc.INTRO_HOME_END - mc.INTRO_AWAY_END), 0.0, 1.0)
			cam_pos = Vector3(lerpf(-4.5, 6.8, u), lerpf(3.2, 4.0, u), lerpf(-2.2, -13.2, u))
			cam_look = Vector3(lerpf(-8.5, 0.0, u), 1.25, lerpf(-6.2, -9.2, u))
		else:
			# Smooth orbit into center ice showcasing the Officials gliding to the faceoff dot!
			var ref_dur := maxf(0.5, total_dur - mc.INTRO_HOME_END)
			var u := clampf((mc._intro_elapsed - mc.INTRO_HOME_END) / ref_dur, 0.0, 1.0)
			var ref_pos: Vector3 = mc.referee.global_position if (mc.referee != null and is_instance_valid(mc.referee)) else Vector3.ZERO
			cam_pos = Vector3(lerpf(9.5, -5.2, u), lerpf(4.2, 2.7, u), lerpf(-7.8, -5.5, u))
			cam_look = ref_pos + Vector3(0.0, 1.15, 0.0)

		if _user_looking:
			mc.intro_camera.global_position = cam_pos
			mc.intro_camera.global_transform.basis = Basis.from_euler(Vector3(_free_pitch, _free_yaw, 0.0), EULER_ORDER_YXZ)
		else:
			mc.intro_camera.look_at_from_position(cam_pos, cam_look, Vector3.UP)
