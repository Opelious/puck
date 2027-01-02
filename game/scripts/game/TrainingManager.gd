extends Node
class_name TrainingManager

const TrainingCatalogScript := preload("res://scripts/game/TrainingCatalog.gd")

signal lesson_started(track_id: String, lesson_idx: int, lesson: Dictionary)
signal lesson_completed(track_id: String, lesson_idx: int, lesson: Dictionary)
signal track_completed(track_id: String)

var mc: Node = null # MatchController reference
var guide_ui: CanvasLayer = null

var track_id: String = "general"
var lesson_idx: int = 0
var current_lesson: Dictionary = {}
var progress_count: int = 0
var target_count: int = 1
var lesson_done: bool = false
var _advance_delay: float = -1.0
var _retry_delay: float = -1.0
var _retry_keep_progress: bool = true

# Per-lesson tracking state
var _waypoint_ring: MeshInstance3D = null
var _waypoint_pos: Vector3 = Vector3.ZERO
var _sub_flag_a: bool = false
var _sub_flag_b: bool = false
var _sub_timer: float = 0.0
var _prev_braking: bool = false
var _prev_diving: bool = false
var _prev_poke_anim: float = 0.0
var _prev_shot_time_ms: int = 0
var _prev_good_calls: int = 0
var _prev_bad_calls: int = 0
var _prev_missed_calls: int = 0
var _prev_warnings: int = 0
var _prev_stoppage_stage: int = 0
var _prev_fakeout_anim: float = 0.0
var _prev_saves: int = 0
var _prev_coral_score: int = 0
var _prev_dash_active: bool = false
var _staged_infraction_active: bool = false
var _stage_infraction_timer: float = 0.0


func attach(match_controller: Node, guide_window: CanvasLayer) -> void:
	mc = match_controller
	guide_ui = guide_window
	_build_waypoint_ring()


func _build_waypoint_ring() -> void:
	if mc == null or _waypoint_ring != null:
		return
	_waypoint_ring = MeshInstance3D.new()
	_waypoint_ring.name = "TrainingWaypointRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 1.25
	tm.outer_radius = 1.58
	_waypoint_ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.96, 0.72, 0.88)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_waypoint_ring.material_override = mat
	_waypoint_ring.visible = false
	mc.add_child(_waypoint_ring)


func start_track(tid: String, start_idx: int = 0, show_guide: bool = true) -> void:
	track_id = tid
	var lessons: Array = TrainingCatalogScript.get_lessons(track_id)
	lesson_idx = clampi(start_idx, 0, maxi(0, lessons.size() - 1))
	start_lesson(lesson_idx, show_guide)


func start_lesson(idx: int, show_guide: bool = true) -> void:
	var lessons: Array = TrainingCatalogScript.get_lessons(track_id)
	if lessons.is_empty():
		return
	lesson_idx = clampi(idx, 0, lessons.size() - 1)
	current_lesson = lessons[lesson_idx]
	progress_count = 0
	target_count = maxi(1, int(current_lesson.get("target_count", 1)))
	lesson_done = false
	_advance_delay = -1.0
	_retry_delay = -1.0
	_retry_keep_progress = true
	_sub_flag_a = false
	_sub_flag_b = false
	_sub_timer = 0.0
	_prev_braking = false
	_prev_diving = false
	_prev_poke_anim = 0.0
	_prev_dash_active = false
	_staged_infraction_active = false
	_stage_infraction_timer = 0.6

	if mc != null:
		mc.call("configure_for_training_lesson", current_lesson)
		_setup_lesson_3d_stage()

	if guide_ui != null:
		guide_ui.show_lesson_guide(track_id, lesson_idx, current_lesson, show_guide)
		if show_guide and mc != null:
			mc.call("_set_mouse_captured", false)

	lesson_started.emit(track_id, lesson_idx, current_lesson)


func reset_current_lesson() -> void:
	start_lesson(lesson_idx, false)
	if mc != null:
		mc.call("_show_callout", "DRILL RESET!", Color(0.32, 0.94, 1.0))


