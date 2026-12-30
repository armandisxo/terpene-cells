extends Node2D
## Renders procedural biome tiles with mossy/LED top borders, lantern glows,
## regional world-tour silhouettes, ambient terpene dust, and merged physics colliders.

const SRC_TOP: Rect2 = Rect2(0, 0, 32, 32)
const SRC_WALL: Rect2 = Rect2(32, 0, 32, 32)
const SRC_PLATFORM: Rect2 = Rect2(64, 0, 32, 32)
const SRC_SPIKE: Rect2 = Rect2(96, 0, 32, 32)

var level_data: Dictionary = {}
var _solid_body: StaticBody2D
var _platform_body: StaticBody2D
var _spike_area: Area2D
var _glow_tex: ImageTexture
var _tileset_tex: CanvasTexture = null
var _time: float = 0.0
var _spores: Array[Dictionary] = []
var _decor_leaves: Array[Vector2] = []


func _ready() -> void:
	_glow_tex = SpriteFactory.make_radial_glow_texture(64)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func build_level(data: Dictionary) -> void:
	level_data = data
	_clear_colliders()
	_decor_leaves.clear()
	_spores.clear()

	var bid: String = str(data["biome"].get("id", "hindu_kush"))
	if bid == "greenhouse":
		bid = "emerald_triangle"
	_tileset_tex = SpriteFactory.make_lit_canvas_texture(
		"res://assets/tiles/tiles_%s.png" % bid,
		"res://assets/tiles/tiles_%s_n.png" % bid
	)

	_solid_body = StaticBody2D.new()
	_solid_body.collision_layer = 1
	_solid_body.collision_mask = 0
	add_child(_solid_body)

	_platform_body = StaticBody2D.new()
	_platform_body.collision_layer = 8 # Layer 4 = one-way platforms
	_platform_body.collision_mask = 0
	add_child(_platform_body)

	_spike_area = Area2D.new()
	_spike_area.collision_layer = 0
	_spike_area.collision_mask = 2 # Player
	_spike_area.add_to_group("hazards")
	add_child(_spike_area)

	var w: int = int(data["width_tiles"])
	var h: int = int(data["height_tiles"])
	var tiles: PackedInt32Array = data["tiles"]
	var ts: float = float(GameData.TILE_SIZE)

	# Build horizontally merged collision strips for silky-smooth physics
	for y in range(h):
		var x: int = 0
		while x < w:
			var t: int = tiles[y * w + x]
			if t == BiomeGenerator.Tile.SOLID or t == BiomeGenerator.Tile.PLATFORM:
				var run_start: int = x
				while x < w and tiles[y * w + x] == t:
					x += 1
				var run_len: int = x - run_start
				var cs: CollisionShape2D = CollisionShape2D.new()
				var rect: RectangleShape2D = RectangleShape2D.new()
				if t == BiomeGenerator.Tile.SOLID:
					rect.size = Vector2(float(run_len) * ts, ts)
					cs.shape = rect
					cs.position = Vector2((float(run_start) + float(run_len) * 0.5) * ts, (float(y) + 0.5) * ts)
					_solid_body.add_child(cs)
				else:
					rect.size = Vector2(float(run_len) * ts, 4.0)
					cs.shape = rect
					cs.one_way_collision = true
					cs.one_way_collision_margin = 4.0
					cs.position = Vector2((float(run_start) + float(run_len) * 0.5) * ts, float(y) * ts + 2.0)
					_platform_body.add_child(cs)
			elif t == BiomeGenerator.Tile.SPIKE:
				var scs: CollisionShape2D = CollisionShape2D.new()
				var srect: RectangleShape2D = RectangleShape2D.new()
				srect.size = Vector2(ts - 4.0, ts * 0.5)
				scs.shape = srect
				scs.position = Vector2((float(x) + 0.5) * ts, (float(y) + 0.75) * ts)
				_spike_area.add_child(scs)
				x += 1
			else:
				# Decorative cannabis botanical sprigs on exposed solid floors
				if y + 1 < h and tiles[(y + 1) * w + x] == BiomeGenerator.Tile.SOLID and ((x * 37 + y * 17) % 11 == 0):
					_decor_leaves.append(Vector2((float(x) + 0.5) * ts, float(y + 1) * ts))
				x += 1

	# Spawn real Godot PointLight2D lamps so every character's tangent-space normal map catches 2D dynamic lighting!
	var biome: Dictionary = data["biome"]
	var glow_col: Color = biome["glow_color"]
	for lp in data["lights"]:
		var pl: PointLight2D = PointLight2D.new()
		pl.texture = _glow_tex
		pl.color = glow_col
		pl.energy = 0.72
		pl.texture_scale = 2.4
		pl.height = 28.0
		pl.position = lp
		add_child(pl)

	# Spawn ambient floating pollen/terpene embers
	var world_w: float = float(w) * ts
	var world_h: float = float(h) * ts
	for _i in range(75):
		_spores.append({
			"pos": Vector2(randf_range(0.0, world_w), randf_range(0.0, world_h)),
			"vel": Vector2(randf_range(-10.0, 10.0), randf_range(-14.0, -4.0)),
			"size": randf_range(1.0, 2.3),
			"phase": randf_range(0.0, TAU),
		})

	queue_redraw()


