extends Node

# Proximity Voice Chat manager (Autoload singleton).
# - Pure-GDScript capture via AudioStreamMicrophone + AudioEffectCapture (muted capture bus).
# - 16 kHz mono IMA-ADPCM over binary WebSocket frames (~8.2 KB/s per active speaker).
# - Seamless 2D (Lobby / Post-Game) <-> 3D proximity (on the ice) playback per remote peer.
# - Live Play vs. Stoppage clarity:
#     * Live Play (PLAYING): Teammates are clear & wide-range; opponents are tighter, quieter & muffled.
#     * Stoppages (STOPPAGE / COUNTDOWN / GOAL_CELEBRATION / INTRO): Unrestricted proximity speech.
#     * Team Chat Only toggle: Scopes both send (FLAG_TEAM_ONLY) & receive strictly to your team.

signal mic_state_changed()
signal peer_speaking_changed(peer_id: int, speaking: bool)
signal peer_mute_changed(peer_id: int, muted: bool)
signal voice_channel_changed(team_only: bool)

const VoiceCodec := preload("res://scripts/game/VoiceCodec.gd")

const BUS_CAPTURE := "VoiceCapture"
const BUS_PLAYBACK := "VoicePlayback"
const MAX_JITTER_FRAMES := 6
const SPEAKING_HOLD_SEC := 0.28
const PTT_HANGOVER_SEC := 0.18
const VAD_HANGOVER_SEC := 0.35

const PROFILE_UNRESTRICTED := {
	"unit_size": 6.5,
	"max_distance": 34.0,
	"volume_db": 0.0,
	"cutoff_hz": 6000.0,
	"filter_db": -10.0,
	"tier": "unrestricted",
}
const PROFILE_REFEREE := {
	"unit_size": 6.0,
	"max_distance": 30.0,
	"volume_db": 0.0,
	"cutoff_hz": 5500.0,
	"filter_db": -10.0,
	"tier": "referee",
}
const PROFILE_TEAMMATE := {
	"unit_size": 7.0,
	"max_distance": 36.0,
	"volume_db": 0.0,
	"cutoff_hz": 6500.0,
	"filter_db": -8.0,
	"tier": "teammate",
}
const PROFILE_OPPONENT_LIVE := {
	"unit_size": 3.0,
	"max_distance": 13.0,
	"volume_db": -6.0,
	"cutoff_hz": 2500.0,
	"filter_db": -18.0,
	"tier": "opponent_live",
}

var is_spatial_active: bool = false
var is_local_spectator: bool = false
var is_live_play: bool = false

var local_mic_level: float = 0.0 # Smoothed 0..1 RMS for UI meters
var _is_headless: bool = false
var _local_transmitting: bool = false
var _ptt_hangover: float = 0.0
var _vad_hangover: float = 0.0
var _tx_seq: int = 0
var _tx_pcm_accum: PackedFloat32Array = PackedFloat32Array()
var _stereo_scratch: PackedVector2Array = PackedVector2Array()

var _capture_bus_idx: int = -1
var _playback_bus_idx: int = -1
var _capture_effect: AudioEffectCapture = null
var _playback_reverb: AudioEffectReverb = null
var _mic_player: AudioStreamPlayer = null
var _mic_ready: bool = false

var _position_resolver: Callable = Callable()
var _muted_peers: Dictionary = {} # peer_id -> true
var _peer_channels: Dictionary = {} # peer_id -> Dictionary


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_is_headless = (DisplayServer.get_name() == "headless")
	_setup_audio_buses()
	apply_voice_volume()
	if not _is_headless:
		_setup_microphone()
	if not NetworkManager.voice_packet_received.is_connected(_on_voice_packet_received):
		NetworkManager.voice_packet_received.connect(_on_voice_packet_received)
	if not NetworkManager.room_updated.is_connected(_on_room_updated):
		NetworkManager.room_updated.connect(_on_room_updated)
	if not NetworkManager.disconnected.is_connected(_on_network_disconnected):
		NetworkManager.disconnected.connect(_on_network_disconnected)


