extends PanelContainer
class_name AvatarPreviewStage

signal preview_role_changed(role: String)
signal preview_team_changed(team: int)

const MIN_PITCH := -0.32
const MAX_PITCH := 0.78
const MIN_DIST := 2.05
const MAX_DIST := 4.45
const LOOK_TARGET_Y := 1.04

var preview_role: String = "skater" # "skater", "goalie", "referee"
var preview_team: int = GameConfig.TEAM_BLUE

var orbit_yaw: float = 0.22
var orbit_pitch: float = 0.14
var orbit_dist: float = 3.25
var _target_yaw: float = 0.22
var _target_pitch: float = 0.14
var _target_dist: float = 3.25
var auto_spin: bool = false
var _dragging: bool = false

var _svc: SubViewportContainer
var _sv: SubViewport
var _cam: Camera3D
var _turntable_pivot: Node3D
var _ring_mesh: MeshInstance3D
var _avatar_node: BubblyAvatar = null
var _stick_node: StickController = null
var _ref_node: RefereeController = null

var _role_btns: Dictionary = {}
var _team_btn: Button
var _spin_btn: Button
var _pose_btn: Button

var _pose_timer: float = 0.0
var _pose_kind: int = 0
var _idle_phase: float = 0.0
var _ref_signal_cycle: int = 0


func _ready() -> void:
	name = "AvatarPreviewStage"
	custom_minimum_size = Vector2(360, 460)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", UIStyle.make_panel(Color(0.86, 0.94, 1.0, 1.0), Color(0.24, 0.70, 0.96), 22, 4))
	_build_ui_and_stage()
	rebuild_preview()


func _build_ui_and_stage() -> void:
	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(stack)

	_svc = SubViewportContainer.new()
	_svc.name = "PreviewViewportContainer"
	_svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_svc.stretch = true
	_svc.mouse_filter = Control.MOUSE_FILTER_STOP
	_svc.gui_input.connect(_on_viewport_gui_input)
	stack.add_child(_svc)

	_sv = SubViewport.new()
	_sv.name = "PreviewSubViewport"
	_sv.own_world_3d = true
	_sv.handle_input_locally = false
	_sv.msaa_3d = Viewport.MSAA_2X
	_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_svc.add_child(_sv)

	_build_3d_studio()

	# Overlay HUD (role switcher, team toggle, angle presets, pose preview)
	var overlay := MarginContainer.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_theme_constant_override("margin_left", 10)
	overlay.add_theme_constant_override("margin_right", 10)
	overlay.add_theme_constant_override("margin_top", 10)
	overlay.add_theme_constant_override("margin_bottom", 10)
	stack.add_child(overlay)

	var ov_vb := VBoxContainer.new()
	ov_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.add_child(ov_vb)

	# Top Bar: Role Switcher + Team Toggle
	var top_hb := HBoxContainer.new()
	top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hb.add_theme_constant_override("separation", 6)
	ov_vb.add_child(top_hb)

	_role_btns.clear()
	for r_info in [
		{"id": "skater", "label": "SKATER"},
		{"id": "goalie", "label": "GOALIE"},
		{"id": "referee", "label": "REFEREE"},
	]:
		var rid := str(r_info["id"])
		var rbtn := Button.new()
		rbtn.name = "PreviewRole_%s" % rid
		rbtn.text = str(r_info["label"])
		rbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rid_cap := rid
		rbtn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop")
			set_preview_role(rid_cap, true)
		)
		top_hb.add_child(rbtn)
		_role_btns[rid] = rbtn

	_team_btn = Button.new()
	_team_btn.name = "PreviewTeamToggle"
	_team_btn.text = "BLUE"
	_team_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop")
		set_preview_team(GameConfig.TEAM_CORAL if preview_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE, true)
	)
	top_hb.add_child(_team_btn)

	# Center spacer lets mouse drag pass cleanly to SubViewportContainer
	var center_spacer := Control.new()
	center_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_vb.add_child(center_spacer)

	# Subtle drag instruction pill
	var hint_lbl := Label.new()
	hint_lbl.text = "Drag to spin 360° & tilt  •  Scroll to zoom"
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color(0.16, 0.28, 0.44, 0.82))
	ov_vb.add_child(hint_lbl)

	# Bottom Bar: Quick Angle Presets + Spin + Pose
	var bot_hb := HBoxContainer.new()
	bot_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_hb.add_theme_constant_override("separation", 5)
	ov_vb.add_child(bot_hb)

	for preset in [
		{"name": "FRONT", "yaw": 0.0, "pitch": 0.12, "dist": 3.25},
		{"name": "BACK", "yaw": PI, "pitch": 0.14, "dist": 3.25},
		{"name": "SIDE", "yaw": PI * 0.5, "pitch": 0.12, "dist": 3.25},
	]:
		var pbtn := Button.new()
		pbtn.name = "AnglePreset_%s" % str(preset["name"])
		pbtn.text = str(preset["name"])
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIStyle.style_button(pbtn, Color(0.92, 0.96, 1.0, 0.92), Color(0.14, 0.26, 0.42), 11)
		var pyaw := float(preset["yaw"])
		var ppitch := float(preset["pitch"])
		var pdist := float(preset["dist"])
		pbtn.pressed.connect(func() -> void:
			SoundSynth.play_sfx("ui_pop", -4.0)
			auto_spin = false
			set_camera_angles(pyaw, ppitch, pdist)
			_refresh_overlay_buttons()
		)
		bot_hb.add_child(pbtn)

	_spin_btn = Button.new()
	_spin_btn.name = "AutoSpinToggle"
	_spin_btn.text = "SPIN"
	_spin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spin_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -4.0)
		auto_spin = not auto_spin
		_refresh_overlay_buttons()
	)
	bot_hb.add_child(_spin_btn)

	_pose_btn = Button.new()
	_pose_btn.name = "PreviewPoseButton"
	_pose_btn.text = "POSE!"
	_pose_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(_pose_btn, Color(1.0, 0.64, 0.18), Color.WHITE, 11)
	_pose_btn.pressed.connect(func() -> void:
		SoundSynth.play_sfx("ui_pop", -2.0, 1.12)
		trigger_pose_preview()
	)
	bot_hb.add_child(_pose_btn)

	_refresh_overlay_buttons()


