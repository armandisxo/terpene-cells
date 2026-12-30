extends Node2D
## World interactables & breakable Dead Cells doors:
## - scroll: Terpene Scroll Pedestal (opens Sativa/Indica/Hybrid modal)
## - chest / cursed_chest / streak_chest: Loot chests
## - teleporter: Fast-travel Teleportation Shrine
## - shop: Apothecary Merchant
## - biome_exit / next_biome_gate / victory_portal: Progression portals
## - fountain / cultivator: Greenhouse safe passage facilities
## - door: Breakable Wooden Door (smash with roll or melee to stun enemies behind it!)

var world_ref: Node = null
var kind: String = "scroll"
var label_text: String = ""
var tier: int = 1
var next_biome: int = 1
var required_streak: int = 10
var used: bool = false

var _time: float = 0.0
var _player_near: bool = false
var _door_body: StaticBody2D = null
var _sprite: Sprite2D = null
var _glow_light: PointLight2D = null
var _base_sprite_y: float = -20.0
var _prompt_y: float = -52.0


func setup(cfg: Dictionary, world: Node) -> void:
	world_ref = world
	global_position = cfg.get("pos", Vector2.ZERO)
	kind = str(cfg.get("kind", "scroll"))
	label_text = str(cfg.get("label", ""))
	tier = int(cfg.get("tier", 1))
	next_biome = int(cfg.get("next_biome", 1))
	required_streak = int(cfg.get("required_streak", 10))

	if kind == "door":
		add_to_group("breakable_doors")
		_door_body = StaticBody2D.new()
		_door_body.collision_layer = 1
		_door_body.collision_mask = 0
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(8.0, 46.0)
		cs.shape = rect
		cs.position = Vector2(0.0, -23.0)
		_door_body.add_child(cs)
		add_child(_door_body)
	elif kind == "teleporter":
		add_to_group("teleporters")

	_setup_prop_visuals()


func _setup_prop_visuals() -> void:
	var asset_name: String = "scroll_pedestal"
	var sc: float = 0.62
	var light_col: Color = Color(0.0, 0.0, 0.0, 0.0)
	var light_energy: float = 0.65
	var light_y: float = -22.0

	match kind:
		"scroll":
			asset_name = "scroll_pedestal"
			sc = 0.62
			light_col = Color(0.86, 0.62, 1.0)
			light_energy = 0.74
		"dual_scroll":
			asset_name = "dual_scroll_pedestal"
			sc = 0.64
			light_col = Color(0.32, 0.96, 0.78)
			light_energy = 0.78
		"chest", "streak_chest":
			asset_name = "treasure_chest"
			sc = 0.58
			light_col = Color(1.0, 0.80, 0.28)
			light_energy = 0.55
			light_y = -14.0
		"cursed_chest":
			asset_name = "cursed_chest"
			sc = 0.62
			light_col = Color(0.95, 0.28, 0.98)
			light_energy = 0.85
			light_y = -18.0
		"teleporter":
			asset_name = "warp_shrine"
			sc = 0.64
			light_col = Color(0.28, 0.94, 1.0)
			light_energy = 0.85
			light_y = -24.0
		"shop":
			asset_name = "apothecary_shop"
			sc = 0.72
			light_col = Color(1.0, 0.76, 0.34)
			light_energy = 0.70
			light_y = -28.0
		"cultivator":
			asset_name = "master_cultivator"
			sc = 0.68
			light_col = Color(0.42, 1.0, 0.58)
			light_energy = 0.68
			light_y = -24.0
		"alchemist":
			asset_name = "terpene_alchemist"
			sc = 0.70
			light_col = Color(0.76, 0.42, 1.0)
			light_energy = 0.80
			light_y = -24.0
		"reforger":
			asset_name = "resin_reforger"
			sc = 0.68
			light_col = Color(1.0, 0.56, 0.22)
			light_energy = 0.78
			light_y = -22.0
		"fountain":
			asset_name = "elixir_fountain"
			sc = 0.68
			light_col = Color(0.28, 0.98, 0.80)
			light_energy = 0.88
			light_y = -24.0
		"lore_tablet":
			asset_name = "scroll_pedestal"
			sc = 0.56
			light_col = Color(0.95, 0.82, 0.36)
			light_energy = 0.60
			light_y = -18.0
		"wall_rune":
			asset_name = "secret_wall_rune"
			sc = 0.54
			light_col = Color(0.26, 0.98, 0.72)
			light_energy = 0.65
			light_y = -12.0
		"timed_door":
			asset_name = "timed_vault_door"
			sc = 0.70
			light_col = Color(0.32, 0.96, 0.84)
			light_energy = 0.82
			light_y = -26.0
		"streak_door":
			asset_name = "flawless_vault_door"
			sc = 0.70
			light_col = Color(1.0, 0.42, 0.36)
			light_energy = 0.82
			light_y = -26.0
		"door":
			asset_name = "wooden_door"
			sc = 0.76
			light_col = Color(0.0, 0.0, 0.0, 0.0)
		"biome_exit", "next_biome_gate", "victory_portal":
			asset_name = "biome_portal"
			sc = 0.72
			light_col = Color(0.40, 1.0, 0.55) if kind != "victory_portal" else Color(1.0, 0.86, 0.30)
			light_energy = 0.92
			light_y = -26.0

	_sprite = Sprite2D.new()
	_sprite.texture = SpriteFactory.make_lit_canvas_texture(
		"res://assets/props/%s.png" % asset_name,
		"res://assets/props/%s_n.png" % asset_name
	)
	_sprite.centered = true
	_sprite.scale = Vector2(sc, sc)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var tex_h: float = float(_sprite.texture.get_height()) if _sprite.texture else 64.0
	_base_sprite_y = -tex_h * sc * 0.5
	_sprite.position = Vector2(0.0, _base_sprite_y)
	_prompt_y = -tex_h * sc - 10.0
	add_child(_sprite)

	if light_col.a > 0.0:
		_glow_light = PointLight2D.new()
		_glow_light.texture = SpriteFactory.make_radial_glow_texture(96)
		_glow_light.color = light_col
		_glow_light.energy = light_energy
		_glow_light.texture_scale = 1.65
		_glow_light.height = 24.0
		_glow_light.position = Vector2(0.0, light_y)
		add_child(_glow_light)


