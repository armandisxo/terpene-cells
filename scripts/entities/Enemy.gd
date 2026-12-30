extends CharacterBody2D
## Dead Cells-style Enemy with patrol, alert chase, crisp "!" telegraph before attacks
## (for dodge/parry timing), full elemental status synergy engine (Poison, Bleed/Hemorrhage,
## Oil+Burn Blue Flame, Frost/Slow, Shock lightning arcs, Root, Stun), Breach Stagger,
## No-Mercy Execution, and Elite enemies with Laser Cage, Orbiting Crystals, and Phase Blink.

const GRAVITY: float = 880.0
const STATUS_DECAY_RATE: float = 1.0
const ELITE_SKILLS: Array = ["laser_cage", "orbit_crystals", "phase_blink"]

var enemy_id: String = "resin_crawler"
var def: Dictionary = {}
var world_ref: Node = null

var max_hp: int = 50
var hp: int = 50
var damage: int = 14
var facing: int = -1

var is_elite: bool = false
var elite_skill: String = ""

var _state: String = "patrol" # patrol, chase, windup, recover, stunned
var _state_timer: float = 0.0
var _attack_cd: float = 0.0
var _patrol_timer: float = 1.5
var _hit_flash: float = 0.0
var _dead: bool = false

# Elemental Status & Crowd Control state
var _stun_timer: float = 0.0
var _root_timer: float = 0.0
var _poison_timer: float = 0.0
var _poison_tick: float = 0.0
var _bleed_stacks: int = 0
var _bleed_timer: float = 0.0
var _bleed_tick: float = 0.0
var _burn_timer: float = 0.0
var _burn_tick: float = 0.0
var _oil_timer: float = 0.0
var _slow_timer: float = 0.0
var _shock_timer: float = 0.0
var _shock_tick: float = 0.0

# Visual FX timers & buffers
var _breach_fx_timer: float = 0.0
var _hemorrhage_fx_timer: float = 0.0
var _shock_arcs: Array = []

# Elite skill state
var _elite_cd: float = 1.8
var _laser_state: String = "" # "", "warn", "fire"
var _laser_timer: float = 0.0
var _laser_world_x: float = 0.0
var _laser_world_y: float = 0.0
var _laser_hit_cd: float = 0.0
var _orbit_angle: float = 0.0
var _orbit_hit_cd: float = 0.0
var _blink_afterimages: Array = []
var _blink_telegraph_timer: float = 0.0

var _anim_time: float = 0.0
var _base_y: float = 0.0
var _base_sprite_scale: float = 0.56
var _sprite: Sprite2D = null
var _elite_aura_light: PointLight2D = null


func setup(eid: String, difficulty: float, world: Node) -> void:
	enemy_id = eid
	world_ref = world
	def = GameData.ENEMIES.get(eid, GameData.ENEMIES["resin_crawler"])
	max_hp = int(round(float(def["hp"]) * difficulty))
	hp = max_hp
	damage = int(round(float(def["damage"]) * (0.85 + difficulty * 0.25)))
	_base_y = global_position.y
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 8

	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.hframes = 2
		_sprite.vframes = 1
		_sprite.centered = true
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_sprite)
	var sp_path: String = str(def.get("sprite", "res://assets/sprites/spider_mite.png"))
	var nm_path: String = str(def.get("normal", "res://assets/sprites/spider_mite_n.png"))
	_base_sprite_scale = float(def.get("sprite_scale", 0.56))
	_sprite.texture = SpriteFactory.make_lit_canvas_texture(sp_path, nm_path)
	_sprite.scale = Vector2(_base_sprite_scale, _base_sprite_scale)
	_sprite.position = Vector2(0.0, -14.0 if str(def.get("behavior", "")) == "flying" else -26.0 * _base_sprite_scale)


func make_elite(skill_name: String = "") -> void:
	if is_elite:
		return
	is_elite = true
	if skill_name != "" and ELITE_SKILLS.has(skill_name):
		elite_skill = skill_name
	else:
		elite_skill = str(ELITE_SKILLS[randi() % ELITE_SKILLS.size()])

	max_hp = int(round(float(max_hp) * 2.1))
	hp = max_hp
	damage = int(round(float(damage) * 1.35))
	_base_sprite_scale *= 1.24
	_elite_cd = 1.8

	if _sprite != null:
		_sprite.scale = Vector2(_base_sprite_scale, _base_sprite_scale)
		var is_flying: bool = str(def.get("behavior", "")) == "flying"
		_sprite.position = Vector2(0.0, -16.0 if is_flying else -26.0 * _base_sprite_scale)

	if _elite_aura_light == null:
		_elite_aura_light = PointLight2D.new()
		_elite_aura_light.texture = SpriteFactory.make_radial_glow_texture(96)
		_elite_aura_light.color = Color(1.0, 0.36, 0.22)
		_elite_aura_light.energy = 0.78
		_elite_aura_light.texture_scale = 1.45
		_elite_aura_light.height = 24.0
		_elite_aura_light.position = Vector2(0.0, -18.0)
		add_child(_elite_aura_light)


func is_stunned() -> bool:
	return _stun_timer > 0.0


func is_poisoned() -> bool:
	return _poison_timer > 0.0


func is_rooted() -> bool:
	return _root_timer > 0.0


func is_bleeding() -> bool:
	return _bleed_timer > 0.0 and _bleed_stacks > 0


