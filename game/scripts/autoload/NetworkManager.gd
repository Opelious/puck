extends Node

signal room_ready(code: String, peer_id: int, is_host: bool)
signal room_updated(players: Array, settings: Dictionary, in_match: bool)
signal relay_message(from_peer: int, payload: Dictionary)
signal connection_error(message: String)
signal disconnected()
signal ping_updated(ms: int)

var is_online: bool = false
var is_host: bool = true
var local_peer_id: int = 1
var host_peer_id: int = 1
var room_code: String = ""
var room_players: Array = []
var room_in_match: bool = false
var ping_ms: int = 0

var _socket: WebSocketPeer = null
var _pending_action: Dictionary = {}
var _was_open: bool = false
var _ping_timer: float = 0.0


func _process(delta: float) -> void:
	if _socket == null:
		return

	_socket.poll()
	var state := _socket.get_ready_state()

	match state:
		WebSocketPeer.STATE_OPEN:
			if not _was_open:
				_was_open = true
				if not _pending_action.is_empty():
					_send_raw(_pending_action)
					_pending_action.clear()

			while _socket.get_available_packet_count() > 0:
				var text := _socket.get_packet().get_string_from_utf8()
				_handle_message(text)

			_ping_timer += delta
			if _ping_timer >= 4.0:
				_ping_timer = 0.0
				_send_raw({"type": "ping", "t": Time.get_ticks_msec()})

		WebSocketPeer.STATE_CLOSED:
			var was_online := is_online
			var had_pending := not _pending_action.is_empty()
			_cleanup_socket()
			if had_pending:
				connection_error.emit("Could not connect to relay server. Check URL or internet connection.")
			elif was_online:
				disconnected.emit()


func start_offline_session() -> void:
	leave_room()
	is_online = false
	is_host = true
	local_peer_id = 1
	host_peer_id = 1
	room_code = "SOLO"
	room_in_match = false
	room_players = [{
		"peerId": 1,
		"name": GameConfig.player_name,
		"team": GameConfig.TEAM_BLUE,
		"ready": true,
		"colorIndex": 0,
		"isHost": true,
	}]


func host_online_room(player_name: String, settings: Dictionary) -> void:
	_connect_and_send({
		"type": "create_room",
		"name": player_name,
		"settings": settings.duplicate(true),
	})


func join_online_room(code: String, player_name: String) -> void:
	var clean_code := code.strip_edges().to_upper()
	if clean_code.is_empty():
		connection_error.emit("Please enter a room code first!")
		return
	_connect_and_send({
		"type": "join_room",
		"code": clean_code,
		"name": player_name,
	})


func leave_room() -> void:
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_raw({"type": "leave_room"})
		_socket.close(1000, "Leaving room")
	_cleanup_socket()


func set_local_meta(team: int, ready: bool = true, color_index: int = -1) -> void:
	if not is_online:
		if room_players.size() > 0:
			room_players[0]["team"] = team
			room_players[0]["ready"] = ready
			if color_index >= 0:
				room_players[0]["colorIndex"] = color_index
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
		return

	var msg := {
		"type": "set_meta",
		"name": GameConfig.player_name,
		"team": team,
		"ready": ready,
	}
	if color_index >= 0:
		msg["colorIndex"] = color_index
	_send_raw(msg)


func update_room_settings(settings: Dictionary, in_match: bool) -> void:
	GameConfig.match_settings = settings.duplicate(true)
	room_in_match = in_match
	if not is_online:
		room_updated.emit(room_players, GameConfig.match_settings, room_in_match)
		return
	if not is_host:
		return
	_send_raw({
		"type": "update_settings",
		"settings": settings,
		"inMatch": in_match,
	})


func send_relay(payload: Dictionary, to_peer: int = 0) -> void:
	if not is_online or _socket == null:
		return
	if _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_send_raw({
		"type": "relay",
		"to": to_peer,
		"payload": payload,
	})


func get_local_player_entry() -> Dictionary:
	for p in room_players:
		if int(p.get("peerId", -1)) == local_peer_id:
			return p
	return {}


func _connect_and_send(action: Dictionary) -> void:
	leave_room()
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 512 * 1024
	_socket.outbound_buffer_size = 512 * 1024
	_was_open = false
	_pending_action = action
	var url := GameConfig.relay_url.strip_edges()
	var err := _socket.connect_to_url(url)
	if err != OK:
		_cleanup_socket()
		connection_error.emit("Invalid relay URL or network error (%d)" % err)
		return
	is_online = true


func _send_raw(data: Dictionary) -> void:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_socket.send_text(JSON.stringify(data))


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
			if msg.has("settings") and typeof(msg["settings"]) == TYPE_DICTIONARY:
				for k in msg["settings"].keys():
					GameConfig.match_settings[k] = msg["settings"][k]
			if msg.has("inMatch"):
				room_in_match = bool(msg["inMatch"])
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)

		"peer_left":
			host_peer_id = int(msg.get("newHostId", host_peer_id))
			is_host = (local_peer_id == host_peer_id)
			room_players = msg.get("players", [])
			room_updated.emit(room_players, GameConfig.match_settings, room_in_match)

		"relay":
			var from_peer := int(msg.get("from", 0))
			var payload: Variant = msg.get("payload", {})
			if typeof(payload) == TYPE_DICTIONARY:
				relay_message.emit(from_peer, payload)

		"error":
			connection_error.emit(str(msg.get("message", "Relay server error")))


func _cleanup_socket() -> void:
	_socket = null
	_was_open = false
	_pending_action.clear()
	is_online = false
	is_host = true
	room_code = ""
	room_in_match = false
	ping_ms = 0
