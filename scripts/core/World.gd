extends Node2D
## Active Biome / Greenhouse World Controller.
## Manages level generation, camera follow + trauma shake, Dead Cells hit-stop freeze frames,
## room discovery for the minimap, spikes, loot, teleportation shrines, and boss encounters.

signal run_ended(victory: bool)
signal request_scroll_modal(allowed_stats: Array)
signal request_shop_modal(tier: int)
signal request_cultivator_modal
signal request_mutations_modal
signal request_reforger_modal
signal request_skill_slot_modal(gear: Dictionary, pickup_node: Node)
signal biome_banner_requested(title: String, subtitle: String)
signal boss_bar_updated(boss_name: String, cur_hp: int, max_hp: int)

const PLAYER_SCENE: PackedScene = preload("res://scenes/Player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/Enemy.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/Boss.tscn")
const MIDBOSS_SCENE: PackedScene = preload("res://scenes/MidBoss.tscn")
const PROJECTILE_SCENE: PackedScene = preload("res://scenes/Projectile.tscn")
const PICKUP_SCENE: PackedScene = preload("res://scenes/Pickup.tscn")
const INTERACTABLE_SCENE: PackedScene = preload("res://scenes/Interactable.tscn")
const DAMAGE_NUM_SCENE: PackedScene = preload("res://scenes/DamageNumber.tscn")

@onready var level_renderer: Node2D = $LevelRenderer
@onready var entities_root: Node2D = $Entities
@onready var fx_root: Node2D = $FX
@onready var camera: Camera2D = $Camera2D

var player: CharacterBody2D = null
var level_data: Dictionary = {}
var _cam_pos: Vector2 = Vector2.ZERO
var _trauma: float = 0.0
var _hitstop_timer: float = 0.0
var _spike_cd: float = 0.0


func _ready() -> void:
	player = PLAYER_SCENE.instantiate() as CharacterBody2D
	player.world_ref = self
	player.player_died.connect(_on_player_died)
	add_child(player)


func start_new_run() -> void:
	RunState.reset_run()
	load_biome(0)


func load_biome(biome_idx: int) -> void:
	RunState.biome_index = biome_idx
	RunState.in_greenhouse = false
	RunState.best_biome_streak = 0
	RunState.no_hit_streak = 0
	RunState.biome_boss_hitless = true
	RunState.explorer_revealed = false
	var data: Dictionary = BiomeGenerator.generate_biome(biome_idx, RunState.run_seed)
	_build_world_from_data(data)
	var b: Dictionary = data["biome"]
	if MusicPlayer and MusicPlayer.has_method("play_track"):
		MusicPlayer.play_track(str(b["id"]))
	biome_banner_requested.emit(str(b["name"]), "%s — %s" % [b["region"], b["subtitle"]])


func enter_greenhouse() -> void:
	RunState.in_greenhouse = true
	var next_idx: int = mini(RunState.biome_index + 1, GameData.BIOMES.size() - 1)
	var data: Dictionary = BiomeGenerator.generate_greenhouse(next_idx)
	_build_world_from_data(data)
	var b: Dictionary = data["biome"]
	if MusicPlayer and MusicPlayer.has_method("play_track"):
		MusicPlayer.play_track("greenhouse")
	biome_banner_requested.emit(str(b["name"]), str(b["subtitle"]))


func enter_next_biome(next_idx: int) -> void:
	load_biome(next_idx)


func trigger_victory() -> void:
	RunState.is_run_active = false
	RunState.unlock_next_boss_cell()
	if player:
		player.set_controls_locked(true)
	run_ended.emit(true)