func is_burning() -> bool:
	return _burn_timer > 0.0


func is_oiled() -> bool:
	return _oil_timer > 0.0


func is_burning_oil() -> bool:
	return _burn_timer > 0.0 and _oil_timer > 0.0


func is_slowed() -> bool:
	return _slow_timer > 0.0


func is_shocked() -> bool:
	return _shock_timer > 0.0


func apply_root(duration: float) -> void:
	_root_timer = maxf(_root_timer, duration)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0.0, -28.0), "ROOTED!", Color(0.84, 0.56, 0.98), false)


func apply_status(status_name: String, duration: float = 3.5) -> void:
	if _dead:
		return
	var key: String = status_name.to_lower()
	match key:
		"poison":
			_poison_timer = maxf(_poison_timer, duration)
			if _poison_tick <= 0.0:
				_poison_tick = 0.25
		"bleed":
			_bleed_stacks += 1
			_bleed_timer = maxf(_bleed_timer, duration)
			if _bleed_tick <= 0.0:
				_bleed_tick = 0.35
			if _bleed_stacks >= 5:
				_trigger_hemorrhage()
		"burn":
			var was_blue: bool = is_burning_oil()
			_burn_timer = maxf(_burn_timer, duration)
			if _burn_tick <= 0.0:
				_burn_tick = 0.30
			if not was_blue and is_burning_oil():
				_on_blue_flame_ignite()
		"oil":
			var was_blue_oil: bool = is_burning_oil()
			_oil_timer = maxf(_oil_timer, duration)
			if not was_blue_oil and is_burning_oil():
				_on_blue_flame_ignite()
		"slow", "frost":
			_slow_timer = maxf(_slow_timer, duration)
		"shock":
			_shock_timer = maxf(_shock_timer, duration)
			if _shock_tick <= 0.0:
				_shock_tick = 0.25
		"root":
			apply_root(duration)
		"stun":
			var resist: float = 0.65 if str(def.get("behavior", "")) == "heavy" else 1.0
			var eff_stun: float = duration * resist
			if eff_stun >= 0.18:
				_stun_timer = maxf(_stun_timer, eff_stun)
				if _state == "windup":
					_state = "chase"
					_state_timer = 0.0


func apply_arc_damage(amount: int) -> void:
	if _dead:
		return
	_hit_flash = maxf(_hit_flash, 0.07)
	_apply_raw_damage(amount, Color(0.46, 0.94, 1.0), false)


func _on_blue_flame_ignite() -> void:
	SoundFX.play("explosion", -8.0, 0.14)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0.0, -34.0), "BLUE FLAME!", Color(0.28, 0.78, 1.0), true)


