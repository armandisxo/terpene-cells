extends Node2D
## Collectible loot drops: glowing crystalline Trichomes (Cells!), Gold Coins,
## Botanical Food heals, and dropped Weapons/Skills you can inspect and equip.

var kind: String = "trichome" # trichome, gold, food, gear
var amount: int = 1
var gear_data: Dictionary = {}
var velocity: Vector2 = Vector2.ZERO
var _time: float = 0.0
var _on_floor: bool = false
var _player_near: bool = false
var _gear_sprite: Sprite2D = null


func setup(cfg: Dictionary) -> void:
	global_position = cfg.get("pos", Vector2.ZERO)
	kind = str(cfg.get("kind", "trichome"))
	amount = int(cfg.get("amount", 1))
	gear_data = cfg.get("gear", {})
	velocity = cfg.get("vel", Vector2(randf_range(-65.0, 65.0), randf_range(-170.0, -90.0)))

	if kind == "gear" and not gear_data.is_empty():
		var gid: String = str(gear_data.get("id", "kush_cleaver"))
		_gear_sprite = Sprite2D.new()
		_gear_sprite.texture = SpriteFactory.make_lit_canvas_texture(
			"res://assets/icons/%s.png" % gid,
			"res://assets/icons/%s_n.png" % gid
		)
		_gear_sprite.centered = true
		_gear_sprite.scale = Vector2(0.46, 0.46)
		_gear_sprite.position = Vector2(0.0, -10.0)
		_gear_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_gear_sprite)


func _physics_process(delta: float) -> void:
	_time += delta
	if not _on_floor:
		velocity.y += 580.0 * delta
		var next_pos: Vector2 = global_position + velocity * delta
		var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
		var q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, next_pos + Vector2(0, 4), 1 | 8)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty() and velocity.y > 0.0:
			global_position = hit["position"] - Vector2(0, 4)
			velocity = Vector2.ZERO
			_on_floor = true
		else:
			global_position = next_pos

	var player: Node2D = _get_player()
	if not player:
		queue_redraw()
		return

	var dist: float = global_position.distance_to(player.global_position + Vector2(0, -10))
	if kind == "trichome" or kind == "gold":
		if dist < 68.0 and _time > 0.25:
			var pull: Vector2 = ((player.global_position + Vector2(0, -12)) - global_position).normalized()
			global_position += pull * 220.0 * delta
			_on_floor = true
		if dist < 16.0 and _time > 0.18:
			if kind == "trichome":
				RunState.add_currency(amount, 0)
				SoundFX.play("pickup", -7.0)
			else:
				RunState.add_currency(0, amount)
				SoundFX.play("coin", -7.0)
			queue_free()
			return
	elif kind == "food":
		if dist < 18.0 and _time > 0.25:
			var heal_amt: int = int(round(float(RunState.max_hp) * 0.35))
			RunState.heal(heal_amt)
			RunState.notify("Herbal Infusion +%d HP" % heal_amt, Color(0.42, 0.98, 0.56))
			SoundFX.play("heal", -5.0)
			queue_free()
			return
	elif kind == "gear":
		_player_near = dist < 26.0
		if _player_near and Input.is_action_just_pressed("interact"):
			RunState.equip_item(gear_data)
			SoundFX.play("scroll", -5.0)
			queue_free()
			return

	queue_redraw()


func _get_player() -> Node2D:
	var list: Array[Node] = get_tree().get_nodes_in_group("player")
	if list.is_empty():
		return null
	return list[0] as Node2D


func _draw() -> void:
	var bob: float = sin(_time * 5.0) * 2.0
	if kind == "trichome":
		draw_circle(Vector2(0, bob - 3), 6.5, Color(0.32, 0.96, 0.85, 0.28))
		var dia: PackedVector2Array = PackedVector2Array([
			Vector2(0, bob - 8),
			Vector2(4, bob - 3),
			Vector2(0, bob + 2),
			Vector2(-4, bob - 3),
		])
		draw_colored_polygon(dia, Color(0.38, 0.98, 0.88))
		draw_circle(Vector2(0, bob - 3), 1.4, Color.WHITE)
	elif kind == "gold":
		draw_circle(Vector2(0, bob - 3), 3.6, Color(0.98, 0.80, 0.22))
		draw_circle(Vector2(0, bob - 3), 1.6, Color(1.0, 0.95, 0.65))
	elif kind == "food":
		draw_circle(Vector2(0, bob - 5), 6.0, Color(0.35, 0.95, 0.52, 0.28))
		SpriteFactory.draw_cannabis_leaf(self, Vector2(0, bob - 5), 6.5, Color(0.38, 0.95, 0.54))
	elif kind == "gear":
		var c: Color = gear_data.get("rarity_color", gear_data.get("color", Color(0.98, 0.80, 0.28)))
		draw_circle(Vector2(0, bob - 11), 13.0, Color(c.r, c.g, c.b, 0.28))
		if _gear_sprite:
			_gear_sprite.position = Vector2(0.0, bob - 11.0)
		else:
			draw_rect(Rect2(-6, bob - 14, 12, 12), c)
		if _player_near:
			var font: Font = ThemeDB.fallback_font
			var rtag: String = str(gear_data.get("rarity", "Common"))
			var title: String = "[F] [%s] %s Lv.%d" % [rtag, gear_data.get("name", "Gear"), int(gear_data.get("tier", 1))]
			var aff: String = AffixSystem.get_affix_summary(gear_data, true)
			var t_w: float = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			var a_w: float = font.get_string_size(aff, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x if aff != "" else 0.0
			var box_w: float = maxf(t_w, a_w) + 12.0
			var box_h: float = 26.0 if aff != "" else 15.0
			var bx: float = -box_w * 0.5
			var by: float = -48.0 if aff != "" else -38.0
			draw_rect(Rect2(bx, by, box_w, box_h), Color(0.04, 0.06, 0.08, 0.90))
			draw_rect(Rect2(bx, by, box_w, box_h), c, false, 0.9)
			draw_string_outline(font, Vector2(bx + 6.0, by + 11.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 2, Color(0.02, 0.03, 0.04, 0.95))
			draw_string(font, Vector2(bx + 6.0, by + 11.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, c)
			if aff != "":
				draw_string_outline(font, Vector2(bx + 6.0, by + 22.0), aff, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 2, Color(0.02, 0.03, 0.04, 0.95))
				draw_string(font, Vector2(bx + 6.0, by + 22.0), aff, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.80, 0.98, 0.86))
