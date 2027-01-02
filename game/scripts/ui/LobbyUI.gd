extends Control

signal start_match_requested()
signal leave_requested()

const CustomizationStudioScript := preload("res://scripts/ui/CustomizationStudio.gd")
const SettingsPanelScript := preload("res://scripts/ui/SettingsPanel.gd")
const FORCE_START_COUNTDOWN_SEC := 15.0

var _code_label: Label
var _copy_btn: Button
var _blue_list: VBoxContainer
var _coral_list: VBoxContainer
var _ref_column: PanelContainer
var _ref_hdr: Label
var _ref_list: VBoxContainer
var _spec_list: VBoxContainer
var _ready_btn: Button
var _start_btn: Button
var _countdown_banner: PanelContainer
var _countdown_lbl: Label
var _countdown_bar: ProgressBar
var _starting_pill: PanelContainer
var _starting_pill_lbl: Label
var _team_size_btn: Button
var _bots_btn: Button
var _two_refs_btn: Button
var _midgame_join_btn: Button
var _open_ref_btn: Button
var _bot_style_btn: Button
var _goalies_btn: Button
var _diff_btn: Button
var _penalties_btn: Button
var _ref_behavior_btn: Button
var _ref_role_btn: Button
var _capacity_lbl: Label
var _score_btn: Button
var _time_btn: Button
var _copy_feedback: Label
var _voice_mic_btn: Button
var _my_color_idx: int = 0
var _local_ready: bool = false
var _in_submenu: bool = false
var _expanded_peers: Dictionary = {} # peer_id -> bool
var _countdown_active: bool = false
var _countdown_remaining: float = 0.0
var _countdown_total: float = FORCE_START_COUNTDOWN_SEC
var _countdown_host_name: String = "Host"
var _countdown_last_whole: int = -1
var _host_leave_confirm: ColorRect = null
var _customize_overlay: ColorRect = null
var _customize_studio: VBoxContainer = null
var _settings_overlay: ColorRect = null
var _settings_panel: VBoxContainer = null


func _ready() -> void:
	_my_color_idx = GameConfig.helmet_color_index
	var me := NetworkManager.get_local_player_entry()
	_local_ready = bool(me.get("ready", not NetworkManager.is_online))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	NetworkManager.room_updated.connect(_on_room_updated)
	NetworkManager.relay_message.connect(_on_relay_message)
	if not VoiceChatManager.mic_state_changed.is_connected(_refresh_lobby_voice_btn):
		VoiceChatManager.mic_state_changed.connect(_refresh_lobby_voice_btn)
	if not VoiceChatManager.peer_speaking_changed.is_connected(_on_voice_peer_changed):
		VoiceChatManager.peer_speaking_changed.connect(_on_voice_peer_changed)
	if not VoiceChatManager.peer_mute_changed.is_connected(_on_voice_peer_changed):
		VoiceChatManager.peer_mute_changed.connect(_on_voice_peer_changed)
	_refresh_ui()
	_refresh_lobby_voice_btn()
	if _ready_btn != null and _ready_btn.visible and not _ready_btn.disabled:
		_ready_btn.call_deferred("grab_focus")
	elif _start_btn != null and not _start_btn.disabled:
		_start_btn.call_deferred("grab_focus")
	elif _copy_btn != null and _copy_btn.visible:
		_copy_btn.call_deferred("grab_focus")


func _exit_tree() -> void:
	if NetworkManager.room_updated.is_connected(_on_room_updated):
		NetworkManager.room_updated.disconnect(_on_room_updated)
	if NetworkManager.relay_message.is_connected(_on_relay_message):
		NetworkManager.relay_message.disconnect(_on_relay_message)
	if VoiceChatManager.mic_state_changed.is_connected(_refresh_lobby_voice_btn):
		VoiceChatManager.mic_state_changed.disconnect(_refresh_lobby_voice_btn)
	if VoiceChatManager.peer_speaking_changed.is_connected(_on_voice_peer_changed):
		VoiceChatManager.peer_speaking_changed.disconnect(_on_voice_peer_changed)
	if VoiceChatManager.peer_mute_changed.is_connected(_on_voice_peer_changed):
		VoiceChatManager.peer_mute_changed.disconnect(_on_voice_peer_changed)


func _process(delta: float) -> void:
	if not _countdown_active:
		return
	_countdown_remaining = maxf(0.0, _countdown_remaining - delta)
	var whole := int(ceil(_countdown_remaining))
	if whole != _countdown_last_whole and whole > 0:
		_countdown_last_whole = whole
		if whole <= 5:
			SoundSynth.play_sfx("period_tick", -3.5, 0.96 + float(5 - whole) * 0.06)
	_update_countdown_widgets()
	if _countdown_remaining <= 0.0:
		_countdown_active = false
		_update_countdown_widgets()
		if NetworkManager.is_host:
			SoundSynth.play_sfx("faceoff", -2.0)
			start_match_requested.emit()


func _on_voice_peer_changed(_peer_id: int, _state: bool) -> void:
	_refresh_ui()


func _refresh_lobby_voice_btn() -> void:
	if _voice_mic_btn == null:
		return
	_voice_mic_btn.visible = NetworkManager.is_online and GameConfig.voice_enabled
	if not _voice_mic_btn.visible:
		return
	if GameConfig.voice_mic_muted:
		_voice_mic_btn.text = "MIC: MUTED (M)"
		UIStyle.style_button(_voice_mic_btn, Color(0.84, 0.30, 0.36), Color.WHITE, 13)
	elif VoiceChatManager.is_local_transmitting():
		_voice_mic_btn.text = "((•)) TALKING"
		UIStyle.style_button(_voice_mic_btn, Color(0.14, 0.78, 0.56), Color.WHITE, 13)
	elif GameConfig.voice_mode == "open":
		_voice_mic_btn.text = "MIC: OPEN (M)"
		UIStyle.style_button(_voice_mic_btn, Color(0.20, 0.66, 0.88), Color.WHITE, 13)
	else:
		_voice_mic_btn.text = "PTT [%s] (M)" % GameConfig.get_glyph("voice_ptt")
		UIStyle.style_button(_voice_mic_btn, Color(0.28, 0.54, 0.88), Color.WHITE, 13)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		if _customize_overlay != null and is_instance_valid(_customize_overlay) and _customize_overlay.visible:
			_close_customize_modal()
		elif _settings_overlay != null and is_instance_valid(_settings_overlay) and _settings_overlay.visible:
			_close_settings_modal()
		elif _host_leave_confirm != null and is_instance_valid(_host_leave_confirm) and _host_leave_confirm.visible:
			_host_leave_confirm.visible = false
		else:
			_request_leave_lobby()
		get_viewport().set_input_as_handled()


func _set_submenu_state(active: bool) -> void:
	_in_submenu = active
	NetworkManager.set_local_ready_state(_local_ready, _in_submenu)
	_update_countdown_widgets()


func open_customize_modal() -> void:
	_open_customize_modal()