func get_spike_area() -> Area2D:
	return _spike_area


func _clear_colliders() -> void:
	for child in get_children():
		child.queue_free()


func _process(delta: float) -> void:
	_time += delta
	if level_data.is_empty():
		return
	var max_w: float = float(int(level_data["width_tiles"]) * GameData.TILE_SIZE)
	var max_h: float = float(int(level_data["height_tiles"]) * GameData.TILE_SIZE)
	for sp in _spores:
		var p: Vector2 = sp["pos"]
		var v: Vector2 = sp["vel"]
		p += v * delta
		p.x += sin(_time * 1.8 + float(sp["phase"])) * 6.0 * delta
		if p.y < 0.0:
			p.y = max_h
		if p.x < 0.0:
			p.x = max_w
		elif p.x > max_w:
			p.x = 0.0
		sp["pos"] = p
	queue_redraw()


func _draw() -> void:
	if level_data.is_empty():
		return
	var biome: Dictionary = level_data["biome"]
	var w: int = int(level_data["width_tiles"])
	var h: int = int(level_data["height_tiles"])
	var tiles: PackedInt32Array = level_data["tiles"]
	var ts: float = float(GameData.TILE_SIZE)
	var world_w: float = float(w) * ts
	var world_h: float = float(h) * ts

	var sky_top: Color = biome["sky_top"]
	var sky_bot: Color = biome["sky_bottom"]
	var far_col: Color = biome["far_mountain"]
	var mid_col: Color = biome["mid_silhouette"]
	var tile_fill: Color = biome["tile_fill"]
	var tile_top: Color = biome["tile_top"]
	var tile_acc: Color = biome["tile_accent"]
	var plat_col: Color = biome["platform_color"]
	var glow_col: Color = biome["glow_color"]
	var style: String = str(biome.get("silhouette_style", "mountains"))

	# 1. Backdrop sky gradient across world bounds
	draw_rect(Rect2(-320, -200, world_w + 640, world_h + 400), sky_top)
	var bands: int = 8
	for b in range(bands):
		var frac: float = float(b) / float(bands)
		var col: Color = sky_top.lerp(sky_bot, frac)
		draw_rect(Rect2(-200, frac * world_h, world_w + 400, world_h / float(bands) + 2.0), col)

	# 2. World-themed background architectural / botanical silhouettes inside rooms
	for rnode in level_data["rooms"].values():
		var rect: Rect2 = rnode["world_rect"]
		_draw_room_backdrop(rect, far_col, mid_col, glow_col, style)

	# 3. Lantern / Grow-Lamp 2D radial lights
	for lp in level_data["lights"]:
		var flicker: float = 1.0 + sin(_time * 6.5 + lp.x * 0.1) * 0.08
		var r: float = 54.0 * flicker
		draw_texture_rect(
			_glow_tex,
			Rect2(lp - Vector2(r, r), Vector2(r * 2.0, r * 2.0)),
			false,
			Color(glow_col.r, glow_col.g, glow_col.b, 0.24)
		)
		# Lamp fixture
		draw_line(Vector2(lp.x, lp.y - 16.0), lp, Color(0.16, 0.16, 0.18), 1.5)
		draw_circle(lp, 3.2, glow_col)
		draw_circle(lp, 1.6, Color.WHITE)

	# 4. Decorative swaying cannabis flora
	for dl in _decor_leaves:
		var sway: float = sin(_time * 2.4 + dl.x * 0.07) * 1.4
		SpriteFactory.draw_cannabis_leaf(self, dl + Vector2(sway, -5.0), 6.0, tile_top.darkened(0.15), Color(0.05, 0.09, 0.06, 0.7))

	# 5. Normal-mapped Dead Cells pixel-art biome tiles (masonry, mossy/LED tops, bridge planks, spikes)
	for y in range(h):
		for x in range(w):
			var t: int = tiles[y * w + x]
			if t == BiomeGenerator.Tile.EMPTY:
				continue
			var pos: Vector2 = Vector2(float(x) * ts, float(y) * ts)
			if t == BiomeGenerator.Tile.SOLID:
				var top_open: bool = y > 0 and tiles[(y - 1) * w + x] != BiomeGenerator.Tile.SOLID
				var bot_open: bool = y + 1 < h and tiles[(y + 1) * w + x] != BiomeGenerator.Tile.SOLID
				var left_open: bool = x > 0 and tiles[y * w + (x - 1)] != BiomeGenerator.Tile.SOLID
				var right_open: bool = x + 1 < w and tiles[y * w + (x + 1)] != BiomeGenerator.Tile.SOLID
				var exposed: bool = top_open or bot_open or left_open or right_open
				var tint: Color = Color.WHITE if exposed else Color(0.54, 0.54, 0.60, 1.0)

				if _tileset_tex:
					draw_texture_rect_region(_tileset_tex, Rect2(pos, Vector2(ts, ts)), SRC_WALL, tint)
					if top_open:
						# Surface crust + overhanging moss/ferns/LED seamlessly hugging top edge
						draw_texture_rect_region(_tileset_tex, Rect2(pos.x, pos.y - 6.0, ts, ts + 6.0), SRC_TOP, Color.WHITE)
				else:
					draw_rect(Rect2(pos, Vector2(ts, ts)), tile_fill.darkened(0.0 if exposed else 0.32))
					if top_open:
						draw_rect(Rect2(pos, Vector2(ts, 3.0)), tile_top)

				if bot_open:
					draw_rect(Rect2(pos + Vector2(0, ts - 1.5), Vector2(ts, 1.5)), Color(0.05, 0.05, 0.08, 0.7))
				if left_open:
					draw_rect(Rect2(pos, Vector2(1.5, ts)), tile_acc.darkened(0.35))
				if right_open:
					draw_rect(Rect2(pos + Vector2(ts - 1.5, 0), Vector2(1.5, ts)), tile_acc.darkened(0.35))
			elif t == BiomeGenerator.Tile.PLATFORM:
				if _tileset_tex:
					draw_texture_rect_region(_tileset_tex, Rect2(pos.x, pos.y, ts, ts), SRC_PLATFORM, Color.WHITE)
				else:
					draw_rect(Rect2(pos, Vector2(ts, 4.0)), plat_col)
			elif t == BiomeGenerator.Tile.SPIKE:
				if _tileset_tex:
					draw_texture_rect_region(_tileset_tex, Rect2(pos.x, pos.y, ts, ts), SRC_SPIKE, Color.WHITE)
				else:
					draw_rect(Rect2(pos + Vector2(0, ts * 0.5), Vector2(ts, ts * 0.5)), Color(0.75, 0.22, 0.34))

	# 6. Ambient floating terpene pollen / spores
	var spore_col: Color = biome["ambient_particle"]
	for sp in _spores:
		var p: Vector2 = sp["pos"]
		var a: float = spore_col.a * (0.55 + 0.45 * sin(_time * 3.0 + float(sp["phase"])))
		draw_circle(p, float(sp["size"]), Color(spore_col.r, spore_col.g, spore_col.b, a))