func smash(dir_facing: int) -> void:
	if used:
		return
	if kind == "wall_rune":
		used = true
		SoundFX.play("scroll", -4.0)
		if world_ref and world_ref.has_method("spawn_wall_rune_reward"):
			world_ref.spawn_wall_rune_reward(global_position)
		queue_free()
		return
	if kind != "door":
		return
	used = true
	SoundFX.play("door_break", -3.0)
	if world_ref and world_ref.has_method("add_camera_shake"):
		world_ref.add_camera_shake(0.32)
	# Dead Cells signature: smashing a door stuns enemies right behind it!
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.global_position.distance_to(global_position) <= 58.0:
			if enemy.has_method("take_hit"):
				enemy.take_hit(18, Vector2(float(dir_facing) * 200.0, -90.0), true, 1.4, false)
	queue_free()


func _process(delta: float) -> void:
	_time += delta
	_sync_prop_visuals()
	if used and kind != "teleporter" and kind != "shop" and kind != "cultivator" and kind != "fountain" and kind != "alchemist" and kind != "reforger":
		queue_redraw()
		return

	var player: Node2D = _get_player()
	if player:
		var reach: float = 54.0 if kind in ["biome_exit", "next_biome_gate", "victory_portal"] else (42.0 if kind == "wall_rune" else 36.0)
		_player_near = global_position.distance_to(player.global_position) <= reach
		if _player_near and Input.is_action_just_pressed("interact"):
			_trigger(player)
	queue_redraw()


func _sync_prop_visuals() -> void:
	if not _sprite:
		return
	var pulse: float = 0.90 + sin(_time * 4.5) * 0.12
	if _glow_light:
		_glow_light.visible = not (used and kind in ["scroll", "dual_scroll", "chest", "cursed_chest", "streak_chest", "timed_door", "streak_door", "wall_rune"])
		_glow_light.energy = pulse * (1.25 if (kind == "wall_rune" and RunState.assist_reveal_secrets) else 0.78)

	if used and kind in ["scroll", "dual_scroll", "chest", "cursed_chest", "streak_chest", "lore_tablet", "timed_door", "streak_door"]:
		_sprite.modulate = Color(0.45, 0.45, 0.50, 0.85)
	elif kind == "timed_door":
		var open_t: bool = RunState.is_timed_door_open(next_biome)
		_sprite.modulate = Color(0.50, 1.20, 0.75, 1.0) if open_t else Color(1.0, 0.35, 0.38, 0.85)
	elif kind == "streak_door":
		var open_s: bool = RunState.is_streak_door_open(next_biome)
		_sprite.modulate = Color(1.15, 0.95, 0.45, 1.0) if open_s else Color(1.0, 0.35, 0.38, 0.85)
	elif kind == "alchemist":
		_sprite.modulate = Color(0.95, 0.72, 1.20, 1.0)
	elif kind == "reforger":
		_sprite.modulate = Color(1.15, 0.82, 0.56, 1.0)
	elif kind == "wall_rune":
		_sprite.modulate = Color(0.55, 1.25, 1.25, 1.0) if RunState.assist_reveal_secrets else Color(0.45, 0.92, 0.95, 0.78)
	elif kind == "streak_chest":
		var unlocked: bool = RunState.best_biome_streak >= required_streak
		_sprite.modulate = Color(1.15, 1.05, 0.75, 1.0) if unlocked else Color(0.50, 0.52, 0.58, 0.95)
	elif kind == "victory_portal":
		_sprite.modulate = Color(1.20, 1.05, 0.55, 1.0)
	else:
		_sprite.modulate = Color.WHITE


