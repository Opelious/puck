extends XROrigin3D
class_name VRRig

# All-in-one OpenXR VR Rig for PUCK POP! (Skater, Goalie, Referee & Spectator).
# - Hosts XRCamera3D + AudioListener3D + Left/Right XRController3D hand trackers.
# - Provides two-handed physical hockey stick pose & velocity tracking, goalie catching glove,
#   snap/smooth thumbstick turning, subtle comfort vignette, and an interactive 3D SubViewport HUD.

const HUD_PANEL_W := 2.18
const HUD_PANEL_H := 1.22
const HUD_VP_SIZE := Vector2i(1280, 720)

var xr_camera: XRCamera3D = null
var audio_listener: AudioListener3D = null
var left_controller: XRController3D = null
var right_controller: XRController3D = null

var _left_glove: MeshInstance3D = null
var _right_glove: MeshInstance3D = null
var _goalie_catcher: MeshInstance3D = null
var _left_laser: MeshInstance3D = null
var _right_laser: MeshInstance3D = null
var _vignette_mesh: MeshInstance3D = null
var _vignette_mat: ShaderMaterial = null
var _vignette_val: float = 0.0
var _turn_vignette_timer: float = 0.0
var _last_turn_active: bool = false

var vr_hud_vp: SubViewport = null
var vr_hud_quad: MeshInstance3D = null
var _hud_hit_dot: MeshInstance3D = null
var _hud_yaw_follow: float = 0.0
var _ui_interact_active: bool = false
var _ui_active_hand: String = "right"
var _ui_last_uv_pos: Vector2 = Vector2(640.0, 360.0)
var _ui_trigger_down: bool = false

var _snap_turn_armed: bool = true
var _prev_blade_world: Vector3 = Vector3.ZERO
var _vr_blade_vel: Vector3 = Vector3.ZERO
var _prev_btn_state: Dictionary = {}

var is_goalie_rig: bool = false
var is_ref_rig: bool = false


func _ready() -> void:
	name = "VRRig"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_rig()


func _build_rig() -> void:
	xr_camera = XRCamera3D.new()
	xr_camera.name = "XRCamera3D"
	xr_camera.near = 0.05
	xr_camera.far = 260.0
	xr_camera.position = Vector3(0.0, 1.54, 0.0)
	add_child(xr_camera)

	audio_listener = AudioListener3D.new()
	audio_listener.name = "VRAudioListener3D"
	xr_camera.add_child(audio_listener)

	# Comfort vignette overlay (subtle radial peripheral darkening during turbo/checks when enabled)
	_build_comfort_vignette()

	# Left & Right OpenXR controllers
	left_controller = _create_controller("left_hand", Color(0.24, 0.84, 1.0))
	right_controller = _create_controller("right_hand", Color(1.0, 0.82, 0.26))
	add_child(left_controller)
	add_child(right_controller)
	_left_glove = left_controller.get_node("GloveMesh") as MeshInstance3D
	_right_glove = right_controller.get_node("GloveMesh") as MeshInstance3D
	_left_laser = left_controller.get_node("LaserRay") as MeshInstance3D
	_right_laser = right_controller.get_node("LaserRay") as MeshInstance3D

	# Bubbly oversized Goalie Catching Glove (attached to off-hand when playing Goalie in VR!)
	_goalie_catcher = MeshInstance3D.new()
	_goalie_catcher.name = "VRGoalieCatcher"
	var cm := BoxMesh.new()
	cm.size = Vector3(0.22, 0.30, 0.14)
	_goalie_catcher.mesh = cm
	_goalie_catcher.material_override = GameConfig.make_bubbly_material(Color(0.95, 0.96, 1.0), 0.55, 0.25)
	_goalie_catcher.visible = false
	left_controller.add_child(_goalie_catcher)

	# In-match 3D floating SubViewport HUD panel
	_build_vr_hud_panel()


