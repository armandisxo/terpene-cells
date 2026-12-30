extends Node
## Dead Cells-style Mutations system for Terpene Cells: World Harvest.
## Supports up to 3 active mutations (selectable between biomes at The Terpene Alchemist,
## resettable for Gold) and tracks live mutation combat timers and multipliers.

signal mutations_changed

const MAX_ACTIVE_MUTATIONS: int = 3

const CHAIN_HARVEST_MAX_STACKS: int = 6
const CHAIN_HARVEST_STACK_BONUS: float = 0.08
const CHAIN_HARVEST_DURATION: float = 3.0

const TRIM_RUNNER_DURATION: float = 3.0
const TRIM_RUNNER_SPEED_MULT: float = 1.35

const BOTANICAL_SUPPORT_BONUS: float = 0.30
const BOTANICAL_SUPPORT_RANGE: float = 140.0

const GASTRO_BUFF_DURATION: float = 45.0
const GASTRO_DAMAGE_BONUS: float = 0.20
const GASTRO_FOOD_HEAL_MULT: float = 1.65

const SECOND_WIND_THRESHOLD: float = 0.20
const SECOND_WIND_BARRIER_DURATION: float = 4.0
const SECOND_WIND_COOLDOWN: float = 60.0

const CULL_BLIGHT_MOB_THRESHOLD: float = 0.18
const CULL_BLIGHT_BOSS_THRESHOLD: float = 0.10

const MUTATION_ORDER: Array = [
	"chain_harvest",
	"serrated_trim",
	"trim_runner",
	"resin_shell",
	"root_leech",
	"counter_strain",
	"frost_resin",
	"spore_caltrops",
	"botanical_support",
	"cull_blight",
	"second_wind",
	"gastronomy",
]

const MUTATIONS: Dictionary = {
	"chain_harvest": {
		"id": "chain_harvest",
		"name": "Chain Harvest",
		"short": "Combo +8%/hit",
		"category": "sativa",
		"color": Color(0.98, 0.78, 0.24),
		"desc": "Each melee hit stacks +8% damage for 3.0s (max 6 stacks = +48%).",
		"inspired_by": "Combo",
	},
	"serrated_trim": {
		"id": "serrated_trim",
		"name": "Serrated Trim",
		"short": "Melee Bleed",
		"category": "sativa",
		"color": Color(0.96, 0.46, 0.28),
		"desc": "All melee strikes inflict Bleed (5 stacks erupt for instant hemorrhage damage).",
		"inspired_by": "Open Wounds",
	},
	"trim_runner": {
		"id": "trim_runner",
		"name": "Trim Runner",
		"short": "Kill +35% Spd",
		"category": "sativa",
		"color": Color(1.0, 0.86, 0.34),
		"desc": "Kills grant +35% movement speed & brief spectral shimmer for 3.0s.",
		"inspired_by": "Velocity / Predator",
	},
	"resin_shell": {
		"id": "resin_shell",
		"name": "Resin Shell",
		"short": "Roll Parry",
		"category": "indica",
		"color": Color(0.72, 0.42, 0.96),
		"desc": "Carrying a shield in your Backpack automatically parries melee attacks & reflects projectiles whenever you Dodge Roll!",
		"inspired_by": "Armadillopack",
	},
	"root_leech": {
		"id": "root_leech",
		"name": "Root Leech",
		"short": "Kill +3% HP",
		"category": "indica",
		"color": Color(0.84, 0.38, 0.76),
		"desc": "Slaying an enemy restores 3% Max HP (up to 60% HP).",
		"inspired_by": "Necromancy",
	},
	"counter_strain": {
		"id": "counter_strain",
		"name": "Counter-Strain",
		"short": "Parry +10% HP",
		"category": "indica",
		"color": Color(0.64, 0.52, 0.98),
		"desc": "Successful parries heal +10% Max HP and reduce active skill cooldowns by 3.0s.",
		"inspired_by": "What Doesn't Kill Me / Blind Faith",
	},
	"frost_resin": {
		"id": "frost_resin",
		"name": "Frost Resin",
		"short": "CC Hit -1.2s CD",
		"category": "hybrid",
		"color": Color(0.36, 0.86, 0.94),
		"desc": "Hitting stunned, rooted, or slowed/frozen enemies reduces skill cooldowns by 1.2s.",
		"inspired_by": "Heart of Ice",
	},
	"spore_caltrops": {
		"id": "spore_caltrops",
		"name": "Spore Caltrops",
		"short": "Roll Caltrops",
		"category": "hybrid",
		"color": Color(0.32, 0.88, 0.52),
		"desc": "Dodge-rolling drops sticky resin caltrops that damage and Slow pursuing pests.",
		"inspired_by": "Crow's Foot",
	},
	"botanical_support": {
		"id": "botanical_support",
		"name": "Botanical Support",
		"short": "+30% Near Turret",
		"category": "hybrid",
		"color": Color(0.45, 0.96, 0.62),
		"desc": "+30% weapon damage while standing within 140px of your deployed Turret or Trap.",
		"inspired_by": "Support",
	},
	"cull_blight": {
		"id": "cull_blight",
		"name": "Cull the Blight",
		"short": "Execute <18%",
		"category": "colorless",
		"color": Color(0.92, 0.90, 0.82),
		"desc": "Instantly EXECUTES non-boss enemies below 18% HP (bosses below 10% HP).",
		"inspired_by": "No Mercy",
	},
	"second_wind": {
		"id": "second_wind",
		"name": "Second Wind",
		"short": "4s Barrier <20%",
		"category": "colorless",
		"color": Color(0.76, 0.88, 0.98),
		"desc": "Dropping below 20% HP triggers a 4.0s invulnerable Indica Barrier (60s cooldown).",
		"inspired_by": "Disengagement",
	},
	"gastronomy": {
		"id": "gastronomy",
		"name": "Botanical Gastronomy",
		"short": "+65% Food / +20%",
		"category": "colorless",
		"color": Color(0.96, 0.82, 0.64),
		"desc": "Food heals +65% more HP; recycling gear grants +20% damage for 45s.",
		"inspired_by": "Gastronomy",
	},
}