func _exit_tree() -> void:
	_clear_all_peer_channels()


func _setup_audio_buses() -> void:
	_capture_bus_idx = AudioServer.get_bus_index(BUS_CAPTURE)
	if _capture_bus_idx == -1:
		_capture_bus_idx = AudioServer.bus_count
		AudioServer.add_bus(_capture_bus_idx)
		AudioServer.set_bus_name(_capture_bus_idx, BUS_CAPTURE)
		AudioServer.set_bus_send(_capture_bus_idx, "Master")
	# Always mute the capture bus so the local player never hears their own mic feedback!
	AudioServer.set_bus_mute(_capture_bus_idx, true)

	_capture_effect = null
	for i in range(AudioServer.get_bus_effect_count(_capture_bus_idx)):
		var fx := AudioServer.get_bus_effect(_capture_bus_idx, i)
		if fx is AudioEffectCapture:
			_capture_effect = fx as AudioEffectCapture
			break
	if _capture_effect == null:
		_capture_effect = AudioEffectCapture.new()
		_capture_effect.buffer_length = 0.25
		AudioServer.add_bus_effect(_capture_bus_idx, _capture_effect)

	_playback_bus_idx = AudioServer.get_bus_index(BUS_PLAYBACK)
	if _playback_bus_idx == -1:
		_playback_bus_idx = AudioServer.bus_count
		AudioServer.add_bus(_playback_bus_idx)
		AudioServer.set_bus_name(_playback_bus_idx, BUS_PLAYBACK)
		AudioServer.set_bus_send(_playback_bus_idx, "Master")

		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 4.0
		comp.attack_us = 10000.0
		comp.release_ms = 120.0
		AudioServer.add_bus_effect(_playback_bus_idx, comp)

		_playback_reverb = AudioEffectReverb.new()
		_playback_reverb.room_size = 0.58
		_playback_reverb.damping = 0.50
		_playback_reverb.spread = 0.75
		_playback_reverb.dry = 0.94
		_playback_reverb.wet = 0.12
		AudioServer.add_bus_effect(_playback_bus_idx, _playback_reverb)
		AudioServer.set_bus_effect_enabled(_playback_bus_idx, 1, false)


func _setup_microphone() -> void:
	if _is_headless:
		return
	set_input_device(GameConfig.voice_input_device)
	if _mic_player == null:
		_mic_player = AudioStreamPlayer.new()
		_mic_player.name = "VoiceMicInput"
		_mic_player.bus = BUS_CAPTURE
		_mic_player.stream = AudioStreamMicrophone.new()
		add_child(_mic_player)
	if not _mic_player.playing:
		_mic_player.play()
	_mic_ready = true


func get_available_input_devices() -> PackedStringArray:
	if _is_headless:
		return PackedStringArray(["Default"])
	var list := AudioServer.get_input_device_list()
	if list.is_empty():
		return PackedStringArray(["Default"])
	return list


func set_input_device(device_name: String) -> void:
	GameConfig.voice_input_device = device_name
	if _is_headless:
		return
	var devs := AudioServer.get_input_device_list()
	if devs.has(device_name):
		AudioServer.input_device = device_name
	elif devs.has("Default"):
		AudioServer.input_device = "Default"


func apply_voice_volume() -> void:
	if _playback_bus_idx < 0:
		return
	var v := clampf(GameConfig.voice_volume, 0.0, 1.5)
	AudioServer.set_bus_mute(_playback_bus_idx, (not GameConfig.voice_enabled) or v <= 0.005)
	AudioServer.set_bus_volume_db(_playback_bus_idx, linear_to_db(maxf(0.001, v)))


func set_team_only(enabled: bool) -> void:
	if GameConfig.voice_team_only == enabled:
		return
	GameConfig.voice_team_only = enabled
	GameConfig.save_settings()
	voice_channel_changed.emit(enabled)
	mic_state_changed.emit()


