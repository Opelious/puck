class_name MatchHUDOverlays
extends RefCounted

# Builds and updates full-screen MatchHUD overlays:
# Intro broadcast overlay, Pause & Live Session Role Switcher, Settings, Controls/Help, and Postgame Box Score.

var hud


func _init(parent_hud) -> void:
	hud = parent_hud


func build_intro_overlay() -> void:
	hud._intro_overlay = Control.new()
	hud._intro_overlay.name = "MatchIntroOverlay"
	hud._intro_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._intro_overlay.visible = false
	hud.add_child(hud._intro_overlay)

	# Cinematic broadcast top & bottom letterbox strips
	var top_bar := ColorRect.new()
	top_bar.color = Color(0.04, 0.08, 0.14, 0.82)
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 42
	hud._intro_overlay.add_child(top_bar)

	var top_tag := Label.new()
	top_tag.text = "●  PUCK POP! HOCKEY NETWORK   •   LIVE FROM PUCK POP ARENA"
	top_tag.anchor_left = 0.0
	top_tag.anchor_right = 1.0
	top_tag.anchor_top = 0.0
	top_tag.anchor_bottom = 1.0
	top_tag.offset_left = 22
	top_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_tag.add_theme_font_size_override("font_size", 12)
	top_tag.add_theme_color_override("font_color", Color(0.84, 0.93, 1.0, 0.92))
	top_bar.add_child(top_tag)

	var bot_bar := ColorRect.new()
	bot_bar.color = Color(0.04, 0.08, 0.14, 0.86)
	bot_bar.anchor_left = 0.0
	bot_bar.anchor_right = 1.0
	bot_bar.anchor_top = 1.0
	bot_bar.anchor_bottom = 1.0
	bot_bar.offset_top = -44
	hud._intro_overlay.add_child(bot_bar)

	hud._intro_skip_lbl = Label.new()
	hud._intro_skip_lbl.name = "IntroSkipHint"
	hud._intro_skip_lbl.text = "[SPACE / ENTER / CLICK] SKIP INTRO"
	hud._intro_skip_lbl.anchor_left = 0.0
	hud._intro_skip_lbl.anchor_right = 1.0
	hud._intro_skip_lbl.anchor_top = 0.0
	hud._intro_skip_lbl.anchor_bottom = 1.0
	hud._intro_skip_lbl.offset_right = -24
	hud._intro_skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud._intro_skip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud._intro_skip_lbl.add_theme_font_size_override("font_size", 13)
	hud._intro_skip_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	bot_bar.add_child(hud._intro_skip_lbl)

	# Broadcast lower-third introduction card (matchup / away roster / home roster / official)
	hud._intro_card = PanelContainer.new()
	hud._intro_card.name = "IntroBroadcastCard"
	hud._intro_card.anchor_left = 0.5
	hud._intro_card.anchor_right = 0.5
	hud._intro_card.anchor_top = 1.0
	hud._intro_card.anchor_bottom = 1.0
	hud._intro_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud._intro_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud._intro_card.offset_left = 0
	hud._intro_card.offset_right = 0
	hud._intro_card.offset_top = -172
	hud._intro_card.offset_bottom = -62
	hud._intro_card.custom_minimum_size = Vector2(680, 0)
	hud._intro_card_sb = UIStyle.make_panel(Color(0.06, 0.11, 0.20, 0.92), Color(0.28, 0.88, 1.0), 18, 4)
	hud._intro_card_sb.content_margin_left = 28
	hud._intro_card_sb.content_margin_right = 28
	hud._intro_card_sb.content_margin_top = 12
	hud._intro_card_sb.content_margin_bottom = 12
	hud._intro_card.add_theme_stylebox_override("panel", hud._intro_card_sb)
	hud._intro_overlay.add_child(hud._intro_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	hud._intro_card.add_child(vb)

	hud._intro_kicker_lbl = Label.new()
	hud._intro_kicker_lbl.name = "IntroKickerLabel"
	hud._intro_kicker_lbl.text = "TONIGHT'S MATCHUP"
	hud._intro_kicker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud._intro_kicker_lbl.add_theme_font_size_override("font_size", 13)
	hud._intro_kicker_lbl.add_theme_color_override("font_color", Color(0.28, 0.88, 1.0))
	vb.add_child(hud._intro_kicker_lbl)

	hud._intro_title_lbl = Label.new()
	hud._intro_title_lbl.name = "IntroTitleLabel"
	hud._intro_title_lbl.text = "PEACH POPS   AT   BLUE BERRIES"
	hud._intro_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud._intro_title_lbl.add_theme_font_size_override("font_size", 30)
	hud._intro_title_lbl.add_theme_color_override("font_color", Color.WHITE)
	hud._intro_title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.08, 0.16, 0.92))
	hud._intro_title_lbl.add_theme_constant_override("outline_size", 5)
	vb.add_child(hud._intro_title_lbl)

	hud._intro_roster_lbl = Label.new()
	hud._intro_roster_lbl.name = "IntroRosterLabel"
	hud._intro_roster_lbl.text = ""
	hud._intro_roster_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud._intro_roster_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud._intro_roster_lbl.add_theme_font_size_override("font_size", 15)
	hud._intro_roster_lbl.add_theme_color_override("font_color", Color(0.88, 0.95, 1.0))
	vb.add_child(hud._intro_roster_lbl)

	hud._set_mouse_ignore_recursive(hud._intro_overlay)


