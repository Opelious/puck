class_name MatchIntroController
extends RefCounted

# Pre-match broadcast intro sequence:
# Stage 0: High establishing shot of the rink
# Stage 1: Referees enter FIRST from the officials' tunnel & gate to set up the faceoff
# Stage 2: Away team (Peach Pops) pours out from their tunnel through the open bench door
# Stage 3: Home team (Blue Berries) pours out from their tunnel through the open bench door
# Ending: Soft fade transition into first-person / gameplay camera at the opening faceoff
# Skipping: 60/40 majority vote of active human players (skaters, goalies, refs — not spectators)

const INTRO_FADE_OUT_DUR := 0.34
const INTRO_FADE_IN_DUR := 0.44

var mc
var _user_looking: bool = false
var _free_yaw: float = 0.0
var _free_pitch: float = -0.18

var _intro_ending: bool = false
var _intro_fade_out_t: float = 0.0
var _post_intro_fade_in_t: float = 0.0
var _skip_voters: Dictionary = {} # peer_id -> true
var _local_skip_voted: bool = false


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


func get_eligible_skip_voters() -> Array[int]:
	var eligible: Array[int] = []
	for p in NetworkManager.room_players:
		var tm := int(p.get("team", GameConfig.TEAM_SPECTATOR))
		if tm == GameConfig.TEAM_BLUE or tm == GameConfig.TEAM_CORAL or tm == GameConfig.TEAM_REFEREE:
			eligible.append(int(p.get("peerId", -1)))
	return eligible


func get_skip_votes_needed(eligible_count: int) -> int:
	if eligible_count <= 0:
		return 1
	return maxi(1, int(ceil(float(eligible_count) * 0.6)))


func request_local_skip_vote() -> bool:
	if not mc._intro_active or _intro_ending:
		return false
	if not NetworkManager.is_online:
		skip_match_intro(false)
		return true

	var eligible := get_eligible_skip_voters()
	var my_pid := NetworkManager.local_peer_id
	if eligible.size() > 0 and not eligible.has(my_pid):
		# Spectators cannot vote to skip when active human players are present!
		SoundSynth.play_sfx("ui_pop", -6.0, 0.78)
		_refresh_skip_hud_from_state()
		return false

	if NetworkManager.is_host:
		return register_skip_vote(my_pid)

	if not _local_skip_voted:
		_local_skip_voted = true
		SoundSynth.play_sfx("ui_pop", -4.0, 1.08)
		mc._broadcast_event("intro_skip_vote", {"pid": my_pid})
		_refresh_skip_hud_from_state()
	return true


func register_skip_vote(peer_id: int) -> bool:
	if not mc._intro_active or _intro_ending:
		return false
	var eligible := get_eligible_skip_voters()
	if eligible.size() > 0:
		if not eligible.has(peer_id):
			return false
	else:
		# All-bot match with only spectators: allow host to skip
		if peer_id != NetworkManager.host_peer_id and NetworkManager.is_online:
			return false

	_skip_voters[peer_id] = true
	if peer_id == NetworkManager.local_peer_id:
		_local_skip_voted = true
	return _evaluate_skip_votes(true)


func on_roster_changed() -> void:
	if not mc._intro_active or _intro_ending:
		return
	if NetworkManager.is_host:
		_evaluate_skip_votes(true)
	else:
		_refresh_skip_hud_from_state()


func apply_skip_tally(votes: int, needed: int, total: int, voters: Array) -> void:
	_skip_voters.clear()
	for v in voters:
		_skip_voters[int(v)] = true
	_local_skip_voted = _skip_voters.has(NetworkManager.local_peer_id)
	_push_skip_hud(votes, needed, total)