func _retry_current_objective(reason_msg: String, keep_progress: bool = true) -> void:
	if lesson_done or _retry_delay > 0.0:
		return
	_retry_delay = 0.95
	_retry_keep_progress = keep_progress
	SoundSynth.play_sfx("ui_pop", -3.5, 0.72)
	if guide_ui != null:
		guide_ui.update_objective_progress(progress_count if keep_progress else 0, target_count, "%s — RESETTING..." % reason_msg)
	if mc != null:
		mc.call("_show_callout", "%s — TRY AGAIN!" % reason_msg, Color(1.0, 0.56, 0.24))


func _execute_objective_retry() -> void:
	var saved_progress := progress_count if _retry_keep_progress else 0
	var keep_two_ref_step := (str(current_lesson.get("id", "")) == "ref_two_ref_system" and _sub_flag_a and _retry_keep_progress)
	_retry_delay = -1.0
	_sub_flag_a = false
	_sub_flag_b = false
	_sub_timer = 0.0
	_prev_braking = false
	_prev_diving = false
	_prev_poke_anim = 0.0
	_prev_dash_active = false
	_staged_infraction_active = false
	_stage_infraction_timer = 0.6
	if mc != null:
		mc.call("configure_for_training_lesson", current_lesson)
		_setup_lesson_3d_stage()
		if keep_two_ref_step:
			# Already passed Partner Ref non-interference lock — jump straight back to the call step!
			mc.call("release_ref_call", 1)
			_sub_flag_a = true
			_stage_infraction_timer = 0.45
	progress_count = mini(saved_progress, maxi(0, target_count - 1))
	if guide_ui != null:
		guide_ui.update_objective_progress(progress_count, target_count, str(current_lesson.get("goal_text", "")))


func advance_to_next_lesson(show_guide: bool = true) -> bool:
	var lessons: Array = TrainingCatalogScript.get_lessons(track_id)
	if lesson_idx + 1 < lessons.size():
		start_lesson(lesson_idx + 1, show_guide)
		return true
	# Finished final lesson in track!
	if guide_ui != null:
		guide_ui.show_track_complete(track_id)
	if mc != null:
		mc.call("_set_mouse_captured", false)
	track_completed.emit(track_id)
	return false


func complete_current_lesson(immediate_advance: bool = false) -> void:
	if lesson_done:
		return
	lesson_done = true
	progress_count = target_count
	var lid := str(current_lesson.get("id", ""))
	if not lid.is_empty():
		GameConfig.mark_tutorial_completed(lid)
	if guide_ui != null:
		guide_ui.update_objective_progress(target_count, target_count, "✓ COMPLETE! ADVANCING...")
	SoundSynth.play_sfx("crowd_cheer", -3.0, 1.08)
	SoundSynth.play_sfx("ui_pop", -1.5, 1.32)
	if mc != null:
		mc.call("_show_callout", "✓ LESSON COMPLETE: %s!" % str(current_lesson.get("title", "")).to_upper(), Color(0.26, 0.98, 0.70))
	lesson_completed.emit(track_id, lesson_idx, current_lesson)
	if immediate_advance:
		advance_to_next_lesson(true)
	else:
		_advance_delay = 1.65


func _increment_progress(status_msg: String = "") -> void:
	if lesson_done:
		return
	progress_count = mini(target_count, progress_count + 1)
	SoundSynth.play_sfx("ui_pop", -2.5, 1.18 + float(progress_count) * 0.08)
	if guide_ui != null:
		guide_ui.update_objective_progress(progress_count, target_count, status_msg)
	if progress_count >= target_count:
		complete_current_lesson(false)


func _set_waypoint(pos: Vector3, col: Color = Color(0.24, 0.96, 0.72, 0.88)) -> void:
	_waypoint_pos = Vector3(pos.x, 0.07, pos.z)
	if _waypoint_ring != null:
		_waypoint_ring.visible = true
		_waypoint_ring.position = _waypoint_pos
		(_waypoint_ring.material_override as StandardMaterial3D).albedo_color = col


