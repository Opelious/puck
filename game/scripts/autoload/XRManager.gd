extends Node

# OpenXR VR Manager for PUCK POP!
# - Automatically initializes OpenXR when a compatible headset/runtime (e.g. SteamVR / Steam Frame,
#   Quest Link, Valve Index) is active, and cleanly falls back to flat-screen desktop play otherwise.
# - Provides OpenXR controller haptics, playspace recentering, and a reusable 3D SubViewport
#   floating menu stage with dual-hand laser pointers so MainMenu & LobbyUI work seamlessly in VR.

signal vr_state_changed(active: bool)

var xr_interface: XRInterface = null
var vr_active: bool = false
var vr_simulated: bool = false # Enabled only by automated VR verification tests without a physical HMD
var runtime_name: String = "Desktop"

var _menu_stage: Node3D = null
var _menu_vp: SubViewport = null
var _menu_quad: MeshInstance3D = null
var _menu_left_ctrl: XRController3D = null
var _menu_right_ctrl: XRController3D = null
var _menu_left_ray: MeshInstance3D = null
var _menu_right_ray: MeshInstance3D = null
var _menu_hit_dot: MeshInstance3D = null
var _menu_active_hand: String = "right"
var _menu_last_uv_pos: Vector2 = Vector2(640.0, 360.0)
var _menu_trigger_down: bool = false

const MENU_PANEL_W := 2.56
const MENU_PANEL_H := 1.44
const MENU_VP_SIZE := Vector2i(1280, 720)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_try_init_openxr()


func _try_init_openxr() -> void:
	if DisplayServer.get_name() == "headless":
		vr_active = false
		runtime_name = "Headless"
		return
	var args := OS.get_cmdline_args()
	if args.has("--no-vr"):
		vr_active = false
		runtime_name = "Desktop (--no-vr)"
		return

	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface == null:
		vr_active = false
		runtime_name = "Desktop"
		return

	# Guard against calling initialize() when OpenXR failed to find a headset at startup
	# (calling initialize() on Windows without an active OpenXR runtime can stall the loader!).
	var has_xr_system := xr_interface.is_initialized()
	if not has_xr_system and xr_interface.has_method("get_system_info"):
		var sys_info: Dictionary = xr_interface.call("get_system_info")
		has_xr_system = not sys_info.is_empty() and not str(sys_info.get("XRRuntimeName", "")).is_empty()
	if not has_xr_system and not args.has("--vr"):
		xr_interface = null
		vr_active = false
		runtime_name = "Desktop"
		return

	if xr_interface.is_initialized() or xr_interface.initialize():
		# OpenXR headset & runtime active — let the headset compositor drive frame pacing!
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var vp := get_viewport()
		if vp != null:
			vp.use_xr = true
		vr_active = true
		runtime_name = xr_interface.get_name()
		if xr_interface.has_signal("pose_recentered") and not xr_interface.is_connected("pose_recentered", recenter_playspace):
			xr_interface.connect("pose_recentered", recenter_playspace)
		apply_vr_graphics_settings()
		print("XRManager: OpenXR active (%s)!" % runtime_name)
		vr_state_changed.emit(true)
	else:
		xr_interface = null
		vr_active = false
		runtime_name = "Desktop"


func is_vr_active() -> bool:
	return vr_active or vr_simulated


func set_simulated_vr(enabled: bool) -> void:
	vr_simulated = enabled
	runtime_name = "Simulated OpenXR" if enabled else ("OpenXR" if vr_active else "Desktop")
	vr_state_changed.emit(is_vr_active())


func recenter_playspace() -> void:
	if vr_active:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)


func trigger_haptic(hand: String = "both", frequency: float = 90.0, amplitude: float = 0.5, duration_sec: float = 0.12) -> void:
	if not vr_active or xr_interface == null or not GameConfig.controller_vibration or GameConfig.vr_haptics_strength <= 0.01:
		return
	var amp := clampf(amplitude * GameConfig.vr_haptics_strength, 0.0, 1.0)
	var dur := clampf(duration_sec, 0.02, 1.0)
	if hand == "left" or hand == "both":
		xr_interface.trigger_haptic_pulse("haptic", "/user/hand/left", frequency, amp, dur, 0.0)
	if hand == "right" or hand == "both":
		xr_interface.trigger_haptic_pulse("haptic", "/user/hand/right", frequency, amp, dur, 0.0)


