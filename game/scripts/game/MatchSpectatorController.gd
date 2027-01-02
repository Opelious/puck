class_name MatchSpectatorController
extends RefCounted

# Spectator camera views (broadcast, free cam, 3rd person, 1st person, top-down), input, and HUD sync.

var mc


func _init(controller) -> void:
	mc = controller


func clamp_spectator_free_pos(pos: Vector3) -> Vector3:
	# Strictly keep Free Camera inside the indoor small hockey arena building (never out of bounds!)
	var cx := clampf(pos.x, -27.8, 27.8)
	var cz := clampf(pos.z, -38.8, 38.8)
	var roof_y := lerpf(14.6, 10.2, clampf(absf(cx) / 27.8, 0.0, 1.0))
	var cy := clampf(pos.y, 0.65, roof_y)
	return Vector3(cx, cy, cz)


func get_spectator_targets() -> Array[Node3D]:
	var targets: Array[Node3D] = []
	for s in mc._skaters_cache:
		var pc := s as PlayerController
		if pc != null and is_instance_valid(pc):
			targets.append(pc)
	for r_node in mc.referees:
		if r_node != null and is_instance_valid(r_node):
			targets.append(r_node)
	return targets


func get_current_spectator_target() -> Node3D:
	var targets := get_spectator_targets()
	if targets.is_empty():
		return null
	mc._spec_target_idx = posmod(mc._spec_target_idx, targets.size())
	return targets[mc._spec_target_idx]


func clear_spectator_fp_hide() -> void:
	if mc._spec_fp_hidden_node == null or not is_instance_valid(mc._spec_fp_hidden_node):
		mc._spec_fp_hidden_node = null
		return
	if mc._spec_fp_hidden_node is PlayerController:
		var pc := mc._spec_fp_hidden_node as PlayerController
		if pc.avatar != null:
			pc.avatar.set_first_person(false)
	elif mc._spec_fp_hidden_node.has_method("_set_first_person_visuals"):
		mc._spec_fp_hidden_node.call("_set_first_person_visuals", false)
	mc._spec_fp_hidden_node = null


func apply_spectator_fp_hide(target: Node3D) -> void:
	if target == mc._spec_fp_hidden_node:
		return
	clear_spectator_fp_hide()
	if target == null or not is_instance_valid(target):
		return
	if target is PlayerController:
		var pc := target as PlayerController
		if pc.avatar != null:
			pc.avatar.set_first_person(true)
			mc._spec_fp_hidden_node = target
	elif target.has_method("_set_first_person_visuals"):
		target.call("_set_first_person_visuals", true)
		mc._spec_fp_hidden_node = target


func set_spectator_view(view_idx: int) -> void:
	var next_view := posmod(view_idx, 5)
	if next_view != mc.SpectatorView.PLAYER_FIRST:
		clear_spectator_fp_hide()
	if next_view == mc.SpectatorView.FREE_CAM and mc.spectator_view != mc.SpectatorView.FREE_CAM and mc.spectator_camera != null:
		# Initialize Free Cam smoothly from the current camera transform (clamped inside arena!)
		mc._spec_free_pos = clamp_spectator_free_pos(mc.spectator_camera.global_position)
		var fwd: Vector3 = -mc.spectator_camera.global_transform.basis.z
		mc._spec_free_yaw = atan2(-fwd.x, -fwd.z)
		mc._spec_free_pitch = clampf(asin(clampf(fwd.y, -0.98, 0.98)), -1.42, 1.42)
	mc.spectator_view = next_view
	SoundSynth.play_sfx("cam_toggle", -2.0, 1.04)
	update_spectator_hud()


func cycle_spectator_view(dir: int = 1) -> void:
	set_spectator_view(mc.spectator_view + dir)


func cycle_spectator_target(dir: int = 1) -> void:
	var targets := get_spectator_targets()
	if targets.is_empty():
		return
	mc._spec_target_idx = posmod(mc._spec_target_idx + dir, targets.size())
	if mc.spectator_view == mc.SpectatorView.PLAYER_FIRST:
		apply_spectator_fp_hide(targets[mc._spec_target_idx])
	SoundSynth.play_sfx("cam_toggle", -3.0, 1.12 if dir > 0 else 0.92)
	update_spectator_hud()


