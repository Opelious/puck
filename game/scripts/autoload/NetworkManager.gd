extends Node

signal room_ready(code: String, peer_id: int, is_host: bool)
signal room_updated(players: Array, settings: Dictionary, in_match: bool)
signal relay_message(from_peer: int, payload: Dictionary)
signal voice_packet_received(from_peer: int, packet: PackedByteArray)
signal connection_error(message: String)
signal disconnected()
signal ping_updated(ms: int)
signal lan_games_updated(games: Array)

const DEFAULT_LAN_PORT := 7777
const LAN_DISCOVERY_PORT := 7778
const VOICE_PACKET_MAGIC := 0x56
const VOICE_MAX_PACKET_BYTES := 1024

var is_online: bool = false
var is_lan: bool = false
var last_was_lan: bool = false
var last_disconnect_reason: String = ""
var is_host: bool = true
var local_peer_id: int = 1
var host_peer_id: int = 1
var room_code: String = ""
var room_players: Array = []
var room_in_match: bool = false
var ping_ms: int = 0
var lan_port: int = DEFAULT_LAN_PORT
var lan_host_ip: String = ""

var _socket: WebSocketPeer = null
var _pending_action: Dictionary = {}
var _was_open: bool = false
var _ping_timer: float = 0.0
var _connected_at_ms: int = 0
var _online_role_overrides: Dictionary = {} # peer_id -> {"team": int, "isGoalie": bool} (compat fallback for older relay servers)

# Built-in LAN/Wi-Fi WebSocket host & UDP auto-discovery (no cloud relay or internet required!)
var _lan_server: TCPServer = null
var _lan_pending_peers: Array[Dictionary] = [] # [{"ws": WebSocketPeer, "time": float}]
var _lan_clients: Dictionary = {}              # peer_id -> WebSocketPeer
var _lan_next_peer_id: int = 2
var _lan_broadcaster: PacketPeerUDP = null
var _lan_beacon_timer: float = 0.0

var _lan_listener: PacketPeerUDP = null
var _discovered_lan_games: Dictionary = {}     # "ip:port" -> Dictionary
var _lan_prune_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	stop_lan_discovery()
	_cleanup_lan_host()
	_cleanup_socket()


func _process(delta: float) -> void:
	if _lan_listener != null:
		_step_lan_discovery(delta)

	if _lan_server != null:
		_step_lan_host(delta)
		return

	if _socket == null:
		return

	_socket.poll()
	var state := _socket.get_ready_state()

	match state:
		WebSocketPeer.STATE_OPEN:
			if not _was_open:
				_was_open = true
				_connected_at_ms = Time.get_ticks_msec()
				if not _pending_action.is_empty():
					_send_raw(_pending_action)
					_pending_action.clear()

			while _socket.get_available_packet_count() > 0:
				var pkt := _socket.get_packet()
				var is_str := _socket.was_string_packet()
				if is_str:
					_handle_message(pkt.get_string_from_utf8())
				elif pkt.size() >= 9 and pkt.size() <= VOICE_MAX_PACKET_BYTES and pkt[0] == VOICE_PACKET_MAGIC:
					var from_peer := int(pkt.decode_u16(1))
					voice_packet_received.emit(from_peer, pkt)

			_ping_timer += delta
			if _ping_timer >= 4.0:
				_ping_timer = 0.0
				_send_raw({"type": "ping", "t": Time.get_ticks_msec()})

		WebSocketPeer.STATE_CLOSED:
			var close_code := _socket.get_close_code()
			var close_reason := _socket.get_close_reason()
			var was_online := is_online
			var was_lan := is_lan
			last_was_lan = was_lan
			var had_pending := not _pending_action.is_empty()
			var target_ip := lan_host_ip
			_cleanup_socket()
			if had_pending:
				if was_lan:
					connection_error.emit("Could not connect to LAN host (%s). Check IP, Wi-Fi, or firewall." % target_ip)
				else:
					connection_error.emit("Could not connect to relay server. Check URL or internet connection.")
			elif was_online:
				var alive_s := maxi(0, int((Time.get_ticks_msec() - _connected_at_ms) / 1000)) if _connected_at_ms > 0 else 0
				push_warning("NetworkManager: WebSocket closed (lan=%s, code=%d, reason='%s', alive=%ds)" % [str(was_lan), close_code, close_reason, alive_s])
				if last_disconnect_reason.is_empty():
					if close_code > 0 and close_code != 1000:
						last_disconnect_reason = "Disconnected from %s room (code %d%s, %ds)." % [
							"LAN" if was_lan else "online",
							close_code,
							(": " + close_reason) if not close_reason.is_empty() else "",
							alive_s
						]
					else:
						last_disconnect_reason = "Disconnected from %s room (connection dropped after %ds)." % [
							"LAN" if was_lan else "online",
							alive_s
						]
				disconnected.emit()


func get_local_lan_ip() -> String:
	var fallback := ""
	for addr in IP.get_local_addresses():
		var s := str(addr).strip_edges()
		if s.find(":") != -1 or s.begins_with("127.") or s.begins_with("169.254."):
			continue
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			return s
		if fallback.is_empty():
			fallback = s
	return fallback if not fallback.is_empty() else "127.0.0.1"