func toggle_mic_mute() -> void:
	GameConfig.voice_mic_muted = not GameConfig.voice_mic_muted
	GameConfig.save_settings()
	if GameConfig.voice_mic_muted:
		_set_local_transmitting(false)
	SoundSynth.play_sfx("ui_pop", -6.0, 0.85 if GameConfig.voice_mic_muted else 1.15)
	mic_state_changed.emit()


func register_world_context(resolver: Callable, spectator: bool, live_play: bool = false) -> void:
	_position_resolver = resolver
	set_match_voice_state(true, spectator, live_play)


func set_match_voice_state(spatial_active: bool, spectator: bool, live_play: bool) -> void:
	var changed := (is_spatial_active != spatial_active) or (is_local_spectator != spectator) or (is_live_play != live_play)
	is_spatial_active = spatial_active
	is_local_spectator = spectator
	is_live_play = live_play
	if _playback_bus_idx >= 0 and AudioServer.get_bus_effect_count(_playback_bus_idx) > 1:
		AudioServer.set_bus_effect_enabled(_playback_bus_idx, 1, spatial_active)
	if not can_local_transmit():
		_set_local_transmitting(false)
	if changed:
		mic_state_changed.emit()


func clear_world_context() -> void:
	_position_resolver = Callable()
	set_match_voice_state(false, false, false)


func can_local_transmit() -> bool:
	if not NetworkManager.is_online:
		return false
	if not GameConfig.voice_enabled or GameConfig.voice_mic_muted:
		return false
	if is_spatial_active and is_local_spectator:
		return false
	return true


func is_local_transmitting() -> bool:
	return _local_transmitting


func is_peer_muted(peer_id: int) -> bool:
	return bool(_muted_peers.get(peer_id, false))


func set_peer_muted(peer_id: int, muted: bool) -> void:
	if muted:
		_muted_peers[peer_id] = true
		if _peer_channels.has(peer_id):
			var ch: Dictionary = _peer_channels[peer_id]
			ch["queue"].clear()
			if bool(ch.get("speaking", false)):
				ch["speaking"] = false
				ch["speaking_timer"] = 0.0
				ch["level"] = 0.0
				peer_speaking_changed.emit(peer_id, false)
	else:
		_muted_peers.erase(peer_id)
	peer_mute_changed.emit(peer_id, muted)


func toggle_peer_muted(peer_id: int) -> bool:
	var next_m := not is_peer_muted(peer_id)
	set_peer_muted(peer_id, next_m)
	return next_m


func is_peer_speaking(peer_id: int) -> bool:
	if not _peer_channels.has(peer_id):
		return false
	return bool(_peer_channels[peer_id].get("speaking", false))


func get_peer_speaking_level(peer_id: int) -> float:
	if not _peer_channels.has(peer_id):
		return 0.0
	return float(_peer_channels[peer_id].get("level", 0.0))


func get_speaking_peers() -> Array[int]:
	var out: Array[int] = []
	for pid in _peer_channels.keys():
		if bool(_peer_channels[pid].get("speaking", false)):
			out.append(int(pid))
	return out


func get_peer_spatial_profile(sender_team: int, local_team: int) -> Dictionary:
	# Unrestricted proximity during stoppages, faceoff countdowns, goal celebrations, and intro!
	if not is_live_play:
		return PROFILE_UNRESTRICTED
	# During live play (Phase.PLAYING):
	# Referees stay clearly audible to everyone nearby, and hear both teams clearly to officiate.
	if sender_team == GameConfig.TEAM_REFEREE or local_team == GameConfig.TEAM_REFEREE:
		return PROFILE_REFEREE
	# Teammates hear each other clearly across a wide range on the ice.
	if sender_team == local_team and (local_team == GameConfig.TEAM_BLUE or local_team == GameConfig.TEAM_CORAL):
		return PROFILE_TEAMMATE
	# Opponents during live play: tighter range, quieter, and subtly muffled to prevent cross-talk chaos!
	return PROFILE_OPPONENT_LIVE