func _build_3d_studio() -> void:
	# Bright hockey-arena studio environment
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	smat.sky_top_color = Color(0.32, 0.66, 0.96)
	smat.sky_horizon_color = Color(0.76, 0.92, 1.0)
	smat.ground_bottom_color = Color(0.62, 0.80, 0.94)
	smat.ground_horizon_color = Color(0.80, 0.94, 1.0)
	sky.sky_material = smat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.92, 1.0)
	env.ambient_light_energy = 0.68
	var we := WorldEnvironment.new()
	we.environment = env
	_sv.add_child(we)

	# Key light (warm top-front-right)
	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.98, 0.94)
	key_light.light_energy = 1.25
	key_light.rotation_degrees = Vector3(-40.0, 32.0, 0.0)
	_sv.add_child(key_light)

	# Cool rim light (back-left)
	var rim_light := DirectionalLight3D.new()
	rim_light.light_color = Color(0.62, 0.88, 1.0)
	rim_light.light_energy = 0.72
	rim_light.rotation_degrees = Vector3(-22.0, -145.0, 0.0)
	_sv.add_child(rim_light)

	# Ice Pedestal
	var ice_base := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.22
	disc.bottom_radius = 1.30
	disc.height = 0.14
	ice_base.mesh = disc
	var ice_mat := StandardMaterial3D.new()
	ice_mat.albedo_color = Color(0.90, 0.97, 1.0)
	ice_mat.roughness = 0.14
	ice_mat.metallic = 0.08
	ice_base.material_override = ice_mat
	ice_base.position = Vector3(0.0, -0.07, 0.0)
	_sv.add_child(ice_base)

	# Faceoff red center dot on pedestal
	var dot := MeshInstance3D.new()
	var dmesh := CylinderMesh.new()
	dmesh.top_radius = 0.22
	dmesh.bottom_radius = 0.22
	dmesh.height = 0.012
	dot.mesh = dmesh
	dot.material_override = GameConfig.make_bubbly_material(Color(0.96, 0.26, 0.36), 0.25, 0.22)
	dot.position = Vector3(0.0, 0.002, 0.0)
	_sv.add_child(dot)

	# Outer rink accent ring (tints to active team/role!)
	_ring_mesh = MeshInstance3D.new()
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 1.12
	rmesh.outer_radius = 1.22
	_ring_mesh.mesh = rmesh
	_ring_mesh.position = Vector3(0.0, 0.005, 0.0)
	_ring_mesh.scale = Vector3(1.0, 0.25, 1.0)
	_sv.add_child(_ring_mesh)

	_turntable_pivot = Node3D.new()
	_turntable_pivot.name = "TurntablePivot"
	_sv.add_child(_turntable_pivot)

	_cam = Camera3D.new()
	_cam.name = "PreviewCamera"
	_cam.fov = 42.0
	_cam.near = 0.1
	_cam.far = 40.0
	_sv.add_child(_cam)
	_apply_camera_transform()