func build_pause_menu() -> void:
	hud._pause_overlay = ColorRect.new()
	hud._pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._pause_overlay.color = Color(0.08, 0.16, 0.28, 0.55)
	hud._pause_overlay.visible = false
	hud.add_child(hud._pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._pause_overlay.add_child(center)

	var pause_hbox := HBoxContainer.new()
	pause_hbox.add_theme_constant_override("separation", 18)
	pause_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(pause_hbox)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(380, 0)
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.97), Color.WHITE, 26, 5))
	pause_hbox.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := UIStyle.make_heading("PAUSED", 34, Color(0.14, 0.62, 1.0))
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	# Practice Drill selector & rep controls (shown only in Practice mode)
	hud._practice_box = VBoxContainer.new()
	hud._practice_box.name = "PracticeOptionsBox"
	hud._practice_box.add_theme_constant_override("separation", 8)
	hud._practice_box.visible = false
	vb.add_child(hud._practice_box)

	var prac_lbl := Label.new()
	prac_lbl.text = "PRACTICE DRILLS"
	prac_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prac_lbl.add_theme_font_size_override("font_size", 13)
	prac_lbl.add_theme_color_override("font_color", Color(0.14, 0.54, 0.84))
	hud._practice_box.add_child(prac_lbl)

	var drill_grid := GridContainer.new()
	drill_grid.columns = 2
	drill_grid.add_theme_constant_override("h_separation", 6)
	drill_grid.add_theme_constant_override("v_separation", 6)
	hud._practice_box.add_child(drill_grid)

	hud._practice_drill_btns.clear()
	for d in GameConfig.PRACTICE_DRILLS:
		var did := str(d["id"])
		var dbtn := Button.new()
		dbtn.name = "PauseDrill_%s" % did
		dbtn.text = str(d["short"])
		dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(dbtn, Color(0.84, 0.89, 0.95), Color(0.18, 0.28, 0.42), 12)
		dbtn.pressed.connect(func() -> void:
			hud.select_practice_drill_requested.emit(did)
		)
		drill_grid.add_child(dbtn)
		hud._practice_drill_btns[did] = dbtn

	hud._practice_reset_btn = Button.new()
	hud._practice_reset_btn.text = "RESET DRILL REP (R)"
	UIStyle.style_button(hud._practice_reset_btn, Color(0.18, 0.76, 0.62), Color.WHITE, 13)
	hud._practice_reset_btn.pressed.connect(func() -> void:
		hud.reset_practice_rep_requested.emit()
	)
	hud._practice_box.add_child(hud._practice_reset_btn)

	hud._practice_shooter_btn = Button.new()
	hud._practice_shooter_btn.text = "SHOOTER BOT: ON"
	UIStyle.style_button(hud._practice_shooter_btn, Color(0.95, 0.52, 0.24), Color.WHITE, 13)
	hud._practice_shooter_btn.pressed.connect(func() -> void:
		hud.toggle_practice_shooter_requested.emit()
	)
	hud._practice_box.add_child(hud._practice_shooter_btn)

	# Unified tabbed Settings menu (Display, Graphics, Audio, Controls, VR — same as Main Menu!)
	var settings_btn := Button.new()
	settings_btn.name = "PauseSettingsButton"
	settings_btn.text = "SETTINGS"
	UIStyle.style_button(settings_btn, Color(0.28, 0.50, 0.88), Color.WHITE, 15)
	settings_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.set_settings_visible(true)
	)
	vb.add_child(settings_btn)

	var help_btn := Button.new()
	help_btn.name = "PauseHelpButton"
	help_btn.text = "CONTROLS / HELP (H)"
	UIStyle.style_button(help_btn, Color(0.20, 0.66, 0.86), Color.WHITE, 14)
	help_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.toggle_help_overlay("spectator" if hud._is_spectator_hud else ("goalie" if hud._practice_goalie_hud else "skater"))
	)
	vb.add_child(help_btn)

	hud._resume_btn = Button.new()
	hud._resume_btn.text = "RESUME SKATING"
	UIStyle.style_button(hud._resume_btn, Color(0.16, 0.78, 0.56))
	hud._resume_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.resume_requested.emit()
	)
	vb.add_child(hud._resume_btn)

	hud._host_pause_btn = Button.new()
	hud._host_pause_btn.text = "PAUSE MATCH FOR EVERYONE"
	hud._host_pause_btn.visible = false
	UIStyle.style_button(hud._host_pause_btn, Color(0.95, 0.54, 0.18), Color.WHITE, 14)
	hud._host_pause_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.toggle_global_pause_requested.emit()
	)
	vb.add_child(hud._host_pause_btn)

	hud._pause_lobby_btn = Button.new()
	hud._pause_lobby_btn.text = "BACK TO LOBBY"
	UIStyle.style_button(hud._pause_lobby_btn, Color(0.24, 0.68, 1.0))
	hud._pause_lobby_btn.pressed.connect(func() -> void:
		if NetworkManager.is_online and not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		hud.lobby_requested.emit()
	)
	vb.add_child(hud._pause_lobby_btn)

	var menu_btn := Button.new()
	menu_btn.text = "MAIN MENU"
	UIStyle.style_button(menu_btn, Color(1.0, 0.42, 0.54))
	menu_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		request_main_menu_with_confirm()
	)
	vb.add_child(menu_btn)

	# LIVE SESSION ROLE SWITCHER & HOST ANTI-GRIEF REF CONTROLS CARD (side-by-side inside Pause overlay!)
	hud._live_session_card = PanelContainer.new()
	hud._live_session_card.name = "LiveSessionCard"
	hud._live_session_card.custom_minimum_size = Vector2(330, 0)
	hud._live_session_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hud._live_session_card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.97, 0.99, 1.0, 0.97), Color(0.24, 0.72, 1.0), 24, 4))
	pause_hbox.add_child(hud._live_session_card)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	hud._live_session_card.add_child(lvb)

	var lhdr := UIStyle.make_heading("LIVE SESSION ROLES", 22, Color(0.14, 0.56, 0.92))
	lhdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lvb.add_child(lhdr)

	hud._live_role_status_lbl = Label.new()
	hud._live_role_status_lbl.text = "YOU: WATCHER"
	hud._live_role_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud._live_role_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	hud._live_role_status_lbl.add_theme_font_size_override("font_size", 12)
	hud._live_role_status_lbl.add_theme_color_override("font_color", Color(0.26, 0.38, 0.54))
	lvb.add_child(hud._live_role_status_lbl)

	var blue_row := HBoxContainer.new()
	blue_row.add_theme_constant_override("separation", 6)
	lvb.add_child(blue_row)

	hud._live_join_blue_sk_btn = Button.new()
	hud._live_join_blue_sk_btn.text = "JOIN BLUE"
	hud._live_join_blue_sk_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(hud._live_join_blue_sk_btn, GameConfig.TEAM_COLORS[0], Color.WHITE, 12)
	hud._live_join_blue_sk_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.switch_role_requested.emit(GameConfig.TEAM_BLUE, false)
	)
	blue_row.add_child(hud._live_join_blue_sk_btn)

	hud._live_join_blue_g_btn = Button.new()
	hud._live_join_blue_g_btn.text = "BLUE GOALIE"
	UIStyle.style_button(hud._live_join_blue_g_btn, GameConfig.TEAM_COLORS[0].darkened(0.22), Color.WHITE, 11)
	hud._live_join_blue_g_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.switch_role_requested.emit(GameConfig.TEAM_BLUE, true)
	)
	blue_row.add_child(hud._live_join_blue_g_btn)

	var coral_row := HBoxContainer.new()
	coral_row.add_theme_constant_override("separation", 6)
	lvb.add_child(coral_row)

	hud._live_join_coral_sk_btn = Button.new()
	hud._live_join_coral_sk_btn.text = "JOIN PEACH"
	hud._live_join_coral_sk_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(hud._live_join_coral_sk_btn, GameConfig.TEAM_COLORS[1], Color.WHITE, 12)
	hud._live_join_coral_sk_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.switch_role_requested.emit(GameConfig.TEAM_CORAL, false)
	)
	coral_row.add_child(hud._live_join_coral_sk_btn)

	hud._live_join_coral_g_btn = Button.new()
	hud._live_join_coral_g_btn.text = "PEACH GOALIE"
	UIStyle.style_button(hud._live_join_coral_g_btn, GameConfig.TEAM_COLORS[1].darkened(0.22), Color.WHITE, 11)
	hud._live_join_coral_g_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.switch_role_requested.emit(GameConfig.TEAM_CORAL, true)
	)
	coral_row.add_child(hud._live_join_coral_g_btn)

	hud._live_join_ref_btn = Button.new()
	hud._live_join_ref_btn.name = "LiveJoinRefButton"
	hud._live_join_ref_btn.text = "REFS: HOST ASSIGNS ONLY"
	UIStyle.style_button(hud._live_join_ref_btn, Color(0.18, 0.22, 0.30), Color(1.0, 0.88, 0.28), 12)
	hud._live_join_ref_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("whistle", -5.0, 1.1)
		hud.switch_role_requested.emit(GameConfig.TEAM_REFEREE, false)
	)
	lvb.add_child(hud._live_join_ref_btn)

	hud._live_watch_btn = Button.new()
	hud._live_watch_btn.text = "WATCH MATCH (SPECTATE)"
	UIStyle.style_button(hud._live_watch_btn, Color(0.50, 0.60, 0.76), Color.WHITE, 12)
	hud._live_watch_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.switch_role_requested.emit(GameConfig.TEAM_SPECTATOR, false)
	)
	lvb.add_child(hud._live_watch_btn)

	# Quick Voice Channel Toggle (available to ALL online players mid-match!)
	hud._live_voice_channel_btn = Button.new()
	hud._live_voice_channel_btn.name = "LiveVoiceChannelButton"
	hud._live_voice_channel_btn.text = "Voice: ALL PROXIMITY"
	UIStyle.style_button(hud._live_voice_channel_btn, Color(0.20, 0.66, 0.78), Color.WHITE, 12)
	hud._live_voice_channel_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		VoiceChatManager.set_team_only(not GameConfig.voice_team_only)
		refresh_live_session_panel()
	)
	lvb.add_child(hud._live_voice_channel_btn)

	# Host-only anti-grief controls
	hud._live_host_box = VBoxContainer.new()
	hud._live_host_box.name = "LiveHostControlsBox"
	hud._live_host_box.add_theme_constant_override("separation", 6)
	lvb.add_child(hud._live_host_box)

	var hdiv := HSeparator.new()
	hud._live_host_box.add_child(hdiv)

	var h_lbl := Label.new()
	h_lbl.text = "HOST PERMISSIONS"
	h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_lbl.add_theme_font_size_override("font_size", 12)
	h_lbl.add_theme_color_override("font_color", Color(0.86, 0.44, 0.14))
	hud._live_host_box.add_child(h_lbl)

	hud._live_host_midgame_btn = Button.new()
	hud._live_host_midgame_btn.text = "Mid-Game Team Join: ON"
	UIStyle.style_button(hud._live_host_midgame_btn, Color(0.18, 0.70, 0.76), Color.WHITE, 12)
	hud._live_host_midgame_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.host_toggle_midgame_join_requested.emit()
	)
	hud._live_host_box.add_child(hud._live_host_midgame_btn)

	hud._live_host_open_ref_btn = Button.new()
	hud._live_host_open_ref_btn.text = "Ref Access: HOST ASSIGNS (Safe)"
	UIStyle.style_button(hud._live_host_open_ref_btn, Color(0.28, 0.24, 0.36), Color(1.0, 0.88, 0.36), 12)
	hud._live_host_open_ref_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.host_toggle_open_ref_requested.emit()
	)
	hud._live_host_box.add_child(hud._live_host_open_ref_btn)

	# Player Roster (visible to all online players for per-player Mute; Host also sees Assign/Remove Ref)
	var r_div := HSeparator.new()
	lvb.add_child(r_div)

	var r_lbl := Label.new()
	r_lbl.text = "PLAYERS & VOICE MUTE"
	r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r_lbl.add_theme_font_size_override("font_size", 12)
	r_lbl.add_theme_color_override("font_color", Color(0.16, 0.48, 0.80))
	lvb.add_child(r_lbl)

	var r_scroll := ScrollContainer.new()
	r_scroll.custom_minimum_size = Vector2(0, 110)
	lvb.add_child(r_scroll)

	hud._live_host_roster_list = VBoxContainer.new()
	hud._live_host_roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud._live_host_roster_list.add_theme_constant_override("separation", 4)
	r_scroll.add_child(hud._live_host_roster_list)


