extends SceneTree

# End-to-end multiplayer headless validation worker.
# Launched by server/test/multiplayer_e2e.js for both Online Relay and LAN Host scenarios.
#
# CLI user args (after `--`):
#   --mode=relay|lan
#   --role=host|guest
#   --name=PlayerName
#   --url=ws://127.0.0.1:PORT/ws   (relay mode)
#   --code=ABCD                    (relay guest)
#   --host-ip=127.0.0.1            (lan guest)
#   --port=PORT                    (lan mode)
#   --expected-players=3           (host waits for this many peers before starting)
#   --rounds=2                     (host runs Round 1 full match to GAME_OVER + lobby return, Round 2 mid-match pause + lobby return)

const PHASE_COUNTDOWN := 0
const PHASE_PLAYING := 1
const PHASE_GOAL_CELEBRATION := 2
const PHASE_GAME_OVER := 3
const PHASE_STOPPAGE := 4
const PHASE_INTRO := 5

var _args: Dictionary = {}
var _disconnect_count: int = 0
var _last_disconnect_reason: String = ""
var _snap_count: int = 0
var _inp_count: int = 0
var _gameover_received: bool = false
var _lobby_return_count: int = 0
var _room_ready_emitted: bool = false
var _conn_error: String = ""
var _lobby_ready_peers: Dictionary = {}
var _host_done: bool = false


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", false, 1)
			if kv.size() == 2:
				_args[kv[0]] = kv[1]
			else:
				_args[kv[0]] = "true"
	call_deferred("_run")


func _log(msg: String) -> void:
	var role := str(_args.get("role", "?"))
	var pname := str(_args.get("name", "Peer"))
	print("[MP:%s:%s] %s" % [role, pname, msg])


func _fail(code: int, reason: String) -> void:
	push_error("[MP FAIL %d] %s" % [code, reason])
	_log("FAIL: " + reason)
	quit(code)


func _wait_until(pred: Callable, timeout_sec: float, step_physics: bool = false) -> bool:
	var start_ms := Time.get_ticks_msec()
	var limit_ms := int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() - start_ms < limit_ms:
		if _disconnect_count > 0:
			return false
		if pred.call():
			return true
		if step_physics:
			await physics_frame
		else:
			await process_frame
	return pred.call()


func _pump_frames(duration_sec: float, use_physics: bool = true) -> bool:
	var start_ms := Time.get_ticks_msec()
	var limit_ms := int(duration_sec * 1000.0)
	while Time.get_ticks_msec() - start_ms < limit_ms:
		if _disconnect_count > 0:
			return false
		if use_physics:
			await physics_frame
		else:
			await process_frame
	return _disconnect_count == 0


func _run() -> void:
	var mode := str(_args.get("mode", "relay"))
	var role := str(_args.get("role", "host"))
	var pname := str(_args.get("name", "Host" if role == "host" else "Guest"))
	var expected_players := int(_args.get("expected-players", "2"))
	var rounds := int(_args.get("rounds", "2"))

	var net: Node = root.get_node("NetworkManager")
	var cfg: Node = root.get_node("GameConfig")
	cfg.set("player_name", pname)
	if mode == "relay":
		cfg.set("relay_url", str(_args.get("url", "ws://127.0.0.1:8080/ws")))

	net.disconnected.connect(func() -> void:
		_disconnect_count += 1
		_last_disconnect_reason = str(net.get("last_disconnect_reason"))
		_log("UNEXPECTED_DISCONNECT count=%d reason=%s" % [_disconnect_count, _last_disconnect_reason])
	)
	net.connection_error.connect(func(msg: String) -> void:
		_conn_error = msg
		_log("CONNECTION_ERROR: " + msg)
	)
	net.room_ready.connect(func(_code: String, _pid: int, _is_host: bool) -> void:
		_room_ready_emitted = true
	)
	net.relay_message.connect(func(from_peer: int, payload: Dictionary) -> void:
		var k := str(payload.get("kind", ""))
		if k == "snap":
			_snap_count += 1
		elif k == "inp":
			_inp_count += 1
		elif k == "ev" and str(payload.get("ev", "")) == "gameover":
			_gameover_received = true
		elif k == "test_lobby_ready":
			_lobby_ready_peers[from_peer] = true
		elif k == "test_done":
			_host_done = true
	)

	var main_packed: PackedScene = load("res://scenes/Main.tscn")
	if main_packed == null:
		_fail(10, "Failed to load res://scenes/Main.tscn")
		return
	var main_node: Node = main_packed.instantiate()
	root.add_child(main_node)
	await process_frame

	# Configure quick deterministic match settings
	var settings: Dictionary = (cfg.get("match_settings") as Dictionary).duplicate(true)
	settings["mode"] = "quick"
	settings["team_size"] = 2
	settings["fill_bots"] = true
	settings["bots_per_team"] = 1
	settings["goalie_bots"] = true
	settings["score_limit"] = 2
	settings["match_minutes"] = 3
	settings["penalties"] = true
	settings["skip_intro"] = true
	cfg.set("match_settings", settings)

	if role == "host":
		await _run_host(mode, pname, expected_players, rounds, settings, net, cfg, main_node)
	else:
		await _run_guest(mode, pname, rounds, net, cfg, main_node)