func _hide_waypoint() -> void:
	if _waypoint_ring != null:
		_waypoint_ring.visible = false


func _setup_lesson_3d_stage() -> void:
	if mc == null:
		return
	_hide_waypoint()
	var lid := str(current_lesson.get("id", ""))
	var lp: Node3D = mc.get("local_player") as Node3D
	var puck: RigidBody3D = mc.get("puck") as RigidBody3D
	var ref: Node3D = mc.get("referee") as Node3D
	var rstat: Dictionary = mc.get("ref_stats")
	_prev_good_calls = int(rstat.get("good_calls", 0))
	_prev_bad_calls = int(rstat.get("bad_calls", 0))
	_prev_missed_calls = int(rstat.get("missed_calls", 0))
	_prev_warnings = int(rstat.get("warnings_issued", 0))
	_prev_shot_time_ms = int(puck.get("last_shot_time_ms")) if puck != null else 0
	_prev_stoppage_stage = int(mc.get("stoppage_stage"))
	_prev_coral_score = int(mc.get("coral_score"))
	_prev_saves = 0
	_prev_dash_active = false
	_staged_infraction_active = false
	if lp != null:
		var mstats: Dictionary = mc.get("match_stats")
		var row: Dictionary = mstats.get(int(lp.get("player_id")), {})
		_prev_saves = int(row.get("saves", 0))

	match lid:
		"gen_skate_look":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -6.0), PI)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, 12.0))
			_set_waypoint(Vector3(0.0, 0.07, 6.0))
		"gen_hockey_stop", "gen_turbo_boost":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -10.0), PI)
				lp.set("stamina", 2.0)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, 14.0))
		"gen_puck_vision":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, 0.0), PI) # Facing +Z away from puck!
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(2.0, 0.14, -12.0)) # Behind the player!
			_set_waypoint(Vector3(2.0, 0.07, -12.0), Color(0.28, 0.94, 1.0, 0.85))
		"sk_dribble_dangle":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -4.0), PI)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, -2.5))
			_set_waypoint(Vector3(0.0, 0.07, 8.5))
		"sk_poke_check":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -3.5), PI)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, 0.0))
		"sk_charged_shot", "sk_elevate_glass":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, 10.5), PI)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, 11.9))
		"sk_drop_pass_onetimer":
			if lp != null:
				lp.call("set_spawn", Vector3(4.2, 0.1, 13.5), PI)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(4.2, 0.14, 14.9))
		"sk_body_check":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -7.0), PI)
				lp.set("stamina", 2.0)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, 4.0))
		"gl_crease_angle":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -GameConfig.GOAL_LINE_Z + 1.5), PI)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(-4.0, 0.14, -GameConfig.GOAL_LINE_Z + 10.0))
			_set_waypoint(Vector3(-1.55, 0.07, -GameConfig.GOAL_LINE_Z + 1.6), Color(0.32, 0.84, 1.0, 0.88))
		"gl_directional_dive", "gl_stamina_sweat":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -GameConfig.GOAL_LINE_Z + 1.5), PI)
				lp.set("stamina", 2.0)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, -GameConfig.GOAL_LINE_Z + 11.0))
		"gl_cover_puck":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -GameConfig.GOAL_LINE_Z + 1.4), PI)
			if puck != null:
				puck.call("reset_for_faceoff", Vector3(0.0, 0.14, -GameConfig.GOAL_LINE_Z + 2.7))
			_set_waypoint(Vector3(0.0, 0.07, -GameConfig.GOAL_LINE_Z + 2.7), Color(1.0, 0.86, 0.24, 0.88))
		"gl_clear_breakaway":
			if lp != null:
				lp.call("set_spawn", Vector3(0.0, 0.1, -GameConfig.GOAL_LINE_Z + 1.5), PI)
		"ref_vantage_positioning":
			if ref != null:
				ref.global_position = Vector3(2.0, 0.1, 0.0) # Starts in traffic so player skates out to side vantage!
			_set_waypoint(Vector3(13.5, 0.07, 0.0), Color(1.0, 0.86, 0.24, 0.88))
		"ref_stoppage_setup":
			mc.set("phase", 1)
			mc.set("_ref_stoppage_pending", true)
			mc.set("_ref_stoppage_reason", "TRAINING STOPPAGE — BLOW WHISTLE!")
			mc.set("_ref_stoppage_pos", Vector3(6.0, 0.14, 14.0))
			mc.set("_ref_stoppage_timer", 14.0)
			if puck != null:
				puck.call("hold_for_faceoff", Vector3(6.0, 0.14, 14.0))
			if ref != null:
				ref.global_position = Vector3(11.0, 0.1, 6.0)
				var to_p := Vector3(6.0, 0.0, 14.0) - ref.global_position
				var aim_yaw := atan2(-to_p.x, -to_p.z)
				ref.set("look_yaw", aim_yaw)
				ref.set("look_pitch", -0.10)
				ref.rotation.y = aim_yaw
				ref.reset_physics_interpolation()
		"ref_sightline_calls":
			mc.set("phase", 1)
			mc.set("ref_manual_meter", 0.55)
			if ref != null:
				ref.global_position = Vector3(12.0, 0.1, 0.0)
				ref.set("look_yaw", PI * 0.5)
				ref.rotation.y = PI * 0.5
		"ref_manual_whistle_wheel":
			mc.set("phase", 1)
			mc.set("ref_manual_meter", 1.0)
			if ref != null:
				ref.global_position = Vector3(10.0, 0.1, 0.0)
				ref.set("look_yaw", PI * 0.5)
				ref.rotation.y = PI * 0.5
			# Seed a recent unseen tripping so any valid Tripping call earns Fast Regen!
			var sks: Array = (mc.get("skaters") as Dictionary).values()
			for s in sks:
				if not bool(s.get("is_goalie")):
					var buf: Array = mc.get("_recent_unseen_infractions")
					buf.append({"type": "TRIPPING", "offender": s, "timer": 30.0})
					break
		"ref_two_ref_system":
			mc.set("phase", 1)
			mc.set("ref_manual_meter", 0.45)
			if ref != null:
				ref.global_position = Vector3(13.5, 0.1, 2.0)
				ref.set("look_yaw", PI * 0.5)
				ref.rotation.y = PI * 0.5
			# Stage Partner Ref (REF 2) making an active call for 2.2s so player experiences Non-Interference first!
			mc.call("claim_ref_call", 1, "penalty", 2.2)
			_sub_flag_a = false # True once partner call lock clears