func refresh_live_session_panel() -> void:
	if hud._live_session_card == null:
		return
	hud._live_session_card.visible = not hud._is_free_skate_hud
	if hud._is_free_skate_hud:
		return

	var allow_mg := bool(GameConfig.match_settings.get("allow_midgame_join_teams", true))
	var allow_open_ref := bool(GameConfig.match_settings.get("allow_open_ref", false))
	var c := NetworkManager.count_room_roles(-1)
	var max_refs := NetworkManager.get_room_max_refs()
	var me := NetworkManager.get_local_player_entry()
	var my_team := int(me.get("team", GameConfig.TEAM_SPECTATOR)) if not me.is_empty() else GameConfig.TEAM_SPECTATOR
	var my_g := bool(me.get("isGoalie", false)) if not me.is_empty() else false
	var my_role := "WATCHER (SPECTATOR)"
	if my_team == GameConfig.TEAM_BLUE:
		my_role = "BLUE GOALIE" if my_g else "BLUE SKATER"
	elif my_team == GameConfig.TEAM_CORAL:
		my_role = "PEACH GOALIE" if my_g else "PEACH SKATER"
	elif my_team == GameConfig.TEAM_REFEREE:
		my_role = "REFEREE"

	if hud._live_role_status_lbl != null:
		var perm_txt := "Mid-Game Join: ON" if allow_mg else "Mid-Game Join: WATCHERS ONLY"
		var ref_txt := "Open Refs" if allow_open_ref else "Host-Assigned Refs"
		hud._live_role_status_lbl.text = "YOU: %s\n%s  •  %s  •  Active: %d/14" % [my_role, perm_txt, ref_txt, int(c["active"])]

	var pid := NetworkManager.local_peer_id
	if hud._live_join_blue_sk_btn != null:
		hud._live_join_blue_sk_btn.disabled = not NetworkManager.can_peer_take_role(pid, GameConfig.TEAM_BLUE, false, NetworkManager.is_host)
	if hud._live_join_blue_g_btn != null:
		hud._live_join_blue_g_btn.disabled = not NetworkManager.can_peer_take_role(pid, GameConfig.TEAM_BLUE, true, NetworkManager.is_host)
	if hud._live_join_coral_sk_btn != null:
		hud._live_join_coral_sk_btn.disabled = not NetworkManager.can_peer_take_role(pid, GameConfig.TEAM_CORAL, false, NetworkManager.is_host)
	if hud._live_join_coral_g_btn != null:
		hud._live_join_coral_g_btn.disabled = not NetworkManager.can_peer_take_role(pid, GameConfig.TEAM_CORAL, true, NetworkManager.is_host)
	if hud._live_join_ref_btn != null:
		var can_ref := NetworkManager.can_peer_take_role(pid, GameConfig.TEAM_REFEREE, false, NetworkManager.is_host)
		hud._live_join_ref_btn.disabled = not can_ref
		hud._live_join_ref_btn.text = ("JOIN AS REFEREE (%d/%d)" % [int(c["refs"]), max_refs]) if (allow_open_ref or NetworkManager.is_host) else "REFS: HOST ASSIGNS ONLY"

	if hud._live_voice_channel_btn != null:
		hud._live_voice_channel_btn.visible = NetworkManager.is_online
		hud._live_voice_channel_btn.text = "Voice: %s" % ("TEAM CHAT ONLY" if GameConfig.voice_team_only else "ALL PROXIMITY")
		UIStyle.style_button(
			hud._live_voice_channel_btn,
			Color(0.24, 0.54, 0.94) if GameConfig.voice_team_only else Color(0.20, 0.66, 0.78),
			Color.WHITE,
			12
		)

	if hud._live_host_box != null:
		hud._live_host_box.visible = NetworkManager.is_host
		if NetworkManager.is_host:
			if hud._live_host_midgame_btn != null:
				hud._live_host_midgame_btn.text = "Mid-Game Team Join: %s" % ("ON" if allow_mg else "OFF (Watchers Only)")
			if hud._live_host_open_ref_btn != null:
				hud._live_host_open_ref_btn.text = "Ref Access: %s" % ("OPEN" if allow_open_ref else "HOST ASSIGNS (Safe)")

	if hud._live_host_roster_list != null:
		for ch in hud._live_host_roster_list.get_children():
			ch.queue_free()
		for p in NetworkManager.room_players:
			var p_id := int(p.get("peerId", -1))
			var p_tm := int(p.get("team", GameConfig.TEAM_SPECTATOR))
			var is_r := (p_tm == GameConfig.TEAM_REFEREE)
			var is_me := (p_id == NetworkManager.local_peer_id)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var nl := Label.new()
			var spk_tag := "((•)) " if (not is_me and VoiceChatManager.is_peer_speaking(p_id)) else ""
			var tag := "[REF] " if is_r else ("[SPEC] " if p_tm == GameConfig.TEAM_SPECTATOR else ("[G] " if bool(p.get("isGoalie", false)) else ""))
			nl.text = spk_tag + tag + str(p.get("name", "Player"))
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.clip_text = true
			nl.add_theme_font_size_override("font_size", 12)
			nl.add_theme_color_override("font_color", Color(0.10, 0.62, 0.56) if not spk_tag.is_empty() else Color(0.16, 0.24, 0.38))
			row.add_child(nl)

			if NetworkManager.is_online and not is_me:
				var is_muted := VoiceChatManager.is_peer_muted(p_id)
				var mbtn := Button.new()
				mbtn.text = "UNMUTE" if is_muted else "MUTE"
				UIStyle.style_button(mbtn, Color(0.84, 0.30, 0.36) if is_muted else Color(0.46, 0.56, 0.70), Color.WHITE, 10)
				mbtn.pressed.connect(func() -> void:
					SoundSynth.play_sfx("ui_pop", -6.0)
					VoiceChatManager.toggle_peer_muted(p_id)
					refresh_live_session_panel()
				)
				row.add_child(mbtn)

			if NetworkManager.is_host:
				var rbtn := Button.new()
				rbtn.text = "NO REF" if is_r else "REF"
				UIStyle.style_button(rbtn, Color(0.86, 0.34, 0.34) if is_r else Color(0.20, 0.24, 0.34), Color.WHITE if is_r else Color(1.0, 0.88, 0.30), 10)
				rbtn.pressed.connect(func() -> void:
					SoundSynth.play_sfx("whistle" if not is_r else "ui_pop", -5.0, 1.1)
					hud.host_assign_ref_requested.emit(p_id, not is_r)
				)
				row.add_child(rbtn)
			hud._live_host_roster_list.add_child(row)


