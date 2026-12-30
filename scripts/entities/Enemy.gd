extends CharacterBody2D
## Dead Cells-style Enemy with patrol, alert chase, crisp "!" telegraph before attacks
## (for dodge/parry timing), stagger/stun stars, terpene poison DoT, root trap status, and loot drops.

const GRAVITY: float = 880.0

var enemy_id: String = "resin_crawler"
var def: Dictionary = {}
var world_ref: Node = null

var max_hp: int = 50
var hp: int = 50
var damage: int = 14
var facing: int = -1

var _state: String = "patrol" # patrol, chase, windup, recover, stunned
var _state_timer: float = 0.0
var _attack_cd: float = 0.0
var _patrol_timer: float = 1.5
var _hit_flash: float = 0.0
var _stun_timer: float = 0.0
var _root_timer: float = 0.0
var _poison_timer: float = 0.0
var _poison_tick: float = 0.0
var _anim_time: float = 0.0
var _base_y: float = 0.0
var _sprite: Sprite2D = null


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
	var sc: float = float(def.get("sprite_scale", 0.56))
	_sprite.texture = SpriteFactory.make_lit_canvas_texture(sp_path, nm_path)
	_sprite.scale = Vector2(sc, sc)
	_sprite.position = Vector2(0.0, -14.0 if str(def.get("behavior", "")) == "flying" else -26.0 * sc)


func is_stunned() -> bool:
	return _stun_timer > 0.0


func is_poisoned() -> bool:
	return _poison_timer > 0.0


func is_rooted() -> bool:
	return _root_timer > 0.0


