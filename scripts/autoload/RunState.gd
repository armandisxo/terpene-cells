extends Node
## Holds active run progression, scrolls, equipped gear, currency, and Greenhouse upgrades.

signal stats_changed
signal inventory_changed
signal notification_requested(text: String, color: Color)

var biome_index: int = 0
var in_greenhouse: bool = false
var run_seed: int = 0
var kills: int = 0
var no_hit_streak: int = 0
var best_biome_streak: int = 0
var curse_remaining: int = 0
var run_time: float = 0.0
var is_run_active: bool = false

var max_hp: int = 120
var hp: int = 120
var rally_hp: float = 0.0
var rally_timer: float = 0.0
var kill_haste_timer: float = 0.0

var flask_max: int = 2
var flask_charges: int = 2

var trichomes: int = 0
var gold: int = 50

var stat_levels: Dictionary = {
	GameData.StatType.SATIVA: 1,
	GameData.StatType.INDICA: 1,
	GameData.StatType.HYBRID: 1,
}

var primary_weapon: Dictionary = {}
var secondary_weapon: Dictionary = {}
var skill_1: Dictionary = {}
var skill_2: Dictionary = {}

var greenhouse_levels: Dictionary = {
	"extra_flask": 0,
	"vitality_soil": 0,
	"trichome_edge": 0,
	"swift_roots": 0,
}


func _ready() -> void:
	reset_run()


func reset_run() -> void:
	biome_index = 0
	in_greenhouse = false
	run_seed = randi()
	kills = 0
	no_hit_streak = 0
	best_biome_streak = 0
	curse_remaining = 0
	run_time = 0.0
	is_run_active = true

	stat_levels = {
		GameData.StatType.SATIVA: 1,
		GameData.StatType.INDICA: 1,
		GameData.StatType.HYBRID: 1,
	}

	var soil_lvl: int = int(greenhouse_levels.get("vitality_soil", 0))
	var flask_lvl: int = int(greenhouse_levels.get("extra_flask", 0))
	max_hp = 120 + soil_lvl * 20
	hp = max_hp
	rally_hp = 0.0
	rally_timer = 0.0
	flask_max = 2 + flask_lvl
	flask_charges = flask_max
	trichomes = 0
	gold = 60

	primary_weapon = _make_gear_instance(GameData.get_weapon("kush_cleaver"), 1)
	secondary_weapon = _make_gear_instance(GameData.get_weapon("hemp_buckler"), 1)
	skill_1 = _make_gear_instance(GameData.get_skill("kief_grenade"), 1)
	skill_2 = _make_gear_instance(GameData.get_skill("mist_turret"), 1)

	stats_changed.emit()
	inventory_changed.emit()


func _make_gear_instance(base_def: Dictionary, tier: int) -> Dictionary:
	var item: Dictionary = base_def.duplicate(true)
	item["tier"] = maxi(1, tier)
	if AffixSystem and AffixSystem.has_method("roll_affixes_for_item"):
		return AffixSystem.roll_affixes_for_item(item, maxi(1, tier))
	return item


func roll_loot_weapon(tier: int, slot_filter: String = "") -> Dictionary:
	var base: Dictionary = GameData.get_random_weapon(slot_filter)
	return _make_gear_instance(base, tier)


func roll_loot_skill(tier: int) -> Dictionary:
	var base: Dictionary = GameData.get_random_skill()
	return _make_gear_instance(base, tier)


func get_stat_multiplier(stat_type: int) -> float:
	var lvl: int = int(stat_levels.get(stat_type, 1))
	var mastery: int = int(greenhouse_levels.get("trichome_edge", 0))
	return pow(1.15, float(lvl - 1)) * (1.0 + float(mastery) * 0.12)


func get_gear_damage(gear: Dictionary) -> int:
	var base_dmg: float = float(gear.get("damage", 15))
	var tier: int = int(gear.get("tier", 1))
	var stat_type: int = int(gear.get("stat", GameData.StatType.SATIVA))
	var tier_mult: float = 1.0 + float(tier - 1) * 0.22
	var rarity_mult: float = float(gear.get("rarity_damage_mult", 1.0))
	return maxi(1, int(round(base_dmg * tier_mult * rarity_mult * get_stat_multiplier(stat_type))))


func get_move_speed_multiplier() -> float:
	var sat: int = int(stat_levels.get(GameData.StatType.SATIVA, 1))
	var haste: float = 1.25 if kill_haste_timer > 0.0 else 1.0
	return (1.0 + minf(0.35, float(sat - 1) * 0.04)) * haste


func get_cooldown_multiplier() -> float:
	var hyb: int = int(stat_levels.get(GameData.StatType.HYBRID, 1))
	var swift: int = int(greenhouse_levels.get("swift_roots", 0))
	return maxf(0.45, 1.0 - float(hyb - 1) * 0.05 - float(swift) * 0.12)


func apply_scroll(stat_type: int) -> void:
	stat_levels[stat_type] = int(stat_levels.get(stat_type, 1)) + 1
	var hp_gain_pct: float = 0.15
	if stat_type == GameData.StatType.INDICA:
		hp_gain_pct = 0.24
	elif stat_type == GameData.StatType.HYBRID:
		hp_gain_pct = 0.18

	var old_max: int = max_hp
	max_hp = int(round(float(max_hp) * (1.0 + hp_gain_pct)))
	var delta: int = max_hp - old_max
	hp = mini(max_hp, hp + delta + 15)
	var meta: Dictionary = GameData.STAT_META[stat_type]
	notify("%s Scroll! (+1 %s, +%d Max HP)" % [meta["name"], meta["short"], delta], meta["color"])
	stats_changed.emit()