func _evaluate_skip_votes(broadcast: bool) -> bool:
	var eligible := get_eligible_skip_voters()
	var valid_voters: Array[int] = []
	if eligible.size() > 0:
		for pid in _skip_voters.keys():
			if eligible.has(int(pid)):
				valid_voters.append(int(pid))
	else:
		for pid in _skip_voters.keys():
			valid_voters.append(int(pid))
	_skip_voters.clear()
	for pid in valid_voters:
		_skip_voters[pid] = true

	var total := eligible.size()
	var needed := get_skip_votes_needed(total)
	var votes := valid_voters.size()
	_push_skip_hud(votes, needed, total)

	if broadcast and NetworkManager.is_online and NetworkManager.is_host:
		mc._broadcast_event("intro_skip_tally", {
			"votes": votes,
			"needed": needed,
			"total": total,
			"voters": valid_voters,
		})

	if votes >= needed:
		skip_match_intro(true)
		return true
	return false


func _refresh_skip_hud_from_state() -> void:
	var eligible := get_eligible_skip_voters()
	var total := eligible.size()
	var needed := get_skip_votes_needed(total)
	var votes := _skip_voters.size()
	_push_skip_hud(votes, needed, total)


func _push_skip_hud(votes: int, needed: int, total: int) -> void:
	if mc.hud == null or not mc.hud.has_method("set_intro_skip_vote_status"):
		return
	var eligible := get_eligible_skip_voters()
	var is_spec_viewer := NetworkManager.is_online and eligible.size() > 0 and not eligible.has(NetworkManager.local_peer_id)
	mc.hud.set_intro_skip_vote_status(votes, needed, total, _local_skip_voted, is_spec_viewer)


