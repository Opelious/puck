extends Control

signal start_match_requested()
signal leave_requested()

var _code_label: Label
var _blue_list: VBoxContainer
var _coral_list: VBoxContainer
var _spec_list: VBoxContainer
var _start_btn: Button
var _bots_btn: Button
var _goalies_btn: Button
var _diff_btn: Button
var _score_btn: Button
var _time_btn: Button
var _copy_feedback: Label
var _my_color_idx: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	NetworkManager.room_updated.connect(_on_room_updated)
	_refresh_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.74, 0.92, 1.0)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 18)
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

	var copy_btn := Button.new()
	copy_btn.text = "COPY CODE"
	UIStyle.style_button(copy_btn, Color(0.22, 0.82, 0.64), Color.WHITE, 16)
	copy_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		DisplayServer.clipboard_set(NetworkManager.room_code)
		_copy_feedback.text = "Copied!"
	)
	top_hb.add_child(copy_btn)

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
		leave_requested.emit()
	)
	top_hb.add_child(leave_btn)

	# MIDDLE: Team Columns + Match Settings
	var mid_hb := HBoxContainer.new()
	mid_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_hb.add_theme_constant_override("separation", 20)
	root_vb.add_child(mid_hb)

	# Blue Berries column
	_blue_list = _make_team_column(mid_hb, "BLUE BERRIES", GameConfig.TEAM_COLORS[0], GameConfig.TEAM_BLUE)
	# Peach Pops column
	_coral_list = _make_team_column(mid_hb, "PEACH POPS", GameConfig.TEAM_COLORS[1], GameConfig.TEAM_CORAL)

	# Right Column: Settings + Spectators + Helmet Color
	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(340, 0)
	side_panel.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.95), Color.WHITE, 24, 4))
	mid_hb.add_child(side_panel)

	var side_vb := VBoxContainer.new()
	side_vb.add_theme_constant_override("separation", 10)
	side_panel.add_child(side_vb)

	side_vb.add_child(UIStyle.make_heading("MATCH RULES", 24, Color(0.18, 0.28, 0.44)))

	_bots_btn = Button.new()
	UIStyle.style_button(_bots_btn, Color(0.24, 0.72, 1.0), Color.WHITE, 14)
	_bots_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var cur := int(GameConfig.match_settings.get("bots_per_team", 1))
		GameConfig.match_settings["bots_per_team"] = (cur + 1) % 4
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_bots_btn)

	_goalies_btn = Button.new()
	UIStyle.style_button(_goalies_btn, Color(0.24, 0.82, 0.64), Color.WHITE, 14)
	_goalies_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		GameConfig.match_settings["goalie_bots"] = not bool(GameConfig.match_settings.get("goalie_bots", true))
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
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_diff_btn)

	_score_btn = Button.new()
	UIStyle.style_button(_score_btn, Color(1.0, 0.68, 0.24), Color.WHITE, 14)
	_score_btn.pressed.connect(func() -> void:
		if not NetworkManager.is_host:
			return
		SoundSynth.play_sfx("ui_pop")
		var opts := [3, 5, 7, 10]
		var idx := opts.find(int(GameConfig.match_settings.get("score_limit", 5)))
		GameConfig.match_settings["score_limit"] = opts[(idx + 1) % opts.size()]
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
		NetworkManager.update_room_settings(GameConfig.match_settings, false)
	)
	side_vb.add_child(_time_btn)

	var helmet_btn := Button.new()
	helmet_btn.text = "SWAP HELMET COLOR"
	UIStyle.style_button(helmet_btn, Color(0.95, 0.78, 0.22), Color(0.16, 0.24, 0.36), 14)
	helmet_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		_my_color_idx = (_my_color_idx + 1) % GameConfig.AVATAR_ACCESSORY_PALETTE.size()
		var me := NetworkManager.get_local_player_entry()
		NetworkManager.set_local_meta(int(me.get("team", 0)), true, _my_color_idx)
	)
	side_vb.add_child(helmet_btn)

	var spec_btn := Button.new()
	spec_btn.text = "SPECTATE MATCH"
	UIStyle.style_button(spec_btn, Color(0.56, 0.66, 0.8), Color.WHITE, 14)
	spec_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		NetworkManager.set_local_meta(GameConfig.TEAM_SPECTATOR, true, _my_color_idx)
	)
	side_vb.add_child(spec_btn)

	_spec_list = VBoxContainer.new()
	side_vb.add_child(_spec_list)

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
	card.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(1, 1, 1, 0.95), col, 24, 5))
	parent.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := UIStyle.make_heading(team_title, 26, col)
	vb.add_child(hdr)

	var join_btn := Button.new()
	join_btn.text = "JOIN " + team_title
	UIStyle.style_button(join_btn, col, Color.WHITE, 14)
	join_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		NetworkManager.set_local_meta(team_idx, true, _my_color_idx)
	)
	vb.add_child(join_btn)

	var list := VBoxContainer.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	vb.add_child(list)
	return list