func step_training(delta: float) -> void:
	if mc == null or current_lesson.is_empty():
		return
	if guide_ui != null and guide_ui.is_guide_open:
		return

	if _waypoint_ring != null and _waypoint_ring.visible:
		var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.08
		_waypoint_ring.scale = Vector3(pulse, 1.0, pulse)

	if lesson_done:
		if _advance_delay > 0.0:
			_advance_delay -= delta
			if _advance_delay <= 0.0:
				advance_to_next_lesson(true)
		return

	if _retry_delay > 0.0:
		_retry_delay -= delta
		if _retry_delay <= 0.0:
			_execute_objective_retry()
		return

	var lid := str(current_lesson.get("id", ""))
	var lp: Node3D = mc.get("local_player") as Node3D
	var puck: RigidBody3D = mc.get("puck") as RigidBody3D
	var ref: Node3D = mc.get("referee") as Node3D

	match lid:
		"gen_skate_look":
			if lp != null:
				var d := Vector2(lp.global_position.x - _waypoint_pos.x, lp.global_position.z - _waypoint_pos.z).length()
				if d <= 2.3:
					_increment_progress("Reached marker!")

		"gen_hockey_stop":
			if lp != null:
				var snow: Node = lp.get("snow_particles")
				var is_braking := snow != null and bool(snow.get("emitting"))
				if is_braking and not _prev_braking:
					_increment_progress("Sharp Hockey Stop!")
				_prev_braking = is_braking

		"gen_turbo_boost":
			if lp != null:
				var t_on := bool(lp.get("turbo_active"))
				var stam := float(lp.get("stamina"))
				if t_on and stam < 1.75:
					_sub_flag_a = true
					if guide_ui != null:
						guide_ui.update_objective_progress(0, 1, "Nice boost! Now release Shift to recharge...")
				elif _sub_flag_a and not t_on and stam >= 1.85:
					_increment_progress("Turbo boosted & recharged!")

		"gen_puck_vision":
			if lp != null and puck != null:
				if lp.global_position.distance_to(puck.global_position) <= 2.2 or int(puck.get("last_touch_id")) == int(lp.get("player_id")):
					_increment_progress("Puck located!")

		"sk_dribble_dangle":
			if lp != null and puck != null:
				if bool(lp.get("_free_stick_active")) and lp.global_position.distance_to(puck.global_position) <= 3.2:
					_sub_flag_a = true
					if guide_ui != null:
						guide_ui.update_objective_progress(0, 1, "Slick dangle! Carry puck into the glowing ring!")
				var d_ring := Vector2(puck.global_position.x - _waypoint_pos.x, puck.global_position.z - _waypoint_pos.z).length()
				if _sub_flag_a and d_ring <= 3.0:
					_increment_progress("Dangled into the zone!")
				elif not _sub_flag_a and d_ring <= 2.6:
					_retry_current_objective("HOLD [RMB / LT] TO DANGLE BEFORE THE RING", false)
				elif lp.global_position.distance_to(puck.global_position) > 10.5 and puck.linear_velocity.length() > 3.5:
					_retry_current_objective("LOST THE PUCK", false)

		"sk_poke_check":
			if lp != null and puck != null:
				var stick: Node = lp.get("stick")
				var pa := float(stick.get("_poke_anim")) if stick != null else 0.0
				if pa > 0.35 and _prev_poke_anim <= 0.35 and lp.global_position.distance_to(puck.global_position) <= 3.6:
					_increment_progress("Clean Poke Check!")
				elif lp.global_position.distance_to(puck.global_position) > 13.0:
					_retry_current_objective("PUCK GOT AWAY", true)
				_prev_poke_anim = pa

		"sk_charged_shot":
			if lp != null and puck != null:
				var st_ms := int(puck.get("last_shot_time_ms"))
				var pspd := puck.linear_velocity.length()
				var touched_me := int(puck.get("last_touch_id")) == int(lp.get("player_id"))
				if (st_ms != _prev_shot_time_ms or (pspd > 15.0 and _sub_timer <= 0.0)) and touched_me:
					_prev_shot_time_ms = st_ms
					_sub_timer = 0.8
					_increment_progress("Rocket charged shot!")
					if not lesson_done:
						puck.call("reset_for_faceoff", lp.global_position - lp.global_transform.basis.z * 1.4 + Vector3(0.0, 0.14, 0.0))
				elif _sub_timer <= 0.0 and touched_me and lp.global_position.distance_to(puck.global_position) > 7.5:
					_retry_current_objective("HOLD LMB LONGER FOR A CHARGED SHOT", true)
				if _sub_timer > 0.0:
					_sub_timer -= delta

		"sk_elevate_glass":
			if lp != null and puck != null:
				var touched_me := int(puck.get("last_touch_id")) == int(lp.get("player_id"))
				if bool(lp.get("input_aim_high")) and puck.linear_velocity.y > 2.4 and touched_me and _sub_timer <= 0.0:
					_sub_timer = 0.9
					_increment_progress("Top-shelf elevated shot!")
					if not lesson_done:
						puck.call("reset_for_faceoff", lp.global_position - lp.global_transform.basis.z * 1.4 + Vector3(0.0, 0.14, 0.0))
				elif _sub_timer <= 0.0 and touched_me and lp.global_position.distance_to(puck.global_position) > 7.5:
					_retry_current_objective("HOLD [SPACE / E] TO ELEVATE THE SHOT", true)
				if _sub_timer > 0.0:
					_sub_timer -= delta

		"sk_drop_pass_onetimer":
			if lp != null and puck != null:
				var did_drop := bool(lp.get("input_drop_pass")) and lp.global_position.distance_to(puck.global_position) <= 3.0
				var did_ot := int(puck.get("last_touch_id")) == int(lp.get("player_id")) and puck.linear_velocity.length() > 14.0 and int(puck.get("prev_touch_id")) >= 0
				if did_drop or did_ot:
					_increment_progress("Crisp team play complete!")
				elif int(mc.get("phase")) == 2 or lp.global_position.distance_to(puck.global_position) > 15.0:
					_retry_current_objective("MISSED THE DROP PASS / ONE-TIMER", false)

		"sk_faceoff_rps":
			if int(mc.get("_local_faceoff_move")) != 0:
				_sub_flag_a = true
			if int(mc.get("phase")) == 1:
				if _sub_flag_a:
					_increment_progress("Faceoff executed!")
				else:
					_retry_current_objective("MISSED THE FACEOFF MOVE", false)

		"sk_body_check":
			if lp != null:
				var mstats: Dictionary = mc.get("match_stats")
				var row: Dictionary = mstats.get(int(lp.get("player_id")), {})
				if int(row.get("hits", 0)) >= 1:
					_increment_progress("Solid body check landed!")
				else:
					var dash_now := float(lp.get("dash_timer")) > 0.02
					if _prev_dash_active and not dash_now:
						_sub_timer = 0.55
					_prev_dash_active = dash_now
					if _sub_timer > 0.0:
						_sub_timer -= delta
						if _sub_timer <= 0.0:
							_retry_current_objective("MISSED THE BODY CHECK", false)

		"gl_crease_angle":
			if lp != null:
				var d := Vector2(lp.global_position.x - _waypoint_pos.x, lp.global_position.z - _waypoint_pos.z).length()
				if d <= 1.25:
					_increment_progress("Post squared up!")
					if not lesson_done:
						_set_waypoint(Vector3(1.55, 0.07, -GameConfig.GOAL_LINE_Z + 1.6), Color(0.32, 0.84, 1.0, 0.88))

		"gl_directional_dive":
			if lp != null:
				var diving := float(lp.get("goalie_dive_timer")) > 0.05
				if diving and not _prev_diving:
					_increment_progress("Directional dive!")
				_prev_diving = diving

		"gl_cover_puck":
			if int(mc.get("phase")) == 4 or bool(mc.get("_ref_stoppage_pending")) or (lp != null and bool(lp.get("input_cover_puck"))):
				_increment_progress("Puck smothered & frozen!")
			elif lp != null and puck != null and lp.global_position.distance_to(puck.global_position) > 6.5:
				_retry_current_objective("PUCK LEFT CREASE — PRESS [F / Q] TO COVER", false)

		"gl_stamina_sweat":
			if lp != null:
				var ratio := float(lp.call("get_stamina_ratio"))
				if ratio <= 0.32:
					_sub_flag_a = true
					if guide_ui != null:
						guide_ui.update_objective_progress(0, 1, "Exhausted! Pause in crease to recover >50%...")
				elif _sub_flag_a and ratio >= 0.50:
					_increment_progress("Stamina managed & recovered!")

		"gl_clear_breakaway":
			if lp != null:
				var mstats: Dictionary = mc.get("match_stats")
				var row: Dictionary = mstats.get(int(lp.get("player_id")), {})
				var cur_sv := int(row.get("saves", 0))
				var cur_coral := int(mc.get("coral_score"))
				if cur_sv > _prev_saves:
					_prev_saves = cur_sv
					_increment_progress("Clean save!")
				elif cur_coral > _prev_coral_score or int(mc.get("phase")) == 2:
					_prev_coral_score = cur_coral
					_retry_current_objective("GOAL ALLOWED", true)
				elif puck != null and int(puck.get("last_touch_id")) == int(lp.get("player_id")) and puck.linear_velocity.length() > 10.0 and _sub_timer <= 0.0:
					_sub_timer = 1.2
					_increment_progress("Rebound cleared!")
				if _sub_timer > 0.0:
					_sub_timer -= delta

		"ref_vantage_positioning":
			if ref != null and puck != null:
				var dist_p := ref.global_position.distance_to(puck.global_position)
				var clear_vantage := (not bool(mc.get("ref_in_traffic"))) and dist_p >= 8.5 and dist_p <= 28.0
				if clear_vantage:
					_sub_timer += delta
					if guide_ui != null:
						guide_ui.update_objective_progress(0, 1, "Great vantage! Hold steady (%.1f / 2.5s)" % minf(_sub_timer, 2.5))
					if _sub_timer >= 2.5:
						_increment_progress("Vantage mastery!")
				else:
					_sub_timer = maxf(0.0, _sub_timer - delta * 0.5)

		"ref_faceoff_drop":
			if ref != null:
				var rstat_fo: Dictionary = mc.get("ref_stats")
				var fa := float(ref.get("_fakeout_anim"))
				if fa > 0.2 and _prev_fakeout_anim <= 0.2:
					_sub_flag_a = true
					if guide_ui != null:
						guide_ui.update_objective_progress(0, 1, "Fakeout! Now drop the puck [LMB / Space]!")
				_prev_fakeout_anim = fa
				var dropped_or_live := bool(mc.get("_faceoff_dropping")) or int(mc.get("phase")) == 1
				if int(rstat_fo.get("missed_calls", 0)) > _prev_missed_calls:
					_retry_current_objective("TOO SLOW ON THE DROP", false)
				elif dropped_or_live:
					if _sub_flag_a:
						_increment_progress("Clean faceoff drop!")
					else:
						_retry_current_objective("PUMP A FAKEOUT [RMB] BEFORE DROPPING", false)

		"ref_stoppage_setup":
			var stg := int(mc.get("stoppage_stage"))
			var rstat_st: Dictionary = mc.get("ref_stats")
			if int(rstat_st.get("bad_calls", 0)) > _prev_bad_calls:
				_retry_current_objective("WRONG FACEOFF CIRCLE", false)
			elif int(rstat_st.get("missed_calls", 0)) > _prev_missed_calls:
				_retry_current_objective("MISSED STOPPAGE TIMING", false)
			elif stg == 1 and not _sub_flag_a:
				_sub_flag_a = true
				if guide_ui != null:
					guide_ui.update_objective_progress(0, 1, "Sharp whistle! Skate to puck to retrieve it!")
			elif stg == 2 and not _sub_flag_b:
				_sub_flag_b = true
				if guide_ui != null:
					guide_ui.update_objective_progress(0, 1, "Puck retrieved! Skate into the correct faceoff circle!")
			elif (stg == 3 or (stg == 0 and _sub_flag_b)) and _sub_flag_b:
				_increment_progress("Stoppage & faceoff dot set!")
			_prev_stoppage_stage = stg

		"ref_sightline_calls":
			_stage_infraction_timer -= delta
			var seen: Dictionary = mc.get("_seen_infraction")
			var rstat: Dictionary = mc.get("ref_stats")
			if not seen.is_empty():
				_staged_infraction_active = true
			if int(rstat.get("good_calls", 0)) > _prev_good_calls or int(rstat.get("warnings_issued", 0)) > _prev_warnings:
				_increment_progress("Clean sightline call!")
			elif int(rstat.get("bad_calls", 0)) > _prev_bad_calls:
				_retry_current_objective("BAD CALL", false)
			elif _staged_infraction_active and seen.is_empty():
				_retry_current_objective("MISSED THE INFRACTION CALL", false)
			elif seen.is_empty() and _stage_infraction_timer <= 0.0:
				_stage_infraction_timer = 4.5
				_stage_demo_infraction_in_front_of_ref()

		"ref_manual_whistle_wheel":
			var stg_mw := int(mc.get("stoppage_stage"))
			var rstat_mw: Dictionary = mc.get("ref_stats")
			if stg_mw == 4:
				_sub_flag_a = true
				if guide_ui != null:
					guide_ui.update_objective_progress(0, 1, "Whistle blown! Aim at offender -> LMB / Hold RMB Penalty Wheel!")
			if _sub_flag_a and (int(rstat_mw.get("good_calls", 0)) > _prev_good_calls or not (mc.get("penalty_box_timers") as Dictionary).is_empty()):
				_increment_progress("Manual whistle & Penalty Wheel mastered!")
			elif int(rstat_mw.get("bad_calls", 0)) > _prev_bad_calls:
				_retry_current_objective("INCORRECT PENALTY CALL", false)
			elif _sub_flag_a and stg_mw != 4:
				_retry_current_objective("MISSED PENALTY WHEEL SELECTION", false)
			elif not _sub_flag_a and float(mc.get("ref_manual_meter")) < 0.98 and not bool(mc.get("_ref_whistle_holding")):
				_retry_current_objective("LOST 100% AUTHORITY BEFORE WHISTLE", false)

		"ref_two_ref_system":
			var lock_ref := int(mc.get("active_call_ref_idx"))
			if not _sub_flag_a:
				if lock_ref == 1:
					if guide_ui != null:
						guide_ui.update_objective_progress(0, 1, "Partner REF 2 is calling — stand by (zero interference!)")
				else:
					_sub_flag_a = true
					_staged_infraction_active = false
					_stage_demo_infraction_in_front_of_ref()
					if guide_ui != null:
						guide_ui.update_objective_progress(0, 1, "Call lock clear! Make 1 clean call [LMB / Q] to lift Shared Unit!")
			else:
				_stage_infraction_timer -= delta
				var seen2: Dictionary = mc.get("_seen_infraction")
				var rstat2: Dictionary = mc.get("ref_stats")
				if not seen2.is_empty():
					_staged_infraction_active = true
				if int(rstat2.get("good_calls", 0)) > _prev_good_calls or int(rstat2.get("warnings_issued", 0)) > _prev_warnings:
					_increment_progress("5v5 Two-Referee Crew mastered!")
				elif int(rstat2.get("bad_calls", 0)) > _prev_bad_calls:
					_retry_current_objective("BAD CALL", true)
				elif _staged_infraction_active and seen2.is_empty():
					_retry_current_objective("MISSED THE CALL", true)
				elif seen2.is_empty() and _stage_infraction_timer <= 0.0:
					_stage_infraction_timer = 4.5
					_stage_demo_infraction_in_front_of_ref()


func _stage_demo_infraction_in_front_of_ref() -> void:
	if mc == null:
		return
	var ref: Node3D = mc.get("referee") as Node3D
	if ref == null or not is_instance_valid(ref):
		return
	var sks: Array = (mc.get("skaters") as Dictionary).values()
	var off: Node3D = null
	var vic: Node3D = null
	for s in sks:
		if not bool(s.get("is_goalie")) and not bool(s.get("in_penalty_box")):
			if off == null:
				off = s
			elif int(s.get("team")) != int(off.get("team")):
				vic = s
				break
	if off != null:
		var fwd: Vector3 = ref.call("get_look_forward")
		var spot: Vector3 = GameConfig.clamp_point_inside_rink(ref.global_position + Vector3(fwd.x, 0.0, fwd.z).normalized() * 11.0, 2.2)
		off.global_position = Vector3(spot.x, 0.1, spot.z)
		if vic != null:
			vic.global_position = Vector3(spot.x + 1.1, 0.1, spot.z)
		mc.call("_on_infraction_committed", "TRIPPING", off, vic, spot)