func _trigger_hemorrhage() -> void:
	_bleed_stacks = 0
	_bleed_timer = 0.0
	_hemorrhage_fx_timer = 0.36
	var stat_mult: float = maxf(
		RunState.get_stat_multiplier(GameData.StatType.SATIVA),
		RunState.get_stat_multiplier(GameData.StatType.HYBRID)
	)
	var pop_dmg: int = maxi(28, int(round(36.0 * stat_mult)))
	SoundFX.play("crit", -3.0)
	if world_ref and world_ref.has_method("add_camera_shake"):
		world_ref.add_camera_shake(0.24)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0.0, -36.0), "HEMORRHAGE!", Color(1.0, 0.16, 0.28), true)
	_apply_raw_damage(pop_dmg, Color(1.0, 0.16, 0.28), true)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_anim_time += delta
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_breach_fx_timer = maxf(0.0, _breach_fx_timer - delta)
	_hemorrhage_fx_timer = maxf(0.0, _hemorrhage_fx_timer - delta)
	_blink_telegraph_timer = maxf(0.0, _blink_telegraph_timer - delta)

	var slow_mult: float = 0.55 if _slow_timer > 0.0 else 1.0
	var cd_delta: float = delta * slow_mult
	_attack_cd = maxf(0.0, _attack_cd - cd_delta)

	_update_visual_buffers(delta)
	_process_statuses(delta)
	if _dead:
		return

	var behavior: String = str(def.get("behavior", "melee"))
	var is_flying: bool = behavior == "flying"

	if not is_flying:
		velocity.y = minf(velocity.y + GRAVITY * delta, 440.0)

	var player: Node2D = _get_player()
	var dist: float = 9999.0
	var to_player: Vector2 = Vector2.ZERO
	if player:
		to_player = (player.global_position + Vector2(0.0, -10.0)) - (global_position + Vector2(0.0, -10.0))
		dist = to_player.length()

	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta * STATUS_DECAY_RATE)
		if _laser_state == "warn":
			_laser_state = ""
		velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
		if is_flying:
			velocity.y = move_toward(velocity.y, 0.0, 320.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	if is_elite:
		_process_elite_skills(delta, cd_delta, player, dist)

	var detect_r: float = float(def.get("detect_range", 170.0)) * (1.2 if is_elite else 1.0)
	var attack_r: float = float(def.get("attack_range", 30.0))
	var spd: float = float(def.get("speed", 75.0)) * slow_mult
	if _root_timer > 0.0:
		spd = 0.0

	match _state:
		"patrol":
			_patrol_timer -= delta
			if _patrol_timer <= 0.0:
				_patrol_timer = randf_range(1.4, 2.6)
				facing = -facing
			velocity.x = float(facing) * spd * 0.45
			if is_flying:
				velocity.y = sin(_anim_time * 3.0) * 24.0 * slow_mult
			elif is_on_wall():
				facing = -facing
			if player and dist <= detect_r and absf(to_player.y) < 110.0:
				_state = "chase"

		"chase":
			if not player or dist > detect_r * 1.45:
				_state = "patrol"
			else:
				facing = 1 if to_player.x >= 0.0 else -1
				if dist <= attack_r and _attack_cd <= 0.0:
					_state = "windup"
					_state_timer = float(def.get("windup", 0.45))
					velocity.x = 0.0
					if is_flying:
						velocity.y = 0.0
					SoundFX.play("alert", -10.0, 0.06)
				else:
					if behavior == "ranged" and dist < 70.0:
						velocity.x = -float(facing) * spd * 0.7
					else:
						velocity.x = float(facing) * spd
					if is_flying:
						var desired_y: float = player.global_position.y - 46.0
						velocity.y = clampf((desired_y - global_position.y) * 2.5, -spd, spd)

		"windup":
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			_state_timer -= cd_delta
			if _state_timer <= 0.0:
				_perform_attack(player, behavior)
				_state = "recover"
				_state_timer = 0.28
				_attack_cd = float(def.get("cooldown", 1.1))

		"recover":
			velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = "chase"

	move_and_slide()
	queue_redraw()


func _update_visual_buffers(delta: float) -> void:
	for i in range(_shock_arcs.size() - 1, -1, -1):
		var arc: Dictionary = _shock_arcs[i]
		var t: float = float(arc.get("timer", 0.0)) - delta
		if t <= 0.0:
			_shock_arcs.remove_at(i)
		else:
			arc["timer"] = t

	for j in range(_blink_afterimages.size() - 1, -1, -1):
		var img: Dictionary = _blink_afterimages[j]
		var a: float = float(img.get("alpha", 0.0)) - delta * 2.1
		if a <= 0.0:
			_blink_afterimages.remove_at(j)
		else:
			img["alpha"] = a


func _process_statuses(delta: float) -> void:
	var st_delta: float = delta * STATUS_DECAY_RATE
	_root_timer = maxf(0.0, _root_timer - st_delta)
	_oil_timer = maxf(0.0, _oil_timer - st_delta)
	_slow_timer = maxf(0.0, _slow_timer - st_delta)

	if _poison_timer > 0.0:
		_poison_timer = maxf(0.0, _poison_timer - st_delta)
		_poison_tick -= delta
		if _poison_tick <= 0.0:
			_poison_tick = 0.55
			var tick_dmg: int = maxi(3, int(round(6.0 * RunState.get_stat_multiplier(GameData.StatType.HYBRID))))
			_apply_raw_damage(tick_dmg, Color(0.36, 0.96, 0.52), false)
			if _dead:
				return

	if _bleed_timer > 0.0 and _bleed_stacks > 0:
		_bleed_timer = maxf(0.0, _bleed_timer - st_delta)
		_bleed_tick -= delta
		if _bleed_tick <= 0.0:
			_bleed_tick = 0.50
			var bleed_dmg: int = maxi(2, int(round((3.5 * float(_bleed_stacks)) * RunState.get_stat_multiplier(GameData.StatType.SATIVA))))
			_apply_raw_damage(bleed_dmg, Color(0.96, 0.22, 0.30), false)
			if _dead:
				return
		if _bleed_timer <= 0.0:
			_bleed_stacks = 0

	if _burn_timer > 0.0:
		_burn_timer = maxf(0.0, _burn_timer - st_delta)
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.48
			var blue_flame: bool = is_burning_oil()
			var base_burn: float = 6.5 * RunState.get_stat_multiplier(GameData.StatType.HYBRID)
			if blue_flame:
				base_burn *= 1.40
			var fire_col: Color = Color(0.28, 0.78, 1.0) if blue_flame else Color(1.0, 0.54, 0.16)
			_apply_raw_damage(maxi(3, int(round(base_burn))), fire_col, false)
			if _dead:
				return

	if _shock_timer > 0.0:
		_shock_timer = maxf(0.0, _shock_timer - st_delta)
		_shock_tick -= delta
		if _shock_tick <= 0.0:
			_shock_tick = 0.52
			var shock_dmg: int = maxi(3, int(round(5.5 * RunState.get_stat_multiplier(GameData.StatType.HYBRID))))
			_apply_raw_damage(shock_dmg, Color(0.46, 0.94, 1.0), false)
			_arc_shock_lightning(maxi(2, int(round(float(shock_dmg) * 0.75))))
			if _dead:
				return


func _arc_shock_lightning(arc_dmg: int) -> void:
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not is_instance_valid(other) or not (other is Node2D):
			continue
		var other_node: Node2D = other as Node2D
		if other_node.global_position.distance_to(global_position) <= 72.0:
			_shock_arcs.append({"pos": other_node.global_position, "timer": 0.18})
			if other_node.has_method("apply_arc_damage"):
				other_node.apply_arc_damage(arc_dmg)
			elif other_node.has_method("take_hit"):
				other_node.take_hit(arc_dmg, Vector2.ZERO, false, 0.0, false)


func _process_elite_skills(delta: float, cd_delta: float, player: Node2D, dist: float) -> void:
	if elite_skill == "orbit_crystals":
		var spin_rate: float = 2.8 * (0.55 if _slow_timer > 0.0 else 1.0)
		_orbit_angle = fmod(_orbit_angle + delta * spin_rate, TAU)
		_orbit_hit_cd = maxf(0.0, _orbit_hit_cd - delta)
		if player and is_instance_valid(player) and _orbit_hit_cd <= 0.0:
			var center: Vector2 = global_position + Vector2(0.0, -16.0)
			var pcenter: Vector2 = player.global_position + Vector2(0.0, -12.0)
			for i in range(2):
				var a: float = _orbit_angle + float(i) * PI
				var cpos: Vector2 = center + Vector2(cos(a) * 30.0, sin(a) * 30.0)
				if cpos.distance_to(pcenter) <= 14.0:
					if player.has_method("take_damage"):
						var kb_x: float = signf(pcenter.x - cpos.x)
						if kb_x == 0.0:
							kb_x = float(facing)
						player.take_damage(int(round(float(damage) * 0.75)), Vector2(kb_x * 155.0, -105.0), self)
					_orbit_hit_cd = 0.55
					break

	elif elite_skill == "laser_cage":
		if _laser_state == "warn":
			_laser_timer -= delta
			if _laser_timer <= 0.0:
				_laser_state = "fire"
				_laser_timer = 0.55
				_laser_hit_cd = 0.0
				SoundFX.play("heavy_slash", -3.0)
				if world_ref and world_ref.has_method("add_camera_shake"):
					world_ref.add_camera_shake(0.22)
		elif _laser_state == "fire":
			_laser_timer -= delta
			_laser_hit_cd = maxf(0.0, _laser_hit_cd - delta)
			if player and is_instance_valid(player) and _laser_hit_cd <= 0.0:
				var px: float = player.global_position.x
				var py: float = player.global_position.y
				if absf(px - _laser_world_x) <= 13.0 and py >= _laser_world_y - 96.0 and py <= _laser_world_y + 44.0:
					if player.has_method("take_damage"):
						var dir_x: float = signf(px - _laser_world_x)
						if dir_x == 0.0:
							dir_x = float(facing)
						player.take_damage(int(round(float(damage) * 0.9)), Vector2(dir_x * 160.0, -110.0), self)
					_laser_hit_cd = 0.40
			if _laser_timer <= 0.0:
				_laser_state = ""
				_elite_cd = 3.8
		else:
			if _state != "patrol" and player and is_instance_valid(player) and dist <= 260.0:
				_elite_cd = maxf(0.0, _elite_cd - cd_delta)
				if _elite_cd <= 0.0:
					_laser_state = "warn"
					_laser_timer = 0.72
					_laser_world_x = player.global_position.x
					_laser_world_y = player.global_position.y - 12.0
					SoundFX.play("alert", -4.0, 0.05)

	elif elite_skill == "phase_blink":
		if _state != "patrol" and _root_timer <= 0.0:
			_elite_cd = maxf(0.0, _elite_cd - cd_delta)
			if _elite_cd <= 0.0 and player and is_instance_valid(player) and (_state == "chase" or _state == "recover") and dist >= 85.0 and dist <= 220.0:
				_execute_phase_blink(player)


func _execute_phase_blink(player: Node2D) -> void:
	_blink_afterimages.append({"pos": global_position, "alpha": 0.92})
	var p_facing: int = 1
	var p_facing_val: Variant = player.get("facing")
	if p_facing_val != null:
		p_facing = int(p_facing_val)
	var desired: Vector2 = Vector2(player.global_position.x - float(p_facing) * 28.0, player.global_position.y)
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		player.global_position + Vector2(0.0, -10.0),
		desired + Vector2(0.0, -10.0),
		1
	)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		var hit_pos: Vector2 = hit["position"]
		desired.x = hit_pos.x + float(p_facing) * 10.0

	global_position = desired
	facing = 1 if player.global_position.x >= global_position.x else -1
	_blink_afterimages.append({"pos": global_position, "alpha": 0.78})
	_blink_telegraph_timer = 0.45
	_state = "windup"
	_state_timer = 0.45
	velocity = Vector2.ZERO
	_elite_cd = 3.4
	SoundFX.play("teleport", -4.0)
	SoundFX.play("alert", -6.0)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0.0, -34.0), "BLINK!", Color(1.0, 0.28, 0.46), false)


