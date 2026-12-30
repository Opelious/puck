extends Node3D
class_name MatchController

signal return_to_lobby_requested()
signal return_to_menu_requested()

enum Phase { COUNTDOWN, PLAYING, GOAL_CELEBRATION, GAME_OVER }

var arena: ArenaBuilder
var puck: PuckController
var hud: Node = null
var skaters: Dictionary = {} # player_id -> PlayerController
var local_player: PlayerController = null
var spectator_camera: Camera3D = null

var phase: int = Phase.COUNTDOWN
var blue_score: int = 0
var coral_score: int = 0
var time_remaining: float = 240.0
var is_overtime: bool = false
var is_free_skate: bool = false

var _phase_timer: float = 2.6
var _last_countdown_num: int = 4
var _net_send_accum: float = 0.0
var _is_paused: bool = false

const BOT_NAMES := [
	"Bloop", "Ziggy", "Mochi", "Fizz", "Pebble", "Waffle", "Pip", "Noodle", "Doodle", "Gummy"
]


func _ready() -> void:
	arena = ArenaBuilder.new()
	arena.name = "Arena"
	add_child(arena)
	arena.goal_entered.connect(_on_goal_entered)

	puck = PuckController.new()
	puck.name = "Puck"
	puck.is_authoritative = NetworkManager.is_host
	add_child(puck)

	spectator_camera = Camera3D.new()
	spectator_camera.name = "SpectatorCamera"
	add_child(spectator_camera)
	spectator_camera.look_at_from_position(Vector3(0.0, 14.5, 22.0), Vector3.ZERO, Vector3.UP)

	var hud_script: GDScript = load("res://scripts/ui/MatchHUD.gd")
	hud = hud_script.new()
	hud.name = "MatchHUD"
	add_child(hud)
	hud.resume_requested.connect(_resume_game)
	hud.rematch_requested.connect(_request_rematch)
	hud.lobby_requested.connect(func() -> void:
		_set_mouse_captured(false)
		return_to_lobby_requested.emit()
	)
	hud.menu_requested.connect(func() -> void:
		_set_mouse_captured(false)
		return_to_menu_requested.emit()
	)

	NetworkManager.relay_message.connect(_on_relay_message)
	NetworkManager.room_updated.connect(_on_room_updated)

	is_free_skate = str(GameConfig.match_settings.get("mode", "quick")) == "free_skate"
	time_remaining = float(GameConfig.match_settings.get("match_minutes", 4)) * 60.0
	_spawn_roster()
	_start_faceoff()
	_set_mouse_captured(true)


