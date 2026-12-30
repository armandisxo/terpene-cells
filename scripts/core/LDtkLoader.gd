class_name LDtkLoader
extends RefCounted
## Lightweight runtime loader for Sébastien Bénard's open-source LDtk (v1.5+) level files.
## Parses hand-crafted secret & lore rooms authored in LDtk so BiomeGenerator can
## stitch them directly into procedural biomes alongside dynamic tile geometry and entities.

const DEFAULT_ROOMS_PATH: String = "res://data/secret_rooms.ldtk"
const DEFAULT_GRID_SIZE: int = 16
const DEFAULT_ROOM_W: int = 24
const DEFAULT_ROOM_H: int = 14


static func load_secret_rooms(path: String = DEFAULT_ROOMS_PATH) -> Array:
	var results: Array = []
	if not FileAccess.file_exists(path):
		push_warning("LDtkLoader: File not found at '%s'." % path)
		return results

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("LDtkLoader: Could not open '%s' (err %d)." % [path, FileAccess.get_open_error()])
		return results

	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("LDtkLoader: Invalid JSON root in '%s'." % path)
		return results

	var root: Dictionary = parsed
	var default_grid: int = int(root.get("defaultGridSize", DEFAULT_GRID_SIZE))
	if default_grid <= 0:
		default_grid = DEFAULT_GRID_SIZE

	var levels_var: Variant = root.get("levels", [])
	if typeof(levels_var) != TYPE_ARRAY:
		push_warning("LDtkLoader: Missing 'levels' array in '%s'." % path)
		return results

	var levels: Array = levels_var
	for level_var in levels:
		if typeof(level_var) != TYPE_DICTIONARY:
			continue
		var level_dict: Dictionary = level_var
		var room_dict: Dictionary = _parse_level(level_dict, default_grid)
		if not room_dict.is_empty():
			results.append(room_dict)

	return results


static func pick_secret_room_for_biome(biome_id: String, rooms: Array) -> Dictionary:
	if rooms.is_empty():
		return {}

	var needle: String = biome_id.strip_edges().to_lower()
	var compact_needle: String = needle.replace("_", "").replace("-", "")
	var first_token: String = needle.split("_")[0] if not needle.is_empty() else ""

	# 1. Exact biome_hint match
	if not needle.is_empty():
		for item in rooms:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var room: Dictionary = item
			var hint: String = str(room.get("biome_hint", "")).strip_edges().to_lower()
			if hint == needle:
				return room

	# 2. Substring / token match on biome_hint or level id
	if not needle.is_empty():
		for item in rooms:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var room: Dictionary = item
			var hint: String = str(room.get("biome_hint", "")).strip_edges().to_lower()
			var rid: String = str(room.get("id", "")).strip_edges().to_lower()
			var compact_hint: String = hint.replace("_", "").replace("-", "")
			var compact_rid: String = rid.replace("_", "").replace("-", "")
			if (not compact_hint.is_empty() and (compact_hint.contains(compact_needle) or compact_needle.contains(compact_hint))) \
					or compact_rid.contains(compact_needle) \
					or (first_token.length() >= 4 and (hint.contains(first_token) or rid.contains(first_token))):
				return room

	# 3. Clean deterministic fallback so biomes without a dedicated vault still get a secret room
	var fallback_idx: int = 0
	if not needle.is_empty():
		fallback_idx = absi(needle.hash()) % rooms.size()
	var fallback_var: Variant = rooms[fallback_idx]
	if typeof(fallback_var) == TYPE_DICTIONARY:
		return fallback_var
	return {}


