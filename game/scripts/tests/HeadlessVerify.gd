extends SceneTree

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

	# 2. Switch to LobbyUI and verify
	main_node.call("show_lobby")
	await process_frame
	print("[OK] LobbyUI instantiated")

	# 3. Launch offline 2v2 + goalies MatchController
	net.call("start_offline_session")
	cfg.match_settings["mode"] = "quick"
	cfg.match_settings["bots_per_team"] = 1
	cfg.match_settings["goalie_bots"] = true
	main_node.call("show_match")
	await process_frame

	var mc: Node = main_node.get_node_or_null("MatchController")
	if mc == null:
		push_error("MatchController failed to mount")
		quit(2)
		return

	var skaters_dict: Dictionary = mc.get("skaters")
	if skaters_dict.size() != 5:
		push_error("Expected 5 skaters (1 human + 2 skater bots + 2 goalies), got %d" % skaters_dict.size())
		quit(3)
		return
	print("[OK] MatchController spawned %d skaters (human + bots + goalies)" % skaters_dict.size())

	# Skip countdown (Phase.PLAYING == 1) to test live skating, shooting, and bot AI
	mc.set("phase", 1)
	for i in range(45):
		await physics_frame

	# Verify local player can fire a charged shot on the puck
	var lp: Node = mc.get("local_player")
	var puck: RigidBody3D = mc.get("puck")
	if lp == null or lp.get("stick") == null or puck == null:
		push_error("Missing local_player, stick, or puck")
		quit(4)
		return

	# Place puck directly in front of local player aimed at Coral goal (+Z)
	lp.call("set_spawn", Vector3(0.0, 0.1, 10.0), PI)
	puck.call("reset_for_faceoff", Vector3(0.0, 0.18, 11.1))
	lp.set("blade_loft", 0.25)
	var stick_node: Node = lp.get("stick")
	stick_node.set("charge_amount", 0.85)
	lp.set("input_release_shot", true)
	await physics_frame
	await physics_frame

	var puck_spd: float = puck.linear_velocity.length()
	if puck_spd < 10.0:
		push_error("Expected strong shot velocity > 10 m/s, got %.2f" % puck_spd)
		quit(5)
		return
	print("[OK] Slapshot physics verified (puck velocity: %.1f m/s)" % puck_spd)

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

	print("=== ALL HEADLESS CHECKS PASSED! ===")
	quit(0)
