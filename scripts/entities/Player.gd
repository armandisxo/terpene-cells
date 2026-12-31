extends CharacterBody2D
## Dead Cells-inspired Player Controller for Terpene Cells: World Harvest.
## Features: Coyote time, jump buffer, double jump, auto ledge-mantle, Spider-Rune wall climb/jump,
## drop-through platforms, dive slam shockwave, i-frame dodge roll with afterimages & door-smash,
## 3-hit melee combo with weapon crit rules, timed shield parry/reflect, active skills, and Rally HP.

signal player_died
signal skill_cooldowns_updated(cd1: float, max1: float, cd2: float, max2: float)

const BASE_SPEED: float = 172.0
const GRAVITY: float = 920.0
const MAX_FALL_SPEED: float = 470.0
const JUMP_VELOCITY: float = -315.0
const DOUBLE_JUMP_VELOCITY: float = -285.0
const WALL_SLIDE_SPEED: float = 72.0
const ROLL_SPEED: float = 285.0
const ROLL_DURATION: float = 0.28
const ROLL_COOLDOWN: float = 0.36
const SLAM_SPEED: float = 520.0

var facing: int = 1
var world_ref: Node = null

var _anim_time: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer: float = 0.0
var _jumps_left: int = 2
var _wall_climb_energy: float = 0.32

var _is_rolling: bool = false
var _roll_timer: float = 0.0
var _roll_cd: float = 0.0
var _post_roll_crit_timer: float = 0.0

var _is_slamming: bool = false
var _slam_start_y: float = 0.0

var _attack_timer: float = 0.0
var _attack_duration: float = 0.24
var _attack_has_hit: bool = false
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _attack_buffer: float = 0.0
var _active_weapon_color: Color = Color(0.98, 0.80, 0.28)
var _active_weapon_id: String = "kush_cleaver"
var _active_reach: float = 34.0

var _secondary_cd: float = 0.0
var _parry_timer: float = 0.0

var _skill_1_cd: float = 0.0
var _skill_2_cd: float = 0.0

var _invuln_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _drop_through_timer: float = 0.0
var _wall_jump_lock: float = 0.0
var _controls_locked: bool = false

var _afterimages: Array[Dictionary] = []
var _dust_particles: Array[Dictionary] = []
var _scarf_world: Array[Vector2] = []
var _squash: Vector2 = Vector2.ONE
var _sprite: Sprite2D = null
var _weapon_sprite: Sprite2D = null
var _secondary_sprite: Sprite2D = null
var _head_light: PointLight2D = null
var _weapon_tex_cache: Dictionary = {}
var _held_primary_id: String = ""
var _held_secondary_id: String = ""
var _secondary_show_timer: float = 0.0
var _equip_flash_timer: float = 0.0
var _weapon_fx_timer: float = 0.0
var _weapon_tip_local: Vector2 = Vector2(14.0, -18.0)


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 8 # World + one-way platforms
	_setup_sprite_and_light()
	_init_scarf()


func _setup_sprite_and_light() -> void:
	_secondary_sprite = Sprite2D.new()
	_secondary_sprite.centered = true
	_secondary_sprite.z_index = -1
	_secondary_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_secondary_sprite)

	_sprite = Sprite2D.new()
	_sprite.texture = SpriteFactory.make_lit_canvas_texture(
		"res://assets/sprites/hero_sheet.png",
		"res://assets/sprites/hero_sheet_n.png"
	)
	_sprite.hframes = 4
	_sprite.vframes = 2
	_sprite.frame = 0
	_sprite.centered = true
	_sprite.position = Vector2(0.0, -18.0)
	_sprite.scale = Vector2(0.58, 0.58)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)

	_weapon_sprite = Sprite2D.new()
	_weapon_sprite.centered = true
	_weapon_sprite.z_index = 2
	_weapon_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_weapon_sprite)

	_head_light = PointLight2D.new()
	_head_light.texture = SpriteFactory.make_radial_glow_texture(96)
	_head_light.color = Color(0.68, 1.0, 0.62)
	_head_light.energy = 0.65
	_head_light.texture_scale = 1.6
	_head_light.height = 24.0
	_head_light.position = Vector2(0.0, -24.0)
	add_child(_head_light)
	if RunState and RunState.has_signal("extra_life_revived") and not RunState.extra_life_revived.is_connected(_on_extra_life_revived):
		RunState.extra_life_revived.connect(_on_extra_life_revived)
	if RunState and RunState.has_signal("inventory_changed") and not RunState.inventory_changed.is_connected(_on_inventory_changed):
		RunState.inventory_changed.connect(_on_inventory_changed)
	_refresh_held_weapon_textures(false)


func _init_scarf() -> void:
	_scarf_world.clear()
	for i in range(6):
		_scarf_world.append(global_position + Vector2(-float(i * 4), -16.0))


func reset_for_level(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	velocity = Vector2.ZERO
	_is_rolling = false
	_is_slamming = false
	_attack_timer = 0.0
	_parry_timer = 0.0
	_invuln_timer = 0.4
	_jumps_left = 2
	_init_scarf()


func set_controls_locked(locked: bool) -> void:
	_controls_locked = locked
	if locked:
		velocity.x = 0.0


func is_parrying() -> bool:
	return _parry_timer > 0.0


func is_invulnerable() -> bool:
	return _is_rolling or _invuln_timer > 0.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	RunState.update_rally(delta)
	_update_timers(delta)
	_update_visual_fx(delta)

	if _controls_locked:
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)
		move_and_slide()
		_update_scarf(delta)
		queue_redraw()
		return

	_handle_inputs()
	_apply_movement(delta)
	_check_ledge_mantle()
	_update_attack_hitbox()
	_update_scarf(delta)

	var s1_max: float = maxf(0.1, float(RunState.skill_1.get("cooldown", 5.0)) * RunState.get_cooldown_multiplier())
	var s2_max: float = maxf(0.1, float(RunState.skill_2.get("cooldown", 5.0)) * RunState.get_cooldown_multiplier())
	skill_cooldowns_updated.emit(_skill_1_cd, s1_max, _skill_2_cd, s2_max)
	queue_redraw()


func _update_timers(delta: float) -> void:
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_roll_cd = maxf(0.0, _roll_cd - delta)
	_post_roll_crit_timer = maxf(0.0, _post_roll_crit_timer - delta)
	_secondary_cd = maxf(0.0, _secondary_cd - delta)
	_parry_timer = maxf(0.0, _parry_timer - delta)
	_skill_1_cd = maxf(0.0, _skill_1_cd - delta)
	_skill_2_cd = maxf(0.0, _skill_2_cd - delta)
	_invuln_timer = maxf(0.0, _invuln_timer - delta)
	_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	_attack_buffer = maxf(0.0, _attack_buffer - delta)
	_wall_jump_lock = maxf(0.0, _wall_jump_lock - delta)

	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0

	if _drop_through_timer > 0.0:
		_drop_through_timer -= delta
		if _drop_through_timer <= 0.0:
			collision_mask = 1 | 8

	if _is_rolling:
		_roll_timer -= delta
		_afterimages.append({"pos": global_position, "facing": facing, "alpha": 0.55})
		_check_door_smash()
		# Mutation: Resin Shell (Armadillopack) — rolling with a shield in Backpack reflects projectiles!
		var ms_roll: Node = get_node_or_null("/root/MutationSystem")
		if ms_roll and ms_roll.has_method("has_mutation") and ms_roll.has_mutation("resin_shell") and RunState.has_shield_in_backpack():
			_try_reflect_projectiles()
		if _roll_timer <= 0.0:
			_is_rolling = false

	_squash = _squash.lerp(Vector2.ONE, minf(1.0, delta * 14.0))
	_secondary_show_timer = maxf(0.0, _secondary_show_timer - delta)
	_equip_flash_timer = maxf(0.0, _equip_flash_timer - delta)

	if not _is_rolling and not _controls_locked:
		_weapon_fx_timer -= delta
		if _weapon_fx_timer <= 0.0:
			_weapon_fx_timer = 0.11
			var pwid: String = str(RunState.primary_weapon.get("id", "kush_cleaver"))
			_spawn_weapon_particles(pwid, global_position + _weapon_tip_local, "ambient", RunState.primary_weapon)

	if _attack_timer > 0.0:
		_attack_timer -= delta
		if _attack_timer <= 0.0 and _attack_buffer > 0.0:
			_attack_buffer = 0.0
			_start_primary_attack()