func _exit_tree() -> void:
	_set_mouse_captured(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if phase == Phase.GAME_OVER:
			return
		_is_paused = not _is_paused
		_set_mouse_captured(not _is_paused)
		if hud != null:
			hud.set_pause_visible(_is_paused)
	elif event is InputEventMouseButton and event.pressed and not _is_paused and phase != Phase.GAME_OVER:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_set_mouse_captured(true)


func _physics_process(delta: float) -> void:
	var skater_list := skaters.values()

	if NetworkManager.is_host:
		_step_match_flow(delta)

	for s in skater_list:
		if is_instance_valid(s):
			s.controls_locked = _is_paused or phase == Phase.COUNTDOWN or phase == Phase.GAME_OVER
			s.step_simulation(delta, puck, skater_list)

	# Network sync (30 Hz)
	if NetworkManager.is_online:
		_net_send_accum += delta
		if _net_send_accum >= 0.033:
			_net_send_accum = 0.0
			if NetworkManager.is_host:
				_broadcast_snapshot()
			elif local_player != null:
				NetworkManager.send_relay({
					"kind": "inp",
					"d": local_player.serialize_input_packet(),
				}, NetworkManager.host_peer_id)

	_update_hud_and_jumbotron()


func _step_match_flow(delta: float) -> void:
	match phase:
		Phase.COUNTDOWN:
			_phase_timer -= delta
			var num := int(ceil(_phase_timer))
			if num != _last_countdown_num and num > 0:
				_last_countdown_num = num
				SoundSynth.play_sfx("countdown", -4.0, 0.95 + float(3 - num) * 0.1)
				if hud != null:
					hud.show_banner(str(num), "GET READY!", Color(1.0, 0.88, 0.28), 0.9)
			if _phase_timer <= 0.0:
				phase = Phase.PLAYING
				SoundSynth.play_sfx("faceoff", -1.0)
				if hud != null:
					hud.show_banner("DROP THE PUCK!", "SKATE & SCORE!", Color(0.26, 0.94, 0.68), 1.0)
				_broadcast_event("faceoff", {})

		Phase.PLAYING:
			if not is_free_skate and not is_overtime:
				time_remaining = maxf(0.0, time_remaining - delta)
				if time_remaining <= 0.0:
					if blue_score == coral_score:
						is_overtime = true
						SoundSynth.play_sfx("faceoff", 0.0, 1.15)
						if hud != null:
							hud.show_banner("OVERTIME!", "NEXT GOAL WINS!", Color(1.0, 0.62, 0.22), 2.4)
						_broadcast_event("overtime", {})
					else:
						_end_match()

		Phase.GOAL_CELEBRATION:
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				var limit := int(GameConfig.match_settings.get("score_limit", 5))
				if not is_free_skate and (is_overtime or blue_score >= limit or coral_score >= limit):
					_end_match()
				else:
					_start_faceoff()

		Phase.GAME_OVER:
			pass


func _spawn_roster() -> void:
	for s in skaters.values():
		if is_instance_valid(s):
			s.queue_free()
	skaters.clear()
	local_player = null

	var blue_list: Array = []
	var coral_list: Array = []

	# 1. Human players from NetworkManager.room_players
	for p_entry in NetworkManager.room_players:
		var pid := int(p_entry.get("peerId", 1))
		var pname := str(p_entry.get("name", "Skater"))
		var pteam := int(p_entry.get("team", GameConfig.TEAM_BLUE))
		var pcol := int(p_entry.get("colorIndex", 0))
		if pteam == GameConfig.TEAM_SPECTATOR:
			continue
		var entry := {"id": pid, "name": pname, "team": pteam, "color": pcol, "bot": false, "goalie": false}
		if pteam == GameConfig.TEAM_BLUE:
			blue_list.append(entry)
		else:
			coral_list.append(entry)

	# 2. Fill AI bots per team from match_settings
	var bots_per_team := int(GameConfig.match_settings.get("bots_per_team", 1))
	var use_goalies := bool(GameConfig.match_settings.get("goalie_bots", true))
	var next_bot_id := 100

	if is_free_skate:
		bots_per_team = 0

	for b in range(bots_per_team):
		var bname: String = "[BOT] " + str(BOT_NAMES[(b * 2) % BOT_NAMES.size()])
		blue_list.append({"id": next_bot_id, "name": bname, "team": GameConfig.TEAM_BLUE, "color": b % 6, "bot": true, "goalie": false})
		next_bot_id += 1
		var cname: String = "[BOT] " + str(BOT_NAMES[(b * 2 + 1) % BOT_NAMES.size()])
		coral_list.append({"id": next_bot_id, "name": cname, "team": GameConfig.TEAM_CORAL, "color": (b + 3) % 6, "bot": true, "goalie": false})
		next_bot_id += 1

	# 3. Optional Goalie Bots!
	if use_goalies:
		blue_list.append({"id": 900, "name": "Goalie Berry", "team": GameConfig.TEAM_BLUE, "color": 0, "bot": true, "goalie": true})
		coral_list.append({"id": 901, "name": "Goalie Peach", "team": GameConfig.TEAM_CORAL, "color": 1, "bot": true, "goalie": true})

	for entry in blue_list + coral_list:
		var pc := PlayerController.new()
		pc.name = "Skater_%d" % int(entry["id"])
		pc.is_authoritative = NetworkManager.is_host
		add_child(pc)
		var is_local := (not bool(entry["bot"])) and (int(entry["id"]) == NetworkManager.local_peer_id)
		pc.configure(
			int(entry["id"]),
			str(entry["name"]),
			int(entry["team"]),
			int(entry["color"]),
			is_local,
			bool(entry["bot"]),
			bool(entry["goalie"])
		)
		pc.body_check_landed.connect(_on_body_check)
		pc.call_for_pass.connect(_on_call_for_pass)
		if pc.stick != null:
			pc.stick.shot_fired.connect(func(power: float, is_one_timer: bool) -> void:
				if is_one_timer:
					_show_callout("GOLDEN ONE-TIMER!", Color(1.0, 0.86, 0.22))
			)
		skaters[int(entry["id"])] = pc
		if is_local:
			local_player = pc

	if local_player == null and spectator_camera != null:
		spectator_camera.current = true


func _start_faceoff() -> void:
	phase = Phase.PLAYING if is_free_skate else Phase.COUNTDOWN
	_phase_timer = 2.4
	_last_countdown_num = 4
	puck.reset_for_faceoff(Vector3(0.0, 0.42, 0.0))

	var blue_skaters: Array = []
	var coral_skaters: Array = []
	for s in skaters.values():
		if not is_instance_valid(s):
			continue
		if s.is_goalie:
			var gz := -GameConfig.GOAL_LINE_Z + 1.4 if s.team == GameConfig.TEAM_BLUE else GameConfig.GOAL_LINE_Z - 1.4
			var gyaw := PI if s.team == GameConfig.TEAM_BLUE else 0.0
			s.set_spawn(Vector3(0.0, 0.1, gz), gyaw)
		elif s.team == GameConfig.TEAM_BLUE:
			blue_skaters.append(s)
		else:
			coral_skaters.append(s)

	var offsets := [Vector2(0.0, 3.2), Vector2(-3.8, 6.2), Vector2(3.8, 6.2), Vector2(-2.5, 9.6), Vector2(2.5, 9.6)]
	for i in range(blue_skaters.size()):
		var off: Vector2 = offsets[i % offsets.size()]
		blue_skaters[i].set_spawn(Vector3(off.x, 0.1, -off.y), PI) # Facing +Z toward Coral goal
	for i in range(coral_skaters.size()):
		var off: Vector2 = offsets[i % offsets.size()]
		coral_skaters[i].set_spawn(Vector3(-off.x, 0.1, off.y), 0.0) # Facing -Z toward Blue goal


func _on_goal_entered(scoring_team: int) -> void:
	if not NetworkManager.is_host:
		return
	if phase != Phase.PLAYING:
		return

	if scoring_team == GameConfig.TEAM_BLUE:
		blue_score += 1
	else:
		coral_score += 1

	var scorer := puck.last_touch_name if puck.last_touch_team == scoring_team and not puck.last_touch_name.is_empty() else GameConfig.get_team_name(scoring_team)
	var assist := ""
	if not puck.prev_touch_name.is_empty() and puck.prev_touch_name != scorer and puck.last_touch_team == scoring_team:
		assist = "Assist: " + puck.prev_touch_name

	phase = Phase.GOAL_CELEBRATION
	_phase_timer = 3.0
	var goal_z := GameConfig.GOAL_LINE_Z if scoring_team == GameConfig.TEAM_BLUE else -GameConfig.GOAL_LINE_Z
	_play_goal_fx(scoring_team, scorer, assist, Vector3(0.0, 0.0, goal_z))
	_broadcast_event("goal", {
		"team": scoring_team,
		"scorer": scorer,
		"assist": assist,
		"bs": blue_score,
		"cs": coral_score,
	})


func _play_goal_fx(scoring_team: int, scorer: String, assist: String, goal_pos: Vector3) -> void:
	SoundSynth.play_sfx("goal_horn", 0.5)
	arena.trigger_goal_celebration(scoring_team, goal_pos)
	for s in skaters.values():
		if is_instance_valid(s) and s.team == scoring_team and s.avatar != null:
			s.avatar.trigger_squash(Vector3(0.75, 1.38, 0.75))
	var subtitle := "SCORED BY %s!" % scorer.to_upper()
	if not assist.is_empty():
		subtitle += "  •  " + assist
	if hud != null:
		hud.show_banner("GOAL!!", subtitle, GameConfig.get_team_color(scoring_team), 2.8)


func _end_match() -> void:
	phase = Phase.GAME_OVER
	_set_mouse_captured(false)
	var winner_team := GameConfig.TEAM_BLUE if blue_score >= coral_score else GameConfig.TEAM_CORAL
	SoundSynth.play_sfx("goal_horn", 0.0, 1.08)
	if hud != null:
		hud.show_game_over(winner_team, blue_score, coral_score)
	_broadcast_event("gameover", {"winner": winner_team, "bs": blue_score, "cs": coral_score})


func _request_rematch() -> void:
	if not NetworkManager.is_host:
		return
	blue_score = 0
	coral_score = 0
	is_overtime = false
	time_remaining = float(GameConfig.match_settings.get("match_minutes", 4)) * 60.0
	if hud != null:
		hud.hide_game_over()
	_start_faceoff()
	_set_mouse_captured(true)
	_broadcast_event("rematch", {})


func _on_body_check(victim_name: String) -> void:
	_show_callout("BONK! Checked %s!" % victim_name, Color(1.0, 0.58, 0.24))


func _on_call_for_pass(requester: CharacterBody3D) -> void:
	for s in skaters.values():
		if is_instance_valid(s) and s.is_bot and s.team == requester.team:
			var ai: Node = s.get_node_or_null("BotAI")
			if ai != null and ai.has_method("notify_pass_request"):
				ai.notify_pass_request(requester)
	_show_callout("PASS CALLED!", Color(0.45, 0.95, 1.0))


func _show_callout(text: String, color: Color) -> void:
	if hud != null:
		hud.show_callout(text, color)


func _broadcast_snapshot() -> void:
	var sk_arr := []
	for pid in skaters.keys():
		var s: PlayerController = skaters[pid]
		if not is_instance_valid(s):
			continue
		sk_arr.append([
			int(pid),
			snappedf(s.global_position.x, 0.02),
			snappedf(s.global_position.y, 0.02),
			snappedf(s.global_position.z, 0.02),
			snappedf(s.look_yaw, 0.01),
			snappedf(s.stick.stick_offset.x if s.stick else 0.0, 0.02),
			snappedf(s.stick.stick_offset.y if s.stick else 0.0, 0.02),
			snappedf(s.stick.charge_amount if s.stick else 0.0, 0.02),
		])
	NetworkManager.send_relay({
		"kind": "snap",
		"p": [
			snappedf(puck.global_position.x, 0.02),
			snappedf(puck.global_position.y, 0.02),
			snappedf(puck.global_position.z, 0.02),
			snappedf(puck.linear_velocity.x, 0.05),
			snappedf(puck.linear_velocity.y, 0.05),
			snappedf(puck.linear_velocity.z, 0.05),
			puck.is_power_shot,
			puck.last_touch_team,
		],
		"s": sk_arr,
		"bs": blue_score,
		"cs": coral_score,
		"t": snappedf(time_remaining, 0.1),
		"ot": is_overtime,
		"ph": phase,
	}, 0)


func _broadcast_event(ev_name: String, data: Dictionary) -> void:
	if not NetworkManager.is_online or not NetworkManager.is_host:
		return
	NetworkManager.send_relay({"kind": "ev", "ev": ev_name, "d": data}, 0)


func _on_relay_message(from_peer: int, payload: Dictionary) -> void:
	var kind := str(payload.get("kind", ""))
	if kind == "inp" and NetworkManager.is_host:
		if skaters.has(from_peer):
			skaters[from_peer].apply_remote_input(payload.get("d", {}))
	elif kind == "snap" and not NetworkManager.is_host:
		var p_arr: Array = payload.get("p", [])
		if p_arr.size() >= 8:
			puck.apply_network_state(
				Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])),
				Vector3(float(p_arr[3]), float(p_arr[4]), float(p_arr[5])),
				bool(p_arr[6]),
				int(p_arr[7])
			)
		for row in payload.get("s", []):
			if typeof(row) == TYPE_ARRAY and row.size() >= 8:
				var pid := int(row[0])
				if skaters.has(pid):
					skaters[pid].apply_network_snapshot(
						Vector3(float(row[1]), float(row[2]), float(row[3])),
						float(row[4]),
						Vector2(float(row[5]), float(row[6])),
						float(row[7])
					)
		blue_score = int(payload.get("bs", blue_score))
		coral_score = int(payload.get("cs", coral_score))
		time_remaining = float(payload.get("t", time_remaining))
		is_overtime = bool(payload.get("ot", is_overtime))
		phase = int(payload.get("ph", phase))
	elif kind == "ev" and not NetworkManager.is_host:
		var ev := str(payload.get("ev", ""))
		var d: Dictionary = payload.get("d", {})
		if ev == "goal":
			blue_score = int(d.get("bs", blue_score))
			coral_score = int(d.get("cs", coral_score))
			var st := int(d.get("team", 0))
			var gz := GameConfig.GOAL_LINE_Z if st == GameConfig.TEAM_BLUE else -GameConfig.GOAL_LINE_Z
			_play_goal_fx(st, str(d.get("scorer", "")), str(d.get("assist", "")), Vector3(0.0, 0.0, gz))
		elif ev == "gameover":
			blue_score = int(d.get("bs", blue_score))
			coral_score = int(d.get("cs", coral_score))
			phase = Phase.GAME_OVER
			_set_mouse_captured(false)
			if hud != null:
				hud.show_game_over(int(d.get("winner", 0)), blue_score, coral_score)
		elif ev == "rematch":
			if hud != null:
				hud.hide_game_over()
			_set_mouse_captured(true)
		elif ev == "faceoff":
			SoundSynth.play_sfx("faceoff", -1.0)
			if hud != null:
				hud.show_banner("DROP THE PUCK!", "SKATE & SCORE!", Color(0.26, 0.94, 0.68), 1.0)
		elif ev == "overtime":
			if hud != null:
				hud.show_banner("OVERTIME!", "NEXT GOAL WINS!", Color(1.0, 0.62, 0.22), 2.4)


