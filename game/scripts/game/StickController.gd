extends Node3D
class_name StickController

signal shot_fired(power: float, is_one_timer: bool)
signal poke_triggered()

const CRADLE_RADIUS := 0.96
const SHOT_REACH := 1.48
const POKE_REACH := 2.05

var stick_root: Node3D
var blade_tip: Marker3D
var blade_mesh: MeshInstance3D

var stick_offset: Vector2 = Vector2(0.36, 0.0) # X = left/right (-0.9..0.9), Y = reach (-0.25..0.55)
var blade_loft: float = 0.25 # 0.0 = flat laser, 1.0 = top-shelf/saucer
var charge_amount: float = 0.0
var is_charging: bool = false
var _swing_anim: float = 0.0
var _poke_anim: float = 0.0
var _poke_cooldown: float = 0.0
var _prev_blade_world: Vector3 = Vector3.ZERO
var _blade_vel: Vector3 = Vector3.ZERO
var _shot_lock_timer: float = 0.0
var _cradle_sound_cd: float = 0.0


func setup(team: int, is_goalie: bool = false) -> void:
	for c in get_children():
		c.queue_free()

	stick_root = Node3D.new()
	stick_root.name = "StickRig"
	add_child(stick_root)

	var team_col := GameConfig.get_team_color(team)
	var accent_col := GameConfig.get_team_accent(team)

	var shaft_mat := GameConfig.make_bubbly_material(Color(0.18, 0.24, 0.36), 0.5, 0.22)
	var tape_mat := GameConfig.make_bubbly_material(accent_col, 0.55, 0.3)
	var glove_mat := GameConfig.make_bubbly_material(team_col.lightened(0.08), 0.6, 0.24)
	var blade_mat := GameConfig.make_bubbly_material(Color(0.98, 0.98, 1.0), 0.6, 0.16)

	# Shaft angled cleanly from hands down to ice blade
	var shaft := MeshInstance3D.new()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.075, 1.62, 0.065)
	shaft.mesh = smesh
	shaft.material_override = shaft_mat
	shaft.position = Vector3(0.0, 0.58, 0.42)
	shaft.rotation_degrees = Vector3(36.0, 0.0, 0.0)
	stick_root.add_child(shaft)

	# Colourful candy grip stripe
	var grip := MeshInstance3D.new()
	var gmesh := BoxMesh.new()
	gmesh.size = Vector3(0.086, 0.32, 0.078)
	grip.mesh = gmesh
	grip.material_override = tape_mat
	grip.position = Vector3(0.0, 1.04, 0.76)
	grip.rotation_degrees = Vector3(36.0, 0.0, 0.0)
	stick_root.add_child(grip)

	# Bubbly rounded hockey gloves on the shaft (looks great in first-person!)
	for hand_pos in [Vector3(0.0, 1.08, 0.79), Vector3(0.0, 0.68, 0.49)]:
		var glove := MeshInstance3D.new()
		var glmesh := SphereMesh.new()
		glmesh.radius = 0.115
		glmesh.height = 0.21
		glove.mesh = glmesh
		glove.material_override = glove_mat
		glove.position = hand_pos
		stick_root.add_child(glove)

	# Rounded curved blade at ice level
	blade_mesh = MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.085, 0.20 if is_goalie else 0.15, 0.66 if is_goalie else 0.52)
	blade_mesh.mesh = bmesh
	blade_mesh.material_override = blade_mat
	blade_mesh.position = Vector3(-0.18, 0.08, -0.06)
	blade_mesh.rotation_degrees = Vector3(0.0, 74.0, 0.0)
	stick_root.add_child(blade_mesh)

	# Bright team tape tip on blade so aiming is super clear
	var tip_tape := MeshInstance3D.new()
	var tmesh := BoxMesh.new()
	tmesh.size = Vector3(0.095, 0.16, 0.18)
	tip_tape.mesh = tmesh
	tip_tape.material_override = tape_mat
	tip_tape.position = Vector3(-0.36, 0.08, -0.11)
	tip_tape.rotation_degrees = Vector3(0.0, 74.0, 0.0)
	stick_root.add_child(tip_tape)

	blade_tip = Marker3D.new()
	blade_tip.name = "BladeTip"
	blade_tip.position = Vector3(-0.16, 0.09, -0.16)
	stick_root.add_child(blade_tip)


func get_blade_world_pos() -> Vector3:
	if blade_tip != null:
		return blade_tip.global_position
	return global_position