func start_offline_session() -> void:
	leave_room()
	is_online = false
	is_lan = false
	is_host = true
	local_peer_id = 1
	host_peer_id = 1
	room_code = "SOLO"
	room_in_match = false
	room_players = [{
		"peerId": 1,
		"name": GameConfig.player_name,
		"team": GameConfig.TEAM_BLUE,
		"isGoalie": false,
		"ready": true,
		"inMenu": false,
		"colorIndex": GameConfig.helmet_color_index,
		"appearance": GameConfig.get_local_appearance_dict(),
		"isHost": true,
	}]


func host_online_room(player_name: String, settings: Dictionary) -> void:
	stop_lan_discovery()
	_connect_and_send(GameConfig.relay_url.strip_edges(), false, {
		"type": "create_room",
		"name": player_name,
		"version": GameConfig.get_network_version(),
		"settings": settings.duplicate(true),
		"colorIndex": GameConfig.helmet_color_index,
		"appearance": GameConfig.get_local_appearance_dict(),
	})


func join_online_room(code: String, player_name: String) -> void:
	var clean_code := code.strip_edges().to_upper()
	if clean_code.is_empty():
		connection_error.emit("Please enter a room code first!")
		return
	stop_lan_discovery()
	_connect_and_send(GameConfig.relay_url.strip_edges(), false, {
		"type": "join_room",
		"code": clean_code,
		"name": player_name,
		"version": GameConfig.get_network_version(),
		"colorIndex": GameConfig.helmet_color_index,
		"appearance": GameConfig.get_local_appearance_dict(),
	})


func host_lan_room(player_name: String, settings: Dictionary, port: int = DEFAULT_LAN_PORT) -> bool:
	leave_room()
	stop_lan_discovery()

	var server := TCPServer.new()
	var bound_port := -1
	for try_port in range(port, port + 10):
		if server.listen(try_port, "*") == OK:
			bound_port = try_port
			break
	if bound_port < 0:
		connection_error.emit("Could not start LAN host (ports %d-%d unavailable)." % [port, port + 9])
		return false

	_lan_server = server
	_lan_pending_peers.clear()
	_lan_clients.clear()
	_lan_next_peer_id = 2
	lan_port = bound_port
	lan_host_ip = get_local_lan_ip()

	is_online = true
	is_lan = true
	is_host = true
	local_peer_id = 1
	host_peer_id = 1
	ping_ms = 0
	room_in_match = false
	room_code = lan_host_ip if bound_port == DEFAULT_LAN_PORT else ("%s:%d" % [lan_host_ip, bound_port])
	GameConfig.match_settings = settings.duplicate(true)
	room_players = [{
		"peerId": 1,
		"name": player_name.strip_edges() if not player_name.strip_edges().is_empty() else "Skater",
		"team": GameConfig.TEAM_BLUE,
		"isGoalie": false,
		"ready": false,
		"inMenu": false,
		"colorIndex": GameConfig.helmet_color_index,
		"appearance": GameConfig.get_local_appearance_dict(),
		"isHost": true,
	}]

	# Start UDP broadcast beacon so friends on the same Wi-Fi/LAN auto-discover this room!
	_lan_broadcaster = PacketPeerUDP.new()
	_lan_broadcaster.set_broadcast_enabled(true)
	_lan_broadcaster.set_dest_address("255.255.255.255", LAN_DISCOVERY_PORT)
	_lan_beacon_timer = 0.0
	_send_lan_beacon()

	room_ready.emit(room_code, local_peer_id, true)
	room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
	return true


func join_lan_room(address: String, player_name: String, default_port: int = DEFAULT_LAN_PORT) -> void:
	var raw := address.strip_edges()
	if raw.is_empty():
		connection_error.emit("Enter the Host's LAN / Wi-Fi IP address first!")
		return
	if raw.begins_with("ws://"):
		raw = raw.substr(5)
	elif raw.begins_with("wss://"):
		raw = raw.substr(6)
	var slash_idx := raw.find("/")
	if slash_idx >= 0:
		raw = raw.substr(0, slash_idx)

	var host_ip := raw
	var target_port := default_port
	var colon_idx := raw.rfind(":")
	if colon_idx > 0:
		host_ip = raw.substr(0, colon_idx).strip_edges()
		var p_num := int(raw.substr(colon_idx + 1).strip_edges())
		if p_num > 0 and p_num <= 65535:
			target_port = p_num
	if host_ip.is_empty():
		connection_error.emit("Invalid LAN IP address!")
		return

	stop_lan_discovery()
	lan_host_ip = host_ip
	lan_port = target_port
	var ws_url := "ws://%s:%d" % [host_ip, target_port]
	_connect_and_send(ws_url, true, {
		"type": "join_room",
		"code": host_ip if target_port == DEFAULT_LAN_PORT else ("%s:%d" % [host_ip, target_port]),
		"name": player_name.strip_edges() if not player_name.strip_edges().is_empty() else "Skater",
		"version": GameConfig.get_network_version(),
		"colorIndex": GameConfig.helmet_color_index,
		"appearance": GameConfig.get_local_appearance_dict(),
	})


