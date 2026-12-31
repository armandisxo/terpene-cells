class_name BiomeGenerator
extends RefCounted
## Dead Cells-style hybrid procedural level generator:
## 1) Builds a hand-guided biome room graph (main path + vertical shafts + side branches)
## 2) Fills each node with modular hand-crafted room templates
## 3) Carves aligned doorways, drop shafts, breakable doors, and teleport shrines
## 4) Populates enemies via a biome difficulty budget director + scrolls, chests, cursed chest, and shop.

const ROOM_W: int = 24
const ROOM_H: int = 14

enum Tile {
	EMPTY = 0,
	SOLID = 1,
	PLATFORM = 2,
	SPIKE = 3,
}

# Room templates (24x14) using chars:
# '#' solid, '-' one-way platform, '^' spike, '.' air, 'L' light/lantern anchor
const COMBAT_TEMPLATES: Array = [
	# Template 0: Twin-tiered courtyard
	[
		"########################",
		"#......................#",
		"#..L................L..#",
		"#......----------......#",
		"#......................#",
		"#..-----........-----..#",
		"#......................#",
		"#........------........#",
		"#......................#",
		"#....----......----....#",
		"#......................#",
		"#..........^^..........#",
		"########################",
		"########################",
	],
	# Template 1: Cascading terraced hall
	[
		"########################",
		"#......................#",
		"#.....L..........L.....#",
		"#..------......------..#",
		"#......................#",
		"#........------........#",
		"#......................#",
		"#..-----........-----..#",
		"#......................#",
		"#......----------......#",
		"#......................#",
		"#......................#",
		"########################",
		"########################",
	],
	# Template 2: Central pillar arena
	[
		"########################",
		"#......................#",
		"#...L..............L...#",
		"#..........##..........#",
		"#.....----.##.----.....#",
		"#..........##..........#",
		"#......................#",
		"#..-----........-----..#",
		"#......................#",
		"#........------........#",
		"#......................#",
		"#......^^......^^......#",
		"########################",
		"########################",
	],
	# Template 3: Split bridge vault
	[
		"########################",
		"#......................#",
		"#......L........L......#",
		"#....--------------....#",
		"#......................#",
		"#..----..........----..#",
		"#........------........#",
		"#......................#",
		"#....----......----....#",
		"#......................#",
		"#......................#",
		"#......................#",
		"########################",
		"########################",
	],
]

const SPECIAL_TEMPLATE: Array = [
	"########################",
	"#......................#",
	"#....L............L....#",
	"#......................#",
	"#......................#",
	"#......----------......#",
	"#......................#",
	"#..----..........----..#",
	"#......................#",
	"#......................#",
	"#......................#",
	"#......................#",
	"########################",
	"########################",
]

const BOSS_TEMPLATE: Array = [
	"########################",
	"#......................#",
	"#...L......L.......L...#",
	"#......................#",
	"#......................#",
	"#...-----......-----...#",
	"#......................#",
	"#.........----.........#",
	"#......................#",
	"#......................#",
	"#......................#",
	"#......................#",
	"########################",
	"########################",
]