func should_accept_packet(from_peer: int, flags: int) -> bool:
	if from_peer <= 0 or from_peer == NetworkManager.local_peer_id:
		return false
	if not GameConfig.voice_enabled or is_peer_muted(from_peer):
		return false
	var sender_team := _get_peer_team(from_peer)
	var local_team := _get_peer_team(NetworkManager.local_peer_id)
	# Spectators never transmit onto the ice during spatial match play
	if is_spatial_active and sender_team == GameConfig.TEAM_SPECTATOR:
		return false
	# Team Chat Only: if either sender flagged TEAM_ONLY or listener enabled voice_team_only,
	# scope strictly to matching teams.
	var packet_team_only := (flags & VoiceCodec.FLAG_TEAM_ONLY) != 0
	if packet_team_only or GameConfig.voice_team_only:
		if sender_team != local_team:
			return false
	return true


func inject_test_voice_packet(from_peer: int, packet: PackedByteArray) -> bool:
	# Entry point for automated headless verification without live sockets.
	return _ingest_voice_packet(from_peer, packet)


func _is_typing_in_text_input() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var foc := vp.gui_get_focus_owner()
	return foc is LineEdit or foc is TextEdit


func _unhandled_input(event: InputEvent) -> void:
	if _is_typing_in_text_input():
		return
	if event.is_action_pressed("voice_mute") and not event.is_echo():
		toggle_mic_mute()


func _process(delta: float) -> void:
	_step_mic_capture(delta)
	_step_remote_playback(delta)


func _step_mic_capture(delta: float) -> void:
	if not _mic_ready or _capture_effect == null:
		local_mic_level = move_toward(local_mic_level, 0.0, delta * 6.0)
		if _local_transmitting:
			_set_local_transmitting(false)
		return

	if not GameConfig.voice_enabled or GameConfig.voice_mic_muted:
		if _capture_effect.get_frames_available() > 0:
			_capture_effect.clear_buffer()
		local_mic_level = move_toward(local_mic_level, 0.0, delta * 6.0)
		_tx_pcm_accum.clear()
		_ptt_hangover = 0.0
		_vad_hangover = 0.0
		_set_local_transmitting(false)
		return

	var avail := _capture_effect.get_frames_available()
	if avail <= 0:
		local_mic_level = move_toward(local_mic_level, 0.0, delta * 4.5)
		_ptt_hangover = maxf(0.0, _ptt_hangover - delta)
		_vad_hangover = maxf(0.0, _vad_hangover - delta)
		if _ptt_hangover <= 0.0 and _vad_hangover <= 0.0 and _local_transmitting:
			_set_local_transmitting(false)
		return

	var raw_frames := _capture_effect.get_buffer(avail)
	var mono_16k := VoiceCodec.downsample_stereo_to_mono_16k(raw_frames, AudioServer.get_mix_rate())
	var rms := VoiceCodec.compute_rms(mono_16k)
	# Smooth meter (scaled slightly so normal speech fills 0.25..0.85 nicely)
	var meter_target := clampf(rms * 4.5, 0.0, 1.0)
	var rate := 18.0 if meter_target > local_mic_level else 6.0
	local_mic_level = lerpf(local_mic_level, meter_target, clampf(delta * rate, 0.0, 1.0))

	if not can_local_transmit():
		_tx_pcm_accum.clear()
		_ptt_hangover = 0.0
		_vad_hangover = 0.0
		_set_local_transmitting(false)
		return

	var want_tx := false
	if GameConfig.voice_mode == "open":
		if rms >= GameConfig.voice_vad_threshold:
			_vad_hangover = VAD_HANGOVER_SEC
		else:
			_vad_hangover = maxf(0.0, _vad_hangover - delta)
		want_tx = _vad_hangover > 0.0
	else:
		var ptt_held := (not _is_typing_in_text_input()) and Input.is_action_pressed("voice_ptt")
		if ptt_held:
			_ptt_hangover = PTT_HANGOVER_SEC
		else:
			_ptt_hangover = maxf(0.0, _ptt_hangover - delta)
		want_tx = _ptt_hangover > 0.0

	_set_local_transmitting(want_tx)

	if not want_tx:
		_tx_pcm_accum.clear()
		return

	_tx_pcm_accum.append_array(mono_16k)
	var flags := 0
	if not is_spatial_active:
		flags |= VoiceCodec.FLAG_LOBBY_2D
	if GameConfig.voice_team_only:
		flags |= VoiceCodec.FLAG_TEAM_ONLY

	while _tx_pcm_accum.size() >= VoiceCodec.FRAME_SAMPLES:
		var frame := _tx_pcm_accum.slice(0, VoiceCodec.FRAME_SAMPLES)
		_tx_pcm_accum = _tx_pcm_accum.slice(VoiceCodec.FRAME_SAMPLES)
		_tx_seq = (_tx_seq + 1) & 0xFFFF
		var pkt := VoiceCodec.encode_ima_adpcm(frame, NetworkManager.local_peer_id, _tx_seq, flags)
		if not pkt.is_empty():
			NetworkManager.send_voice_packet(pkt)