func build_settings_overlay() -> void:
	hud._settings_overlay = ColorRect.new()
	hud._settings_overlay.name = "SettingsOverlay"
	hud._settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._settings_overlay.color = Color(0.06, 0.12, 0.22, 0.72)
	hud._settings_overlay.visible = false
	hud.add_child(hud._settings_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._settings_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580, 0)
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.98), Color(0.22, 0.72, 1.0), 24, 5))
	center.add_child(card)

	hud._settings_panel = hud.SettingsPanelScript.new()
	hud._settings_panel.connect("back_requested", func() -> void:
		hud.set_settings_visible(false)
	)
	card.add_child(hud._settings_panel)


func build_help_overlay() -> void:
	hud._help_overlay = ColorRect.new()
	hud._help_overlay.name = "ControlsHelpOverlay"
	hud._help_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._help_overlay.color = Color(0.06, 0.12, 0.22, 0.68)
	hud._help_overlay.visible = false
	hud.add_child(hud._help_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._help_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(680, 0)
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.98), Color(0.22, 0.78, 1.0), 24, 5))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := UIStyle.make_heading("CONTROLS & GUIDE", 30, Color(0.14, 0.62, 1.0))
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 8)
	vb.add_child(tab_hb)
	hud._help_tab_btns.clear()
	for spec in [["skater", "SKATER"], ["goalie", "GOALIE"], ["referee", "REFEREE"], ["spectator", "SPECTATOR"]]:
		var rid: String = spec[0]
		var rlbl: String = spec[1]
		var tb := Button.new()
		tb.name = "HelpTab_%s" % rid
		tb.text = rlbl
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			select_help_tab(rid)
		)
		tab_hb.add_child(tb)
		hud._help_tab_btns[rid] = tb

	hud._help_body_lbl = Label.new()
	hud._help_body_lbl.name = "HelpBodyLabel"
	hud._help_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	hud._help_body_lbl.add_theme_font_size_override("font_size", 14)
	hud._help_body_lbl.add_theme_color_override("font_color", Color(0.16, 0.26, 0.40))
	vb.add_child(hud._help_body_lbl)

	var close_btn := Button.new()
	close_btn.text = "CLOSE  (H / ESC)"
	UIStyle.style_button(close_btn, Color(0.16, 0.78, 0.56))
	close_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		hud.set_help_visible(false)
	)
	vb.add_child(close_btn)
	select_help_tab("skater")