func close_customize_modal() -> void:
	_close_customize_modal()


func open_settings_modal() -> void:
	_open_settings_modal()


func close_settings_modal() -> void:
	_close_settings_modal()


func toggle_local_ready() -> void:
	var me := NetworkManager.get_local_player_entry()
	if int(me.get("team", GameConfig.TEAM_BLUE)) == GameConfig.TEAM_SPECTATOR:
		return
	_local_ready = not _local_ready
	SoundSynth.play_sfx("ui_pop", -2.0, 1.12 if _local_ready else 0.90)
	NetworkManager.set_local_ready_state(_local_ready, _in_submenu)


func trigger_force_start_countdown(seconds: float = FORCE_START_COUNTDOWN_SEC) -> void:
	_start_force_countdown(seconds, GameConfig.player_name)
	if NetworkManager.is_online and NetworkManager.is_host:
		NetworkManager.send_relay({
			"kind": "lobby_countdown",
			"active": true,
			"seconds": seconds,
			"host": GameConfig.player_name,
		})


func cancel_force_start_countdown() -> void:
	_countdown_active = false
	_countdown_remaining = 0.0
	_countdown_last_whole = -1
	_update_countdown_widgets()
	_refresh_start_and_ready_buttons()
	if NetworkManager.is_online and NetworkManager.is_host:
		NetworkManager.send_relay({
			"kind": "lobby_countdown",
			"active": false,
		})


func _start_force_countdown(seconds: float, host_name: String) -> void:
	_countdown_active = true
	_countdown_total = maxf(1.0, seconds)
	_countdown_remaining = _countdown_total
	_countdown_host_name = host_name if not host_name.is_empty() else "Host"
	_countdown_last_whole = int(ceil(_countdown_remaining))
	SoundSynth.play_sfx("period_tick", -2.5, 1.04)
	_update_countdown_widgets()
	_refresh_start_and_ready_buttons()


func _on_relay_message(_from_peer: int, payload: Dictionary) -> void:
	if str(payload.get("kind", "")) != "lobby_countdown":
		return
	if bool(payload.get("active", false)):
		var secs := float(payload.get("seconds", FORCE_START_COUNTDOWN_SEC))
		var hname := str(payload.get("host", "Host"))
		_start_force_countdown(secs, hname)
	else:
		_countdown_active = false
		_countdown_remaining = 0.0
		_countdown_last_whole = -1
		_update_countdown_widgets()
		_refresh_start_and_ready_buttons()


func _open_customize_modal() -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		_settings_overlay.visible = false
	if _customize_overlay == null or not is_instance_valid(_customize_overlay):
		_customize_overlay = ColorRect.new()
		_customize_overlay.name = "LobbyCustomizeOverlay"
		_customize_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_customize_overlay.color = Color(0.06, 0.10, 0.18, 0.74)
		_customize_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_customize_overlay)

		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_customize_overlay.add_child(cc)

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(920, 540)
		card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.98, 0.99, 1.0, 0.98), Color(0.20, 0.74, 0.96), 26, 5))
		cc.add_child(card)

		_customize_studio = CustomizationStudioScript.new()
		_customize_studio.appearance_changed.connect(_on_lobby_appearance_changed)
		_customize_studio.close_requested.connect(_close_customize_modal)
		card.add_child(_customize_studio)

	var me := NetworkManager.get_local_player_entry()
	var my_team := int(me.get("team", GameConfig.TEAM_BLUE))
	var my_role := "skater"
	if my_team == GameConfig.TEAM_REFEREE:
		my_role = "referee"
	elif bool(me.get("isGoalie", false)):
		my_role = "goalie"
	var preview_tm := GameConfig.TEAM_CORAL if my_team == GameConfig.TEAM_CORAL else GameConfig.TEAM_BLUE
	_customize_studio.open_for_context(my_role, preview_tm)
	_customize_overlay.visible = true
	_customize_overlay.move_to_front()
	_set_submenu_state(true)
	if _starting_pill != null and is_instance_valid(_starting_pill):
		_starting_pill.move_to_front()
	_customize_studio.focus_default()


func _close_customize_modal() -> void:
	if _customize_overlay != null and is_instance_valid(_customize_overlay):
		_customize_overlay.visible = false
	_in_submenu = false
	_on_lobby_appearance_changed(GameConfig.get_local_appearance_dict())
	_update_countdown_widgets()


func _open_settings_modal() -> void:
	if _customize_overlay != null and is_instance_valid(_customize_overlay):
		_customize_overlay.visible = false
	if _settings_overlay == null or not is_instance_valid(_settings_overlay):
		_settings_overlay = ColorRect.new()
		_settings_overlay.name = "LobbySettingsOverlay"
		_settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_settings_overlay.color = Color(0.06, 0.10, 0.18, 0.74)
		_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_settings_overlay)

		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_settings_overlay.add_child(cc)

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(600, 0)
		card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.98, 0.99, 1.0, 0.98), Color(0.32, 0.50, 0.88), 26, 5))
		cc.add_child(card)

		_settings_panel = SettingsPanelScript.new()
		_settings_panel.connect("back_requested", _close_settings_modal)
		card.add_child(_settings_panel)

	_settings_panel.call("refresh")
	_settings_overlay.visible = true
	_settings_overlay.move_to_front()
	_set_submenu_state(true)
	if _starting_pill != null and is_instance_valid(_starting_pill):
		_starting_pill.move_to_front()
	_settings_panel.call_deferred("focus_default")


func _close_settings_modal() -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		_settings_overlay.visible = false
	_set_submenu_state(false)


func _on_lobby_appearance_changed(_app: Dictionary) -> void:
	_my_color_idx = GameConfig.helmet_color_index
	var me := NetworkManager.get_local_player_entry()
	NetworkManager.set_local_meta(int(me.get("team", GameConfig.TEAM_BLUE)), _local_ready, _my_color_idx, bool(me.get("isGoalie", false)), _in_submenu)