func handle_spectator_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion and mc.spectator_view == mc.SpectatorView.FREE_CAM:
		if DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm := event as InputEventMouseMotion
			var sens := 0.0024 * GameConfig.mouse_sensitivity
			var y_sign := 1.0 if GameConfig.invert_y else -1.0
			mc._spec_free_yaw -= mm.relative.x * sens
			mc._spec_free_pitch = clampf(mc._spec_free_pitch + mm.relative.y * sens * y_sign, -1.42, 1.42)
			return true
	elif event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo:
			match ek.physical_keycode:
				KEY_1:
					set_spectator_view(mc.SpectatorView.BROADCAST)
					return true
				KEY_2:
					set_spectator_view(mc.SpectatorView.FREE_CAM)
					return true
				KEY_3:
					set_spectator_view(mc.SpectatorView.PLAYER_THIRD)
					return true
				KEY_4:
					set_spectator_view(mc.SpectatorView.PLAYER_FIRST)
					return true
				KEY_5:
					set_spectator_view(mc.SpectatorView.TOP_DOWN)
					return true
				KEY_C, KEY_V:
					cycle_spectator_view(1)
					return true
				KEY_TAB, KEY_RIGHT:
					if mc.spectator_view == mc.SpectatorView.PLAYER_THIRD or mc.spectator_view == mc.SpectatorView.PLAYER_FIRST:
						cycle_spectator_target(1)
						return true
				KEY_LEFT:
					if mc.spectator_view == mc.SpectatorView.PLAYER_THIRD or mc.spectator_view == mc.SpectatorView.PLAYER_FIRST:
						cycle_spectator_target(-1)
						return true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mc.spectator_view == mc.SpectatorView.PLAYER_THIRD or mc.spectator_view == mc.SpectatorView.PLAYER_FIRST):
			if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.window_is_focused():
				mc._set_mouse_captured(true)
			if mb.button_index == MOUSE_BUTTON_LEFT:
				cycle_spectator_target(1)
				return true
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				cycle_spectator_target(-1)
				return true
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_Y or jb.button_index == JOY_BUTTON_RIGHT_STICK:
				cycle_spectator_view(1)
				return true
			elif jb.button_index == JOY_BUTTON_RIGHT_SHOULDER and (mc.spectator_view == mc.SpectatorView.PLAYER_THIRD or mc.spectator_view == mc.SpectatorView.PLAYER_FIRST):
				cycle_spectator_target(1)
				return true
			elif jb.button_index == JOY_BUTTON_LEFT_SHOULDER and (mc.spectator_view == mc.SpectatorView.PLAYER_THIRD or mc.spectator_view == mc.SpectatorView.PLAYER_FIRST):
				cycle_spectator_target(-1)
				return true
	return false