func _run_host(mode: String, pname: String, expected_players: int, rounds: int, settings: Dictionary, net: Node, cfg: Node, main_node: Node) -> void:
	if mode == "relay":
		_log("Connecting to relay: " + str(cfg.get("relay_url")))
		net.call("host_online_room", pname, settings)
		if not await _wait_until(func() -> bool: return _room_ready_emitted and not str(net.get("room_code")).is_empty(), 10.0):
			var sock: Variant = net.get("_socket")
			var st := int(sock.get_ready_state()) if sock != null else -1
			_fail(11, "Host failed to create relay room (url=%s err=%s sock_state=%d was_open=%s is_online=%s code=%s)" % [str(cfg.get("relay_url")), _conn_error, st, str(net.get("_was_open")), str(net.get("is_online")), str(net.get("room_code"))])
			return
		var code := str(net.get("room_code"))
		print("ROOM_CODE=" + code)
	else:
		var port := int(_args.get("port", "17777"))
		if not bool(net.call("host_lan_room", pname, settings, port)):
			_fail(12, "Host failed to start LAN room on port %d" % port)
			return
		print("LAN_PORT=" + str(net.get("lan_port")))

	await process_frame
	if main_node.get("_current_view") == null or str(main_node.get("_current_view").name) != "LobbyUI":
		_fail(13, "Host expected LobbyUI after room creation")
		return
	var orig_code := str(net.get("room_code"))

	# Wait for all guests to join lobby AND confirm they are mounted in LobbyUI
	if not await _wait_until(func() -> bool: return (net.get("room_players") as Array).size() >= expected_players, 60.0):
		_fail(14, "Host timed out waiting for %d players (got %d)" % [expected_players, (net.get("room_players") as Array).size()])
		return
	var needed_guests := expected_players - 1
	if needed_guests > 0:
		if not await _wait_until(func() -> bool: return _lobby_ready_peers.size() >= needed_guests, 30.0):
			_fail(14, "Host timed out waiting for %d guests to confirm LobbyUI (got %d)" % [needed_guests, _lobby_ready_peers.size()])
			return
	_log("All %d players joined and confirmed in lobby (code=%s)" % [expected_players, orig_code])

	# --- ROUND 1: Full match from start -> faceoff -> live play -> goals -> GAME_OVER -> Return to Lobby ---
	var lobby: Node = main_node.get("_current_view")
	lobby.emit_signal("start_match_requested")
	await process_frame

	var mc: Node = main_node.get("_current_view")
	if mc == null or str(mc.name) != "MatchController":
		_fail(15, "Host did not transition to MatchController on start_match_requested")
		return
	_log("Round 1 match started")

	# Wait for faceoff countdown to drop puck and enter Phase.PLAYING
	if not await _wait_until(func() -> bool: return int(mc.get("phase")) == PHASE_PLAYING, 15.0, true):
		_fail(16, "Round 1 never reached Phase.PLAYING (phase=%d)" % int(mc.get("phase")))
		return
	_log("Round 1 puck dropped -> Phase.PLAYING")

	# Play live for ~1.5s and verify client inputs arrive over the wire
	if not await _pump_frames(1.5, true):
		_fail(17, "Host disconnected during live play: " + _last_disconnect_reason)
		return
	if expected_players > 1 and _inp_count < 3:
		_fail(18, "Host expected client input packets during live play, got %d" % _inp_count)
		return
	_log("Live play verified (received %d client input packets)" % _inp_count)

	# Score Goal #1 for Blue
	mc.call("_on_goal_entered", int(cfg.get("TEAM_BLUE")))
	if int(mc.get("blue_score")) != 1 or int(mc.get("phase")) != PHASE_GOAL_CELEBRATION:
		_fail(19, "Goal #1 failed to enter GOAL_CELEBRATION (score=%d phase=%d)" % [int(mc.get("blue_score")), int(mc.get("phase"))])
		return
	# Fast-forward celebration timer cleanly through normal transition
	mc.set("_phase_timer", 0.15)
	if not await _wait_until(func() -> bool: return int(mc.get("phase")) == PHASE_PLAYING, 12.0, true):
		# If stoppage setup is still moving ref, advance to PLAYING cleanly
		if int(mc.get("phase")) == PHASE_STOPPAGE:
			mc.call("_start_faceoff", Vector3.ZERO, "CENTER ICE", true, {}, true)
			if not await _wait_until(func() -> bool: return int(mc.get("phase")) == PHASE_PLAYING, 12.0, true):
				_fail(20, "Failed to resume Phase.PLAYING after Goal #1 (phase=%d)" % int(mc.get("phase")))
				return
		else:
			_fail(20, "Failed to resume Phase.PLAYING after Goal #1 (phase=%d)" % int(mc.get("phase")))
			return
	_log("Goal #1 celebrated & resumed live play")

	# Score Goal #2 (reaches score_limit=2 -> GAME_OVER!)
	mc.call("_on_goal_entered", int(cfg.get("TEAM_BLUE")))
	mc.set("_phase_timer", 0.15)
	if not await _wait_until(func() -> bool: return int(mc.get("phase")) == PHASE_GAME_OVER, 10.0, true):
		_fail(21, "Match did not reach Phase.GAME_OVER after score limit (phase=%d)" % int(mc.get("phase")))
		return
	var hud: Node = mc.get("hud")
	if hud == null or not bool((hud.get("_gameover_overlay") as Control).visible):
		_fail(22, "Host Game Over overlay not visible")
		return
	_log("Round 1 reached GAME_OVER (score %d-%d)" % [int(mc.get("blue_score")), int(mc.get("coral_score"))])

	# Give guests time to receive gameover event & render box score
	if not await _pump_frames(1.0, false):
		_fail(23, "Host disconnected at GAME_OVER: " + _last_disconnect_reason)
		return

	# Host clicks RETURN TO LOBBY from Game Over!
	hud.emit_signal("lobby_requested")
	await process_frame
	await process_frame

	if main_node.get("_current_view") == null or str(main_node.get("_current_view").name) != "LobbyUI":
		_fail(24, "Host did not return to LobbyUI after hud.lobby_requested")
		return
	if not bool(net.get("is_online")) or bool(net.get("room_in_match")) or str(net.get("room_code")) != orig_code:
		_fail(25, "Host room state corrupted after returning to lobby (online=%s in_match=%s code=%s)" % [str(net.get("is_online")), str(net.get("room_in_match")), str(net.get("room_code"))])
		return
	if (net.get("room_players") as Array).size() != expected_players:
		_fail(26, "Player count dropped after returning to lobby (expected %d, got %d)" % [expected_players, (net.get("room_players") as Array).size()])
		return
	_log("Host returned cleanly to LobbyUI with all %d players connected!" % expected_players)

	# Hold in lobby for 1.5s to verify post-return stability and meta updates from guests
	if not await _pump_frames(1.5, false):
		_fail(27, "Host disconnected while back in lobby: " + _last_disconnect_reason)
		return
	if (net.get("room_players") as Array).size() != expected_players:
		_fail(28, "Player disconnected shortly after returning to lobby (got %d/%d)" % [(net.get("room_players") as Array).size(), expected_players])
		return

	# --- ROUND 2 (optional): Start 2nd match from lobby, pause for everyone, then Back to Lobby mid-match ---
	if rounds >= 2:
		var lobby2: Node = main_node.get("_current_view")
		lobby2.emit_signal("start_match_requested")
		await process_frame
		var mc2: Node = main_node.get("_current_view")
		if mc2 == null or str(mc2.name) != "MatchController":
			_fail(29, "Host failed to start Round 2 match from lobby")
			return
		if not await _pump_frames(1.0, true):
			_fail(30, "Host disconnected during Round 2")
			return
		# Toggle global pause then return to lobby mid-match
		mc2.call("_toggle_global_pause")
		await process_frame
		var hud2: Node = mc2.get("hud")
		hud2.emit_signal("lobby_requested")
		await process_frame
		await process_frame
		if main_node.get("_current_view") == null or str(main_node.get("_current_view").name) != "LobbyUI":
			_fail(31, "Host failed to return to LobbyUI from paused Round 2")
			return
		if paused:
			_fail(32, "SceneTree remained paused after returning to LobbyUI")
			return
		if not await _pump_frames(1.2, false):
			_fail(33, "Host disconnected after Round 2 return to lobby")
			return
		if (net.get("room_players") as Array).size() != expected_players:
			_fail(34, "Players dropped after Round 2 return to lobby (got %d/%d)" % [(net.get("room_players") as Array).size(), expected_players])
			return
		_log("Round 2 mid-match pause -> return to lobby verified with all %d players!" % expected_players)

	if _disconnect_count > 0:
		_fail(35, "Host saw %d disconnects: %s" % [_disconnect_count, _last_disconnect_reason])
		return

	print("HOST_OK")
	net.call("send_relay", {"kind": "test_done"}, 0)
	# Keep socket open briefly so guests receive test_done and exit cleanly
	await _pump_frames(0.8, false)
	quit(0)