func _handle_inputs() -> void:
	# Backpack Swap [B] (Dead Cells Backpack!)
	if Input.is_action_just_pressed("swap_backpack") and not _is_rolling:
		if RunState.swap_backpack_item():
			SoundFX.play("ui_click", -5.0)

	# Heal Flask
	if Input.is_action_just_pressed("heal_flask"):
		if RunState.use_flask():
			SoundFX.play("heal", -4.0)
			_spawn_burst(global_position + Vector2(0, -14), Color(0.40, 1.0, 0.58), 16)

	# Dodge Roll (cancels melee recovery like Dead Cells!)
	if Input.is_action_just_pressed("dodge_roll") and not _is_rolling and _roll_cd <= 0.0:
		_start_roll()
		return

	# Jump / Drop-through / Dive Slam
	if Input.is_action_just_pressed("jump"):
		if Input.is_action_pressed("move_down"):
			if is_on_floor():
				# Drop through one-way platform
				collision_mask = 1
				_drop_through_timer = 0.22
				global_position.y += 2.0
				velocity.y = 65.0
				return
			elif not _is_slamming and not _is_rolling:
				# Dead Cells Dive Smash — passes straight through one-way wooden platforms to solid floor!
				_is_slamming = true
				collision_mask = 1
				_slam_start_y = global_position.y
				_attack_timer = 0.0
				velocity = Vector2(0.0, SLAM_SPEED)
				SoundFX.play("heavy_slash", -5.0)
				return
		_jump_buffer = 0.12

	# Variable jump height
	if Input.is_action_just_released("jump") and velocity.y < -95.0 and not _is_slamming:
		velocity.y *= 0.52

	# Primary melee weapon
	if Input.is_action_just_pressed("attack_primary") and not _is_rolling and not _is_slamming:
		if _attack_timer <= 0.06:
			_start_primary_attack()
		else:
			_attack_buffer = 0.16

	# Secondary weapon (Buckler Parry or Ranged)
	if Input.is_action_just_pressed("attack_secondary") and not _is_rolling and not _is_slamming and _secondary_cd <= 0.0:
		_use_secondary()

	# Skills
	if Input.is_action_just_pressed("skill_1") and _skill_1_cd <= 0.0:
		_cast_skill(RunState.skill_1, 1)
	if Input.is_action_just_pressed("skill_2") and _skill_2_cd <= 0.0:
		_cast_skill(RunState.skill_2, 2)


func _apply_movement(delta: float) -> void:
	var dir: float = Input.get_axis("move_left", "move_right")
	if absf(dir) > 0.1 and not _is_rolling and _wall_jump_lock <= 0.0:
		facing = 1 if dir > 0.0 else -1

	var move_speed: float = BASE_SPEED * RunState.get_move_speed_multiplier()

	if _is_rolling:
		velocity.x = float(facing) * ROLL_SPEED
		velocity.y = minf(velocity.y + GRAVITY * 0.45 * delta, MAX_FALL_SPEED)
	elif _is_slamming:
		velocity.x = 0.0
		velocity.y = SLAM_SPEED
		_afterimages.append({"pos": global_position, "facing": facing, "alpha": 0.45})
	else:
		# Horizontal control with crisp acceleration
		if _wall_jump_lock <= 0.0:
			var target_vx: float = dir * move_speed
			if _attack_timer > 0.0:
				target_vx *= 0.35
			var accel: float = 1850.0 if is_on_floor() else 1250.0
			velocity.x = move_toward(velocity.x, target_vx, accel * delta)

		# Gravity + Spider-Rune wall climb/slide!
		var touching_wall: bool = is_on_wall() and not is_on_floor()
		if touching_wall and absf(dir) > 0.1 and signf(dir) == -signf(get_wall_normal().x):
			if _wall_climb_energy > 0.0 and Input.is_action_pressed("move_up"):
				_wall_climb_energy -= delta
				velocity.y = -135.0
			elif velocity.y > WALL_SLIDE_SPEED:
				velocity.y = WALL_SLIDE_SPEED
			else:
				velocity.y = minf(velocity.y + GRAVITY * 0.7 * delta, WALL_SLIDE_SPEED)
		else:
			velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)

	var was_on_floor: bool = is_on_floor()
	move_and_slide()

	if is_on_floor():
		if not was_on_floor:
			_squash = Vector2(1.18, 0.84)
		if _is_slamming:
			_finish_dive_slam()
		_coyote_timer = 0.12
		_jumps_left = 2
		_wall_climb_energy = 0.34
	elif was_on_floor and velocity.y >= 0.0:
		_coyote_timer = 0.12

	# Execute buffered jump (Ground / Coyote / Wall Jump / Double Jump)
	if _jump_buffer > 0.0 and not _is_rolling and not _is_slamming:
		if _coyote_timer > 0.0:
			velocity.y = JUMP_VELOCITY
			_squash = Vector2(0.86, 1.18)
			_coyote_timer = 0.0
			_jump_buffer = 0.0
			_jumps_left = 1
			SoundFX.play("jump", -7.0)
			_spawn_burst(global_position, Color(0.85, 0.92, 0.80), 5)
		elif is_on_wall():
			var wn: Vector2 = get_wall_normal()
			velocity.x = wn.x * move_speed * 1.15
			velocity.y = JUMP_VELOCITY * 0.95
			_squash = Vector2(0.86, 1.16)
			facing = 1 if wn.x > 0.0 else -1
			_wall_jump_lock = 0.12
			_jump_buffer = 0.0
			_jumps_left = 1
			SoundFX.play("jump", -6.0)
			_spawn_burst(global_position + Vector2(-wn.x * 6.0, -10.0), Color(0.7, 0.95, 0.75), 6)
		elif _jumps_left > 0:
			velocity.y = DOUBLE_JUMP_VELOCITY
			_squash = Vector2(0.88, 1.15)
			_jumps_left -= 1
			_jump_buffer = 0.0
			SoundFX.play("double_jump", -6.0)
			_spawn_burst(global_position, Color(0.45, 0.96, 0.60), 8)