var active_mutations: Array = []
var combo_stacks: int = 0
var combo_timer: float = 0.0
var runner_timer: float = 0.0
var gastro_buff_timer: float = 0.0
var barrier_timer: float = 0.0
var barrier_cd: float = 0.0


## Resets all selected mutations, stacks, and cooldown timers for a fresh run.
func reset_for_run() -> void:
	active_mutations.clear()
	combo_stacks = 0
	combo_timer = 0.0
	runner_timer = 0.0
	gastro_buff_timer = 0.0
	barrier_timer = 0.0
	barrier_cd = 0.0
	mutations_changed.emit()


## Ticks active mutation buff and cooldown timers.
func update_timers(delta: float) -> void:
	if delta <= 0.0:
		return
	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer <= 0.0:
			combo_stacks = 0
	if runner_timer > 0.0:
		runner_timer = maxf(0.0, runner_timer - delta)
	if gastro_buff_timer > 0.0:
		gastro_buff_timer = maxf(0.0, gastro_buff_timer - delta)
	if barrier_timer > 0.0:
		barrier_timer = maxf(0.0, barrier_timer - delta)
	if barrier_cd > 0.0:
		barrier_cd = maxf(0.0, barrier_cd - delta)


## Returns true if the given mutation ID is currently active.
func has_mutation(mut_id: String) -> bool:
	if mut_id == "":
		return false
	return active_mutations.has(mut_id)


## Returns true if there is an open mutation slot (fewer than 3 active).
func can_add_mutation() -> bool:
	return active_mutations.size() < MAX_ACTIVE_MUTATIONS


## Equips a mutation by ID if valid, not already equipped, and a slot is available.
func add_mutation(mut_id: String) -> bool:
	if mut_id == "" or not MUTATIONS.has(mut_id):
		return false
	if not can_add_mutation() or has_mutation(mut_id):
		return false
	active_mutations.append(mut_id)
	mutations_changed.emit()
	return true


