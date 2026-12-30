extends Node
## Holds active run progression, scrolls, equipped gear, currency, and Greenhouse upgrades.

signal stats_changed
signal inventory_changed
signal notification_requested(text: String, color: Color)
signal extra_life_revived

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
var backpack_item: Dictionary = {}
var skill_1: Dictionary = {}
var skill_2: Dictionary = {}

# Boss Stem Cells (0-3 BC) & Blight Malaise
var boss_cells_unlocked: int = 0
var active_boss_cells: int = 0
var malaise: float = 0.0 # 0.0 - 100.0 (active at 3 BC)

# Passage Door & Explorer's Instinct tracking
var biome_boss_hitless: bool = true
var timed_door_claimed: bool = false
var streak_door_claimed: bool = false
var explorer_revealed: bool = false

# Official Dead Cells-style Assist Mode options
var assist_reveal_secrets: bool = false
var assist_enemy_dmg_mult: float = 1.0
var assist_extra_life: bool = false
var _extra_life_used: bool = false

var greenhouse_levels: Dictionary = {
	"extra_flask": 0,
	"vitality_soil": 0,
	"trichome_edge": 0,
	"swift_roots": 0,
}


func _ready() -> void:
	reset_run()


func get_bc_config() -> Dictionary:
	var idx: int = clampi(active_boss_cells, 0, GameData.BOSS_CELL_CONFIG.size() - 1)
	return GameData.BOSS_CELL_CONFIG[idx]


func cycle_boss_cells() -> int:
	var cap: int = maxi(1, mini(boss_cells_unlocked + 1, GameData.BOSS_CELL_CONFIG.size()))
	active_boss_cells = (active_boss_cells + 1) % cap
	stats_changed.emit()
	return active_boss_cells


func unlock_next_boss_cell() -> bool:
	if boss_cells_unlocked < GameData.BOSS_CELL_CONFIG.size() - 1 and active_boss_cells >= boss_cells_unlocked:
		boss_cells_unlocked += 1
		notify("BOSS TERPENE CELL ABSORBED! (%d BC Unlocked)" % boss_cells_unlocked, Color(0.98, 0.42, 0.96))
		stats_changed.emit()
		return true
	return false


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
	malaise = 0.0
	biome_boss_hitless = true
	timed_door_claimed = false
	streak_door_claimed = false
	explorer_revealed = false
	_extra_life_used = false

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

	var bc_bonus: int = int(get_bc_config().get("tier_bonus", 0))
	primary_weapon = _make_gear_instance(GameData.get_weapon("kush_cleaver"), 1 + bc_bonus)
	secondary_weapon = _make_gear_instance(GameData.get_weapon("hemp_buckler"), 1 + bc_bonus)
	backpack_item = _make_gear_instance(GameData.get_weapon("terpene_bow"), 1 + bc_bonus)
	skill_1 = _make_gear_instance(GameData.get_skill("kief_grenade"), 1 + bc_bonus)
	skill_2 = _make_gear_instance(GameData.get_skill("mist_turret"), 1 + bc_bonus)

	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_method("reset_for_run"):
		ms.reset_for_run()

	stats_changed.emit()
	inventory_changed.emit()


func _make_gear_instance(base_def: Dictionary, tier: int) -> Dictionary:
	var item: Dictionary = base_def.duplicate(true)
	var bc_bonus: int = int(get_bc_config().get("tier_bonus", 0))
	var eff_tier: int = maxi(1, tier + bc_bonus)
	item["tier"] = eff_tier
	if AffixSystem and AffixSystem.has_method("roll_affixes_for_item"):
		return AffixSystem.roll_affixes_for_item(item, eff_tier)
	return item


func roll_loot_weapon(tier: int, slot_filter: String = "", force_colorless: bool = false) -> Dictionary:
	var base: Dictionary = GameData.get_random_weapon(slot_filter)
	var inst: Dictionary = _make_gear_instance(base, tier)
	if force_colorless and AffixSystem and AffixSystem.has_method("make_colorless"):
		inst = AffixSystem.make_colorless(inst)
	return inst