func _on_room_updated(_players: Array, _settings: Dictionary, in_match: bool) -> void:
	if in_match and not NetworkManager.is_host:
		start_match_requested.emit()
		return
	_refresh_ui()


func _refresh_ui() -> void:
	_code_label.text = "ROOM: " + (NetworkManager.room_code if not NetworkManager.room_code.is_empty() else "SOLO")

	for box in [_blue_list, _coral_list, _spec_list]:
		for c in box.get_children():
			c.queue_free()

	for p in NetworkManager.room_players:
		var team := int(p.get("team", 0))
		var pname := str(p.get("name", "Skater"))
		if bool(p.get("isHost", false)):
			pname += "  ★"
		if int(p.get("peerId", -1)) == NetworkManager.local_peer_id:
			pname += " (YOU)"

		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.95, 0.98, 1.0), GameConfig.get_team_color(team), 14, 2))
		var lbl := Label.new()
		lbl.text = pname
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color(0.14, 0.22, 0.36))
		pill.add_child(lbl)

		if team == GameConfig.TEAM_BLUE:
			_blue_list.add_child(pill)
		elif team == GameConfig.TEAM_CORAL:
			_coral_list.add_child(pill)
		else:
			_spec_list.add_child(pill)

	# Show preview badges for configured AI bots
	var bots := int(GameConfig.match_settings.get("bots_per_team", 1))
	var goalies := bool(GameConfig.match_settings.get("goalie_bots", true))
	for i in range(bots):
		_add_bot_preview(_blue_list, "Skater Bot #%d" % (i + 1))
		_add_bot_preview(_coral_list, "Skater Bot #%d" % (i + 1))
	if goalies:
		_add_bot_preview(_blue_list, "Goalie Bot (Crease)")
		_add_bot_preview(_coral_list, "Goalie Bot (Crease)")

	var diff_names := ["Chill", "Pro", "Sweaty"]
	var diff_idx := clampi(int(GameConfig.match_settings.get("bot_difficulty", 1)), 0, 2)
	_bots_btn.text = "Skater Bots / Team: %d" % bots
	_goalies_btn.text = "Goalie Bots: %s" % ("ON" if goalies else "OFF")
	_diff_btn.text = "Bot Skill: %s" % diff_names[diff_idx]
	_score_btn.text = "Play to Score: %d" % int(GameConfig.match_settings.get("score_limit", 5))
	_time_btn.text = "Match Clock: %d min" % int(GameConfig.match_settings.get("match_minutes", 4))

	_start_btn.disabled = not NetworkManager.is_host
	_start_btn.text = "DROP THE PUCK!  (START MATCH)" if NetworkManager.is_host else "WAITING FOR HOST TO START..."


func _add_bot_preview(container: VBoxContainer, text: String) -> void:
	var lbl := Label.new()
	lbl.text = "  + [BOT] " + text
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.42, 0.52, 0.66))
	container.add_child(lbl)