func apply_root(duration: float) -> void:
	_root_timer = maxf(_root_timer, duration)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(0, -28), "ROOTED!", Color(0.84, 0.56, 0.98), false)


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_root_timer = maxf(0.0, _root_timer - delta)

	if _poison_timer > 0.0:
		_poison_timer -= delta
		_poison_tick -= delta
		if _poison_tick <= 0.0:
			_poison_tick = 0.55
			var tick_dmg: int = maxi(3, int(round(6.0 * RunState.get_stat_multiplier(GameData.StatType.HYBRID))))
			_apply_raw_damage(tick_dmg, Color(0.36, 0.96, 0.52), false)

	var behavior: String = str(def.get("behavior", "melee"))
	var is_flying: bool = behavior == "flying"

	if not is_flying:
		velocity.y = minf(velocity.y + GRAVITY * delta, 440.0)

	if _stun_timer > 0.0:
		_stun_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 520.0 * delta)
		if is_flying:
			velocity.y = move_toward(velocity.y, 0.0, 320.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	var player: Node2D = _get_player()
	var dist: float = 9999.0
	var to_player: Vector2 = Vector2.ZERO
	if player:
		to_player = (player.global_position + Vector2(0, -10)) - (global_position + Vector2(0, -10))
		dist = to_player.length()

	var detect_r: float = float(def.get("detect_range", 170.0))
	var attack_r: float = float(def.get("attack_range", 30.0))
	var spd: float = float(def.get("speed", 75.0))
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
				velocity.y = sin(_anim_time * 3.0) * 24.0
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
			_state_timer -= delta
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


func _perform_attack(player: Node2D, behavior: String) -> void:
	if not player or not is_instance_valid(player):
		return
	if behavior == "ranged" or behavior == "flying":
		SoundFX.play("shoot", -6.0)
		var dir: Vector2 = ((player.global_position + Vector2(0, -12)) - (global_position + Vector2(0, -12))).normalized()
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


func take_hit(amount: int, knockback: Vector2, is_crit: bool, stun_duration: float, apply_poison: bool) -> void:
	var dmg: int = amount
	if _root_timer > 0.0:
		dmg = int(round(float(dmg) * 1.35)) # Rooted enemies take bonus damage!
	if apply_poison:
		_poison_timer = 4.0
		_poison_tick = 0.25

	_hit_flash = 0.12
	velocity = knockback * (0.6 if str(def.get("behavior", "")) == "heavy" else 1.0)
	if stun_duration > 0.0:
		var resist: float = 0.65 if str(def.get("behavior", "")) == "heavy" else 1.0
		var eff_stun: float = stun_duration * resist
		if eff_stun >= 0.18:
			_stun_timer = maxf(_stun_timer, eff_stun)
			if _state == "windup":
				_state = "chase" # Breach interrupts windup!

	if is_crit:
		SoundFX.play("crit", -4.0)
	else:
		SoundFX.play("hit", -5.0)

	var col: Color = Color(1.0, 0.92, 0.28) if is_crit else Color(0.98, 0.98, 0.95)
	_apply_raw_damage(dmg, col, is_crit)


func _apply_raw_damage(amount: int, num_color: Color, is_crit: bool) -> void:
	hp -= amount
	if world_ref and world_ref.has_method("spawn_damage_number"):
		var label: String = "%d!" % amount if is_crit else "%d" % amount
		world_ref.spawn_damage_number(global_position + Vector2(randf_range(-6.0, 6.0), -26.0), label, num_color, is_crit)
	if hp <= 0:
		_die()


func _die() -> void:
	RunState.register_kill()
	if world_ref and world_ref.has_method("on_enemy_killed"):
		world_ref.on_enemy_killed(global_position, int(def.get("trichomes", 3)), int(def.get("gold", 14)), false)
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
	var sc: float = float(def.get("sprite_scale", 0.56))
	_sprite.flip_h = facing < 0
	_sprite.frame = 1 if (_state == "windup" or _state == "recover") else 0
	var walk_bob: float = sin(_anim_time * 12.0) * 1.5 if absf(velocity.x) > 10.0 else sin(_anim_time * 4.5) * 0.8
	var base_y: float = -14.0 if behavior == "flying" else -26.0 * sc
	_sprite.position = Vector2(0.0, base_y + walk_bob)
	if _hit_flash > 0.0:
		_sprite.modulate = Color(3.2, 3.2, 3.2, 1.0)
	elif _poison_timer > 0.0:
		_sprite.modulate = Color(0.75, 1.15, 0.78, 1.0)
	else:
		_sprite.modulate = Color.WHITE


func _draw() -> void:
	_sync_enemy_sprite()
	var sz: Vector2 = def.get("size", Vector2(18, 22))

	# Poison green droplets
	if _poison_timer > 0.0:
		draw_circle(Vector2(-5, -sz.y - 4.0 + sin(_anim_time * 12.0) * 2.0), 2.0, Color(0.32, 0.96, 0.48))
		draw_circle(Vector2(5, -sz.y - 1.0 + cos(_anim_time * 10.0) * 2.0), 1.8, Color(0.32, 0.96, 0.48))

	# Rooted resin web around feet
	if _root_timer > 0.0:
		draw_rect(Rect2(-12, -4, 24, 4), Color(0.84, 0.56, 0.98, 0.85))

	# Stun orbiting stars (Dead Cells Breach!)
	if _stun_timer > 0.0:
		for i in range(3):
			var a: float = _anim_time * 8.0 + float(i) * (TAU / 3.0)
			var sp: Vector2 = Vector2(cos(a) * 10.0, -sz.y - 10.0 + sin(a) * 3.0)
			draw_circle(sp, 2.0, Color(1.0, 0.92, 0.30))

	# Signature Dead Cells "!" Attack Telegraph!
	if _state == "windup":
		var pulse: float = 1.0 + sin(_anim_time * 36.0) * 0.25
		var top_y: float = -sz.y - 18.0
		draw_line(Vector2(0, top_y - 7.0 * pulse), Vector2(0, top_y - 1.0), Color(1.0, 0.90, 0.22), 2.8)
		draw_circle(Vector2(0, top_y + 2.5), 1.8, Color(1.0, 0.90, 0.22))

	# Compact HP bar when damaged
	if hp < max_hp:
		var bw: float = maxf(20.0, sz.x + 6.0)
		var frac: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
		draw_rect(Rect2(-bw * 0.5, -sz.y - 8.0, bw, 3.0), Color(0.08, 0.08, 0.10, 0.85))
		draw_rect(Rect2(-bw * 0.5, -sz.y - 8.0, bw * frac, 3.0), Color(0.95, 0.28, 0.32))