func get_supported_refresh_rates() -> Array[float]:
	var rates: Array[float] = []
	if xr_interface != null and xr_interface.has_method("get_available_display_refresh_rates"):
		var raw: Array = xr_interface.call("get_available_display_refresh_rates")
		for r in raw:
			var f := float(r)
			if f >= 50.0 and not rates.has(f):
				rates.append(f)
		rates.sort()
	if rates.is_empty():
		rates = [72.0, 90.0, 120.0, 144.0]
	return rates


func apply_vr_graphics_settings() -> void:
	# Applies OpenXR Foveated Rendering (Fixed / Eye-Tracked Dynamic VRS), Render Scale, MSAA & Refresh Rate live!
	var vp := get_viewport()
	if vp != null and DisplayServer.get_name() != "headless":
		# 1. VR MSAA (0=Off, 1=2x, 2=4x)
		match GameConfig.vr_msaa:
			0:
				vp.msaa_3d = Viewport.MSAA_DISABLED
			2:
				vp.msaa_3d = Viewport.MSAA_4X
			_:
				vp.msaa_3d = Viewport.MSAA_2X

		# 2. Variable Rate Shading (OpenXR VRS for Foveated Rendering!)
		if is_vr_active():
			vp.vrs_mode = Viewport.VRS_XR if GameConfig.vr_foveated_rendering > 0 else Viewport.VRS_DISABLED
		else:
			vp.vrs_mode = Viewport.VRS_DISABLED

	if xr_interface == null:
		return

	# 3. OpenXR Foveation Level & Dynamic Foveation + VRS Radius/Strength (SteamVR / Steam Frame / Quest)
	var fov_lvl := clampi(GameConfig.vr_foveated_rendering, 0, 3)
	if "foveation_level" in xr_interface:
		xr_interface.set("foveation_level", fov_lvl)
	if "foveation_dynamic" in xr_interface:
		xr_interface.set("foveation_dynamic", GameConfig.vr_foveation_dynamic)
	if "vrs_min_radius" in xr_interface:
		var rad_table := [100.0, 52.0, 36.0, 22.0]
		xr_interface.set("vrs_min_radius", rad_table[fov_lvl])
	if "vrs_strength" in xr_interface:
		var str_table := [0.0, 0.55, 0.95, 1.35]
		xr_interface.set("vrs_strength", str_table[fov_lvl])

	# 4. Render Target Resolution Scale (Supersampling / Performance Scaling)
	if "render_target_size_multiplier" in xr_interface:
		xr_interface.set("render_target_size_multiplier", clampf(GameConfig.vr_render_scale, 0.70, 1.40))

	# 5. Headset Display Refresh Rate (when manually selected & supported by runtime)
	if GameConfig.vr_refresh_rate > 0.0 and "display_refresh_rate" in xr_interface:
		var supported := get_supported_refresh_rates()
		if supported.has(GameConfig.vr_refresh_rate):
			xr_interface.set("display_refresh_rate", GameConfig.vr_refresh_rate)