func step_spectator_camera(delta: float) -> void:
	if mc.spectator_camera == null or not is_instance_valid(mc.spectator_camera):
		return
	if not mc.spectator_camera.current and not mc._replay_active and not mc._intro_active:
		mc.spectator_camera.current = true
		if mc._spectator_listener != null and DisplayServer.get_name() != "headless":
			mc._spectator_listener.make_current()

	var ppos: Vector3 = mc.puck.global_position if (mc.puck != null and is_instance_valid(mc.puck)) else Vector3.ZERO

	match mc.spectator_view:
		mc.SpectatorView.BROADCAST:
			clear_spectator_fp_hide()
			var target_cam := clamp_spectator_free_pos(Vector3(19.2, 10.4, clampf(ppos.z * 0.42, -13.5, 13.5)))
			var target_look := Vector3(clampf(ppos.x * 0.55, -10.0, 10.0), 0.9, clampf(ppos.z * 0.85, -24.0, 24.0))
			var next_pos: Vector3 = mc.spectator_camera.global_position.lerp(target_cam, clampf(delta * 4.5, 0.0, 1.0))
			mc._spec_broadcast_look = mc._spec_broadcast_look.lerp(target_look, clampf(delta * 6.0, 0.0, 1.0))
			mc.spectator_camera.look_at_from_position(next_pos, mc._spec_broadcast_look, Vector3.UP)
			var zoom_fov := lerpf(58.0, 48.0, clampf(absf(ppos.z) / GameConfig.GOAL_LINE_Z, 0.0, 1.0))
			mc.spectator_camera.fov = lerpf(mc.spectator_camera.fov, zoom_fov, clampf(delta * 3.5, 0.0, 1.0))

		mc.SpectatorView.FREE_CAM:
			clear_spectator_fp_hide()
			var spec_dev := GameConfig.get_active_joy_device()
			if spec_dev >= 0:
				var rx := Input.get_joy_axis(spec_dev, JOY_AXIS_RIGHT_X)
				var ry := Input.get_joy_axis(spec_dev, JOY_AXIS_RIGHT_Y)
				var sdz := GameConfig.controller_deadzone
				if absf(rx) > sdz:
					mc._spec_free_yaw -= rx * delta * 2.2
				if absf(ry) > sdz:
					var ys := 1.0 if GameConfig.invert_y else -1.0
					mc._spec_free_pitch = clampf(mc._spec_free_pitch + ry * delta * 1.9 * ys, -1.42, 1.42)

			var basis := Basis.from_euler(Vector3(mc._spec_free_pitch, mc._spec_free_yaw, 0.0), EULER_ORDER_YXZ)
			var move_x := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
			var move_z := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
			var move_y := 0.0
			if Input.is_action_pressed("aim_high") or Input.is_key_pressed(KEY_E) or (spec_dev >= 0 and Input.is_joy_button_pressed(spec_dev, JOY_BUTTON_RIGHT_SHOULDER)):
				move_y += 1.0
			if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_Q) or (spec_dev >= 0 and Input.is_joy_button_pressed(spec_dev, JOY_BUTTON_LEFT_SHOULDER)):
				move_y -= 1.0
			var fast := Input.is_action_pressed("dash") or (spec_dev >= 0 and Input.is_joy_button_pressed(spec_dev, JOY_BUTTON_LEFT_STICK))
			var fly_spd := 22.0 if fast else 11.5
			var move_vec := (-basis.z * move_z + basis.x * move_x + Vector3.UP * move_y)
			if move_vec.length_squared() > 0.001:
				mc._spec_free_pos = clamp_spectator_free_pos(mc._spec_free_pos + move_vec.normalized() * fly_spd * delta)
			else:
				mc._spec_free_pos = clamp_spectator_free_pos(mc._spec_free_pos)
			mc.spectator_camera.global_position = mc._spec_free_pos
			mc.spectator_camera.global_transform.basis = basis
			mc.spectator_camera.fov = lerpf(mc.spectator_camera.fov, float(GameConfig.fov), clampf(delta * 6.0, 0.0, 1.0))

		mc.SpectatorView.PLAYER_THIRD:
			clear_spectator_fp_hide()
			var target := get_current_spectator_target()
			if target != null:
				var yaw := float(target.get("look_yaw")) if target.get("look_yaw") != null else target.rotation.y
				var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
				var want_pos := clamp_spectator_free_pos(target.global_position - fwd * 4.4 + Vector3(0.0, 2.45, 0.0))
				var want_look := target.global_position + fwd * 3.8 + Vector3(0.0, 1.15, 0.0)
				var cam_p: Vector3 = mc.spectator_camera.global_position.lerp(want_pos, clampf(delta * 9.0, 0.0, 1.0))
				mc.spectator_camera.look_at_from_position(cam_p, want_look, Vector3.UP)
				mc.spectator_camera.fov = lerpf(mc.spectator_camera.fov, float(GameConfig.fov), clampf(delta * 6.0, 0.0, 1.0))

		mc.SpectatorView.PLAYER_FIRST:
			var target := get_current_spectator_target()
			if target != null:
				apply_spectator_fp_hide(target)
				var yaw := float(target.get("look_yaw")) if target.get("look_yaw") != null else target.rotation.y
				var pitch := float(target.get("look_pitch")) if target.get("look_pitch") != null else -0.10
				var eye_pos := target.global_position + Vector3(0.0, 1.54, 0.0)
				var basis := Basis.from_euler(Vector3(clampf(pitch, -1.1, 1.1), yaw, 0.0), EULER_ORDER_YXZ)
				mc.spectator_camera.global_position = eye_pos
				mc.spectator_camera.global_transform.basis = basis
				mc.spectator_camera.fov = lerpf(mc.spectator_camera.fov, float(GameConfig.fov), clampf(delta * 8.0, 0.0, 1.0))

		mc.SpectatorView.TOP_DOWN:
			clear_spectator_fp_hide()
			var focus_goal := Vector3(clampf(ppos.x * 0.52, -8.5, 8.5), 0.2, clampf(ppos.z * 0.72, -18.5, 18.5))
			mc._spec_topdown_focus = mc._spec_topdown_focus.lerp(focus_goal, clampf(delta * 6.5, 0.0, 1.0))
			# Keep overhead camera cleanly beneath the gabled wooden arena roof ridge (peak Y = 16.0m)!
			var cam_x := clampf(mc._spec_topdown_focus.x * 0.45 + 1.8, -4.0, 4.0)
			var cam_goal := clamp_spectator_free_pos(Vector3(cam_x, 14.2, mc._spec_topdown_focus.z))
			var cam_p: Vector3 = mc.spectator_camera.global_position.lerp(cam_goal, clampf(delta * 5.5, 0.0, 1.0))
			mc.spectator_camera.look_at_from_position(cam_p, mc._spec_topdown_focus, Vector3.UP)
			mc.spectator_camera.fov = lerpf(mc.spectator_camera.fov, 72.0, clampf(delta * 4.5, 0.0, 1.0))