func roll_loot_skill(tier: int, force_colorless: bool = false) -> Dictionary:
	var base: Dictionary = GameData.get_random_skill()
	var inst: Dictionary = _make_gear_instance(base, tier)
	if force_colorless and AffixSystem and AffixSystem.has_method("make_colorless"):
		inst = AffixSystem.make_colorless(inst)
	return inst


func get_highest_stat_level() -> int:
	var s: int = int(stat_levels.get(GameData.StatType.SATIVA, 1))
	var i: int = int(stat_levels.get(GameData.StatType.INDICA, 1))
	var h: int = int(stat_levels.get(GameData.StatType.HYBRID, 1))
	return maxi(s, maxi(i, h))


func get_stat_multiplier(stat_type: int) -> float:
	var lvl: int = int(stat_levels.get(stat_type, 1))
	var mastery: int = int(greenhouse_levels.get("trichome_edge", 0))
	return pow(1.15, float(lvl - 1)) * (1.0 + float(mastery) * 0.12)


func get_gear_damage(gear: Dictionary) -> int:
	if gear.is_empty():
		return 0
	var base_dmg: float = float(gear.get("damage", 15))
	var tier: int = int(gear.get("tier", 1))
	var tier_mult: float = 1.0 + float(tier - 1) * 0.22
	var rarity_mult: float = float(gear.get("rarity_damage_mult", 1.0))
	var stat_mult: float = 1.0
	if bool(gear.get("colorless", false)):
		var mastery: int = int(greenhouse_levels.get("trichome_edge", 0))
		stat_mult = pow(1.15, float(get_highest_stat_level() - 1)) * (1.0 + float(mastery) * 0.12)
	else:
		var stat_type: int = int(gear.get("stat", GameData.StatType.SATIVA))
		stat_mult = get_stat_multiplier(stat_type)
	return maxi(1, int(round(base_dmg * tier_mult * rarity_mult * stat_mult)))


func get_item_dps(gear: Dictionary) -> float:
	if gear.is_empty():
		return 0.0
	var dmg: float = float(get_gear_damage(gear))
	var cycle: float = float(gear.get("attack_time", gear.get("cooldown", 0.35)))
	var burst: float = float(gear.get("burst_count", 1))
	return (dmg * burst) / maxf(0.18, cycle)


func get_equipped_for_comparison(gear: Dictionary) -> Dictionary:
	if gear.has("slot"):
		return primary_weapon if str(gear["slot"]) == "primary" else secondary_weapon
	return skill_1


func get_recycle_gold_value(gear: Dictionary) -> int:
	var base_price: int = int(gear.get("price", 140))
	var tier: int = int(gear.get("tier", 1))
	var rmult: float = float(gear.get("rarity_damage_mult", 1.0))
	return maxi(35, int(round((float(base_price) * 0.45 + float(tier) * 22.0) * rmult)))


func recycle_item(gear: Dictionary) -> int:
	var val: int = get_recycle_gold_value(gear)
	add_currency(0, val)
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_method("on_recycle"):
		ms.on_recycle()
	notify("Recycled %s -> +%d Gold!" % [gear.get("name", "Gear"), val], Color(1.0, 0.86, 0.30))
	return val


func swap_backpack_item() -> bool:
	if backpack_item.is_empty():
		return false
	var bp_slot: String = str(backpack_item.get("slot", "secondary"))
	if bp_slot == "primary":
		var tmp: Dictionary = primary_weapon.duplicate(true)
		primary_weapon = backpack_item.duplicate(true)
		backpack_item = tmp
	else:
		var tmp2: Dictionary = secondary_weapon.duplicate(true)
		secondary_weapon = backpack_item.duplicate(true)
		backpack_item = tmp2
	notify("Backpack Swap: %s" % (primary_weapon["name"] if bp_slot == "primary" else secondary_weapon["name"]), Color(0.55, 0.92, 1.0))
	inventory_changed.emit()
	return true


func has_shield_in_backpack() -> bool:
	return not backpack_item.is_empty() and str(backpack_item.get("kind", "")) == "shield"


