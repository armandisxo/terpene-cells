extends Node
## Dead Cells-style Weapon & Skill Affix & Synergy system for Terpene Cells: World Harvest.
## Rolls rarity tiers and synergy affixes onto gear instances and exposes combat/HUD helpers.

const AFFIXES: Dictionary = {
	"bonus_poison": {
		"id": "bonus_poison",
		"short": "+60% vs Poison",
		"desc": "+60% damage to poisoned targets",
		"damage_mult_poison": 1.60,
		"color": Color(0.42, 0.96, 0.48),
	},
	"bonus_stun": {
		"id": "bonus_stun",
		"short": "+60% vs Stun",
		"desc": "+60% damage to stunned targets",
		"damage_mult_stun": 1.60,
		"color": Color(0.98, 0.84, 0.30),
	},
	"bonus_root": {
		"id": "bonus_root",
		"short": "+50% vs Root",
		"desc": "+50% damage to rooted targets",
		"damage_mult_root": 1.50,
		"color": Color(0.78, 0.50, 0.98),
	},
	"apply_poison": {
		"id": "apply_poison",
		"short": "Poisons on hit",
		"desc": "Poisons targets on hit",
		"applies_poison": true,
		"color": Color(0.36, 0.92, 0.54),
	},
	"explode_on_death": {
		"id": "explode_on_death",
		"short": "Toxic spore blast",
		"desc": "Victims explode into toxic spores on death",
		"explode_on_death": true,
		"color": Color(0.68, 0.98, 0.32),
	},
	"crit_heal": {
		"id": "crit_heal",
		"short": "Crit +4 HP",
		"desc": "Critical strikes restore +4 HP",
		"crit_heal": 4,
		"color": Color(0.96, 0.42, 0.56),
	},
	"roll_cloud": {
		"id": "roll_cloud",
		"short": "Roll toxic cloud",
		"desc": "Dodge roll leaves a toxic terpene cloud",
		"roll_cloud": true,
		"color": Color(0.35, 0.88, 0.72),
	},
	"kill_haste": {
		"id": "kill_haste",
		"short": "+25% haste on kill",
		"desc": "+25% speed burst for 2s on kill",
		"kill_haste": true,
		"color": Color(0.98, 0.78, 0.24),
	},
	"greed_harvest": {
		"id": "greed_harvest",
		"short": "+30% Gold & Trichomes",
		"desc": "+30% Gold & Trichomes from kills",
		"loot_mult": 1.30,
		"color": Color(1.0, 0.86, 0.32),
	},
	"parry_nova": {
		"id": "parry_nova",
		"short": "Parry frost nova",
		"desc": "Parrying unleashes a stunning Indica frost nova",
		"parry_nova": true,
		"color": Color(0.62, 0.78, 1.0),
	},
	"bonus_bleed": {
		"id": "bonus_bleed",
		"short": "+60% vs Bleed",
		"desc": "+60% damage to bleeding targets",
		"damage_mult_bleed": 1.60,
		"color": Color(0.98, 0.30, 0.38),
	},
	"bonus_burn": {
		"id": "bonus_burn",
		"short": "+40% vs Burn",
		"desc": "+40% damage to burning targets",
		"damage_mult_burn": 1.40,
		"color": Color(1.0, 0.56, 0.18),
	},
	"bonus_slow": {
		"id": "bonus_slow",
		"short": "+50% vs Frost/Slow",
		"desc": "+50% damage to slowed or chilled targets",
		"damage_mult_slow": 1.50,
		"color": Color(0.42, 0.86, 1.0),
	},
	"apply_bleed": {
		"id": "apply_bleed",
		"short": "Bleeds on hit",
		"desc": "Inflicts Bleed (5 stacks burst!)",
		"applies_status": "bleed",
		"color": Color(0.96, 0.28, 0.38),
	},
	"apply_burn": {
		"id": "apply_burn",
		"short": "Ignites on hit",
		"desc": "Sets targets ablaze (+Blue Flame on Oil)",
		"applies_status": "burn",
		"color": Color(1.0, 0.52, 0.16),
	},
	"apply_oil": {
		"id": "apply_oil",
		"short": "Coats in Rosin Oil",
		"desc": "Coats foes in flammable Rosin Oil",
		"applies_status": "oil",
		"color": Color(0.86, 0.62, 0.26),
	},
	"apply_slow": {
		"id": "apply_slow",
		"short": "Chills on hit",
		"desc": "Slows enemy movement & attacks",
		"applies_status": "slow",
		"color": Color(0.46, 0.88, 1.0),
	},
	"apply_shock": {
		"id": "apply_shock",
		"short": "Shocks nearby foes",
		"desc": "Inflicts chain-lightning Shock DoT",
		"applies_status": "shock",
		"color": Color(0.58, 0.72, 1.0),
	},
}