func equip_item(item: Dictionary, force_skill_slot: int = 0) -> void:
	if item.has("slot"):
		if str(item["slot"]) == "primary":
			primary_weapon = item.duplicate(true)
		else:
			secondary_weapon = item.duplicate(true)
	else:
		if force_skill_slot == 2:
			skill_2 = item.duplicate(true)
		elif force_skill_slot == 1:
			skill_1 = item.duplicate(true)
		else:
			# Swap into whichever slot doesn't already hold this skill, default slot 1
			if str(skill_1.get("id", "")) == str(item.get("id", "")):
				skill_1 = item.duplicate(true)
			else:
				skill_2 = skill_1
				skill_1 = item.duplicate(true)
	notify("Equipped %s %s!" % [item.get("name", "Gear"), _roman(int(item.get("tier", 1)))], item.get("color", Color.WHITE))
	inventory_changed.emit()


func add_currency(add_trichomes: int, add_gold: int) -> void:
	trichomes += add_trichomes
	gold += add_gold
	stats_changed.emit()


func spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	stats_changed.emit()
	return true


func purchase_greenhouse_upgrade(upgrade_id: String) -> bool:
	for upg in GameData.GREENHOUSE_UPGRADES:
		if str(upg["id"]) == upgrade_id:
			var cur_lvl: int = int(greenhouse_levels.get(upgrade_id, 0))
			if cur_lvl >= int(upg["max_level"]):
				notify("Already at max tier!", Color(0.95, 0.75, 0.35))
				return false
			var cost: int = int(upg["cost"]) + cur_lvl * 10
			if trichomes < cost:
				notify("Need %d Trichomes!" % cost, Color(0.95, 0.42, 0.42))
				return false
			trichomes -= cost
			greenhouse_levels[upgrade_id] = cur_lvl + 1
			if upgrade_id == "extra_flask":
				flask_max += 1
				flask_charges = flask_max
			elif upgrade_id == "vitality_soil":
				max_hp += 20
				hp = max_hp
			notify("Cultivated: %s (Lv.%d)!" % [upg["name"], cur_lvl + 1], Color(0.45, 0.98, 0.58))
			stats_changed.emit()
			return true
	return false


func take_damage(amount: int) -> int:
	no_hit_streak = 0
	if curse_remaining > 0:
		hp = 0
		rally_hp = 0.0
		curse_remaining = 0
		notify("CURSE CLAIMED YOU! (1-Hit Fatal)", Color(0.95, 0.25, 0.45))
		stats_changed.emit()
		return max_hp
	var dmg: int = maxi(1, amount)
	hp = maxi(0, hp - dmg)
	rally_hp = minf(float(max_hp - hp), rally_hp + float(dmg) * 0.72)
	rally_timer = 3.2
	stats_changed.emit()
	return dmg


func register_kill() -> void:
	kills += 1
	no_hit_streak += 1
	best_biome_streak = maxi(best_biome_streak, no_hit_streak)
	if AffixSystem and AffixSystem.any_equipped_has_affix("kill_haste"):
		kill_haste_timer = 2.2
	if curse_remaining > 0:
		curse_remaining -= 1
		if curse_remaining == 0:
			notify("CURSE LIFTED! You survived!", Color(0.42, 0.98, 0.60))
		else:
			notify("Curse: %d kills left" % curse_remaining, Color(0.92, 0.40, 0.98))
	stats_changed.emit()


func apply_curse(count: int) -> void:
	curse_remaining += count
	notify("CURSED! Kill %d foes without taking a hit!" % curse_remaining, Color(0.95, 0.32, 0.85))
	stats_changed.emit()


func recover_rally(amount: float) -> void:
	if rally_hp <= 0.0 or hp <= 0:
		return
	var gain: float = minf(rally_hp, amount)
	rally_hp -= gain
	hp = mini(max_hp, hp + int(ceil(gain)))
	stats_changed.emit()


func heal(amount: int) -> void:
	hp = mini(max_hp, hp + amount)
	rally_hp = maxf(0.0, rally_hp - float(amount))
	stats_changed.emit()


func use_flask() -> bool:
	if flask_charges <= 0 or hp >= max_hp:
		return false
	flask_charges -= 1
	var amount: int = int(round(float(max_hp) * 0.60))
	heal(amount)
	notify("Elixir Flask +%d HP" % amount, Color(0.40, 0.98, 0.55))
	stats_changed.emit()
	return true


func refill_flask_and_rest() -> void:
	flask_charges = flask_max
	hp = max_hp
	rally_hp = 0.0
	stats_changed.emit()


func update_rally(delta: float) -> void:
	kill_haste_timer = maxf(0.0, kill_haste_timer - delta)
	if rally_hp > 0.0:
		rally_timer -= delta
		if rally_timer <= 0.0:
			rally_hp = maxf(0.0, rally_hp - 35.0 * delta)
			stats_changed.emit()


func notify(text: String, color: Color = Color(0.95, 0.95, 0.85)) -> void:
	notification_requested.emit(text, color)


func _roman(n: int) -> String:
	match n:
		1:
			return "I"
		2:
			return "II"
		3:
			return "III"
		4:
			return "IV"
		5:
			return "V"
		_:
			return "V+"