func _set_local_transmitting(active: bool) -> void:
	if _local_transmitting != active:
		_local_transmitting = active
		mic_state_changed.emit()


func _on_voice_packet_received(from_peer: int, packet: PackedByteArray) -> void:
	_ingest_voice_packet(from_peer, packet)


func _ingest_voice_packet(from_peer: int, packet: PackedByteArray) -> bool:
	# Validate header and policy BEFORE running the 640-sample ADPCM decode loop.
	if packet.size() < VoiceCodec.HEADER_SIZE + 1 or packet[0] != VoiceCodec.VOICE_MAGIC:
		return false
	var flags := int(packet[5])
	if not should_accept_packet(from_peer, flags):
		return false
	var decoded := VoiceCodec.decode_ima_adpcm(packet)
	if not bool(decoded.get("ok", false)):
		return false

	var ch := _get_or_create_peer_channel(from_peer)
	var q: Array = ch["queue"]
	q.append(decoded["samples"])
	while q.size() > MAX_JITTER_FRAMES:
		q.pop_front()

	ch["last_rx_ms"] = Time.get_ticks_msec()
	ch["level"] = clampf(float(decoded.get("rms", 0.0)) * 4.5, 0.0, 1.0)
	ch["speaking_timer"] = SPEAKING_HOLD_SEC
	if not bool(ch["speaking"]):
		ch["speaking"] = true
		peer_speaking_changed.emit(from_peer, true)
	return true


func _get_or_create_peer_channel(peer_id: int) -> Dictionary:
	if _peer_channels.has(peer_id):
		return _peer_channels[peer_id]

	var p2 := AudioStreamPlayer.new()
	p2.name = "VoicePeer2D_%d" % peer_id
	p2.bus = BUS_PLAYBACK
	var gen2 := AudioStreamGenerator.new()
	gen2.mix_rate = float(VoiceCodec.VOICE_SAMPLE_RATE)
	gen2.buffer_length = 0.25
	p2.stream = gen2
	add_child(p2)

	var p3 := AudioStreamPlayer3D.new()
	p3.name = "VoicePeer3D_%d" % peer_id
	p3.bus = BUS_PLAYBACK
	p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p3.unit_size = 6.5
	p3.max_distance = 34.0
	p3.max_db = 2.0
	p3.panning_strength = 1.65
	p3.attenuation_filter_cutoff_hz = 6000.0
	p3.attenuation_filter_db = -10.0
	var gen3 := AudioStreamGenerator.new()
	gen3.mix_rate = float(VoiceCodec.VOICE_SAMPLE_RATE)
	gen3.buffer_length = 0.25
	p3.stream = gen3
	add_child(p3)

	var ch := {
		"peer_id": peer_id,
		"player_2d": p2,
		"player_3d": p3,
		"queue": [],
		"speaking": false,
		"speaking_timer": 0.0,
		"level": 0.0,
		"last_rx_ms": Time.get_ticks_msec(),
	}
	_peer_channels[peer_id] = ch
	return ch


