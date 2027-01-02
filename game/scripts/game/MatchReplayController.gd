class_name MatchReplayController
extends RefCounted

# Instant goal replay ring-buffer recording, slow-motion broadcast playback, and transition out of replay.

var mc


func _init(controller) -> void:
	mc = controller


func record_replay_frame(delta: float, skater_list: Array) -> void:
	mc._replay_sample_accum += delta
	if mc._replay_sample_accum < mc.REPLAY_SAMPLE_INTERVAL:
		return
	mc._replay_sample_accum = 0.0
	if mc.puck == null or not is_instance_valid(mc.puck):
		return

	var sk_map: Dictionary = {}
	for s in skater_list:
		var pc := s as PlayerController
		if pc == null or not is_instance_valid(pc):
			continue
		sk_map[pc.player_id] = [
			pc.global_position,
			pc.look_yaw,
			pc.stick.charge_amount if pc.stick != null else 0.0,
		]
	var frame := {
		"puck_pos": mc.puck.global_position,
		"puck_rot": mc.puck.rotation,
		"puck_power": mc.puck.is_power_shot,
		"skaters": sk_map,
	}
	if mc.referee != null and is_instance_valid(mc.referee):
		frame["ref_pos"] = mc.referee.global_position
		frame["ref_yaw"] = float(mc.referee.get("look_yaw"))
	mc._replay_frames.append(frame)
	if mc._replay_frames.size() > mc.REPLAY_MAX_FRAMES:
		mc._replay_frames.pop_front()


func begin_goal_replay() -> bool:
	if mc._replay_clip.size() < 12 or mc.replay_camera == null:
		return false
	mc._replay_active = true
	# Play the final ~2.5s (75 frames) leading into the goal!
	var keep := mini(mc._replay_clip.size(), 75)
	if keep < mc._replay_clip.size():
		mc._replay_clip = mc._replay_clip.slice(mc._replay_clip.size() - keep, mc._replay_clip.size())
	mc._replay_cursor = 0.0
	mc._replay_orbit_angle = 0.0
	mc._clear_spectator_fp_hide()
	if mc.puck != null and is_instance_valid(mc.puck):
		mc._replay_saved_puck_pos = mc.puck.global_position
		mc.puck.freeze = true
	# Show local player's full bubbly avatar in 3rd person during the replay!
	if mc.local_player != null and is_instance_valid(mc.local_player) and mc.local_player.avatar != null:
		mc.local_player.avatar.set_first_person(false)
	mc.replay_camera.current = true
	if mc.hud != null:
		mc.hud.set_replay_ui(true, mc._replay_scorer_text, false)
	return true