func select_help_tab(role: String) -> void:
	hud._help_active_role = role
	for r in hud._help_tab_btns.keys():
		var b: Button = hud._help_tab_btns[r]
		var on: bool = (r == role)
		var col := Color(0.16, 0.72, 1.0) if r == "skater" else (Color(0.18, 0.78, 0.62) if r == "goalie" else (Color(0.42, 0.50, 0.72) if r == "spectator" else Color(0.22, 0.26, 0.36)))
		var tcol := Color(1.0, 0.88, 0.28) if (r == "referee" and on) else (Color.WHITE if on else Color(0.22, 0.32, 0.46))
		UIStyle.style_button(b, col if on else Color(0.84, 0.89, 0.95), tcol, 13)
	if hud._help_body_lbl == null:
		return
	var g_move := GameConfig.get_glyph("move")
	var g_look := GameConfig.get_glyph("look")
	var g_shoot := GameConfig.get_glyph("shoot")
	var g_dangle := GameConfig.get_glyph("free_stick")
	var g_poke := GameConfig.get_glyph("poke_check")
	var g_crouch := GameConfig.get_glyph("crouch")
	var g_high := GameConfig.get_glyph("aim_high_alt")
	var g_dash := GameConfig.get_glyph("dash")
	var g_pass := GameConfig.get_glyph("call_pass")
	var g_drop_p := GameConfig.get_glyph("drop_pass")
	var g_warn := GameConfig.get_glyph("warn")
	var g_cam := GameConfig.get_glyph("toggle_camera")
	var g_ref_drop := GameConfig.get_glyph("ref_drop")
	var g_ref_wheel := GameConfig.get_glyph("ref_wheel")
	var g_ref_nopen := GameConfig.get_glyph("ref_no_pen")
	var g_fo_draw := GameConfig.get_glyph("fo_draw")
	var g_fo_quick := GameConfig.get_glyph("fo_quick")
	var g_fo_tie := GameConfig.get_glyph("fo_tie")
	var mode_hdr := ("  (%s GLYPHS)" % GameConfig.get_controller_family_label().to_upper()) if GameConfig.using_controller else "  (KEYBOARD & MOUSE)"

	if role == "spectator":
		hud._help_body_lbl.text = "SPECTATOR CAMERA CONTROLS%s\n\n" % mode_hdr \
			+ "• Cycle Camera Mode: %s   (KB: [1] Broadcast  [2] Free  [3] 3rd  [4] 1st  [5] Top-Down)\n" % GameConfig.get_glyph("spec_cycle") \
			+ "• Free Camera (Arena-Bounded): %s to Look  |  %s to Fly\n" % [g_look, g_move] \
			+ "  %s: Ascend  |  %s: Descend  |  %s: Fast Fly\n" % [GameConfig.get_glyph("spec_up"), GameConfig.get_glyph("spec_down"), g_dash] \
			+ "• 1st & 3rd Person Player Follow: %s = Next Player  |  %s = Prev Player\n" % [GameConfig.get_glyph("spec_next"), GameConfig.get_glyph("spec_prev")] \
			+ "• Works in Bot-Only Matches, Custom Lobbies & Online / LAN Multiplayer!"
	elif role == "goalie":
		hud._help_body_lbl.text = "GOALIE CREASE CONTROLS%s\n\n" % mode_hdr \
			+ "• Skate Crease: %s  |  Look: %s\n" % [g_move, g_look] \
			+ "• Butterfly Crouch (Stick-on-Ice): Hold %s (+ Hold %s to Sweep!) — seals low ice (drains Stamina)\n" % [g_crouch, g_dangle] \
			+ "• Directional Dive: %s (spends Stamina to lunge across the crease!)\n" % g_high \
			+ "• Cover / Freeze Puck: %s (forces a whistle & faceoff when Referee is ON)\n" % (g_poke if GameConfig.using_controller else "F or Q") \
			+ "• Clear / Pass Puck: %s  |  Camera Toggle (1st/3rd): %s\n" % [g_shoot, g_cam] \
			+ "• Stamina Bar (Bottom-Right): Saves, dives & pressure drain it; below 25% you\n" \
			+ "  sweat profusely and actions feel laboured until stamina recharges!\n" \
			+ "• Proximity Voice Chat: Hold %s (Push-to-Talk)  |  %s (Mute Mic)" % [GameConfig.get_glyph("voice_ptt"), GameConfig.get_glyph("voice_mute")]
	elif role == "referee":
		hud._help_body_lbl.text = "REFEREE (REF MODE) CONTROLS%s\n\n" % mode_hdr \
			+ "• Skate: %s  |  Catch-Up Boost: %s (longer tank, smooth ramp)\n" % [g_move, g_dash] \
			+ "• Faceoff Hold: Move aim to fakeout  |  %s: Quick Fakeout  |  %s: Drop Puck\n" % [g_dangle, g_ref_drop] \
			+ "• Stoppages: Skate to puck to retrieve -> skate into the CORRECT faceoff circle!\n" \
			+ "  (Correct dot = +18% Authority; Wrong dot = reduced & slowed Authority!)\n" \
			+ "• Fair Faceoffs (Rule 76): Wait for lineup, or %s to Wave-Out Warn (35%% Auth -> +12%%) /\n" % g_dangle \
			+ "  Call Faceoff Violation Minor (65%% warned / 85%% blatant -> -45%% Auth), or %s Start As-Is!\n" % g_shoot \
			+ "• Calling Plays: Gold Spinning Reticle = Clean Seen (%s); Red Reticle = Blind Guess!\n" % g_shoot \
			+ "• Live Warnings (%s): Warn on an infraction or rough play WITHOUT stopping play to earn Authority!\n" % g_warn \
			+ "  Balance warnings & penalties — spamming either reduces its effectiveness!\n" \
			+ "• Confidence Boost: Press %s during an active call (-12%% Auth -> +35%% Confidence)\n" % g_dash \
			+ "• Sightline Calls: You can ONLY confirm-call plays you clearly see with a steady view!\n" \
			+ "• Manual Whistle (100%% Auth): Hold %s (1.0s) to raise whistle & stop play, then target\n" % g_poke \
			+ "  the offender with %s / %s (or %s for no penalty)!\n" % [g_shoot, g_ref_wheel, g_ref_nopen] \
			+ "• Manual Penalty Wheel (%s >= 55%% Auth): Different penalties cost 55%%-95%% Authority;\n" % g_ref_wheel \
			+ "  valid manual calls grant a fast Authority regen boost afterwards, incorrect calls don't!\n" \
			+ "• 5v5 Two-Ref Crew: Authority regen is halved; refs cannot interfere with each other's active calls.\n" \
			+ "• Proximity Voice Chat: Hold %s (Push-to-Talk)  |  %s (Mute Mic)" % [GameConfig.get_glyph("voice_ptt"), GameConfig.get_glyph("voice_mute")]
	else:
		hud._help_body_lbl.text = "SKATER CONTROLS%s\n\n" % mode_hdr \
			+ "• Skate & Carve: %s  |  Look: %s\n" % [g_move, g_look] \
			+ "• Charged Shot & One-Timers: Hold %s (charge faster when gliding/standing!)\n" % g_shoot \
			+ "• Cancel Charged Shot / Free-Stick Dangle: %s\n" % g_dangle \
			+ "• Poke Check: Quick-tap %s (without puck) or %s (watch feet to avoid Tripping!)\n" % [g_shoot, g_poke] \
			+ "• Crouch / Stick-on-Ice Block: Hold %s (+ Hold %s to Sweep!) — blocks lanes (drains Stamina)\n" % [g_crouch, g_dangle] \
			+ "• Aim High / Elevate Shot: Hold %s  |  Body Check: %s\n" % [g_high, g_dash] \
			+ "• Stamina Dial (Bottom-Right): Checks, shots & pokes spend Stamina (Drop Passes are free!)\n" \
			+ "• Drop Pass: %s  |  Call for Pass: %s  |  Camera: %s\n" % [g_drop_p, g_pass, g_cam] \
			+ "• Faceoff RPS (Watch the Ref's Hand!): %s = Draw Back  |  %s = Quick Win  |  %s = Tie-Up\n" % [g_fo_draw, g_fo_quick, g_fo_tie] \
			+ "• OpenXR VR: Left Stick Skate | Right Stick Snap-Turn | 2-Hand Swing or Trigger Shoot | Grip Check"