func _check_ledge_mantle() -> void:
	## Dead Cells signature auto-mantle: if airborne near a ledge corner, vault cleanly on top.
	if is_on_floor() or _is_rolling or _is_slamming or velocity.y < -120.0:
		return
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var chest_from: Vector2 = global_position + Vector2(0.0, -12.0)
	var chest_to: Vector2 = chest_from + Vector2(float(facing) * 11.0, 0.0)
	var q1: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(chest_from, chest_to, 1)
	var hit_wall: Dictionary = space.intersect_ray(q1)
	if hit_wall.is_empty():
		return
	# Check if head space just above the ledge is clear
	var head_from: Vector2 = global_position + Vector2(0.0, -24.0)
	var head_to: Vector2 = head_from + Vector2(float(facing) * 13.0, 0.0)
	var q2: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(head_from, head_to, 1)
	if space.intersect_ray(q2).is_empty():
		# Mantle up!
		global_position += Vector2(float(facing) * 7.0, -10.0)
		velocity.y = -110.0
		_jumps_left = 1
		_spawn_burst(global_position, Color(0.8, 0.9, 0.8), 4)


func _start_roll() -> void:
	var dir: float = Input.get_axis("move_left", "move_right")
	if absf(dir) > 0.1:
		facing = 1 if dir > 0.0 else -1
	_is_rolling = true
	_is_slamming = false
	collision_mask = 1 | 8
	_attack_timer = 0.0
	_roll_timer = ROLL_DURATION
	_roll_cd = ROLL_COOLDOWN * RunState.get_cooldown_multiplier()
	_post_roll_crit_timer = 1.25
	SoundFX.play("roll", -5.0)
	_spawn_burst(global_position + Vector2(0, -8), Color(0.45, 0.96, 0.62), 6)
	# Affix: Dodge roll leaves a toxic terpene cloud
	if AffixSystem.any_equipped_has_affix("roll_cloud"):
		_spawn_burst(global_position + Vector2(0, -10), Color(0.32, 0.96, 0.56), 14)
		var cloud_dmg: int = int(round(12.0 * RunState.get_stat_multiplier(GameData.StatType.HYBRID)))
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= 58.0:
				if enemy.has_method("take_hit"):
					enemy.take_hit(cloud_dmg, Vector2(float(facing) * 60.0, -40.0), false, 0.15, true)
	# Mutation: Spore Caltrops (Crow's Foot) — drops sticky resin caltrops that damage & Slow foes!
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_method("has_mutation") and ms.has_mutation("spore_caltrops"):
		_spawn_burst(global_position + Vector2(0, -4), Color(0.45, 0.92, 1.0), 12)
		var caltrop_dmg: int = int(round(14.0 * RunState.get_stat_multiplier(GameData.StatType.HYBRID)))
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= 68.0:
				if enemy.has_method("apply_status"):
					enemy.apply_status("slow", 3.0)
				if enemy.has_method("take_hit"):
					enemy.take_hit(caltrop_dmg, Vector2(-float(facing) * 50.0, -35.0), false, 0.12, false)


func _finish_dive_slam() -> void:
	_is_slamming = false
	collision_mask = 1 | 8
	_squash = Vector2(1.26, 0.76)
	var drop_dist: float = maxf(0.0, global_position.y - _slam_start_y)
	SoundFX.play("slam", -3.0)
	if world_ref and world_ref.has_method("add_camera_shake"):
		world_ref.add_camera_shake(0.55)
	_spawn_burst(global_position, Color(1.0, 0.82, 0.30), 16)

	var slam_dmg: int = int(round((22.0 + minf(drop_dist * 0.18, 36.0)) * RunState.get_stat_multiplier(GameData.StatType.INDICA)))
	var radius: float = 54.0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= radius:
			if enemy.has_method("take_hit"):
				var kb_dir: float = signf(enemy.global_position.x - global_position.x)
				if kb_dir == 0.0:
					kb_dir = float(facing)
				enemy.take_hit(slam_dmg, Vector2(kb_dir * 170.0, -130.0), true, 0.95, false)
	_check_door_smash()


func _start_primary_attack() -> void:
	var w: Dictionary = RunState.primary_weapon
	_combo_step = (_combo_step % 3) + 1
	_combo_reset_timer = 0.72
	_attack_duration = float(w.get("attack_time", 0.24))
	_attack_timer = _attack_duration
	_attack_has_hit = false
	_active_weapon_color = w.get("color", Color(0.98, 0.80, 0.28))
	_active_weapon_id = str(w.get("id", "kush_cleaver"))
	_active_reach = float(w.get("range", 34.0))

	# Forward micro-lunge (Dead Cells combat snap!)
	velocity.x = float(facing) * float(w.get("lunge", 95.0))
	_spawn_weapon_particles(_active_weapon_id, global_position + Vector2(float(facing) * 16.0, -16.0), "swing", w)
	if float(w.get("attack_time", 0.24)) > 0.35:
		SoundFX.play("heavy_slash", -5.0)
	else:
		SoundFX.play("slash", -5.0)


func _update_attack_hitbox() -> void:
	if _attack_timer <= 0.0 or _attack_has_hit:
		return
	var elapsed: float = _attack_duration - _attack_timer
	if elapsed < _attack_duration * 0.25:
		return
	_attack_has_hit = true
	_check_door_smash()

	var w: Dictionary = RunState.primary_weapon
	var base_dmg: int = RunState.get_gear_damage(w)
	var reach: float = float(w.get("range", 34.0))
	var hit_origin: Vector2 = global_position + Vector2(float(facing) * (reach * 0.55), -13.0)
	var hit_any: bool = false
	var ms: Node = get_node_or_null("/root/MutationSystem")

	# Check Botanical Support mutation proximity to player turrets/traps
	var near_deployable: bool = false
	if world_ref and world_ref.has_node("Entities"):
		for node in world_ref.get_node("Entities").get_children():
			if is_instance_valid(node) and node.has_method("setup") and node.get("kind") in ["turret", "trap"]:
				if node.global_position.distance_to(global_position) <= 145.0:
					near_deployable = true
					break

	var extra_statuses: Array = AffixSystem.get_on_hit_statuses(w) if AffixSystem and AffixSystem.has_method("get_on_hit_statuses") else []
	if ms and ms.has_method("has_mutation") and ms.has_mutation("serrated_trim") and not extra_statuses.has("bleed"):
		extra_statuses.append("bleed")

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var diff: Vector2 = (enemy.global_position + Vector2(0, -12)) - hit_origin
		if absf(diff.x) <= reach * 0.82 and absf(diff.y) <= 26.0:
			var target_poisoned: bool = enemy.has_method("is_poisoned") and enemy.is_poisoned()
			var target_stunned: bool = enemy.has_method("is_stunned") and enemy.is_stunned()
			var target_rooted: bool = enemy.has_method("is_rooted") and enemy.is_rooted()
			var target_bleeding: bool = enemy.has_method("is_bleeding") and enemy.is_bleeding()
			var target_burning: bool = enemy.has_method("is_burning") and enemy.is_burning()
			var target_slowed: bool = enemy.has_method("is_slowed") and enemy.is_slowed()

			var is_crit: bool = false
			if int(w.get("combo_crit_step", 0)) == _combo_step:
				is_crit = true
			if bool(w.get("crit_after_roll", false)) and _post_roll_crit_timer > 0.0:
				is_crit = true
			if bool(w.get("crit_on_stunned", false)) and target_stunned:
				is_crit = true
			if bool(w.get("crit_on_poison", false)) and (target_poisoned or target_burning):
				is_crit = true

			var affix_mult: float = AffixSystem.get_damage_multiplier(w, target_poisoned, target_stunned, target_rooted, target_bleeding, target_burning, target_slowed)
			var mut_mult: float = float(ms.get_damage_bonus_mult(near_deployable)) if (ms and ms.has_method("get_damage_bonus_mult")) else 1.0
			var crit_mult: float = float(w.get("crit_mult", 1.8)) if is_crit else 1.0
			var final_dmg: int = int(round(float(base_dmg) * crit_mult * affix_mult * mut_mult))
			var kb: Vector2 = Vector2(float(facing) * float(w.get("knockback", 130.0)), -85.0)
			var stun_dur: float = float(w.get("stun_duration", 0.20))
			var apply_poison: bool = bool(w.get("apply_poison", false)) or AffixSystem.has_affix(w, "apply_poison")
			if enemy.has_method("take_hit"):
				enemy.take_hit(final_dmg, kb, is_crit, stun_dur, apply_poison, extra_statuses)
			hit_any = true
			# Dead Cells Rally HP recovery!
			RunState.recover_rally(float(final_dmg) * 0.26)
			if ms and ms.has_method("on_melee_hit"):
				ms.on_melee_hit()
			# Mutation: Frost Resin (Heart of Ice) — hitting CC'd foes reduces skill cooldowns!
			if ms and ms.has_method("has_mutation") and ms.has_mutation("frost_resin") and (target_stunned or target_rooted or target_slowed):
				_skill_1_cd = maxf(0.0, _skill_1_cd - 1.2)
				_skill_2_cd = maxf(0.0, _skill_2_cd - 1.2)
			# Affix: Critical strikes restore HP + bespoke weapon crit particles
			if is_crit:
				_spawn_weapon_particles(_active_weapon_id, enemy.global_position + Vector2(0, -14), "crit", w)
				var heal_amt: int = AffixSystem.get_crit_heal_amount(w)
				if heal_amt > 0:
					RunState.heal(heal_amt)
					_spawn_burst(global_position + Vector2(0, -18), Color(0.42, 0.98, 0.56), 5)

	if hit_any and world_ref:
		if world_ref.has_method("trigger_hitstop"):
			world_ref.trigger_hitstop(0.045 if _combo_step == 3 else 0.025)
		if world_ref.has_method("add_camera_shake"):
			world_ref.add_camera_shake(0.32 if _combo_step == 3 else 0.16)


