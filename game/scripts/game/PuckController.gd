extends RigidBody3D
class_name PuckController

signal referee_hit_by_puck(impact_speed: float, world_pos: Vector3)
signal pass_completed(team: int, passer_id: int, receiver_id: int, world_pos: Vector3)

const PUCK_RADIUS := 0.28
const PUCK_HEIGHT := 0.14
const MAX_PUCK_SPEED := 33.0

var last_touch_id: int = -1
var last_touch_name: String = ""
var last_touch_team: int = -1
var prev_touch_id: int = -1
var prev_touch_name: String = ""
var last_shot_time_ms: int = 0
var is_power_shot: bool = false
var is_authoritative: bool = true
var held_for_faceoff: bool = false

var _ring_mesh: MeshInstance3D
var _trail_particles: GPUParticles3D
var _impact_cooldown: float = 0.0
var _ref_hit_cooldown: float = 0.0
var _last_pass_emit_ms: int = 0
var _arena_cache: Node = null
var _faceoff_hover_pos: Vector3 = Vector3(0.0, 1.8, 0.0)
var _was_airborne: bool = false
var _pre_land_horiz_vel: Vector2 = Vector2.ZERO
var _pre_land_vy: float = 0.0
var _prev_vel: Vector3 = Vector3.ZERO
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
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.035
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.35
	axis_lock_angular_x = true
	axis_lock_angular_z = true

	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.012
	pmat.bounce = 0.66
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


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not is_authoritative or held_for_faceoff:
		_prev_vel = Vector3.ZERO
		return

	var touching_ice := false
	var wall_normal := Vector3.ZERO
	var glass_hit: Node = null
	var glass_normal := Vector3.ZERO
	var skater_hit: Node = null
	var skater_normal := Vector3.ZERO

	for i in range(state.get_contact_count()):
		var n := state.get_contact_local_normal(i)
		var collider := state.get_contact_collider_object(i)
		if collider != null and collider is Node:
			var cnode := collider as Node
			if cnode.is_in_group("skaters"):
				skater_hit = cnode
				skater_normal = n
				continue
			if cnode.is_in_group("rink_glass") and absf(n.y) < 0.5:
				glass_hit = cnode
				glass_normal = n
				continue
			if cnode.is_in_group("rink_boards") and absf(n.y) < 0.5:
				wall_normal = n
				continue
		if n.y > 0.72:
			touching_ice = true
		elif absf(n.y) < 0.5 and wall_normal == Vector3.ZERO:
			wall_normal = n

	# 1. Momentum-aware skater, goalie, and referee deflections
	if skater_hit != null:
		var skater_vel: Vector3 = (skater_hit as CharacterBody3D).velocity if skater_hit is CharacterBody3D else Vector3.ZERO
		var n := skater_normal.normalized()
		if n.length_squared() > 0.5:
			var v_rel := _prev_vel - skater_vel
			var vn := v_rel.dot(n)
			var is_ref_body := skater_hit.is_in_group("referee")
			if vn < -1.2 or (is_ref_body and vn < -0.55):
				var is_g := (not is_ref_body) and bool(skater_hit.get("is_goalie"))
				var rest := 0.46 if is_g else 0.36
				var tang_keep := 0.65 if is_g else 0.72
				var v_n_vec := n * vn
				var v_t_vec := v_rel - v_n_vec
				var rebound_v := skater_vel + v_t_vec * tang_keep - v_n_vec * rest
				rebound_v.y = clampf(rebound_v.y, -4.0, 3.0)
				state.linear_velocity = rebound_v
				var was_power := is_power_shot
				is_power_shot = false
				if is_g and skater_hit.has_method("on_goalie_save_impact"):
					skater_hit.call("on_goalie_save_impact", absf(vn), was_power)
				if is_ref_body:
					if _ref_hit_cooldown <= 0.0:
						_ref_hit_cooldown = 0.85
						if skater_hit.has_method("trigger_squash"):
							skater_hit.call("trigger_squash", Vector3(1.18, 0.84, 1.18))
						referee_hit_by_puck.emit(absf(vn), global_position)
				else:
					register_touch(int(skater_hit.get("player_id")), str(skater_hit.get("display_name")), int(skater_hit.get("team")), false)
				if _impact_cooldown <= 0.0 and (absf(vn) > 3.0 or is_ref_body):
					SoundSynth.play_sfx_3d("pad_save" if is_g else "puck_deflect", global_position, -2.5, randf_range(0.88, 1.08), 32.0, 6.0)
					_impact_cooldown = 0.16
	# 2. Plexiglass hit: hard shots shatter that glass pane and punch through!
	elif glass_hit != null:
		var n := glass_normal.normalized()
		var vn := _prev_vel.dot(n)
		var spd := _prev_vel.length()
		if spd >= 20.5 and vn < -11.5:
			var pane_id := int(glass_hit.get_meta("glass_pane_id", -1))
			if _arena_cache == null or not is_instance_valid(_arena_cache):
				_arena_cache = get_tree().get_first_node_in_group("arena")
			if pane_id >= 0 and _arena_cache != null and _arena_cache.has_method("shatter_glass_pane"):
				_arena_cache.call("shatter_glass_pane", pane_id, global_position, _prev_vel.normalized())
			# Punch right through the shattered pane!
			state.linear_velocity = _prev_vel * 0.62
		elif vn < -2.0:
			var rest := lerpf(0.58, 0.38, clampf(absf(vn) / 24.0, 0.0, 1.0))
			var v_n_vec := n * vn
			var v_t_vec := _prev_vel - v_n_vec
			state.linear_velocity = v_t_vec * 0.86 - v_n_vec * rest
	# 3. Momentum-aware board rebounds (hard straight hits absorb more energy; grazing rims carry speed!)
	elif wall_normal != Vector3.ZERO:
		var n := wall_normal.normalized()
		var vn := _prev_vel.dot(n)
		if vn < -2.0:
			var rest := lerpf(0.62, 0.42, clampf(absf(vn) / 24.0, 0.0, 1.0))
			var v_n_vec := n * vn
			var v_t_vec := _prev_vel - v_n_vec
			state.linear_velocity = v_t_vec * 0.88 - v_n_vec * rest
	# 3. Preserve forward glide momentum when landing from air or micro-bouncing on flat ice
	elif touching_ice or (global_position.y < 0.14 and absf(state.linear_velocity.y) < 0.9 and GameConfig.rink_signed_distance(global_position) < -0.6):
		var curr_horiz := Vector2(state.linear_velocity.x, state.linear_velocity.z)
		if _was_airborne and _pre_land_vy < -0.9 and touching_ice:
			var pre_spd := _pre_land_horiz_vel.length()
			if pre_spd > 0.5 and curr_horiz.length() < pre_spd * 0.82:
				var kept := _pre_land_horiz_vel * 0.85
				state.linear_velocity.x = kept.x
				state.linear_velocity.z = kept.y
			if absf(_pre_land_vy) > 2.2 and state.linear_velocity.y < 0.3:
				state.linear_velocity.y = clampf(absf(_pre_land_vy) * 0.24, 0.3, 2.2)
			if _pre_land_vy < -2.6 and _impact_cooldown <= 0.0:
				SoundSynth.play_sfx_3d("puck_ice_land", global_position, -4.5, randf_range(0.90, 1.08), 24.0, 4.8)
				_impact_cooldown = 0.14
			_was_airborne = false
		else:
			# Guard against CylinderShape3D + CCD micro-bounce impulse wiping out horizontal glide on flat ice!
			var prev_horiz := Vector2(_prev_vel.x, _prev_vel.z)
			var prev_h_spd := prev_horiz.length()
			if prev_h_spd > 1.5 and curr_horiz.length() < prev_h_spd * 0.72:
				var kept := prev_horiz * 0.96
				state.linear_velocity.x = kept.x
				state.linear_velocity.z = kept.y
			if touching_ice:
				_was_airborne = false
	elif global_position.y > 0.15:
		_was_airborne = true
		_pre_land_horiz_vel = Vector2(state.linear_velocity.x, state.linear_velocity.z)
		_pre_land_vy = state.linear_velocity.y

	# Anti-pinch safeguard: only at dasher-board height (never block pucks flying over the boards/benches or through broken glass!)
	if global_position.y < 1.05:
		var wall_sdf := GameConfig.rink_signed_distance(global_position)
		if wall_sdf > -0.25 and wall_sdf <= 0.32:
			var inward := Vector3(-global_position.x, 0.0, -global_position.z).normalized()
			if state.linear_velocity.dot(inward) < 0.0:
				state.linear_velocity += inward * (absf(state.linear_velocity.dot(inward)) * 1.3 + 1.5)

	_prev_vel = state.linear_velocity