func build_game_over_overlay() -> void:
	hud._gameover_overlay = ColorRect.new()
	hud._gameover_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._gameover_overlay.color = Color(0.08, 0.16, 0.28, 0.62)
	hud._gameover_overlay.visible = false
	hud.add_child(hud._gameover_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._gameover_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(760, 0)
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.98), Color(1.0, 0.86, 0.28), 28, 6))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	hud._gameover_title = UIStyle.make_heading("BLUE BERRIES WIN!", 36, GameConfig.TEAM_COLORS[0])
	hud._gameover_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hud._gameover_title)

	hud._gameover_score = Label.new()
	hud._gameover_score.text = "FINAL SCORE: 5 - 3"
	hud._gameover_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud._gameover_score.add_theme_font_size_override("font_size", 22)
	hud._gameover_score.add_theme_color_override("font_color", Color(0.18, 0.28, 0.44))
	vb.add_child(hud._gameover_score)

	# Referee Report Card (shown when officiating in Ref Mode!)
	hud._gameover_ref_card = PanelContainer.new()
	hud._gameover_ref_card.name = "RefReportCard"
	hud._gameover_ref_card.visible = false
	var ref_sb := UIStyle.make_panel(Color(0.10, 0.14, 0.24, 0.96), Color(1.0, 0.84, 0.24), 14, 3)
	ref_sb.content_margin_left = 14
	ref_sb.content_margin_right = 14
	ref_sb.content_margin_top = 8
	ref_sb.content_margin_bottom = 8
	hud._gameover_ref_card.add_theme_stylebox_override("panel", ref_sb)
	vb.add_child(hud._gameover_ref_card)

	hud._gameover_ref_lbl = Label.new()
	hud._gameover_ref_lbl.name = "RefReportLabel"
	hud._gameover_ref_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud._gameover_ref_lbl.add_theme_font_size_override("font_size", 13)
	hud._gameover_ref_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.44))
	hud._gameover_ref_card.add_child(hud._gameover_ref_lbl)

	# Post-Game Box Score (Blue vs Peach player stat tables)
	hud._gameover_stats_box = VBoxContainer.new()
	hud._gameover_stats_box.name = "PostGameBoxScore"
	hud._gameover_stats_box.add_theme_constant_override("separation", 8)
	hud._gameover_stats_box.visible = false
	vb.add_child(hud._gameover_stats_box)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vb.add_child(btn_row)

	hud._rematch_btn = Button.new()
	hud._rematch_btn.text = "REMATCH!"
	hud._rematch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(hud._rematch_btn, Color(0.16, 0.82, 0.56))
	hud._rematch_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("faceoff", -2.0)
		hud.rematch_requested.emit()
	)
	btn_row.add_child(hud._rematch_btn)

	hud._gameover_lobby_btn = Button.new()
	hud._gameover_lobby_btn.text = "RETURN TO LOBBY"
	hud._gameover_lobby_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(hud._gameover_lobby_btn, Color(0.22, 0.72, 1.0))
	hud._gameover_lobby_btn.pressed.connect(func() -> void:
		if NetworkManager.is_online and not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		hud.lobby_requested.emit()
	)
	btn_row.add_child(hud._gameover_lobby_btn)

	var menu_btn := Button.new()
	menu_btn.text = "MAIN MENU"
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(menu_btn, Color(1.0, 0.42, 0.54))
	menu_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		request_main_menu_with_confirm()
	)
	btn_row.add_child(menu_btn)