func _perform_attack(player: Node2D, behavior: String) -> void:
	if not player or not is_instance_valid(player):
		return
	if behavior == "ranged" or behavior == "flying":
		SoundFX.play("shoot", -6.0)
		var dir: Vector2 = ((player.global_position + Vector2(0.0, -12.0)) - (global_position + Vector2(0.0, -12.0))).normalized()
		if world_ref and world_ref.has_method("spawn_projectile"):
			var count: int = 3 if behavior == "flying" else 1
			for i in range(count):
				var spread: float = (float(i) - float(count - 1) * 0.5) * 0.22
				var v: Vector2 = dir.rotated(spread) * 215.0
				world_ref.spawn_projectile({
					"pos": global_position + Vector2(float(facing) * 8.0, -12.0),
					"vel": v,
					"damage": damage,
					"from_player": false,
					"kind": "bolt",
					"color": def.get("accent", Color(0.95, 0.85, 0.35)),
				})
	else:
		# Melee lunge strike
		velocity.x = float(facing) * (175.0 if behavior == "melee" else 135.0)
		SoundFX.play("slash", -7.0)
		var reach: float = float(def.get("attack_range", 30.0)) + 14.0
		var diff: Vector2 = player.global_position - global_position
		if absf(diff.x) <= reach and absf(diff.y) <= 28.0:
			if player.has_method("take_damage"):
				player.take_damage(damage, Vector2(float(facing) * 185.0, -125.0), self)