static func generate_biome(biome_idx: int, seed_val: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val + biome_idx * 7919
	var biome: Dictionary = GameData.get_biome(biome_idx)
	var target_rooms: int = int(biome["room_count"])

	# 1. Build biome room graph on a 2D room grid
	var rooms: Dictionary = {} # Vector2i -> Dictionary
	var order: Array[Vector2i] = []
	var cur: Vector2i = Vector2i(0, 0)
	rooms[cur] = _make_room_node(cur, "start")
	order.append(cur)

	# Build a winding main spine mostly rightward with occasional verticality
	var spine_len: int = maxi(4, target_rooms - 2)
	for i in range(1, spine_len):
		var candidates: Array[Vector2i] = []
		var right: Vector2i = cur + Vector2i(1, 0)
		var down: Vector2i = cur + Vector2i(0, 1)
		var up: Vector2i = cur + Vector2i(0, -1)
		if not rooms.has(right):
			candidates.append(right)
			candidates.append(right) # Bias rightward flow
		if not rooms.has(down) and cur.y < 1:
			candidates.append(down)
		if not rooms.has(up) and cur.y > -1 and i > 1:
			candidates.append(up)
		if candidates.is_empty():
			# Fallback extend right from rightmost room
			var rightmost: Vector2i = order[0]
			for pos in order:
				if pos.x > rightmost.x:
					rightmost = pos
			cur = rightmost + Vector2i(1, 0)
		else:
			cur = candidates[rng.randi() % candidates.size()]
		var rtype: String = "combat"
		if i == spine_len - 1:
			if bool(biome.get("has_boss", false)):
				rtype = "boss"
			elif bool(biome.get("has_midboss", false)):
				rtype = "midboss"
			else:
				rtype = "exit"
		rooms[cur] = _make_room_node(cur, rtype)
		order.append(cur)

	# Add side branches (Treasure / Shop / Cursed / LDtk Secret Lore Vault)
	var side_roles: Array[String] = ["treasure", "shop", "cursed" if biome_idx >= 1 else "scroll_shrine", "ldtk_secret"]
	for role in side_roles:
		if order.size() >= target_rooms + 3:
			break
		var placed: bool = false
		for _attempt in range(16):
			var anchor: Vector2i = order[rng.randi_range(0, maxi(0, order.size() - 2))]
			var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]
			var d: Vector2i = dirs[rng.randi() % dirs.size()]
			var np: Vector2i = anchor + d
			if not rooms.has(np) and np.x >= 0 and abs(np.y) <= 2:
				rooms[np] = _make_room_node(np, role)
				order.append(np)
				placed = true
				break
		if not placed:
			var fallback: Vector2i = order[order.size() - 1] + Vector2i(0, -1)
			if not rooms.has(fallback):
				rooms[fallback] = _make_room_node(fallback, role)
				order.append(fallback)

	# Load hand-crafted LDtk secret/lore rooms from res://data/secret_rooms.ldtk
	var ldtk_rooms: Array = LDtkLoader.load_secret_rooms("res://data/secret_rooms.ldtk")
	var ldtk_secret: Dictionary = LDtkLoader.pick_secret_room_for_biome(str(biome["id"]), ldtk_rooms)

	# Compute bounds in room coordinates
	var min_rx: int = 999
	var max_rx: int = -999
	var min_ry: int = 999
	var max_ry: int = -999
	for pos in rooms.keys():
		min_rx = mini(min_rx, pos.x)
		max_rx = maxi(max_rx, pos.x)
		min_ry = mini(min_ry, pos.y)
		max_ry = maxi(max_ry, pos.y)

	var grid_rooms_w: int = max_rx - min_rx + 1
	var grid_rooms_h: int = max_ry - min_ry + 1
	var width_tiles: int = grid_rooms_w * ROOM_W
	var height_tiles: int = grid_rooms_h * ROOM_H

	# Fill world tile grid with SOLID rock by default
	var tiles: PackedInt32Array = PackedInt32Array()
	tiles.resize(width_tiles * height_tiles)
	tiles.fill(Tile.SOLID)

	var lights: Array[Vector2] = []
	var enemy_spawns: Array[Dictionary] = []
	var interactables: Array[Dictionary] = []
	var doors: Array[Vector2] = []
	var boss_spawn: Vector2 = Vector2.ZERO
	var midboss_spawn: Vector2 = Vector2.ZERO
	var player_spawn: Vector2 = Vector2.ZERO

	# 2. Stamp templates (including real LDtk secret room IntGrid!) into tile grid
	for pos in rooms.keys():
		var node: Dictionary = rooms[pos]
		var rx: int = pos.x - min_rx
		var ry: int = pos.y - min_ry
		var ox: int = rx * ROOM_W
		var oy: int = ry * ROOM_H
		node["tile_origin"] = Vector2i(ox, oy)
		node["world_rect"] = Rect2(
			float(ox * GameData.TILE_SIZE),
			float(oy * GameData.TILE_SIZE),
			float(ROOM_W * GameData.TILE_SIZE),
			float(ROOM_H * GameData.TILE_SIZE)
		)

		var rtype: String = str(node["type"])
		if rtype == "ldtk_secret" and not ldtk_secret.is_empty():
			var ltiles: PackedInt32Array = ldtk_secret["tiles"]
			for ty in range(ROOM_H):
				for tx in range(ROOM_W):
					var idx_l: int = ty * ROOM_W + tx
					var val_l: int = ltiles[idx_l] if idx_l < ltiles.size() else Tile.EMPTY
					tiles[(oy + ty) * width_tiles + (ox + tx)] = val_l
			for ent in ldtk_secret.get("entities", []):
				var epos: Vector2 = Vector2(float(ox * GameData.TILE_SIZE), float(oy * GameData.TILE_SIZE)) + ent.get("pos", Vector2.ZERO)
				var eid_ent: String = str(ent.get("id", ""))
				match eid_ent:
					"Lantern":
						lights.append(epos)
					"SecretChest":
						interactables.append({"kind": "chest", "pos": epos, "tier": biome_idx + 3, "room": pos})
					"ScrollPedestal":
						interactables.append({"kind": "scroll", "pos": epos, "room": pos})
					"LoreTablet":
						interactables.append({"kind": "lore_tablet", "pos": epos, "label": str(ent.get("lore_text", ldtk_secret.get("lore_text", ""))), "room": pos})
			continue

		var tmpl: Array
		if rtype == "boss" or rtype == "midboss":
			tmpl = BOSS_TEMPLATE
		elif rtype == "combat":
			tmpl = COMBAT_TEMPLATES[rng.randi() % COMBAT_TEMPLATES.size()]
		else:
			tmpl = SPECIAL_TEMPLATE

		for ty in range(ROOM_H):
			var row_str: String = str(tmpl[ty])
			for tx in range(ROOM_W):
				var ch: String = row_str.substr(tx, 1)
				var gx: int = ox + tx
				var gy: int = oy + ty
				var tval: int = Tile.EMPTY
				match ch:
					"#":
						tval = Tile.SOLID
					"-":
						tval = Tile.PLATFORM
					"^":
						tval = Tile.SPIKE
					"L":
						tval = Tile.EMPTY
						lights.append(_tile_center(gx, gy))
					_:
						tval = Tile.EMPTY
				tiles[gy * width_tiles + gx] = tval

	# 3. Carve doorways between adjacent rooms + breakable doors on horizontal links
	for pos in rooms.keys():
		var node: Dictionary = rooms[pos]
		var o: Vector2i = node["tile_origin"]
		var ox: int = o.x
		var oy: int = o.y

		# Right neighbor
		if rooms.has(pos + Vector2i(1, 0)):
			node["exits"].append("right")
			for dy in range(ROOM_H - 5, ROOM_H - 2):
				_set_tile(tiles, width_tiles, ox + ROOM_W - 1, oy + dy, Tile.EMPTY)
				_set_tile(tiles, width_tiles, ox + ROOM_W, oy + dy, Tile.EMPTY)
				# Ensure solid floor under doorway
			_set_tile(tiles, width_tiles, ox + ROOM_W - 1, oy + ROOM_H - 2, Tile.SOLID)
			_set_tile(tiles, width_tiles, ox + ROOM_W, oy + ROOM_H - 2, Tile.SOLID)
			var right_type: String = str(rooms[pos + Vector2i(1, 0)]["type"])
			if str(node["type"]) != "boss" and right_type != "boss":
				doors.append(Vector2(float((ox + ROOM_W) * GameData.TILE_SIZE), float((oy + ROOM_H - 2) * GameData.TILE_SIZE)))

		# Left neighbor
		if rooms.has(pos + Vector2i(-1, 0)):
			node["exits"].append("left")

		# Bottom neighbor (carve vertical drop shaft with stepping platforms — never cut a hole in a Boss arena floor!)
		if rooms.has(pos + Vector2i(0, 1)) and str(node["type"]) != "boss" and str(node["type"]) != "midboss":
			node["exits"].append("down")
			var shaft_x: int = ox + int(ROOM_W / 2) - 2
			for dx in range(4):
				for dy in range(ROOM_H - 2, ROOM_H + 2):
					_set_tile(tiles, width_tiles, shaft_x + dx, oy + dy, Tile.EMPTY)
				# Clear any spikes beneath shaft
				_set_tile(tiles, width_tiles, shaft_x + dx, oy + ROOM_H + 11, Tile.EMPTY)
			# Stepping platforms so player can jump back up easily
			for dx in range(4):
				_set_tile(tiles, width_tiles, shaft_x + dx, oy + ROOM_H - 2, Tile.PLATFORM)
				_set_tile(tiles, width_tiles, shaft_x + dx, oy + ROOM_H + 2, Tile.PLATFORM)
				_set_tile(tiles, width_tiles, shaft_x + dx, oy + ROOM_H + 6, Tile.PLATFORM)
				_set_tile(tiles, width_tiles, shaft_x + dx, oy + ROOM_H + 9, Tile.PLATFORM)

		if rooms.has(pos + Vector2i(0, -1)):
			var above_type: String = str(rooms[pos + Vector2i(0, -1)]["type"])
			if above_type != "boss" and above_type != "midboss":
				node["exits"].append("up")

	# 4. Place spawns, scrolls, chests, cursed chest, shop, teleport shrines, and exit/boss
	var combat_rooms: Array[Dictionary] = []
	var shrine_count: int = 0
	for pos in order:
		var node: Dictionary = rooms[pos]
		var o: Vector2i = node["tile_origin"]
		var rtype: String = str(node["type"])
		var floor_y: int = o.y + ROOM_H - 2
		var cx: int = o.x + int(ROOM_W / 2)

		match rtype:
			"start":
				player_spawn = Vector2(float((o.x + 5) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE))
				interactables.append({
					"kind": "teleporter",
					"pos": Vector2(float((o.x + 11) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"label": "Start Shrine",
					"room": pos,
				})
				shrine_count += 1
				# Starting biome 1 gives a welcome scroll right near the start!
				if biome_idx == 0:
					interactables.append({
						"kind": "scroll",
						"pos": Vector2(float((o.x + 17) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
						"room": pos,
					})
			"combat":
				combat_rooms.append(node)
				if shrine_count < 3 and combat_rooms.size() % 2 == 0:
					interactables.append({
						"kind": "teleporter",
						"pos": Vector2(float((o.x + 4) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
						"label": "Biome Shrine %d" % shrine_count,
						"room": pos,
					})
					shrine_count += 1
			"treasure":
				interactables.append({
					"kind": "chest",
					"pos": Vector2(float(cx * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"tier": biome_idx + 2,
					"room": pos,
				})
			"scroll_shrine":
				interactables.append({
					"kind": "scroll",
					"pos": Vector2(float(cx * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"room": pos,
				})
			"cursed":
				interactables.append({
					"kind": "cursed_chest",
					"pos": Vector2(float(cx * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"tier": biome_idx + 3,
					"room": pos,
				})
			"shop":
				interactables.append({
					"kind": "shop",
					"pos": Vector2(float(cx * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"tier": biome_idx + 2,
					"room": pos,
				})
				interactables.append({
					"kind": "teleporter",
					"pos": Vector2(float((o.x + 5) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"label": "Apothecary Shrine",
					"room": pos,
				})
			"exit":
				interactables.append({
					"kind": "biome_exit",
					"pos": Vector2(float((o.x + ROOM_W - 6) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"room": pos,
				})
				interactables.append({
					"kind": "teleporter",
					"pos": Vector2(float((o.x + 5) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE)),
					"label": "Exit Shrine",
					"room": pos,
				})
			"boss":
				boss_spawn = Vector2(float((o.x + ROOM_W - 6) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE))
			"midboss":
				midboss_spawn = Vector2(float((o.x + ROOM_W - 6) * GameData.TILE_SIZE), float(floor_y * GameData.TILE_SIZE))

	# Guarantee 1 Dual-Stat Landrace Scroll + 2 floor-snapped Secret Wall Runes in combat rooms!
	if not combat_rooms.is_empty():
		var sroom: Dictionary = combat_rooms[rng.randi() % combat_rooms.size()]
		var so: Vector2i = sroom["tile_origin"]
		interactables.append({
			"kind": "dual_scroll",
			"pos": Vector2(float((so.x + int(ROOM_W / 2)) * GameData.TILE_SIZE), float((so.y + ROOM_H - 2) * GameData.TILE_SIZE)),
			"room": sroom["grid_pos"],
		})
		for r_idx in range(mini(2, combat_rooms.size())):
			var wroom: Dictionary = combat_rooms[(r_idx + 1) % combat_rooms.size()]
			var wo: Vector2i = wroom["tile_origin"]
			# Place flush on solid floor near an interior wall edge (never floating in empty space!)
			var rune_tx: int = wo.x + (2 if r_idx % 2 == 0 else ROOM_W - 3)
			var rune_ty: int = wo.y + ROOM_H - 2
			# Avoid spikes at rune tile
			if _get_tile(tiles, width_tiles, height_tiles, rune_tx, rune_ty - 1) == Tile.SPIKE:
				rune_tx = wo.x + int(ROOM_W / 2)
			interactables.append({
				"kind": "wall_rune",
				"pos": Vector2(float(rune_tx * GameData.TILE_SIZE), float(rune_ty * GameData.TILE_SIZE)),
				"room": wroom["grid_pos"],
			})

	# 5. Budget-based AI Director Enemy Spawner (Dead Cells style + Boss Cell Elites!)
	var bc_cfg: Dictionary = RunState.get_bc_config() if RunState and RunState.has_method("get_bc_config") else {"elite_count": 1, "enemy_hp_mult": 1.0}
	var budget: int = int(biome["enemy_budget"]) + int(RunState.active_boss_cells) * 5
	var enemy_pool: Array = biome["enemies"]
	var safety: int = 0
	var hp_mult: float = float(bc_cfg.get("enemy_hp_mult", 1.0))
	while budget > 0 and not combat_rooms.is_empty() and safety < 85:
		safety += 1
		var croom: Dictionary = combat_rooms[rng.randi() % combat_rooms.size()]
		var eid: String = str(enemy_pool[rng.randi() % enemy_pool.size()])
		var edef: Dictionary = GameData.ENEMIES[eid]
		var cost: int = int(edef["cost"])
		if cost > budget and safety < 60:
			continue
		var co: Vector2i = croom["tile_origin"]
		var spawn_pos: Vector2 = _find_valid_enemy_spot(tiles, width_tiles, co, str(edef["behavior"]) == "flying", rng)
		if spawn_pos != Vector2.ZERO:
			enemy_spawns.append({
				"id": eid,
				"pos": spawn_pos,
				"difficulty": float(biome["difficulty"]) * hp_mult,
				"elite": false,
			})
			budget -= cost

	# Promote 1-3 enemies per biome into Dead Cells Elites with unique aura abilities!
	var want_elites: int = mini(int(bc_cfg.get("elite_count", 1)), enemy_spawns.size())
	var elite_skills: Array = ["laser_cage", "orbit_crystals", "phase_blink"]
	for ei in range(want_elites):
		var pick_e: int = rng.randi() % enemy_spawns.size()
		enemy_spawns[pick_e]["elite"] = true
		enemy_spawns[pick_e]["elite_skill"] = str(elite_skills[(pick_e + ei) % elite_skills.size()])

	return {
		"biome": biome,
		"biome_index": biome_idx,
		"is_greenhouse": false,
		"width_tiles": width_tiles,
		"height_tiles": height_tiles,
		"tiles": tiles,
		"rooms": rooms,
		"room_order": order,
		"min_room": Vector2i(min_rx, min_ry),
		"player_spawn": player_spawn,
		"lights": lights,
		"enemy_spawns": enemy_spawns,
		"interactables": interactables,
		"doors": doors,
		"boss_spawn": boss_spawn,
		"midboss_spawn": midboss_spawn,
	}


static func generate_greenhouse(next_biome_idx: int) -> Dictionary:
	## Authentic Dead Cells Passage ("The Global Greenhouse"):
	## Timed Vault Door, Flawless Streak Door, Elixir Fountain, Master Cultivator (Collector),
	## Terpene Alchemist (Guillain Mutations), Resin Reforger (Minor Forge), and Next Biome Gate.
	var width_tiles: int = 48
	var height_tiles: int = 14
	var tiles: PackedInt32Array = PackedInt32Array()
	tiles.resize(width_tiles * height_tiles)
	tiles.fill(Tile.EMPTY)

	for x in range(width_tiles):
		_set_tile(tiles, width_tiles, x, 0, Tile.SOLID)
		_set_tile(tiles, width_tiles, x, 1, Tile.SOLID)
		_set_tile(tiles, width_tiles, x, height_tiles - 2, Tile.SOLID)
		_set_tile(tiles, width_tiles, x, height_tiles - 1, Tile.SOLID)
	for y in range(height_tiles):
		_set_tile(tiles, width_tiles, 0, y, Tile.SOLID)
		_set_tile(tiles, width_tiles, width_tiles - 1, y, Tile.SOLID)
	# Overhead botanical catwalk
	for x in range(8, 40):
		_set_tile(tiles, width_tiles, x, 7, Tile.PLATFORM)

	var floor_y: float = float((height_tiles - 2) * GameData.TILE_SIZE)
	var prev_idx: int = maxi(0, next_biome_idx - 1)
	var lights: Array[Vector2] = [
		_tile_center(8, 4),
		_tile_center(16, 4),
		_tile_center(24, 4),
		_tile_center(32, 4),
		_tile_center(40, 4),
	]
	var interactables: Array[Dictionary] = [
		{
			"kind": "timed_door",
			"pos": Vector2(float(9 * GameData.TILE_SIZE), floor_y),
			"tier": next_biome_idx + 2,
			"next_biome": prev_idx,
			"room": Vector2i.ZERO,
		},
		{
			"kind": "streak_door",
			"pos": Vector2(float(15 * GameData.TILE_SIZE), floor_y),
			"tier": next_biome_idx + 2,
			"next_biome": prev_idx,
			"room": Vector2i.ZERO,
		},
		{
			"kind": "fountain",
			"pos": Vector2(float(21 * GameData.TILE_SIZE), floor_y),
			"room": Vector2i.ZERO,
		},
		{
			"kind": "cultivator",
			"pos": Vector2(float(27 * GameData.TILE_SIZE), floor_y),
			"room": Vector2i.ZERO,
		},
		{
			"kind": "alchemist",
			"pos": Vector2(float(33 * GameData.TILE_SIZE), floor_y),
			"room": Vector2i.ZERO,
		},
		{
			"kind": "reforger",
			"pos": Vector2(float(39 * GameData.TILE_SIZE), floor_y),
			"room": Vector2i.ZERO,
		},
		{
			"kind": "next_biome_gate",
			"pos": Vector2(float(44 * GameData.TILE_SIZE), floor_y),
			"next_biome": next_biome_idx,
			"room": Vector2i.ZERO,
		},
	]
	var rooms: Dictionary = {
		Vector2i.ZERO: {
			"grid_pos": Vector2i.ZERO,
			"type": "greenhouse",
			"exits": [],
			"discovered": true,
			"tile_origin": Vector2i.ZERO,
			"world_rect": Rect2(0, 0, float(width_tiles * GameData.TILE_SIZE), float(height_tiles * GameData.TILE_SIZE)),
		}
	}

	var biome_palette: Dictionary = {
		"id": "greenhouse",
		"name": "The Global Greenhouse",
		"region": "Safe Passage",
		"subtitle": "Timed & Streak Vaults • Mutations • Resin Reforger • Cultivator",
		"sky_top": Color(0.05, 0.14, 0.11),
		"sky_bottom": Color(0.12, 0.25, 0.18),
		"far_mountain": Color(0.08, 0.19, 0.14),
		"mid_silhouette": Color(0.10, 0.23, 0.15),
		"tile_fill": Color(0.18, 0.22, 0.20),
		"tile_top": Color(0.36, 0.88, 0.52),
		"tile_accent": Color(0.95, 0.78, 0.30),
		"platform_color": Color(0.52, 0.38, 0.24),
		"glow_color": Color(0.45, 1.0, 0.62),
		"ambient_particle": Color(0.65, 1.0, 0.72, 0.7),
		"silhouette_style": "redwoods",
	}

	return {
		"biome": biome_palette,
		"biome_index": next_biome_idx,
		"is_greenhouse": true,
		"width_tiles": width_tiles,
		"height_tiles": height_tiles,
		"tiles": tiles,
		"rooms": rooms,
		"room_order": [Vector2i.ZERO],
		"min_room": Vector2i.ZERO,
		"player_spawn": Vector2(float(3 * GameData.TILE_SIZE), floor_y),
		"lights": lights,
		"enemy_spawns": [],
		"interactables": interactables,
		"doors": [],
		"boss_spawn": Vector2.ZERO,
		"midboss_spawn": Vector2.ZERO,
	}


static func _make_room_node(pos: Vector2i, rtype: String) -> Dictionary:
	return {
		"grid_pos": pos,
		"type": rtype,
		"exits": [],
		"discovered": rtype == "start",
	}


static func _set_tile(tiles: PackedInt32Array, width_tiles: int, x: int, y: int, val: int) -> void:
	if x < 0 or y < 0 or x >= width_tiles:
		return
	var idx: int = y * width_tiles + x
	if idx >= 0 and idx < tiles.size():
		tiles[idx] = val


static func _get_tile(tiles: PackedInt32Array, width_tiles: int, height_tiles: int, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width_tiles or y >= height_tiles:
		return Tile.SOLID
	var idx: int = y * width_tiles + x
	if idx >= 0 and idx < tiles.size():
		return tiles[idx]
	return Tile.EMPTY


static func _tile_center(gx: int, gy: int) -> Vector2:
	return Vector2((float(gx) + 0.5) * float(GameData.TILE_SIZE), (float(gy) + 0.5) * float(GameData.TILE_SIZE))


static func _find_valid_enemy_spot(tiles: PackedInt32Array, width_tiles: int, origin: Vector2i, is_flying: bool, rng: RandomNumberGenerator) -> Vector2:
	for _i in range(25):
		var tx: int = origin.x + rng.randi_range(3, ROOM_W - 4)
		var ty: int = origin.y + rng.randi_range(3, ROOM_H - 3)
		var cur: int = tiles[ty * width_tiles + tx]
		if cur != Tile.EMPTY:
			continue
		if is_flying:
			if ty <= origin.y + ROOM_H - 5:
				return Vector2((float(tx) + 0.5) * float(GameData.TILE_SIZE), (float(ty) + 0.5) * float(GameData.TILE_SIZE))
		else:
			var below: int = tiles[(ty + 1) * width_tiles + tx]
			var above: int = tiles[(ty - 1) * width_tiles + tx]
			if (below == Tile.SOLID or below == Tile.PLATFORM) and above == Tile.EMPTY:
				return Vector2((float(tx) + 0.5) * float(GameData.TILE_SIZE), float((ty + 1) * GameData.TILE_SIZE))
	return Vector2.ZERO