func start_lan_discovery() -> void:
	if _lan_listener != null:
		return
	_discovered_lan_games.clear()
	_lan_prune_timer = 0.0
	var udp := PacketPeerUDP.new()
	if udp.bind(LAN_DISCOVERY_PORT, "*") == OK:
		_lan_listener = udp


func stop_lan_discovery() -> void:
	if _lan_listener != null:
		_lan_listener.close()
		_lan_listener = null
	_discovered_lan_games.clear()


func get_discovered_lan_games() -> Array:
	var out: Array = []
	for g in _discovered_lan_games.values():
		out.append(g)
	return out


func leave_room(close_for_all: bool = false) -> void:
	last_disconnect_reason = ""
	if _lan_server != null:
		if close_for_all or is_host:
			_lan_broadcast({
				"type": "room_closed",
				"reason": "Host closed the match.",
			})
		_cleanup_lan_host()
		is_online = false
		is_lan = false
		is_host = true
		room_code = ""
		room_in_match = false
		ping_ms = 0
		return
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if close_for_all and is_host:
			# Broadcast host_closed via relay (backwards-compatible) AND close_room on updated relay servers!
			_send_raw({"type": "relay", "to": 0, "payload": {"t": "host_closed"}})
			_send_raw({"type": "close_room", "reason": "Host closed the match."})
		else:
			_send_raw({"type": "leave_room"})
		_socket.close(1000, "Host closed room" if (close_for_all and is_host) else "Leaving room")
	_cleanup_socket()


func get_room_max_refs() -> int:
	var ts := clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, GameConfig.MAX_TEAM_SKATERS)
	var two_r := bool(GameConfig.match_settings.get("two_refs", true))
	return 2 if (ts >= 5 and two_r) else 1


func count_room_roles(exclude_peer_id: int = -1) -> Dictionary:
	var active := 0
	var blue_sk := 0
	var blue_g := 0
	var coral_sk := 0
	var coral_g := 0
	var refs := 0
	var specs := 0
	for p in room_players:
		if int(p.get("peerId", -1)) == exclude_peer_id:
			continue
		var tm := int(p.get("team", GameConfig.TEAM_SPECTATOR))
		var is_g := bool(p.get("isGoalie", false))
		if tm == GameConfig.TEAM_BLUE:
			active += 1
			if is_g:
				blue_g += 1
			else:
				blue_sk += 1
		elif tm == GameConfig.TEAM_CORAL:
			active += 1
			if is_g:
				coral_g += 1
			else:
				coral_sk += 1
		elif tm == GameConfig.TEAM_REFEREE:
			active += 1
			refs += 1
		else:
			specs += 1
	return {
		"active": active,
		"blue_skaters": blue_sk,
		"blue_goalies": blue_g,
		"coral_skaters": coral_sk,
		"coral_goalies": coral_g,
		"refs": refs,
		"spectators": specs,
	}


func can_peer_take_role(peer_id: int, team: int, is_goalie: bool = false, by_host_override: bool = false) -> bool:
	if team == GameConfig.TEAM_SPECTATOR:
		return true # Anyone who wants to watch can always spectate!
	var is_host_peer := (peer_id == host_peer_id)
	var allow_midgame_teams := bool(GameConfig.match_settings.get("allow_midgame_join_teams", true))
	var allow_open_ref := bool(GameConfig.match_settings.get("allow_open_ref", false))
	if team == GameConfig.TEAM_REFEREE:
		# Anti-griefing: unless host opened ref join, ONLY the host can manually assign refs!
		if not allow_open_ref and not by_host_override and not is_host_peer:
			return false
	elif room_in_match and not by_host_override and not is_host_peer and not allow_midgame_teams:
		# Host disallowed mid-game team switching -> late-joiners stay watchers!
		return false
	var c := count_room_roles(peer_id)
	if int(c["active"]) >= GameConfig.MAX_ACTIVE_PLAYERS:
		return false
	var team_size := clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, GameConfig.MAX_TEAM_SKATERS)
	if team == GameConfig.TEAM_REFEREE:
		return int(c["refs"]) < get_room_max_refs()
	if team == GameConfig.TEAM_BLUE:
		return int(c["blue_goalies"]) < 1 if is_goalie else int(c["blue_skaters"]) < team_size
	if team == GameConfig.TEAM_CORAL:
		return int(c["coral_goalies"]) < 1 if is_goalie else int(c["coral_skaters"]) < team_size
	return false