func take_hit(amount: int, knockback: Vector2, is_crit: bool = false, stun_duration: float = 0.0, apply_poison: bool = false, extra_statuses: Array = []) -> void:
	if _dead:
		return
	var dmg: int = amount
	if _root_timer > 0.0:
		dmg = int(round(float(dmg) * 1.35)) # Rooted enemies take bonus damage!
	if apply_poison:
		apply_status("poison", 4.0)

	# Apply non-bleed statuses before damage so death synergies (e.g. Poison propagation) always trigger
	var pending_bleeds: Array = []
	for entry in extra_statuses:
		if entry is String:
			var sname: String = (entry as String).to_lower()
			if sname == "bleed":
				pending_bleeds.append(3.5)
			else:
				apply_status(sname)
		elif entry is Dictionary:
			var sdict: Dictionary = entry
			var sname_d: String = str(sdict.get("status", sdict.get("id", ""))).to_lower()
			var sdur_d: float = float(sdict.get("duration", 3.5))
			if sname_d == "bleed":
				pending_bleeds.append(sdur_d)
			elif sname_d != "":
				apply_status(sname_d, sdur_d)

	_hit_flash = 0.12
	var kb_resist: float = 0.6 if str(def.get("behavior", "")) == "heavy" else 1.0
	if is_elite:
		kb_resist *= 0.7
	velocity = knockback * kb_resist

	# Dead Cells Breach Stagger: Heavy hits (>= 28% Max HP) or crits interrupt attack windups!
	var is_heavy_breach: bool = float(dmg) >= float(max_hp) * 0.28 or float(amount) >= float(max_hp) * 0.28 or is_crit
	var breached_windup: bool = false
	if _state == "windup" and is_heavy_breach:
		_state = "chase"
		_state_timer = 0.0
		_attack_cd = maxf(_attack_cd, 0.45)
		_stun_timer = maxf(_stun_timer, 0.36 if str(def.get("behavior", "")) != "heavy" else 0.24)
		_breach_fx_timer = 0.32
		breached_windup = true
		if world_ref and world_ref.has_method("spawn_damage_number"):
			world_ref.spawn_damage_number(global_position + Vector2(0.0, -34.0), "BREACH!", Color(1.0, 0.88, 0.24), true)

	if stun_duration > 0.0:
		var resist: float = 0.65 if str(def.get("behavior", "")) == "heavy" else 1.0
		var eff_stun: float = stun_duration * resist
		if eff_stun >= 0.18:
			_stun_timer = maxf(_stun_timer, eff_stun)
			if _state == "windup" and not breached_windup:
				_state = "chase"
				_state_timer = 0.0

	if is_crit:
		SoundFX.play("crit", -4.0)
	else:
		SoundFX.play("hit", -5.0)

	var col: Color = Color(1.0, 0.92, 0.28) if is_crit else Color(0.98, 0.98, 0.95)
	_apply_raw_damage(dmg, col, is_crit)
	if _dead:
		return

	# Apply Bleed stacks after initial hit damage so 5-stack Hemorrhage pops cleanly on surviving foes
	for bdur in pending_bleeds:
		apply_status("bleed", float(bdur))
		if _dead:
			return

	# No Mercy / Cull the Blight Execution check
	_check_no_mercy_execute()


func _check_no_mercy_execute() -> void:
	if _dead or hp <= 0:
		return
	var mut_sys: Node = get_node_or_null("/root/MutationSystem")
	if mut_sys and mut_sys.has_method("get_execute_threshold"):
		var thresh: float = float(mut_sys.get_execute_threshold(false))
		if thresh > 0.0 and float(hp) / float(max_hp) <= thresh:
			hp = 0
			if world_ref and world_ref.has_method("spawn_damage_number"):
				world_ref.spawn_damage_number(global_position + Vector2(0.0, -36.0), "EXECUTE!", Color(0.84, 0.34, 1.0), true)
			SoundFX.play("crit", -2.0)
			_die()


func _apply_raw_damage(amount: int, num_color: Color, is_crit: bool) -> void:
	if _dead:
		return
	hp -= amount
	if world_ref and world_ref.has_method("spawn_damage_number"):
		var label: String = "%d!" % amount if is_crit else "%d" % amount
		world_ref.spawn_damage_number(global_position + Vector2(randf_range(-6.0, 6.0), -26.0), label, num_color, is_crit)
	if hp <= 0:
		_die()


func _spread_poison_on_death() -> void:
	if _poison_timer <= 0.0:
		return
	var spread_count: int = 0
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not is_instance_valid(other) or not (other is Node2D):
			continue
		var other_node: Node2D = other as Node2D
		if other_node.global_position.distance_to(global_position) <= 78.0:
			if other_node.has_method("apply_status"):
				other_node.apply_status("poison", 2.5)
				spread_count += 1
	if spread_count > 0 and world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0.0, -30.0), "POISON SPREAD!", Color(0.36, 0.98, 0.52), false)


