extends Node2D
## Handles player bolts, enemy projectiles (parry-reflectable!), arcing grenades,
## deployable Myrcene Mist Totem turrets, and Sticky Resin Snare traps.

var world_ref: Node = null
var kind: String = "bolt" # bolt, grenade, turret, trap
var from_player: bool = true
var velocity: Vector2 = Vector2.ZERO
var damage: int = 15
var radius: float = 55.0
var color: Color = Color(0.36, 0.92, 0.54)
var poison: bool = false
var duration: float = 3.0
var fire_interval: float = 0.65
var root_duration: float = 2.6

var _life: float = 2.5
var _fire_timer: float = 0.2
var _time: float = 0.0
var _sprite: Sprite2D = null


func setup(cfg: Dictionary, world: Node) -> void:
	world_ref = world
	global_position = cfg.get("pos", Vector2.ZERO)
	velocity = cfg.get("vel", Vector2.ZERO)
	damage = int(cfg.get("damage", 15))
	from_player = bool(cfg.get("from_player", true))
	kind = str(cfg.get("kind", "bolt"))
	color = cfg.get("color", Color(0.36, 0.92, 0.54))
	poison = bool(cfg.get("poison", false))
	radius = float(cfg.get("radius", 60.0))
	duration = float(cfg.get("duration", 10.0))
	fire_interval = float(cfg.get("fire_interval", 0.65))
	root_duration = float(cfg.get("root_duration", 2.6))

	if kind == "turret" or kind == "trap":
		_life = duration
	elif kind == "grenade":
		_life = 2.2
	else:
		_life = 2.0

	if not from_player and kind == "bolt":
		add_to_group("enemy_projectiles")

	if kind in ["grenade", "turret", "trap"]:
		var icon_id: String = "kief_grenade" if kind == "grenade" else ("mist_turret" if kind == "turret" else "resin_trap")
		_sprite = Sprite2D.new()
		_sprite.texture = SpriteFactory.make_lit_canvas_texture(
			"res://assets/icons/%s.png" % icon_id,
			"res://assets/icons/%s_n.png" % icon_id
		)
		_sprite.centered = true
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if kind == "grenade":
			_sprite.scale = Vector2(0.34, 0.34)
		elif kind == "turret":
			_sprite.scale = Vector2(0.52, 0.52)
			_sprite.position = Vector2(0.0, -10.0)
		else:
			_sprite.scale = Vector2(0.42, 0.42)
			_sprite.position = Vector2(0.0, -4.0)
		add_child(_sprite)


func reflect_by_player(new_damage: int) -> void:
	if from_player:
		return
	from_player = true
	remove_from_group("enemy_projectiles")
	velocity = -velocity * 1.75
	damage = maxi(damage * 2, new_damage)
	color = Color(0.86, 0.64, 1.0)
	_life = 2.2


func _physics_process(delta: float) -> void:
	_time += delta
	_life -= delta
	if _life <= 0.0:
		if kind == "grenade":
			_explode_grenade()
		queue_free()
		return

	if kind == "bolt":
		_step_bolt(delta)
	elif kind == "grenade":
		_step_grenade(delta)
	elif kind == "turret":
		_step_turret(delta)
	elif kind == "trap":
		_step_trap()

	queue_redraw()


func _step_bolt(delta: float) -> void:
	var next_pos: Vector2 = global_position + velocity * delta
	# Check world wall collision
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, next_pos, 1)
	if not space.intersect_ray(q).is_empty():
		queue_free()
		return
	global_position = next_pos

	if from_player:
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position + Vector2(0, 10)) <= 18.0:
				if enemy.has_method("take_hit"):
					var kb: Vector2 = Vector2(signf(velocity.x) * 85.0, -55.0)
					enemy.take_hit(damage, kb, false, 0.12, poison)
				queue_free()
				return
	else:
		for p in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(p) and p.global_position.distance_to(global_position + Vector2(0, 12)) <= 16.0:
				if p.has_method("is_parrying") and p.is_parrying():
					reflect_by_player(RunState.get_gear_damage(RunState.secondary_weapon) * 2)
					if p.has_method("on_successful_parry"):
						p.on_successful_parry(global_position)
					return
				if p.has_method("take_damage"):
					p.take_damage(damage, Vector2(signf(velocity.x) * 145.0, -90.0), null)
				queue_free()
				return


func _step_grenade(delta: float) -> void:
	velocity.y += 580.0 * delta
	var next_pos: Vector2 = global_position + velocity * delta
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, next_pos, 1 | 8)
	if not space.intersect_ray(q).is_empty():
		_explode_grenade()
		queue_free()
		return
	global_position = next_pos
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position + Vector2(0, 10)) <= 18.0:
			_explode_grenade()
			queue_free()
			return


func _explode_grenade() -> void:
	SoundFX.play("explosion", -3.0)
	if world_ref and world_ref.has_method("add_camera_shake"):
		world_ref.add_camera_shake(0.5)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= radius:
			if enemy.has_method("take_hit"):
				var kb_dir: float = signf(enemy.global_position.x - global_position.x)
				if kb_dir == 0.0:
					kb_dir = 1.0
				enemy.take_hit(damage, Vector2(kb_dir * 200.0, -140.0), true, 0.9, true)


func _step_turret(delta: float) -> void:
	_fire_timer -= delta
	if _fire_timer > 0.0:
		return
	var best: Node2D = null
	var best_d: float = 210.0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			var d: float = enemy.global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = enemy as Node2D
	if best and world_ref and world_ref.has_method("spawn_projectile"):
		_fire_timer = fire_interval
		SoundFX.play("shoot", -9.0)
		var dir: Vector2 = ((best.global_position + Vector2(0, -12)) - (global_position + Vector2(0, -10))).normalized()
		world_ref.spawn_projectile({
			"pos": global_position + Vector2(0, -10),
			"vel": dir * 360.0,
			"damage": damage,
			"from_player": true,
			"kind": "bolt",
			"color": color,
			"poison": true,
		})


func _step_trap() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= 22.0:
			SoundFX.play("hit", -4.0)
			if enemy.has_method("apply_root"):
				enemy.apply_root(root_duration)
			if enemy.has_method("take_hit"):
				enemy.take_hit(damage, Vector2.ZERO, false, 0.35, true)
			queue_free()
			return


func _draw() -> void:
	if kind == "bolt":
		draw_circle(Vector2.ZERO, 5.2, Color(color.r, color.g, color.b, 0.32))
		draw_circle(Vector2.ZERO, 3.0, color)
		draw_circle(Vector2.ZERO, 1.4, Color.WHITE)
	elif kind == "grenade":
		if _sprite:
			_sprite.rotation = _time * 12.0
		draw_circle(Vector2.ZERO, 7.0, Color(color.r, color.g, color.b, 0.25))
	elif kind == "turret":
		var pulse: float = 9.0 + sin(_time * 8.0) * 1.6
		draw_circle(Vector2(0, -10), pulse, Color(color.r, color.g, color.b, 0.20))
	elif kind == "trap":
		draw_circle(Vector2(0, -4), 8.0, Color(color.r, color.g, color.b, 0.16))