func start_match_intro() -> void:
	mc.phase = mc.Phase.INTRO
	mc._intro_active = true
	mc._intro_elapsed = 0.0
	mc._intro_stage = -1
	_user_looking = false
	_free_yaw = 0.0
	_free_pitch = -0.18
	_intro_ending = false
	_intro_fade_out_t = 0.0
	_post_intro_fade_in_t = 0.0
	_skip_voters.clear()
	_local_skip_voted = false
	mc._intro_targets.clear()
	mc._last_skate_pos.clear()

	if mc._skaters_cache.size() != mc.skaters.size():
		mc._skaters_cache = mc.skaters.values()

	# Reset all arena entrance doors closed at the start of the establishing shot
	if mc.arena != null and mc.arena.has_method("set_door_open"):
		mc.arena.set_door_open(GameConfig.TEAM_REFEREE, 0.0)
		mc.arena.set_door_open(GameConfig.TEAM_CORAL, 0.0)
		mc.arena.set_door_open(GameConfig.TEAM_BLUE, 0.0)

	# Temporarily reveal local skater & ref models so the player visibly skates out in the broadcast!
	if mc.local_player != null and is_instance_valid(mc.local_player) and mc.local_player.avatar != null:
		mc.local_player.avatar.set_first_person(false)
	if mc.referee != null and is_instance_valid(mc.referee) and mc.referee.has_method("_set_first_person_visuals"):
		mc.referee.call("_set_first_person_visuals", false)

	if mc.vr_rig != null and XRManager.is_vr_active():
		mc.vr_rig.activate_camera()
	elif mc.intro_camera != null:
		mc.intro_camera.current = true

	var away_wp: Dictionary = _get_waypoints(GameConfig.TEAM_CORAL)
	var home_wp: Dictionary = _get_waypoints(GameConfig.TEAM_BLUE)
	var ref_wp: Dictionary = _get_waypoints(GameConfig.TEAM_REFEREE)

	# Stage Away (Peach Pops) inside their team tunnel behind the +Z bench and Home (Blue Berries) inside their -Z tunnel!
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
			var st: Vector3 = (away_wp["tunnel"] as Vector3) + Vector3(-float(away_idx) * 0.75, 0.0, 0.0)
			var ed: Vector3 = Vector3(0.0, 0.1, GameConfig.GOAL_LINE_Z - 3.6) if pc.is_goalie else away_spots[away_idx % away_spots.size()]
			var path: Array[Vector3] = [st, away_wp["bench"], away_wp["door"], away_wp["ice"], ed]
			pc.set_spawn(st, -PI * 0.5)
			mc._intro_targets[pc.get_instance_id()] = {
				"node": pc, "start": st, "end": ed, "path": path,
				"team": GameConfig.TEAM_CORAL, "order": away_idx, "yaw": 0.0, "hopped": false
			}
			away_idx += 1
		else:
			var st: Vector3 = (home_wp["tunnel"] as Vector3) + Vector3(-float(home_idx) * 0.75, 0.0, 0.0)
			var ed: Vector3 = Vector3(0.0, 0.1, -(GameConfig.GOAL_LINE_Z - 3.6)) if pc.is_goalie else home_spots[home_idx % home_spots.size()]
			var path: Array[Vector3] = [st, home_wp["bench"], home_wp["door"], home_wp["ice"], ed]
			pc.set_spawn(st, -PI * 0.5)
			mc._intro_targets[pc.get_instance_id()] = {
				"node": pc, "start": st, "end": ed, "path": path,
				"team": GameConfig.TEAM_BLUE, "order": home_idx, "yaw": PI, "hopped": false
			}
			home_idx += 1

	# Stage Referees inside the +X Officials' Tunnel so they skate out FIRST!
	if mc.referee != null and is_instance_valid(mc.referee):
		var ref_start: Vector3 = ref_wp["tunnel"]
		var ref_end := Vector3(2.3, 0.1, 0.0)
		var ref_path: Array[Vector3] = [ref_start, ref_wp["bench"], ref_wp["door"], ref_wp["ice"], ref_end]
		mc.referee.global_position = ref_start
		mc.referee.rotation.y = PI * 0.5
		if mc.referee is CharacterBody3D:
			(mc.referee as CharacterBody3D).velocity = Vector3.ZERO
		mc._intro_targets[mc.referee.get_instance_id()] = {
			"node": mc.referee, "start": ref_start, "end": ref_end, "path": ref_path,
			"team": GameConfig.TEAM_REFEREE, "order": 0, "yaw": PI * 0.5, "hopped": false
		}
		if mc.partner_referee != null and is_instance_valid(mc.partner_referee):
			var pref_start: Vector3 = (ref_wp["tunnel"] as Vector3) + Vector3(1.1, 0.0, -0.3)
			var pref_end := Vector3(4.4, 0.1, -2.6)
			var pref_path: Array[Vector3] = [pref_start, ref_wp["bench"], ref_wp["door"], ref_wp["ice"], pref_end]
			mc.partner_referee.global_position = pref_start
			mc.partner_referee.rotation.y = PI * 0.5
			if mc.partner_referee is CharacterBody3D:
				(mc.partner_referee as CharacterBody3D).velocity = Vector3.ZERO
			mc._intro_targets[mc.partner_referee.get_instance_id()] = {
				"node": mc.partner_referee, "start": pref_start, "end": pref_end, "path": pref_path,
				"team": GameConfig.TEAM_REFEREE, "order": 1, "yaw": PI * 0.5, "hopped": false
			}
		if mc.puck != null and is_instance_valid(mc.puck):
			mc.puck.hold_for_faceoff(mc.referee.call("get_puck_hand_world_pos"))
	elif mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.hold_for_faceoff(Vector3(0.0, 0.16, 0.0))

	if mc.arena != null:
		mc.arena.update_jumbotron(mc.blue_score, mc.coral_score, mc._format_clock(mc.time_remaining))

	enter_intro_stage(0)
	_refresh_skip_hud_from_state()


func skip_match_intro(broadcast: bool = true, immediate: bool = false) -> void:
	if not mc._intro_active:
		return
	if broadcast and NetworkManager.is_online and NetworkManager.is_host:
		mc._broadcast_event("skip_intro", {})

	if immediate or DisplayServer.get_name() == "headless" or XRManager.is_vr_active():
		_finalize_intro_to_faceoff(false)
		return

	if not _intro_ending:
		_intro_ending = true
		_intro_fade_out_t = 0.0


