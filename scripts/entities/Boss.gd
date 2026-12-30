extends CharacterBody2D
## Biome 4 Boss: The Mold Sovereign — Guardian of the Emerald Triangle Redwoods.
## Multi-phase Dead Cells-style boss with telegraphed dash cleave, reflectable radial spore volley,
## and seismic slam waves.

signal boss_hp_changed(boss_name: String, current_hp: int, max_hp: int)
signal boss_defeated(pos: Vector2)

const GRAVITY: float = 860.0
const BOSS_NAME: String = "THE BLIGHT EXTERMINATOR"

var world_ref: Node = null
var max_hp: int = 720
var hp: int = 720
var facing: int = -1
var active: bool = false

var _phase: int = 1
var _state: String = "idle" # idle, chase, windup_dash, dash, windup_volley, windup_slam, slam
var _state_timer: float = 0.0
var _attack_cd: float = 1.2
var _hit_flash: float = 0.0
var _stun_timer: float = 0.0
var _poison_timer: float = 0.0
var _poison_tick: float = 0.0
var _anim_time: float = 0.0
var _sprite: Sprite2D = null
var _aura_light: PointLight2D = null


func setup(world: Node) -> void:
	world_ref = world
	add_to_group("enemies")
	add_to_group("boss")
	collision_layer = 4
	collision_mask = 1 | 8
	hp = max_hp

	_sprite = Sprite2D.new()
	_sprite.texture = SpriteFactory.make_lit_canvas_texture(
		"res://assets/sprites/boss_exterminator.png",
		"res://assets/sprites/boss_exterminator_n.png"
	)
	_sprite.hframes = 4
	_sprite.vframes = 1
	_sprite.frame = 0
	_sprite.centered = true
	_sprite.scale = Vector2(0.76, 0.76)
	_sprite.position = Vector2(0.0, -35.0)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)

	_aura_light = PointLight2D.new()
	_aura_light.texture = SpriteFactory.make_radial_glow_texture(96)
	_aura_light.color = Color(0.45, 1.0, 0.42)
	_aura_light.energy = 0.85
	_aura_light.texture_scale = 2.0
	_aura_light.height = 30.0
	_aura_light.position = Vector2(0.0, -34.0)
	add_child(_aura_light)


func is_stunned() -> bool:
	return _stun_timer > 0.0


func is_poisoned() -> bool:
	return _poison_timer > 0.0


func is_rooted() -> bool:
	return false