func _use_secondary() -> void:
	var w: Dictionary = RunState.secondary_weapon
	var wid: String = str(w.get("id", "hemp_buckler"))
	var kind: String = str(w.get("kind", "shield"))
	_secondary_cd = float(w.get("cooldown", 0.42)) * RunState.get_cooldown_multiplier()
	_secondary_show_timer = 0.30

	if kind == "shield":
		_parry_timer = float(w.get("parry_window", 0.28))
		SoundFX.play("slash", -7.0, 0.15)
		_spawn_weapon_particles(wid, global_position + Vector2(float(facing) * 14.0, -16.0), "swing", w)
		# Immediately check for enemy projectiles in parry arc!
		_try_reflect_projectiles()
	elif kind == "ranged":
		SoundFX.play("shoot", -5.0)
		_spawn_weapon_particles(wid, global_position + Vector2(float(facing) * 15.0, -16.0), "swing", w)
		var dmg: int = RunState.get_gear_damage(w)
		var speed: float = float(w.get("projectile_speed", 430.0))
		var burst: int = int(w.get("burst_count", 1))
		var poison: bool = bool(w.get("apply_poison", false)) or AffixSystem.has_affix(w, "apply_poison")
		var col: Color = w.get("color", Color(0.36, 0.92, 0.54))
		if world_ref and world_ref.has_method("spawn_projectile"):
			for i in range(burst):
				var spread: float = (float(i) - float(burst - 1) * 0.5) * 0.11
				var vel: Vector2 = Vector2(float(facing) * cos(spread), sin(spread)) * speed
				world_ref.spawn_projectile({
					"pos": global_position + Vector2(float(facing) * 10.0, -14.0),
					"vel": vel,
					"damage": dmg,
					"from_player": true,
					"kind": "bolt",
					"color": col,
					"poison": poison,
				})


