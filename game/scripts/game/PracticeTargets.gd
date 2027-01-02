extends Node3D
class_name PracticeTargets

signal target_hit(hit_count: int, total: int, target_label: String)
signal all_targets_cleared()
signal targets_reset()

const TARGET_RADIUS := 0.30
const RESET_DELAY := 1.65

var _puck: PuckController = null
var _prev_puck_pos: Vector3 = Vector3.ZERO
var _has_prev_puck: bool = false
var _targets: Array[Dictionary] = []
var _hit_count: int = 0
var _reset_timer: float = -1.0


func setup(puck_ref: PuckController) -> void:
	_puck = puck_ref
	position = Vector3(0.0, 0.0, GameConfig.GOAL_LINE_Z)
	_build_targets()


func get_hit_count() -> int:
	return _hit_count


func get_total_count() -> int:
	return _targets.size()


func _build_targets() -> void:
	for c in get_children():
		c.queue_free()
	_targets.clear()
	_hit_count = 0
	_reset_timer = -1.0

	var gh := GameConfig.GOAL_HEIGHT
	var target_z := 0.08

	# 5 classic hockey accuracy targets inside the +Z goal mouth (facing -Z toward shooter)
	var specs := [
		{"label": "TOP LEFT", "pos": Vector3(1.36, gh - 0.38, target_z), "top_hinge": true},
		{"label": "TOP RIGHT", "pos": Vector3(-1.36, gh - 0.38, target_z), "top_hinge": true},
		{"label": "LOW LEFT", "pos": Vector3(1.36, 0.36, target_z), "top_hinge": false},
		{"label": "LOW RIGHT", "pos": Vector3(-1.36, 0.36, target_z), "top_hinge": false},
		{"label": "FIVE-HOLE", "pos": Vector3(0.0, 0.56, target_z), "top_hinge": false},
	]

	var strut_mat := GameConfig.make_bubbly_material(Color(0.28, 0.36, 0.48), 0.3, 0.35)
	var ring_white_mat := GameConfig.make_bubbly_material(Color(0.92, 0.95, 0.98), 0.25, 0.3)
	var bullseye_mat := GameConfig.make_bubbly_material(Color(0.96, 0.78, 0.18), 0.35, 0.25)

	for i in range(specs.size()):
		var spec: Dictionary = specs[i]
		var target_pos: Vector3 = spec["pos"]
		var top_hinge: bool = bool(spec["top_hinge"])

		# Hinge pivot positioned at crossbar (top-hinged) or ice bar (bottom-hinged)
		var pivot := Node3D.new()
		pivot.name = "TargetPivot_%d" % i
		var hinge_y := (gh - 0.04) if top_hinge else 0.03
		pivot.position = Vector3(target_pos.x, hinge_y, target_pos.z)
		add_child(pivot)

		var arm_dy := target_pos.y - hinge_y
		var arm_len := absf(arm_dy)

		# Mechanical hinge strut connecting frame to bullseye disc
		var strut := MeshInstance3D.new()
		var smesh := CylinderMesh.new()
		smesh.top_radius = 0.028
		smesh.bottom_radius = 0.028
		smesh.height = arm_len
		strut.mesh = smesh
		strut.material_override = strut_mat
		strut.position = Vector3(0.0, arm_dy * 0.5, 0.0)
		pivot.add_child(strut)

		# Small hinge collar at pivot
		var collar := MeshInstance3D.new()
		var cmesh := CylinderMesh.new()
		cmesh.top_radius = 0.055
		cmesh.bottom_radius = 0.055
		cmesh.height = 0.16
		collar.mesh = cmesh
		collar.material_override = strut_mat
		collar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		pivot.add_child(collar)

		# Bullseye disc holder
		var disc_holder := Node3D.new()
		disc_holder.name = "DiscCenter"
		disc_holder.position = Vector3(0.0, arm_dy, 0.0)
		pivot.add_child(disc_holder)

		var outer_mat := GameConfig.make_bubbly_material(Color(0.95, 0.30, 0.24), 0.35, 0.26)
		var outer := MeshInstance3D.new()
		var om := CylinderMesh.new()
		om.top_radius = TARGET_RADIUS
		om.bottom_radius = TARGET_RADIUS
		om.height = 0.055
		outer.mesh = om
		outer.material_override = outer_mat
		outer.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		disc_holder.add_child(outer)

		var mid := MeshInstance3D.new()
		var mm := CylinderMesh.new()
		mm.top_radius = TARGET_RADIUS * 0.67
		mm.bottom_radius = TARGET_RADIUS * 0.67
		mm.height = 0.064
		mid.mesh = mm
		mid.material_override = ring_white_mat
		mid.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		disc_holder.add_child(mid)

		var center := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = TARGET_RADIUS * 0.34
		bm.bottom_radius = TARGET_RADIUS * 0.34
		bm.height = 0.072
		center.mesh = bm
		center.material_override = bullseye_mat
		center.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		disc_holder.add_child(center)

		# Knockback direction into +Z (deeper into net):
		# Top-hinged (arm below pivot) -> negative X rotation swings into +Z
		# Bottom-hinged (arm above pivot) -> positive X rotation swings into +Z
		var knock_dir := -1.0 if top_hinge else 1.0
		_targets.append({
			"label": str(spec["label"]),
			"pivot": pivot,
			"disc": disc_holder,
			"outer_mat": outer_mat,
			"knock_dir": knock_dir,
			"hit": false,
			"angle": 0.0,
			"ang_vel": 0.0,
		})