func host_assign_ref(target_peer_id: int, assign_as_ref: bool = true) -> bool:
	if not is_host:
		return false
	var target_team := GameConfig.TEAM_REFEREE if assign_as_ref else GameConfig.TEAM_SPECTATOR
	if assign_as_ref and not can_peer_take_role(target_peer_id, GameConfig.TEAM_REFEREE, false, true):
		return false
	if not is_online:
		for p in room_players:
			if int(p.get("peerId", -1)) == target_peer_id:
				p["team"] = target_team
				p["isGoalie"] = false
				room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
				return true
		return false
	if _lan_server != null:
		return _lan_host_assign_ref(target_peer_id, assign_as_ref)
	if assign_as_ref:
		_online_role_overrides[target_peer_id] = {"team": GameConfig.TEAM_REFEREE, "isGoalie": false}
		_send_raw({"type": "relay", "to": 0, "payload": {"t": "role_override", "pid": target_peer_id, "team": GameConfig.TEAM_REFEREE, "g": false}})
	else:
		_online_role_overrides.erase(target_peer_id)
		_send_raw({"type": "relay", "to": 0, "payload": {"t": "role_override_clear", "pid": target_peer_id}})
	if target_peer_id == local_peer_id:
		set_local_meta(target_team, true, -1, false)
	else:
		_send_raw({
			"type": "assign_ref",
			"targetPeerId": target_peer_id,
			"assign": assign_as_ref,
		})
	_apply_online_role_overrides()
	room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
	return true


func set_local_ready_state(ready: bool, in_menu: bool = false) -> void:
	var me := get_local_player_entry()
	var team := int(me.get("team", GameConfig.TEAM_BLUE))
	var is_g := bool(me.get("isGoalie", false))
	var col_idx := int(me.get("colorIndex", GameConfig.helmet_color_index))
	set_local_meta(team, ready, col_idx, is_g, in_menu)


func set_local_meta(team: int, ready: bool = true, color_index: int = -1, is_goalie: bool = false, in_menu: bool = false) -> void:
	var clean_goalie := is_goalie and (team == GameConfig.TEAM_BLUE or team == GameConfig.TEAM_CORAL)
	var eff_color := color_index if color_index >= 0 else GameConfig.helmet_color_index
	var local_app := GameConfig.get_local_appearance_dict()
	if not is_online:
		if room_players.size() > 0:
			if not can_peer_take_role(local_peer_id, team, clean_goalie, is_host):
				return
			room_players[0]["name"] = GameConfig.player_name
			room_players[0]["team"] = team
			room_players[0]["isGoalie"] = clean_goalie
			room_players[0]["ready"] = ready
			room_players[0]["inMenu"] = in_menu
			room_players[0]["colorIndex"] = eff_color
			room_players[0]["appearance"] = local_app
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
		return

	if _lan_server != null:
		_lan_update_peer_meta(local_peer_id, GameConfig.player_name, team, ready, eff_color, clean_goalie, local_app, in_menu)
		return

	var msg := {
		"type": "set_meta",
		"name": GameConfig.player_name,
		"team": team,
		"isGoalie": clean_goalie,
		"ready": ready,
		"inMenu": in_menu,
		"colorIndex": eff_color,
		"appearance": local_app,
	}
	_send_raw(msg)
	if team == GameConfig.TEAM_REFEREE or clean_goalie:
		if can_peer_take_role(local_peer_id, team, clean_goalie, is_host):
			_online_role_overrides[local_peer_id] = {"team": team, "isGoalie": clean_goalie}
			_send_raw({"type": "relay", "to": 0, "payload": {"t": "role_override", "pid": local_peer_id, "team": team, "g": clean_goalie}})
			_apply_online_role_overrides()
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
	else:
		if _online_role_overrides.has(local_peer_id):
			_online_role_overrides.erase(local_peer_id)
			_send_raw({"type": "relay", "to": 0, "payload": {"t": "role_override_clear", "pid": local_peer_id}})


func update_room_settings(settings: Dictionary, in_match: bool) -> void:
	var was_in_match := room_in_match
	GameConfig.match_settings = settings.duplicate(true)
	room_in_match = in_match
	if not is_online:
		room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
		return
	if not is_host:
		return
	if _lan_server != null:
		if was_in_match and not in_match:
			for p in room_players:
				p["ready"] = false
				p["inMenu"] = false
		_lan_broadcast({
			"type": "room_updated",
			"hostId": host_peer_id,
			"players": room_players,
			"settings": GameConfig.match_settings,
			"inMatch": room_in_match,
		})
		room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
		return
	_send_raw({
		"type": "update_settings",
		"settings": settings,
		"inMatch": in_match,
	})


func send_relay(payload: Dictionary, to_peer: int = 0) -> void:
	if not is_online:
		return
	if _lan_server != null:
		var kind := str(payload.get("kind", ""))
		var droppable := (kind == "snap" or kind == "inp" or kind == "ref_state")
		var msg := {
			"type": "relay",
			"from": local_peer_id,
			"payload": payload,
		}
		if to_peer == 0:
			_lan_broadcast(msg, -1, droppable)
		elif _lan_clients.has(to_peer):
			_lan_send_to_peer(to_peer, msg, droppable)
		return
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	# Drop non-critical high-rate snapshots/inputs if the outbound buffer is congested so control/event frames never starve.
	var kind := str(payload.get("kind", ""))
	if (kind == "snap" or kind == "inp" or kind == "ref_state") and _socket.get_current_outbound_buffered_amount() > 65536:
		return
	_send_raw({
		"type": "relay",
		"to": to_peer,
		"payload": payload,
	})