func _finalize_intro_to_faceoff(with_fade_in: bool) -> void:
	mc._intro_active = false
	_intro_ending = false
	_user_looking = false
	mc._intro_targets.clear()
	mc._last_skate_pos.clear()

	# Close all entrance doors cleanly before live play!
	if mc.arena != null and mc.arena.has_method("set_door_open"):
		mc.arena.set_door_open(GameConfig.TEAM_REFEREE, 0.0)
		mc.arena.set_door_open(GameConfig.TEAM_CORAL, 0.0)
		mc.arena.set_door_open(GameConfig.TEAM_BLUE, 0.0)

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

	mc._start_faceoff(Vector3.ZERO, "CENTER ICE")

	if with_fade_in and mc.hud != null and mc.hud.has_method("set_screen_fade"):
		_post_intro_fade_in_t = INTRO_FADE_IN_DUR
		mc.hud.set_screen_fade(1.0)
	elif mc.hud != null and mc.hud.has_method("set_screen_fade"):
		mc.hud.set_screen_fade(0.0)


func step_post_intro_fade(delta: float) -> void:
	if _post_intro_fade_in_t <= 0.0:
		return
	_post_intro_fade_in_t = maxf(0.0, _post_intro_fade_in_t - delta)
	if mc.hud != null and mc.hud.has_method("set_screen_fade"):
		var a := clampf(_post_intro_fade_in_t / INTRO_FADE_IN_DUR, 0.0, 1.0)
		mc.hud.set_screen_fade(a * a)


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
			var role_tag := "YOU: SPECTATOR" if mc.is_spectator else ("YOU: REFEREE" if mc.is_ref_mode else ("YOU: GOALIE" if (mc.local_player != null and mc.local_player.is_goalie) else ("YOU: %s" % (mc.local_player.display_name.to_upper() if mc.local_player != null else "SPECTATOR"))))
			var sub := "FIRST TO %d GOALS   •   %d:00 PERIOD   •   %s" % [score_lim, mins, role_tag]
			mc.hud.set_intro_overlay(true, "TONIGHT'S MATCHUP", "PEACH POPS  (AWAY)   VS   BLUE BERRIES  (HOME)", sub, Color(0.28, 0.88, 1.0))
			SoundSynth.play_sfx("ambient_distant_organ", -5.5, 1.0)
		1:
			# Referees come out FIRST to prepare for the opening face-off!
			if mc.referee != null and is_instance_valid(mc.referee):
				var style_tag := str(mc.active_ref_profile.get("intro_tag", "BALANCED  •  BY THE BOOK"))
				var ref_title := "REFEREE  •  %s (YOU)" % GameConfig.player_name.to_upper() if mc.is_ref_mode else (("HEAD REFEREE  •  %s" % style_tag) if mc.penalties_enabled else "HEAD REFEREE  •  NO RULES (STOPPAGES ONLY)")
				var ref_sub := "OFFICIALS TAKING THE ICE FIRST   •   GETTING READY FOR THE OPENING FACEOFF" if not mc.is_ref_mode else "YOU CALL THE SHOTS!   •   TAKE CENTER ICE FOR THE OPENING DROP"
				mc.hud.set_intro_overlay(true, "TONIGHT'S OFFICIALS", ref_title, ref_sub, Color(1.0, 0.84, 0.24))
				SoundSynth.play_sfx("whistle", -4.5, 1.08)
				SoundSynth.play_sfx_3d("ambient_clap", Vector3(GameConfig.RINK_HALF_WIDTH + 2.0, 3.6, 0.0), -6.0, 1.02, 56.0, 14.0)
			else:
				mc.hud.set_intro_overlay(true, "STREET RULES   •   NO PENALTIES", "OPENING FACEOFF", "FIRST TO %d GOALS WINS — GET READY!" % score_lim, Color(1.0, 0.84, 0.24))
		2:
			var away_roster := format_team_roster_line(GameConfig.TEAM_CORAL)
			mc.hud.set_intro_overlay(true, "VISITING TEAM   •   AWAY", "PEACH POPS", away_roster, GameConfig.TEAM_COLORS[GameConfig.TEAM_CORAL])
			SoundSynth.play_sfx("crowd_ooh", -5.5, 1.05)
			SoundSynth.play_sfx_3d("ambient_clap", Vector3(-GameConfig.RINK_HALF_WIDTH - 2.0, 3.6, 8.0), -6.5, 1.0, 56.0, 14.0)
		3:
			var home_roster := format_team_roster_line(GameConfig.TEAM_BLUE)
			mc.hud.set_intro_overlay(true, "HOME TEAM   •   MAKE SOME NOISE!", "BLUE BERRIES", home_roster, GameConfig.TEAM_COLORS[GameConfig.TEAM_BLUE])
			SoundSynth.play_sfx("crowd_cheer", -1.5, 1.02)
			SoundSynth.play_sfx("organ_charge", -3.0, 1.0)
			if mc.arena != null:
				mc.arena.trigger_crowd_react(3.4)
	_refresh_skip_hud_from_state()