func step_goal_replay(delta: float) -> void:
	if not mc._replay_active or mc._replay_clip.is_empty():
		end_goal_replay()
		finish_goal_celebration_transition()
		return

	var total_f := float(mc._replay_clip.size() - 1)
	var progress := clampf(mc._replay_cursor / maxf(1.0, total_f), 0.0, 1.0)
	# Dramatic variable speed: crisp 0.85x buildup -> 0.36x slow-mo for the final shot & goal impact!
	var in_slowmo := progress >= 0.62
	var speed_mult := 0.36 if in_slowmo else 0.85
	mc._replay_cursor += delta * (1.0 / mc.REPLAY_SAMPLE_INTERVAL) * speed_mult
	mc._replay_orbit_angle += delta * (0.28 if in_slowmo else 0.45)

	if mc.hud != null:
		mc.hud.set_replay_ui(true, mc._replay_scorer_text, in_slowmo)

	if mc._replay_cursor >= total_f + 9.0:
		# Brief ~0.35s dramatic freeze-frame right on the goal before cutting back!
		end_goal_replay()
		finish_goal_celebration_transition()
		return

	var f_clamped := clampf(mc._replay_cursor, 0.0, total_f)
	var idx0 := int(floor(f_clamped))
	var idx1 := mini(mc._replay_clip.size() - 1, idx0 + 1)
	var t := f_clamped - float(idx0)
	var fa: Dictionary = mc._replay_clip[idx0]
	var fb: Dictionary = mc._replay_clip[idx1]

	var puck_pos: Vector3 = (fa["puck_pos"] as Vector3).lerp(fb["puck_pos"] as Vector3, t)
	if mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.freeze = true
		mc.puck.global_position = puck_pos
		mc.puck.rotation = (fa["puck_rot"] as Vector3).lerp(fb["puck_rot"] as Vector3, t)
		mc.puck.is_power_shot = bool(fa.get("puck_power", false))

	var sk_a: Dictionary = fa["skaters"]
	var sk_b: Dictionary = fb["skaters"]
	for pid in sk_a.keys():
		if not mc.skaters.has(pid) or not is_instance_valid(mc.skaters[pid]):
			continue
		var pc: PlayerController = mc.skaters[pid]
		var arr_a: Array = sk_a[pid]
		var arr_b: Array = sk_b.get(pid, arr_a)
		pc.global_position = (arr_a[0] as Vector3).lerp(arr_b[0] as Vector3, t)
		var yaw_interp := lerp_angle(float(arr_a[1]), float(arr_b[1]), t)
		pc.look_yaw = yaw_interp
		pc.rotation.y = yaw_interp

	if mc.referee != null and is_instance_valid(mc.referee) and fa.has("ref_pos"):
		mc.referee.global_position = (fa["ref_pos"] as Vector3).lerp(fb.get("ref_pos", fa["ref_pos"]) as Vector3, t)
		var ry := lerp_angle(float(fa.get("ref_yaw", 0.0)), float(fb.get("ref_yaw", 0.0)), t)
		mc.referee.rotation.y = ry

	# Broadcast angled camera perched near the goal corner tracking the puck smoothly!
	if mc.replay_camera != null:
		var goal_sign := 1.0 if mc._replay_goal_pos.z >= 0.0 else -1.0
		var side_x := (8.5 if puck_pos.x <= 0.0 else -8.5)
		var cam_pos := Vector3(
			side_x + sin(mc._replay_orbit_angle) * 2.2,
			4.4 - (0.8 if in_slowmo else 0.0),
			mc._replay_goal_pos.z - goal_sign * (8.2 + cos(mc._replay_orbit_angle) * 1.4)
		)
		cam_pos = GameConfig.clamp_point_inside_rink(cam_pos, 1.2)
		var look_pt := puck_pos.lerp(mc._replay_goal_pos + Vector3(0.0, 0.75, 0.0), 0.35 if in_slowmo else 0.20)
		mc.replay_camera.look_at_from_position(cam_pos, look_pt, Vector3.UP)


func end_goal_replay() -> void:
	if not mc._replay_active:
		return
	mc._replay_active = false
	mc._replay_pending = false
	mc._replay_clip.clear()
	mc._replay_frames.clear()
	if mc.puck != null and is_instance_valid(mc.puck):
		mc.puck.freeze = false
		mc.puck.global_position = mc._replay_saved_puck_pos
	if mc.local_player != null and is_instance_valid(mc.local_player):
		if mc.local_player.avatar != null:
			mc.local_player.avatar.set_first_person(not GameConfig.third_person_camera)
		if mc.local_player.camera != null:
			mc.local_player.camera.current = true
	elif mc.is_ref_mode and mc.referee != null and is_instance_valid(mc.referee):
		var rcam := mc.referee.get("camera") as Camera3D
		if rcam != null:
			rcam.current = true
	elif mc.spectator_camera != null:
		mc.spectator_camera.current = true
	if mc.hud != null:
		mc.hud.set_replay_ui(false)


func finish_goal_celebration_transition() -> void:
	var limit := int(GameConfig.match_settings.get("score_limit", 5))
	if mc.is_free_skate and mc.practice_as_goalie:
		mc.phase = mc.Phase.PLAYING
		mc._start_practice_goalie_rep()
	elif mc.is_free_skate and mc.practice_drill == "breakaway":
		mc.phase = mc.Phase.PLAYING
		mc._start_practice_breakaway_rep()
	elif mc.is_free_skate and mc.practice_drill == "faceoff_lab":
		mc._start_next_faceoff_lab_rep()
	elif not mc.is_free_skate and (mc.is_overtime or mc.blue_score >= limit or mc.coral_score >= limit):
		mc._end_match()
	elif mc.referee != null and is_instance_valid(mc.referee):
		# Continuous 1st-person match flow: ref retrieves the puck & brings it to Center Ice while skaters glide back!
		mc._enter_live_stoppage_setup("CENTER ICE FACEOFF", mc._last_goal_pos, Vector3.ZERO, "CENTER ICE")
	else:
		# No-Ref arcade mode: drop puck smoothly at Center Ice without ever teleporting players!
		mc._start_faceoff(Vector3.ZERO, "CENTER ICE", true, {}, true)
