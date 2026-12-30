extends Node

var _current_view: Node = null


func _ready() -> void:
	NetworkManager.room_ready.connect(_on_room_ready)
	NetworkManager.disconnected.connect(_on_network_disconnected)
	show_main_menu()


func _clear_view() -> void:
	if _current_view != null and is_instance_valid(_current_view):
		_current_view.queue_free()
		_current_view = null


func show_main_menu(status_msg: String = "") -> void:
	_clear_view()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var menu_script: GDScript = load("res://scripts/ui/MainMenu.gd")
	var menu: Control = menu_script.new()
	menu.name = "MainMenu"
	add_child(menu)
	_current_view = menu

	menu.quick_play_requested.connect(func(bots_per_team: int, goalies: bool) -> void:
		NetworkManager.start_offline_session()
		GameConfig.match_settings["mode"] = "quick"
		GameConfig.match_settings["bots_per_team"] = bots_per_team
		GameConfig.match_settings["goalie_bots"] = goalies
		show_match()
	)
	menu.free_skate_requested.connect(func() -> void:
		NetworkManager.start_offline_session()
		GameConfig.match_settings["mode"] = "free_skate"
		GameConfig.match_settings["bots_per_team"] = 0
		GameConfig.match_settings["goalie_bots"] = true
		show_match()
	)
	menu.solo_lobby_requested.connect(func() -> void:
		NetworkManager.start_offline_session()
		GameConfig.match_settings["mode"] = "quick"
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
	add_child(lobby)
	_current_view = lobby

	lobby.start_match_requested.connect(func() -> void:
		if NetworkManager.is_host:
			NetworkManager.update_room_settings(GameConfig.match_settings, true)
		show_match()
	)
	lobby.leave_requested.connect(func() -> void:
		NetworkManager.leave_room()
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
		NetworkManager.leave_room()
		show_main_menu()
	)


func _on_room_ready(_code: String, _peer_id: int, _is_host: bool) -> void:
	if NetworkManager.room_in_match:
		show_match()
	else:
		show_lobby()


func _on_network_disconnected() -> void:
	show_main_menu("Disconnected from online room.")