func step_match_intro(delta: float) -> void:
	# Soft fade-out transition into first-person gameplay!
	if _intro_ending:
		_intro_fade_out_t += delta
		var fade_u := clampf(_intro_fade_out_t / INTRO_FADE_OUT_DUR, 0.0, 1.0)
		if mc.hud != null and mc.hud.has_method("set_screen_fade"):
			mc.hud.set_screen_fade(fade_u * fade_u)
		if fade_u >= 1.0:
			_finalize_intro_to_faceoff(true)
		return

	mc._intro_elapsed += delta
	var has_ref: bool = (mc.referee != null and is_instance_valid(mc.referee))
	var ref_end: float = mc.INTRO_REF_END if has_ref else (mc.INTRO_ESTABLISH_END + 0.6)
	var away_end: float = ref_end + (mc.INTRO_AWAY_END - mc.INTRO_REF_END)
	var home_end: float = away_end + (mc.INTRO_HOME_END - mc.INTRO_AWAY_END)

	if mc._intro_elapsed >= home_end:
		skip_match_intro(false)
		return

	var want_stage := 0
	if mc._intro_elapsed >= away_end:
		want_stage = 3
	elif mc._intro_elapsed >= ref_end:
		want_stage = 2
	elif mc._intro_elapsed >= mc.INTRO_ESTABLISH_END:
		want_stage = 1
	if want_stage != mc._intro_stage:
		enter_intro_stage(want_stage)

	# Animate hinged entrance doors smoothly open for each wave as they pour onto the ice!
	if mc.arena != null and mc.arena.has_method("set_door_open"):
		mc.arena.set_door_open(GameConfig.TEAM_REFEREE, _door_curve(mc._intro_elapsed, mc.INTRO_ESTABLISH_END - 0.15, ref_end - 0.45))
		mc.arena.set_door_open(GameConfig.TEAM_CORAL, _door_curve(mc._intro_elapsed, ref_end - 0.15, away_end - 0.25))
		mc.arena.set_door_open(GameConfig.TEAM_BLUE, _door_curve(mc._intro_elapsed, away_end - 0.15, home_end - 0.25))

	# Move Officials in Stage 1, Away team in Stage 2, Home team in Stage 3 — all through tunnels & open doors!
	for key in mc._intro_targets.keys():
		var info: Dictionary = mc._intro_targets[key]
		var n: Node3D = info["node"] as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var team_id: int = int(info["team"])
		var order_idx: int = int(info.get("order", 0))
		var start_t: float = mc.INTRO_ESTABLISH_END
		var move_dur := 2.3
		if team_id == GameConfig.TEAM_REFEREE:
			start_t = mc.INTRO_ESTABLISH_END + float(order_idx) * 0.26
			move_dur = 2.15
		elif team_id == GameConfig.TEAM_CORAL:
			start_t = ref_end + float(order_idx) * 0.22
			move_dur = 2.25
		elif team_id == GameConfig.TEAM_BLUE:
			start_t = away_end + float(order_idx) * 0.22
			move_dur = 2.35

		if mc._intro_elapsed >= start_t:
			var u := clampf((mc._intro_elapsed - start_t) / move_dur, 0.0, 1.0)
			var ease_u := 1.0 - pow(1.0 - u, 2.2)
			var path_pts: Array[Vector3] = info["path"]
			var new_pos := _eval_waypoint_path(path_pts, ease_u, team_id)
			var move_dir := Vector2(new_pos.x - n.global_position.x, new_pos.z - n.global_position.z)
			if move_dir.length_squared() > 0.0004 and u < 0.96:
				var move_yaw := atan2(-move_dir.x, -move_dir.y)
				n.rotation.y = lerp_angle(n.rotation.y, move_yaw, clampf(delta * 9.0, 0.0, 1.0))
			else:
				n.rotation.y = lerp_angle(n.rotation.y, float(info["yaw"]), clampf(delta * 6.0, 0.0, 1.0))
			n.global_position = new_pos
			if n is PlayerController:
				var pc := n as PlayerController
				if pc.avatar != null:
					var intro_spd := move_dir.length() / maxf(delta, 0.005) if u < 0.96 else 0.0
					pc.avatar.update_animation(delta, intro_spd, Vector3.ZERO)
					if u > 0.68 and not bool(info["hopped"]):
						info["hopped"] = true
						pc.avatar.trigger_squash(Vector3(0.80, 1.32, 0.80))
						if team_id == GameConfig.TEAM_BLUE:
							SoundSynth.play_sfx_3d("celly_pop", new_pos, -4.5, randf_range(0.96, 1.10), 42.0, 9.0)
			elif n == mc.referee and mc.puck != null and is_instance_valid(mc.puck):
				mc.puck.set_faceoff_hold_position(mc.referee.call("get_puck_hand_world_pos"))

	# Stamp real skate blade trails only for skaters already on the ice surface!
	var on_ice: Array = []
	var ice_lim := GameConfig.RINK_HALF_WIDTH - 0.15
	for s in mc._skaters_cache:
		var pc := s as PlayerController
		if pc != null and is_instance_valid(pc) and absf(pc.global_position.x) < ice_lim:
			on_ice.append(pc)
	mc._step_skate_trails(on_ice)

	# Smooth broadcast camera choreography across all 4 stages, with free mouse/stick look-around!
	if mc.intro_camera != null:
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
			# Stage 0: Sweeping high establishing shot showcasing the arena & ice surface
			var u := clampf(mc._intro_elapsed / maxf(0.1, mc.INTRO_ESTABLISH_END), 0.0, 1.0)
			var ang := lerpf(-2.45, -0.65, u)
			cam_pos = Vector3(cos(ang) * 16.5, lerpf(11.4, 7.6, u), sin(ang) * 23.5)
			cam_look = Vector3(0.0, 1.4, lerpf(6.0, 0.0, u))
		elif mc._intro_stage == 1:
			# Stage 1: Tracking shot framing the Officials emerging first from the +X tunnel & gate to center ice!
			var u := clampf((mc._intro_elapsed - mc.INTRO_ESTABLISH_END) / maxf(0.2, ref_end - mc.INTRO_ESTABLISH_END), 0.0, 1.0)
			var ref_pos: Vector3 = mc.referee.global_position if (mc.referee != null and is_instance_valid(mc.referee)) else Vector3.ZERO
			cam_pos = Vector3(lerpf(3.2, -5.8, u), lerpf(3.4, 3.0, u), lerpf(-6.8, -5.2, u))
			cam_look = ref_pos.lerp(Vector3(1.5, 1.15, 0.0), 0.25) + Vector3(0.0, 1.1, 0.0)
		elif mc._intro_stage == 2:
			# Stage 2: Low hero angle framing the Peach Pops pouring from their tunnel & open bench door!
			var u := clampf((mc._intro_elapsed - ref_end) / maxf(0.2, away_end - ref_end), 0.0, 1.0)
			cam_pos = Vector3(lerpf(-5.2, 6.4, u), lerpf(3.2, 3.8, u), lerpf(1.2, 13.4, u))
			cam_look = Vector3(lerpf(-12.2, 0.0, u), 1.25, lerpf(4.8, 9.2, u))
		else:
			# Stage 3: Energetic tracking sweep framing the Blue Berries rushing through their bench door to cheers!
			var u := clampf((mc._intro_elapsed - away_end) / maxf(0.2, home_end - away_end), 0.0, 1.0)
			cam_pos = Vector3(lerpf(-5.2, 6.8, u), lerpf(3.1, 3.9, u), lerpf(-1.2, -13.0, u))
			cam_look = Vector3(lerpf(-12.2, 0.0, u), 1.25, lerpf(-4.8, -8.8, u))

		if _user_looking:
			mc.intro_camera.global_position = cam_pos
			mc.intro_camera.global_transform.basis = Basis.from_euler(Vector3(_free_pitch, _free_yaw, 0.0), EULER_ORDER_YXZ)
		else:
			mc.intro_camera.look_at_from_position(cam_pos, cam_look, Vector3.UP)