func _physics_process(delta: float) -> void:
	if _impact_cooldown > 0.0:
		_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	if _ref_hit_cooldown > 0.0:
		_ref_hit_cooldown = maxf(0.0, _ref_hit_cooldown - delta)

	if not is_authoritative:
		freeze = true
		global_position = global_position.lerp(_net_target_pos, clampf(delta * 20.0, 0.0, 1.0))
		_update_visual_effects(_net_target_vel.length())
		return

	if held_for_faceoff:
		freeze = true
		# Stay rock-steady in the ref's hand (no mid-air bobbing or spinning!)
		global_position = _faceoff_hover_pos
		rotation = Vector3.ZERO
		_update_visual_effects(0.0)
		return

	freeze = false
	var spd := linear_velocity.length()

	# Pre-impact shatter check for hard shots hitting plexiglass (prevents CCD bounce-back before shatter!)
	if spd >= 20.5 and global_position.y > 1.0 and global_position.y < 3.8:
		var space_state := get_world_3d().direct_space_state
		if space_state != null:
			var step_vec := linear_velocity * maxf(delta * 1.45, 0.024)
			var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step_vec, 1)
			var hit := space_state.intersect_ray(q)
			if not hit.is_empty():
				var hcol: Object = hit["collider"]
				if hcol is Node and (hcol as Node).is_in_group("rink_glass"):
					var hn: Vector3 = hit["normal"]
					var vn := linear_velocity.dot(-hn)
					if vn >= 11.5:
						var pane_id := int((hcol as Node).get_meta("glass_pane_id", -1))
						if _arena_cache == null or not is_instance_valid(_arena_cache):
							_arena_cache = get_tree().get_first_node_in_group("arena")
						if pane_id >= 0 and _arena_cache != null and _arena_cache.has_method("shatter_glass_pane"):
							if _arena_cache.call("shatter_glass_pane", pane_id, hit["position"], linear_velocity.normalized()):
								linear_velocity *= 0.62
								_prev_vel = linear_velocity
								spd = linear_velocity.length()

	# Fast spinning hockey shots experience slight aerodynamic lift so wrist & slap shots fly on crisp, flat arcs
	# while slower lob shots fall under full gravity for a true rainbow arc!
	var flat_v := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var flat_spd_air := flat_v.length()
	if global_position.y > 0.14 and flat_spd_air > 12.5:
		var lift_t := clampf((flat_spd_air - 12.5) / 13.5, 0.0, 1.0)
		apply_central_force(Vector3.UP * (mass * 10.5 * lift_t))

	# Subtle Magnus curve from vertical spin on fast shots!
	if spd > 8.0 and absf(angular_velocity.y) > 0.4:
		var sideways := flat_v.cross(Vector3.UP).normalized()
		apply_central_force(sideways * angular_velocity.y * 0.28)

	# Natural ice friction: puck immediately begins losing momentum after a shot/pass and glides smoothly to a stop
	if global_position.y < 0.22 and absf(linear_velocity.y) < 0.8:
		var flat_vel := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		var flat_spd := flat_vel.length()
		if flat_spd > 0.001:
			var ice_decel := 1.65 + flat_spd * 0.12
			var next_spd := maxf(0.0, flat_spd - ice_decel * delta)
			if next_spd < 0.05:
				linear_velocity.x = 0.0
				linear_velocity.z = 0.0
			else:
				var scale_f := next_spd / flat_spd
				linear_velocity.x *= scale_f
				linear_velocity.z *= scale_f

	# Clamp speed & prevent floor clipping without killing horizontal glide
	if spd > MAX_PUCK_SPEED:
		linear_velocity = linear_velocity.normalized() * MAX_PUCK_SPEED
	if global_position.y < 0.02 and global_position.y > -0.45:
		global_position.y = 0.075
		if linear_velocity.y < 0.0:
			linear_velocity.y = -linear_velocity.y * 0.25

	if spd < 9.5:
		is_power_shot = false

	_update_visual_effects(spd)