func build_vr_menu_stage(ui_control: Control) -> Node3D:
	# Wraps a 2D Control (MainMenu or LobbyUI) inside a cozy 3D rink-side SubViewport panel
	# with dual-hand OpenXR laser pointers so every button, slider, and input works in VR!
	clear_vr_menu_stage()

	var stage := Node3D.new()
	stage.name = "VRMenuStage"
	_menu_stage = stage

	# Cozy indoor rink lighting & floor backdrop so the player stands on the ice facing the board
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.22, 0.34)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.86, 0.96)
	env.ambient_light_energy = 0.72
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)

	var light := DirectionalLight3D.new()
	light.light_energy = 0.85
	light.rotation_degrees = Vector3(-55.0, 28.0, 0.0)
	stage.add_child(light)

	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(28.0, 28.0)
	floor_mesh.mesh = pm
	floor_mesh.material_override = GameConfig.make_bubbly_material(Color(0.62, 0.78, 0.90), 0.35, 0.24)
	stage.add_child(floor_mesh)

	var origin := XROrigin3D.new()
	origin.name = "VRMenuOrigin"
	stage.add_child(origin)

	var cam := XRCamera3D.new()
	cam.name = "VRMenuCamera"
	cam.position = Vector3(0.0, 1.54, 0.0)
	cam.current = true
	origin.add_child(cam)

	_menu_left_ctrl = _make_menu_controller("left_hand", Color(0.24, 0.84, 1.0))
	_menu_right_ctrl = _make_menu_controller("right_hand", Color(1.0, 0.82, 0.26))
	origin.add_child(_menu_left_ctrl)
	origin.add_child(_menu_right_ctrl)
	_menu_left_ray = _menu_left_ctrl.get_node("LaserRay") as MeshInstance3D
	_menu_right_ray = _menu_right_ctrl.get_node("LaserRay") as MeshInstance3D

	# SubViewport hosting the full interactive 2D Control
	_menu_vp = SubViewport.new()
	_menu_vp.name = "VRMenuSubViewport"
	_menu_vp.size = MENU_VP_SIZE
	_menu_vp.transparent_bg = true
	_menu_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_menu_vp.handle_input_locally = true
	_menu_vp.gui_embed_subwindows = true
	stage.add_child(_menu_vp)

	ui_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_vp.add_child(ui_control)

	# Floating world-space screen quad in front of the player
	_menu_quad = MeshInstance3D.new()
	_menu_quad.name = "VRMenuScreenQuad"
	var qm := QuadMesh.new()
	qm.size = Vector2(MENU_PANEL_W, MENU_PANEL_H)
	_menu_quad.mesh = qm
	var qmat := StandardMaterial3D.new()
	qmat.albedo_texture = _menu_vp.get_texture()
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_menu_quad.material_override = qmat
	_menu_quad.position = Vector3(0.0, 1.46, -2.18)
	stage.add_child(_menu_quad)

	_menu_hit_dot = MeshInstance3D.new()
	_menu_hit_dot.name = "VRLaserCursorDot"
	var dot_m := SphereMesh.new()
	dot_m.radius = 0.018
	dot_m.height = 0.036
	_menu_hit_dot.mesh = dot_m
	var dot_mat := StandardMaterial3D.new()
	dot_mat.albedo_color = Color(1.0, 0.92, 0.28)
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_menu_hit_dot.material_override = dot_mat
	_menu_hit_dot.visible = false
	stage.add_child(_menu_hit_dot)

	_menu_trigger_down = false
	return stage


func _make_menu_controller(tracker_name: String, ray_col: Color) -> XRController3D:
	var ctrl := XRController3D.new()
	ctrl.name = "MenuCtrl_" + tracker_name
	ctrl.tracker = StringName(tracker_name)
	ctrl.pose = &"aim_pose"

	var glove := MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.065
	gm.height = 0.13
	glove.mesh = gm
	glove.material_override = GameConfig.make_bubbly_material(ray_col, 0.5, 0.28)
	ctrl.add_child(glove)

	var ray := MeshInstance3D.new()
	ray.name = "LaserRay"
	var rm := BoxMesh.new()
	rm.size = Vector3(0.008, 0.008, 3.2)
	ray.mesh = rm
	ray.position = Vector3(0.0, 0.0, -1.6)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(ray_col.r, ray_col.g, ray_col.b, 0.78)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ray.material_override = rmat
	ctrl.add_child(ray)
	return ctrl


func clear_vr_menu_stage() -> void:
	_menu_stage = null
	_menu_vp = null
	_menu_quad = null
	_menu_left_ctrl = null
	_menu_right_ctrl = null
	_menu_left_ray = null
	_menu_right_ray = null
	_menu_hit_dot = null
	_menu_trigger_down = false