func _get_waypoints(team_id: int) -> Dictionary:
	if mc.arena != null and mc.arena.has_method("get_intro_waypoints"):
		return mc.arena.get_intro_waypoints(team_id)
	var hw := GameConfig.RINK_HALF_WIDTH
	if team_id == GameConfig.TEAM_REFEREE:
		return {"tunnel": Vector3(hw + 3.2, 0.1, 0.0), "bench": Vector3(hw + 1.4, 0.1, 0.0), "door": Vector3(hw + 0.1, 0.1, 0.0), "ice": Vector3(hw - 1.5, 0.1, 0.0)}
	var z_sign := 1.0 if team_id == GameConfig.TEAM_CORAL else -1.0
	return {"tunnel": Vector3(-hw - 4.8, 0.1, z_sign * 6.2), "bench": Vector3(-hw - 1.5, 0.1, z_sign * 5.0), "door": Vector3(-hw - 0.1, 0.1, z_sign * 4.2), "ice": Vector3(-hw + 1.6, 0.1, z_sign * 4.2)}


func _door_curve(t: float, open_start: float, close_end: float) -> float:
	if t < open_start or t > close_end + 0.45:
		return 0.0
	if t < open_start + 0.32:
		return clampf((t - open_start) / 0.32, 0.0, 1.0)
	if t > close_end:
		return clampf(1.0 - (t - close_end) / 0.45, 0.0, 1.0)
	return 1.0


