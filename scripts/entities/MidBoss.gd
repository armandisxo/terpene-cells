extends CharacterBody2D
## Biome 2 Mid-Boss: The Fungus Gnat Matriarch — Winged Pest Queen of Kingston Dub Docks.
## Airborne 2-phase Dead Cells-style mid-boss with swooping lance dives (parryable),
## toxic brood-sac spore barrages (reflectable), Phase 2 electric enrage,
## full elemental status synergy engine (20% faster boss status decay), Breach stagger,
## and No-Mercy execution support.

signal boss_hp_changed(boss_name: String, current_hp: int, max_hp: int)
signal midboss_defeated(pos: Vector2)

const BOSS_NAME: String = "THE FUNGUS GNAT MATRIARCH"
const STATUS_DECAY_RATE: float = 1.2 # Dead Cells rule: bosses decay status effects 20% faster

var world_ref: Node = null
var max_hp: int = 440
var hp: int = 440
var facing: int = -1
var active: bool = false

var _phase: int = 1
var _state: String = "idle" # idle, hover, windup_dive, dive, windup_barrage
var _state_timer: float = 0.0
var _attack_cd: float = 1.1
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

# Visual FX & Breach timers
var _breach_cd: float = 0.0
var _breach_fx_timer: float = 0.0
var _hemorrhage_fx_timer: float = 0.0
var _shock_arcs: Array = []

var _anim_time: float = 0.0
var _dive_vel: Vector2 = Vector2.ZERO
var _home_pos: Vector2 = Vector2.ZERO
var _sprite: Sprite2D = null
var _aura_light: PointLight2D = null


func setup(world: Node) -> void:
	world_ref = world
	_home_pos = global_position + Vector2(0.0, -52.0)
	global_position = _home_pos
	add_to_group("enemies")
	add_to_group("boss")
	collision_layer = 4
	collision_mask = 1
	hp = max_hp

	_sprite = Sprite2D.new()
	_sprite.texture = SpriteFactory.make_lit_canvas_texture(
		"res://assets/sprites/midboss_gnat.png",
		"res://assets/sprites/midboss_gnat_n.png"
	)
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.centered = true
	_sprite.scale = Vector2(0.70, 0.70)
	_sprite.position = Vector2(0.0, -24.0)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)

	_aura_light = PointLight2D.new()
	_aura_light.texture = SpriteFactory.make_radial_glow_texture(96)
	_aura_light.color = Color(0.62, 1.0, 0.34)
	_aura_light.energy = 0.80
	_aura_light.texture_scale = 1.9
	_aura_light.height = 28.0
	_aura_light.position = Vector2(0.0, -24.0)
	add_child(_aura_light)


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


func apply_root(_dur: float) -> void:
	pass # Mid-boss resists full root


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
			if duration >= 0.9:
				_stun_timer = maxf(_stun_timer, 0.60)


func apply_arc_damage(amount: int) -> void:
	if _dead:
		return
	_hit_flash = maxf(_hit_flash, 0.07)
	_apply_raw_damage(amount, Color(0.46, 0.94, 1.0), false)


func _on_blue_flame_ignite() -> void:
	SoundFX.play("explosion", -7.0, 0.14)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0.0, -54.0), "BLUE FLAME!", Color(0.28, 0.78, 1.0), true)