func _build_world_from_data(data: Dictionary) -> void:
	level_data = data
	boss_bar_updated.emit("", 0, 0)
	for child in entities_root.get_children():
		child.queue_free()
	for child in fx_root.get_children():
		child.queue_free()

	level_renderer.build_level(data)
	var spike_area: Area2D = level_renderer.get_spike_area()
	if spike_area and not spike_area.body_entered.is_connected(_on_spike_body_entered):
		spike_area.body_entered.connect(_on_spike_body_entered)

	var spawn: Vector2 = data["player_spawn"]
	player.reset_for_level(spawn)
	player.set_controls_locked(false)
	_cam_pos = spawn
	camera.global_position = spawn.round()

	# Spawn breakable wooden doors
	for dpos in data["doors"]:
		var door: Node2D = INTERACTABLE_SCENE.instantiate() as Node2D
		entities_root.add_child(door)
		door.setup({"kind": "door", "pos": dpos}, self)

	# Spawn interactables (scrolls, chests, cursed chests, teleporters, shop, exits, greenhouse, LDtk lore tablets, wall runes)
	for icfg in data["interactables"]:
		var inter: Node2D = INTERACTABLE_SCENE.instantiate() as Node2D
		entities_root.add_child(inter)
		inter.setup(icfg, self)
		if str(icfg.get("kind", "")) == "wall_rune":
			inter.add_to_group("breakable_doors")

	# Spawn enemies from budget director (including Dead Cells Elites!)
	for ecfg in data["enemy_spawns"]:
		var enemy: CharacterBody2D = ENEMY_SCENE.instantiate() as CharacterBody2D
		enemy.global_position = ecfg["pos"]
		entities_root.add_child(enemy)
		enemy.setup(str(ecfg["id"]), float(ecfg["difficulty"]), self)
		if bool(ecfg.get("elite", false)) and enemy.has_method("make_elite"):
			enemy.make_elite(str(ecfg.get("elite_skill", "")))

	# Spawn Biome 2 Mid-Boss (The Fungus Gnat Matriarch) if present
	var mbspawn: Vector2 = data.get("midboss_spawn", Vector2.ZERO)
	if mbspawn != Vector2.ZERO:
		var mb: CharacterBody2D = MIDBOSS_SCENE.instantiate() as CharacterBody2D
		mb.global_position = mbspawn
		entities_root.add_child(mb)
		mb.setup(self)
		mb.boss_hp_changed.connect(func(bname: String, chp: int, mhp: int) -> void:
			boss_bar_updated.emit(bname, chp, mhp)
		)
		mb.midboss_defeated.connect(_on_midboss_defeated)

	# Spawn Biome 4 Final Boss if present
	var bspawn: Vector2 = data["boss_spawn"]
	if bspawn != Vector2.ZERO:
		var boss: CharacterBody2D = BOSS_SCENE.instantiate() as CharacterBody2D
		boss.global_position = bspawn
		entities_root.add_child(boss)
		boss.setup(self)
		boss.boss_hp_changed.connect(func(bname: String, chp: int, mhp: int) -> void:
			boss_bar_updated.emit(bname, chp, mhp)
		)
		boss.boss_defeated.connect(_on_boss_defeated)


func _process(delta: float) -> void:
	# Dead Cells Default Timer: pauses inside the Global Greenhouse passage!
	if RunState.is_run_active and not RunState.in_greenhouse:
		RunState.run_time += delta

	_spike_cd = maxf(0.0, _spike_cd - delta)

	# Dead Cells hit-stop freeze frames (briefly pauses physics/time on heavy impact or parry)
	if _hitstop_timer > 0.0:
		_hitstop_timer -= delta
		if _hitstop_timer <= 0.0:
			Engine.time_scale = 1.0

	# Camera smooth follow + trauma shake (integer pixel-snapped to eliminate pixel-art shimmer)
	if player and is_instance_valid(player):
		var look_ahead: Vector2 = Vector2(float(player.facing) * 28.0, -18.0)
		var target: Vector2 = player.global_position + look_ahead
		_cam_pos = _cam_pos.lerp(target, minf(1.0, delta * 9.5))
		camera.global_position = _cam_pos.round()

		_trauma = maxf(0.0, _trauma - delta * 2.2)
		var shake: float = _trauma * _trauma * 10.0
		camera.offset = Vector2(round(randf_range(-shake, shake)), round(randf_range(-shake, shake)))

		_update_room_discovery()


func _update_room_discovery() -> void:
	if level_data.is_empty():
		return
	var ppos: Vector2 = player.global_position
	var rooms: Dictionary = level_data["rooms"]
	var disc_count: int = 0
	for rnode in rooms.values():
		var rect: Rect2 = rnode["world_rect"]
		if rect.has_point(ppos):
			rnode["discovered"] = true
		if bool(rnode.get("discovered", false)):
			disc_count += 1
	# Dead Cells Explorer's Instinct Rune: >= 80% discovered reveals the entire biome map!
	if not RunState.explorer_revealed and rooms.size() >= 3 and float(disc_count) / float(rooms.size()) >= 0.80:
		RunState.explorer_revealed = true
		for rnode2 in rooms.values():
			rnode2["discovered"] = true
		SoundFX.play("scroll", -4.0)
		RunState.notify("EXPLORER'S INSTINCT — Full Biome Map Revealed!", Color(0.38, 0.96, 1.0))


func trigger_hitstop(duration: float) -> void:
	_hitstop_timer = maxf(_hitstop_timer, duration)
	Engine.time_scale = 0.08