func _try_reflect_projectiles() -> void:
	var w: Dictionary = RunState.secondary_weapon
	if _is_rolling and RunState.has_shield_in_backpack():
		w = RunState.backpack_item
	var parry_center: Vector2 = global_position + Vector2(float(facing) * 12.0, -14.0)
	for proj in get_tree().get_nodes_in_group("enemy_projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(parry_center) <= 32.0:
			if proj.has_method("reflect_by_player"):
				proj.reflect_by_player(RunState.get_gear_damage(w) * 2)
				on_successful_parry(proj.global_position)


func on_successful_parry(at_pos: Vector2) -> void:
	SoundFX.play("parry", -2.0, 0.04)
	_parry_timer = 0.0
	_secondary_cd = 0.05 # Reset parry cooldown on success (classic Dead Cells!)
	_invuln_timer = 0.35
	var heal_amt: int = 8
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_method("has_mutation") and ms.has_mutation("counter_strain"):
		heal_amt += int(round(float(RunState.max_hp) * 0.10))
		_skill_1_cd = maxf(0.0, _skill_1_cd - 3.0)
		_skill_2_cd = maxf(0.0, _skill_2_cd - 3.0)
	RunState.heal(heal_amt)
	_spawn_burst(at_pos, Color(0.85, 0.65, 1.0), 16)
	# Affix: Parrying unleashes a stunning Indica frost nova
	if AffixSystem.any_equipped_has_affix("parry_nova"):
		_spawn_burst(global_position + Vector2(0, -14), Color(0.62, 0.78, 1.0), 22)
		var nova_dmg: int = int(round(24.0 * RunState.get_stat_multiplier(GameData.StatType.INDICA)))
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= 74.0:
				if enemy.has_method("take_hit"):
					var kb_dir: float = signf(enemy.global_position.x - global_position.x)
					if kb_dir == 0.0:
						kb_dir = float(facing)
					enemy.take_hit(nova_dmg, Vector2(kb_dir * 180.0, -110.0), true, 1.4, false)
	if world_ref:
		if world_ref.has_method("trigger_hitstop"):
			world_ref.trigger_hitstop(0.08)
		if world_ref.has_method("add_camera_shake"):
			world_ref.add_camera_shake(0.42)
		if world_ref.has_method("spawn_damage_number"):
			world_ref.spawn_damage_number(global_position + Vector2(0, -30), "PARRY!", Color(0.85, 0.65, 1.0), true)


func _cast_skill(skill: Dictionary, slot_num: int) -> void:
	var cd: float = float(skill.get("cooldown", 6.0)) * RunState.get_cooldown_multiplier()
	if slot_num == 1:
		_skill_1_cd = cd
	else:
		_skill_2_cd = cd

	var kind: String = str(skill.get("kind", "grenade"))
	var dmg: int = RunState.get_gear_damage(skill)
	var col: Color = skill.get("color", Color(1.0, 0.82, 0.22))

	if kind == "grenade":
		SoundFX.play("shoot", -4.0)
		if world_ref and world_ref.has_method("spawn_projectile"):
			world_ref.spawn_projectile({
				"pos": global_position + Vector2(float(facing) * 8.0, -16.0),
				"vel": Vector2(float(facing) * 215.0, -175.0),
				"damage": dmg,
				"radius": float(skill.get("radius", 62.0)),
				"from_player": true,
				"kind": "grenade",
				"color": col,
			})
	elif kind == "turret":
		SoundFX.play("pickup", -4.0)
		if world_ref and world_ref.has_method("spawn_projectile"):
			world_ref.spawn_projectile({
				"pos": global_position + Vector2(float(facing) * 14.0, -6.0),
				"vel": Vector2.ZERO,
				"damage": dmg,
				"duration": float(skill.get("duration", 10.0)),
				"fire_interval": float(skill.get("fire_interval", 0.65)),
				"from_player": true,
				"kind": "turret",
				"color": col,
			})
	elif kind == "trap":
		SoundFX.play("pickup", -4.0)
		if world_ref and world_ref.has_method("spawn_projectile"):
			world_ref.spawn_projectile({
				"pos": global_position + Vector2(float(facing) * 14.0, -2.0),
				"vel": Vector2.ZERO,
				"damage": dmg,
				"duration": float(skill.get("duration", 12.0)),
				"root_duration": float(skill.get("root_duration", 2.8)),
				"from_player": true,
				"kind": "trap",
				"color": col,
			})
	elif kind == "nova":
		SoundFX.play("explosion", -3.0)
		var rad: float = float(skill.get("radius", 78.0))
		_spawn_burst(global_position + Vector2(0, -12), col, 24)
		if world_ref and world_ref.has_method("add_camera_shake"):
			world_ref.add_camera_shake(0.45)
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= rad:
				if enemy.has_method("take_hit"):
					var kb_dir: float = signf(enemy.global_position.x - global_position.x)
					if kb_dir == 0.0:
						kb_dir = float(facing)
					enemy.take_hit(dmg, Vector2(kb_dir * 220.0, -135.0), true, 0.7, true)


func _check_door_smash() -> void:
	for door in get_tree().get_nodes_in_group("breakable_doors"):
		if is_instance_valid(door) and door.global_position.distance_to(global_position) <= 42.0:
			if door.has_method("smash"):
				door.smash(facing)


func _on_extra_life_revived() -> void:
	_invuln_timer = 2.0
	_spawn_burst(global_position + Vector2(0, -14), Color(0.42, 1.0, 0.68), 26)
	SoundFX.play("heal", -2.0)
	if world_ref and world_ref.has_method("add_camera_shake"):
		world_ref.add_camera_shake(0.50)
	for proj in get_tree().get_nodes_in_group("enemy_projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(global_position) <= 165.0:
			proj.queue_free()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= 145.0:
			if enemy.has_method("take_hit"):
				var kb_dir: float = signf(enemy.global_position.x - global_position.x)
				if kb_dir == 0.0:
					kb_dir = float(facing)
				enemy.take_hit(18, Vector2(kb_dir * 240.0, -140.0), false, 1.2, false)


func take_damage(amount: int, knockback: Vector2, attacker: Node = null) -> void:
	var ms: Node = get_node_or_null("/root/MutationSystem")
	var armadillo: bool = _is_rolling and ms and ms.has_method("has_mutation") and ms.has_mutation("resin_shell") and RunState.has_shield_in_backpack()
	if _parry_timer > 0.0 or armadillo:
		# Successful melee parry (manual or Armadillopack roll-parry!)
		on_successful_parry(global_position + Vector2(float(facing) * 10.0, -14.0))
		if attacker and is_instance_valid(attacker) and attacker.has_method("take_hit"):
			var sh: Dictionary = RunState.backpack_item if armadillo else RunState.secondary_weapon
			var parry_dmg: int = RunState.get_gear_damage(sh)
			var stun_bonus: float = 1.0 + float(int(RunState.stat_levels.get(GameData.StatType.INDICA, 1)) - 1) * 0.10
			attacker.take_hit(parry_dmg, Vector2(float(facing) * 190.0, -110.0), true, 1.5 * stun_bonus, false)
		return

	if is_invulnerable() or RunState.hp <= 0:
		return

	var dealt: int = RunState.take_damage(amount)
	if dealt <= 0:
		_invuln_timer = 0.45
		return
	_invuln_timer = 0.68
	_hit_flash_timer = 0.16
	velocity = knockback
	SoundFX.play("hurt", -2.0)
	_spawn_burst(global_position + Vector2(0, -12), Color(1.0, 0.30, 0.35), 14)

	if world_ref:
		if world_ref.has_method("trigger_hitstop"):
			world_ref.trigger_hitstop(0.06)
		if world_ref.has_method("add_camera_shake"):
			world_ref.add_camera_shake(0.55)
		if world_ref.has_method("spawn_damage_number"):
			world_ref.spawn_damage_number(global_position + Vector2(0, -28), "-%d" % dealt, Color(1.0, 0.32, 0.38), false)

	if RunState.hp <= 0:
		set_controls_locked(true)
		player_died.emit()


func _get_weapon_texture(wid: String) -> Texture2D:
	if wid == "":
		return null
	if _weapon_tex_cache.has(wid):
		return _weapon_tex_cache[wid] as Texture2D
	var tex: Texture2D = SpriteFactory.make_lit_canvas_texture(
		"res://assets/icons/%s.png" % wid,
		"res://assets/icons/%s_n.png" % wid
	)
	_weapon_tex_cache[wid] = tex
	return tex


func _on_inventory_changed() -> void:
	_refresh_held_weapon_textures(true)


func _refresh_held_weapon_textures(with_fx: bool) -> void:
	var p_id: String = str(RunState.primary_weapon.get("id", "kush_cleaver"))
	var s_id: String = str(RunState.secondary_weapon.get("id", "hemp_buckler"))
	if _weapon_sprite and p_id != _held_primary_id:
		_held_primary_id = p_id
		_weapon_sprite.texture = _get_weapon_texture(p_id)
		if with_fx:
			_equip_flash_timer = 0.28
			_spawn_weapon_particles(p_id, global_position + _weapon_tip_local, "equip", RunState.primary_weapon)
	if _secondary_sprite and s_id != _held_secondary_id:
		_held_secondary_id = s_id
		_secondary_sprite.texture = _get_weapon_texture(s_id)
		if with_fx:
			_secondary_show_timer = 0.48
			_equip_flash_timer = 0.24
			_spawn_weapon_particles(s_id, global_position + Vector2(float(facing) * 11.0, -16.0), "equip", RunState.secondary_weapon)


func _spawn_weapon_particles(wid: String, origin: Vector2, mode: String, gear: Dictionary) -> void:
	var count: int = 1
	if mode == "swing":
		count = 7
	elif mode == "equip":
		count = 12
	elif mode == "crit":
		count = 14

	var f: float = float(facing)
	for i in range(count):
		var col: Color = gear.get("color", Color(0.98, 0.82, 0.28))
		var vel: Vector2 = Vector2(randf_range(-16.0, 16.0), randf_range(-34.0, -12.0))
		var grav: float = -18.0
		var shape: String = "dot"
		var life: float = randf_range(0.28, 0.56)
		var size: float = randf_range(1.6, 2.8)
		var pos: Vector2 = origin + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))

		match wid:
			"kush_cleaver":
				# Sunlit golden limonene pollen motes + emerald glints
				col = Color(1.0, 0.88, 0.28) if randf() < 0.65 else Color(0.42, 0.98, 0.52)
				shape = "spark" if randf() < 0.55 else "dot"
				grav = -32.0
				if mode == "ambient":
					vel = Vector2(randf_range(-12.0, 12.0) - f * 8.0, randf_range(-28.0, -12.0))
				else:
					vel = Vector2(f * randf_range(40.0, 135.0) + randf_range(-25.0, 25.0), randf_range(-85.0, 35.0))
					life = randf_range(0.22, 0.44)
			"ganja_glaive":
				# Blue Mountain emerald-teal wind wisps & drifting leaf petals
				col = Color(0.26, 0.98, 0.68) if randf() < 0.65 else Color(0.76, 1.0, 0.92)
				shape = "leaf" if randf() < 0.6 else "spark"
				grav = -14.0
				if mode == "ambient":
					vel = Vector2(-f * randf_range(14.0, 34.0), randf_range(-16.0, 6.0))
				else:
					vel = Vector2(f * randf_range(85.0, 195.0), randf_range(-42.0, 42.0))
					life = randf_range(0.20, 0.42)
			"hash_hammer":
				# Heavy Charas Press amethyst-purple crystal shards & violet sparks
				col = Color(0.76, 0.38, 1.0) if randf() < 0.65 else Color(0.95, 0.78, 1.0)
				shape = "shard"
				grav = 90.0
				size = randf_range(2.0, 3.4)
				if mode == "ambient":
					vel = Vector2(randf_range(-14.0, 14.0), randf_range(-22.0, -4.0))
					grav = 38.0
				else:
					var ang: float = randf_range(-PI, 0.25)
					var spd: float = randf_range(55.0, 165.0)
					vel = Vector2(cos(ang) * spd + f * 35.0, sin(ang) * spd - 20.0)
					grav = 210.0
					life = randf_range(0.26, 0.50)
			"dab_scythe":
				# Dripping molten golden-orange amber rosin drops + heat wisps
				var is_wisp: bool = randf() < 0.25
				col = Color(1.0, 0.62, 0.14) if not is_wisp else Color(1.0, 0.88, 0.36)
				shape = "dot" if is_wisp else "drop"
				if mode == "ambient":
					if is_wisp:
						vel = Vector2(randf_range(-8.0, 8.0), randf_range(-28.0, -14.0))
						grav = -25.0
					else:
						vel = Vector2(randf_range(-8.0, 8.0), randf_range(8.0, 22.0))
						grav = 145.0
				else:
					vel = Vector2(f * randf_range(45.0, 140.0) + randf_range(-28.0, 28.0), randf_range(-70.0, 45.0))
					grav = 195.0
					life = randf_range(0.24, 0.48)
			"hemp_buckler":
				# Protective emerald & royal-violet botanical ward sparkles
				col = Color(0.38, 0.96, 0.56) if randf() < 0.5 else Color(0.76, 0.52, 1.0)
				shape = "ring" if (i == 0 and mode != "ambient") else "spark"
				grav = -12.0
				var ba: float = randf_range(0.0, TAU)
				var bspd: float = randf_range(12.0, 28.0) if mode == "ambient" else randf_range(35.0, 95.0)
				vel = Vector2(cos(ba) * bspd, sin(ba) * bspd)
			"terpene_bow":
				# Toxic emerald-cyan resin droplets & arrow-nock mist
				col = Color(0.32, 0.98, 0.78) if randf() < 0.6 else Color(0.42, 0.96, 0.48)
				shape = "drop" if randf() < 0.55 else "dot"
				grav = 65.0 if shape == "drop" else -16.0
				if mode == "ambient":
					vel = Vector2(randf_range(-10.0, 10.0), randf_range(-10.0, 14.0))
				else:
					vel = Vector2(f * randf_range(70.0, 165.0), randf_range(-38.0, 38.0))
			"haze_repeater":
				# Crackling neon magenta & electric cyan plasma sparks
				col = Color(0.94, 0.36, 0.98) if randf() < 0.55 else Color(0.30, 0.94, 1.0)
				shape = "spark"
				grav = 0.0
				if mode == "ambient":
					vel = Vector2(randf_range(-28.0, 28.0), randf_range(-24.0, 24.0))
					life = randf_range(0.14, 0.28)
				else:
					vel = Vector2(f * randf_range(95.0, 210.0), randf_range(-48.0, 48.0))
					life = randf_range(0.16, 0.34)
			_:
				shape = "dot"
				grav = -18.0

		if mode == "equip":
			var ea: float = (float(i) / float(maxi(1, count))) * TAU + randf_range(-0.2, 0.2)
			var espd: float = randf_range(42.0, 108.0)
			vel = Vector2(cos(ea) * espd, sin(ea) * espd - 18.0)
			life = randf_range(0.28, 0.52)
			size = randf_range(2.0, 3.4)
		elif mode == "crit":
			size *= 1.25

		_dust_particles.append({
			"pos": pos,
			"vel": vel,
			"grav": grav,
			"life": life,
			"max_life": life,
			"color": col,
			"size": size,
			"shape": shape,
			"rot": randf_range(0.0, TAU),
		})

	# Rare / Epic / Legendary weapon shimmer spark
	var rarity: String = str(gear.get("rarity", "Common"))
	if rarity != "Common" and (mode != "ambient" or randf() < 0.35):
		var rc: Color = gear.get("rarity_color", Color(0.98, 0.84, 0.30))
		_dust_particles.append({
			"pos": origin + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)),
			"vel": Vector2(randf_range(-18.0, 18.0), randf_range(-42.0, -18.0)),
			"grav": -15.0,
			"life": 0.42,
			"max_life": 0.42,
			"color": rc,
			"size": 3.0,
			"shape": "spark",
			"rot": 0.0,
		})


