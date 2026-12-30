extends RigidBody3D
class_name PuckController

const PUCK_RADIUS := 0.28
const PUCK_HEIGHT := 0.14
const MAX_PUCK_SPEED := 44.0

var last_touch_id: int = -1
var last_touch_name: String = ""
var last_touch_team: int = -1
var prev_touch_id: int = -1
var prev_touch_name: String = ""
var last_shot_time_ms: int = 0
var is_power_shot: bool = false
var is_authoritative: bool = true

var _ring_mesh: MeshInstance3D
var _trail_particles: GPUParticles3D
var _impact_cooldown: float = 0.0
var _net_target_pos: Vector3 = Vector3(0.0, 0.12, 0.0)
var _net_target_vel: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("puck")
	collision_layer = 4 # Bit 3 = Puck
	collision_mask = 1 | 2 # Collides with arena + skaters
	mass = 0.42
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	linear_damp = 0.22
	angular_damp = 0.85
	axis_lock_angular_x = true
	axis_lock_angular_z = true

	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.045
	pmat.bounce = 0.72
	physics_material_override = pmat

	_build_visuals_and_collider()
	body_entered.connect(_on_body_entered)


func _build_visuals_and_collider() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = PUCK_RADIUS
	shape.height = PUCK_HEIGHT
	col.shape = shape
	add_child(col)

	# Glossy bubbly navy puck body
	var body_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PUCK_RADIUS
	cyl.bottom_radius = PUCK_RADIUS
	cyl.height = PUCK_HEIGHT
	body_mesh.mesh = cyl
	body_mesh.material_override = GameConfig.make_bubbly_material(Color(0.14, 0.19, 0.30), 0.72, 0.16)
	add_child(body_mesh)

	# Glowing visibility rim ring so the puck pops brightly on ice!
	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = PUCK_RADIUS - 0.04
	torus.outer_radius = PUCK_RADIUS + 0.045
	_ring_mesh.mesh = torus
	_ring_mesh.material_override = GameConfig.make_bubbly_material(Color(0.28, 0.96, 1.0), 0.8, 0.12, 0.9)
	_ring_mesh.position = Vector3(0.0, PUCK_HEIGHT * 0.22, 0.0)
	add_child(_ring_mesh)

	# Speed ribbon sparkles
	_trail_particles = GPUParticles3D.new()
	_trail_particles.amount = 36
	_trail_particles.lifetime = 0.32
	_trail_particles.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.ZERO
	pm.spread = 20.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.45
	pm.scale_max = 1.0
	_trail_particles.process_material = pm

	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	var trail_mat := StandardMaterial3D.new()
	trail_mat.albedo_color = Color(1.0, 0.88, 0.28, 0.85)
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.emission_enabled = true
	trail_mat.emission = Color(1.0, 0.74, 0.2)
	trail_mat.emission_energy_multiplier = 1.4
	sm.material = trail_mat
	_trail_particles.draw_pass_1 = sm
	add_child(_trail_particles)


func _physics_process(delta: float) -> void:
	if _impact_cooldown > 0.0:
		_impact_cooldown = maxf(0.0, _impact_cooldown - delta)

	if not is_authoritative:
		freeze = true
		global_position = global_position.lerp(_net_target_pos, clampf(delta * 20.0, 0.0, 1.0))
		_update_visual_effects(_net_target_vel.length())
		return

	freeze = false
	var spd := linear_velocity.length()

	# Subtle Magnus curve from vertical spin on fast shots!
	if spd > 8.0 and absf(angular_velocity.y) > 0.4:
		var flat_v := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		var sideways := flat_v.cross(Vector3.UP).normalized()
		apply_central_force(sideways * angular_velocity.y * 0.28)

	# Clamp speed & keep puck inside arena bounds defensively
	if spd > MAX_PUCK_SPEED:
		linear_velocity = linear_velocity.normalized() * MAX_PUCK_SPEED
	if global_position.y < 0.05:
		global_position.y = 0.09
		if linear_velocity.y < 0.0:
			linear_velocity.y = -linear_velocity.y * 0.25
	if global_position.y > 7.2:
		global_position.y = 7.0
		linear_velocity.y = -absf(linear_velocity.y) * 0.5

	if spd < 12.0:
		is_power_shot = false

	_update_visual_effects(spd)


func _update_visual_effects(spd: float) -> void:
	if _trail_particles != null:
		_trail_particles.emitting = spd > 15.0 or is_power_shot
	if _ring_mesh != null:
		var mat := _ring_mesh.material_override as ShaderMaterial
		if mat != null:
			if is_power_shot:
				mat.set_shader_parameter("base_color", Color(1.0, 0.85, 0.2))
				mat.set_shader_parameter("emission_boost", 1.55)
			elif last_touch_team == GameConfig.TEAM_BLUE:
				mat.set_shader_parameter("base_color", Color(0.24, 0.88, 1.0))
				mat.set_shader_parameter("emission_boost", 0.9)
			elif last_touch_team == GameConfig.TEAM_CORAL:
				mat.set_shader_parameter("base_color", Color(1.0, 0.42, 0.58))
				mat.set_shader_parameter("emission_boost", 0.9)
			else:
				mat.set_shader_parameter("base_color", Color(0.45, 0.98, 0.82))
				mat.set_shader_parameter("emission_boost", 0.8)


func register_touch(player_id: int, player_name: String, team: int, power_shot: bool = false) -> void:
	if player_id != last_touch_id:
		if team == last_touch_team:
			prev_touch_id = last_touch_id
			prev_touch_name = last_touch_name
		else:
			prev_touch_id = -1
			prev_touch_name = ""
	last_touch_id = player_id
	last_touch_name = player_name
	last_touch_team = team
	if power_shot:
		is_power_shot = true
		last_shot_time_ms = Time.get_ticks_msec()


func apply_hockey_hit(velocity_target: Vector3, spin_y: float, player_id: int, player_name: String, team: int, power_shot: bool = false) -> void:
	register_touch(player_id, player_name, team, power_shot)
	linear_velocity = velocity_target
	angular_velocity.y = clampf(spin_y, -18.0, 18.0)


func reset_for_faceoff(pos: Vector3 = Vector3(0.0, 0.35, 0.0)) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = pos
	rotation = Vector3.ZERO
	is_power_shot = false
	last_touch_id = -1
	last_touch_team = -1
	prev_touch_id = -1
	prev_touch_name = ""


func apply_network_state(pos: Vector3, vel: Vector3, power: bool, touch_team: int) -> void:
	_net_target_pos = pos
	_net_target_vel = vel
	is_power_shot = power
	last_touch_team = touch_team


func _on_body_entered(body: Node) -> void:
	if _impact_cooldown > 0.0:
		return
	var spd := linear_velocity.length()
	if body.is_in_group("goal_post") and spd > 4.0:
		SoundSynth.play_sfx("post_ding", -2.0, randf_range(0.95, 1.08))
		_impact_cooldown = 0.14
	elif body.is_in_group("rink_boards") and spd > 6.5:
		SoundSynth.play_sfx("board_thud", clampf(-12.0 + spd * 0.4, -12.0, 0.0), randf_range(0.9, 1.12))
		_impact_cooldown = 0.1