func _physics_process(delta: float) -> void:
	# Animate target knockback & pop-up reset springs
	for t in _targets:
		var pivot: Node3D = t["pivot"]
		var knock_dir: float = float(t["knock_dir"])
		var angle: float = float(t["angle"])
		var ang_vel: float = float(t["ang_vel"])

		if bool(t["hit"]):
			var stop_angle := knock_dir * 1.48 # ~85 degrees knocked back into net
			# Gravity / knockback torque pushing toward knocked-back stop
			ang_vel += knock_dir * 26.0 * delta
			angle += ang_vel * delta
			if (knock_dir > 0.0 and angle >= stop_angle) or (knock_dir < 0.0 and angle <= stop_angle):
				angle = stop_angle
				ang_vel = -ang_vel * 0.28
				if absf(ang_vel) < 0.5:
					ang_vel = 0.0
		else:
			# Snappy damped spring back upright (angle -> 0.0)
			var force := -angle * 115.0 - ang_vel * 12.0
			ang_vel += force * delta
			angle += ang_vel * delta
			if absf(angle) < 0.004 and absf(ang_vel) < 0.02:
				angle = 0.0
				ang_vel = 0.0

		t["angle"] = angle
		t["ang_vel"] = ang_vel
		if pivot != null:
			pivot.rotation.x = angle

	# Countdown auto-reset after all 5 targets are knocked back
	if _reset_timer > 0.0:
		_reset_timer -= delta
		if _reset_timer <= 0.0:
			_reset_timer = -1.0
			reset_all_targets()

	# Continuous segment hit detection against puck (tunnel-proof for fast slapshots!)
	if _puck == null or not is_instance_valid(_puck):
		return
	var curr_pos := _puck.global_position
	if not _has_prev_puck or _prev_puck_pos.distance_to(curr_pos) > 4.0:
		_prev_puck_pos = curr_pos
		_has_prev_puck = true
		return

	var hit_radius := TARGET_RADIUS + PuckController.PUCK_RADIUS * 0.85
	for i in range(_targets.size()):
		var t: Dictionary = _targets[i]
		if bool(t["hit"]):
			continue
		var disc: Node3D = t["disc"]
		if disc == null:
			continue
		var center := disc.global_position
		var closest := _closest_point_on_segment(_prev_puck_pos, curr_pos, center)
		var dist := closest.distance_to(center)
		if dist <= hit_radius:
			register_target_hit(i, _puck.linear_velocity.length())
			# Physical thwack rebound off the knocked-back target (scales with shot momentum!)
			var v := _puck.linear_velocity
			_puck.linear_velocity = Vector3(v.x * 0.45, clampf(absf(v.y) * 0.35 + 0.35, 0.35, 2.2), -clampf(absf(v.z) * 0.38, 2.0, 9.5))
			break

	_prev_puck_pos = curr_pos


func register_target_hit(index: int, impact_speed: float = 16.0) -> void:
	if index < 0 or index >= _targets.size():
		return
	var t: Dictionary = _targets[index]
	if bool(t["hit"]):
		return

	t["hit"] = true
	var knock_dir: float = float(t["knock_dir"])
	t["ang_vel"] = knock_dir * clampf(8.5 + impact_speed * 0.35, 9.0, 19.0)

	var outer_mat: ShaderMaterial = t["outer_mat"]
	if outer_mat != null:
		outer_mat.set_shader_parameter("base_color", Color(0.28, 0.72, 0.56))

	_hit_count += 1
	var disc_node: Node3D = t["disc"]
	var hit_pos := disc_node.global_position if disc_node != null else global_position
	SoundSynth.play_sfx_3d("target_hit", hit_pos, 0.0, 0.94 + float(_hit_count) * 0.08, 42.0, 8.5)
	GameConfig.rumble(0.45, 0.65, 0.18)
	target_hit.emit(_hit_count, _targets.size(), str(t["label"]))

	if _hit_count >= _targets.size():
		_reset_timer = RESET_DELAY
		all_targets_cleared.emit()


func reset_all_targets() -> void:
	_hit_count = 0
	_reset_timer = -1.0
	for t in _targets:
		t["hit"] = false
		var knock_dir: float = float(t["knock_dir"])
		# Give a playful pop impulse as they snap back up
		t["ang_vel"] = -knock_dir * 4.5
		var outer_mat: ShaderMaterial = t["outer_mat"]
		if outer_mat != null:
			outer_mat.set_shader_parameter("base_color", Color(0.95, 0.30, 0.24))
	SoundSynth.play_sfx("ui_pop", -2.0, 1.2)
	targets_reset.emit()


func _closest_point_on_segment(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.000001:
		return a
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t