func step_stick(
	delta: float,
	owner_player: CharacterBody3D,
	puck: PuckController,
	target_offset: Vector2,
	loft: float,
	charging: bool,
	just_released_shot: bool,
	just_poked: bool,
	aim_forward: Vector3,
	allow_physics: bool
) -> void:
	blade_loft = clampf(loft, 0.0, 1.0)
	stick_offset = stick_offset.lerp(target_offset, clampf(delta * 18.0, 0.0, 1.0))

	if _poke_cooldown > 0.0:
		_poke_cooldown = maxf(0.0, _poke_cooldown - delta)
	if _shot_lock_timer > 0.0:
		_shot_lock_timer = maxf(0.0, _shot_lock_timer - delta)
	if _cradle_sound_cd > 0.0:
		_cradle_sound_cd = maxf(0.0, _cradle_sound_cd - delta)
	if _swing_anim > 0.0:
		_swing_anim = maxf(0.0, _swing_anim - delta * 4.5)
	if _poke_anim > 0.0:
		_poke_anim = maxf(0.0, _poke_anim - delta * 5.2)

	is_charging = charging
	if charging:
		charge_amount = clampf(charge_amount + delta * 1.55, 0.0, 1.0)

	# Visual rig placement relative to skater
	var base_pos := Vector3(stick_offset.x, 0.05, -1.05 - stick_offset.y)
	var windup_back := charge_amount * 0.62
	var swing_fwd := sin(_swing_anim * PI) * 0.65
	var poke_fwd := sin(_poke_anim * PI) * 0.85

	if stick_root != null:
		stick_root.position = base_pos + Vector3(windup_back * 0.35, charge_amount * 0.28 + _swing_anim * 0.14, windup_back - swing_fwd - poke_fwd)
		# Flip blade angle smoothly between forehand & backhand
		var side_sign := -1.0 if stick_offset.x < -0.1 else 1.0
		var swing_yaw := -charge_amount * 0.65 * side_sign + sin(_swing_anim * PI) * 0.95 * side_sign
		stick_root.rotation = Vector3(-charge_amount * 0.28, swing_yaw, -stick_offset.x * 0.22)
		if blade_mesh != null:
			# Tilt blade open visibly based on blade_loft!
			blade_mesh.rotation_degrees = Vector3(blade_loft * 34.0, 74.0 if side_sign > 0.0 else -74.0, 0.0)

	var curr_blade := get_blade_world_pos()
	if _prev_blade_world != Vector3.ZERO and delta > 0.0001:
		_blade_vel = (curr_blade - _prev_blade_world) / delta
	_prev_blade_world = curr_blade

	# Handle Poke Check!
	if just_poked and _poke_cooldown <= 0.0:
		_poke_anim = 1.0
		_poke_cooldown = 0.45
		poke_triggered.emit()
		if allow_physics and puck != null:
			_try_poke_puck(owner_player, puck, aim_forward)

	# Handle Shot Release!
	if just_released_shot:
		var power := maxf(charge_amount, 0.18)
		charge_amount = 0.0
		is_charging = false
		_swing_anim = 1.0
		if allow_physics and puck != null:
			_try_shoot_puck(owner_player, puck, aim_forward, power)
	elif not charging:
		charge_amount = maxf(0.0, charge_amount - delta * 4.0)

	# Soft-cradle & direct stick-handling physics (only when authoritative & not locked post-shot)
	if allow_physics and puck != null and _shot_lock_timer <= 0.0 and not is_charging:
		_handle_dribble_physics(delta, owner_player, puck, curr_blade)