func apply_root(_dur: float) -> void:
	pass # Boss resists full root


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_attack_cd = maxf(0.0, _attack_cd - delta)

	if _poison_timer > 0.0:
		_poison_timer -= delta
		_poison_tick -= delta
		if _poison_tick <= 0.0:
			_poison_tick = 0.55
			var tick_dmg: int = maxi(4, int(round(8.0 * RunState.get_stat_multiplier(GameData.StatType.HYBRID))))
			_apply_raw_damage(tick_dmg, Color(0.36, 0.96, 0.52), false)

	velocity.y = minf(velocity.y + GRAVITY * delta, 460.0)

	var player: Node2D = _get_player()
	if not player:
		move_and_slide()
		queue_redraw()
		return

	var to_player: Vector2 = player.global_position - global_position
	var dist: float = to_player.length()

	if not active:
		if dist < 270.0:
			active = true
			SoundFX.play("boss_roar", -2.0)
			if MusicPlayer.has_method("play_track"):
				MusicPlayer.play_track("boss")
			boss_hp_changed.emit(BOSS_NAME, hp, max_hp)
			_state = "chase"
			if world_ref and world_ref.has_method("add_camera_shake"):
				world_ref.add_camera_shake(0.55)
		move_and_slide()
		queue_redraw()
		return

	if _phase == 1 and hp <= int(float(max_hp) * 0.5):
		_phase = 2
		SoundFX.play("boss_roar", -1.0)
		RunState.notify("THE BLIGHT EXTERMINATOR ENRAGES!", Color(0.95, 0.36, 0.88))
		if world_ref and world_ref.has_method("add_camera_shake"):
			world_ref.add_camera_shake(0.75)

	if _stun_timer > 0.0:
		_stun_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 500.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	var spd: float = 92.0 if _phase == 1 else 124.0

	match _state:
		"chase":
			facing = 1 if to_player.x >= 0.0 else -1
			velocity.x = float(facing) * spd
			if _attack_cd <= 0.0:
				var roll: int = randi() % 3
				if roll == 0:
					_state = "windup_dash"
					_state_timer = 0.52 if _phase == 1 else 0.40
					SoundFX.play("alert", -6.0)
				elif roll == 1:
					_state = "windup_volley"
					_state_timer = 0.55
					SoundFX.play("alert", -6.0)
				else:
					_state = "windup_slam"
					_state_timer = 0.45
					velocity = Vector2(float(facing) * 110.0, -340.0)
					SoundFX.play("jump", -4.0)

		"windup_dash":
			facing = 1 if to_player.x >= 0.0 else -1
			velocity.x = move_toward(velocity.x, 0.0, 650.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = "dash"
				_state_timer = 0.32
				velocity.x = float(facing) * (310.0 if _phase == 1 else 365.0)
				SoundFX.play("heavy_slash", -3.0)

		"dash":
			_state_timer -= delta
			if dist <= 34.0 and player.has_method("take_damage"):
				player.take_damage(26, Vector2(float(facing) * 230.0, -145.0), self)
			if _state_timer <= 0.0 or is_on_wall():
				_state = "chase"
				_attack_cd = 1.25 if _phase == 1 else 0.85

		"windup_volley":
			velocity.x = move_toward(velocity.x, 0.0, 500.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_fire_spore_volley(player)
				_state = "chase"
				_attack_cd = 1.45 if _phase == 1 else 1.05

		"windup_slam":
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = "slam"
				velocity = Vector2(0.0, 480.0)

		"slam":
			velocity.y = 480.0
			if is_on_floor():
				_trigger_slam_waves()
				_state = "chase"
				_attack_cd = 1.4 if _phase == 1 else 1.0

	move_and_slide()
	queue_redraw()


func _fire_spore_volley(player: Node2D) -> void:
	SoundFX.play("shoot", -3.0)
	if not world_ref or not world_ref.has_method("spawn_projectile"):
		return
	var base_dir: Vector2 = ((player.global_position + Vector2(0, -12)) - (global_position + Vector2(0, -24))).normalized()
	var count: int = 5 if _phase == 1 else 7
	for i in range(count):
		var spread: float = (float(i) - float(count - 1) * 0.5) * 0.22
		world_ref.spawn_projectile({
			"pos": global_position + Vector2(0, -24),
			"vel": base_dir.rotated(spread) * 210.0,
			"damage": 18,
			"from_player": false,
			"kind": "bolt",
			"color": Color(0.92, 0.36, 0.98),
		})


func _trigger_slam_waves() -> void:
	SoundFX.play("slam", -2.0)
	if world_ref and world_ref.has_method("add_camera_shake"):
		world_ref.add_camera_shake(0.65)
	if world_ref and world_ref.has_method("spawn_projectile"):
		for dir_x in [-1.0, 1.0]:
			world_ref.spawn_projectile({
				"pos": global_position + Vector2(dir_x * 16.0, -8.0),
				"vel": Vector2(dir_x * 235.0, 0.0),
				"damage": 22,
				"from_player": false,
				"kind": "bolt",
				"color": Color(0.45, 0.98, 0.42),
			})


func take_hit(amount: int, knockback: Vector2, is_crit: bool, stun_duration: float, apply_poison: bool) -> void:
	if apply_poison:
		_poison_timer = 4.5
		_poison_tick = 0.25
	_hit_flash = 0.10
	velocity += knockback * 0.2
	if stun_duration >= 1.0:
		_stun_timer = maxf(_stun_timer, 0.65)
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
		boss_defeated.emit(global_position)
		queue_free()


func _get_player() -> Node2D:
	var list: Array[Node] = get_tree().get_nodes_in_group("player")
	if list.is_empty():
		return null
	return list[0] as Node2D


func _sync_boss_sprite() -> void:
	if not _sprite:
		return
	_sprite.flip_h = facing < 0
	var bob: float = sin(_anim_time * 6.0) * 1.6
	_sprite.position = Vector2(0.0, -35.0 + bob)

	if _state == "dash" or _state == "windup_dash":
		_sprite.frame = 1
	elif _state == "windup_volley":
		_sprite.frame = 2
	elif _phase == 2:
		_sprite.frame = 3
	else:
		_sprite.frame = 0

	if _hit_flash > 0.0:
		_sprite.modulate = Color(3.2, 3.2, 3.2, 1.0)
	else:
		_sprite.modulate = Color.WHITE

	if _aura_light:
		_aura_light.color = Color(0.45, 1.0, 0.42) if _phase == 1 else Color(0.95, 0.32, 0.96)


func _draw() -> void:
	_sync_boss_sprite()

	# Stun orbiting stars
	if _stun_timer > 0.0:
		for i in range(3):
			var a: float = _anim_time * 8.0 + float(i) * (TAU / 3.0)
			draw_circle(Vector2(cos(a) * 14.0, -64.0 + sin(a) * 4.0), 2.5, Color(1.0, 0.92, 0.30))

	# Telegraph "!"
	if _state.begins_with("windup"):
		draw_line(Vector2(0, -76), Vector2(0, -64), Color(1.0, 0.90, 0.22), 3.6)
		draw_circle(Vector2(0, -60), 2.5, Color(1.0, 0.90, 0.22))