const RARITY_TIERS: Array = [
	{
		"id": "common",
		"name": "Common",
		"color": Color(0.82, 0.86, 0.84),
		"affix_count": 1,
		"damage_mult": 1.00,
	},
	{
		"id": "uncommon",
		"name": "Uncommon +",
		"color": Color(0.36, 0.94, 0.56),
		"affix_count": 2,
		"damage_mult": 1.12,
	},
	{
		"id": "rare",
		"name": "Rare ++",
		"color": Color(0.76, 0.46, 0.98),
		"affix_count": 2,
		"damage_mult": 1.25,
	},
	{
		"id": "legendary",
		"name": "Legendary S",
		"color": Color(1.0, 0.82, 0.24),
		"affix_count": 3,
		"damage_mult": 1.40,
	},
]


## Rolls rarity and 1-3 distinct affixes onto a duplicate of `item` based on `tier` + RNG.
func roll_affixes_for_item(item: Dictionary, tier: int) -> Dictionary:
	var rolled: Dictionary = item.duplicate(true)
	var safe_tier: int = maxi(1, tier)
	rolled["tier"] = safe_tier

	var rarity_index: int = _roll_rarity_index(safe_tier)
	var rarity_data: Dictionary = RARITY_TIERS[rarity_index]

	var affix_count: int = int(rarity_data.get("affix_count", 1))
	# Higher-tier Rare ++ items have a chance to roll a 3rd synergy affix.
	if rarity_index == 2 and safe_tier >= 3 and randf() < 0.45:
		affix_count = 3
	affix_count = clampi(affix_count, 1, 3)

	var pool: Array = _build_candidate_pool(rolled)
	var chosen: Array = []

	while chosen.size() < affix_count and not pool.is_empty():
		var pick_idx: int = randi() % pool.size()
		var affix_id: String = str(pool[pick_idx])
		pool.remove_at(pick_idx)
		chosen.append(affix_id)

	rolled["affixes"] = chosen
	rolled["rarity_index"] = rarity_index
	rolled["rarity"] = str(rarity_data.get("name", "Common"))
	rolled["rarity_color"] = rarity_data.get("color", Color(0.82, 0.86, 0.84))
	rolled["rarity_damage_mult"] = float(rarity_data.get("damage_mult", 1.0))
	return rolled


## Rerolls affixes on an existing gear piece at the Minor Forge (Resin Reforger).
func reforge_affixes(item: Dictionary) -> Dictionary:
	var forged: Dictionary = item.duplicate(true)
	var count: int = clampi(int((forged.get("affixes", []) as Array).size()), 1, 3)
	var pool: Array = _build_candidate_pool(forged)
	var chosen: Array = []
	while chosen.size() < count and not pool.is_empty():
		var pick_idx: int = randi() % pool.size()
		chosen.append(str(pool[pick_idx]))
		pool.remove_at(pick_idx)
	forged["affixes"] = chosen
	return forged