func _draw_room_backdrop(rect: Rect2, far_col: Color, mid_col: Color, glow_col: Color, style: String) -> void:
	var base_y: float = rect.position.y + rect.size.y - 32.0
	var cam: Camera2D = get_viewport().get_camera_2d()
	var par_far: float = clampf((cam.global_position.x - rect.position.x) * 0.08, -24.0, 24.0) if cam else 0.0
	var par_mid: float = clampf((cam.global_position.x - rect.position.x) * 0.04, -14.0, 14.0) if cam else 0.0

	if bool(level_data.get("is_greenhouse", false)):
		# Victorian Global Greenhouse arched glass ribs & warm amber dome glow
		var rib_col: Color = Color(0.14, 0.28, 0.22, 0.45)
		var x_cur: float = rect.position.x + 28.0 + par_mid
		while x_cur < rect.position.x + rect.size.x - 24.0:
			draw_line(Vector2(x_cur, rect.position.y + 18.0), Vector2(x_cur, base_y), rib_col, 3.0)
			draw_arc(Vector2(x_cur + 36.0, rect.position.y + 52.0), 36.0, PI, TAU, 12, Color(0.28, 0.56, 0.42, 0.35), 2.0)
			x_cur += 72.0
		return

	if style == "mountains":
		# Hindu Kush layered snow-capped mountain peaks & ancient stupa ridge
		var p1: PackedVector2Array = PackedVector2Array([
			Vector2(rect.position.x + 16 + par_far, base_y),
			Vector2(rect.position.x + 110 + par_far, rect.position.y + 44),
			Vector2(rect.position.x + 210 + par_far, base_y),
		])
		var snow1: PackedVector2Array = PackedVector2Array([
			Vector2(rect.position.x + 92 + par_far, rect.position.y + 70),
			Vector2(rect.position.x + 110 + par_far, rect.position.y + 44),
			Vector2(rect.position.x + 128 + par_far, rect.position.y + 70),
		])
		var p2: PackedVector2Array = PackedVector2Array([
			Vector2(rect.position.x + 150 + par_mid, base_y),
			Vector2(rect.position.x + 275 + par_mid, rect.position.y + 34),
			Vector2(rect.position.x + rect.size.x - 16 + par_mid, base_y),
		])
		var snow2: PackedVector2Array = PackedVector2Array([
			Vector2(rect.position.x + 254 + par_mid, rect.position.y + 62),
			Vector2(rect.position.x + 275 + par_mid, rect.position.y + 34),
			Vector2(rect.position.x + 296 + par_mid, rect.position.y + 62),
		])
		draw_colored_polygon(p1, far_col)
		draw_colored_polygon(snow1, Color(0.82, 0.88, 0.96, 0.16))
		draw_colored_polygon(p2, mid_col)
		draw_colored_polygon(snow2, Color(0.95, 0.90, 0.78, 0.18))
	elif style == "palms":
		# Kingston moonlit harbor, swaying palms & warm lighthouse beam
		draw_circle(Vector2(rect.position.x + 180 + par_far, rect.position.y + 48), 20.0, Color(0.84, 0.94, 1.0, 0.12))
		draw_rect(Rect2(rect.position.x + 16, base_y - 26, rect.size.x - 32, 26), far_col)
		draw_line(Vector2(rect.position.x + 16, base_y - 26), Vector2(rect.position.x + rect.size.x - 16, base_y - 26), Color(glow_col.r, glow_col.g, glow_col.b, 0.16), 2.0)
		for px_off in [70.0, 290.0]:
			var bx: float = rect.position.x + px_off + par_mid
			var sway: float = sin(_time * 1.6 + px_off) * 3.0
			draw_line(Vector2(bx, base_y), Vector2(bx + 8 + sway, rect.position.y + 58), mid_col, 5.0)
			SpriteFactory.draw_cannabis_leaf(self, Vector2(bx + 8 + sway, rect.position.y + 54), 24.0, mid_col, mid_col)
	elif style == "gables":
		# Amsterdam vaulted canal-house gables & violet hydroponic grow-lamp beams
		for idx in range(4):
			var gx: float = rect.position.x + 28.0 + float(idx) * 82.0 + par_mid
			draw_rect(Rect2(gx, rect.position.y + 56, 62, rect.size.y - 88), far_col if idx % 2 == 0 else mid_col)
			draw_rect(Rect2(gx + 10, rect.position.y + 42, 42, 14), mid_col)
			draw_rect(Rect2(gx + 16, rect.position.y + 72, 10, 16), Color(glow_col.r, glow_col.g, glow_col.b, 0.28))
			draw_rect(Rect2(gx + 36, rect.position.y + 72, 10, 16), Color(glow_col.r, glow_col.g, glow_col.b, 0.28))
		var beam: PackedVector2Array = PackedVector2Array([
			Vector2(rect.position.x + 80 + par_far, rect.position.y + 18),
			Vector2(rect.position.x + 120 + par_far, rect.position.y + 18),
			Vector2(rect.position.x + 165 + par_far, base_y),
			Vector2(rect.position.x + 55 + par_far, base_y),
		])
		draw_colored_polygon(beam, Color(0.76, 0.28, 0.98, 0.08))
	else:
		# Emerald Triangle multi-layer giant redwood trunks & dappled golden-emerald shafts
		for tx_far in [26.0, 122.0, 232.0, 326.0]:
			draw_rect(Rect2(rect.position.x + tx_far + par_far, rect.position.y + 16, 18, rect.size.y - 48), far_col.darkened(0.18))
		for tx_off in [58.0, 168.0, 286.0]:
			var rx: float = rect.position.x + tx_off + par_mid
			draw_rect(Rect2(rx, rect.position.y + 16, 28, rect.size.y - 48), mid_col)
		var shaft: PackedVector2Array = PackedVector2Array([
			Vector2(rect.position.x + 115 + par_mid, rect.position.y + 16),
			Vector2(rect.position.x + 155 + par_mid, rect.position.y + 16),
			Vector2(rect.position.x + 225 + par_mid, base_y),
			Vector2(rect.position.x + 155 + par_mid, base_y),
		])
		draw_colored_polygon(shaft, Color(glow_col.r, glow_col.g, glow_col.b, 0.09))