func add_camera_shake(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


func spawn_projectile(cfg: Dictionary) -> void:
	var p: Node2D = PROJECTILE_SCENE.instantiate() as Node2D
	entities_root.add_child(p)
	p.setup(cfg, self)


func spawn_damage_number(pos: Vector2, text: String, col: Color, is_crit: bool) -> void:
	var dn: Node2D = DAMAGE_NUM_SCENE.instantiate() as Node2D
	fx_root.add_child(dn)
	dn.setup(pos, text, col, is_crit)


func on_enemy_killed(pos: Vector2, trichome_count: int, gold_amount: int, is_boss: bool) -> void:
	var loot_mult: float = AffixSystem.get_equipped_loot_multiplier() if AffixSystem and AffixSystem.has_method("get_equipped_loot_multiplier") else 1.0
	var adj_tri: int = maxi(1, int(round(float(trichome_count) * loot_mult)))
	var adj_gold: int = maxi(1, int(round(float(gold_amount) * loot_mult)))
	for _i in range(adj_tri):
		_spawn_pickup({"pos": pos + Vector2(0, -10), "kind": "trichome", "amount": 1})
	var coin_drops: int = maxi(2, int(adj_gold / 6))
	for _j in range(coin_drops):
		_spawn_pickup({"pos": pos + Vector2(0, -10), "kind": "gold", "amount": int(ceil(float(adj_gold) / float(coin_drops)))})
	# Affix: Victims explode into toxic spores on death!
	if not is_boss and AffixSystem and AffixSystem.any_equipped_has_affix("explode_on_death"):
		SoundFX.play("explosion", -6.0)
		add_camera_shake(0.28)
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy) and enemy.global_position.distance_to(pos) <= 58.0:
				if enemy.has_method("take_hit"):
					enemy.take_hit(24, Vector2(signf(enemy.global_position.x - pos.x) * 140.0, -90.0), false, 0.25, true)
	# Occasional herbal food or gear drop
	if is_boss or randf() < 0.14:
		_spawn_pickup({"pos": pos + Vector2(0, -12), "kind": "food"})
	if randf() < 0.12:
		var item: Dictionary = RunState.roll_loot_weapon(RunState.biome_index + 2)
		_spawn_pickup({"pos": pos + Vector2(0, -12), "kind": "gear", "gear": item})


func spawn_chest_loot(pos: Vector2, tier: int, bonus: bool, force_colorless: bool = false) -> void:
	var item: Dictionary
	if randf() < 0.65:
		item = RunState.roll_loot_weapon(tier, "", force_colorless)
	else:
		item = RunState.roll_loot_skill(tier, force_colorless)
	_spawn_pickup({"pos": pos + Vector2(0, -16), "kind": "gear", "gear": item})
	var gold_burst: int = 5 if bonus else 3
	for _i in range(gold_burst):
		_spawn_pickup({"pos": pos + Vector2(0, -14), "kind": "gold", "amount": 15})
	for _j in range(4 if bonus else 2):
		_spawn_pickup({"pos": pos + Vector2(0, -14), "kind": "trichome", "amount": 2})


func spawn_wall_rune_reward(pos: Vector2) -> void:
	add_camera_shake(0.24)
	if randf() < 0.55:
		_spawn_pickup({"pos": pos + Vector2(0, -12), "kind": "food"})
		RunState.notify("SECRET WALL RUNE: Found Hidden Herbal Food!", Color(0.42, 0.98, 0.58))
	else:
		for _i in range(5):
			_spawn_pickup({"pos": pos + Vector2(0, -12), "kind": "gold", "amount": 20})
		for _j in range(3):
			_spawn_pickup({"pos": pos + Vector2(0, -12), "kind": "trichome", "amount": 2})
		RunState.notify("SECRET WALL RUNE: Found Hidden Gold & Trichomes!", Color(1.0, 0.88, 0.32))