func _spawn_burst(pos: Vector2, color: Color, count: int) -> void:
	for _i in range(count):
		var a: float = randf_range(0.0, TAU)
		var spd: float = randf_range(30.0, 130.0)
		_dust_particles.append({
			"pos": pos,
			"vel": Vector2(cos(a) * spd, sin(a) * spd - 25.0),
			"grav": 220.0,
			"life": randf_range(0.18, 0.42),
			"max_life": 0.42,
			"color": color,
			"size": randf_range(1.5, 3.2),
			"shape": "dot",
			"rot": 0.0,
		})


func _update_visual_fx(delta: float) -> void:
	var kept_after: Array[Dictionary] = []
	for a in _afterimages:
		a["alpha"] = float(a["alpha"]) - delta * 2.6
		if float(a["alpha"]) > 0.02:
			kept_after.append(a)
	_afterimages = kept_after

	var kept_dust: Array[Dictionary] = []
	for p in _dust_particles:
		p["life"] = float(p["life"]) - delta
		if float(p["life"]) > 0.0:
			var pv: Vector2 = p["vel"]
			pv.y += float(p.get("grav", 220.0)) * delta
			p["vel"] = pv
			p["pos"] = p["pos"] + pv * delta
			p["rot"] = float(p.get("rot", 0.0)) + delta * 5.0
			kept_dust.append(p)
	_dust_particles = kept_dust


func _update_scarf(delta: float) -> void:
	if _scarf_world.is_empty():
		_init_scarf()
	var anchor: Vector2 = global_position + Vector2(-float(facing) * 3.0, -17.0)
	_scarf_world[0] = anchor
	for i in range(1, _scarf_world.size()):
		var prev: Vector2 = _scarf_world[i - 1]
		var cur: Vector2 = _scarf_world[i]
		var wind: Vector2 = Vector2(-float(facing) * 26.0, sin(_anim_time * 10.0 + float(i)) * 12.0 + 18.0)
		cur += wind * delta
		var diff: Vector2 = cur - prev
		if diff.length() > 4.2:
			cur = prev + diff.normalized() * 4.2
		_scarf_world[i] = cur


