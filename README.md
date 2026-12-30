# Terpene Cells: World Harvest (Godot 4 + HTML5 Web Preview)

A *Dead Cells*-inspired 2D roguevania action-platformer built in **Godot 4.3+** (plus a self-contained **HTML5 Canvas Web Preview** in `web_preview/index.html`), themed around global cannabis botanical heritage.

## Global Cannabis Biomes
1. **Hindu Kush Highlands** (*Afghanistan & Pakistan*) — Ancient landrace mountain shrines, terracotta terraces, and *Secret Kush Vault* lore room.
2. **Kingston Dub Docks** (*Jamaica*) — Blue Mountain twilight piers, vertical boardwalks, *Dub Smuggler's Bunker*, and Biome 2 Mid-Boss **The Fungus Gnat Matriarch**.
3. **Amsterdam Canal Cellars** (*Netherlands*) — Brick vaults lit by purple hydroponic grow-lamps and *Hidden Hydroponic Lab*.
4. **Emerald Triangle Redwoods** (*Northern California*) — Giant redwood canopy leading to the final boss, **The Blight Exterminator**.

Between biomes, you rest in **The Global Greenhouse** (drink from the custom **Greenhouse Elixir Fountain**, invest harvested Trichomes with the **Master Cultivator**, and open the **Flawless Kill-Streak Chest**).

## Signature *Dead Cells* Architecture & Mechanics
- **Full Pixel-Art + 2D Normal-Map Lighting Pipeline** (68 assets / 32 diffuse + `*_n.png` normal-map pairs + title UI art):
  - **Characters** (`assets/sprites/`): Photo-inspired **Purple Haze Cultivator** hero, 4 cannabis-pest & chemical-pesticide enemies (**Two-Spotted Spider Mite**, **Toxic Aphid Spitter**, **Pesticide Hazmat Brute**, **Aerosol Crop-Duster Wasp**), Biome 2 Mid-Boss (**The Fungus Gnat Matriarch**), and Final Boss (**The Blight Exterminator**).
  - **World Props & NPCs** (`assets/props/`): Terpene Scroll Pedestal, **Greenhouse Elixir Fountain**, Treasure Chest, Cursed Chest, Warp Shrine, Apothecary Shop, Master Cultivator, Breakable Wooden Door, and Biome Portal—each with emissive `PointLight2D` accents.
  - **4 Regional Biome Tilesets** (`assets/tiles/`): Custom masonry, mossy/vine/hydroponic-LED surface crusts, one-way bridge planks, and hazard spikes—all paired with tangent-space normal maps (`*_n.png`) via Godot 4 `CanvasTexture`.
  - **Per-Weapon Bespoke Melee VFX**: Expanding purple shockwave ring (*Charas Press Hammer*), molten amber dripping crescent (*Amber Rosin Scythe*), piercing emerald lance beam (*Blue Mountain Glaive*), and twin golden-lime sickle sweep (*Kush Cleaver*).
- **Hybrid Procedural Biome Generator + LDtk Secret Rooms** (`scripts/core/BiomeGenerator.gd`, `scripts/core/LDtkLoader.gd`, `data/secret_rooms.ldtk`): Room-graph layout stitched from modular room templates PLUS real **LDtk v1.5.3** hand-crafted secret heritage vaults containing Lore Tablets, Secret Chests, and Bonus Scrolls.
- **10-Affix & 4-Rarity Gear Synergy System** (`scripts/autoload/AffixSystem.gd`): Every weapon & skill rolls rarity (`Common`, `Uncommon +`, `Rare ++`, `Legendary S`) and 1–3 combat synergy affixes (`+60% vs Poison`, `+60% vs Stun`, `+50% vs Root`, `Poisons on hit`, `Toxic spore blast on death`, `Crit +4 HP`, `Roll toxic cloud`, `+25% haste on kill`, `+30% Gold & Trichomes`, `Parry frost nova`).
- **7 Procedural Regional Soundtracks + 21 Retro SFX**:
  - `scripts/autoload/MusicPlayer.gd` (Godot 4) & `web_preview/music_engine.js` (Web Audio): seamlessly looping regional themes for **Title**, **Hindu Kush** (sitar/tanpura/tabla), **Kingston Docks** (dub bass/skank), **Amsterdam Canals** (dark synthwave), **Emerald Triangle** (lush Dorian pads), **Global Greenhouse** (lo-fi botanical Rhodes), and **Boss Fights** (144 BPM baroque-rock).
  - `scripts/autoload/SoundFX.gd`: 21 synthesized combat & UI SFX.
- **Responsive Game Feel** (`scripts/entities/Player.gd`): Coyote time, jump buffering, variable jump height, double jump, auto ledge-mantle, Spider-Rune wall climb & wall jump, drop-through platforms, dive-slam shockwave, i-frame dodge roll with afterimages, Rally HP recovery, timed shield parry/reflect, breakable doors, Cursed Chests, and Flawless Kill Streaks.
- **Playable HTML5 Web Preview** (`web_preview/index.html`): Self-contained browser build featuring the *Dead Cells*-style Start HUD, running-hero Loading Screen, all 34 embedded sprites/tiles/icons/UI art, regional Web Audio music, Web Gamepad API support, and toggleable on-screen mobile touch controls.

## How to Run
### Godot 4.3+
1. Open **Godot 4.3+** (compatible with 4.2–4.5, using the GL Compatibility renderer).
2. Click **Import** and select `project.godot` in this folder.
3. Press **F5** (Play) to start!

### Playable HTML5 Web Preview
Open `web_preview/index.html` in any modern desktop or mobile browser (zero server or dependencies required).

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
| Elixir Flask Heal | `H` or `R` | D-Pad Down / LT | `FLASK` |
| Interact / Equip / Warp | `F` or `Up Arrow` | Up / R3 | `USE` |
| Expand Biome Map | `M` or `Tab` | Back / Select | — |
| Pause | `Esc` | Start / Menu | — |