func _process(_delta: float) -> void:
	if _menu_stage == null or not is_instance_valid(_menu_stage) or _menu_vp == null or _menu_quad == null:
		return
	if not is_vr_active():
		return

	# Allow switching active laser hand by pulling either trigger
	if _menu_left_ctrl != null and (_menu_left_ctrl.get_float("trigger") > 0.55 or _menu_left_ctrl.is_button_pressed("trigger_click")):
		_menu_active_hand = "left"
	elif _menu_right_ctrl != null and (_menu_right_ctrl.get_float("trigger") > 0.55 or _menu_right_ctrl.is_button_pressed("trigger_click")):
		_menu_active_hand = "right"

	var ctrl := _menu_left_ctrl if _menu_active_hand == "left" else _menu_right_ctrl
	if ctrl == null:
		return
	if ctrl.is_button_pressed("primary_click"):
		recenter_playspace()

	var hit := intersect_controller_with_quad(ctrl, _menu_quad, MENU_PANEL_W, MENU_PANEL_H)
	if bool(hit["hit"]):
		var uv: Vector2 = hit["uv"]
		var vp_pos := Vector2(uv.x * float(MENU_VP_SIZE.x), uv.y * float(MENU_VP_SIZE.y))
		var rel := vp_pos - _menu_last_uv_pos
		_menu_last_uv_pos = vp_pos
		if _menu_hit_dot != null:
			_menu_hit_dot.visible = true
			_menu_hit_dot.global_position = (hit["world"] as Vector3) + _menu_quad.global_transform.basis.z * 0.015

		var mm := InputEventMouseMotion.new()
		mm.position = vp_pos
		mm.global_position = vp_pos
		mm.relative = rel
		_menu_vp.push_input(mm)

		var pressed_now := ctrl.is_button_pressed("trigger_click") or ctrl.get_float("trigger") > 0.65 or ctrl.is_button_pressed("ax_button")
		if pressed_now != _menu_trigger_down:
			_menu_trigger_down = pressed_now
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.pressed = pressed_now
			mb.position = vp_pos
			mb.global_position = vp_pos
			_menu_vp.push_input(mb)
			if pressed_now:
				trigger_haptic(_menu_active_hand, 120.0, 0.25, 0.05)
	else:
		if _menu_hit_dot != null:
			_menu_hit_dot.visible = false
		if _menu_trigger_down:
			_menu_trigger_down = false
			var mb_rel := InputEventMouseButton.new()
			mb_rel.button_index = MOUSE_BUTTON_LEFT
			mb_rel.pressed = false
			mb_rel.position = _menu_last_uv_pos
			mb_rel.global_position = _menu_last_uv_pos
			_menu_vp.push_input(mb_rel)


static func intersect_controller_with_quad(ctrl: Node3D, quad: Node3D, width: float, height: float, max_dist: float = 6.0) -> Dictionary:
	if ctrl == null or quad == null or not is_instance_valid(ctrl) or not is_instance_valid(quad):
		return {"hit": false}
	var ray_origin := ctrl.global_position
	var ray_dir := -ctrl.global_transform.basis.z.normalized()
	var quad_xf := quad.global_transform
	var plane_normal := quad_xf.basis.z.normalized()
	var denom := ray_dir.dot(plane_normal)
	if absf(denom) < 0.0001:
		return {"hit": false}
	var t := (quad_xf.origin - ray_origin).dot(plane_normal) / denom
	if t < 0.05 or t > max_dist:
		return {"hit": false}
	var hit_world := ray_origin + ray_dir * t
	var local_hit := quad_xf.affine_inverse() * hit_world
	var half_w := width * 0.5
	var half_h := height * 0.5
	if absf(local_hit.x) <= half_w and absf(local_hit.y) <= half_h:
		var u := (local_hit.x / width) + 0.5
		var v := 0.5 - (local_hit.y / height) # Flip Y for Godot 2D Viewport top-down coordinates
		return {"hit": true, "uv": Vector2(clampf(u, 0.0, 1.0), clampf(v, 0.0, 1.0)), "world": hit_world, "dist": t}
	return {"hit": false}