## Upgrades gear quality one step (+ -> ++ -> S) at the Minor Forge.
func upgrade_quality(item: Dictionary) -> Dictionary:
	var upg: Dictionary = item.duplicate(true)
	var cur_idx: int = int(upg.get("rarity_index", 0))
	var next_idx: int = mini(cur_idx + 1, RARITY_TIERS.size() - 1)
	var rdata: Dictionary = RARITY_TIERS[next_idx]
	upg["rarity_index"] = next_idx
	upg["rarity"] = str(rdata["name"])
	upg["rarity_color"] = rdata["color"]
	upg["rarity_damage_mult"] = float(rdata["damage_mult"])
	var affs: Array = (upg.get("affixes", []) as Array).duplicate()
	var want_cnt: int = int(rdata["affix_count"])
	var pool: Array = _build_candidate_pool(upg)
	while affs.size() < want_cnt and not pool.is_empty():
		var pick: String = str(pool[randi() % pool.size()])
		pool.erase(pick)
		if not affs.has(pick):
			affs.append(pick)
	upg["affixes"] = affs
	return upg


## Marks a gear item as Colorless/Legendary (scales automatically with highest scroll stat!).
func make_colorless(item: Dictionary) -> Dictionary:
	var col: Dictionary = item.duplicate(true)
	col["colorless"] = true
	col["rarity_index"] = 3
	col["rarity"] = "Colorless L"
	col["rarity_color"] = Color(1.0, 0.90, 0.32)
	col["rarity_damage_mult"] = 1.48
	var affs: Array = (col.get("affixes", []) as Array).duplicate()
	var pool: Array = _build_candidate_pool(col)
	while affs.size() < 3 and not pool.is_empty():
		var pick: String = str(pool[randi() % pool.size()])
		pool.erase(pick)
		if not affs.has(pick):
			affs.append(pick)
	col["affixes"] = affs
	return col


## Returns all elemental status IDs inflicted on hit by this gear piece.
func get_on_hit_statuses(gear: Dictionary) -> Array:
	var out: Array = []
	if gear.is_empty():
		return out
	if bool(gear.get("apply_poison", false)):
		out.append("poison")
	var raw_affixes: Variant = gear.get("affixes", [])
	if raw_affixes is Array:
		for entry in raw_affixes:
			var aid: String = _extract_affix_id(entry)
			if aid == "" or not AFFIXES.has(aid):
				continue
			var adef: Dictionary = AFFIXES[aid]
			if bool(adef.get("applies_poison", false)) and not out.has("poison"):
				out.append("poison")
			var st: String = str(adef.get("applies_status", ""))
			if st != "" and not out.has(st):
				out.append(st)
	return out


## Returns the combined synergy damage multiplier for `gear` against a target's active status effects.
func get_damage_multiplier(
	gear: Dictionary,
	target_poisoned: bool,
	target_stunned: bool,
	target_rooted: bool,
	target_bleeding: bool = false,
	target_burning: bool = false,
	target_slowed: bool = false
) -> float:
	if gear.is_empty():
		return 1.0

	var raw_affixes: Variant = gear.get("affixes", [])
	if not (raw_affixes is Array):
		return 1.0

	var mult: float = 1.0
	for entry in raw_affixes:
		var affix_id: String = _extract_affix_id(entry)
		if affix_id == "" or not AFFIXES.has(affix_id):
			continue
		var affix_def: Dictionary = AFFIXES[affix_id]
		if target_poisoned and affix_def.has("damage_mult_poison"):
			mult *= float(affix_def["damage_mult_poison"])
		if target_stunned and affix_def.has("damage_mult_stun"):
			mult *= float(affix_def["damage_mult_stun"])
		if target_rooted and affix_def.has("damage_mult_root"):
			mult *= float(affix_def["damage_mult_root"])
		if target_bleeding and affix_def.has("damage_mult_bleed"):
			mult *= float(affix_def["damage_mult_bleed"])
		if target_burning and affix_def.has("damage_mult_burn"):
			mult *= float(affix_def["damage_mult_burn"])
		if target_slowed and affix_def.has("damage_mult_slow"):
			mult *= float(affix_def["damage_mult_slow"])
	return mult


## Returns true if `gear` carries the specified `affix_id`.
func has_affix(gear: Dictionary, affix_id: String) -> bool:
	if gear.is_empty() or affix_id == "":
		return false

	var raw_affixes: Variant = gear.get("affixes", [])
	if not (raw_affixes is Array):
		return false

	for entry in raw_affixes:
		if _extract_affix_id(entry) == affix_id:
			return true
	return false