var _host_exit_confirm_panel: ColorRect = null


func request_main_menu_with_confirm() -> void:
	if not (NetworkManager.is_host and NetworkManager.is_online):
		hud.menu_requested.emit()
		return
	show_host_exit_confirm()


func show_host_exit_confirm() -> void:
	if _host_exit_confirm_panel == null or not is_instance_valid(_host_exit_confirm_panel):
		_host_exit_confirm_panel = ColorRect.new()
		_host_exit_confirm_panel.name = "HostExitConfirmOverlay"
		_host_exit_confirm_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_host_exit_confirm_panel.color = Color(0.06, 0.10, 0.18, 0.72)
		_host_exit_confirm_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		hud.add_child(_host_exit_confirm_panel)

		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_host_exit_confirm_panel.add_child(cc)

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(460, 0)
		card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.98, 0.99, 1.0, 0.98), Color(1.0, 0.36, 0.46), 24, 5))
		cc.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 14)
		card.add_child(vb)

		var hdr := UIStyle.make_heading("CLOSE MATCH FOR EVERYONE?", 24, Color(0.92, 0.24, 0.36))
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(hdr)

		var body := Label.new()
		body.text = "You are the match host. Returning to the Main Menu will close this match and disconnect all players."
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
			_host_exit_confirm_panel.visible = false
		)
		btn_hb.add_child(cancel_btn)

		var confirm_btn := Button.new()
		confirm_btn.text = "CLOSE MATCH & EXIT"
		confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(confirm_btn, Color(0.95, 0.28, 0.38), Color.WHITE, 15)
		confirm_btn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop", -2.0, 0.85)
			_host_exit_confirm_panel.visible = false
			hud.menu_requested.emit()
		)
		btn_hb.add_child(confirm_btn)

	_host_exit_confirm_panel.visible = true
	_host_exit_confirm_panel.move_to_front()