func _spawn_elite_gear_drop() -> void:
	var item: Dictionary
	var tier: int = RunState.biome_index + 3
	if randf() < 0.70:
		item = RunState.roll_loot_weapon(tier)
	else:
		item = RunState.roll_loot_skill(tier)
	item["colorless"] = true
	if float(item.get("rarity_damage_mult", 1.0)) < 1.25:
		item["rarity"] = "Colorless Rare ++"
		item["rarity_color"] = Color(0.92, 0.84, 1.0)
		item["rarity_damage_mult"] = 1.30
	else:
		item["rarity"] = "Colorless " + str(item.get("rarity", "Rare ++"))
		item["rarity_color"] = Color(1.0, 0.86, 0.32)

	var cfg: Dictionary = {"pos": global_position + Vector2(0.0, -14.0), "kind": "gear", "gear": item}
	if world_ref and world_ref.has_method("_spawn_pickup"):
		world_ref._spawn_pickup(cfg)
	else:
		var pk_scene: PackedScene = load("res://scenes/Pickup.tscn") as PackedScene
		if pk_scene and get_parent():
			var pk: Node2D = pk_scene.instantiate() as Node2D
			get_parent().add_child(pk)
			pk.setup(cfg)


func _die() -> void:
	if _dead:
		return
	_dead = true
	_spread_poison_on_death()
	RunState.register_kill()
	var tri: int = int(def.get("trichomes", 3)) + (10 if is_elite else 0)
	var gld: int = int(def.get("gold", 14)) + (80 if is_elite else 0)
	if world_ref and world_ref.has_method("on_enemy_killed"):
		world_ref.on_enemy_killed(global_position, tri, gld, false)
	if is_elite:
		SoundFX.play("explosion", -3.0)
		if world_ref and world_ref.has_method("add_camera_shake"):
			world_ref.add_camera_shake(0.38)
		_spawn_elite_gear_drop()
		RunState.notify("ELITE VANQUISHED! Colorless Gear Dropped!", Color(1.0, 0.84, 0.30))
	queue_free()


func _get_player() -> Node2D:
	var list: Array[Node] = get_tree().get_nodes_in_group("player")
	if list.is_empty():
		return null
	return list[0] as Node2D


func _sync_enemy_sprite() -> void:
	if not _sprite:
		return
	var behavior: String = str(def.get("behavior", "melee"))
	_sprite.flip_h = facing < 0
	_sprite.frame = 1 if (_state == "windup" or _state == "recover") else 0
	var walk_bob: float = sin(_anim_time * 12.0) * 1.5 if absf(velocity.x) > 10.0 else sin(_anim_time * 4.5) * 0.8
	var base_y: float = (-16.0 if is_elite else -14.0) if behavior == "flying" else -26.0 * _base_sprite_scale
	_sprite.position = Vector2(0.0, base_y + walk_bob)
	_sprite.scale = Vector2(_base_sprite_scale, _base_sprite_scale)

	if _hit_flash > 0.0:
		_sprite.modulate = Color(3.2, 3.2, 3.2, 1.0)
	elif _slow_timer > 0.0:
		_sprite.modulate = Color(0.55, 0.94, 1.32, 1.0)
	elif is_burning_oil():
		_sprite.modulate = Color(0.65, 0.95, 1.35, 1.0)
	elif _burn_timer > 0.0:
		_sprite.modulate = Color(1.25, 0.80, 0.55, 1.0)
	elif _shock_timer > 0.0:
		_sprite.modulate = Color(0.84, 1.16, 1.28, 1.0)
	elif _poison_timer > 0.0:
		_sprite.modulate = Color(0.75, 1.15, 0.78, 1.0)
	elif _bleed_stacks > 0:
		_sprite.modulate = Color(1.20, 0.72, 0.74, 1.0)
	elif _oil_timer > 0.0:
		_sprite.modulate = Color(0.62, 0.56, 0.72, 1.0)
	elif is_elite:
		_sprite.modulate = Color(1.16, 0.92, 0.88, 1.0)
	else:
		_sprite.modulate = Color.WHITE