## Clears all currently active mutations (used when resetting mutations for Gold).
func clear_mutations() -> void:
	active_mutations.clear()
	combo_stacks = 0
	combo_timer = 0.0
	runner_timer = 0.0
	gastro_buff_timer = 0.0
	barrier_timer = 0.0
	mutations_changed.emit()


## Returns the static definition dictionary for a mutation ID, or an empty dictionary.
func get_mutation_data(mut_id: String) -> Dictionary:
	if MUTATIONS.has(mut_id):
		var data: Dictionary = MUTATIONS[mut_id]
		return data
	return {}


## Returns all 12 mutation definition dictionaries in canonical order.
func get_all_mutations() -> Array:
	var result: Array = []
	for raw_id in MUTATION_ORDER:
		var mut_id: String = str(raw_id)
		if MUTATIONS.has(mut_id):
			var data: Dictionary = MUTATIONS[mut_id]
			result.append(data)
	return result


## Called on melee hits: stacks Chain Harvest (+8%/hit up to 6 stacks) and refreshes its 3.0s window.
func on_melee_hit() -> void:
	if has_mutation("chain_harvest"):
		combo_stacks = mini(CHAIN_HARVEST_MAX_STACKS, combo_stacks + 1)
		combo_timer = CHAIN_HARVEST_DURATION


## Called on enemy kills: triggers Trim Runner (+35% movement speed for 3.0s).
func on_kill() -> void:
	if has_mutation("trim_runner"):
		runner_timer = TRIM_RUNNER_DURATION


## Called when recycling gear: triggers Botanical Gastronomy (+20% damage for 45.0s).
func on_recycle() -> void:
	if has_mutation("gastronomy"):
		gastro_buff_timer = GASTRO_BUFF_DURATION


## Attempts to trigger Second Wind when player HP drops at or below 20% and barrier is off cooldown.
func try_trigger_second_wind(hp_frac: float) -> bool:
	if has_mutation("second_wind") and hp_frac <= SECOND_WIND_THRESHOLD and barrier_cd <= 0.0:
		barrier_timer = SECOND_WIND_BARRIER_DURATION
		barrier_cd = SECOND_WIND_COOLDOWN
		return true
	return false


## Returns true while the Second Wind invulnerable Indica Barrier is active.
func is_barrier_active() -> bool:
	return barrier_timer > 0.0


## Returns the combined damage multiplier from Chain Harvest, Botanical Support, and Gastronomy.
func get_damage_bonus_mult(near_deployable: bool = false) -> float:
	var mult: float = 1.0
	if has_mutation("chain_harvest") and combo_stacks > 0 and combo_timer > 0.0:
		mult *= 1.0 + float(combo_stacks) * CHAIN_HARVEST_STACK_BONUS
	if near_deployable and has_mutation("botanical_support"):
		mult *= 1.0 + BOTANICAL_SUPPORT_BONUS
	if gastro_buff_timer > 0.0:
		mult *= 1.0 + GASTRO_DAMAGE_BONUS
	return mult


## Returns the movement speed multiplier from Trim Runner (1.35 when active, else 1.0).
func get_move_speed_bonus_mult() -> float:
	if runner_timer > 0.0:
		return TRIM_RUNNER_SPEED_MULT
	return 1.0


## Returns the Cull the Blight execute HP fraction threshold (0.10 boss / 0.18 mob, or 0.0 if inactive).
func get_execute_threshold(is_boss: bool) -> float:
	if not has_mutation("cull_blight"):
		return 0.0
	if is_boss:
		return CULL_BLIGHT_BOSS_THRESHOLD
	return CULL_BLIGHT_MOB_THRESHOLD


## Returns the food healing multiplier from Botanical Gastronomy (1.65 if active, else 1.0).
func get_food_heal_mult() -> float:
	if has_mutation("gastronomy"):
		return GASTRO_FOOD_HEAL_MULT
	return 1.0