func _request_leave_lobby() -> void:
	if not (NetworkManager.is_host and NetworkManager.is_online):
		leave_requested.emit()
		return
	if _host_leave_confirm == null or not is_instance_valid(_host_leave_confirm):
		_host_leave_confirm = ColorRect.new()
		_host_leave_confirm.name = "HostLeaveConfirmOverlay"
		_host_leave_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_host_leave_confirm.color = Color(0.06, 0.10, 0.18, 0.72)
		_host_leave_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_host_leave_confirm)

		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_host_leave_confirm.add_child(cc)

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(460, 0)
		card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.98, 0.99, 1.0, 0.98), Color(1.0, 0.36, 0.46), 24, 5))
		cc.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 14)
		card.add_child(vb)

		var hdr := UIStyle.make_heading("CLOSE LOBBY FOR EVERYONE?", 24, Color(0.92, 0.24, 0.36))
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(hdr)

		var body := Label.new()
		body.text = "You are the room host. Returning to the Main Menu will close this match lobby and disconnect all players."
		body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_font_size_override("font_size", 15)
		body.add_theme_color_override("font_color", Color(0.20, 0.30, 0.44))
		vb.add_child(body)

		var btn_hb := HBoxContainer.new()
		btn_hb.add_theme_constant_override("separation", 12)
		vb.add_child(btn_hb)

		var cancel_btn := Button.new()
		cancel_btn.text = "CANCEL"
		cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(cancel_btn, Color(0.50, 0.60, 0.74), Color.WHITE, 15)
		cancel_btn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
			_host_leave_confirm.visible = false
		)
		btn_hb.add_child(cancel_btn)

		var confirm_btn := Button.new()
		confirm_btn.text = "CLOSE LOBBY & EXIT"
		confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(confirm_btn, Color(0.95, 0.28, 0.38), Color.WHITE, 15)
		confirm_btn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop", -2.0, 0.85)
			_host_leave_confirm.visible = false
			leave_requested.emit()
		)
		btn_hb.add_child(confirm_btn)

	_host_leave_confirm.visible = true
	_host_leave_confirm.move_to_front()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.46, 0.68, 0.84)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 12)
	margin.add_child(root_vb)

	# TOP HEADER: Room Code + Copy + Leave
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.95), Color.WHITE, 24, 4))
	root_vb.add_child(top_panel)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 18)
	top_panel.add_child(top_hb)

	var title := UIStyle.make_heading("MATCH LOBBY", 34, Color(0.14, 0.62, 1.0))
	top_hb.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(spacer)

	_code_label = UIStyle.make_heading("ROOM: ----", 30, Color(1.0, 0.36, 0.52))
	top_hb.add_child(_code_label)

	_copy_btn = Button.new()
	_copy_btn.text = "COPY CODE"
	UIStyle.style_button(_copy_btn, Color(0.22, 0.82, 0.64), Color.WHITE, 16)
	_copy_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		DisplayServer.clipboard_set(NetworkManager.room_code)
		_copy_feedback.text = "Copied!"
	)
	top_hb.add_child(_copy_btn)

	_copy_feedback = Label.new()
	_copy_feedback.text = ""
	_copy_feedback.add_theme_font_size_override("font_size", 15)
	_copy_feedback.add_theme_color_override("font_color", Color(0.12, 0.68, 0.48))
	top_hb.add_child(_copy_feedback)

	var customize_btn := Button.new()
	customize_btn.name = "LobbyCustomizeButton"
	customize_btn.text = "CUSTOMIZE"
	UIStyle.style_button(customize_btn, Color(0.18, 0.78, 0.60), Color.WHITE, 14)
	customize_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_open_customize_modal()
	)
	top_hb.add_child(customize_btn)

	var settings_btn := Button.new()
	settings_btn.name = "LobbySettingsButton"
	settings_btn.text = "SETTINGS"
	UIStyle.style_button(settings_btn, Color(0.32, 0.50, 0.88), Color.WHITE, 14)
	settings_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_open_settings_modal()
	)
	top_hb.add_child(settings_btn)

	_voice_mic_btn = Button.new()
	_voice_mic_btn.name = "LobbyVoiceMicButton"
	_voice_mic_btn.text = "PTT [T] (M)"
	UIStyle.style_button(_voice_mic_btn, Color(0.28, 0.54, 0.88), Color.WHITE, 13)
	_voice_mic_btn.pressed.connect(func() -> void:
		VoiceChatManager.toggle_mic_mute()
	)
	top_hb.add_child(_voice_mic_btn)

	var leave_btn := Button.new()
	leave_btn.text = "LEAVE"
	UIStyle.style_button(leave_btn, Color(0.95, 0.36, 0.46), Color.WHITE, 16)
	leave_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_request_leave_lobby()
	)
	top_hb.add_child(leave_btn)

	# MIDDLE: Team Columns + Referees Column + Match Settings
	var mid_hb := HBoxContainer.new()
	mid_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(mid_hb)

	# Blue Berries column
	_blue_list = _make_team_column(mid_hb, "BLUE BERRIES", GameConfig.TEAM_COLORS[0], GameConfig.TEAM_BLUE)
	# Peach Pops column
	_coral_list = _make_team_column(mid_hb, "PEACH POPS", GameConfig.TEAM_COLORS[1], GameConfig.TEAM_CORAL)
	# Referees column (visible when refs are enabled)
	_ref_list = _make_ref_column(mid_hb)

	# Right Column: Settings + Spectators + Helmet Color (scrollable so Start Match button is never pushed off-screen!)
	var side_panel := PanelContainer.new()
	side_panel.name = "MatchRulesPanel"
	side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_panel.size_flags_stretch_ratio = 1.05
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.95), Color.WHITE, 20, 4))
	mid_hb.add_child(side_panel)

	var side_outer_vb := VBoxContainer.new()
	side_outer_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_outer_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_outer_vb.add_theme_constant_override("separation", 6)
	side_panel.add_child(side_outer_vb)

	side_outer_vb.add_child(UIStyle.make_heading("MATCH RULES", 20, Color(0.18, 0.28, 0.44)))

	_capacity_lbl = Label.new()
	_capacity_lbl.name = "CapacityLabel"
	_capacity_lbl.text = "ACTIVE: 1/8  •  SPECS: 0 (∞)"
	_capacity_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_capacity_lbl.add_theme_font_size_override("font_size", 11)
	_capacity_lbl.add_theme_color_override("font_color", Color(0.24, 0.40, 0.58))
	side_outer_vb.add_child(_capacity_lbl)

	var side_scroll := ScrollContainer.new()
	side_scroll.name = "RulesScroll"
	side_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.follow_focus = true
	side_outer_vb.add_child(side_scroll)

	var side_vb := VBoxContainer.new()
	side_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_vb.add_theme_constant_override("separation", 6)
	side_scroll.add_child(side_vb)

	_team_size_btn = Button.new()
	_team_size_btn.name = "TeamSizeButton"
	UIStyle.style_button(_team_size_btn, Color(0.16, 0.62, 0.96), Color.WHITE, 14)
	_team_size_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var cur_ts := clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, 5)
		var next_ts := (cur_ts % 5) + 1
		GameConfig.match_settings["team_size"] = next_ts
		if bool(GameConfig.match_settings.get("fill_bots", true)):
			GameConfig.match_settings["bots_per_team"] = maxi(1, next_ts - 1)
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_team_size_btn)

	_bots_btn = Button.new()
	UIStyle.style_button(_bots_btn, Color(0.24, 0.72, 1.0), Color.WHITE, 14)
	_bots_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var cur_fill := bool(GameConfig.match_settings.get("fill_bots", true))
		var next_fill := not cur_fill
		var ts := clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, 5)
		GameConfig.match_settings["fill_bots"] = next_fill
		GameConfig.match_settings["bots_per_team"] = maxi(1, ts - 1) if next_fill else 0
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_bots_btn)

	_two_refs_btn = Button.new()
	_two_refs_btn.name = "TwoRefsButton"
	UIStyle.style_button(_two_refs_btn, Color(0.22, 0.26, 0.36), Color(1.0, 0.88, 0.32), 14)
	_two_refs_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		GameConfig.match_settings["two_refs"] = not bool(GameConfig.match_settings.get("two_refs", true))
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_two_refs_btn)

	_midgame_join_btn = Button.new()
	_midgame_join_btn.name = "MidGameJoinButton"
	UIStyle.style_button(_midgame_join_btn, Color(0.18, 0.72, 0.78), Color.WHITE, 13)
	_midgame_join_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		GameConfig.match_settings["allow_midgame_join_teams"] = not bool(GameConfig.match_settings.get("allow_midgame_join_teams", true))
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_midgame_join_btn)

	_open_ref_btn = Button.new()
	_open_ref_btn.name = "OpenRefAccessButton"
	UIStyle.style_button(_open_ref_btn, Color(0.28, 0.24, 0.36), Color(1.0, 0.88, 0.36), 13)
	_open_ref_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		GameConfig.match_settings["allow_open_ref"] = not bool(GameConfig.match_settings.get("allow_open_ref", false))
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_open_ref_btn)

	_goalies_btn = Button.new()
	UIStyle.style_button(_goalies_btn, Color(0.24, 0.82, 0.64), Color.WHITE, 14)
	_goalies_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		GameConfig.match_settings["goalie_bots"] = not bool(GameConfig.match_settings.get("goalie_bots", true))
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_goalies_btn)

	_diff_btn = Button.new()
	UIStyle.style_button(_diff_btn, Color(0.62, 0.48, 1.0), Color.WHITE, 14)
	_diff_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var cur := int(GameConfig.match_settings.get("bot_difficulty", 1))
		GameConfig.match_settings["bot_difficulty"] = (cur + 1) % 3
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_diff_btn)

	_bot_style_btn = Button.new()
	_bot_style_btn.name = "BotStyleButton"
	UIStyle.style_button(_bot_style_btn, Color(0.20, 0.68, 0.86), Color.WHITE, 14)
	_bot_style_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var modes := ["mixed", "aggressive", "defensive", "passive", "playmaker", "sniper"]
		var cur := str(GameConfig.match_settings.get("bot_style_mode", "mixed"))
		var idx := modes.find(cur)
		GameConfig.match_settings["bot_style_mode"] = modes[(idx + 1) % modes.size()]
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_bot_style_btn)

	_penalties_btn = Button.new()
	UIStyle.style_button(_penalties_btn, Color(0.92, 0.38, 0.28), Color.WHITE, 14)
	_penalties_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var next_rules := not bool(GameConfig.match_settings.get("penalties", true))
		GameConfig.match_settings["ref_enabled"] = true
		GameConfig.match_settings["penalties"] = next_rules
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_penalties_btn)

	_ref_behavior_btn = Button.new()
	_ref_behavior_btn.name = "BotRefBehaviorButton"
	UIStyle.style_button(_ref_behavior_btn, Color(0.24, 0.30, 0.42), Color(1.0, 0.90, 0.40), 14)
	_ref_behavior_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var cur := str(GameConfig.match_settings.get("ref_behavior_mode", "balanced"))
		GameConfig.match_settings["ref_behavior_mode"] = "random" if cur == "balanced" else "balanced"
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_ref_behavior_btn)

	_score_btn = Button.new()
	UIStyle.style_button(_score_btn, Color(1.0, 0.68, 0.24), Color.WHITE, 14)
	_score_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var opts := [3, 5, 7, 10]
		var idx := opts.find(int(GameConfig.match_settings.get("score_limit", 5)))
		GameConfig.match_settings["score_limit"] = opts[(idx + 1) % opts.size()]
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_score_btn)

	_time_btn = Button.new()
	UIStyle.style_button(_time_btn, Color(1.0, 0.46, 0.62), Color.WHITE, 14)
	_time_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var opts := [3, 4, 5, 8]
		var idx := opts.find(int(GameConfig.match_settings.get("match_minutes", 4)))
		GameConfig.match_settings["match_minutes"] = opts[(idx + 1) % opts.size()]
		GameConfig.save_settings()
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_time_btn)

	var spec_btn := Button.new()
	spec_btn.text = "SPECTATE MATCH (UNLIMITED)"
	UIStyle.style_button(spec_btn, Color(0.56, 0.66, 0.8), Color.WHITE, 14)
	spec_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		NetworkManager.set_local_meta(GameConfig.TEAM_SPECTATOR, _local_ready, _my_color_idx, false, _in_submenu)
	)
	side_vb.add_child(spec_btn)

	_spec_list = VBoxContainer.new()
	side_vb.add_child(_spec_list)

	# Ensure every Match Rules button clips cleanly instead of expanding the panel beyond the screen width
	for c in side_vb.get_children():
		if c is Button:
			var b := c as Button
			b.clip_text = true
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# COUNTDOWN BANNER (visible to all players when host overrides unready players!)
	_countdown_banner = PanelContainer.new()
	_countdown_banner.name = "ForceStartCountdownBanner"
	_countdown_banner.visible = false
	_countdown_banner.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1.0, 0.95, 0.84, 0.97), Color(0.96, 0.56, 0.14), 16, 3))
	root_vb.add_child(_countdown_banner)

	var cd_vb := VBoxContainer.new()
	cd_vb.add_theme_constant_override("separation", 6)
	_countdown_banner.add_child(cd_vb)

	_countdown_lbl = Label.new()
	_countdown_lbl.name = "CountdownBannerLabel"
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_lbl.add_theme_font_size_override("font_size", 17)
	_countdown_lbl.add_theme_color_override("font_color", Color(0.68, 0.28, 0.04))
	cd_vb.add_child(_countdown_lbl)

	_countdown_bar = ProgressBar.new()
	_countdown_bar.name = "CountdownProgressBar"
	_countdown_bar.min_value = 0.0
	_countdown_bar.max_value = FORCE_START_COUNTDOWN_SEC
	_countdown_bar.value = FORCE_START_COUNTDOWN_SEC
	_countdown_bar.show_percentage = false
	_countdown_bar.custom_minimum_size = Vector2(0, 10)
	cd_vb.add_child(_countdown_bar)

	# BOTTOM: Ready-Up Toggle + Host Start / Force-Start Button
	var bottom_hb := HBoxContainer.new()
	bottom_hb.name = "LobbyBottomActions"
	bottom_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(bottom_hb)

	_ready_btn = Button.new()
	_ready_btn.name = "ReadyToggleButton"
	_ready_btn.text = "READY UP"
	_ready_btn.custom_minimum_size = Vector2(240, 58)
	_ready_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ready_btn.size_flags_stretch_ratio = 0.72
	UIStyle.style_button(_ready_btn, Color(0.16, 0.62, 0.96), Color.WHITE, 20)
	_ready_btn.pressed.connect(toggle_local_ready)
	bottom_hb.add_child(_ready_btn)

	_start_btn = Button.new()
	_start_btn.name = "StartMatchButton"
	_start_btn.text = "DROP THE PUCK!  (START MATCH)"
	_start_btn.custom_minimum_size = Vector2(0, 58)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.size_flags_stretch_ratio = 1.28
	UIStyle.style_button(_start_btn, Color(0.14, 0.8, 0.54), Color.WHITE, 22)
	_start_btn.add_theme_font_size_override("font_size", 22)
	_start_btn.pressed.connect(_on_start_button_pressed)
	bottom_hb.add_child(_start_btn)

	# FLOATING POP-UP PILL (shown above Customize Skater / Settings when host starts countdown!)
	_starting_pill = PanelContainer.new()
	_starting_pill.name = "HostStartingPopupPill"
	_starting_pill.visible = false
	_starting_pill.anchor_left = 0.5
	_starting_pill.anchor_right = 0.5
	_starting_pill.anchor_top = 0.0
	_starting_pill.anchor_bottom = 0.0
	_starting_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_starting_pill.offset_top = 18
	_starting_pill.offset_bottom = 68
	_starting_pill.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.10, 0.14, 0.24, 0.96), Color(1.0, 0.68, 0.18), 22, 3))
	add_child(_starting_pill)

	var pill_hb := HBoxContainer.new()
	pill_hb.add_theme_constant_override("separation", 12)
	_starting_pill.add_child(pill_hb)

	_starting_pill_lbl = Label.new()
	_starting_pill_lbl.name = "HostStartingPillLabel"
	_starting_pill_lbl.text = "HOST IS STARTING THE MATCH IN 15s!"
	_starting_pill_lbl.add_theme_font_size_override("font_size", 16)
	_starting_pill_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	pill_hb.add_child(_starting_pill_lbl)

	var back_lobby_btn := Button.new()
	back_lobby_btn.name = "StartingPillBackButton"
	back_lobby_btn.text = "RETURN TO LOBBY"
	UIStyle.style_button(back_lobby_btn, Color(0.96, 0.54, 0.18), Color.WHITE, 13)
	back_lobby_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		if _customize_overlay != null and is_instance_valid(_customize_overlay) and _customize_overlay.visible:
			_close_customize_modal()
		if _settings_overlay != null and is_instance_valid(_settings_overlay) and _settings_overlay.visible:
			_close_settings_modal()
	)
	pill_hb.add_child(back_lobby_btn)