func reforge_equipped_slot(slot_name: String, cost: int = 85) -> bool:
	if not spend_gold(cost):
		notify("Need %d Gold to Reforge!" % cost, Color(1.0, 0.42, 0.42))
		return false
	if slot_name == "primary":
		primary_weapon = AffixSystem.reforge_affixes(primary_weapon)
		notify("Reforged %s!" % primary_weapon["name"], Color(0.45, 0.96, 1.0))
	elif slot_name == "secondary":
		secondary_weapon = AffixSystem.reforge_affixes(secondary_weapon)
		notify("Reforged %s!" % secondary_weapon["name"], Color(0.45, 0.96, 1.0))
	elif slot_name == "skill_1":
		skill_1 = AffixSystem.reforge_affixes(skill_1)
		notify("Reforged %s!" % skill_1["name"], Color(0.45, 0.96, 1.0))
	elif slot_name == "skill_2":
		skill_2 = AffixSystem.reforge_affixes(skill_2)
		notify("Reforged %s!" % skill_2["name"], Color(0.45, 0.96, 1.0))
	inventory_changed.emit()
	return true


func upgrade_equipped_slot(slot_name: String, cost: int = 160) -> bool:
	var target: Dictionary = primary_weapon if slot_name == "primary" else secondary_weapon
	if int(target.get("rarity_index", 0)) >= 3:
		notify("Already Legendary S quality!", Color(1.0, 0.84, 0.30))
		return false
	if not spend_gold(cost):
		notify("Need %d Gold to Upgrade Quality!" % cost, Color(1.0, 0.42, 0.42))
		return false
	if slot_name == "primary":
		primary_weapon = AffixSystem.upgrade_quality(primary_weapon)
		notify("Upgraded %s -> %s!" % [primary_weapon["name"], primary_weapon["rarity"]], primary_weapon["rarity_color"])
	else:
		secondary_weapon = AffixSystem.upgrade_quality(secondary_weapon)
		notify("Upgraded %s -> %s!" % [secondary_weapon["name"], secondary_weapon["rarity"]], secondary_weapon["rarity_color"])
	inventory_changed.emit()
	return true


func is_timed_door_open(prev_biome_idx: int) -> bool:
	var idx: int = clampi(prev_biome_idx, 0, GameData.TIMED_DOOR_SECONDS.size() - 1)
	return run_time <= float(GameData.TIMED_DOOR_SECONDS[idx])


func is_streak_door_open(prev_biome_idx: int) -> bool:
	var idx: int = clampi(prev_biome_idx, 0, GameData.KILL_DOOR_TARGETS.size() - 1)
	return best_biome_streak >= int(GameData.KILL_DOOR_TARGETS[idx]) or (prev_biome_idx == 1 and biome_boss_hitless)


func get_move_speed_multiplier() -> float:
	var sat: int = int(stat_levels.get(GameData.StatType.SATIVA, 1))
	var haste: float = 1.25 if kill_haste_timer > 0.0 else 1.0
	var mut_spd: float = 1.0
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_method("get_move_speed_bonus_mult"):
		mut_spd = float(ms.get_move_speed_bonus_mult())
	return (1.0 + minf(0.35, float(sat - 1) * 0.04)) * haste * mut_spd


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
			if not primary_weapon.is_empty():
				backpack_item = primary_weapon.duplicate(true)
			primary_weapon = item.duplicate(true)
		else:
			if not secondary_weapon.is_empty():
				backpack_item = secondary_weapon.duplicate(true)
			secondary_weapon = item.duplicate(true)
	else:
		if force_skill_slot == 2:
			skill_2 = item.duplicate(true)
		elif force_skill_slot == 1:
			skill_1 = item.duplicate(true)
		else:
			if str(skill_1.get("id", "")) == str(item.get("id", "")):
				skill_1 = item.duplicate(true)
			else:
				skill_2 = skill_1
				skill_1 = item.duplicate(true)
	notify("Equipped %s %s!" % [item.get("name", "Gear"), _roman(int(item.get("tier", 1)))], item.get("rarity_color", item.get("color", Color.WHITE)))
	inventory_changed.emit()