func _create_controller(tracker_name: String, laser_col: Color) -> XRController3D:
	var ctrl := XRController3D.new()
	ctrl.name = "VRCtrl_" + tracker_name
	ctrl.tracker = StringName(tracker_name)
	ctrl.pose = &"aim_pose"
	# Sensible default hand positions for desktop/simulated testing before tracking arrives
	ctrl.position = Vector3(-0.28 if tracker_name == "left_hand" else 0.28, 1.06, -0.40)

	var glove := MeshInstance3D.new()
	glove.name = "GloveMesh"
	var gm := SphereMesh.new()
	gm.radius = 0.068
	gm.height = 0.145
	glove.mesh = gm
	glove.material_override = GameConfig.make_bubbly_material(Color(0.24, 0.78, 1.0), 0.5, 0.28)
	ctrl.add_child(glove)

	var ray := MeshInstance3D.new()
	ray.name = "LaserRay"
	var rm := BoxMesh.new()
	rm.size = Vector3(0.007, 0.007, 3.6)
	ray.mesh = rm
	ray.position = Vector3(0.0, 0.0, -1.8)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(laser_col.r, laser_col.g, laser_col.b, 0.75)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ray.material_override = rmat
	ray.visible = false
	ctrl.add_child(ray)
	return ctrl


