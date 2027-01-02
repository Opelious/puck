extends Control

signal start_match_requested()
signal leave_requested()

var _code_label: Label
var _copy_btn: Button
var _blue_list: VBoxContainer
var _coral_list: VBoxContainer
var _ref_column: PanelContainer
var _ref_hdr: Label
var _ref_list: VBoxContainer
var _spec_list: VBoxContainer
var _start_btn: Button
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
var _my_color_idx: int = 0
var _host_leave_confirm: ColorRect = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	NetworkManager.room_updated.connect(_on_room_updated)
	_refresh_ui()
	if _start_btn != null and not _start_btn.disabled:
		_start_btn.call_deferred("grab_focus")
	elif _copy_btn != null:
		_copy_btn.call_deferred("grab_focus")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		SoundSynth.play_sfx("ui_pop", -3.0, 0.92)
		if _host_leave_confirm != null and is_instance_valid(_host_leave_confirm) and _host_leave_confirm.visible:
			_host_leave_confirm.visible = false
		else:
			_request_leave_lobby()
		get_viewport().set_input_as_handled()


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

	var helmet_btn := Button.new()
	helmet_btn.text = "SWAP HELMET COLOR"
	UIStyle.style_button(helmet_btn, Color(0.95, 0.78, 0.22), Color(0.16, 0.24, 0.36), 14)
	helmet_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_my_color_idx = (_my_color_idx + 1) % GameConfig.AVATAR_ACCESSORY_PALETTE.size()
		GameConfig.helmet_color_index = _my_color_idx
		GameConfig.save_settings()
		var me := NetworkManager.get_local_player_entry()
		NetworkManager.set_local_meta(int(me.get("team", 0)), true, _my_color_idx, bool(me.get("isGoalie", false)))
	)
	side_vb.add_child(helmet_btn)

	var spec_btn := Button.new()
	spec_btn.text = "SPECTATE MATCH (UNLIMITED)"
	UIStyle.style_button(spec_btn, Color(0.56, 0.66, 0.8), Color.WHITE, 14)
	spec_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		NetworkManager.set_local_meta(GameConfig.TEAM_SPECTATOR, true, _my_color_idx, false)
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

	# BOTTOM: Start Button
	_start_btn = Button.new()
	_start_btn.text = "DROP THE PUCK!  (START MATCH)"
	_start_btn.custom_minimum_size = Vector2(0, 58)
	UIStyle.style_button(_start_btn, Color(0.14, 0.8, 0.54), Color.WHITE, 22)
	_start_btn.add_theme_font_size_override("font_size", 24)
	_start_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("faceoff", -2.0)
		start_match_requested.emit()
	)
	root_vb.add_child(_start_btn)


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
		NetworkManager.set_local_meta(team_idx, true, _my_color_idx, false)
	)
	join_hb.add_child(join_btn)

	var join_g_btn := Button.new()
	join_g_btn.text = "GOALIE"
	join_g_btn.clip_text = true
	join_g_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(join_g_btn, col.darkened(0.22), Color.WHITE, 13)
	join_g_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		NetworkManager.set_local_meta(team_idx, true, _my_color_idx, true)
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
		NetworkManager.set_local_meta(GameConfig.TEAM_REFEREE, true, _my_color_idx, false)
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
		start_match_requested.emit()
		return
	_refresh_ui()


func _refresh_ui() -> void:
	if NetworkManager.is_lan:
		_code_label.text = "LAN: " + NetworkManager.room_code
		if _copy_btn != null:
			_copy_btn.text = "COPY IP"
	else:
		_code_label.text = "ROOM: " + (NetworkManager.room_code if not NetworkManager.room_code.is_empty() else "SOLO")
		if _copy_btn != null:
			_copy_btn.text = "COPY CODE"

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
	for p in NetworkManager.room_players:
		var team := int(p.get("team", 0))
		var is_g := bool(p.get("isGoalie", false))
		var pname := str(p.get("name", "Skater"))
		if is_g and (team == GameConfig.TEAM_BLUE or team == GameConfig.TEAM_CORAL):
			pname = "[G] " + pname
		if bool(p.get("isHost", false)):
			pname += "  ★"
		if int(p.get("peerId", -1)) == NetworkManager.local_peer_id:
			pname += " (YOU)"

		var peer_id := int(p.get("peerId", -1))
		var pill := PanelContainer.new()
		var pill_border := Color(0.92, 0.72, 0.16) if team == GameConfig.TEAM_REFEREE else GameConfig.get_team_color(team)
		pill.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.95, 0.98, 1.0), pill_border, 14, 2))
		var row_hb := HBoxContainer.new()
		row_hb.add_theme_constant_override("separation", 6)
		pill.add_child(row_hb)
		var lbl := Label.new()
		lbl.text = pname
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", Color(0.14, 0.22, 0.36))
		row_hb.add_child(lbl)

		if NetworkManager.is_host and ref_enabled:
			var is_ref_peer := (team == GameConfig.TEAM_REFEREE)
			var ref_slots_full := (not is_ref_peer) and (existing_refs >= max_refs)
			var assign_btn := Button.new()
			assign_btn.text = "UNREF" if is_ref_peer else ("REFS FULL" if ref_slots_full else "MAKE REF")
			assign_btn.disabled = ref_slots_full
			UIStyle.style_button(assign_btn, Color(0.86, 0.36, 0.32) if is_ref_peer else Color(0.20, 0.24, 0.34), Color(1.0, 0.90, 0.36) if not is_ref_peer else Color.WHITE, 11)
			assign_btn.pressed.connect(func() -> void:
				if NetworkManager.host_assign_ref(peer_id, not is_ref_peer):
					SoundSynth.play_sfx("whistle" if not is_ref_peer else "ui_pop", -6.0, 1.1)
			)
			row_hb.add_child(assign_btn)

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
			lbl.text = "[REF %d] " % ref_humans + pname
			_ref_list.add_child(pill)
		else:
			spec_humans += 1
			lbl.text = "[SPEC] " + pname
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

	_start_btn.disabled = not NetworkManager.is_host
	_start_btn.text = "DROP THE PUCK!  (START MATCH)" if NetworkManager.is_host else "WAITING FOR HOST TO START..."


func _add_bot_preview(container: VBoxContainer, text: String) -> void:
	var lbl := Label.new()
	lbl.text = "  + [BOT] " + text
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))
	container.add_child(lbl)