func add_currency(add_trichomes: int, add_gold: int) -> void:
	var bc_mult: float = float(get_bc_config().get("cell_mult", 1.0))
	var adj_tri: int = int(round(float(add_trichomes) * bc_mult)) if add_trichomes > 0 else add_trichomes
	trichomes += adj_tri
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
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_method("is_barrier_active") and ms.is_barrier_active():
		notify("SECOND WIND BARRIER ABSORBED HIT!", Color(0.55, 0.85, 1.0))
		return 0

	no_hit_streak = 0
	biome_boss_hitless = false
	if curse_remaining > 0:
		hp = 0
		rally_hp = 0.0
		curse_remaining = 0
		notify("CURSE CLAIMED YOU! (1-Hit Fatal)", Color(0.95, 0.25, 0.45))
		stats_changed.emit()
		return max_hp

	var bc_mult: float = float(get_bc_config().get("enemy_dmg_mult", 1.0))
	var dmg: int = maxi(1, int(round(float(amount) * bc_mult * assist_enemy_dmg_mult)))
	hp = maxi(0, hp - dmg)
	rally_hp = minf(float(max_hp - hp), rally_hp + float(dmg) * 0.72)
	rally_timer = 3.2

	# 3 BC Blight Malaise builds on hits!
	if bool(get_bc_config().get("malaise", false)):
		malaise = minf(100.0, malaise + 12.0)

	# Disengagement / Second Wind Mutation trigger!
	if hp > 0 and ms and ms.has_method("try_trigger_second_wind"):
		var hp_frac: float = float(hp) / float(maxi(1, max_hp))
		if ms.try_trigger_second_wind(hp_frac):
			notify("SECOND WIND! 4s Invulnerable Barrier!", Color(0.52, 0.88, 1.0))

	# Assist Mode Extra Life
	if hp <= 0 and assist_extra_life and not _extra_life_used:
		_extra_life_used = true
		hp = int(round(float(max_hp) * 0.5))
		rally_hp = 0.0
		notify("ASSIST MODE: EXTRA LIFE ACTIVATED! (+2s Shield)", Color(0.42, 1.0, 0.64))
		extra_life_revived.emit()

	stats_changed.emit()
	return dmg


func register_kill(is_elite_or_boss: bool = false) -> void:
	kills += 1
	no_hit_streak += 1
	best_biome_streak = maxi(best_biome_streak, no_hit_streak)
	if AffixSystem and AffixSystem.any_equipped_has_affix("kill_haste"):
		kill_haste_timer = 2.2
	if bool(get_bc_config().get("malaise", false)):
		malaise = maxf(0.0, malaise - (18.0 if is_elite_or_boss else 2.5))
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms:
		if ms.has_method("on_kill"):
			ms.on_kill()
		if ms.has_method("has_mutation") and ms.has_mutation("root_leech"):
			var cap_hp: int = int(round(float(max_hp) * 0.60))
			if hp < cap_hp:
				var leech: int = maxi(2, int(round(float(max_hp) * 0.03)))
				hp = mini(cap_hp, hp + leech)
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
	if bool(get_bc_config().get("malaise", false)):
		malaise = maxf(0.0, malaise - 35.0)
	notify("Elixir Flask +%d HP" % amount, Color(0.40, 0.98, 0.55))
	stats_changed.emit()
	return true


func refill_flask_and_rest() -> void:
	var mode: String = str(get_bc_config().get("fountain_mode", "full"))
	if mode == "full":
		flask_charges = flask_max
		hp = max_hp
		rally_hp = 0.0
		notify("Elixir Fountain Refilled Flask & Full HP!", Color(0.40, 1.0, 0.72))
	elif mode == "single_charge":
		flask_charges = mini(flask_max, flask_charges + 1)
		hp = mini(max_hp, hp + int(round(float(max_hp) * 0.35)))
		notify("%d BC Fountain: +1 Flask Charge & +35%% HP" % active_boss_cells, Color(0.55, 0.92, 1.0))
	else:
		notify("3 BC Nightmare: Elixir Fountain is dry!", Color(0.95, 0.45, 0.48))
	stats_changed.emit()


func update_rally(delta: float) -> void:
	kill_haste_timer = maxf(0.0, kill_haste_timer - delta)
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_method("update_timers"):
		ms.update_timers(delta)
	if is_run_active and not in_greenhouse and bool(get_bc_config().get("malaise", false)):
		malaise = minf(100.0, malaise + delta * 0.85)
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
