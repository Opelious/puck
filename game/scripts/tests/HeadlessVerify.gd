extends SceneTree

const VoiceCodec := preload("res://scripts/game/VoiceCodec.gd")

# Run with: godot --headless --path game -s res://scripts/tests/HeadlessVerify.gd

func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	print("=== PUCK POP! Headless Verification ===")

	var net: Node = root.get_node("NetworkManager")
	var cfg: Node = root.get_node("GameConfig")

	# 1. Verify Main scene loads cleanly
	var main_packed: PackedScene = load("res://scenes/Main.tscn")
	if main_packed == null:
		push_error("Failed to load res://scenes/Main.tscn")
		quit(1)
		return

	var main_node: Node = main_packed.instantiate()
	root.add_child(main_node)
	await process_frame
	print("[OK] Main.tscn instantiated and MainMenu active")

	# 2. Switch to LobbyUI and verify Start Match button fits within viewport bounds + Referees column assignment
	net.call("start_offline_session")
	main_node.call("show_lobby")
	await process_frame
	await process_frame
	var lobby_view: Control = main_node.get("_current_view") as Control
	var lobby_start_btn: Button = lobby_view.get("_start_btn") as Button if lobby_view != null else null
	var vp_size: Vector2 = root.get_visible_rect().size
	var rules_panel: Control = lobby_view.find_child("MatchRulesPanel", true, false) as Control if lobby_view != null else null
	if lobby_start_btn == null or lobby_start_btn.get_global_rect().end.y > vp_size.y + 1.0:
		push_error("LobbyUI Start Match button is cut off below viewport (btn_end_y=%.1f, vp_h=%.1f)" % [lobby_start_btn.get_global_rect().end.y if lobby_start_btn != null else -1.0, vp_size.y])
		quit(28)
		return
	if rules_panel == null or rules_panel.get_global_rect().end.x > vp_size.x + 1.0:
		push_error("LobbyUI Match Rules panel is cut off horizontally (rules_end_x=%.1f, vp_w=%.1f)" % [rules_panel.get_global_rect().end.x if rules_panel != null else -1.0, vp_size.x])
		quit(32)
		return
	var ref_col: Control = lobby_view.get("_ref_column") as Control
	var ref_list: VBoxContainer = lobby_view.get("_ref_list") as VBoxContainer
	if ref_col == null or not ref_col.visible or ref_list == null:
		push_error("Expected visible Referees column in LobbyUI when refs are enabled")
		quit(29)
		return
	if not bool(net.call("host_assign_ref", int(net.get("local_peer_id")), true)):
		push_error("Expected host_assign_ref(local_peer_id, true) to succeed")
		quit(30)
		return
	await process_frame
	var moved_to_ref_col := false
	for child in ref_list.get_children():
		if child is PanelContainer:
			moved_to_ref_col = true
			break
	if not moved_to_ref_col or int((net.call("get_local_player_entry") as Dictionary).get("team", -1)) != int(cfg.get("TEAM_REFEREE")):
		push_error("Expected player to move into Referees column when assigned as ref")
		quit(31)
		return
	# Restore to Blue team before launching default 3v3 skater match
	net.call("set_local_meta", int(cfg.get("TEAM_BLUE")), true, 0, false)
	await process_frame
	print("[OK] LobbyUI instantiated (Start Match visible at y=%.0f/%.0f, Match Rules x=%.0f/%.0f, Make Ref moves player to Referees column)" % [lobby_start_btn.get_global_rect().end.y, vp_size.y, rules_panel.get_global_rect().end.x, vp_size.x])

	# 3. Launch offline default 3v3 + goalies MatchController
	net.call("start_offline_session")
	cfg.match_settings["mode"] = "quick"
	cfg.match_settings["team_size"] = 3
	cfg.match_settings["bots_per_team"] = 2
	cfg.match_settings["fill_bots"] = true
	cfg.match_settings["goalie_bots"] = true
	main_node.call("show_match")
	await process_frame

	var mc: Node = main_node.get_node_or_null("MatchController")
	if mc == null:
		push_error("MatchController failed to mount")
		quit(2)
		return

	var skaters_dict: Dictionary = mc.get("skaters")
	var blue_skaters := 0
	var coral_skaters := 0
	var goalies := 0
	for s in skaters_dict.values():
		if bool(s.get("is_goalie")):
			goalies += 1
		elif int(s.get("team")) == 0:
			blue_skaters += 1
		else:
			coral_skaters += 1
	if skaters_dict.size() != 8 or blue_skaters != 3 or coral_skaters != 3 or goalies != 2:
		push_error("Expected default 3v3 + 2 goalies (8 total), got total=%d blue=%d coral=%d goalies=%d" % [skaters_dict.size(), blue_skaters, coral_skaters, goalies])
		quit(3)
		return
	print("[OK] MatchController spawned %d skaters (3v3 skaters + 2 goalies)" % skaters_dict.size())

	# Verify controller InputMap bindings are registered
	for act in ["pause", "move_forward", "move_back", "move_left", "move_right", "shoot", "aim_high", "free_stick", "crouch", "dash", "poke_check", "call_pass", "toggle_camera"]:
		var has_joy := false
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				has_joy = true
				break
		if not has_joy:
			push_error("Missing controller binding for action: %s" % act)
			quit(7)
			return
	print("[OK] Controller InputMap bindings verified across all actions")

	# Verify HUD non-interactive controls (including center crosshair) ignore mouse input
	var hud_node: Node = mc.get_node_or_null("MatchHUD")
	var hud_root: Node = hud_node.get_node_or_null("HudRoot") if hud_node != null else null
	if hud_root == null or not _all_controls_ignore_mouse(hud_root):
		push_error("MatchHUD HudRoot contains a Control that does not ignore mouse events")
		quit(8)
		return
	print("[OK] MatchHUD mouse_filter verified (crosshair & panels ignore mouse)")

	# Verify mouse look updates head yaw & pitch cleanly
	var lp: Node = mc.get_node_or_null("Skater_1")
	if lp == null:
		lp = mc.get("local_player")
	var start_yaw: float = float(lp.get("look_yaw"))
	var start_pitch: float = float(lp.get("look_pitch"))
	lp.call("apply_mouse_look", Vector2(120.0, -60.0))
	await physics_frame
	if is_equal_approx(float(lp.get("look_yaw")), start_yaw) or is_equal_approx(float(lp.get("look_pitch")), start_pitch):
		push_error("Mouse look did not update look_yaw/look_pitch")
		quit(9)
		return
	print("[OK] Mouse look verified (yaw/pitch update cleanly)")

	# Skip countdown (Phase.PLAYING == 1) to test live skating, shooting, and bot AI
	mc.set("phase", 1)
	for i in range(45):
		await physics_frame

	# Verify local player can fire a charged shot on the puck
	lp = mc.get("local_player")
	var puck: RigidBody3D = mc.get("puck")
	if lp == null or lp.get("stick") == null or puck == null:
		push_error("Missing local_player, stick, or puck")
		quit(4)
		return

	# Verify quick tap Shoot without puck triggers Poke Check, while holding Shoot charges a one-timer windup
	lp.call("set_spawn", Vector3(0.0, 0.1, -5.0), PI)
	puck.call("reset_for_faceoff", Vector3(0.0, 0.18, 12.0)) # Far from player
	var stick_node: Node = lp.get("stick")
	Input.action_press("shoot")
	await physics_frame
	await physics_frame
	Input.action_release("shoot")
	await physics_frame
	await physics_frame
	if bool(stick_node.get("is_charging")) or float(stick_node.get("_poke_anim")) <= 0.0:
		push_error("Expected quick-tapping Shoot without puck to trigger Poke Check")
		quit(21)
		return
	print("[OK] Quick tap Shoot without puck triggers Poke Check verified")

	# Holding Shoot without puck winds up a charged shot for slapshot one-timers
	Input.action_press("shoot")
	for i in range(16):
		await physics_frame
	if not bool(stick_node.get("is_charging")) or float(stick_node.get("charge_amount")) <= 0.05:
		push_error("Expected holding Shoot without puck to charge shot for one-timers")
		Input.action_release("shoot")
		quit(24)
		return
	Input.action_release("shoot")
	await physics_frame
	await physics_frame
	print("[OK] Holding Shoot without puck charges one-timer windup verified")

	# Place puck directly in front of local player aimed at Coral goal (+Z) — test flat on-ice shot
	lp.call("set_spawn", Vector3(0.0, 0.1, 10.0), PI)
	puck.call("reset_for_faceoff", Vector3(0.0, 0.18, 11.1))
	Input.action_press("shoot")
	await physics_frame
	stick_node.set("charge_amount", 0.85)
	Input.action_release("shoot")
	await physics_frame
	await physics_frame

	var puck_spd: float = puck.linear_velocity.length()
	if puck_spd < 10.0:
		push_error("Expected strong shot velocity > 10 m/s, got %.2f" % puck_spd)
		quit(5)
		return
	print("[OK] On-ice slapshot physics verified (puck velocity: %.1f m/s)" % puck_spd)

	# Verify Action-Based Stamina system (no skater Turbo sprint; checks, pokes & shots gated by min stamina; drop pass always free!)
	lp.call("set_spawn", Vector3(0.0, 0.1, 10.0), PI)
	lp.set("faceoff_check_grace_timer", 0.0)

	# 1. Body Check blocked below CHECK_COST (0.90), and holding Shift does not activate Turbo sprint
	lp.set("stamina", 0.50)
	Input.action_press("dash")
	await physics_frame
	await physics_frame
	if bool(lp.get("turbo_active")) or float(lp.get("dash_timer")) > 0.0:
		push_error("Expected Body Check blocked below CHECK_COST and no skater Turbo sprint")
		Input.action_release("dash")
		quit(19)
		return
	Input.action_release("dash")
	await process_frame
	await physics_frame

	# 2. Body Check succeeds at full stamina and consumes CHECK_COST (0.90)
	lp.set("stamina", 2.0)
	Input.action_press("dash")
	await physics_frame
	await physics_frame
	var post_check_stam: float = float(lp.get("stamina"))
	if float(lp.get("dash_timer")) <= 0.0 or post_check_stam > 1.15:
		push_error("Expected Body Check to lunge and consume CHECK_COST (stamina=%.2f)" % post_check_stam)
		Input.action_release("dash")
		quit(20)
		return
	Input.action_release("dash")
	await process_frame
	await physics_frame

	# 3. Poke Check blocked below POKE_COST (0.35), succeeds & consumes POKE_COST above threshold
	lp.call("set_spawn", Vector3(0.0, 0.1, 10.0), PI)
	lp.set("faceoff_check_grace_timer", 0.0)
	lp.set("stamina", 0.20)
	Input.action_press("poke_check")
	await physics_frame
	await physics_frame
	if float(stick_node.get("_poke_anim")) > 0.0:
		push_error("Expected Poke Check to be blocked below POKE_COST")
		Input.action_release("poke_check")
		quit(21)
		return
	Input.action_release("poke_check")
	await process_frame
	await physics_frame

	lp.set("stamina", 1.0)
	Input.action_press("poke_check")
	await physics_frame
	await physics_frame
	var post_poke_stam: float = float(lp.get("stamina"))
	if float(stick_node.get("_poke_anim")) <= 0.0 or post_poke_stam > 0.70:
		push_error("Expected Poke Check to trigger and consume POKE_COST (stamina=%.2f)" % post_poke_stam)
		Input.action_release("poke_check")
		quit(22)
		return
	Input.action_release("poke_check")
	await process_frame
	await physics_frame

	# 4. Shot blocked below SHOT_MIN_STAMINA (0.30); Slapshot succeeds & consumes SHOT_SLAP_COST (0.70) above threshold
	lp.call("set_spawn", Vector3(0.0, 0.1, 10.0), PI)
	puck.call("reset_for_faceoff", Vector3(0.0, 0.18, 11.1))
	lp.set("stamina", 0.15)
	Input.action_press("shoot")
	await physics_frame
	await physics_frame
	if bool(lp.get("input_charging")):
		push_error("Expected Shot charging to be blocked below SHOT_MIN_STAMINA")
		Input.action_release("shoot")
		quit(23)
		return
	Input.action_release("shoot")
	await process_frame
	await physics_frame

	lp.set("stamina", 2.0)
	puck.call("reset_for_faceoff", Vector3(0.0, 0.18, 11.1))
	Input.action_press("shoot")
	await physics_frame
	await physics_frame
	stick_node.set("charge_amount", 0.82) # Sweet-spot Slapshot target!
	Input.action_release("shoot")
	await physics_frame
	await physics_frame
	var post_slap_stam: float = float(lp.get("stamina"))
	var slap_shot_spd: float = puck.linear_velocity.length()
	if slap_shot_spd < 14.0 or post_slap_stam > 1.35:
		push_error("Expected Slapshot to fire (%.1f m/s) and consume SHOT_SLAP_COST (stamina=%.2f)" % [slap_shot_spd, post_slap_stam])
		quit(17)
		return

	# 5. Drop Pass remains allowed even at 0.0 stamina!
	lp.call("set_spawn", Vector3(0.0, 0.1, 10.0), PI)
	puck.call("reset_for_faceoff", Vector3(0.0, 0.18, 11.1))
	lp.set("stamina", 0.0)
	Input.action_press("drop_pass")
	await physics_frame
	await physics_frame
	Input.action_release("drop_pass")
	await process_frame
	if puck.linear_velocity.length() < 1.0:
		push_error("Expected Drop Pass to succeed even at 0.0 stamina (puck speed=%.2f)" % puck.linear_velocity.length())
		quit(24)
		return
	print("[OK] Stamina action costs, min-stamina gating (check/poke/shot), no skater turbo & free drop pass verified (slap: %.1f m/s)" % slap_shot_spd)

	# Verify holding Aim High elevates the shot (and high charge produces strong upward lift)
	lp.call("set_spawn", Vector3(0.0, 0.1, 16.0), PI)
	lp.set("look_pitch", -0.02)
	puck.call("reset_for_faceoff", Vector3(0.0, 0.18, 17.1))
	Input.action_press("aim_high")
	Input.action_press("shoot")
	await physics_frame
	stick_node.set("charge_amount", 0.95)
	Input.action_release("shoot")
	await physics_frame
	await physics_frame
	Input.action_release("aim_high")
	if puck.linear_velocity.y < 3.0:
		push_error("Expected Aim High shot to elevate cleanly, got vy=%.2f" % puck.linear_velocity.y)
		quit(13)
		return
	print("[OK] Hold-to-Aim target elevation & overpower verified (vy: %.1f m/s)" % puck.linear_velocity.y)

	# Verify airborne puck landing preserves horizontal glide momentum (in open ice lane clear of bots/ref)
	mc.set("phase", 1)
	for s in (mc.get("skaters") as Dictionary).values():
		if is_instance_valid(s) and s != lp and not bool(s.get("is_goalie")):
			s.call("set_spawn", Vector3(-13.5, 0.1, -18.0), 0.0)
	var ref_node: Node3D = mc.get("referee") as Node3D
	if ref_node != null and is_instance_valid(ref_node):
		ref_node.global_position = Vector3(-13.5, 0.1, -20.0)
	puck.call("reset_for_faceoff", Vector3(11.5, 1.6, -12.0))
	puck.linear_velocity = Vector3(0.0, -5.0, 14.0)
	for i in range(25):
		await physics_frame
	var land_horiz_spd := Vector2(puck.linear_velocity.x, puck.linear_velocity.z).length()
	if land_horiz_spd < 8.0:
		push_error("Expected puck to carry momentum after landing, got %.2f m/s (pos=%s vel=%s phase=%d held=%s)" % [land_horiz_spd, str(puck.global_position), str(puck.linear_velocity), int(mc.get("phase")), str(puck.get("held_for_faceoff"))])
		quit(14)
		return
	print("[OK] Airborne puck landing momentum preserved (%.1f m/s)" % land_horiz_spd)

	# Verify gliding puck naturally loses momentum over time on the ice
	mc.set("phase", 1)
	puck.call("reset_for_faceoff", Vector3(11.5, 0.10, -12.0))
	puck.linear_velocity = Vector3(0.0, 0.0, 14.0)
	for i in range(60):
		await physics_frame
	var glide_spd := Vector2(puck.linear_velocity.x, puck.linear_velocity.z).length()
	if glide_spd >= 12.5 or glide_spd <= 5.0:
		push_error("Expected smooth natural ice deceleration over 1s (between 5 and 12.5 m/s), got %.2f m/s" % glide_spd)
		quit(18)
		return
	print("[OK] Natural ice deceleration after shot/pass verified (14.0 -> %.1f m/s in 1s)" % glide_spd)

	# Verify calling for a pass from a bot teammate launches a calibrated pass that leaves the bot's stick cleanly and reaches the caller
	var blue_bot: CharacterBody3D = null
	for s in (mc.get("skaters") as Dictionary).values():
		if bool(s.get("is_bot")) and not bool(s.get("is_goalie")) and int(s.get("team")) == int(lp.get("team")):
			blue_bot = s as CharacterBody3D
			break
	if blue_bot == null:
		push_error("Expected at least one Blue bot teammate for pass-call verification")
		quit(24)
		return
	# Move other skaters away from the pass lane so the test measures the pure pass physics
	var away_x := -10.0
	for s in (mc.get("skaters") as Dictionary).values():
		if s == lp or s == blue_bot or bool(s.get("is_goalie")):
			continue
		s.call("set_spawn", Vector3(away_x, 0.1, -14.0), 0.0)
		away_x += 4.0
	lp.call("set_spawn", Vector3(6.0, 0.1, 10.0), PI * 0.5)
	blue_bot.call("set_spawn", Vector3(-6.0, 0.1, 10.0), -PI * 0.5)
	puck.call("reset_for_faceoff", Vector3(-4.9, 0.12, 10.0))
	puck.call("register_touch", int(blue_bot.get("player_id")), str(blue_bot.get("display_name")), int(blue_bot.get("team")), false)
	mc.call("_on_call_for_pass", lp)
	var min_caller_dist := 999.0
	var peak_pass_spd := 0.0
	for i in range(90):
		await physics_frame
		var spd_now := Vector2(puck.linear_velocity.x, puck.linear_velocity.z).length()
		if spd_now > peak_pass_spd:
			peak_pass_spd = spd_now
		var d_caller := Vector2(puck.global_position.x - lp.global_position.x, puck.global_position.z - lp.global_position.z).length()
		if d_caller < min_caller_dist:
			min_caller_dist = d_caller
	if peak_pass_spd < 9.5 or min_caller_dist > 2.4:
		push_error("Expected bot pass-call to reach caller cleanly (peak_spd>=9.5, min_dist<=2.4), got peak_spd=%.2f min_dist=%.2f" % [peak_pass_spd, min_caller_dist])
		quit(25)
		return
	print("[OK] Bot pass-call verified (peak=%.1f m/s, min caller dist=%.2fm)" % [peak_pass_spd, min_caller_dist])

	# Verify out-of-play puck triggers stoppage & appropriate zone faceoff circle
	puck.global_position = Vector3(-19.5, 0.5, 22.0) # Past boards in Peach Zone Left
	await physics_frame
	await physics_frame
	if int(mc.get("phase")) != 4 or str(mc.get("_pending_faceoff_label")) != "PEACH ZONE LEFT":
		push_error("Expected STOPPAGE with PEACH ZONE LEFT faceoff, got phase=%d label=%s" % [int(mc.get("phase")), str(mc.get("_pending_faceoff_label"))])
		quit(15)
		return
	print("[OK] Out-of-play stoppage & zone faceoff circle selection verified")

	# Resume live play before goal test
	mc.set("phase", 1)

	# Place puck inside Coral goal mouth to verify goal detection & scoring
	var goal_z: float = float(cfg.get("GOAL_LINE_Z"))
	puck.global_position = Vector3(0.0, 0.4, goal_z + 0.75)
	puck.linear_velocity = Vector3(0.0, 0.0, 2.0)
	for i in range(10):
		await physics_frame

	var b_score: int = int(mc.get("blue_score"))
	var c_score: int = int(mc.get("coral_score"))
	if b_score < 1:
		push_error("Expected Blue Berries goal trigger to increment score, got %d" % b_score)
		quit(6)
		return
	print("[OK] Goal detection & scoreboard verified (Blue: %d, Coral: %d)" % [b_score, c_score])

	# 4. Verify Free Skate Practice 5-target net & auto-reset
	cfg.match_settings["mode"] = "free_skate"
	cfg.match_settings["bots_per_team"] = 0
	cfg.match_settings["goalie_bots"] = true
	main_node.call("show_match")
	await process_frame
	var practice_mc: Node = main_node.get("_current_view")
	var pt: Node = practice_mc.get_node_or_null("PracticeTargets") if practice_mc != null else null
	if pt == null or int(pt.call("get_total_count")) != 5:
		push_error("Expected 5 practice targets in Free Skate mode")
		quit(10)
		return
	for idx in range(5):
		pt.call("register_target_hit", idx, 18.0)
	if int(pt.call("get_hit_count")) != 5:
		push_error("Expected all 5 practice targets marked hit")
		quit(11)
		return
	pt.call("reset_all_targets")
	if int(pt.call("get_hit_count")) != 0:
		push_error("Expected practice targets to reset to 0 hit")
		quit(12)
		return
	print("[OK] Free Skate 5-target net & reset verified")

	# 5. Verify Free Skate Goalie Practice & Shooter Bot toggle
	practice_mc.call("toggle_practice_goalie")
	await process_frame
	var goalie_lp: Node = practice_mc.get("local_player")
	if goalie_lp == null or not bool(goalie_lp.get("is_goalie")):
		push_error("Expected local_player to be Goalie after toggle_practice_goalie()")
		quit(22)
		return
	practice_mc.call("toggle_practice_shooter_bot")
	await process_frame
	var shooter: Node = practice_mc.get("_shooter_bot")
	if shooter == null or not is_instance_valid(shooter):
		push_error("Expected Shooter Bot to spawn after toggle_practice_shooter_bot()")
		quit(23)
		return
	for i in range(45):
		await physics_frame
	print("[OK] Free Skate Goalie Practice & Shooter Bot drill verified")

	# 6. Verify One-Timer Feeder Bot pass does not re-magnet onto feeder stick
	practice_mc.call("set_practice_drill", "one_timer")
	await process_frame
	var feeder: Node = practice_mc.get("_feeder_bot")
	var ot_lp: Node = practice_mc.get("local_player")
	var ot_puck: RigidBody3D = practice_mc.get("puck")
	if feeder == null or not is_instance_valid(feeder) or ot_lp == null or ot_puck == null:
		push_error("Expected One-Timer Feeder Bot, local_player, and puck")
		quit(26)
		return
	practice_mc.call("_on_call_for_pass", ot_lp)
	var feeder_min_caller_dist := 999.0
	var feeder_peak_spd := 0.0
	for i in range(90):
		await physics_frame
		var spd_f := Vector2(ot_puck.linear_velocity.x, ot_puck.linear_velocity.z).length()
		if spd_f > feeder_peak_spd:
			feeder_peak_spd = spd_f
		var df := Vector2(ot_puck.global_position.x - ot_lp.global_position.x, ot_puck.global_position.z - ot_lp.global_position.z).length()
		if df < feeder_min_caller_dist:
			feeder_min_caller_dist = df
	if feeder_peak_spd < 9.5 or feeder_min_caller_dist > 2.6:
		push_error("Expected One-Timer feeder pass to reach caller without re-magneting (peak>=9.5, min_dist<=2.6), got peak=%.2f min_dist=%.2f" % [feeder_peak_spd, feeder_min_caller_dist])
		quit(27)
		return
	print("[OK] One-Timer Feeder Bot pass verified (peak=%.1f m/s, min caller dist=%.2fm)" % [feeder_peak_spd, feeder_min_caller_dist])

	# 7. Verify Proximity Voice Chat (VoiceCodec + VoiceChatManager live-play clarity, stoppages & team-only)
	var vcm: Node = root.get_node_or_null("VoiceChatManager")
	if vcm == null:
		push_error("VoiceChatManager autoload not found")
		quit(33)
		return
	var test_stereo := PackedVector2Array()
	test_stereo.resize(1920) # 40ms @ 48 kHz -> should resample to 640 @ 16 kHz
	for i in range(1920):
		var s := sin(TAU * 440.0 * float(i) / 48000.0) * 0.55
		test_stereo[i] = Vector2(s, s)
	var mono_16k := VoiceCodec.downsample_stereo_to_mono_16k(test_stereo, 48000.0)
	if mono_16k.size() != VoiceCodec.FRAME_SAMPLES:
		push_error("VoiceCodec resample expected %d samples, got %d" % [VoiceCodec.FRAME_SAMPLES, mono_16k.size()])
		quit(34)
		return
	var encoded := VoiceCodec.encode_ima_adpcm(mono_16k, 2, 77, VoiceCodec.FLAG_TEAM_ONLY)
	var decoded := VoiceCodec.decode_ima_adpcm(encoded)
	if not bool(decoded.get("ok", false)) or int(decoded.get("peer_id", -1)) != 2 or int(decoded.get("seq", -1)) != 77 or int(decoded.get("flags", 0)) != VoiceCodec.FLAG_TEAM_ONLY or float(decoded.get("rms", 0.0)) < 0.20:
		push_error("VoiceCodec IMA-ADPCM round-trip failed: %s" % str(decoded))
		quit(35)
		return

	# Simulate online 4-peer room: Peer 1 (local Blue), Peer 2 (Blue teammate), Peer 3 (Peach opponent), Peer 4 (Spectator)
	net.set("is_online", true)
	net.set("local_peer_id", 1)
	net.set("room_players", [
		{"peerId": 1, "name": "LocalBlue", "team": int(cfg.get("TEAM_BLUE")), "isGoalie": false},
		{"peerId": 2, "name": "MateBlue", "team": int(cfg.get("TEAM_BLUE")), "isGoalie": false},
		{"peerId": 3, "name": "OppPeach", "team": int(cfg.get("TEAM_CORAL")), "isGoalie": false},
		{"peerId": 4, "name": "SpecWatch", "team": int(cfg.get("TEAM_SPECTATOR")), "isGoalie": false},
	])
	cfg.set("voice_enabled", true)
	cfg.set("voice_mic_muted", false)
	cfg.set("voice_team_only", false)

	# Live Play: teammates clearer/wider than opponents; Stoppage: unrestricted!
	vcm.call("set_match_voice_state", true, false, true)
	var mate_live: Dictionary = vcm.call("get_peer_spatial_profile", int(cfg.get("TEAM_BLUE")), int(cfg.get("TEAM_BLUE")))
	var opp_live: Dictionary = vcm.call("get_peer_spatial_profile", int(cfg.get("TEAM_CORAL")), int(cfg.get("TEAM_BLUE")))
	if float(mate_live.get("max_distance", 0.0)) <= float(opp_live.get("max_distance", 0.0)) or float(opp_live.get("volume_db", 0.0)) >= float(mate_live.get("volume_db", 0.0)):
		push_error("Expected teammates to be clearer/wider than opponents during live play (mate=%s opp=%s)" % [str(mate_live), str(opp_live)])
		quit(36)
		return
	vcm.call("set_match_voice_state", true, false, false) # Stoppage -> unrestricted!
	var opp_stop: Dictionary = vcm.call("get_peer_spatial_profile", int(cfg.get("TEAM_CORAL")), int(cfg.get("TEAM_BLUE")))
	if float(opp_stop.get("max_distance", 0.0)) < 30.0 or float(opp_stop.get("volume_db", -99.0)) < -0.1:
		push_error("Expected unrestricted opponent speech during stoppages, got %s" % str(opp_stop))
		quit(37)
		return

	# All-Proximity vs Team-Only filtering & Spectator gating & Per-peer mute
	var pkt_mate := VoiceCodec.encode_ima_adpcm(mono_16k, 2, 1, 0)
	var pkt_opp := VoiceCodec.encode_ima_adpcm(mono_16k, 3, 2, 0)
	var pkt_opp_team := VoiceCodec.encode_ima_adpcm(mono_16k, 3, 3, VoiceCodec.FLAG_TEAM_ONLY)
	var pkt_spec := VoiceCodec.encode_ima_adpcm(mono_16k, 4, 4, 0)
	if not bool(vcm.call("inject_test_voice_packet", 2, pkt_mate)) or not bool(vcm.call("inject_test_voice_packet", 3, pkt_opp)):
		push_error("Expected All-Proximity mode to accept both teammate and opponent packets")
		quit(38)
		return
	if bool(vcm.call("inject_test_voice_packet", 3, pkt_opp_team)):
		push_error("Expected opponent FLAG_TEAM_ONLY packet to be filtered out")
		quit(39)
		return
	if bool(vcm.call("inject_test_voice_packet", 4, pkt_spec)):
		push_error("Expected spectator packet to be blocked in spatial match mode")
		quit(40)
		return
	vcm.call("set_team_only", true)
	if bool(vcm.call("inject_test_voice_packet", 3, pkt_opp)) or not bool(vcm.call("inject_test_voice_packet", 2, pkt_mate)):
		push_error("Expected Team Chat Only mode to accept teammates and block opponents")
		quit(41)
		return
	vcm.call("set_team_only", false)
	vcm.call("set_peer_muted", 2, true)
	if bool(vcm.call("inject_test_voice_packet", 2, pkt_mate)):
		push_error("Expected muted peer packet to be dropped")
		quit(42)
		return
	vcm.call("set_peer_muted", 2, false)
	vcm.call("set_match_voice_state", true, true, true)
	if bool(vcm.call("can_local_transmit")):
		push_error("Expected local spectator to be muted from transmitting during spatial match")
		quit(43)
		return
	vcm.call("clear_world_context")
	net.call("start_offline_session")
	print("[OK] Proximity Voice Chat verified (IMA-ADPCM codec, live-play clarity vs. stoppages, Team-Only, mute & spectator gating)")

	# 8. Verify KBM movement isolation from joypad/virtual-axis drift, held-action release, and online ref assignment
	var kbm_iso: Vector2 = cfg.call("compute_movement_input", false, Vector2.ZERO, Vector2(0.0, -1.0), 0.16)
	if kbm_iso.length() > 0.001:
		push_error("Expected KBM movement to ignore stuck joypad axis (0, -1), got %s" % str(kbm_iso))
		quit(44)
		return
	var ctrl_dz: Vector2 = cfg.call("compute_movement_input", true, Vector2.ZERO, Vector2(0.0, -0.10), 0.16)
	var ctrl_push: Vector2 = cfg.call("compute_movement_input", true, Vector2.ZERO, Vector2(0.0, -0.80), 0.16)
	if ctrl_dz.length() > 0.001 or ctrl_push.y > -0.5:
		push_error("Expected controller radial deadzone to filter drift and pass active push (dz=%s push=%s)" % [str(ctrl_dz), str(ctrl_push)])
		quit(45)
		return
	Input.action_press("move_forward")
	Input.action_press("dash")
	cfg.call("release_held_actions")
	if Input.is_action_pressed("move_forward") or Input.is_action_pressed("dash"):
		push_error("Expected release_held_actions() to clear stuck move_forward/dash actions")
		Input.action_release("move_forward")
		Input.action_release("dash")
		quit(46)
		return

	# Simulate online non-host client promoted mid-game to Referee while holding W (move_forward)
	cfg.match_settings["mode"] = "online"
	cfg.match_settings["team_size"] = 3
	cfg.match_settings["bots_per_team"] = 1
	cfg.match_settings["ref_enabled"] = true
	net.set("is_online", true)
	net.set("is_host", false)
	net.set("local_peer_id", 2)
	net.set("host_peer_id", 1)
	net.set("room_in_match", true)
	net.set("room_players", [
		{"peerId": 1, "name": "HostBlue", "team": int(cfg.get("TEAM_BLUE")), "isGoalie": false, "colorIndex": 0, "isHost": true},
		{"peerId": 2, "name": "ClientSkater", "team": int(cfg.get("TEAM_CORAL")), "isGoalie": false, "colorIndex": 1, "isHost": false},
	])
	main_node.call("show_match")
	await process_frame
	var ref_mc: Node = main_node.get("_current_view")
	ref_mc.set("phase", 1) # Phase.PLAYING
	Input.action_press("move_forward")
	net.set("room_players", [
		{"peerId": 1, "name": "HostBlue", "team": int(cfg.get("TEAM_BLUE")), "isGoalie": false, "colorIndex": 0, "isHost": true},
		{"peerId": 2, "name": "ClientSkater", "team": int(cfg.get("TEAM_REFEREE")), "isGoalie": false, "colorIndex": 1, "isHost": false},
	])
	ref_mc.call("sync_live_roster_from_room")
	if Input.is_action_pressed("move_forward"):
		push_error("Expected mid-game online ref assignment to release held move_forward action")
		Input.action_release("move_forward")
		quit(47)
		return
	var online_ref: CharacterBody3D = ref_mc.get("referee") as CharacterBody3D
	if online_ref == null or not bool(ref_mc.get("is_ref_mode")) or not bool(online_ref.get("is_local_human")):
		push_error("Expected local client peer to control referee after mid-game assignment")
		quit(48)
		return
	for i in range(25):
		await physics_frame
	var idle_ref_spd := Vector2(online_ref.velocity.x, online_ref.velocity.z).length()
	if idle_ref_spd > 0.15:
		push_error("Expected newly assigned online ref with no input to stay stationary, got speed=%.2f" % idle_ref_spd)
		quit(49)
		return
	# Verify subsequent room_updated sync does not zero an already-active local ref's velocity
	online_ref.velocity = Vector3(3.0, 0.0, 0.0)
	ref_mc.call("sync_live_roster_from_room")
	if online_ref.velocity.x < 2.5:
		push_error("Expected subsequent room sync to preserve active local ref velocity, got %s" % str(online_ref.velocity))
		quit(50)
		return
	net.call("start_offline_session")
	print("[OK] KBM movement isolation, stuck-action release & online mid-game Ref assignment verified")

	# 9. Verify Skater/Goalie Crouch: dominant-hand drift, stamina drain & auto-standup, stick-on-ice block & kill feed, and unopposed stand-up pickup
	cfg.match_settings["mode"] = "quick"
	cfg.match_settings["team_size"] = 3
	cfg.match_settings["bots_per_team"] = 2
	cfg.match_settings["fill_bots"] = true
	cfg.match_settings["goalie_bots"] = true
	main_node.call("show_match")
	await process_frame
	var cr_mc: Node = main_node.get("_current_view")
	cr_mc.set("phase", 1) # Phase.PLAYING
	var cr_lp: CharacterBody3D = cr_mc.get("local_player") as CharacterBody3D
	var cr_puck: RigidBody3D = cr_mc.get("puck") as RigidBody3D
	var cr_stick: Node = cr_lp.get("stick")
	if cr_lp == null or cr_puck == null or cr_stick == null:
		push_error("Missing local_player/puck/stick for crouch verification")
		quit(51)
		return
	# Keep bots far away during isolated crouch checks
	var opp_skater: CharacterBody3D = null
	for s in (cr_mc.get("skaters") as Dictionary).values():
		var sb := s as CharacterBody3D
		if sb != null and sb != cr_lp:
			sb.call("set_spawn", Vector3(12.0, 0.1, -24.0), 0.0)
			sb.set("controls_locked", true)
			if opp_skater == null and int(sb.get("team")) != int(cr_lp.get("team")) and not bool(sb.get("is_goalie")):
				opp_skater = sb

	# 9a. Dominant-hand stick gravitation while standing (Right-handed & Left-handed)
	cr_lp.call("set_spawn", Vector3(0.0, 0.1, 0.0), PI)
	cr_puck.call("reset_for_faceoff", Vector3(10.0, 0.12, 18.0))
	cr_stick.set("handedness_sign", 1.0)
	cr_lp.set("input_stick_offset", Vector2(-0.85, 0.25))
	for i in range(36):
		await physics_frame
	var rh_x: float = (cr_lp.get("input_stick_offset") as Vector2).x
	if rh_x < 0.15:
		push_error("Expected standing right-handed stick to gravitate toward +0.36, got x=%.2f" % rh_x)
		quit(52)
		return
	cr_stick.set("handedness_sign", -1.0)
	cr_lp.set("input_stick_offset", Vector2(0.85, 0.25))
	for i in range(36):
		await physics_frame
	var lh_x: float = (cr_lp.get("input_stick_offset") as Vector2).x
	if lh_x > -0.15:
		push_error("Expected standing left-handed stick to gravitate toward -0.36, got x=%.2f" % lh_x)
		quit(53)
		return
	cr_stick.set("handedness_sign", 1.0)

	# 9b. Crouch stamina drain & forced stand-up when depleted
	cr_lp.call("set_spawn", Vector3(0.0, 0.1, 0.0), PI)
	cr_lp.set("stamina", 0.55)
	Input.action_press("crouch")
	await physics_frame
	await physics_frame
	if not bool(cr_lp.get("is_crouching")):
		Input.action_release("crouch")
		push_error("Expected holding crouch with sufficient stamina to set is_crouching=true")
		quit(54)
		return
	var mid_stam: float = float(cr_lp.get("stamina"))
	for i in range(75):
		await physics_frame
	if bool(cr_lp.get("is_crouching")) or float(cr_lp.get("stamina")) >= mid_stam:
		Input.action_release("crouch")
		push_error("Expected crouch to drain stamina and force stand-up on depletion (crouching=%s stam=%.2f)" % [str(cr_lp.get("is_crouching")), float(cr_lp.get("stamina"))])
		quit(55)
		return
	Input.action_release("crouch")
	await physics_frame

	# 9c. Stick-on-ice block (no magnetism) & kill-feed shot_blocked signal
	cr_lp.call("set_spawn", Vector3(0.0, 0.1, 0.0), PI)
	cr_lp.set("stamina", 2.0)
	var blocked_state := {"fired": false, "kind": ""}
	cr_stick.shot_blocked.connect(func(_b: Node, _sn: String, _st: int, bk: String) -> void:
		blocked_state["fired"] = true
		blocked_state["kind"] = bk
	)
	Input.action_press("crouch")
	for i in range(10):
		await physics_frame
	var bpos: Vector3 = cr_stick.call("get_blade_world_pos")
	cr_puck.call("reset_for_faceoff", Vector3(bpos.x, 0.10, bpos.z + 0.55))
	cr_puck.call("apply_hockey_hit", Vector3(0.0, 0.0, -16.0), 0.0, 999, "ShooterBot", 1, true)
	for i in range(8):
		await physics_frame
	if not bool(blocked_state["fired"]) or cr_puck.linear_velocity.z < -6.0:
		Input.action_release("crouch")
		push_error("Expected crouched stick-on-ice to block opposing shot and emit shot_blocked (fired=%s vz=%.2f)" % [str(blocked_state["fired"]), cr_puck.linear_velocity.z])
		quit(56)
		return

	# 9d. Stand-up pickup: opposed skips magnetizing, unopposed collects cleanly
	if opp_skater != null:
		cr_puck.call("reset_for_faceoff", Vector3(bpos.x, 0.10, bpos.z + 0.18))
		opp_skater.call("set_spawn", Vector3(bpos.x + 1.1, 0.1, bpos.z + 0.18), 0.0)
		opp_skater.set("controls_locked", true)
		Input.action_release("crouch")
		for i in range(6):
			await physics_frame
		if int(cr_puck.get("last_touch_id")) == int(cr_lp.get("player_id")):
			push_error("Expected stand-up pickup NOT to magnetize puck while closely opposed")
			quit(57)
			return
		# Move opponent away, re-crouch & stand up -> unopposed puck right on blade collects cleanly!
		opp_skater.call("set_spawn", Vector3(12.0, 0.1, -24.0), 0.0)
		cr_lp.set("stamina", 2.0)
		Input.action_press("crouch")
		for i in range(6):
			await physics_frame
		bpos = cr_stick.call("get_blade_world_pos")
		cr_puck.call("reset_for_faceoff", Vector3(bpos.x, 0.10, bpos.z))
		Input.action_release("crouch")
		for i in range(10):
			await physics_frame
		if int(cr_puck.get("last_touch_id")) != int(cr_lp.get("player_id")):
			push_error("Expected unopposed stand-up pickup with puck clearly on blade to collect puck")
			quit(58)
			return
	print("[OK] Crouch verified (dominant-hand drift, stamina drain/stand-up, stick-on-ice block & kill feed, unopposed stand-up pickup)")

	# 10. Verify Expanded Customization Studio, 3D Preview Stage (Skater/Goalie/Ref) & Lobby Modal
	var raw_bad_app := {"jn": 999, "hc": -5, "ac": 99, "ey": 99, "bd": -1, "tp": 99, "sh": 99, "gl": 99, "sk": 99, "lh": true, "gp": 99, "gm": 99, "rh": 99, "ra": 99, "rw": 99}
	var clean_app: Dictionary = cfg.call("sanitize_appearance_dict", raw_bad_app, 0)
	if int(clean_app["jn"]) != 99 or int(clean_app["hc"]) != 0 or int(clean_app["ac"]) != 7 or int(clean_app["rh"]) != 3:
		push_error("GameConfig.sanitize_appearance_dict failed to clamp out-of-range fields: %s" % str(clean_app))
		quit(59)
		return
	var stage_script: GDScript = load("res://scripts/ui/AvatarPreviewStage.gd")
	var test_stage: Control = stage_script.new()
	root.add_child(test_stage)
	await process_frame
	for role_id in ["skater", "goalie", "referee"]:
		test_stage.call("set_preview_role", role_id, false)
		test_stage.call("set_camera_angles", PI * 0.75, 0.25, 2.8)
		test_stage.call("trigger_pose_preview")
		await process_frame
	if test_stage.get("_ref_node") == null:
		push_error("AvatarPreviewStage failed to mount preview Referee model")
		quit(60)
		return
	test_stage.queue_free()
	await process_frame
	# Verify LobbyUI Customization Modal opens & syncs appearance into room_players
	net.call("start_offline_session")
	main_node.call("show_lobby")
	await process_frame
	await process_frame
	var cust_lobby: Control = main_node.get("_current_view") as Control
	var cust_btn: Button = cust_lobby.find_child("LobbyCustomizeButton", true, false) as Button
	if cust_btn == null:
		push_error("Missing LobbyCustomizeButton in LobbyUI")
		quit(61)
		return
	cust_lobby.call("_open_customize_modal")
	await process_frame
	var cust_overlay: Control = cust_lobby.get("_customize_overlay") as Control
	if cust_overlay == null or not cust_overlay.visible:
		push_error("LobbyUI customization modal did not become visible")
		quit(62)
		return
	cfg.set("jersey_number", 77)
	cust_lobby.call("_close_customize_modal")
	await process_frame
	var me_after: Dictionary = net.call("get_local_player_entry")
	var synced_app: Dictionary = me_after.get("appearance", {})
	if int(synced_app.get("jn", 0)) != 77:
		push_error("Expected LobbyUI customization close to sync jersey_number=77 into room_players, got %s" % str(synced_app))
		quit(63)
		return
	print("[OK] Customization Studio verified (3D Skater/Goalie/Ref preview, 360° orbit, sanitization & Lobby modal sync)")

	# 11. Verify Play With Friends Online Default, Local Lobby Header, Ready/Pause-in-Menu, Collapsible Cards,
	#     15s Force-Start Countdown Pop-up Pill, Arena Tunnels/Doors, Refs-First Intro & 60/40 Skip Vote!
	main_node.call("show_main_menu")
	await process_frame
	var mm_view: Control = main_node.get("_current_view") as Control
	var online_sec: Control = mm_view.find_child("OnlineSection", true, false) as Control
	var lan_sec: Control = mm_view.find_child("LanSection", true, false) as Control
	if online_sec == null or lan_sec == null or not online_sec.visible or lan_sec.visible:
		push_error("Expected Play With Friends to default to Online (Cloud) tab")
		quit(64)
		return

	# Offline local lobby hides room code copy button and expands/collapses player drawer
	net.call("start_offline_session")
	main_node.call("show_lobby")
	await process_frame
	await process_frame
	var lob: Control = main_node.get("_current_view") as Control
	var copy_btn_local: Button = lob.get("_copy_btn") as Button
	if copy_btn_local != null and copy_btn_local.visible:
		push_error("Expected local offline lobby to hide room code Copy button")
		quit(65)
		return
	var exp_btn: Button = lob.find_child("ExpandPeerBtn_1", true, false) as Button
	var drawer_1: Control = lob.find_child("PeerDrawer_1", true, false) as Control
	if exp_btn == null or drawer_1 == null or drawer_1.visible:
		push_error("Expected collapsible player drawer to start collapsed")
		quit(66)
		return
	exp_btn.emit_signal("pressed")
	await process_frame
	drawer_1 = lob.find_child("PeerDrawer_1", true, false) as Control
	if drawer_1 == null or not drawer_1.visible:
		push_error("Expected collapsible player drawer to expand on click")
		quit(67)
		return

	# Ready-up -> pause in menu (Customize) -> 15s countdown pop-up pill -> return to lobby turns ready back green!
	lob.set("_local_ready", false)
	lob.call("toggle_local_ready")
	await process_frame
	var me_ready: Dictionary = net.call("get_local_player_entry")
	if not bool(me_ready.get("ready", false)) or bool(me_ready.get("inMenu", false)):
		push_error("Expected toggle_local_ready to set ready=true, inMenu=false")
		quit(68)
		return
	lob.call("open_customize_modal")
	await process_frame
	me_ready = net.call("get_local_player_entry")
	if not bool(me_ready.get("ready", false)) or not bool(me_ready.get("inMenu", false)):
		push_error("Expected opening Customize modal while ready to pause ready status (ready=true, inMenu=true)")
		quit(69)
		return
	lob.call("trigger_force_start_countdown", 15.0)
	await process_frame
	var start_pill: Control = lob.find_child("HostStartingPopupPill", true, false) as Control
	if start_pill == null or not start_pill.visible:
		push_error("Expected HostStartingPopupPill to appear over Customize modal during force-start countdown")
		quit(70)
		return
	lob.call("cancel_force_start_countdown")
	lob.call("close_customize_modal")
	await process_frame
	me_ready = net.call("get_local_player_entry")
	if not bool(me_ready.get("ready", false)) or bool(me_ready.get("inMenu", false)):
		push_error("Expected closing Customize modal to restore ready=true, inMenu=false")
		quit(71)
		return

	# Verify ArenaBuilder tunnels & hinged doors + MatchIntroController Refs-first & 60/40 player-only skip vote
	net.call("start_offline_session")
	var mc_intro_script: GDScript = load("res://scripts/game/MatchController.gd")
	var mc_intro_test: Node3D = mc_intro_script.new()
	root.add_child(mc_intro_test)
	await process_frame
	var ar: Node3D = mc_intro_test.get("arena") as Node3D
	for tid in [cfg.TEAM_REFEREE, cfg.TEAM_BLUE, cfg.TEAM_CORAL]:
		var wp: Dictionary = ar.call("get_intro_waypoints", tid)
		if not wp.has("tunnel") or not wp.has("door") or not wp.has("ice"):
			push_error("ArenaBuilder.get_intro_waypoints missing keys for team %d" % tid)
			quit(72)
			return
		ar.call("set_door_open", tid, 1.0)
		ar.call("set_door_open", tid, 0.0)
	mc_intro_test.call("start_match_intro")
	var ic = mc_intro_test.get("_intro_ctrl")
	# Check 60/40 threshold math: 1->1, 2->2, 3->2, 4->3, 5->3, 6->4
	var expected_thresh := {1: 1, 2: 2, 3: 2, 4: 3, 5: 3, 6: 4}
	for cnt in expected_thresh.keys():
		if int(ic.call("get_skip_votes_needed", cnt)) != int(expected_thresh[cnt]):
			push_error("Unexpected 60%% skip threshold for %d players" % cnt)
			quit(73)
			return
	# Simulate 3 active players + 2 spectators online: spectators must NOT count or skip; 2/3 players triggers skip!
	net.set("is_online", true)
	net.set("is_host", true)
	net.set("local_peer_id", 1)
	net.set("room_players", [
		{"peerId": 1, "name": "P1", "team": cfg.TEAM_BLUE, "isGoalie": false, "ready": true, "isHost": true},
		{"peerId": 2, "name": "P2", "team": cfg.TEAM_CORAL, "isGoalie": false, "ready": true, "isHost": false},
		{"peerId": 3, "name": "Ref1", "team": cfg.TEAM_REFEREE, "isGoalie": false, "ready": true, "isHost": false},
		{"peerId": 4, "name": "Spec1", "team": cfg.TEAM_SPECTATOR, "isGoalie": false, "ready": false, "isHost": false},
		{"peerId": 5, "name": "Spec2", "team": cfg.TEAM_SPECTATOR, "isGoalie": false, "ready": false, "isHost": false},
	])
	if bool(ic.call("register_skip_vote", 4)) or bool(ic.call("register_skip_vote", 5)):
		push_error("Spectator vote should be rejected during intro skip vote")
		quit(74)
		return
	if bool(ic.call("register_skip_vote", 1)):
		push_error("1/3 active player votes should NOT skip intro (needs 2/3 = 66.7%%)")
		quit(75)
		return
	if not bool(ic.call("register_skip_vote", 2)):
		push_error("2/3 active player votes SHOULD pass 60%% majority and skip intro")
		quit(76)
		return
	# Verify Refs-first stage order: after INTRO_ESTABLISH_END, stage 1 is Officials (refs move before teams)
	net.call("start_offline_session")
	mc_intro_test.call("start_match_intro")
	mc_intro_test.set("_intro_elapsed", float(mc_intro_test.INTRO_ESTABLISH_END) + 0.1)
	ic.call("step_match_intro", 0.05)
	if int(mc_intro_test.get("_intro_stage")) != 1:
		push_error("Expected Stage 1 (Refs First) right after INTRO_ESTABLISH_END")
		quit(77)
		return
	mc_intro_test.queue_free()
	await process_frame
	print("[OK] Lobby UX (Online default, local no-code, ready/pause-in-menu, collapsible cards, 15s countdown pill), Arena tunnels/doors, Refs-first intro & 60/40 skip vote verified")

	print("=== ALL HEADLESS CHECKS PASSED! ===")
	quit(0)


func _all_controls_ignore_mouse(node: Node) -> bool:
	if node is Control and (node as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	for child in node.get_children():
		if not _all_controls_ignore_mouse(child):
			return false
	return true