func _trigger(player: Node2D) -> void:
	if not world_ref:
		return
	match kind:
		"door":
			smash(1 if player.global_position.x < global_position.x else -1)
		"wall_rune":
			smash(1)
		"scroll":
			used = true
			SoundFX.play("scroll", -4.0)
			if world_ref.has_method("open_scroll_modal"):
				world_ref.open_scroll_modal([])
		"dual_scroll":
			used = true
			SoundFX.play("scroll", -4.0)
			var all_s: Array = [GameData.StatType.SATIVA, GameData.StatType.INDICA, GameData.StatType.HYBRID]
			all_s.remove_at(randi() % 3)
			if world_ref.has_method("open_scroll_modal"):
				world_ref.open_scroll_modal(all_s)
		"chest":
			used = true
			SoundFX.play("scroll", -4.0)
			if world_ref.has_method("spawn_chest_loot"):
				world_ref.spawn_chest_loot(global_position, tier, false)
		"cursed_chest":
			used = true
			SoundFX.play("boss_roar", -5.0)
			RunState.apply_curse(5)
			if world_ref.has_method("spawn_chest_loot"):
				world_ref.spawn_chest_loot(global_position, tier + 1, true, true)
			if world_ref.has_method("open_scroll_modal"):
				world_ref.open_scroll_modal([])
		"timed_door":
			if not RunState.is_timed_door_open(next_biome):
				SoundFX.play("hurt", -8.0)
				var lim: int = int(GameData.TIMED_DOOR_SECONDS[clampi(next_biome, 0, GameData.TIMED_DOOR_SECONDS.size() - 1)])
				RunState.notify("TIMED VAULT LOCKED! Needed under %d:%02d!" % [lim / 60, lim % 60], Color(1.0, 0.42, 0.42))
				return
			used = true
			SoundFX.play("scroll", -2.0)
			RunState.add_currency(20, 120)
			RunState.notify("TIMED VAULT OPENED! +20 Trichomes, +120 Gold & High-Tier Gear!", Color(0.45, 1.0, 0.68))
			if world_ref.has_method("spawn_chest_loot"):
				world_ref.spawn_chest_loot(global_position, tier + 1, true, false)
		"streak_door":
			if not RunState.is_streak_door_open(next_biome):
				SoundFX.play("hurt", -8.0)
				var req: int = int(GameData.KILL_DOOR_TARGETS[clampi(next_biome, 0, GameData.KILL_DOOR_TARGETS.size() - 1)])
				RunState.notify("FLAWLESS VAULT LOCKED! Needed %d Streak (Best: %d)" % [req, RunState.best_biome_streak], Color(1.0, 0.48, 0.36))
				return
			used = true
			SoundFX.play("scroll", -2.0)
			RunState.add_currency(20, 150)
			RunState.notify("FLAWLESS VAULT OPENED! +20 Trichomes, +150 Gold & Colorless Gear!", Color(1.0, 0.88, 0.32))
			if world_ref.has_method("spawn_chest_loot"):
				world_ref.spawn_chest_loot(global_position, tier + 1, true, true)
		"streak_chest":
			if RunState.best_biome_streak < required_streak:
				SoundFX.play("hurt", -8.0)
				RunState.notify("Locked! Needed %d flawless kills (Best: %d)" % [required_streak, RunState.best_biome_streak], Color(0.95, 0.55, 0.35))
				return
			used = true
			SoundFX.play("scroll", -3.0)
			RunState.notify("Flawless Harvest Claimed!", Color(1.0, 0.88, 0.30))
			if world_ref.has_method("spawn_chest_loot"):
				world_ref.spawn_chest_loot(global_position, tier + 1, true, true)
		"teleporter":
			SoundFX.play("teleport", -4.0)
			if world_ref.has_method("teleport_to_next_shrine"):
				world_ref.teleport_to_next_shrine(self)
		"shop":
			SoundFX.play("ui_click", -5.0)
			if world_ref.has_method("open_shop_modal"):
				world_ref.open_shop_modal(tier)
		"cultivator":
			SoundFX.play("ui_click", -5.0)
			if world_ref.has_method("open_cultivator_modal"):
				world_ref.open_cultivator_modal()
		"alchemist":
			SoundFX.play("ui_click", -5.0)
			if world_ref.has_method("open_mutations_modal"):
				world_ref.open_mutations_modal()
		"reforger":
			SoundFX.play("ui_click", -5.0)
			if world_ref.has_method("open_reforger_modal"):
				world_ref.open_reforger_modal()
		"fountain":
			SoundFX.play("heal", -3.0)
			RunState.refill_flask_and_rest()
		"lore_tablet":
			used = true
			SoundFX.play("scroll", -4.0)
			RunState.add_currency(5, 25)
			RunState.notify(label_text if label_text != "" else "Ancient Cultivator Lore (+5 Trichomes, +25 Gold)", Color(1.0, 0.88, 0.42))
		"biome_exit":
			SoundFX.play("teleport", -3.0)
			if world_ref.has_method("enter_greenhouse"):
				world_ref.enter_greenhouse()
		"next_biome_gate":
			SoundFX.play("teleport", -3.0)
			if world_ref.has_method("enter_next_biome"):
				world_ref.enter_next_biome(next_biome)
		"victory_portal":
			SoundFX.play("scroll", -2.0)
			if world_ref.has_method("trigger_victory"):
				world_ref.trigger_victory()