func _sync_held_weapons() -> void:
	_refresh_held_weapon_textures(false)
	if not _weapon_sprite or not _secondary_sprite:
		return

	if _is_rolling:
		_weapon_sprite.visible = false
		_secondary_sprite.visible = false
		return

	_weapon_sprite.visible = _weapon_sprite.texture != null
	_secondary_sprite.visible = _secondary_sprite.texture != null

	var f: float = float(facing)
	var p_id: String = _held_primary_id
	var s_id: String = _held_secondary_id
	var s_kind: String = str(RunState.secondary_weapon.get("kind", "shield"))

	var p_base_scale: float = 0.44
	if p_id == "ganja_glaive":
		p_base_scale = 0.54
	elif p_id == "hash_hammer" or p_id == "dab_scythe":
		p_base_scale = 0.48

	var s_base_scale: float = 0.40 if s_kind == "shield" else 0.42
	var flash_boost: float = (_equip_flash_timer / 0.28) if _equip_flash_timer > 0.0 else 0.0
	var base_mod: Color = _sprite.modulate if _sprite else Color.WHITE
	if flash_boost > 0.0:
		base_mod = Color(1.0 + flash_boost * 1.1, 1.0 + flash_boost * 1.1, 1.0 + flash_boost * 0.9, base_mod.a)

	var hop: float = 0.0
	var running: bool = is_on_floor() and absf(velocity.x) > 18.0 and _attack_timer <= 0.0 and _parry_timer <= 0.0
	if running:
		hop = absf(sin(_anim_time * 14.0)) * -1.8
	var breathe: float = sin(_anim_time * 4.0) * 0.7

	var p_pos: Vector2 = Vector2(f * 10.5, -16.5 + breathe)
	var p_rot: float = 0.16 * f
	var p_scale: float = p_base_scale * (1.0 + flash_boost * 0.24)
	var p_z: int = 2

	var s_pos: Vector2 = Vector2(-f * 7.5, -17.0 + hop + breathe * 0.5)
	var s_rot: float = (-0.18 if s_kind == "shield" else -0.42) * f
	var s_scale: float = s_base_scale * 0.86
	var s_z: int = -1

	var showing_sec: bool = _parry_timer > 0.0 or _secondary_show_timer > 0.0
	if showing_sec:
		s_z = 3
		p_z = -1
		p_pos = Vector2(-f * 5.0, -16.0)
		p_rot = -0.35 * f
		if s_kind == "shield":
			s_pos = Vector2(f * 12.0, -16.5)
			s_rot = 0.0
			s_scale = s_base_scale * 1.14
		else:
			var kick: float = (_secondary_show_timer / 0.30) * 3.0
			s_pos = Vector2(f * (12.5 - kick), -17.0)
			# Icons point 45 deg up-right; +PI/4 aims straight horizontal forward!
			s_rot = (PI * 0.25) * f
			s_scale = s_base_scale * 1.10
	elif _attack_timer > 0.0:
		var prog: float = clampf(1.0 - (_attack_timer / maxf(0.01, _attack_duration)), 0.0, 1.0)
		var is_heavy: bool = _combo_step == 3 or float(RunState.primary_weapon.get("attack_time", 0.24)) > 0.35
		p_scale = p_base_scale * (1.20 if is_heavy else 1.12)
		if p_id == "ganja_glaive":
			# Piercing forward spear thrust
			var thrust: float = sin(prog * PI)
			p_pos = Vector2(f * (9.5 + thrust * 13.0), -16.5)
			p_rot = (PI * 0.25) * f
		elif is_heavy:
			# Overhead slam arc (high windup -> crashing forward impact)
			var swing_t: float = clampf((prog - 0.18) / 0.82, 0.0, 1.0)
			var ease_s: float = swing_t * swing_t * (3.0 - 2.0 * swing_t)
			p_pos = Vector2(f * lerpf(3.0, 16.5, ease_s), lerpf(-28.0, -11.5, ease_s))
			p_rot = lerpf(-1.15, 1.48, ease_s) * f
		elif _combo_step == 2:
			# Rising reverse slash
			p_pos = Vector2(f * (10.0 + sin(prog * PI) * 8.0), lerpf(-12.5, -22.5, prog))
			p_rot = lerpf(1.25, -0.95, prog) * f
		else:
			# Crisp downward diagonal cleave
			p_pos = Vector2(f * (10.0 + sin(prog * PI) * 8.5), lerpf(-22.0, -12.5, prog))
			p_rot = lerpf(-0.92, 1.32, prog) * f
	elif _is_slamming:
		p_pos = Vector2(f * 6.0, -13.0)
		p_rot = 1.85 * f
		p_scale = p_base_scale * 1.12
	elif not is_on_floor():
		p_pos = Vector2(f * 11.0, -19.0)
		p_rot = (-0.22 if velocity.y < 0.0 else 0.42) * f
		s_pos = Vector2(-f * 8.0, -19.5)
	elif running:
		var stride: float = sin(_anim_time * 14.0) * 1.8
		p_pos = Vector2(f * (10.5 + stride), -16.5 + hop)
		p_rot = (0.28 + sin(_anim_time * 14.0) * 0.14) * f
	else:
		# Idle signature stance per weapon!
		if p_id == "hash_hammer":
			p_pos = Vector2(f * 8.5, -18.5 + breathe)
			p_rot = -0.18 * f
		elif p_id == "dab_scythe":
			p_pos = Vector2(f * 10.0, -18.0 + breathe)
			p_rot = 0.06 * f
		elif p_id == "ganja_glaive":
			p_pos = Vector2(f * 11.5, -17.5 + breathe)
			p_rot = 0.24 * f

	_weapon_sprite.flip_h = facing < 0
	_weapon_sprite.position = p_pos
	_weapon_sprite.rotation = p_rot
	_weapon_sprite.scale = Vector2(p_scale, p_scale) * _squash
	_weapon_sprite.z_index = p_z
	_weapon_sprite.modulate = base_mod

	_secondary_sprite.flip_h = facing < 0
	_secondary_sprite.position = s_pos
	_secondary_sprite.rotation = s_rot
	_secondary_sprite.scale = Vector2(s_scale, s_scale) * _squash
	_secondary_sprite.z_index = s_z
	if _parry_timer > 0.0 and s_kind == "shield":
		_secondary_sprite.modulate = Color(1.45, 1.20, 1.75, base_mod.a)
	else:
		_secondary_sprite.modulate = Color(base_mod.r * 0.92, base_mod.g * 0.92, base_mod.b * 0.92, base_mod.a)

	# Track exact rotated tip of primary weapon for ambient weapon particles!
	var tip_dist: float = 12.5 if p_id == "ganja_glaive" else 9.5
	var base_tip: Vector2 = Vector2(f * tip_dist * 0.72, -tip_dist * 0.72)
	_weapon_tip_local = p_pos + base_tip.rotated(p_rot)