func _on_room_updated(_players: Array, _settings: Dictionary, in_match: bool) -> void:
	if not in_match and NetworkManager.is_online:
		_set_mouse_captured(false)
		return_to_lobby_requested.emit()


func _update_hud_and_jumbotron() -> void:
	var clock_str := "FREE SKATE" if is_free_skate else ("OT!" if is_overtime else _format_clock(time_remaining))
	if arena != null:
		arena.update_jumbotron(blue_score, coral_score, clock_str)
	if hud != null:
		var charge := local_player.stick.charge_amount if local_player != null and local_player.stick != null else 0.0
		var stamina := local_player.stamina if local_player != null else 2.0
		var loft := local_player.blade_loft if local_player != null else 0.25
		var speed := Vector2(local_player.velocity.x, local_player.velocity.z).length() if local_player != null else 0.0
		hud.update_hud(blue_score, coral_score, clock_str, charge, stamina, loft, speed, NetworkManager.room_code, NetworkManager.ping_ms)


func _format_clock(secs: float) -> String:
	var total := maxi(0, int(ceil(secs)))
	return "%02d:%02d" % [total / 60, total % 60]


func _resume_game() -> void:
	_is_paused = false
	if hud != null:
		hud.set_pause_visible(false)
	_set_mouse_captured(true)


func _set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