func set_ref_highlight(_enabled: bool) -> void:
	# 3D ref puck pulse removed; Referee Mode uses the 2D sightline/proximity reticle on the HUD.
	pass


func _update_visual_effects(spd: float) -> void:
	if _trail_particles != null:
		_trail_particles.emitting = spd > 13.0 or is_power_shot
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
		if team == last_touch_team and last_touch_id >= 0:
			prev_touch_id = last_touch_id
			prev_touch_name = last_touch_name
			var now_ms := Time.get_ticks_msec()
			if now_ms - _last_pass_emit_ms >= 350:
				_last_pass_emit_ms = now_ms
				pass_completed.emit(team, last_touch_id, player_id, global_position)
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
	_prev_vel = velocity_target
	angular_velocity.y = clampf(spin_y, -18.0, 18.0)


func hold_for_faceoff(hover_pos: Vector3) -> void:
	held_for_faceoff = true
	_faceoff_hover_pos = hover_pos
	freeze = true
	linear_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = hover_pos
	rotation = Vector3.ZERO
	reset_physics_interpolation()
	_was_airborne = false
	is_power_shot = false
	last_touch_id = -1
	last_touch_team = -1
	prev_touch_id = -1
	prev_touch_name = ""


func set_faceoff_hold_position(pos: Vector3) -> void:
	if not held_for_faceoff:
		return
	_faceoff_hover_pos = pos
	global_position = pos
	rotation = Vector3.ZERO


func drop_for_faceoff(drop_pos: Vector3) -> void:
	held_for_faceoff = false
	freeze = false
	global_position = drop_pos
	rotation = Vector3.ZERO
	linear_velocity = Vector3(0.0, -4.0, 0.0)
	_prev_vel = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
	_was_airborne = false


func reset_for_faceoff(pos: Vector3 = Vector3(0.0, 0.35, 0.0)) -> void:
	held_for_faceoff = false
	freeze = false
	linear_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = pos
	rotation = Vector3.ZERO
	reset_physics_interpolation()
	_was_airborne = false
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
		SoundSynth.play_sfx_3d("post_ding", global_position, -1.0, randf_range(0.95, 1.08), 40.0, 7.5)
		_impact_cooldown = 0.16
	elif (body.is_in_group("rink_boards") or body.is_in_group("rink_glass")) and spd > 6.5:
		SoundSynth.play_sfx_3d("board_thud", global_position, clampf(-11.0 + spd * 0.36, -11.0, -1.0), randf_range(0.92, 1.10), 34.0, 6.5)
		_impact_cooldown = 0.14