func _run_guest(mode: String, pname: String, rounds: int, net: Node, cfg: Node, main_node: Node) -> void:
	if mode == "relay":
		var code := str(_args.get("code", ""))
		net.call("join_online_room", code, pname)
	else:
		var host_ip := str(_args.get("host-ip", "127.0.0.1"))
		var port := int(_args.get("port", "17777"))
		net.call("join_lan_room", "%s:%d" % [host_ip, port], pname, port)

	if not await _wait_until(func() -> bool: return _room_ready_emitted, 12.0):
		_fail(40, "Guest failed to join room (err=%s)" % _conn_error)
		return
	await process_frame
	var cur_v: Node = main_node.get("_current_view")
	if cur_v == null or str(cur_v.name) != "LobbyUI":
		_fail(41, "Guest expected LobbyUI after joining (got %s, in_match=%s)" % [str(cur_v.name) if cur_v != null else "null", str(net.get("room_in_match"))])
		return
	var orig_code := str(net.get("room_code"))
	_log("Joined LobbyUI (code=%s, peerId=%d)" % [orig_code, int(net.get("local_peer_id"))])
	net.call("send_relay", {"kind": "test_lobby_ready"}, int(net.get("host_peer_id")))

	# --- ROUND 1 ---
	if not await _wait_until(func() -> bool:
		var v: Node = main_node.get("_current_view")
		return v != null and str(v.name) == "MatchController"
	, 45.0):
		_fail(42, "Guest never entered MatchController for Round 1 (disconnects=%d)" % _disconnect_count)
		return
	_log("Entered Round 1 MatchController")

	# Wait for snapshots AND Game Over from host
	if not await _wait_until(func() -> bool: return _gameover_received, 45.0, true):
		_fail(43, "Guest never received gameover event in Round 1 (snaps=%d, disconnects=%d)" % [_snap_count, _disconnect_count])
		return
	if _snap_count < 5:
		_fail(44, "Guest received too few snapshots during Round 1 (%d)" % _snap_count)
		return

	var mc: Node = main_node.get("_current_view")
	var hud: Node = mc.get("hud")
	if int(mc.get("phase")) != PHASE_GAME_OVER or hud == null or not bool((hud.get("_gameover_overlay") as Control).visible):
		_fail(45, "Guest Game Over state/overlay invalid (phase=%d)" % int(mc.get("phase")))
		return
	var rematch_btn: Button = hud.get("_rematch_btn") as Button
	var lobby_btn: Button = hud.get("_gameover_lobby_btn") as Button
	if rematch_btn == null or not rematch_btn.disabled or lobby_btn == null or not lobby_btn.disabled:
		_fail(46, "Guest Game Over buttons should be disabled for non-host")
		return
	# Verify calling lobby_requested as guest does NOT desync guest out of match
	hud.emit_signal("lobby_requested")
	await process_frame
	if str(main_node.get("_current_view").name) != "MatchController":
		_fail(47, "Guest should not leave MatchController locally before host returns room to lobby")
		return
	_log("Round 1 GAME_OVER verified (snaps=%d, score=%d-%d)" % [_snap_count, int(mc.get("blue_score")), int(mc.get("coral_score"))])

	# Wait for host to return room to LobbyUI
	if not await _wait_until(func() -> bool:
		var v: Node = main_node.get("_current_view")
		return v != null and str(v.name) == "LobbyUI"
	, 15.0):
		_fail(48, "Guest did not return to LobbyUI when host returned (disconnects=%d)" % _disconnect_count)
		return
	if not bool(net.get("is_online")) or bool(net.get("room_in_match")) or str(net.get("room_code")) != orig_code:
		_fail(49, "Guest room state corrupted after returning to lobby (online=%s in_match=%s code=%s)" % [str(net.get("is_online")), str(net.get("room_in_match")), str(net.get("room_code"))])
		return
	_lobby_return_count += 1
	_log("Returned cleanly to LobbyUI after Round 1 (players=%d)" % (net.get("room_players") as Array).size())

	# Test post-return lobby interaction: toggle helmet color via set_local_meta
	var me: Dictionary = net.call("get_local_player_entry")
	net.call("set_local_meta", int(me.get("team", int(cfg.get("TEAM_CORAL")))), true, 3, bool(me.get("isGoalie", false)))
	await process_frame

	# --- ROUND 2 ---
	if rounds >= 2:
		if not await _wait_until(func() -> bool:
			var v: Node = main_node.get("_current_view")
			return v != null and str(v.name) == "MatchController"
		, 20.0):
			_fail(50, "Guest never entered Round 2 MatchController (disconnects=%d)" % _disconnect_count)
			return
		if not await _wait_until(func() -> bool:
			var v: Node = main_node.get("_current_view")
			return v != null and str(v.name) == "LobbyUI"
		, 20.0):
			_fail(51, "Guest never returned to LobbyUI after Round 2 (disconnects=%d)" % _disconnect_count)
			return
		if paused:
			_fail(52, "Guest SceneTree remained paused after Round 2 return to lobby")
			return
		_lobby_return_count += 1
		_log("Returned cleanly to LobbyUI after Round 2 (players=%d)" % (net.get("room_players") as Array).size())

	# Wait for host to complete its final post-lobby-return player count verification before exiting
	await _wait_until(func() -> bool: return _host_done, 10.0)
	if _disconnect_count > 0:
		_fail(53, "Guest experienced %d disconnect(s): %s" % [_disconnect_count, _last_disconnect_reason])
		return
	if not bool(net.get("is_online")):
		_fail(54, "Guest is_online became false at end of validation")
		return

	print("GUEST_OK")
	quit(0)