func _eval_waypoint_path(pts: Array[Vector3], u: float, team_id: int) -> Vector3:
	if pts.size() < 2:
		return pts[0] if pts.size() == 1 else Vector3.ZERO
	var total_len := 0.0
	var seg_lens: Array[float] = []
	for i in range(pts.size() - 1):
		var d := pts[i].distance_to(pts[i + 1])
		seg_lens.append(d)
		total_len += d
	if total_len <= 0.001:
		return pts[pts.size() - 1]
	var target_dist := clampf(u, 0.0, 1.0) * total_len
	var accum := 0.0
	for i in range(seg_lens.size()):
		var sl := seg_lens[i]
		if accum + sl >= target_dist or i == seg_lens.size() - 1:
			var local_u := clampf((target_dist - accum) / maxf(sl, 0.0001), 0.0, 1.0)
			var pos := pts[i].lerp(pts[i + 1], local_u)
			# Add a lively wide hockey loop on the final on-ice segment (ice -> lineup spot)
			if i == seg_lens.size() - 1 and team_id != GameConfig.TEAM_REFEREE:
				var arc_z := sin(local_u * PI) * (1.55 if team_id == GameConfig.TEAM_CORAL else -1.55)
				pos.z += arc_z
			return pos
		accum += sl
	return pts[pts.size() - 1]