func set_preview_role(role: String, emit_sig: bool = false) -> void:
	var clean := role if (role in ["skater", "goalie", "referee"]) else "skater"
	if clean == preview_role:
		_refresh_overlay_buttons()
		return
	preview_role = clean
	_pose_timer = 0.0
	rebuild_preview()
	_refresh_overlay_buttons()
	if emit_sig:
		preview_role_changed.emit(preview_role)


func set_preview_team(team: int, emit_sig: bool = false) -> void:
	var clean := GameConfig.TEAM_CORAL if team == GameConfig.TEAM_CORAL else GameConfig.TEAM_BLUE
	if clean == preview_team:
		_refresh_overlay_buttons()
		return
	preview_team = clean
	rebuild_preview()
	_refresh_overlay_buttons()
	if emit_sig:
		preview_team_changed.emit(preview_team)


func set_camera_angles(yaw: float, pitch: float, dist: float = -1.0) -> void:
	_target_yaw = yaw
	_target_pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
	if dist > 0.0:
		_target_dist = clampf(dist, MIN_DIST, MAX_DIST)


func trigger_pose_preview() -> void:
	if preview_role == "referee" and _ref_node != null and is_instance_valid(_ref_node):
		var sigs := [
			RefereeController.RefSignal.GOAL_POINT,
			RefereeController.RefSignal.STOP_PLAY,
			RefereeController.RefSignal.PENALTY_POINT,
			RefereeController.RefSignal.INTERFERENCE,
		]
		var sig: int = sigs[_ref_signal_cycle % sigs.size()]
		_ref_signal_cycle += 1
		_ref_node.trigger_hand_signal(sig, 2.1)
		_pose_timer = 2.1
		return
	_pose_timer = 1.05
	_pose_kind = (_pose_kind + 1) % 2
	if _avatar_node != null and is_instance_valid(_avatar_node):
		if preview_role == "goalie":
			_avatar_node.trigger_squash(Vector3(1.24, 0.72, 1.24))
		else:
			_avatar_node.trigger_squash(Vector3(0.84, 1.24, 0.84))


func rebuild_preview(appearance_override: Dictionary = {}) -> void:
	if _turntable_pivot == null:
		return
	for c in _turntable_pivot.get_children():
		c.queue_free()
	_avatar_node = null
	_stick_node = null
	_ref_node = null

	var app: Dictionary = GameConfig.sanitize_appearance_dict(appearance_override) if not appearance_override.is_empty() else GameConfig.get_local_appearance_dict()
	var opts := GameConfig.appearance_to_style_opts(app, int(app.get("hc", 0)))

	# Update pedestal ring tint
	if _ring_mesh != null:
		var ring_col := Color(0.96, 0.76, 0.18) if preview_role == "referee" else GameConfig.get_team_color(preview_team)
		_ring_mesh.material_override = GameConfig.make_bubbly_material(ring_col, 0.45, 0.22)

	if preview_role == "referee":
		_ref_node = RefereeController.new()
		_ref_node.name = "PreviewReferee"
		_ref_node.preview_mode = true
		_ref_node._ref_style_opts = opts
		_turntable_pivot.add_child(_ref_node)
		if _ref_node._name_label != null:
			_ref_node._name_label.text = "[REF] %s" % GameConfig.player_name
		return

	var is_g := (preview_role == "goalie")
	_avatar_node = BubblyAvatar.new()
	_avatar_node.name = "PreviewAvatar"
	_turntable_pivot.add_child(_avatar_node)
	_avatar_node.setup(GameConfig.player_name, preview_team, int(opts.get("helmet_color_index", 0)), is_g, opts)

	_stick_node = StickController.new()
	_stick_node.name = "PreviewStick"
	_turntable_pivot.add_child(_stick_node)
	var left_hand := bool(opts.get("left_handed", false))
	var tape_col: Color = opts.get("tape_color", Color(-1.0, -1.0, -1.0))
	_stick_node.setup(preview_team, is_g, tape_col, left_hand, opts)
	var h_sign := -1.0 if left_hand else 1.0
	_stick_node.position = Vector3((0.46 if is_g else 0.38) * h_sign, 0.0, -0.56)