func _sync_hero_sprite() -> void:
	if not _sprite:
		return
	_sprite.flip_h = facing < 0
	var base_scale: float = 0.58
	if _hit_flash_timer > 0.0:
		_sprite.modulate = Color(3.2, 3.2, 3.2, 1.0)
	elif _invuln_timer > 0.0 and int(_anim_time * 24.0) % 2 == 0:
		_sprite.modulate = Color(1.0, 1.0, 1.0, 0.55)
	else:
		_sprite.modulate = Color.WHITE

	# Frame map (4x2 hero_sheet.png):
	# 0: Idle, 1: Run A, 2: Run B, 3: Jump/Air
	# 4: Slash, 5: Heavy/3rd Crit Slash, 6: Dodge Roll, 7: Shield Parry
	if _is_rolling:
		_sprite.frame = 6
		_sprite.rotation = _anim_time * 18.0 * float(facing)
		_sprite.position = Vector2(0.0, -14.0)
		_sprite.scale = Vector2(base_scale, base_scale)
		_sync_held_weapons()
		return

	_sprite.rotation = 0.0
	_sprite.position = Vector2(0.0, -18.0)

	if _parry_timer > 0.0 or _secondary_show_timer > 0.0:
		_sprite.frame = 7
		_sprite.scale = Vector2(base_scale * 1.04, base_scale * 1.04) * _squash
	elif _attack_timer > 0.0:
		var is_heavy: bool = _combo_step == 3 or float(RunState.primary_weapon.get("attack_time", 0.24)) > 0.35
		_sprite.frame = 5 if is_heavy else 4
		_sprite.scale = Vector2(base_scale * 1.06, base_scale * 1.04) * _squash
	elif _is_slamming or not is_on_floor():
		_sprite.frame = 3
		_sprite.scale = Vector2(base_scale * (0.94 if _is_slamming else 1.0), base_scale * (1.12 if _is_slamming else 1.0)) * _squash
	elif absf(velocity.x) > 18.0:
		_sprite.frame = 1 if int(_anim_time * 11.0) % 2 == 0 else 2
		var hop: float = absf(sin(_anim_time * 14.0)) * -1.8
		_sprite.position = Vector2(0.0, -18.0 + hop)
		_sprite.scale = Vector2(base_scale, base_scale) * _squash
	else:
		_sprite.frame = 0
		var breathe: float = sin(_anim_time * 4.0) * 0.025
		_sprite.scale = Vector2(base_scale * (1.0 - breathe), base_scale * (1.0 + breathe)) * _squash

	_sync_held_weapons()


func _draw() -> void:
	_sync_hero_sprite()

	# Afterimages during roll/slam
	for a in _afterimages:
		var local_p: Vector2 = a["pos"] - global_position
		draw_circle(local_p + Vector2(0, -14), 9.0, Color(0.56, 0.38, 0.96, float(a["alpha"]) * 0.45))

	# Armadillopack (Resin Shell) shimmering parry aura during roll!
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if _is_rolling and ms and ms.has_method("has_mutation") and ms.has_mutation("resin_shell") and RunState.has_shield_in_backpack():
		draw_arc(Vector2(0, -14), 16.0, 0.0, TAU, 18, Color(0.76, 0.50, 1.0, 0.92), 2.5)

	# Second Wind (Disengagement) invulnerable barrier aura!
	if ms and ms.has_method("is_barrier_active") and ms.is_barrier_active():
		draw_arc(Vector2(0, -16), 20.0 + sin(_anim_time * 12.0) * 1.5, 0.0, TAU, 20, Color(0.45, 0.92, 1.0, 0.90), 2.8)

	# Active shield parry ward arc
	if _parry_timer > 0.0:
		var f: float = float(facing)
		var arc_c: Vector2 = Vector2(f * 13.0, -16.5)
		var sa: float = -PI * 0.42 if facing > 0 else PI * 0.58
		var ea: float = PI * 0.42 if facing > 0 else PI * 1.42
		draw_arc(arc_c, 14.0, sa, ea, 14, Color(0.84, 0.58, 1.0, 0.92), 3.0)
		draw_arc(arc_c, 11.0, sa, ea, 12, Color(0.45, 1.0, 0.72, 0.85), 1.5)

	# Subtle weapon tip aura glow
	if not _is_rolling:
		var wcol: Color = RunState.primary_weapon.get("color", Color(0.98, 0.80, 0.28))
		var pulse_r: float = 4.6 + sin(_anim_time * 7.0) * 1.1
		draw_circle(_weapon_tip_local, pulse_r, Color(wcol.r, wcol.g, wcol.b, 0.22))

	# Dive slam golden speed cone
	if _is_slamming:
		var tri: PackedVector2Array = PackedVector2Array([
			Vector2(-11, -28),
			Vector2(11, -28),
			Vector2(0, 4),
		])
		draw_colored_polygon(tri, Color(0.98, 0.78, 0.24, 0.38))

	# Particles (bespoke shapes per weapon!)
	for p in _dust_particles:
		var local_p: Vector2 = p["pos"] - global_position
		var c: Color = p["color"]
		var frac: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var sz: float = float(p["size"]) * (0.45 + frac * 0.55)
		var col: Color = Color(c.r, c.g, c.b, frac)
		var sh: String = str(p.get("shape", "dot"))
		if sh == "drop":
			draw_circle(local_p, sz, col)
			draw_line(local_p, local_p + Vector2(0.0, -sz * 2.1), col, 1.3)
		elif sh == "spark":
			draw_line(local_p - Vector2(sz * 1.6, 0.0), local_p + Vector2(sz * 1.6, 0.0), col, 1.2)
			draw_line(local_p - Vector2(0.0, sz * 1.6), local_p + Vector2(0.0, sz * 1.6), col, 1.2)
			draw_circle(local_p, sz * 0.5, Color(1.0, 1.0, 0.95, frac))
		elif sh == "shard":
			var rot: float = float(p.get("rot", 0.0))
			var v1: Vector2 = Vector2(cos(rot), sin(rot)) * (sz * 1.5)
			var v2: Vector2 = Vector2(-sin(rot), cos(rot)) * (sz * 0.85)
			var poly: PackedVector2Array = PackedVector2Array([
				local_p + v1,
				local_p + v2,
				local_p - v1,
				local_p - v2,
			])
			draw_colored_polygon(poly, col)
		elif sh == "leaf":
			var rot2: float = float(p.get("rot", 0.0))
			var d1: Vector2 = Vector2(cos(rot2), sin(rot2)) * (sz * 1.8)
			var d2: Vector2 = Vector2(-sin(rot2), cos(rot2)) * (sz * 0.65)
			var lpoly: PackedVector2Array = PackedVector2Array([
				local_p + d1,
				local_p + d2,
				local_p - d1 * 0.9,
				local_p - d2,
			])
			draw_colored_polygon(lpoly, col)
		elif sh == "ring":
			draw_arc(local_p, sz * (2.6 - frac * 1.4), 0.0, TAU, 14, col, 1.5)
		else:
			draw_circle(local_p, sz, col)

	# Bespoke per-weapon melee VFX overlay on combo strikes
	if _attack_timer > 0.0:
		var prog: float = 1.0 - (_attack_timer / maxf(0.01, _attack_duration))
		SpriteFactory.draw_weapon_vfx(self, _active_weapon_id, facing, _combo_step, prog, _active_reach, _active_weapon_color)

	# Curse floating purple skull halo when cursed!
	if RunState.curse_remaining > 0:
		var bob: float = sin(_anim_time * 5.0) * 2.0
		draw_circle(Vector2(0, -40 + bob), 5.0, Color(0.88, 0.24, 0.96, 0.88))
		draw_circle(Vector2(-1.6, -40.5 + bob), 1.2, Color(0.08, 0.04, 0.12))
		draw_circle(Vector2(1.6, -40.5 + bob), 1.2, Color(0.08, 0.04, 0.12))