func populate_postgame_stats(summary: Dictionary) -> void:
	if hud._gameover_stats_box != null:
		for c in hud._gameover_stats_box.get_children():
			c.queue_free()
		var blue_rows: Array = summary.get("blue", [])
		var coral_rows: Array = summary.get("coral", [])
		if not blue_rows.is_empty() or not coral_rows.is_empty():
			var cols_hb := HBoxContainer.new()
			cols_hb.add_theme_constant_override("separation", 14)
			hud._gameover_stats_box.add_child(cols_hb)
			cols_hb.add_child(build_team_stats_card("BLUE BERRIES", GameConfig.TEAM_COLORS[0], blue_rows))
			cols_hb.add_child(build_team_stats_card("PEACH POPS", GameConfig.TEAM_COLORS[1], coral_rows))
			hud._gameover_stats_box.visible = true
		else:
			hud._gameover_stats_box.visible = false

	if hud._gameover_ref_card != null and hud._gameover_ref_lbl != null:
		var rr: Dictionary = summary.get("ref_report", {})
		if not rr.is_empty() and bool(rr.get("enabled", false)):
			var grade := str(rr.get("grade", "B"))
			var acc := int(rr.get("accuracy_pct", 100))
			var good := int(rr.get("good_calls", 0))
			var blind := int(rr.get("blind_guesses_won", 0))
			var bad := int(rr.get("bad_calls", 0))
			var missed := int(rr.get("missed_calls", 0))
			var peak := int(rr.get("peak_authority_pct", 0))
			var warns := int(rr.get("warnings_issued", 0))
			var boosts := int(rr.get("boosts_used", 0))
			var hits := int(rr.get("puck_hits", 0))
			hud._gameover_ref_lbl.text = "REFEREE REPORT CARD   •   GRADE: %s   (%d%% ACCURACY)\nGood Calls: %d (Blind Guesses: %d)   •   Live Warnings: %d   •   Bad Calls: %d   •   Missed: %d\nPeak Authority: %d%%   •   Confidence Boosts: %d   •   Hit by Puck: %d" % [
				grade, acc, good, blind, warns, bad, missed, peak, boosts, hits
			]
			hud._gameover_ref_card.visible = true
		else:
			hud._gameover_ref_card.visible = false


func build_team_stats_card(team_title: String, accent: Color, rows: Array) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UIStyle.make_panel(Color(0.96, 0.98, 1.0, 0.98), accent, 14, 2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = team_title
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", accent.darkened(0.15))
	vb.add_child(hdr)

	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 3)
	vb.add_child(grid)

	var headers := ["PLAYER", "G", "A", "SOG", "HIT", "SV", "FO", "PIM"]
	for h in headers:
		var hl := Label.new()
		hl.text = h
		if h == "PLAYER":
			hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			hl.custom_minimum_size = Vector2(28, 0)
		hl.add_theme_font_size_override("font_size", 11)
		hl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))
		grid.add_child(hl)

	for r in rows:
		var pname := str(r.get("name", "Skater"))
		if bool(r.get("goalie", false)) and pname.length() > 15:
			pname = pname.substr(0, 15)
		var fo_tot := int(r.get("fo_total", 0))
		var fo_str := "%d/%d" % [int(r.get("fo_wins", 0)), fo_tot] if fo_tot > 0 else "-"
		var vals := [
			pname,
			str(int(r.get("goals", 0))),
			str(int(r.get("assists", 0))),
			str(int(r.get("shots", 0))),
			str(int(r.get("hits", 0))),
			str(int(r.get("saves", 0))) if bool(r.get("goalie", false)) or int(r.get("saves", 0)) > 0 else "-",
			fo_str,
			str(int(r.get("pim", 0))),
		]
		var is_local_row := bool(r.get("is_local", false))
		for i in range(vals.size()):
			var vl := Label.new()
			vl.text = vals[i]
			if i == 0:
				vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				vl.clip_text = true
				vl.custom_minimum_size = Vector2(118, 0)
			else:
				vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				vl.custom_minimum_size = Vector2(28, 0)
			vl.add_theme_font_size_override("font_size", 12)
			vl.add_theme_color_override("font_color", accent.darkened(0.28) if is_local_row else Color(0.14, 0.22, 0.34))
			grid.add_child(vl)
	return card