func _build_comfort_vignette() -> void:
	_vignette_mesh = MeshInstance3D.new()
	_vignette_mesh.name = "VRComfortVignette"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.85, 0.85)
	_vignette_mesh.mesh = qm
	_vignette_mesh.position = Vector3(0.0, 0.0, -0.22)

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float aperture : hint_range(0.2, 0.85) = 0.52;
void fragment() {
	vec2 d = UV * 2.0 - vec2(1.0);
	float r = length(d);
	float mask = smoothstep(aperture, min(aperture + 0.44, 1.08), r) * strength;
	ALBEDO = vec3(0.02, 0.04, 0.08);
	ALPHA = clamp(mask, 0.0, 0.90);
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = sh
	_vignette_mat.set_shader_parameter("strength", 0.0)
	_vignette_mat.set_shader_parameter("aperture", GameConfig.vr_vignette_aperture)
	_vignette_mesh.material_override = _vignette_mat
	_vignette_mesh.visible = false
	xr_camera.add_child(_vignette_mesh)


func _build_vr_hud_panel() -> void:
	vr_hud_vp = SubViewport.new()
	vr_hud_vp.name = "VRMatchHudViewport"
	vr_hud_vp.size = HUD_VP_SIZE
	vr_hud_vp.transparent_bg = true
	vr_hud_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vr_hud_vp.handle_input_locally = true
	vr_hud_vp.gui_embed_subwindows = true
	add_child(vr_hud_vp)

	vr_hud_quad = MeshInstance3D.new()
	vr_hud_quad.name = "VRMatchHudQuad"
	var qm := QuadMesh.new()
	qm.size = Vector2(HUD_PANEL_W, HUD_PANEL_H)
	vr_hud_quad.mesh = qm
	var qmat := StandardMaterial3D.new()
	qmat.albedo_texture = vr_hud_vp.get_texture()
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.no_depth_test = true
	qmat.render_priority = 4
	qmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	vr_hud_quad.material_override = qmat
	vr_hud_quad.position = Vector3(0.0, 1.56, -1.92)
	add_child(vr_hud_quad)

	_hud_hit_dot = MeshInstance3D.new()
	_hud_hit_dot.name = "VRHudLaserDot"
	var dm := SphereMesh.new()
	dm.radius = 0.016
	dm.height = 0.032
	_hud_hit_dot.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(1.0, 0.92, 0.28)
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.no_depth_test = true
	dmat.render_priority = 5
	_hud_hit_dot.material_override = dmat
	_hud_hit_dot.visible = false
	add_child(_hud_hit_dot)


func configure_role(team: int, goalie: bool = false, referee_role: bool = false) -> void:
	is_goalie_rig = goalie
	is_ref_rig = referee_role
	var col := Color(0.16, 0.18, 0.24) if referee_role else GameConfig.get_team_color(team).lightened(0.08)
	var mat := GameConfig.make_bubbly_material(col, 0.55, 0.26)
	if _left_glove != null:
		_left_glove.material_override = mat
	if _right_glove != null:
		_right_glove.material_override = mat
	if _goalie_catcher != null:
		# Mount catching glove on the off-hand controller (left for right-handed, right for left-handed!)
		var catch_ctrl := right_controller if GameConfig.left_handed else left_controller
		if _goalie_catcher.get_parent() != catch_ctrl:
			_goalie_catcher.reparent(catch_ctrl, false)
		_goalie_catcher.position = Vector3(0.0, 0.0, -0.05)
		_goalie_catcher.visible = goalie
		if goalie:
			_goalie_catcher.material_override = GameConfig.make_bubbly_material(col.lightened(0.18), 0.55, 0.24)


func attach_hud_layer(hud_node: Node) -> void:
	if hud_node == null or vr_hud_vp == null:
		return
	if hud_node.get_parent() != null:
		hud_node.get_parent().remove_child(hud_node)
	vr_hud_vp.add_child(hud_node)


func activate_camera() -> void:
	if xr_camera != null:
		xr_camera.current = true
	if audio_listener != null and DisplayServer.get_name() != "headless":
		audio_listener.make_current()


func set_comfort_vignette(target_strength: float, delta: float) -> void:
	var want := clampf(target_strength, 0.0, 0.90) if GameConfig.vr_vignette_mode != "off" else 0.0
	_vignette_val = lerpf(_vignette_val, want, clampf(delta * 10.0, 0.0, 1.0))
	if _vignette_mesh != null and _vignette_mat != null:
		_vignette_mesh.visible = _vignette_val > 0.015
		_vignette_mat.set_shader_parameter("strength", _vignette_val)
		_vignette_mat.set_shader_parameter("aperture", GameConfig.vr_vignette_aperture)


func update_comfort_vignette(speed_ratio: float, is_turbo_or_hit: bool, delta: float) -> void:
	# Evaluates the user's chosen VR vignette trigger mode (off, moving, turning, moving_and_turning, turbo_turn, always)!
	if _turn_vignette_timer > 0.0:
		_turn_vignette_timer = maxf(0.0, _turn_vignette_timer - delta)
	var turning_now := _last_turn_active or _turn_vignette_timer > 0.0
	var moving_t := clampf(speed_ratio, 0.0, 1.0)
	var base_str := clampf(GameConfig.vr_vignette_strength, 0.15, 0.90)
	var target := 0.0
	match GameConfig.vr_vignette_mode:
		"off":
			target = 0.0
		"always":
			target = base_str * (1.12 if (turning_now or is_turbo_or_hit) else 0.85)
		"moving":
			target = base_str * moving_t
		"turning":
			target = base_str if turning_now else 0.0
		"moving_and_turning":
			target = base_str * maxf(moving_t, 1.0 if turning_now else 0.0)
		_: # "turbo_turn"
			if is_turbo_or_hit:
				target = base_str
			elif turning_now:
				target = base_str * 0.85
			else:
				target = 0.0
	set_comfort_vignette(target, delta)


func get_effective_height_offset() -> float:
	return GameConfig.vr_height_offset + (0.34 if GameConfig.vr_seated_mode else 0.0)


func get_locomotion_vector() -> Vector2:
	# Computes skating/movement vector using the user's chosen orientation: Head, Left Hand, or Body!
	var mv := get_move_stick()
	if mv.length_squared() < 0.001:
		return Vector2.ZERO
	var base_in := Vector2(mv.x, -mv.y)
	if GameConfig.vr_move_direction == "head" and xr_camera != null:
		var h_fwd := -xr_camera.transform.basis.z
		var local_h_yaw := atan2(-h_fwd.x, -h_fwd.z)
		return base_in.rotated(-local_h_yaw).limit_length(1.0)
	elif GameConfig.vr_move_direction == "hand" and left_controller != null:
		var c_fwd := -left_controller.transform.basis.z
		var local_c_yaw := atan2(-c_fwd.x, -c_fwd.z)
		return base_in.rotated(-local_c_yaw).limit_length(1.0)
	return base_in.limit_length(1.0)


func get_head_local_xz_offset() -> Vector3:
	if xr_camera == null:
		return Vector3.ZERO
	return Vector3(xr_camera.position.x, 0.0, xr_camera.position.z)


func sync_origin_to_actor(actor_pos: Vector3, actor_yaw: float) -> void:
	# Aligns XROrigin3D cleanly to the skater/referee, compensating for HMD room-scale offset
	# when "Turning Follows Head" is enabled so snap/smooth turns pivot around YOUR HEAD!
	var h_off := get_effective_height_offset()
	if GameConfig.vr_turn_follows_head and xr_camera != null:
		var head_local := Vector3(xr_camera.position.x, 0.0, xr_camera.position.z)
		var rotated_head := head_local.rotated(Vector3.UP, actor_yaw)
		global_position = Vector3(actor_pos.x - rotated_head.x, h_off, actor_pos.z - rotated_head.z)
	else:
		global_position = Vector3(actor_pos.x, h_off, actor_pos.z)
	rotation = Vector3(0.0, actor_yaw, 0.0)


func set_ui_interaction_mode(enabled: bool, ref_aim_laser: bool = false) -> void:
	_ui_interact_active = enabled
	if _left_laser != null:
		_left_laser.visible = enabled
	if _right_laser != null:
		_right_laser.visible = enabled or ref_aim_laser
	if not enabled and _hud_hit_dot != null:
		_hud_hit_dot.visible = false


func get_dominant_controller() -> XRController3D:
	return left_controller if GameConfig.left_handed else right_controller


func get_off_controller() -> XRController3D:
	return right_controller if GameConfig.left_handed else left_controller


func get_catcher_world_pos() -> Vector3:
	if _goalie_catcher != null and _goalie_catcher.visible:
		return _goalie_catcher.global_position
	var off := get_off_controller()
	return off.global_position if off != null else global_position


func get_move_stick() -> Vector2:
	if left_controller == null:
		return Vector2.ZERO
	var v := left_controller.get_vector2("primary")
	if v.length() < 0.16:
		return Vector2.ZERO
	return v


func get_turn_stick() -> Vector2:
	if right_controller == null:
		return Vector2.ZERO
	var v := right_controller.get_vector2("primary")
	if v.length() < 0.16:
		return Vector2.ZERO
	return v


func poll_turn_yaw_delta(delta: float) -> float:
	_last_turn_active = false
	if right_controller == null or GameConfig.vr_turn_mode == "off":
		return 0.0
	var sx := right_controller.get_vector2("primary").x
	if GameConfig.vr_turn_mode == "snap":
		if _snap_turn_armed and absf(sx) >= 0.58:
			_snap_turn_armed = false
			_last_turn_active = true
			_turn_vignette_timer = 0.22
			var step_rad := deg_to_rad(clampf(GameConfig.vr_snap_angle, 15.0, 90.0))
			return -signf(sx) * step_rad
		elif not _snap_turn_armed and absf(sx) <= 0.25:
			_snap_turn_armed = true
		return 0.0
	else:
		if absf(sx) < 0.18:
			return 0.0
		_last_turn_active = true
		_turn_vignette_timer = 0.12
		var speed_rad := deg_to_rad(clampf(GameConfig.vr_smooth_turn_speed, 45.0, 270.0))
		return -sx * speed_rad * delta


func is_action_just_pressed(ctrl: XRController3D, action_name: String) -> bool:
	if ctrl == null:
		return false
	var key := "%s:%s" % [String(ctrl.tracker), action_name]
	var now := ctrl.is_button_pressed(action_name)
	var prev := bool(_prev_btn_state.get(key, false))
	_prev_btn_state[key] = now
	return now and not prev


func get_head_forward_world() -> Vector3:
	if xr_camera != null:
		return -xr_camera.global_transform.basis.z.normalized()
	return -global_transform.basis.z.normalized()


func get_head_yaw_world() -> float:
	var fwd := get_head_forward_world()
	return atan2(-fwd.x, -fwd.z)


func get_ref_hand_world_pos() -> Vector3:
	var dom := get_dominant_controller()
	if dom != null:
		return dom.global_position + (-dom.global_transform.basis.z * 0.12)
	return global_position + Vector3(0.0, 1.15, -0.45)


func compute_two_hand_stick_pose(delta: float, is_goalie: bool = false) -> Dictionary:
	# Computes physical 3D hockey stick blade position & velocity from your two VR controllers!
	# Dominant hand grips the lower shaft; off-hand grips the upper butt-end of the stick.
	var dom := get_dominant_controller()
	var off := get_off_controller()
	if dom == null:
		return {"valid": false}
	var p_low := dom.global_position
	var dir: Vector3
	if off != null and not is_goalie and p_low.distance_to(off.global_position) > 0.14:
		dir = (p_low - off.global_position).normalized()
	else:
		# One-handed / goalie stick follows dominant controller aim angled naturally toward the ice
		dir = (-dom.global_transform.basis.z + Vector3(0.0, -0.58, 0.0)).normalized()

	var shaft_reach := 1.12 if is_goalie else 1.18
	if absf(GameConfig.vr_stick_angle_offset) > 0.1:
		var pitch_rad := deg_to_rad(GameConfig.vr_stick_angle_offset)
		var pitch_axis := dir.cross(Vector3.UP)
		if pitch_axis.length_squared() < 0.001:
			pitch_axis = dom.global_transform.basis.x
		dir = dir.rotated(pitch_axis.normalized(), pitch_rad).normalized()
	var blade_pos := p_low + dir * shaft_reach
	blade_pos.y = clampf(blade_pos.y, 0.06, 2.2)

	if _prev_blade_world != Vector3.ZERO and delta > 0.0005:
		var raw_vel := (blade_pos - _prev_blade_world) / delta
		_vr_blade_vel = _vr_blade_vel.lerp(raw_vel, 0.45)
	_prev_blade_world = blade_pos

	return {
		"valid": true,
		"top_hand": off.global_position if off != null else (p_low - dir * 0.36),
		"low_hand": p_low,
		"dir": dir,
		"blade_world": blade_pos,
		"blade_vel": _vr_blade_vel,
	}


func step_vr_hud(delta: float) -> void:
	if vr_hud_quad == null or xr_camera == null:
		return
	# Gentle lazy-yaw follow keeps the HUD cleanly in front of the player without stiff face-locking
	var head_fwd := -xr_camera.transform.basis.z
	var head_yaw := atan2(-head_fwd.x, -head_fwd.z)
	if not _ui_interact_active:
		if GameConfig.vr_hud_follow:
			_hud_yaw_follow = lerp_angle(_hud_yaw_follow, head_yaw, clampf(delta * 4.5, 0.0, 1.0))
		else:
			_hud_yaw_follow = lerp_angle(_hud_yaw_follow, 0.0, clampf(delta * 5.0, 0.0, 1.0))
	var dist := 1.72 if _ui_interact_active else clampf(GameConfig.vr_hud_distance, 1.30, 3.00)
	var y_off := 0.02 if _ui_interact_active else 0.08
	var dir_h := Vector3(-sin(_hud_yaw_follow), 0.0, -cos(_hud_yaw_follow))
	var cam_pos := xr_camera.position
	vr_hud_quad.position = cam_pos + dir_h * dist + Vector3(0.0, y_off, 0.0)
	vr_hud_quad.rotation = Vector3(0.0, _hud_yaw_follow, 0.0)

	# When Pause Menu / Controls Help / Game Over is open, forward controller laser clicks to MatchHUD!
	if _ui_interact_active and vr_hud_vp != null:
		if left_controller != null and (left_controller.get_float("trigger") > 0.55 or left_controller.is_button_pressed("trigger_click")):
			_ui_active_hand = "left"
		elif right_controller != null and (right_controller.get_float("trigger") > 0.55 or right_controller.is_button_pressed("trigger_click")):
			_ui_active_hand = "right"
		var ctrl := left_controller if _ui_active_hand == "left" else right_controller
		var hit := XRManager.intersect_controller_with_quad(ctrl, vr_hud_quad, HUD_PANEL_W, HUD_PANEL_H)
		if bool(hit["hit"]):
			var uv: Vector2 = hit["uv"]
			var vp_pos := Vector2(uv.x * float(HUD_VP_SIZE.x), uv.y * float(HUD_VP_SIZE.y))
			var rel := vp_pos - _ui_last_uv_pos
			_ui_last_uv_pos = vp_pos
			if _hud_hit_dot != null:
				_hud_hit_dot.visible = true
				_hud_hit_dot.global_position = (hit["world"] as Vector3) + vr_hud_quad.global_transform.basis.z * 0.015
			var mm := InputEventMouseMotion.new()
			mm.position = vp_pos
			mm.global_position = vp_pos
			mm.relative = rel
			vr_hud_vp.push_input(mm)
			var pressed := ctrl.is_button_pressed("trigger_click") or ctrl.get_float("trigger") > 0.65 or ctrl.is_button_pressed("ax_button")
			if pressed != _ui_trigger_down:
				_ui_trigger_down = pressed
				var mb := InputEventMouseButton.new()
				mb.button_index = MOUSE_BUTTON_LEFT
				mb.pressed = pressed
				mb.position = vp_pos
				mb.global_position = vp_pos
				vr_hud_vp.push_input(mb)
				if pressed:
					XRManager.trigger_haptic(_ui_active_hand, 120.0, 0.25, 0.05)
		else:
			if _hud_hit_dot != null:
				_hud_hit_dot.visible = false
			if _ui_trigger_down:
				_ui_trigger_down = false
				var mb_rel := InputEventMouseButton.new()
				mb_rel.button_index = MOUSE_BUTTON_LEFT
				mb_rel.pressed = false
				mb_rel.position = _ui_last_uv_pos
				mb_rel.global_position = _ui_last_uv_pos
				vr_hud_vp.push_input(mb_rel)
	else:
		_ui_trigger_down = false