func send_voice_packet(packet: PackedByteArray) -> void:
	if not is_online or packet.size() < 9 or packet.size() > VOICE_MAX_PACKET_BYTES:
		return
	if packet[0] != VOICE_PACKET_MAGIC:
		return
	if _lan_server != null:
		var out := packet.duplicate()
		out.encode_u16(1, local_peer_id & 0xFFFF)
		for pid in _lan_clients.keys():
			var ws: WebSocketPeer = _lan_clients[pid]
			if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
				ws.send(out, WebSocketPeer.WRITE_MODE_BINARY)
		return
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if _socket.get_current_outbound_buffered_amount() > 98304:
		return
	_socket.send(packet, WebSocketPeer.WRITE_MODE_BINARY)


func get_local_player_entry() -> Dictionary:
	for p in room_players:
		if int(p.get("peerId", -1)) == local_peer_id:
			return p
	return {}


func _connect_and_send(url: String, lan_mode: bool, action: Dictionary) -> void:
	leave_room()
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 512 * 1024
	_socket.outbound_buffer_size = 512 * 1024
	_socket.heartbeat_interval = 10.0
	_was_open = false
	_connected_at_ms = 0
	_pending_action = action
	var err := _socket.connect_to_url(url)
	if err != OK:
		_cleanup_socket()
		connection_error.emit(("Invalid LAN address or network error (%d)" if lan_mode else "Invalid relay URL or network error (%d)") % err)
		return
	is_online = true
	is_lan = lan_mode


func _send_raw(data: Dictionary) -> void:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_socket.send_text(JSON.stringify(data))


# =============================================================================
# BUILT-IN LAN / WI-FI WEBSOCKET HOST & UDP DISCOVERY
# =============================================================================

func _step_lan_host(delta: float) -> void:
	# 1. Accept incoming TCP connections and upgrade to WebSocket
	while _lan_server != null and _lan_server.is_connection_available():
		var tcp := _lan_server.take_connection()
		if tcp != null:
			var ws := WebSocketPeer.new()
			ws.inbound_buffer_size = 512 * 1024
			ws.outbound_buffer_size = 512 * 1024
			if ws.accept_stream(tcp) == OK:
				_lan_pending_peers.append({"ws": ws, "time": 0.0})

	# 2. Poll pending handshaking peers until they send join_room
	for i in range(_lan_pending_peers.size() - 1, -1, -1):
		var entry: Dictionary = _lan_pending_peers[i]
		var ws: WebSocketPeer = entry["ws"]
		entry["time"] = float(entry["time"]) + delta
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			var promoted := false
			while ws.get_available_packet_count() > 0:
				var txt := ws.get_packet().get_string_from_utf8()
				var parsed: Variant = JSON.parse_string(txt)
				if typeof(parsed) == TYPE_DICTIONARY:
					var msg: Dictionary = parsed
					if str(msg.get("type", "")) == "join_room":
						var client_ver := str(msg.get("version", "")).strip_edges()
						var host_ver := GameConfig.get_network_version()
						if client_ver != host_ver:
							ws.send_text(JSON.stringify({
								"type": "error",
								"code": "version_mismatch",
								"message": "Version mismatch! Host is on %s, you are on %s. Please update to join." % [host_ver, client_ver if not client_ver.is_empty() else "unknown"],
							}))
							ws.close(1008, "Version mismatch")
							_lan_pending_peers.remove_at(i)
							promoted = true
							break
						_lan_promote_peer(ws, str(msg.get("name", "Skater")), msg.get("appearance", null), int(msg.get("colorIndex", -1)))
						_lan_pending_peers.remove_at(i)
						promoted = true
						break
					elif str(msg.get("type", "")) == "ping":
						ws.send_text(JSON.stringify({"type": "pong", "t": msg.get("t", Time.get_ticks_msec())}))
			if not promoted and float(entry["time"]) > 6.0:
				ws.close(1000, "Join timeout")
				_lan_pending_peers.remove_at(i)
		elif st == WebSocketPeer.STATE_CLOSED or float(entry["time"]) > 8.0:
			_lan_pending_peers.remove_at(i)

	# 3. Poll connected LAN clients
	var disconnected_ids: Array[int] = []
	for pid in _lan_clients.keys():
		var ws: WebSocketPeer = _lan_clients[pid]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var pkt := ws.get_packet()
				var is_str := ws.was_string_packet()
				if is_str:
					if _lan_handle_client_message(int(pid), pkt.get_string_from_utf8()):
						disconnected_ids.append(int(pid))
						break
				elif pkt.size() >= 9 and pkt.size() <= VOICE_MAX_PACKET_BYTES and pkt[0] == VOICE_PACKET_MAGIC:
					var out := pkt.duplicate()
					out.encode_u16(1, int(pid) & 0xFFFF)
					voice_packet_received.emit(int(pid), out)
					for other_pid in _lan_clients.keys():
						if int(other_pid) == int(pid):
							continue
						var other_ws: WebSocketPeer = _lan_clients[other_pid]
						if other_ws != null and other_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
							other_ws.send(out, WebSocketPeer.WRITE_MODE_BINARY)
		elif st == WebSocketPeer.STATE_CLOSED:
			disconnected_ids.append(int(pid))

	for pid in disconnected_ids:
		_lan_remove_peer(pid)

	# 4. Broadcast periodic UDP discovery beacon on local Wi-Fi / LAN
	_lan_beacon_timer += delta
	if _lan_beacon_timer >= 1.0:
		_lan_beacon_timer = 0.0
		_send_lan_beacon()