## Returns a concise pipe-delimited affix summary string for HUD & Shop tooltips.
func get_affix_summary(gear: Dictionary, compact: bool = false) -> String:
	if gear.is_empty():
		return ""

	var raw_affixes: Variant = gear.get("affixes", [])
	if not (raw_affixes is Array):
		return ""

	var field_name: String = "short" if compact else "desc"
	var parts: PackedStringArray = PackedStringArray()
	for entry in raw_affixes:
		var affix_id: String = _extract_affix_id(entry)
		if affix_id == "" or not AFFIXES.has(affix_id):
			continue
		var affix_def: Dictionary = AFFIXES[affix_id]
		var label: String = str(affix_def.get(field_name, affix_def.get("desc", affix_id)))
		if label != "":
			parts.append(label)

	if parts.is_empty():
		return ""
	return " | ".join(parts)


## Checks all four active RunState gear slots for the given `affix_id`.
func any_equipped_has_affix(affix_id: String) -> bool:
	if affix_id == "":
		return false
	if has_affix(RunState.primary_weapon, affix_id):
		return true
	if has_affix(RunState.secondary_weapon, affix_id):
		return true
	if has_affix(RunState.skill_1, affix_id):
		return true
	if has_affix(RunState.skill_2, affix_id):
		return true
	return false


## Returns the static definition dictionary for an affix ID, or an empty dictionary.
func get_affix_data(affix_id: String) -> Dictionary:
	if AFFIXES.has(affix_id):
		return AFFIXES[affix_id]
	return {}


## Returns the active currency loot multiplier across equipped gear (1.30 if greed_harvest is equipped).
func get_equipped_loot_multiplier() -> float:
	if any_equipped_has_affix("greed_harvest"):
		var def: Dictionary = AFFIXES["greed_harvest"]
		return float(def.get("loot_mult", 1.30))
	return 1.0


## Returns the HP restored on critical hit for `gear` (4 if crit_heal is present, else 0).
func get_crit_heal_amount(gear: Dictionary) -> int:
	if has_affix(gear, "crit_heal"):
		var def: Dictionary = AFFIXES["crit_heal"]
		return int(def.get("crit_heal", 4))
	return 0


func _roll_rarity_index(tier: int) -> int:
	var w_common: float = 58.0
	var w_uncommon: float = 30.0
	var w_rare: float = 10.0
	var w_legendary: float = 2.0

	if tier == 2:
		w_common = 34.0
		w_uncommon = 38.0
		w_rare = 21.0
		w_legendary = 7.0
	elif tier == 3:
		w_common = 14.0
		w_uncommon = 34.0
		w_rare = 36.0
		w_legendary = 16.0
	elif tier >= 4:
		w_common = 4.0
		w_uncommon = 20.0
		w_rare = 44.0
		w_legendary = 32.0

	var total_weight: float = w_common + w_uncommon + w_rare + w_legendary
	var roll: float = randf() * total_weight

	if roll < w_common:
		return 0
	roll -= w_common
	if roll < w_uncommon:
		return 1
	roll -= w_uncommon
	if roll < w_rare:
		return 2
	return 3


func _build_candidate_pool(item: Dictionary) -> Array:
	var pool: Array = []
	var native_poison: bool = bool(item.get("apply_poison", false))
	var kind: String = str(item.get("kind", ""))

	for raw_key in AFFIXES.keys():
		var affix_id: String = str(raw_key)
		# Avoid rolling redundant apply_poison on weapons that already poison natively.
		if affix_id == "apply_poison" and native_poison:
			continue
		# Prefer parry_nova on shields and weapons rather than deployable traps/turrets.
		if affix_id == "parry_nova" and (kind == "turret" or kind == "trap"):
			continue
		pool.append(affix_id)

	if pool.is_empty():
		for raw_key in AFFIXES.keys():
			pool.append(str(raw_key))
	return pool


func _extract_affix_id(entry: Variant) -> String:
	if entry is String:
		return entry
	if entry is Dictionary:
		return str(entry.get("id", ""))
	return ""