func update_spectator_hud() -> void:
	if mc.hud == null:
		return
	if not mc.is_spectator:
		mc.hud.set_spectator_ui(false)
		return
	var target := get_current_spectator_target()
	var tname := "NO TARGET"
	var tcol := Color(0.28, 0.90, 1.0)
	if target != null:
		if target is PlayerController:
			var pc := target as PlayerController
			tname = pc.display_name
			tcol = GameConfig.get_team_color(pc.team)
		else:
			tname = "HEAD REFEREE"
			tcol = Color(1.0, 0.84, 0.24)
	var base_views := ("[%s] Cycle View  •  [%s] Controls" % [GameConfig.get_glyph("spec_cycle"), GameConfig.get_glyph("help")]) if GameConfig.using_controller else "[1] Broadcast  [2] Free Cam  [3] 3rd Person  [4] 1st Person  [5] Top-Down  •  [C] Cycle"
	var switch_hint := "[%s / %s] Switch Player   |   " % [GameConfig.get_glyph("spec_prev"), GameConfig.get_glyph("spec_next")] if GameConfig.using_controller else "[LMB / RMB / Tab] Switch Player   |   "
	var free_hint := ("%s: Fly  •  %s: Look  •  %s / %s: Up/Down  •  %s: Fast   |   [%s] Switch View" % [
		GameConfig.get_glyph("move"), GameConfig.get_glyph("look"),
		GameConfig.get_glyph("spec_up"), GameConfig.get_glyph("spec_down"),
		GameConfig.get_glyph("dash"), GameConfig.get_glyph("spec_cycle")
	]) if GameConfig.using_controller else "WASD: Fly  •  Mouse: Look  •  Space/Ctrl: Up/Down  •  Shift: Fast   |   [1-5 / C] Switch View"
	match mc.spectator_view:
		mc.SpectatorView.BROADCAST:
			mc.hud.set_spectator_ui(true, "SPECTATOR   •   BROADCAST VIEW", base_views, Color(0.28, 0.90, 1.0))
		mc.SpectatorView.FREE_CAM:
			mc.hud.set_spectator_ui(true, "SPECTATOR   •   FREE CAMERA (ARENA)", free_hint, Color(0.32, 0.96, 0.68))
		mc.SpectatorView.PLAYER_THIRD:
			mc.hud.set_spectator_ui(true, "SPECTATOR   •   3RD PERSON: %s" % tname.to_upper(), switch_hint + base_views, tcol)
		mc.SpectatorView.PLAYER_FIRST:
			mc.hud.set_spectator_ui(true, "SPECTATOR   •   1ST PERSON POV: %s" % tname.to_upper(), switch_hint + base_views, tcol)
		mc.SpectatorView.TOP_DOWN:
			mc.hud.set_spectator_ui(true, "SPECTATOR   •   TOP-DOWN PUCK CAM", base_views, Color(1.0, 0.82, 0.28))
