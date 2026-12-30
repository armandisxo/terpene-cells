extends CharacterBody2D
## Biome 2 Mid-Boss: The Fungus Gnat Matriarch — Winged Pest Queen of Kingston Dub Docks.
## Airborne 2-phase Dead Cells-style mid-boss with swooping lance dives (parryable),
## toxic brood-sac spore barrages (reflectable), and Phase 2 electric enrage.

signal boss_hp_changed(boss_name: String, current_hp: int, max_hp: int)
signal midboss_defeated(pos: Vector2)

const BOSS_NAME: String = "THE FUNGUS GNAT MATRIARCH"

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
var _stun_timer: float = 0.0
var _poison_timer: float = 0.0
var _poison_tick: float = 0.0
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
	return false


func apply_root(_dur: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_attack_cd = maxf(0.0, _attack_cd - delta)

	if _poison_timer > 0.0:
		_poison_timer -= delta
		_poison_tick -= delta
		if _poison_tick <= 0.0:
			_poison_tick = 0.55
			var tick_dmg: int = maxi(4, int(round(7.0 * RunState.get_stat_multiplier(GameData.StatType.HYBRID))))
			_apply_raw_damage(tick_dmg, Color(0.36, 0.96, 0.52), false)

	var player: Node2D = _get_player()
	if not player:
		queue_redraw()
		return

	var to_player: Vector2 = (player.global_position + Vector2(0, -14)) - (global_position + Vector2(0, -18))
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
		_stun_timer -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 420.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	match _state:
		"hover":
			facing = 1 if to_player.x >= 0.0 else -1
			var desired: Vector2 = Vector2(player.global_position.x - float(facing) * 95.0, player.global_position.y - 64.0 + sin(_anim_time * 5.0) * 14.0)
			var spd: float = 115.0 if _phase == 1 else 148.0
			velocity = (desired - global_position).limit_length(spd)
			if _attack_cd <= 0.0:
				if randf() < 0.55:
					_state = "windup_dive"
					_state_timer = 0.46 if _phase == 1 else 0.35
					_dive_vel = to_player.normalized() * (310.0 if _phase == 1 else 365.0)
					SoundFX.play("alert", -5.0)
				else:
					_state = "windup_barrage"
					_state_timer = 0.48
					SoundFX.play("alert", -5.0)

		"windup_dive":
			facing = 1 if to_player.x >= 0.0 else -1
			velocity = Vector2(-float(facing) * 45.0, -35.0)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = "dive"
				_state_timer = 0.36
				velocity = _dive_vel
				SoundFX.play("heavy_slash", -3.0)

		"dive":
			velocity = _dive_vel
			_state_timer -= delta
			if dist <= 30.0 and player.has_method("take_damage"):
				player.take_damage(20, Vector2(float(facing) * 205.0, -135.0), self)
			if _state_timer <= 0.0 or is_on_wall() or is_on_floor():
				_state = "hover"
				_attack_cd = 1.15 if _phase == 1 else 0.80

		"windup_barrage":
			velocity = velocity.move_toward(Vector2.ZERO, 320.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_fire_brood_barrage(player)
				_state = "hover"
				_attack_cd = 1.35 if _phase == 1 else 0.95

	move_and_slide()
	queue_redraw()


func _fire_brood_barrage(player: Node2D) -> void:
	SoundFX.play("shoot", -3.0)
	if not world_ref or not world_ref.has_method("spawn_projectile"):
		return
	var base_dir: Vector2 = ((player.global_position + Vector2(0, -12)) - (global_position + Vector2(0, -16))).normalized()
	var count: int = 4 if _phase == 1 else 6
	for i in range(count):
		var spread: float = (float(i) - float(count - 1) * 0.5) * 0.24
		world_ref.spawn_projectile({
			"pos": global_position + Vector2(0, -14),
			"vel": base_dir.rotated(spread) * 205.0,
			"damage": 16,
			"from_player": false,
			"kind": "bolt",
			"color": Color(0.68, 1.0, 0.32) if _phase == 1 else Color(0.95, 0.36, 0.98),
		})


func take_hit(amount: int, knockback: Vector2, is_crit: bool, stun_duration: float, apply_poison: bool) -> void:
	if apply_poison:
		_poison_timer = 4.5
		_poison_tick = 0.25
	_hit_flash = 0.10
	velocity += knockback * 0.25
	if stun_duration >= 0.9:
		_stun_timer = maxf(_stun_timer, 0.60)
	if is_crit:
		SoundFX.play("crit", -4.0)
	else:
		SoundFX.play("hit", -5.0)
	var col: Color = Color(1.0, 0.92, 0.28) if is_crit else Color(0.98, 0.98, 0.95)
	_apply_raw_damage(amount, col, is_crit)


func _apply_raw_damage(amount: int, num_color: Color, is_crit: bool) -> void:
	hp = maxi(0, hp - amount)
	boss_hp_changed.emit(BOSS_NAME, hp, max_hp)
	if world_ref and world_ref.has_method("spawn_damage_number"):
		world_ref.spawn_damage_number(global_position + Vector2(randf_range(-10.0, 10.0), -46.0), "%d" % amount, num_color, is_crit)
	if hp <= 0:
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
	_sprite.modulate = Color(3.2, 3.2, 3.2, 1.0) if _hit_flash > 0.0 else Color.WHITE
	if _aura_light:
		_aura_light.color = Color(0.62, 1.0, 0.34) if _phase == 1 else Color(0.94, 0.34, 0.98)


func _draw() -> void:
	_sync_sprite()
	if _stun_timer > 0.0:
		for i in range(3):
			var a: float = _anim_time * 8.0 + float(i) * (TAU / 3.0)
			draw_circle(Vector2(cos(a) * 14.0, -56.0 + sin(a) * 4.0), 2.5, Color(1.0, 0.92, 0.30))
	if _state.begins_with("windup"):
		draw_line(Vector2(0, -68), Vector2(0, -56), Color(1.0, 0.90, 0.22), 3.4)
		draw_circle(Vector2(0, -52), 2.3, Color(1.0, 0.90, 0.22))