func _step_remote_playback(delta: float) -> void:
	if _peer_channels.is_empty():
		return
	var local_team := _get_peer_team(NetworkManager.local_peer_id)
	var is_headless := _is_headless

	for pid in _peer_channels.keys():
		var ch: Dictionary = _peer_channels[pid]
		var p2: AudioStreamPlayer = ch["player_2d"]
		var p3: AudioStreamPlayer3D = ch["player_3d"]
		var q: Array = ch["queue"]

		# Decay speaking indicator
		if float(ch["speaking_timer"]) > 0.0:
			ch["speaking_timer"] = maxf(0.0, float(ch["speaking_timer"]) - delta)
			if float(ch["speaking_timer"]) <= 0.0 and bool(ch["speaking"]):
				ch["speaking"] = false
				ch["level"] = 0.0
				peer_speaking_changed.emit(int(pid), false)

		if is_peer_muted(int(pid)) or not GameConfig.voice_enabled:
			q.clear()
			continue

		var use_3d := false
		if is_spatial_active and _position_resolver.is_valid():
			var pos_v: Variant = _position_resolver.call(int(pid))
			if pos_v is Vector3:
				use_3d = true
				p3.global_position = pos_v
				var sender_team := _get_peer_team(int(pid))
				var prof := get_peer_spatial_profile(sender_team, local_team)
				p3.unit_size = float(prof["unit_size"])
				p3.max_distance = float(prof["max_distance"])
				p3.volume_db = float(prof["volume_db"])
				p3.attenuation_filter_cutoff_hz = float(prof["cutoff_hz"])
				p3.attenuation_filter_db = float(prof["filter_db"])

		if is_headless:
			q.clear()
			continue

		if use_3d:
			if p2.playing:
				p2.stop()
			if not q.is_empty() and not p3.playing:
				p3.play()
			if p3.playing:
				_pump_generator_playback(p3.get_stream_playback() as AudioStreamGeneratorPlayback, q)
		else:
			if p3.playing:
				p3.stop()
			if not q.is_empty() and not p2.playing:
				p2.play()
			if p2.playing:
				_pump_generator_playback(p2.get_stream_playback() as AudioStreamGeneratorPlayback, q)


func _pump_generator_playback(pb: AudioStreamGeneratorPlayback, queue: Array) -> void:
	if pb == null or queue.is_empty():
		return
	while not queue.is_empty():
		var samples: PackedFloat32Array = queue[0]
		var n := samples.size()
		if pb.get_frames_available() < n:
			break
		queue.pop_front()
		if _stereo_scratch.size() != n:
			_stereo_scratch.resize(n)
		for i in range(n):
			var v := samples[i]
			_stereo_scratch[i] = Vector2(v, v)
		pb.push_buffer(_stereo_scratch)


func _get_peer_team(peer_id: int) -> int:
	for p in NetworkManager.room_players:
		if int(p.get("peerId", -1)) == peer_id:
			return int(p.get("team", GameConfig.TEAM_SPECTATOR))
	return GameConfig.TEAM_SPECTATOR


func _on_room_updated(players: Array, _settings: Dictionary, _in_match: bool) -> void:
	var active_ids := {}
	for p in players:
		active_ids[int(p.get("peerId", -1))] = true
	for pid in _peer_channels.keys():
		if not active_ids.has(int(pid)):
			_remove_peer_channel(int(pid))


func _on_network_disconnected() -> void:
	_set_local_transmitting(false)
	_clear_all_peer_channels()


func _remove_peer_channel(peer_id: int) -> void:
	if not _peer_channels.has(peer_id):
		return
	var ch: Dictionary = _peer_channels[peer_id]
	_peer_channels.erase(peer_id)
	if bool(ch.get("speaking", false)):
		peer_speaking_changed.emit(peer_id, false)
	var p2: Node = ch.get("player_2d", null)
	if p2 != null and is_instance_valid(p2):
		p2.queue_free()
	var p3: Node = ch.get("player_3d", null)
	if p3 != null and is_instance_valid(p3):
		p3.queue_free()


func _clear_all_peer_channels() -> void:
	for pid in _peer_channels.keys().duplicate():
		_remove_peer_channel(int(pid))
	_muted_peers.clear()
