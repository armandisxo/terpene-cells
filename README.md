# Terpene Cells: World Harvest v2.0 — Dead Cells Edition (Godot 4 + HD HTML5 Web Preview)

A *Dead Cells*-inspired 2D roguevania action-platformer built in **Godot 4.3+** (plus a self-contained **1280×720 HD HTML5 Canvas Web Preview** in `web_preview/index.html`), themed around global cannabis botanical heritage.

## Global Cannabis Biomes
1. **Hindu Kush Highlands** (*Afghanistan & Pakistan*) — Ancient landrace mountain shrines, terracotta terraces, and *Secret Kush Vault* lore room.
2. **Kingston Dub Docks** (*Jamaica*) — Blue Mountain twilight piers, vertical boardwalks, *Dub Smuggler's Bunker*, and Biome 2 Mid-Boss **The Fungus Gnat Matriarch**.
3. **Amsterdam Canal Cellars** (*Netherlands*) — Brick vaults lit by purple hydroponic grow-lamps and *Hidden Hydroponic Lab*.
4. **Emerald Triangle Redwoods** (*Northern California*) — Giant redwood canopy leading to the final boss, **The Blight Exterminator**.

Between biomes, the speedrun timer pauses while you visit **The Global Greenhouse** — featuring **Timed & Flawless Kill-Streak Vault Doors**, the **Elixir Fountain**, **Master Cultivator**, **The Terpene Alchemist (Mutations)**, and **Resin Reforger (Minor Forge)**.

## Signature *Dead Cells* Architecture & v2.0 Mechanics
- **12 Mutations (*The Terpene Alchemist*)** (`scripts/autoload/MutationSystem.gd`): Equip up to 3 active mutations per run and reset them anytime for Gold — including *Chain Harvest* (Combo), *Serrated Trim* (Open Wounds), *Trim Runner* (Velocity), *Resin Shell* (**Armadillopack** roll-parry!), *Root Leech* (Necromancy), *Counter-Strain*, *Frost Resin* (Heart of Ice), *Spore Caltrops* (Crow's Foot), *Botanical Support*, *Cull the Blight* (No Mercy execute), *Second Wind* (Disengagement barrier), and *Botanical Gastronomy*.
- **Backpack (`[B]`), Gear Recycling (`[G]`), & Side-by-Side DPS Comparison**: Stow a 3rd weapon or shield in your Backpack (enabling *Resin Shell* roll-parries), recycle unwanted floor gear into Gold, and inspect live `DPS (+/-%)` upgrade deltas on floor tooltips.
- **Full Elemental Status Synergies & Breach** (`scripts/autoload/AffixSystem.gd`, `Enemy.gd`, `MidBoss.gd`, `Boss.gd`):
  - **Bleed** (5 stacks erupt into a *Hemorrhage* burst), **Oil + Burn = Blue Flame** (+40% DoT), **Frost/Slow** (-45% speed & attack rate), **Shock** (chain-lightning arcs), and **Poison** death-propagation.
  - **18 Dead Cells Affixes**, 4 Rarity Tiers (`Common`, `Uncommon +`, `Rare ++`, `Legendary S`), **Colorless** highest-stat scaling, **Minor Forge** affix reforging & quality upgrades, **Apothecary Shop Rerolls**, and **Breach** heavy-hit stagger interruptions.
- **Elite Enemies, Secret Wall Runes, Dual-Stat Scrolls & Explorer's Instinct**:
  - **Elites** spawn with golden crowns, aura skills (**Laser Cage**, **Orbiting Crystals**, **Phase Blink**), and guaranteed Colorless Rare++ drops.
  - **Dual-Stat Landrace Scrolls**, destructible **Secret Wall Runes**, and **Explorer's Instinct** (auto-revealing the full minimap once 80% of biome rooms are discovered).
- **Boss Stem Cells (`0–3 BC`), 3 BC Blight Malaise & Official Assist Mode**:
  - Unlock and cycle `0 BC`–`3 BC` difficulty tiers scaling enemy HP/damage, Elite count, Trichome multipliers, Elixir Fountain refills, and **3 BC Blight Malaise**.
  - Built-in **Assist Mode** inside Options: *Secret Wall Runes Glow*, *Enemy Damage (100% / 75% / 50%)*, and *Extra Life (Respawn 50% HP)*.
- **HD Pixel-Art + 2D Normal-Map Lighting Pipeline** (68 assets / 32 diffuse + `*_n.png` normal-map pairs + HD title UI art):
  - **1280×720 HD UI** (`canvas_items` stretch mode + 2× pixel-snapped crisp pixel art & integer-snapped `Camera2D`).
  - Photo-inspired **Purple Haze Cultivator** hero (with jump/land/slam squash-and-stretch), 4 pest & pesticide enemies, Mid-Boss **Fungus Gnat Matriarch**, Final Boss **The Blight Exterminator**, 4 normal-mapped biome tilesets, and bespoke per-weapon melee VFX.
- **Hybrid Procedural Biome Generator + LDtk Secret Rooms** (`scripts/core/BiomeGenerator.gd`, `scripts/core/LDtkLoader.gd`, `data/secret_rooms.ldtk`) & **7 Procedural Regional Soundtracks + 21 Retro SFX**.
- **HD Playable HTML5 Web Preview** (`web_preview/index.html`): Self-contained browser build featuring all v2.0 *Dead Cells* systems, embedded sprites/tiles/icons/UI art, regional Web Audio music, Web Gamepad API support, and toggleable on-screen touch controls.

## How to Run
### Godot 4.3+
1. Open **Godot 4.3+** (compatible with 4.2–4.5, using the GL Compatibility renderer).
2. Click **Import** and select `project.godot` in this folder.
3. Press **F5** (Play) to start!

### Playable HTML5 Web Preview
Open `web_preview/index.html` in any modern desktop or mobile browser (zero server or build step required).

## Controls
| Action | Keyboard / Mouse | Gamepad | Mobile Touch |
|---|---|---|---|
| Move | `A / D` or `Left / Right` | Left Stick / D-Pad | On-Screen `◀ / ▶` |
| Jump / Double Jump | `Space` or `W` | A / Cross | `JUMP` |
| Drop Through / Dive Slam | `S + Space` | Down + A | `▼ + JUMP` |
| Dodge Roll (i-frames) | `Shift`, `L`, or `C` | B / Circle | `ROLL` |
| Primary Melee Combo | `J`, `Z`, or `Left Click` | X / Square | `ATK` |
| Secondary (Parry / Ranged) | `K`, `X`, or `Right Click` | Y / Triangle | `PARRY` |
| Active Skills 1 & 2 | `Q / E` or `1 / 2` | LB / RB | `Q / E` |
| Swap Backpack Weapon | `B` | R1 / Select | `BAG` |
| Recycle Floor Gear (Gold) | `G` | L3 / Down+Use | Tap Tooltip |
| Elixir Flask Heal | `H` or `R` | D-Pad Down / LT | `FLASK` |
| Interact / Equip / Warp | `F` or `Up Arrow` | Up / R3 | `USE` |
| Expand Biome Map | `M` or `Tab` | Back / Select | — |
| Pause | `Esc` | Start / Menu | — |