func _trigger_hemorrhage() -> void:
	_bleed_stacks = 0
	_bleed_timer = 0.0
	_hemorrhage_fx_timer = 0.38
	var stat_mult: float = maxf(
		RunState.get_stat_multiplier(GameData.StatType.SATIVA),
		RunState.get_stat_multiplier(GameData.StatType.HYBRID)
	)
	var pop_dmg: int = maxi(32, int(round(40.0 * stat_mult)))
	SoundFX.play("crit", -3.0)
	if world_ref and world_ref.has_method("add_camera_shake"):
		world_ref.add_camera_shake(0.28)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0.0, -56.0), "HEMORRHAGE!", Color(1.0, 0.16, 0.28), true)
	_apply_raw_damage(pop_dmg, Color(1.0, 0.16, 0.28), true)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_anim_time += delta
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_breach_cd = maxf(0.0, _breach_cd - delta)
	_breach_fx_timer = maxf(0.0, _breach_fx_timer - delta)
	_hemorrhage_fx_timer = maxf(0.0, _hemorrhage_fx_timer - delta)

	var slow_mult: float = 0.55 if _slow_timer > 0.0 else 1.0
	var cd_delta: float = delta * slow_mult
	_attack_cd = maxf(0.0, _attack_cd - cd_delta)

	for i in range(_shock_arcs.size() - 1, -1, -1):
		var arc: Dictionary = _shock_arcs[i]
		var t: float = float(arc.get("timer", 0.0)) - delta
		if t <= 0.0:
			_shock_arcs.remove_at(i)
		else:
			arc["timer"] = t

	_process_statuses(delta)
	if _dead:
		return

	var player: Node2D = _get_player()
	if not player:
		queue_redraw()
		return

	var to_player: Vector2 = (player.global_position + Vector2(0.0, -14.0)) - (global_position + Vector2(0.0, -18.0))
	var dist: float = to_player.length()

	if not active:
		velocity = Vector2(0.0, sin(_anim_time * 4.0) * 18.0)
		move_and_slide()
		if dist < 250.0:
			active = true
			_state = "hover"
			SoundFX.play("boss_roar", -3.0)
			if MusicPlayer.has_method("play_track"):
				MusicPlayer.play_track("boss")
			boss_hp_changed.emit(BOSS_NAME, hp, max_hp)
			if world_ref and world_ref.has_method("add_camera_shake"):
				world_ref.add_camera_shake(0.45)
		queue_redraw()
		return

	if _phase == 1 and hp <= int(float(max_hp) * 0.5):
		_phase = 2
		SoundFX.play("boss_roar", -2.0)
		RunState.notify("THE FUNGUS GNAT MATRIARCH ENRAGES!", Color(0.92, 0.36, 0.98))
		if world_ref and world_ref.has_method("add_camera_shake"):
			world_ref.add_camera_shake(0.65)

	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta * STATUS_DECAY_RATE)
		velocity = velocity.move_toward(Vector2.ZERO, 420.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	match _state:
		"hover":
			facing = 1 if to_player.x >= 0.0 else -1
			var desired: Vector2 = Vector2(player.global_position.x - float(facing) * 86.0, player.global_position.y - 46.0 + sin(_anim_time * 4.8) * 10.0)
			var spd: float = (112.0 if _phase == 1 else 142.0) * slow_mult
			velocity = (desired - global_position).limit_length(spd)
			if _attack_cd <= 0.0:
				if randf() < 0.55:
					_state = "windup_dive"
					_state_timer = 0.56 if _phase == 1 else 0.44
					_dive_vel = to_player.normalized() * ((290.0 if _phase == 1 else 340.0) * slow_mult)
					SoundFX.play("alert", -5.0)
				else:
					_state = "windup_barrage"
					_state_timer = 0.60
					SoundFX.play("alert", -5.0)

		"perch":
			# Low-altitude recovery window (~26px off ground) so melee & ground traps can punish!
			facing = 1 if to_player.x >= 0.0 else -1
			var low_target: Vector2 = Vector2(global_position.x, player.global_position.y - 24.0)
			velocity = (low_target - global_position).limit_length(95.0)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = "hover"
				_attack_cd = 0.95 if _phase == 1 else 0.70

		"windup_dive":
			facing = 1 if to_player.x >= 0.0 else -1
			velocity = Vector2(-float(facing) * 45.0 * slow_mult, -32.0 * slow_mult)
			_state_timer -= cd_delta
			if _state_timer <= 0.0:
				_state = "dive"
				_state_timer = 0.36
				velocity = _dive_vel
				SoundFX.play("heavy_slash", -3.0)

		"dive":
			velocity = _dive_vel
			_state_timer -= delta
			if dist <= 30.0 and player.has_method("take_damage"):
				player.take_damage(16, Vector2(float(facing) * 195.0, -130.0), self)
			if _state_timer <= 0.0 or is_on_wall() or is_on_floor():
				_state = "perch"
				_state_timer = 1.65 if _phase == 1 else 1.25

		"windup_barrage":
			velocity = velocity.move_toward(Vector2.ZERO, 320.0 * delta)
			_state_timer -= cd_delta
			if _state_timer <= 0.0:
				_fire_brood_barrage(player)
				_state = "perch"
				_state_timer = 1.45 if _phase == 1 else 1.05

	move_and_slide()
	queue_redraw()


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
			var tick_dmg: int = maxi(4, int(round(7.0 * RunState.get_stat_multiplier(GameData.StatType.HYBRID))))
			_apply_raw_damage(tick_dmg, Color(0.36, 0.96, 0.52), false)
			if _dead:
				return

	if _bleed_timer > 0.0 and _bleed_stacks > 0:
		_bleed_timer = maxf(0.0, _bleed_timer - st_delta)
		_bleed_tick -= delta
		if _bleed_tick <= 0.0:
			_bleed_tick = 0.50
			var bleed_dmg: int = maxi(3, int(round((3.8 * float(_bleed_stacks)) * RunState.get_stat_multiplier(GameData.StatType.SATIVA))))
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
			var base_burn: float = 7.5 * RunState.get_stat_multiplier(GameData.StatType.HYBRID)
			if blue_flame:
				base_burn *= 1.40
			var fire_col: Color = Color(0.28, 0.78, 1.0) if blue_flame else Color(1.0, 0.54, 0.16)
			_apply_raw_damage(maxi(4, int(round(base_burn))), fire_col, false)
			if _dead:
				return

	if _shock_timer > 0.0:
		_shock_timer = maxf(0.0, _shock_timer - st_delta)
		_shock_tick -= delta
		if _shock_tick <= 0.0:
			_shock_tick = 0.52
			var shock_dmg: int = maxi(4, int(round(6.5 * RunState.get_stat_multiplier(GameData.StatType.HYBRID))))
			_apply_raw_damage(shock_dmg, Color(0.46, 0.94, 1.0), false)
			_arc_shock_lightning(maxi(3, int(round(float(shock_dmg) * 0.75))))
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


func _fire_brood_barrage(player: Node2D) -> void:
	SoundFX.play("shoot", -3.0)
	if not world_ref or not world_ref.has_method("spawn_projectile"):
		return
	var base_dir: Vector2 = ((player.global_position + Vector2(0.0, -12.0)) - (global_position + Vector2(0.0, -16.0))).normalized()
	var count: int = 4 if _phase == 1 else 6
	for i in range(count):
		var spread: float = (float(i) - float(count - 1) * 0.5) * 0.24
		world_ref.spawn_projectile({
			"pos": global_position + Vector2(0.0, -14.0),
			"vel": base_dir.rotated(spread) * 205.0,
			"damage": 16,
			"from_player": false,
			"kind": "bolt",
			"color": Color(0.68, 1.0, 0.32) if _phase == 1 else Color(0.95, 0.36, 0.98),
		})


func take_hit(amount: int, knockback: Vector2, is_crit: bool = false, stun_duration: float = 0.0, apply_poison: bool = false, extra_statuses: Array = []) -> void:
	if _dead:
		return
	if apply_poison:
		apply_status("poison", 4.5)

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

	_hit_flash = 0.10
	velocity += knockback * 0.25

	# Breach Stagger during attack windup (with boss cooldown to prevent infinite stunlock)
	var is_heavy_breach: bool = float(amount) >= float(max_hp) * 0.28 or is_crit
	if _state.begins_with("windup") and is_heavy_breach and _breach_cd <= 0.0:
		_state = "hover"
		_state_timer = 0.0
		_attack_cd = maxf(_attack_cd, 0.65)
		_stun_timer = maxf(_stun_timer, 0.45)
		_breach_cd = 3.8
		_breach_fx_timer = 0.34
		if world_ref and world_ref.has_method("spawn_damage_number"):
			world_ref.spawn_damage_number(global_position + Vector2(0.0, -56.0), "BREACH!", Color(1.0, 0.88, 0.24), true)

	if stun_duration >= 0.9:
		_stun_timer = maxf(_stun_timer, 0.60)
	if is_crit:
		SoundFX.play("crit", -4.0)
	else:
		SoundFX.play("hit", -5.0)

	var col: Color = Color(1.0, 0.92, 0.28) if is_crit else Color(0.98, 0.98, 0.95)
	_apply_raw_damage(amount, col, is_crit)
	if _dead:
		return

	for bdur in pending_bleeds:
		apply_status("bleed", float(bdur))
		if _dead:
			return

	_check_no_mercy_execute()


func _check_no_mercy_execute() -> void:
	if _dead or hp <= 0:
		return
	var mut_sys: Node = get_node_or_null("/root/MutationSystem")
	if mut_sys and mut_sys.has_method("get_execute_threshold"):
		var thresh: float = float(mut_sys.get_execute_threshold(true))
		if thresh > 0.0 and float(hp) / float(max_hp) <= thresh:
			hp = 0
			boss_hp_changed.emit(BOSS_NAME, 0, max_hp)
			if world_ref and world_ref.has_method("spawn_damage_number"):
				world_ref.spawn_damage_number(global_position + Vector2(0.0, -58.0), "EXECUTE!", Color(0.84, 0.34, 1.0), true)
			SoundFX.play("crit", -2.0)
			_die()


func _apply_raw_damage(amount: int, num_color: Color, is_crit: bool) -> void:
	if _dead:
		return
	hp = maxi(0, hp - amount)
	boss_hp_changed.emit(BOSS_NAME, hp, max_hp)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		var label: String = "%d!" % amount if is_crit else "%d" % amount
		world_ref.spawn_damage_number(global_position + Vector2(randf_range(-10.0, 10.0), -46.0), label, num_color, is_crit)
	if hp <= 0:
		_die()


func _spread_poison_on_death() -> void:
	if _poison_timer <= 0.0:
		return
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not is_instance_valid(other) or not (other is Node2D):
			continue
		var other_node: Node2D = other as Node2D
		if other_node.global_position.distance_to(global_position) <= 78.0:
			if other_node.has_method("apply_status"):
				other_node.apply_status("poison", 2.5)


func _die() -> void:
	if _dead:
		return
	_dead = true
	_spread_poison_on_death()
	RunState.register_kill()
	SoundFX.play("explosion", -1.0)
	midboss_defeated.emit(Vector2(global_position.x, _home_pos.y + 52.0))
	queue_free()


func _get_player() -> Node2D:
	var list: Array[Node] = get_tree().get_nodes_in_group("player")
	if list.is_empty():
		return null
	return list[0] as Node2D


func _sync_sprite() -> void:
	if not _sprite:
		return
	_sprite.flip_h = facing < 0
	var bob: float = sin(_anim_time * 10.0) * 2.2
	_sprite.position = Vector2(0.0, -24.0 + bob)
	if _state == "dive" or _state == "windup_dive":
		_sprite.frame = 1
	elif _state == "windup_barrage":
		_sprite.frame = 2
	elif _phase == 2:
		_sprite.frame = 3
	else:
		_sprite.frame = 0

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
	else:
		_sprite.modulate = Color.WHITE

	if _aura_light:
		_aura_light.color = Color(0.62, 1.0, 0.34) if _phase == 1 else Color(0.94, 0.34, 0.98)


func _draw() -> void:
	_sync_sprite()

	# Oil slick droplets
	if _oil_timer > 0.0:
		for oi in range(4):
			var ox: float = -12.0 + float(oi) * 8.0
			var oy: float = -8.0 - fmod(_anim_time * 18.0 + float(oi) * 6.0, 28.0)
			draw_circle(Vector2(ox, oy), 2.5, Color(0.16, 0.10, 0.22, 0.90))
			draw_circle(Vector2(ox - 0.6, oy - 0.6), 1.0, Color(0.65, 0.44, 0.88, 0.85))

	# Burn / Blue Flame (Burning Rosin)
	if _burn_timer > 0.0:
		var blue: bool = is_burning_oil()
		var outer_c: Color = Color(0.18, 0.64, 1.0, 0.92) if blue else Color(1.0, 0.46, 0.12, 0.92)
		var inner_c: Color = Color(0.76, 0.96, 1.0, 0.95) if blue else Color(1.0, 0.90, 0.32, 0.95)
		var fh: float = 14.0 if blue else 10.0
		for fi in range(4):
			var fx: float = -12.0 + float(fi) * 8.0
			var flick: float = sin(_anim_time * 22.0 + float(fi) * 1.9) * 3.0
			var fy: float = -22.0 - float(fi % 2) * 5.0
			var fpoly: PackedVector2Array = PackedVector2Array([
				Vector2(fx - 4.0, fy + 2.5),
				Vector2(fx + flick * 0.4, fy - fh - flick),
				Vector2(fx + 4.0, fy + 2.5),
			])
			draw_colored_polygon(fpoly, outer_c)
			draw_circle(Vector2(fx, fy - 1.5), 2.2, inner_c)

	# Poison green droplets
	if _poison_timer > 0.0:
		draw_circle(Vector2(-10.0, -44.0 + sin(_anim_time * 12.0) * 2.5), 2.5, Color(0.32, 0.96, 0.48))
		draw_circle(Vector2(10.0, -40.0 + cos(_anim_time * 10.0) * 2.5), 2.2, Color(0.32, 0.96, 0.48))

	# Bleed stack pips & crimson splash
	if _bleed_stacks > 0 and _bleed_timer > 0.0:
		var start_x: float = -float(_bleed_stacks - 1) * 3.4
		for bi in range(_bleed_stacks):
			draw_circle(Vector2(start_x + float(bi) * 6.8, -50.0), 2.3, Color(1.0, 0.14, 0.24))
	if _hemorrhage_fx_timer > 0.0:
		var hprog: float = 1.0 - (_hemorrhage_fx_timer / 0.38)
		draw_arc(Vector2(0.0, -24.0), 12.0 + hprog * 30.0, 0.0, TAU, 24, Color(1.0, 0.14, 0.28, 1.0 - hprog), 3.4)

	# Frost / Slow ice crystals
	if _slow_timer > 0.0:
		for si in range(3):
			var sa: float = _anim_time * 4.0 + float(si) * (TAU / 3.0)
			var sp_ice: Vector2 = Vector2(cos(sa) * 18.0, -24.0 + sin(sa) * 8.0)
			draw_line(sp_ice + Vector2(-3.0, 0.0), sp_ice + Vector2(3.0, 0.0), Color(0.56, 0.95, 1.0), 1.6)
			draw_line(sp_ice + Vector2(0.0, -3.0), sp_ice + Vector2(0.0, 3.0), Color(0.56, 0.95, 1.0), 1.6)

	# Shock crackles & lightning arcs
	if _shock_timer > 0.0:
		for zi in range(2):
			var za: float = _anim_time * 18.0 + float(zi) * PI
			var z1: Vector2 = Vector2(cos(za) * 12.0, -24.0 + sin(za) * 10.0)
			var z2: Vector2 = z1 + Vector2(sin(_anim_time * 40.0 + float(zi)) * 6.0, -6.0)
			draw_line(z1, z2, Color(0.48, 0.95, 1.0), 1.8)
	for arc in _shock_arcs:
		var target_local: Vector2 = to_local(arc["pos"]) + Vector2(0.0, -14.0)
		var origin_local: Vector2 = Vector2(0.0, -24.0)
		var mid: Vector2 = (origin_local + target_local) * 0.5 + Vector2(randf_range(-7.0, 7.0), randf_range(-7.0, 7.0))
		var pts: PackedVector2Array = PackedVector2Array([origin_local, mid, target_local])
		draw_polyline(pts, Color(0.46, 0.95, 1.0, 0.95), 2.4)
		draw_polyline(pts, Color(0.95, 1.0, 1.0, 0.95), 1.0)

	# Golden Breach Stagger sparks
	if _breach_fx_timer > 0.0:
		var bprog: float = 1.0 - (_breach_fx_timer / 0.34)
		var brad: float = 12.0 + bprog * 24.0
		for bi2 in range(6):
			var ba: float = float(bi2) * (TAU / 6.0) + bprog * 1.2
			var p1: Vector2 = Vector2(0.0, -24.0) + Vector2(cos(ba), sin(ba)) * (brad * 0.45)
			var p2: Vector2 = Vector2(0.0, -24.0) + Vector2(cos(ba), sin(ba)) * brad
			draw_line(p1, p2, Color(1.0, 0.90, 0.24, 1.0 - bprog), 2.4)

	if _stun_timer > 0.0:
		for i in range(3):
			var a: float = _anim_time * 8.0 + float(i) * (TAU / 3.0)
			draw_circle(Vector2(cos(a) * 14.0, -56.0 + sin(a) * 4.0), 2.5, Color(1.0, 0.92, 0.30))
	if _state.begins_with("windup"):
		draw_line(Vector2(0.0, -68.0), Vector2(0.0, -56.0), Color(1.0, 0.90, 0.22), 3.4)
		draw_circle(Vector2(0.0, -52.0), 2.3, Color(1.0, 0.90, 0.22))