static func _parse_level(level_dict: Dictionary, default_grid: int) -> Dictionary:
	var room_id: String = str(level_dict.get("identifier", ""))
	var px_wid: int = int(level_dict.get("pxWid", DEFAULT_ROOM_W * default_grid))
	var px_hei: int = int(level_dict.get("pxHei", DEFAULT_ROOM_H * default_grid))
	var width: int = maxi(1, int(px_wid / default_grid))
	var height: int = maxi(1, int(px_hei / default_grid))

	var level_fields_var: Variant = level_dict.get("fieldInstances", [])
	var level_fields: Dictionary = _extract_fields(level_fields_var)
	var biome_hint: String = str(level_fields.get("biome_hint", "")).strip_edges()
	if biome_hint.is_empty():
		biome_hint = _infer_biome_hint(room_id)
	var lore_text: String = str(level_fields.get("lore_text", "")).strip_edges()

	var tiles: PackedInt32Array = PackedInt32Array()
	var entities: Array = []

	var layers_var: Variant = level_dict.get("layerInstances", [])
	if typeof(layers_var) == TYPE_ARRAY:
		var layers: Array = layers_var
		for layer_var in layers:
			if typeof(layer_var) != TYPE_DICTIONARY:
				continue
			var layer: Dictionary = layer_var
			var layer_id: String = str(layer.get("__identifier", ""))
			var layer_type: String = str(layer.get("__type", ""))
			var grid_size: int = int(layer.get("__gridSize", default_grid))
			if grid_size <= 0:
				grid_size = default_grid

			if layer_id == "Tiles" or (layer_type == "IntGrid" and tiles.is_empty()):
				width = int(layer.get("__cWid", width))
				height = int(layer.get("__cHei", height))
				tiles = _parse_int_grid(layer.get("intGridCsv", []), width * height)
			elif layer_id == "Entities" or layer_type == "Entities":
				var raw_entities_var: Variant = layer.get("entityInstances", [])
				if typeof(raw_entities_var) == TYPE_ARRAY:
					var raw_entities: Array = raw_entities_var
					for ent_var in raw_entities:
						if typeof(ent_var) != TYPE_DICTIONARY:
							continue
						var ent_dict: Dictionary = ent_var
						var parsed_ent: Dictionary = _parse_entity(ent_dict, grid_size)
						entities.append(parsed_ent)
						if str(parsed_ent.get("type", "")) == "LoreTablet":
							var efields_var: Variant = parsed_ent.get("fields", {})
							if typeof(efields_var) == TYPE_DICTIONARY:
								var efields: Dictionary = efields_var
								var tablet_lore: String = str(efields.get("lore_text", "")).strip_edges()
								if not tablet_lore.is_empty():
									lore_text = tablet_lore

	if tiles.is_empty():
		tiles.resize(width * height)
		tiles.fill(0)

	return {
		"id": room_id,
		"biome_hint": biome_hint,
		"width": width,
		"height": height,
		"tiles": tiles,
		"entities": entities,
		"lore_text": lore_text,
	}


static func _parse_int_grid(csv_var: Variant, expected_size: int) -> PackedInt32Array:
	var tiles: PackedInt32Array = PackedInt32Array()
	tiles.resize(maxi(0, expected_size))
	tiles.fill(0)
	if typeof(csv_var) != TYPE_ARRAY:
		return tiles
	var csv: Array = csv_var
	var count: int = mini(csv.size(), tiles.size())
	for i in range(count):
		tiles[i] = int(csv[i])
	return tiles


static func _parse_entity(ent_dict: Dictionary, grid_size: int) -> Dictionary:
	var etype: String = str(ent_dict.get("__identifier", ""))
	var px_vec: Vector2 = Vector2.ZERO
	var px_var: Variant = ent_dict.get("px", [])
	if typeof(px_var) == TYPE_ARRAY:
		var px_arr: Array = px_var
		if px_arr.size() >= 2:
			px_vec = Vector2(float(px_arr[0]), float(px_arr[1]))

	var grid_vec: Vector2i = Vector2i(int(px_vec.x / float(grid_size)), int(px_vec.y / float(grid_size)))
	var grid_var: Variant = ent_dict.get("__grid", [])
	if typeof(grid_var) == TYPE_ARRAY:
		var grid_arr: Array = grid_var
		if grid_arr.size() >= 2:
			grid_vec = Vector2i(int(grid_arr[0]), int(grid_arr[1]))

	var fields: Dictionary = _extract_fields(ent_dict.get("fieldInstances", []))
	return {
		"type": etype,
		"px": px_vec,
		"grid": grid_vec,
		"fields": fields,
	}


static func _extract_fields(field_instances_var: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(field_instances_var) != TYPE_ARRAY:
		return out
	var field_instances: Array = field_instances_var
	for fi_var in field_instances:
		if typeof(fi_var) != TYPE_DICTIONARY:
			continue
		var fi: Dictionary = fi_var
		var key: String = str(fi.get("__identifier", ""))
		if not key.is_empty():
			out[key] = fi.get("__value", null)
	return out


static func _infer_biome_hint(room_id: String) -> String:
	var lower: String = room_id.to_lower()
	if lower.contains("hindu") or lower.contains("kush"):
		return "hindu_kush"
	if lower.contains("kingston") or lower.contains("dub"):
		return "kingston_docks"
	if lower.contains("amsterdam") or lower.contains("hydro") or lower.contains("canal"):
		return "amsterdam_canals"
	if lower.contains("emerald") or lower.contains("redwood"):
		return "emerald_triangle"
	return ""