func _draw() -> void:
	_sync_enemy_sprite()
	var base_sz: Vector2 = def.get("size", Vector2(18.0, 22.0))
	var sz: Vector2 = base_sz * (1.24 if is_elite else 1.0)

	# Elite golden-crimson aura & skill visuals
	if is_elite:
		var aura_r: float = maxf(sz.x, sz.y) * 0.78 + sin(_anim_time * 6.0) * 2.4
		draw_circle(Vector2(0.0, -sz.y * 0.5), aura_r, Color(1.0, 0.20, 0.26, 0.20))
		draw_circle(Vector2(0.0, -sz.y * 0.5), aura_r * 0.68, Color(1.0, 0.80, 0.20, 0.22))
		draw_arc(Vector2(0.0, -sz.y * 0.5), aura_r, 0.0, TAU, 24, Color(1.0, 0.62, 0.22, 0.45), 1.4)

		# Orbiting toxic purple crystals
		if elite_skill == "orbit_crystals":
			draw_arc(Vector2(0.0, -16.0), 30.0, 0.0, TAU, 28, Color(0.76, 0.24, 1.0, 0.20), 1.0)
			for ci in range(2):
				var ca: float = _orbit_angle + float(ci) * PI
				var cp: Vector2 = Vector2(cos(ca) * 30.0, -16.0 + sin(ca) * 30.0)
				draw_circle(cp, 6.5, Color(0.76, 0.20, 1.0, 0.30))
				var cpoly: PackedVector2Array = PackedVector2Array([
					cp + Vector2(0.0, -5.5),
					cp + Vector2(4.0, 0.0),
					cp + Vector2(0.0, 5.5),
					cp + Vector2(-4.0, 0.0),
				])
				draw_colored_polygon(cpoly, Color(0.82, 0.26, 1.0))
				draw_circle(cp, 1.8, Color(0.98, 0.86, 1.0))

		# Laser Cage vertical beam
		if elite_skill == "laser_cage" and _laser_state != "":
			var top_pt: Vector2 = to_local(Vector2(_laser_world_x, _laser_world_y - 96.0))
			var bot_pt: Vector2 = to_local(Vector2(_laser_world_x, _laser_world_y + 40.0))
			if _laser_state == "warn":
				var flash: float = 0.55 + 0.45 * sin(_anim_time * 32.0)
				draw_line(top_pt, bot_pt, Color(1.0, 0.18, 0.28, flash), 2.0)
				draw_circle(top_pt, 4.0, Color(1.0, 0.28, 0.32, flash))
				draw_circle(bot_pt, 4.0, Color(1.0, 0.28, 0.32, flash))
			elif _laser_state == "fire":
				draw_line(top_pt, bot_pt, Color(1.0, 0.14, 0.24, 0.65), 14.0)
				draw_line(top_pt, bot_pt, Color(1.0, 0.46, 0.26, 0.90), 8.0)
				draw_line(top_pt, bot_pt, Color(1.0, 0.96, 0.84, 1.0), 3.0)

		# Phase Blink crimson afterimages & telegraph ring
		for img in _blink_afterimages:
			var ipos: Vector2 = to_local(img["pos"]) + Vector2(0.0, -sz.y * 0.5)
			var ialpha: float = float(img.get("alpha", 0.5))
			draw_circle(ipos, sz.x * 0.55, Color(1.0, 0.16, 0.34, ialpha * 0.55))
			draw_arc(ipos, sz.x * 0.72, 0.0, TAU, 16, Color(1.0, 0.38, 0.48, ialpha), 1.6)
		if _blink_telegraph_timer > 0.0:
			var tr: float = 16.0 + _blink_telegraph_timer * 24.0
			draw_arc(Vector2(0.0, -sz.y * 0.5), tr, 0.0, TAU, 20, Color(1.0, 0.22, 0.38, 0.85), 2.0)

	# Oil slick droplets
	if _oil_timer > 0.0:
		for oi in range(3):
			var ox: float = -6.0 + float(oi) * 6.0
			var oy: float = -4.0 - fmod(_anim_time * 18.0 + float(oi) * 5.0, sz.y * 0.65)
			draw_circle(Vector2(ox, oy), 2.2, Color(0.16, 0.10, 0.22, 0.90))
			draw_circle(Vector2(ox - 0.5, oy - 0.6), 0.9, Color(0.65, 0.44, 0.88, 0.85))

	# Burn / Blue Flame (Burning Rosin)
	if _burn_timer > 0.0:
		var blue: bool = is_burning_oil()
		var outer_c: Color = Color(0.18, 0.64, 1.0, 0.92) if blue else Color(1.0, 0.46, 0.12, 0.92)
		var inner_c: Color = Color(0.76, 0.96, 1.0, 0.95) if blue else Color(1.0, 0.90, 0.32, 0.95)
		var fh: float = 11.0 if blue else 8.0
		for fi in range(3):
			var fx: float = -6.0 + float(fi) * 6.0
			var flick: float = sin(_anim_time * 22.0 + float(fi) * 2.1) * 2.4
			var fy: float = -sz.y * 0.55 - float(fi % 2) * 3.0
			var fpoly: PackedVector2Array = PackedVector2Array([
				Vector2(fx - 3.2, fy + 2.0),
				Vector2(fx + flick * 0.4, fy - fh - flick),
				Vector2(fx + 3.2, fy + 2.0),
			])
			draw_colored_polygon(fpoly, outer_c)
			draw_circle(Vector2(fx, fy - 1.0), 1.8, inner_c)

	# Poison green droplets
	if _poison_timer > 0.0:
		draw_circle(Vector2(-5.0, -sz.y - 4.0 + sin(_anim_time * 12.0) * 2.0), 2.0, Color(0.32, 0.96, 0.48))
		draw_circle(Vector2(5.0, -sz.y - 1.0 + cos(_anim_time * 10.0) * 2.0), 1.8, Color(0.32, 0.96, 0.48))

	# Bleed crimson droplets & stack pips
	if _bleed_stacks > 0 and _bleed_timer > 0.0:
		var start_x: float = -float(_bleed_stacks - 1) * 2.8
		for bi in range(_bleed_stacks):
			var bp: Vector2 = Vector2(start_x + float(bi) * 5.6, -sz.y - 13.0)
			draw_circle(bp, 1.9, Color(1.0, 0.14, 0.24))
		var drip_y: float = -sz.y * 0.6 + fmod(_anim_time * 24.0, sz.y * 0.6)
		draw_circle(Vector2(4.0, drip_y), 1.8, Color(0.95, 0.12, 0.22, 0.9))

	# Hemorrhage crimson splash burst
	if _hemorrhage_fx_timer > 0.0:
		var hprog: float = 1.0 - (_hemorrhage_fx_timer / 0.36)
		var hrad: float = 8.0 + hprog * 24.0
		draw_arc(Vector2(0.0, -sz.y * 0.5), hrad, 0.0, TAU, 20, Color(1.0, 0.14, 0.28, 1.0 - hprog), 3.0)

	# Frost / Slow ice crystals
	if _slow_timer > 0.0:
		for si in range(2):
			var sa: float = _anim_time * 4.5 + float(si) * PI
			var sp_ice: Vector2 = Vector2(cos(sa) * (sz.x * 0.65), -sz.y * 0.5 + sin(sa) * 5.0)
			draw_line(sp_ice + Vector2(-2.5, 0.0), sp_ice + Vector2(2.5, 0.0), Color(0.56, 0.95, 1.0), 1.4)
			draw_line(sp_ice + Vector2(0.0, -2.5), sp_ice + Vector2(0.0, 2.5), Color(0.56, 0.95, 1.0), 1.4)

	# Shock electric crackles & lightning arcs to nearby foes
	if _shock_timer > 0.0:
		for zi in range(2):
			var za: float = _anim_time * 18.0 + float(zi) * PI
			var z1: Vector2 = Vector2(cos(za) * 7.0, -sz.y * 0.5 + sin(za) * 7.0)
			var z2: Vector2 = z1 + Vector2(sin(_anim_time * 40.0 + float(zi)) * 5.0, -5.0)
			draw_line(z1, z2, Color(0.48, 0.95, 1.0), 1.6)
	for arc in _shock_arcs:
		var target_local: Vector2 = to_local(arc["pos"]) + Vector2(0.0, -12.0)
		var origin_local: Vector2 = Vector2(0.0, -sz.y * 0.5)
		var mid: Vector2 = (origin_local + target_local) * 0.5 + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		var pts: PackedVector2Array = PackedVector2Array([origin_local, mid, target_local])
		draw_polyline(pts, Color(0.46, 0.95, 1.0, 0.95), 2.2)
		draw_polyline(pts, Color(0.95, 1.0, 1.0, 0.95), 1.0)

	# Rooted resin web around feet
	if _root_timer > 0.0:
		draw_rect(Rect2(-12.0, -4.0, 24.0, 4.0), Color(0.84, 0.56, 0.98, 0.85))

	# Golden Breach Stagger sparks
	if _breach_fx_timer > 0.0:
		var bprog: float = 1.0 - (_breach_fx_timer / 0.32)
		var brad: float = 8.0 + bprog * 18.0
		for bi2 in range(6):
			var ba: float = float(bi2) * (TAU / 6.0) + bprog * 1.2
			var p1: Vector2 = Vector2(0.0, -sz.y * 0.55) + Vector2(cos(ba), sin(ba)) * (brad * 0.45)
			var p2: Vector2 = Vector2(0.0, -sz.y * 0.55) + Vector2(cos(ba), sin(ba)) * brad
			draw_line(p1, p2, Color(1.0, 0.90, 0.24, 1.0 - bprog), 2.0)

	# Stun orbiting stars (Dead Cells Breach!)
	if _stun_timer > 0.0:
		for i in range(3):
			var a: float = _anim_time * 8.0 + float(i) * (TAU / 3.0)
			var sp: Vector2 = Vector2(cos(a) * 10.0, -sz.y - 10.0 + sin(a) * 3.0)
			draw_circle(sp, 2.0, Color(1.0, 0.92, 0.30))

	# Floating Golden Elite Crown
	if is_elite:
		var cy: float = -sz.y - 17.0 + sin(_anim_time * 5.0) * 1.6
		var crown: PackedVector2Array = PackedVector2Array([
			Vector2(-6.5, cy + 4.0),
			Vector2(-7.5, cy - 2.0),
			Vector2(-3.0, cy + 1.0),
			Vector2(0.0, cy - 4.5),
			Vector2(3.0, cy + 1.0),
			Vector2(7.5, cy - 2.0),
			Vector2(6.5, cy + 4.0),
		])
		draw_colored_polygon(crown, Color(1.0, 0.84, 0.20))
		draw_circle(Vector2(0.0, cy + 1.5), 1.6, Color(1.0, 0.16, 0.28))

	# Signature Dead Cells "!" Attack Telegraph!
	if _state == "windup":
		var pulse: float = 1.0 + sin(_anim_time * 36.0) * 0.25
		var top_y: float = -sz.y - (26.0 if is_elite else 18.0)
		draw_line(Vector2(0.0, top_y - 7.0 * pulse), Vector2(0.0, top_y - 1.0), Color(1.0, 0.90, 0.22), 2.8)
		draw_circle(Vector2(0.0, top_y + 2.5), 1.8, Color(1.0, 0.90, 0.22))

	# Compact HP bar when damaged (or always visible for Elites)
	if hp < max_hp or is_elite:
		var bw: float = maxf(26.0 if is_elite else 20.0, sz.x + 8.0)
		var bh: float = 4.0 if is_elite else 3.0
		var frac: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
		draw_rect(Rect2(-bw * 0.5, -sz.y - 8.0, bw, bh), Color(0.08, 0.08, 0.10, 0.88))
		var bar_col: Color = Color(1.0, 0.36, 0.22) if is_elite else Color(0.95, 0.28, 0.32)
		draw_rect(Rect2(-bw * 0.5, -sz.y - 8.0, bw * frac, bh), bar_col)
		if is_elite:
			draw_rect(Rect2(-bw * 0.5, -sz.y - 8.0, bw, bh), Color(1.0, 0.84, 0.24, 0.92), false, 1.0)