func _refresh_overlay_buttons() -> void:
	for rid in _role_btns.keys():
		var b: Button = _role_btns[rid]
		var on: bool = (str(rid) == preview_role)
		var col := Color(0.20, 0.24, 0.34) if rid == "referee" else (Color(0.14, 0.62, 0.86) if rid == "goalie" else Color(0.16, 0.72, 1.0))
		var txt := Color(1.0, 0.88, 0.30) if (rid == "referee" and on) else (Color.WHITE if on else Color(0.20, 0.30, 0.44))
		UIStyle.style_button(b, col if on else Color(0.92, 0.96, 1.0, 0.92), txt, 11)
	if _team_btn != null:
		_team_btn.visible = (preview_role != "referee")
		var is_blue := (preview_team == GameConfig.TEAM_BLUE)
		_team_btn.text = "BLUE" if is_blue else "PEACH"
		UIStyle.style_button(_team_btn, GameConfig.get_team_color(preview_team), Color.WHITE, 11)
	if _spin_btn != null:
		UIStyle.style_button(_spin_btn, Color(0.18, 0.78, 0.60) if auto_spin else Color(0.92, 0.96, 1.0, 0.92), Color.WHITE if auto_spin else Color(0.14, 0.26, 0.42), 11)


func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				auto_spin = false
				_refresh_overlay_buttons()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_dist = clampf(_target_dist - 0.24, MIN_DIST, MAX_DIST)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_dist = clampf(_target_dist + 0.24, MIN_DIST, MAX_DIST)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_target_yaw -= mm.relative.x * 0.011
		_target_pitch = clampf(_target_pitch + mm.relative.y * 0.0085, MIN_PITCH, MAX_PITCH)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# Controller Right Stick orbit support
	if GameConfig.using_controller:
		var dev := GameConfig.get_active_joy_device()
		if dev >= 0:
			var rx := Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X)
			var ry := Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
			if absf(rx) > 0.20:
				auto_spin = false
				_target_yaw -= rx * 2.4 * delta
			if absf(ry) > 0.20:
				_target_pitch = clampf(_target_pitch + ry * 1.6 * delta, MIN_PITCH, MAX_PITCH)

	if auto_spin and not _dragging:
		_target_yaw += delta * 0.72

	var k := clampf(delta * 12.0, 0.0, 1.0)
	orbit_yaw = lerpf(orbit_yaw, _target_yaw, k)
	orbit_pitch = lerpf(orbit_pitch, _target_pitch, k)
	orbit_dist = lerpf(orbit_dist, _target_dist, k)
	_apply_camera_transform()

	# Subtle lively idle + pose animation
	_idle_phase += delta * 2.4
	if _pose_timer > 0.0:
		_pose_timer = maxf(0.0, _pose_timer - delta)
	if _ref_node != null and is_instance_valid(_ref_node):
		_ref_node.step_preview_animation(delta)
	elif _avatar_node != null and is_instance_valid(_avatar_node):
		var hop_y := 0.0
		if _pose_timer > 0.0 and preview_role != "goalie":
			hop_y = absf(sin((1.05 - _pose_timer) * PI * 2.0)) * 0.22
		elif _pose_timer > 0.0 and preview_role == "goalie":
			hop_y = -0.18 * sin(minf(1.0, _pose_timer / 1.05) * PI)
		_avatar_node.position.y = lerpf(_avatar_node.position.y, hop_y, clampf(delta * 14.0, 0.0, 1.0))
		if _avatar_node.body_pivot != null:
			_avatar_node.body_pivot.rotation.z = sin(_idle_phase) * 0.025
		_avatar_node.update_animation(delta, 0.0, Vector3.ZERO, false)


func _apply_camera_transform() -> void:
	if _cam == null:
		return
	var target := Vector3(0.0, LOOK_TARGET_Y, 0.0)
	var horiz := cos(orbit_pitch) * orbit_dist
	var cam_pos := Vector3(
		sin(orbit_yaw) * horiz,
		LOOK_TARGET_Y + sin(orbit_pitch) * orbit_dist,
		-cos(orbit_yaw) * horiz
	)
	_cam.look_at_from_position(cam_pos, target, Vector3.UP)