func _try_shoot_puck(owner_player: CharacterBody3D, puck: PuckController, aim_forward: Vector3, power: float) -> void:
	var blade_pos := get_blade_world_pos()
	var to_puck := puck.global_position - blade_pos
	var flat_dist := Vector2(to_puck.x, to_puck.z).length()
	var height_diff := absf(to_puck.y)

	# Also allow hitting puck slightly in front of skater center so shots feel crisp & forgiving
	var skater_to_puck := puck.global_position - (owner_player.global_position + aim_forward * 1.15)
	var alt_dist := Vector2(skater_to_puck.x, skater_to_puck.z).length()

	if minf(flat_dist, alt_dist) > SHOT_REACH or height_diff > 1.15:
		SoundSynth.play_sfx("dash", -9.0, 1.35)
		return

	# Check One-Timer! (Fast incoming puck from teammate pass or rebound)
	var incoming_speed := puck.linear_velocity.length()
	var is_one_timer: bool = incoming_speed > 7.5 and power >= 0.32 and puck.last_touch_id != int(owner_player.get("player_id"))

	var speed := lerpf(16.5, 34.0, power)
	if is_one_timer:
		speed *= 1.26

	var horiz_dir := Vector3(aim_forward.x, 0.0, aim_forward.z).normalized()
	# Blend a touch of lateral blade velocity for snappy wrist-flick curve & aim!
	var blade_flat := Vector3(_blade_vel.x, 0.0, _blade_vel.z)
	if blade_flat.length() > 1.5:
		horiz_dir = (horiz_dir + blade_flat.normalized() * 0.14).normalized()

	var lift_y := lerpf(0.03, 0.34, blade_loft) * (0.65 + power * 0.55)
	var shot_dir := (horiz_dir + Vector3(0.0, lift_y, 0.0)).normalized()
	var shot_vel := shot_dir * speed + owner_player.velocity * 0.25

	var spin := clampf(_blade_vel.dot(horiz_dir.cross(Vector3.UP)) * 0.65, -14.0, 14.0)
	puck.apply_hockey_hit(shot_vel, spin, owner_player.player_id, owner_player.display_name, owner_player.team, power > 0.58 or is_one_timer)

	_shot_lock_timer = 0.22
	shot_fired.emit(power, is_one_timer)

	if is_one_timer:
		SoundSynth.play_sfx("one_timer", 1.5, 1.05)
	elif power > 0.5:
		SoundSynth.play_sfx("slapshot", 0.5, randf_range(0.95, 1.08))
	else:
		SoundSynth.play_sfx("puck_tap", -1.0, randf_range(1.0, 1.15))


func _try_poke_puck(owner_player: CharacterBody3D, puck: PuckController, aim_forward: Vector3) -> void:
	var poke_center := owner_player.global_position + aim_forward * 1.45
	var flat_dist := Vector2(puck.global_position.x - poke_center.x, puck.global_position.z - poke_center.z).length()
	if flat_dist <= POKE_REACH and puck.global_position.y < 1.35:
		var push_dir := Vector3(aim_forward.x, 0.08, aim_forward.z).normalized()
		var poke_vel := push_dir * maxf(13.5, owner_player.velocity.length() + 9.0)
		puck.apply_hockey_hit(poke_vel, randf_range(-4.0, 4.0), owner_player.player_id, owner_player.display_name, owner_player.team, false)
		_shot_lock_timer = 0.18
		SoundSynth.play_sfx("poke", -1.5, randf_range(0.95, 1.12))
	else:
		SoundSynth.play_sfx("poke", -10.0, 1.25)


func _handle_dribble_physics(delta: float, owner_player: CharacterBody3D, puck: PuckController, blade_pos: Vector3) -> void:
	if owner_player.stun_timer > 0.0:
		return
	var diff := Vector3(blade_pos.x - puck.global_position.x, 0.0, blade_pos.z - puck.global_position.z)
	var dist := diff.length()
	if dist > CRADLE_RADIUS or puck.global_position.y > 0.72:
		return

	# Prevent stealing a scorching rocket shot effortlessly unless goalie
	var rel_speed := (puck.linear_velocity - owner_player.velocity).length()
	if rel_speed > 26.0 and not owner_player.is_goalie:
		# Deflect it instead of cleanly catching it
		puck.linear_velocity = puck.linear_velocity * 0.55 + owner_player.velocity * 0.5
		puck.register_touch(owner_player.player_id, owner_player.display_name, owner_player.team, false)
		_shot_lock_timer = 0.15
		SoundSynth.play_sfx("puck_tap", -4.0, 0.88)
		return

	# Soft-cradle spring: easy to pick up, naturally transfers stick motion & dangles!
	var desired_vel := owner_player.velocity + Vector3(_blade_vel.x, 0.0, _blade_vel.z) * 0.42 + diff * 13.5
	desired_vel.y = puck.linear_velocity.y
	var blend := clampf(delta * (18.0 if owner_player.is_goalie else 14.5), 0.0, 1.0)
	puck.linear_velocity = puck.linear_velocity.lerp(desired_vel, blend)

	if puck.last_touch_id != owner_player.player_id and _cradle_sound_cd <= 0.0:
		SoundSynth.play_sfx("puck_tap", -8.0, randf_range(0.95, 1.12))
		_cradle_sound_cd = 0.28
	puck.register_touch(owner_player.player_id, owner_player.display_name, owner_player.team, false)