func _lan_promote_peer(ws: WebSocketPeer, pname: String, raw_app: Variant = null, raw_color: int = -1) -> void:
	var pid := _lan_next_peer_id
	_lan_next_peer_id += 1
	_lan_clients[pid] = ws

	# Joining a match already in progress ALWAYS defaults to Watcher (TEAM_SPECTATOR)!
	# In the lobby, auto-balance to a team up to active capacity (max 14 active); overflow joins as Spectator!
	var assign_team := GameConfig.TEAM_SPECTATOR
	if not room_in_match:
		var c := count_room_roles(-1)
		var team_size := clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, GameConfig.MAX_TEAM_SKATERS)
		if int(c["active"]) < GameConfig.MAX_ACTIVE_PLAYERS:
			var blue_open := int(c["blue_skaters"]) < team_size
			var coral_open := int(c["coral_skaters"]) < team_size
			if blue_open and coral_open:
				assign_team = GameConfig.TEAM_CORAL if int(c["blue_skaters"]) > int(c["coral_skaters"]) else GameConfig.TEAM_BLUE
			elif blue_open:
				assign_team = GameConfig.TEAM_BLUE
			elif coral_open:
				assign_team = GameConfig.TEAM_CORAL

	var clean_name := pname.strip_edges()
	if clean_name.is_empty():
		clean_name = "Skater%d" % pid
	var fallback_col := (pid - 1) % GameConfig.AVATAR_ACCESSORY_PALETTE.size()
	var eff_col := clampi(raw_color, 0, GameConfig.AVATAR_ACCESSORY_PALETTE.size() - 1) if raw_color >= 0 else fallback_col
	var clean_app := GameConfig.sanitize_appearance_dict(raw_app, eff_col)
	room_players.append({
		"peerId": pid,
		"name": clean_name,
		"team": assign_team,
		"isGoalie": false,
		"ready": false,
		"inMenu": false,
		"colorIndex": int(clean_app["hc"]),
		"appearance": clean_app,
		"isHost": false,
	})

	_lan_send_to_peer(pid, {
		"type": "room_joined",
		"code": room_code,
		"peerId": pid,
		"hostId": host_peer_id,
		"players": room_players,
		"settings": GameConfig.match_settings,
		"inMatch": room_in_match,
	})
	_lan_broadcast({
		"type": "peer_joined",
		"hostId": host_peer_id,
		"players": room_players,
		"settings": GameConfig.match_settings,
		"inMatch": room_in_match,
	}, pid)
	room_updated.emit(room_players, GameConfig.match_settings, room_in_match)