func _find_safe_pickup_pos(pos: Vector2) -> Vector2:
	if level_data.is_empty():
		return pos
	var tiles: PackedInt32Array = level_data.get("tiles", PackedInt32Array())
	var w: int = int(level_data.get("width_tiles", 0))
	var h: int = int(level_data.get("height_tiles", 0))
	var ts: float = float(GameData.TILE_SIZE)
	if tiles.is_empty() or w <= 0 or h <= 0:
		return pos
	var tx: int = clampi(int(pos.x / ts), 1, w - 2)
	var ty: int = clampi(int(pos.y / ts), 1, h - 2)
	# Scan downward a few tiles to check if there is a spike directly underneath
	var on_spike: bool = false
	for dy in range(0, 4):
		var cy: int = mini(h - 1, ty + dy)
		var tv: int = tiles[cy * w + tx]
		if tv == BiomeGenerator.Tile.SPIKE:
			on_spike = true
			break
		if tv == BiomeGenerator.Tile.SOLID:
			break
	if not on_spike:
		return pos
	# Nudge horizontally to nearest non-spike solid-supported column
	for off in range(1, 6):
		for dir_x in [-1, 1]:
			var nx: int = clampi(tx + dir_x * off, 1, w - 2)
			var safe_col: bool = true
			for dy2 in range(0, 4):
				var cy2: int = mini(h - 1, ty + dy2)
				var tv2: int = tiles[cy2 * w + nx]
				if tv2 == BiomeGenerator.Tile.SPIKE:
					safe_col = false
					break
				if tv2 == BiomeGenerator.Tile.SOLID:
					break
			if safe_col and tiles[ty * w + nx] != BiomeGenerator.Tile.SOLID:
				return Vector2((float(nx) + 0.5) * ts, pos.y)
	return pos


func _spawn_pickup(cfg: Dictionary) -> void:
	var safe_cfg: Dictionary = cfg.duplicate(true)
	if safe_cfg.has("pos"):
		safe_cfg["pos"] = _find_safe_pickup_pos(safe_cfg["pos"])
	var pk: Node2D = PICKUP_SCENE.instantiate() as Node2D
	entities_root.add_child(pk)
	pk.setup(safe_cfg)


func teleport_to_next_shrine(from_shrine: Node2D) -> void:
	var shrines: Array[Node] = get_tree().get_nodes_in_group("teleporters")
	if shrines.size() <= 1:
		RunState.notify("Discover more Teleport Shrines to warp!", Color(0.55, 0.92, 1.0))
		return
	var idx: int = shrines.find(from_shrine)
	var target: Node2D = shrines[(idx + 1) % shrines.size()] as Node2D
	player.global_position = target.global_position + Vector2(0, -4)
	_cam_pos = player.global_position
	camera.global_position = player.global_position.round()
	RunState.notify("Warped to %s" % str(target.label_text), Color(0.45, 0.98, 1.0))


func open_scroll_modal(allowed_stats: Array = []) -> void:
	player.set_controls_locked(true)
	request_scroll_modal.emit(allowed_stats)


func open_shop_modal(tier: int) -> void:
	player.set_controls_locked(true)
	request_shop_modal.emit(tier)


func open_cultivator_modal() -> void:
	player.set_controls_locked(true)
	request_cultivator_modal.emit()


func open_mutations_modal() -> void:
	player.set_controls_locked(true)
	request_mutations_modal.emit()


func open_reforger_modal() -> void:
	player.set_controls_locked(true)
	request_reforger_modal.emit()


func open_skill_slot_modal(gear: Dictionary, pickup_node: Node) -> void:
	player.set_controls_locked(true)
	request_skill_slot_modal.emit(gear, pickup_node)


func close_modals() -> void:
	if player and RunState.hp > 0:
		player.set_controls_locked(false)


func _on_spike_body_entered(body: Node2D) -> void:
	if body == player and _spike_cd <= 0.0:
		_spike_cd = 0.65
		player.take_damage(16, Vector2(-float(player.facing) * 140.0, -210.0), null)


func _on_midboss_defeated(pos: Vector2) -> void:
	boss_bar_updated.emit("", 0, 0)
	on_enemy_killed(pos, 16, 150, true)
	spawn_chest_loot(pos, RunState.biome_index + 3, true)
	if MusicPlayer and MusicPlayer.has_method("play_track"):
		MusicPlayer.play_track("kingston_docks")
	RunState.notify("FUNGUS GNAT MATRIARCH SLAIN! Greenhouse Portal Opened!", Color(0.55, 1.0, 0.45))
	var portal: Node2D = INTERACTABLE_SCENE.instantiate() as Node2D
	entities_root.add_child(portal)
	portal.setup({"kind": "biome_exit", "pos": pos}, self)


func _on_boss_defeated(pos: Vector2) -> void:
	boss_bar_updated.emit("", 0, 0)
	on_enemy_killed(pos, 25, 250, true)
	RunState.notify("THE BLIGHT EXTERMINATOR VANQUISHED! Claim the Golden Harvest!", Color(1.0, 0.88, 0.28))
	var portal: Node2D = INTERACTABLE_SCENE.instantiate() as Node2D
	entities_root.add_child(portal)
	portal.setup({"kind": "victory_portal", "pos": pos}, self)


func _on_player_died() -> void:
	RunState.is_run_active = false
	Engine.time_scale = 1.0
	run_ended.emit(false)