func _get_player() -> Node2D:
	var list: Array[Node] = get_tree().get_nodes_in_group("player")
	if list.is_empty():
		return null
	return list[0] as Node2D


func _draw() -> void:
	if not _player_near:
		return
	var prompt: String = ""
	match kind:
		"door":
			prompt = "[Roll/Slash] Smash Door"
		"wall_rune":
			if not used:
				prompt = "[F/Slash] Break Secret Wall Rune"
		"scroll":
			if not used:
				prompt = "[F] Terpene Scroll of Power"
		"dual_scroll":
			if not used:
				prompt = "[F] Dual-Stat Landrace Scroll"
		"chest":
			if not used:
				prompt = "[F] Open Chest"
		"cursed_chest":
			if not used:
				prompt = "[F] Cursed Chest (Colorless Gear + 5-Kill Curse!)"
		"timed_door":
			if not used:
				var lim: int = int(GameData.TIMED_DOOR_SECONDS[clampi(next_biome, 0, GameData.TIMED_DOOR_SECONDS.size() - 1)])
				var st_t: String = "OPEN!" if RunState.is_timed_door_open(next_biome) else "LOCKED"
				prompt = "[F] Timed Vault (<%d:%02d — %s)" % [lim / 60, lim % 60, st_t]
		"streak_door":
			if not used:
				var req: int = int(GameData.KILL_DOOR_TARGETS[clampi(next_biome, 0, GameData.KILL_DOOR_TARGETS.size() - 1)])
				var st_s: String = "OPEN!" if RunState.is_streak_door_open(next_biome) else "LOCKED"
				prompt = "[F] Flawless Vault (%d/%d Streak — %s)" % [RunState.best_biome_streak, req, st_s]
		"streak_chest":
			if not used:
				prompt = "[F] Flawless Chest (%d/%d)" % [RunState.best_biome_streak, required_streak]
		"teleporter":
			prompt = "[F] Warp Shrine"
		"shop":
			prompt = "[F] Apothecary Shop"
		"cultivator":
			prompt = "[F] Master Cultivator (Collector)"
		"alchemist":
			prompt = "[F] Terpene Alchemist (Mutations)"
		"reforger":
			prompt = "[F] Resin Reforger (Minor Forge)"
		"fountain":
			prompt = "[F] Drink from Elixir Fountain"
		"lore_tablet":
			if not used:
				prompt = "[F] Inspect Secret Lore Tablet"
		"biome_exit":
			prompt = "[F] Enter Global Greenhouse"
		"next_biome_gate":
			var nb: Dictionary = GameData.get_biome(next_biome)
			prompt = "[F] Travel: %s" % nb["name"]
		"victory_portal":
			prompt = "[F] Claim Golden Harvest!"

	if prompt != "":
		var font: Font = ThemeDB.fallback_font
		var fsize: int = 9
		var tw: float = font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var pad_x: float = 6.0
		var box_w: float = tw + pad_x * 2.0
		var box_h: float = 15.0
		var box_x: float = -box_w * 0.5
		var box_y: float = _prompt_y - 11.5
		draw_rect(Rect2(box_x, box_y, box_w, box_h), Color(0.04, 0.06, 0.08, 0.88))
		draw_rect(Rect2(box_x, box_y, box_w, box_h), Color(0.95, 0.84, 0.36, 0.85), false, 0.8)
		draw_string_outline(font, Vector2(box_x + pad_x, _prompt_y), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 2, Color(0.02, 0.03, 0.04, 0.95))
		draw_string(font, Vector2(box_x + pad_x, _prompt_y), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(1.0, 0.98, 0.82))

