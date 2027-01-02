extends Node

const TrainingCatalogScript := preload("res://scripts/game/TrainingCatalog.gd")

var _current_view: Node = null


func _ready() -> void:
	NetworkManager.room_ready.connect(_on_room_ready)
	NetworkManager.disconnected.connect(_on_network_disconnected)
	show_main_menu()


func _clear_view() -> void:
	XRManager.clear_vr_menu_stage()
	if _current_view != null and is_instance_valid(_current_view):
		remove_child(_current_view)
		_current_view.queue_free()
		_current_view = null


func show_main_menu(status_msg: String = "") -> void:
	_clear_view()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var menu_script: GDScript = load("res://scripts/ui/MainMenu.gd")
	var menu: Control = menu_script.new()
	menu.name = "MainMenu"
	if XRManager.is_vr_active():
		var stage := XRManager.build_vr_menu_stage(menu)
		add_child(stage)
		_current_view = stage
	else:
		add_child(menu)
		_current_view = menu

	menu.solo_play_requested.connect(func(role: String) -> void:
		NetworkManager.start_offline_session()
		GameConfig.match_settings["solo_role"] = role
		GameConfig.match_settings["team_size"] = 3
		GameConfig.match_settings["fill_bots"] = true
		GameConfig.match_settings["goalie_bots"] = true
		if role == "referee":
			NetworkManager.set_local_meta(GameConfig.TEAM_REFEREE, true, 0, false)
			GameConfig.match_settings["mode"] = "ref_mode"
			GameConfig.match_settings["bots_per_team"] = 3
			GameConfig.match_settings["ref_enabled"] = true
			GameConfig.match_settings["penalties"] = true
		elif role == "spectator":
			NetworkManager.set_local_meta(GameConfig.TEAM_SPECTATOR, true, 0, false)
			GameConfig.match_settings["mode"] = "spectate"
			GameConfig.match_settings["bots_per_team"] = 3
		elif role == "goalie":
			NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0, true)
			GameConfig.match_settings["mode"] = "quick"
			GameConfig.match_settings["bots_per_team"] = 3
		else:
			NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0, false)
			GameConfig.match_settings["mode"] = "quick"
			GameConfig.match_settings["bots_per_team"] = 2
		show_match()
	)
	menu.practice_requested.connect(func(drill_id: String) -> void:
		NetworkManager.start_offline_session()
		GameConfig.match_settings["mode"] = "practice"
		GameConfig.match_settings["practice_drill"] = drill_id
		GameConfig.match_settings["bots_per_team"] = 0
		GameConfig.match_settings["goalie_bots"] = true
		if drill_id == "ref_practice":
			NetworkManager.set_local_meta(GameConfig.TEAM_REFEREE, true, 0)
			GameConfig.match_settings["solo_role"] = "referee"
		elif drill_id == "goalie_drill":
			NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0)
			GameConfig.match_settings["solo_role"] = "goalie"
		else:
			NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0)
			GameConfig.match_settings["solo_role"] = "skater"
		show_match()
	)
	menu.training_requested.connect(func(track_id: String, lesson_idx: int) -> void:
		NetworkManager.start_offline_session()
		var lesson: Dictionary = TrainingCatalogScript.get_lesson(track_id, lesson_idx)
		var role := str(lesson.get("role", "skater"))
		GameConfig.match_settings["mode"] = "training"
		GameConfig.match_settings["training_track"] = track_id
		GameConfig.match_settings["training_lesson_idx"] = lesson_idx
		GameConfig.match_settings["solo_role"] = role
		GameConfig.match_settings["skip_intro"] = true
		if role == "referee":
			NetworkManager.set_local_meta(GameConfig.TEAM_REFEREE, true, 0, false)
		elif role == "goalie":
			NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0, true)
		else:
			NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0, false)
		show_match()
	)
	menu.solo_lobby_requested.connect(func() -> void:
		NetworkManager.start_offline_session()
		NetworkManager.set_local_meta(GameConfig.TEAM_BLUE, true, 0)
		GameConfig.match_settings["mode"] = "quick"
		GameConfig.match_settings["solo_role"] = "skater"
		show_lobby()
	)

	if not status_msg.is_empty():
		menu.set_status(status_msg, Color(1.0, 0.36, 0.48))


func show_lobby() -> void:
	_clear_view()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var lobby_script: GDScript = load("res://scripts/ui/LobbyUI.gd")
	var lobby: Control = lobby_script.new()
	lobby.name = "LobbyUI"
	if XRManager.is_vr_active():
		var stage := XRManager.build_vr_menu_stage(lobby)
		add_child(stage)
		_current_view = stage
	else:
		add_child(lobby)
		_current_view = lobby

	lobby.start_match_requested.connect(func() -> void:
		if NetworkManager.is_host:
			NetworkManager.update_room_settings(GameConfig.match_settings, true)
		show_match()
	)
	lobby.leave_requested.connect(func() -> void:
		NetworkManager.leave_room(NetworkManager.is_host)
		show_main_menu()
	)


func show_match() -> void:
	_clear_view()
	var match_script: GDScript = load("res://scripts/game/MatchController.gd")
	var mc: MatchController = match_script.new()
	mc.name = "MatchController"
	add_child(mc)
	_current_view = mc

	mc.return_to_lobby_requested.connect(func() -> void:
		if NetworkManager.is_host and NetworkManager.is_online:
			NetworkManager.update_room_settings(GameConfig.match_settings, false)
		show_lobby()
	)
	mc.return_to_menu_requested.connect(func() -> void:
		NetworkManager.leave_room(NetworkManager.is_host)
		show_main_menu()
	)


func _on_room_ready(_code: String, _peer_id: int, _is_host: bool) -> void:
	if NetworkManager.room_in_match:
		show_match()
	else:
		show_lobby()


func _on_network_disconnected() -> void:
	var reason := NetworkManager.last_disconnect_reason
	NetworkManager.last_disconnect_reason = ""
	if reason.is_empty():
		reason = "Disconnected from LAN room." if NetworkManager.last_was_lan else "Disconnected from online room."
	show_main_menu(reason)