func _lan_handle_client_message(from_peer: int, text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var msg: Dictionary = parsed
	var t := str(msg.get("type", ""))
	match t:
		"ping":
			_lan_send_to_peer(from_peer, {"type": "pong", "t": msg.get("t", Time.get_ticks_msec())})
		"set_meta":
			_lan_update_peer_meta(
				from_peer,
				str(msg.get("name", "")),
				int(msg.get("team", -1)),
				bool(msg.get("ready", false)),
				int(msg.get("colorIndex", -1)),
				bool(msg.get("isGoalie", false)),
				msg.get("appearance", null),
				bool(msg.get("inMenu", false))
			)
		"assign_ref":
			if from_peer == host_peer_id:
				_lan_host_assign_ref(int(msg.get("targetPeerId", -1)), bool(msg.get("assign", true)))
		"relay":
			var to_peer := int(msg.get("to", 0))
			var payload: Variant = msg.get("payload", {})
			if typeof(payload) == TYPE_DICTIONARY:
				if to_peer == 0:
					relay_message.emit(from_peer, payload)
					_lan_broadcast({"type": "relay", "from": from_peer, "payload": payload}, from_peer)
				elif to_peer == host_peer_id:
					relay_message.emit(from_peer, payload)
				elif _lan_clients.has(to_peer):
					_lan_send_to_peer(to_peer, {"type": "relay", "from": from_peer, "payload": payload})
		"leave_room":
			return true
	return false


func _lan_host_assign_ref(target_peer_id: int, assign_as_ref: bool) -> bool:
	var found := false
	var target_team := GameConfig.TEAM_REFEREE if assign_as_ref else GameConfig.TEAM_SPECTATOR
	if assign_as_ref and not can_peer_take_role(target_peer_id, GameConfig.TEAM_REFEREE, false, true):
		return false
	for p in room_players:
		if int(p.get("peerId", -1)) == target_peer_id:
			p["team"] = target_team
			p["isGoalie"] = false
			found = true
			break
	if not found:
		return false
	_lan_broadcast({
		"type": "room_updated",
		"hostId": host_peer_id,
		"players": room_players,
		"settings": GameConfig.match_settings,
		"inMatch": room_in_match,
	})
	room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
	return true


func _lan_update_peer_meta(pid: int, pname: String, team: int, ready: bool, color_index: int, is_goalie: bool = false, raw_app: Variant = null, in_menu: bool = false) -> void:
	for p in room_players:
		if int(p.get("peerId", -1)) == pid:
			if not pname.strip_edges().is_empty():
				p["name"] = pname.strip_edges()
			if team >= 0:
				var want_g := is_goalie and (team == GameConfig.TEAM_BLUE or team == GameConfig.TEAM_CORAL)
				if can_peer_take_role(pid, team, want_g, pid == host_peer_id):
					p["team"] = team
					p["isGoalie"] = want_g
			p["ready"] = ready
			p["inMenu"] = in_menu
			if color_index >= 0:
				p["colorIndex"] = clampi(color_index, 0, GameConfig.AVATAR_ACCESSORY_PALETTE.size() - 1)
			if typeof(raw_app) == TYPE_DICTIONARY:
				var clean_app := GameConfig.sanitize_appearance_dict(raw_app, int(p.get("colorIndex", 0)))
				p["appearance"] = clean_app
				p["colorIndex"] = int(clean_app["hc"])
			break
	_lan_broadcast({
		"type": "room_updated",
		"hostId": host_peer_id,
		"players": room_players,
		"settings": GameConfig.match_settings,
		"inMatch": room_in_match,
	})
	room_updated.emit(room_players, GameConfig.match_settings, room_in_match)


func _lan_remove_peer(pid: int) -> void:
	if _lan_clients.has(pid):
		var ws: WebSocketPeer = _lan_clients[pid]
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.close(1000, "Left room")
		_lan_clients.erase(pid)
	for i in range(room_players.size() - 1, -1, -1):
		if int(room_players[i].get("peerId", -1)) == pid:
			room_players.remove_at(i)
			break
	_lan_broadcast({
		"type": "peer_left",
		"newHostId": host_peer_id,
		"players": room_players,
	})
	room_updated.emit(room_players, GameConfig.match_settings, room_in_match)


func _lan_send_to_peer(pid: int, data: Dictionary, droppable: bool = false) -> void:
	if not _lan_clients.has(pid):
		return
	var ws: WebSocketPeer = _lan_clients[pid]
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if droppable and ws.get_current_outbound_buffered_amount() > 65536:
			return
		ws.send_text(JSON.stringify(data))


func _lan_broadcast(data: Dictionary, exclude_peer: int = -1, droppable: bool = false) -> void:
	if _lan_clients.is_empty():
		return
	var encoded := JSON.stringify(data)
	for pid in _lan_clients.keys():
		if int(pid) == exclude_peer:
			continue
		var ws: WebSocketPeer = _lan_clients[pid]
		if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			if droppable and ws.get_current_outbound_buffered_amount() > 65536:
				continue
			ws.send_text(encoded)


func _send_lan_beacon() -> void:
	if _lan_broadcaster == null or _lan_server == null:
		return
	var host_name := GameConfig.player_name
	if not room_players.is_empty():
		host_name = str(room_players[0].get("name", host_name))
	var payload := JSON.stringify({
		"puck_lan": 1,
		"host": host_name,
		"port": lan_port,
		"players": room_players.size(),
		"inMatch": room_in_match,
		"code": room_code,
	})
	_lan_broadcaster.put_packet(payload.to_utf8_buffer())


func _step_lan_discovery(delta: float) -> void:
	var changed := false
	var now_ms := Time.get_ticks_msec()
	while _lan_listener.get_available_packet_count() > 0:
		var pkt := _lan_listener.get_packet()
		var sender_ip := _lan_listener.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = parsed
		if int(d.get("puck_lan", 0)) != 1:
			continue
		var p_port := int(d.get("port", DEFAULT_LAN_PORT))
		var key := "%s:%d" % [sender_ip, p_port]
		var prev: Dictionary = _discovered_lan_games.get(key, {})
		var entry := {
			"ip": sender_ip,
			"port": p_port,
			"host": str(d.get("host", "Host")),
			"players": int(d.get("players", 1)),
			"inMatch": bool(d.get("inMatch", false)),
			"last_seen_ms": now_ms,
		}
		if prev.is_empty() or int(prev.get("players", 0)) != int(entry["players"]) or bool(prev.get("inMatch", false)) != bool(entry["inMatch"]) or str(prev.get("host", "")) != str(entry["host"]):
			changed = true
		_discovered_lan_games[key] = entry

	_lan_prune_timer += delta
	if _lan_prune_timer >= 1.0:
		_lan_prune_timer = 0.0
		for k in _discovered_lan_games.keys():
			if now_ms - int(_discovered_lan_games[k].get("last_seen_ms", 0)) > 4000:
				_discovered_lan_games.erase(k)
				changed = true

	if changed:
		lan_games_updated.emit(get_discovered_lan_games())


func _cleanup_lan_host() -> void:
	for entry in _lan_pending_peers:
		var ws: WebSocketPeer = entry["ws"]
		if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.close(1000, "Host closed")
	_lan_pending_peers.clear()
	for ws in _lan_clients.values():
		if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.close(1000, "Host closed")
	_lan_clients.clear()
	if _lan_server != null:
		_lan_server.stop()
		_lan_server = null
	if _lan_broadcaster != null:
		_lan_broadcaster.close()
		_lan_broadcaster = null


func _handle_message(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	var t: String = str(msg.get("type", ""))

	match t:
		"pong":
			var sent_t := int(msg.get("t", Time.get_ticks_msec()))
			ping_ms = maxi(0, Time.get_ticks_msec() - sent_t)
			ping_updated.emit(ping_ms)

		"room_created":
			room_code = str(msg.get("code", ""))
			local_peer_id = int(msg.get("peerId", 1))
			host_peer_id = int(msg.get("hostId", 1))
			is_host = (local_peer_id == host_peer_id)
			room_players = msg.get("players", [])
			room_in_match = false
			room_ready.emit(room_code, local_peer_id, is_host)
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)

		"room_joined":
			room_code = str(msg.get("code", ""))
			local_peer_id = int(msg.get("peerId", 2))
			host_peer_id = int(msg.get("hostId", 1))
			is_host = (local_peer_id == host_peer_id)
			room_players = msg.get("players", [])
			var s: Variant = msg.get("settings", {})
			if typeof(s) == TYPE_DICTIONARY and not s.is_empty():
				for k in s.keys():
					GameConfig.match_settings[k] = s[k]
			room_in_match = bool(msg.get("inMatch", false))
			room_ready.emit(room_code, local_peer_id, is_host)
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)

		"peer_joined", "room_updated":
			if msg.has("hostId"):
				host_peer_id = int(msg.get("hostId", host_peer_id))
				is_host = (local_peer_id == host_peer_id)
			if msg.has("players"):
				room_players = msg.get("players", [])
				_apply_online_role_overrides()
			if msg.has("settings") and typeof(msg["settings"]) == TYPE_DICTIONARY:
				for k in msg["settings"].keys():
					GameConfig.match_settings[k] = msg["settings"][k]
			if msg.has("inMatch"):
				room_in_match = bool(msg["inMatch"])
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)

		"peer_left":
			host_peer_id = int(msg.get("newHostId", host_peer_id))
			is_host = (local_peer_id == host_peer_id)
			if msg.has("peerId"):
				_online_role_overrides.erase(int(msg.get("peerId", -1)))
			room_players = msg.get("players", [])
			_apply_online_role_overrides()
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)

		"relay":
			var from_peer := int(msg.get("from", 0))
			var payload: Variant = msg.get("payload", {})
			if typeof(payload) == TYPE_DICTIONARY:
				var pdict: Dictionary = payload
				var ptype := str(pdict.get("t", ""))
				if from_peer == host_peer_id and ptype == "host_closed":
					last_was_lan = is_lan
					last_disconnect_reason = "Host closed the match."
					if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
						_socket.close(1000, "Host closed room")
					_cleanup_socket()
					disconnected.emit()
					return
				if ptype == "role_override":
					var rpid := int(pdict.get("pid", -1))
					var rteam := int(pdict.get("team", -1))
					var rg := bool(pdict.get("g", false))
					if rpid > 0 and rteam >= 0 and (from_peer == host_peer_id or from_peer == rpid):
						_online_role_overrides[rpid] = {"team": rteam, "isGoalie": rg}
						_apply_online_role_overrides()
						room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
					return
				if ptype == "role_override_clear":
					var rpid := int(pdict.get("pid", -1))
					if rpid > 0 and (from_peer == host_peer_id or from_peer == rpid):
						_online_role_overrides.erase(rpid)
						for p in room_players:
							if int(p.get("peerId", -1)) == rpid and int(p.get("team", -1)) == GameConfig.TEAM_REFEREE:
								p["team"] = GameConfig.TEAM_SPECTATOR
								p["isGoalie"] = false
						room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
					return
				relay_message.emit(from_peer, payload)

		"room_closed":
			last_was_lan = is_lan
			last_disconnect_reason = str(msg.get("reason", "Host closed the match."))
			if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
				_socket.close(1000, "Room closed by host")
			_cleanup_socket()
			disconnected.emit()

		"error":
			var err_msg := str(msg.get("message", "Relay server error"))
			if str(msg.get("code", "")) == "version_mismatch":
				_pending_action.clear()
				if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
					_socket.close(1000, "Version mismatch")
				_cleanup_socket()
			connection_error.emit(err_msg)


func _apply_online_role_overrides() -> void:
	if _online_role_overrides.is_empty():
		return
	for p in room_players:
		var pid := int(p.get("peerId", -1))
		if _online_role_overrides.has(pid):
			var ov: Dictionary = _online_role_overrides[pid]
			p["team"] = int(ov.get("team", p.get("team", 0)))
			p["isGoalie"] = bool(ov.get("isGoalie", false))


func _cleanup_socket() -> void:
	_socket = null
	_was_open = false
	_pending_action.clear()
	_online_role_overrides.clear()
	is_online = false
	is_lan = false
	is_host = true
	room_code = ""
	room_in_match = false
	ping_ms = 0