func _make_team_column(parent: Control, team_title: String, col: Color, team_idx: int) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.05
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.95), col, 20, 4))
	parent.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var hdr := UIStyle.make_heading(team_title, 22, col)
	hdr.clip_text = true
	vb.add_child(hdr)

	var join_hb := HBoxContainer.new()
	join_hb.add_theme_constant_override("separation", 6)
	vb.add_child(join_hb)

	var join_btn := Button.new()
	join_btn.text = "JOIN SKATER"
	join_btn.clip_text = true
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(join_btn, col, Color.WHITE, 13)
	join_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		NetworkManager.set_local_meta(team_idx, _local_ready, _my_color_idx, false, _in_submenu)
	)
	join_hb.add_child(join_btn)

	var join_g_btn := Button.new()
	join_g_btn.text = "GOALIE"
	join_g_btn.clip_text = true
	join_g_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(join_g_btn, col.darkened(0.22), Color.WHITE, 13)
	join_g_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		NetworkManager.set_local_meta(team_idx, _local_ready, _my_color_idx, true, _in_submenu)
	)
	join_hb.add_child(join_g_btn)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.follow_focus = true
	vb.add_child(list_scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	list_scroll.add_child(list)
	return list


func _make_ref_column(parent: Control) -> VBoxContainer:
	var ref_col := Color(0.92, 0.72, 0.16)
	_ref_column = PanelContainer.new()
	_ref_column.name = "RefereesColumn"
	_ref_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ref_column.size_flags_stretch_ratio = 0.85
	_ref_column.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.95), ref_col, 20, 4))
	parent.add_child(_ref_column)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_ref_column.add_child(vb)

	_ref_hdr = UIStyle.make_heading("REFEREES", 22, Color(0.22, 0.26, 0.36))
	_ref_hdr.clip_text = true
	vb.add_child(_ref_hdr)

	_ref_role_btn = Button.new()
	_ref_role_btn.name = "JoinRefButton"
	_ref_role_btn.text = "JOIN REFEREE"
	_ref_role_btn.clip_text = true
	_ref_role_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(_ref_role_btn, Color(0.18, 0.22, 0.30), Color(1.0, 0.88, 0.28), 13)
	_ref_role_btn.pressed.connect(func() -> void:
		if not NetworkManager.can_peer_take_role(NetworkManager.local_peer_id, GameConfig.TEAM_REFEREE, false, NetworkManager.is_host):
			return
		SoundSynth.play_sfx("whistle", -5.0, 1.1)
		NetworkManager.set_local_meta(GameConfig.TEAM_REFEREE, _local_ready, _my_color_idx, false, _in_submenu)
	)
	vb.add_child(_ref_role_btn)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.follow_focus = true
	vb.add_child(list_scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	list_scroll.add_child(list)
	return list


func _on_room_updated(_players: Array, _settings: Dictionary, in_match: bool) -> void:
	if in_match and not NetworkManager.is_host:
		_countdown_active = false
		start_match_requested.emit()
		return
	var me := NetworkManager.get_local_player_entry()
	if not me.is_empty():
		_local_ready = bool(me.get("ready", _local_ready))
	_refresh_ui()
	# If everyone became ready while a force-start countdown is active, launch right away!
	if _countdown_active and NetworkManager.is_host and _are_all_active_players_ready():
		_countdown_active = false
		_update_countdown_widgets()
		SoundSynth.play_sfx("faceoff", -2.0)
		start_match_requested.emit()


func _get_ready_summary() -> Dictionary:
	var active_total := 0
	var active_ready := 0
	var active_paused := 0
	for p in NetworkManager.room_players:
		var tm := int(p.get("team", GameConfig.TEAM_SPECTATOR))
		if tm == GameConfig.TEAM_SPECTATOR:
			continue
		active_total += 1
		var is_r := bool(p.get("ready", false))
		var is_m := bool(p.get("inMenu", false))
		if is_r and not is_m:
			active_ready += 1
		elif is_r and is_m:
			active_paused += 1
	return {
		"total": active_total,
		"ready": active_ready,
		"paused": active_paused,
	}


func _are_all_active_players_ready() -> bool:
	if not NetworkManager.is_online:
		return true
	var rs := _get_ready_summary()
	return int(rs["total"]) == 0 or int(rs["ready"]) >= int(rs["total"])


func _on_start_button_pressed() -> void:
	if not NetworkManager.is_host:
		return
	if _countdown_active:
		SoundSynth.play_sfx("ui_pop", -2.0, 0.88)
		cancel_force_start_countdown()
		return
	if _are_all_active_players_ready():
		SoundSynth.play_sfx("faceoff", -2.0)
		start_match_requested.emit()
	else:
		trigger_force_start_countdown(FORCE_START_COUNTDOWN_SEC)


func _update_countdown_widgets() -> void:
	var secs_left := int(ceil(_countdown_remaining))
	if _countdown_banner != null:
		_countdown_banner.visible = _countdown_active
	if _countdown_lbl != null and _countdown_active:
		_countdown_lbl.text = "HOST (%s) IS STARTING THE MATCH IN %ds!  READY UP OR FINISH CUSTOMIZING!" % [_countdown_host_name.to_upper(), secs_left]
	if _countdown_bar != null and _countdown_active:
		_countdown_bar.max_value = _countdown_total
		_countdown_bar.value = _countdown_remaining
	if _starting_pill != null:
		_starting_pill.visible = _countdown_active and _in_submenu
		if _starting_pill.visible:
			_starting_pill.move_to_front()
	if _starting_pill_lbl != null and _countdown_active:
		_starting_pill_lbl.text = "HOST IS STARTING THE MATCH IN %ds!" % secs_left
	if _countdown_active and _start_btn != null and NetworkManager.is_host:
		_start_btn.text = "CANCEL COUNTDOWN (%ds)" % secs_left


func _refresh_start_and_ready_buttons() -> void:
	var me := NetworkManager.get_local_player_entry()
	var my_team := int(me.get("team", GameConfig.TEAM_BLUE))
	var is_spec := (my_team == GameConfig.TEAM_SPECTATOR)
	var rs := _get_ready_summary()
	var ready_cnt := int(rs["ready"])
	var total_cnt := int(rs["total"])
	var all_ready := _are_all_active_players_ready()

	if _ready_btn != null:
		_ready_btn.visible = NetworkManager.is_online
		if is_spec:
			_ready_btn.disabled = true
			_ready_btn.text = "SPECTATING"
			UIStyle.style_button(_ready_btn, Color(0.54, 0.62, 0.74), Color.WHITE, 18)
		else:
			_ready_btn.disabled = false
			if _local_ready and _in_submenu:
				_ready_btn.text = "READY PAUSED (IN MENU)"
				UIStyle.style_button(_ready_btn, Color(0.92, 0.66, 0.14), Color.WHITE, 17)
			elif _local_ready:
				_ready_btn.text = "✓ READY  (CLICK TO UNREADY)"
				UIStyle.style_button(_ready_btn, Color(0.14, 0.78, 0.48), Color.WHITE, 18)
			else:
				_ready_btn.text = "READY UP"
				UIStyle.style_button(_ready_btn, Color(0.16, 0.62, 0.96), Color.WHITE, 20)

	if _start_btn != null:
		_start_btn.disabled = not NetworkManager.is_host
		if not NetworkManager.is_host:
			if _countdown_active:
				_start_btn.text = "MATCH STARTING IN %ds..." % int(ceil(_countdown_remaining))
				UIStyle.style_button(_start_btn, Color(0.94, 0.56, 0.16), Color.WHITE, 20)
			else:
				_start_btn.text = "WAITING FOR HOST (%d/%d READY)..." % [ready_cnt, total_cnt]
				UIStyle.style_button(_start_btn, Color(0.52, 0.62, 0.74), Color.WHITE, 20)
		elif _countdown_active:
			_start_btn.text = "CANCEL COUNTDOWN (%ds)" % int(ceil(_countdown_remaining))
			UIStyle.style_button(_start_btn, Color(0.92, 0.30, 0.36), Color.WHITE, 20)
		elif all_ready:
			_start_btn.text = "DROP THE PUCK!  (START MATCH)"
			UIStyle.style_button(_start_btn, Color(0.14, 0.80, 0.54), Color.WHITE, 22)
		else:
			_start_btn.text = "FORCE START (%d/%d READY  •  15s)" % [ready_cnt, total_cnt]
			UIStyle.style_button(_start_btn, Color(0.96, 0.56, 0.16), Color.WHITE, 20)


func _refresh_ui() -> void:
	if not NetworkManager.is_online:
		_code_label.text = "LOCAL MATCH"
		_code_label.add_theme_color_override("font_color", Color(0.20, 0.44, 0.68))
		if _copy_btn != null:
			_copy_btn.visible = false
		if _copy_feedback != null:
			_copy_feedback.visible = false
	elif NetworkManager.is_lan:
		_code_label.text = "LOCAL WI-FI / LAN"
		_code_label.add_theme_color_override("font_color", Color(0.12, 0.64, 0.48))
		if _copy_btn != null:
			_copy_btn.visible = true
			_copy_btn.text = "COPY IP"
			UIStyle.style_button(_copy_btn, Color(0.42, 0.56, 0.72), Color.WHITE, 13)
		if _copy_feedback != null:
			_copy_feedback.visible = true
	else:
		_code_label.text = "ROOM: " + NetworkManager.room_code
		_code_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.52))
		if _copy_btn != null:
			_copy_btn.visible = true
			_copy_btn.text = "COPY CODE"
			UIStyle.style_button(_copy_btn, Color(0.22, 0.82, 0.64), Color.WHITE, 16)
		if _copy_feedback != null:
			_copy_feedback.visible = true

	for box in [_blue_list, _coral_list, _ref_list, _spec_list]:
		if box == null:
			continue
		for c in box.get_children():
			c.queue_free()

	var ref_enabled := bool(GameConfig.match_settings.get("ref_enabled", true))
	var team_size := clampi(int(GameConfig.match_settings.get("team_size", 3)), 1, GameConfig.MAX_TEAM_SKATERS)
	var two_refs := ref_enabled and (team_size >= 5) and bool(GameConfig.match_settings.get("two_refs", true))
	var max_refs := (2 if two_refs else 1) if ref_enabled else 0
	if _ref_column != null:
		_ref_column.visible = ref_enabled
	var existing_refs := 0
	for rp in NetworkManager.room_players:
		if int(rp.get("team", -1)) == GameConfig.TEAM_REFEREE:
			existing_refs += 1

	var blue_humans := 0
	var blue_goalie_humans := 0
	var coral_humans := 0
	var coral_goalie_humans := 0
	var ref_humans := 0
	var spec_humans := 0
	var helmet_names := ["Gold", "Mint", "Lavender", "Tangerine", "Cyan", "Pink", "White", "Obsidian", "Crimson"]
	for p in NetworkManager.room_players:
		var team := int(p.get("team", 0))
		var is_g := bool(p.get("isGoalie", false))
		var peer_id := int(p.get("peerId", -1))
		var is_local_row := (peer_id == NetworkManager.local_peer_id)
		var is_host_row := bool(p.get("isHost", false))
		var is_ready := bool(p.get("ready", false))
		var is_in_menu := bool(p.get("inMenu", false))
		var is_spk := (not is_local_row) and VoiceChatManager.is_peer_speaking(peer_id)
		var raw_name := str(p.get("name", "Skater"))
		var p_app: Variant = p.get("appearance", null)
		var p_jn := int((p_app as Dictionary).get("jn", GameConfig.jersey_number if is_local_row else 0)) if typeof(p_app) == TYPE_DICTIONARY else 0
		var p_hc := int((p_app as Dictionary).get("hc", int(p.get("colorIndex", 0)))) if typeof(p_app) == TYPE_DICTIONARY else int(p.get("colorIndex", 0))
		var p_lh := bool((p_app as Dictionary).get("lh", false)) if typeof(p_app) == TYPE_DICTIONARY else false

		var role_label := "Spectator"
		var short_prefix := ""
		if team == GameConfig.TEAM_BLUE or team == GameConfig.TEAM_CORAL:
			role_label = "Goalie" if is_g else "Skater"
			if is_g:
				short_prefix = "[G] "
		elif team == GameConfig.TEAM_REFEREE:
			role_label = "Referee"
			short_prefix = "[REF] "
		else:
			short_prefix = "[SPEC] "

		# Ready status indicator (Green = Ready, Amber = Paused in Menu, Gray = Not Ready)
		var dot_glyph := "○"
		var dot_col := Color(0.56, 0.64, 0.74)
		var status_text := "Not Ready"
		if team == GameConfig.TEAM_SPECTATOR:
			dot_glyph = "●"
			dot_col = Color(0.50, 0.60, 0.74)
			status_text = "Spectating"
		elif not NetworkManager.is_online:
			dot_glyph = "●"
			dot_col = Color(0.12, 0.76, 0.44)
			status_text = "Ready (Local)"
		elif is_ready and is_in_menu:
			dot_glyph = "⏸"
			dot_col = Color(0.92, 0.62, 0.12)
			status_text = "Ready Paused (In Menu)"
		elif is_ready:
			dot_glyph = "●"
			dot_col = Color(0.12, 0.76, 0.44)
			status_text = "Ready"
		elif is_in_menu:
			dot_glyph = "○"
			dot_col = Color(0.86, 0.62, 0.24)
			status_text = "Not Ready (In Menu)"

		var header_name := short_prefix + raw_name
		if is_host_row:
			header_name += " ★"
		if is_local_row:
			header_name += " (YOU)"

		var pill := PanelContainer.new()
		pill.name = "PlayerCard_%d" % peer_id
		var pill_border := Color(0.16, 0.88, 0.68) if is_spk else (dot_col if (NetworkManager.is_online and team != GameConfig.TEAM_SPECTATOR and is_ready) else (Color(0.92, 0.72, 0.16) if team == GameConfig.TEAM_REFEREE else GameConfig.get_team_color(team)))
		var pill_bg := Color(0.90, 1.0, 0.96) if is_spk else (Color(1.0, 0.97, 0.90) if (is_ready and is_in_menu) else (Color(0.92, 0.99, 0.95) if (NetworkManager.is_online and is_ready and team != GameConfig.TEAM_SPECTATOR) else Color(0.95, 0.98, 1.0)))
		pill.add_theme_stylebox_override("panel", UIStyle.make_panel(pill_bg, pill_border, 14, 2))

		var card_vb := VBoxContainer.new()
		card_vb.add_theme_constant_override("separation", 6)
		pill.add_child(card_vb)

		var row_hb := HBoxContainer.new()
		row_hb.add_theme_constant_override("separation", 6)
		card_vb.add_child(row_hb)

		var status_dot := Label.new()
		status_dot.name = "ReadyDot_%d" % peer_id
		status_dot.text = dot_glyph
		status_dot.tooltip_text = status_text
		status_dot.add_theme_font_size_override("font_size", 15)
		status_dot.add_theme_color_override("font_color", dot_col)
		row_hb.add_child(status_dot)

		var lbl := Label.new()
		lbl.name = "PlayerName_%d" % peer_id
		lbl.text = ("((•)) " if is_spk else "") + header_name
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.tooltip_text = "%s — %s" % [header_name, status_text]
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", Color(0.08, 0.56, 0.46) if is_spk else Color(0.14, 0.22, 0.36))
		row_hb.add_child(lbl)

		var is_expanded := bool(_expanded_peers.get(peer_id, false))
		var exp_btn := Button.new()
		exp_btn.name = "ExpandPeerBtn_%d" % peer_id
		exp_btn.text = "▾" if is_expanded else "▸"
		exp_btn.custom_minimum_size = Vector2(28, 24)
		UIStyle.style_button(exp_btn, Color(0.84, 0.90, 0.96), Color(0.18, 0.28, 0.44), 12)
		var pid_cap := peer_id
		exp_btn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop", -6.0)
			_expanded_peers[pid_cap] = not bool(_expanded_peers.get(pid_cap, false))
			_refresh_ui()
		)
		row_hb.add_child(exp_btn)

		# Collapsible/Expandable details drawer (no text cutoff!)
		var drawer := VBoxContainer.new()
		drawer.name = "PeerDrawer_%d" % peer_id
		drawer.visible = is_expanded
		drawer.add_theme_constant_override("separation", 5)
		card_vb.add_child(drawer)

		var sep := HSeparator.new()
		drawer.add_child(sep)

		var meta_lbl := Label.new()
		meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", dot_col.darkened(0.15) if is_ready else Color(0.28, 0.38, 0.52))
		meta_lbl.text = "Role: %s  •  Status: %s" % [role_label, status_text]
		drawer.add_child(meta_lbl)

		var gear_parts: Array[String] = []
		if p_jn > 0:
			gear_parts.append("Jersey #%d" % p_jn)
		gear_parts.append("Helmet: %s" % helmet_names[absi(p_hc) % helmet_names.size()])
		gear_parts.append("Left Shot" if p_lh else "Right Shot")
		if is_host_row:
			gear_parts.append("Room Host")
		var gear_lbl := Label.new()
		gear_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gear_lbl.add_theme_font_size_override("font_size", 11)
		gear_lbl.add_theme_color_override("font_color", Color(0.36, 0.46, 0.60))
		gear_lbl.text = "  •  ".join(gear_parts)
		drawer.add_child(gear_lbl)

		var act_hb := HBoxContainer.new()
		act_hb.add_theme_constant_override("separation", 6)
		var has_actions := false

		if NetworkManager.is_online and not is_local_row:
			has_actions = true
			var is_m := VoiceChatManager.is_peer_muted(peer_id)
			var m_btn := Button.new()
			m_btn.text = "UNMUTE" if is_m else "MUTE"
			m_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			UIStyle.style_button(m_btn, Color(0.84, 0.30, 0.36) if is_m else Color(0.48, 0.58, 0.72), Color.WHITE, 11)
			m_btn.pressed.connect(func() -> void:
				SoundSynth.play_sfx("ui_pop", -6.0)
				VoiceChatManager.toggle_peer_muted(pid_cap)
			)
			act_hb.add_child(m_btn)

		if NetworkManager.is_host and ref_enabled:
			has_actions = true
			var is_ref_peer := (team == GameConfig.TEAM_REFEREE)
			var ref_slots_full := (not is_ref_peer) and (existing_refs >= max_refs)
			var assign_btn := Button.new()
			assign_btn.text = "UNREF" if is_ref_peer else ("REFS FULL" if ref_slots_full else "MAKE REF")
			assign_btn.disabled = ref_slots_full
			assign_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			UIStyle.style_button(assign_btn, Color(0.86, 0.36, 0.32) if is_ref_peer else Color(0.20, 0.24, 0.34), Color(1.0, 0.90, 0.36) if not is_ref_peer else Color.WHITE, 11)
			assign_btn.pressed.connect(func() -> void:
				if NetworkManager.host_assign_ref(pid_cap, not is_ref_peer):
					SoundSynth.play_sfx("whistle" if not is_ref_peer else "ui_pop", -6.0, 1.1)
			)
			act_hb.add_child(assign_btn)

		if has_actions:
			drawer.add_child(act_hb)

		if team == GameConfig.TEAM_BLUE:
			_blue_list.add_child(pill)
			if is_g:
				blue_goalie_humans += 1
			else:
				blue_humans += 1
		elif team == GameConfig.TEAM_CORAL:
			_coral_list.add_child(pill)
			if is_g:
				coral_goalie_humans += 1
			else:
				coral_humans += 1
		elif team == GameConfig.TEAM_REFEREE and ref_enabled and _ref_list != null:
			ref_humans += 1
			_ref_list.add_child(pill)
		else:
			spec_humans += 1
			_spec_list.add_child(pill)

	# Show preview badges for configured AI bots (matching 1v1..5v5 + goalies + 2-ref MatchController roster!)
	var fill_bots := bool(GameConfig.match_settings.get("fill_bots", true))
	var bots := int(GameConfig.match_settings.get("bots_per_team", 2))
	var goalies := bool(GameConfig.match_settings.get("goalie_bots", true))
	var max_active := team_size * 2 + (2 if goalies else 0) + max_refs
	var cur_active := blue_humans + blue_goalie_humans + coral_humans + coral_goalie_humans + ref_humans
	if _ref_hdr != null:
		_ref_hdr.text = "REFEREES (%d/%d)" % [ref_humans, max_refs]
	if _capacity_lbl != null:
		_capacity_lbl.text = "ACTIVE SLOTS: %d/%d (%dv%d%s + %d Ref%s)  •  SPECS: %d (∞)" % [
			cur_active, max_active, team_size, team_size, ("+G" if goalies else ""), max_refs, ("s" if max_refs > 1 else ""), spec_humans
		]
	if fill_bots or (blue_humans == 0 and coral_humans == 0 and bots == 0):
		for i in range(maxi(0, team_size - blue_humans)):
			_add_bot_preview(_blue_list, "Skater Bot #%d" % (i + 1))
		for i in range(maxi(0, team_size - coral_humans)):
			_add_bot_preview(_coral_list, "Skater Bot #%d" % (i + 1))
	if goalies:
		if blue_goalie_humans == 0:
			_add_bot_preview(_blue_list, "Goalie Bot (Crease)")
		if coral_goalie_humans == 0:
			_add_bot_preview(_coral_list, "Goalie Bot (Crease)")
	if ref_enabled and _ref_list != null:
		for i in range(maxi(0, max_refs - ref_humans)):
			_add_bot_preview(_ref_list, "Referee Bot #%d" % (ref_humans + i + 1))

	var diff_names := ["Chill", "Pro", "Sweaty"]
	var diff_idx := clampi(int(GameConfig.match_settings.get("bot_difficulty", 1)), 0, 2)
	var rules_on := bool(GameConfig.match_settings.get("penalties", true))
	var style_labels := {
		"mixed": "Mixed (Varied)",
		"aggressive": "All Aggressive",
		"defensive": "All Defensive",
		"passive": "All Passive",
		"playmaker": "All Playmakers",
		"sniper": "All Snipers",
	}
	var cur_style := str(GameConfig.match_settings.get("bot_style_mode", "mixed"))
	if _team_size_btn != null:
		_team_size_btn.text = "Format: %dv%d%s" % [team_size, team_size, (" + Goalies" if goalies else "")]
	_bots_btn.text = "Fill Bots: %s" % ("ON" if fill_bots else "OFF (Humans Only)")
	if _two_refs_btn != null:
		_two_refs_btn.visible = (team_size >= 5)
		_two_refs_btn.text = "5v5 Refs: %s" % ("2 REFS (Unit)" if two_refs else "1 REF")
	var allow_mg := bool(GameConfig.match_settings.get("allow_midgame_join_teams", true))
	var allow_open_ref := bool(GameConfig.match_settings.get("allow_open_ref", false))
	if _midgame_join_btn != null:
		_midgame_join_btn.text = "Mid-Game Join: %s" % ("ON" if allow_mg else "Watchers Only")
	if _open_ref_btn != null:
		_open_ref_btn.text = "Ref Access: %s" % ("Open" if allow_open_ref else "Host Assigns")
	if _ref_role_btn != null:
		var can_self_ref := NetworkManager.can_peer_take_role(NetworkManager.local_peer_id, GameConfig.TEAM_REFEREE, false, NetworkManager.is_host)
		_ref_role_btn.disabled = not can_self_ref
		if not allow_open_ref and not NetworkManager.is_host:
			_ref_role_btn.text = "HOST ASSIGNS (%d/%d)" % [ref_humans, max_refs]
		else:
			_ref_role_btn.text = "JOIN REFEREE (%d/%d)" % [ref_humans, max_refs]
	_goalies_btn.text = "Goalies: %s" % ("ON" if goalies else "OFF")
	_diff_btn.text = "Bot Skill: %s" % diff_names[diff_idx]
	if _bot_style_btn != null:
		_bot_style_btn.text = "Bot Styles: %s" % str(style_labels.get(cur_style, "Mixed (Varied)"))
	if _penalties_btn != null:
		_penalties_btn.text = "Rules: %s" % ("ON (Penalties)" if rules_on else "OFF (Stoppages)")
	if _ref_behavior_btn != null:
		var rbm := str(GameConfig.match_settings.get("ref_behavior_mode", "balanced"))
		_ref_behavior_btn.text = "Bot Ref: %s" % ("Randomized" if rbm == "random" else "Balanced")
		_ref_behavior_btn.visible = rules_on
	_score_btn.text = "Score Limit: %d" % int(GameConfig.match_settings.get("score_limit", 5))
	_time_btn.text = "Match Clock: %d min" % int(GameConfig.match_settings.get("match_minutes", 4))

	_refresh_start_and_ready_buttons()
	_update_countdown_widgets()


func _add_bot_preview(container: VBoxContainer, text: String) -> void:
	var lbl := Label.new()
	lbl.text = "  + [BOT] " + text
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))
	container.add_child(lbl)
