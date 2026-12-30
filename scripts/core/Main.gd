extends Node
## Root game manager handling the Dead Cells-style Terpene Cells Start HUD,
## Animated Running-Hero Loading Screen, Active Run, Pause Menu, Death, and Victory screens.

const WORLD_SCENE: PackedScene = preload("res://scenes/World.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/HUD.tscn")

const LOADING_TIPS: Array = [
	"Timed parries with the Woven Hemp Buckler reflect toxic pesticide bolts and restore +8 HP.",
	"Equip the Resin Shell mutation with a shield in your Backpack [B] to auto-parry during Dodge Rolls!",
	"Coat pests in Resin Oil then ignite them with Burn to trigger Blue Flame (+40% DoT).",
	"5 stacks of Bleed trigger an instant Hemorrhage burst — stack Serrated Trim with fast weapons!",
	"Press [G] over unwanted floor gear to Recycle it into Gold, or [B] to swap your Backpack weapon.",
	"Beat biomes fast or rack up a Flawless Kill Streak to unlock the Global Greenhouse Vault Doors!",
	"Sativa, Indica, and Hybrid Terpene Scrolls scale weapon damage exponentially (+15% each).",
	"Cursed Chests grant Colorless gear and a free Scroll — survive 5 flawless kills to lift the curse.",
	"After taking damage, land melee strikes quickly to recover the orange Rally HP bar.",
]

var _world: Node2D = null
var _hud: CanvasLayer = null
var _overlay_layer: CanvasLayer
var _title_panel: Control
var _bc_badge_lbl: Label
var _loading_panel: Control
var _load_title: Label
var _load_sub: Label
var _load_tip: Label
var _load_bar_fill: ColorRect
var _load_hero: Sprite2D
var _end_panel: Control
var _end_title: Label
var _end_stats: Label
var _pause_panel: Control
var _sub_modal: ColorRect
var _sub_title: Label
var _sub_vbox: VBoxContainer

var _menu_buttons: Array = []
var _menu_index: int = 0
var _save_slot: int = 1
var _in_game: bool = false
var _loading: bool = false
var _load_timer: float = 0.0
var _load_duration: float = 0.95
var _pending_biome: int = 0


func _ready() -> void:
	_build_menus()
	_show_title_screen()


func _process(delta: float) -> void:
	if _loading:
		_load_timer += delta
		var frac: float = clampf(_load_timer / maxf(0.01, _load_duration), 0.0, 1.0)
		_load_bar_fill.size.x = 480.0 * frac
		if _load_hero:
			_load_hero.frame = 1 if int(_load_timer * 11.0) % 2 == 0 else 2
		if frac >= 1.0:
			_loading = false
			_loading_panel.visible = false
			_launch_run_immediate(_pending_biome)
		return

	if _title_panel.visible and not _sub_modal.visible:
		if Input.is_action_just_pressed("move_down"):
			_set_menu_focus(_menu_index + 1, true)
		elif Input.is_action_just_pressed("move_up"):
			_set_menu_focus(_menu_index - 1, true)
		elif Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("interact"):
			_activate_menu_index(_menu_index)
	elif _in_game and Input.is_action_just_pressed("pause_game"):
		_toggle_pause()


func _start_with_loading(biome_idx: int) -> void:
	SoundFX.play("scroll", -4.0)
	_title_panel.visible = false
	_sub_modal.visible = false
	_end_panel.visible = false
	_pause_panel.visible = false
	get_tree().paused = false
	Engine.time_scale = 1.0

	_pending_biome = biome_idx
	var b: Dictionary = GameData.get_biome(biome_idx)
	_load_title.text = str(b["name"]).to_upper()
	_load_sub.text = "%s — %s" % [b["region"], b["subtitle"]]
	_load_tip.text = "\"%s\"" % str(LOADING_TIPS[randi() % LOADING_TIPS.size()])
	_load_bar_fill.size.x = 36.0
	_load_timer = 0.0
	_loading = true
	_loading_panel.visible = true


func _launch_run_immediate(biome_idx: int) -> void:
	if _world and is_instance_valid(_world):
		_world.queue_free()
	if _hud and is_instance_valid(_hud):
		_hud.queue_free()

	_world = WORLD_SCENE.instantiate() as Node2D
	add_child(_world)
	_world.run_ended.connect(_on_run_ended)

	_hud = HUD_SCENE.instantiate() as CanvasLayer
	add_child(_hud)
	_hud.bind_world(_world)

	RunState.reset_run()
	if biome_idx == 3:
		RunState.apply_scroll(GameData.StatType.SATIVA)
		RunState.apply_scroll(GameData.StatType.INDICA)
		RunState.apply_scroll(GameData.StatType.HYBRID)
	_world.load_biome(biome_idx)
	_in_game = true


func _on_run_ended(victory: bool) -> void:
	_in_game = false
	_end_panel.visible = true
	if victory:
		_end_title.text = "GLOBAL HARVEST COMPLETE!"
		_end_title.add_theme_color_override("font_color", Color(0.98, 0.88, 0.30))
	else:
		_end_title.text = "CONSUMED BY BLIGHT"
		_end_title.add_theme_color_override("font_color", Color(0.96, 0.34, 0.40))

	var b: Dictionary = GameData.get_biome(RunState.biome_index)
	var mins: int = int(RunState.run_time) / 60
	var secs: int = int(RunState.run_time) % 60
	var bc_cfg: Dictionary = RunState.get_bc_config()
	var mut_count: int = MutationSystem.active_mutations.size() if MutationSystem else 0
	_end_stats.text = (
		"Reached: %s (%s)  |  %s\n" % [b["name"], b["region"], str(bc_cfg.get("name", "0 BC"))] +
		"Time: %02d:%02d   |   Enemies Vanquished: %d   |   Mutations: %d/3\n" % [mins, secs, RunState.kills, mut_count] +
		"Sativa: %d   Indica: %d   Hybrid: %d\n" % [
			int(RunState.stat_levels[GameData.StatType.SATIVA]),
			int(RunState.stat_levels[GameData.StatType.INDICA]),
			int(RunState.stat_levels[GameData.StatType.HYBRID]),
		] +
		"Trichomes Harvested: %d   |   Gold: %d" % [RunState.trichomes, RunState.gold]
	)


func _toggle_pause() -> void:
	var paused: bool = not get_tree().paused
	get_tree().paused = paused
	_pause_panel.visible = paused
	SoundFX.play("ui_click", -6.0)


func _refresh_bc_badge() -> void:
	if _bc_badge_lbl:
		var bc_cfg: Dictionary = RunState.get_bc_config()
		_bc_badge_lbl.text = "  %s (%d/3 Unlocked)  " % [str(bc_cfg.get("name", "0 BC")), RunState.boss_cells_unlocked]


func _show_title_screen() -> void:
	_in_game = false
	_loading = false
	get_tree().paused = false
	_title_panel.visible = true
	_loading_panel.visible = false
	_sub_modal.visible = false
	_end_panel.visible = false
	_pause_panel.visible = false
	_refresh_bc_badge()
	_set_menu_focus(0, false)
	MusicPlayer.play_track("title")


func _set_menu_focus(idx: int, play_sfx: bool) -> void:
	if _menu_buttons.is_empty():
		return
	_menu_index = (idx + _menu_buttons.size()) % _menu_buttons.size()
	for i in range(_menu_buttons.size()):
		var btn: Button = _menu_buttons[i] as Button
		var is_active: bool = i == _menu_index
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.68, 1.0, 0.88) if is_active else Color(0.0, 0.0, 0.0, 0.0)
		sb.set_content_margin_all(8)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("focus", sb)
	if play_sfx:
		SoundFX.play("ui_click", -8.0)


func _activate_menu_index(idx: int) -> void:
	SoundFX.play("ui_click", -5.0)
	match idx:
		0:
			_start_with_loading(0)
		1:
			_open_options_submodal()
		2:
			_save_slot = (_save_slot % 3) + 1
			(_menu_buttons[2] as Button).text = "Save: Slot %d" % _save_slot
		3:
			_open_patch_submodal()
		4:
			_open_biomes_submodal()
		5:
			get_tree().quit()


func _open_submodal(title: String) -> void:
	_sub_title.text = title
	for c in _sub_vbox.get_children():
		c.queue_free()
	_sub_modal.visible = true


func _open_options_submodal() -> void:
	_open_submodal("OPTIONS, BOSS CELLS & ASSIST MODE")
	var bc_cfg: Dictionary = RunState.get_bc_config()
	var bc_btn: Button = _make_btn(
		"Boss Stem Cells: %s  (Unlocked: %d/3 — Click to Cycle)" % [str(bc_cfg.get("name", "0 BC")), RunState.boss_cells_unlocked],
		Color(0.98, 0.42, 0.92)
	)
	bc_btn.pressed.connect(func() -> void:
		RunState.cycle_boss_cells()
		_refresh_bc_badge()
		call_deferred("_open_options_submodal")
	)
	_sub_vbox.add_child(bc_btn)

	var mute_btn: Button = _make_btn("Sound Effects: %s (Toggle)" % ("OFF" if SoundFX.muted else "ON"), Color(0.38, 0.96, 0.54))
	mute_btn.pressed.connect(func() -> void:
		SoundFX.muted = not SoundFX.muted
		call_deferred("_open_options_submodal")
	)
	_sub_vbox.add_child(mute_btn)

	var music_btn: Button = _make_btn("Regional Music: %s (Toggle)" % ("OFF" if MusicPlayer.muted else "ON"), Color(0.42, 0.86, 0.98))
	music_btn.pressed.connect(func() -> void:
		MusicPlayer.toggle_mute()
		call_deferred("_open_options_submodal")
	)
	_sub_vbox.add_child(music_btn)

	var sec_btn: Button = _make_btn(
		"Assist Mode — Secret Wall Runes Glow: %s" % ("ON" if RunState.assist_reveal_secrets else "OFF"),
		Color(0.98, 0.84, 0.34)
	)
	sec_btn.pressed.connect(func() -> void:
		RunState.assist_reveal_secrets = not RunState.assist_reveal_secrets
		call_deferred("_open_options_submodal")
	)
	_sub_vbox.add_child(sec_btn)

	var dmg_pct: int = int(round(RunState.assist_enemy_dmg_mult * 100.0))
	var dmg_btn: Button = _make_btn(
		"Assist Mode — Enemy Damage: %d%% (Click: 100%% / 75%% / 50%%)" % dmg_pct,
		Color(0.98, 0.62, 0.30)
	)
	dmg_btn.pressed.connect(func() -> void:
		if RunState.assist_enemy_dmg_mult > 0.85:
			RunState.assist_enemy_dmg_mult = 0.75
		elif RunState.assist_enemy_dmg_mult > 0.60:
			RunState.assist_enemy_dmg_mult = 0.50
		else:
			RunState.assist_enemy_dmg_mult = 1.0
		call_deferred("_open_options_submodal")
	)
	_sub_vbox.add_child(dmg_btn)

	var life_btn: Button = _make_btn(
		"Assist Mode — Extra Life (Respawn 50%% HP): %s" % ("ON" if RunState.assist_extra_life else "OFF"),
		Color(0.42, 0.98, 0.72)
	)
	life_btn.pressed.connect(func() -> void:
		RunState.assist_extra_life = not RunState.assist_extra_life
		call_deferred("_open_options_submodal")
	)
	_sub_vbox.add_child(life_btn)

	var ctrl_lbl: Label = Label.new()
	ctrl_lbl.text = "WASD Move • Space Jump/2x • S+Space Slam • Shift Roll • B Backpack • G Recycle\nJ/LMB Melee • K/RMB Parry/Bow • Q/E Skills • H Flask • F Use • M Map"
	ctrl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctrl_lbl.add_theme_font_size_override("font_size", 13)
	_sub_vbox.add_child(ctrl_lbl)

	var close_btn: Button = _make_btn("Back to Start HUD", Color(0.65, 0.72, 0.78))
	close_btn.pressed.connect(func() -> void: _sub_modal.visible = false)
	_sub_vbox.add_child(close_btn)


func _open_patch_submodal() -> void:
	_open_submodal("PATCH NOTES — WORLD HARVEST v2.0 (DEAD CELLS ED.)")
	var lbl: Label = Label.new()
	lbl.text = (
		"• 12 Dead Cells Mutations (The Terpene Alchemist) — up to 3 active + Reset for Gold\n" +
		"• Backpack [B] (with Resin Shell Roll-Parry!), Gear Recycling [G], & DPS Comparison\n" +
		"• Full Elemental Combos: Bleed Hemorrhage, Oil+Burn Blue Flame, Frost, Shock & Poison\n" +
		"• Global Greenhouse Timed & Flawless Vault Doors + Minor Forge (Resin Reforger)\n" +
		"• Elite Enemies (Laser Cage / Orbit Crystals / Blink), Secret Wall Runes & Explorer's Instinct\n" +
		"• Boss Stem Cells (0-3 BC), 3 BC Blight Malaise, Dual-Stat Scrolls & Official Assist Mode"
	)
	lbl.add_theme_font_size_override("font_size", 14)
	_sub_vbox.add_child(lbl)
	var close_btn: Button = _make_btn("Close", Color(0.65, 0.72, 0.78))
	close_btn.pressed.connect(func() -> void: _sub_modal.visible = false)
	_sub_vbox.add_child(close_btn)


func _open_biomes_submodal() -> void:
	_open_submodal("GLOBAL BIOMES — WORLD HARVEST")
	for idx in range(GameData.BIOMES.size()):
		var b: Dictionary = GameData.BIOMES[idx]
		var tag: String = ""
		if bool(b.get("has_midboss", false)):
			tag = " [Mid-Boss]"
		elif bool(b.get("has_boss", false)):
			tag = " [Boss]"
		var btn: Button = _make_btn("%d. %s (%s)%s" % [idx + 1, b["name"], b["region"], tag], b["glow_color"])
		var cap_idx: int = idx
		btn.pressed.connect(func() -> void: _start_with_loading(cap_idx))
		_sub_vbox.add_child(btn)
	var close_btn: Button = _make_btn("Back to Start HUD", Color(0.65, 0.72, 0.78))
	close_btn.pressed.connect(func() -> void: _sub_modal.visible = false)
	_sub_vbox.add_child(close_btn)


func _build_menus() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 10
	_overlay_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_overlay_layer)

	# === DEAD CELLS-STYLE FULL HD (1280x720) TITLE SCREEN ===
	_title_panel = Control.new()
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(_title_panel)

	var bg_tex: TextureRect = TextureRect.new()
	bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bg_tex.texture = ResourceLoader.load("res://assets/ui/title_backdrop.png") as Texture2D
	_title_panel.add_child(bg_tex)

	# Top-Left Glowing TERPENE CELLS Logo + Sleek WORLD HARVEST Banner
	var logo_box: VBoxContainer = VBoxContainer.new()
	logo_box.position = Vector2(48, 36)
	logo_box.add_theme_constant_override("separation", 8)
	_title_panel.add_child(logo_box)

	var logo_lbl: Label = Label.new()
	logo_lbl.text = "TERPENE  CELLS"
	logo_lbl.add_theme_font_size_override("font_size", 50)
	logo_lbl.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	logo_lbl.add_theme_color_override("font_outline_color", Color(0.14, 0.85, 0.72))
	logo_lbl.add_theme_constant_override("outline_size", 7)
	logo_box.add_child(logo_lbl)

	var banner_panel: PanelContainer = PanelContainer.new()
	banner_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var bsb: StyleBoxFlat = StyleBoxFlat.new()
	bsb.bg_color = Color(0.05, 0.07, 0.14, 0.92)
	bsb.border_color = Color(0.32, 0.96, 0.56, 0.88)
	bsb.border_width_top = 2
	bsb.border_width_bottom = 2
	bsb.set_content_margin_all(6)
	banner_panel.add_theme_stylebox_override("panel", bsb)
	logo_box.add_child(banner_panel)

	var banner_lbl: Label = Label.new()
	banner_lbl.text = "  WORLD HARVEST  ·  v2.1  "
	banner_lbl.add_theme_font_size_override("font_size", 16)
	banner_lbl.add_theme_color_override("font_color", Color(0.72, 1.0, 0.80))
	banner_panel.add_child(banner_lbl)

	var bc_panel: PanelContainer = PanelContainer.new()
	bc_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var bcsb: StyleBoxFlat = StyleBoxFlat.new()
	bcsb.bg_color = Color(0.11, 0.05, 0.14, 0.88)
	bcsb.border_color = Color(0.96, 0.44, 0.90, 0.85)
	bcsb.set_border_width_all(2)
	bcsb.set_corner_radius_all(4)
	bcsb.set_content_margin_all(5)
	bc_panel.add_theme_stylebox_override("panel", bcsb)
	logo_box.add_child(bc_panel)

	_bc_badge_lbl = Label.new()
	_bc_badge_lbl.text = "  0 BC · Sprout (0/3 Unlocked)  "
	_bc_badge_lbl.add_theme_font_size_override("font_size", 13)
	_bc_badge_lbl.add_theme_color_override("font_color", Color(0.98, 0.72, 0.98))
	bc_panel.add_child(_bc_badge_lbl)

	# Left Vertical Dead Cells Menu Stack (Generous spacing below header & above tip)
	var menu_vbox: VBoxContainer = VBoxContainer.new()
	menu_vbox.position = Vector2(48, 280)
	menu_vbox.size = Vector2(300, 310)
	menu_vbox.add_theme_constant_override("separation", 6)
	_title_panel.add_child(menu_vbox)

	var labels: Array = ["Play", "Options & Assist", "Save: Slot 1", "Patch notes", "Global Biomes", "Quit game"]
	_menu_buttons.clear()
	for i in range(labels.size()):
		var b: Button = Button.new()
		b.text = str(labels[i])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 22)
		b.add_theme_color_override("font_color", Color(0.97, 0.86, 0.24) if i == 4 else Color(0.96, 0.98, 1.0))
		b.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
		b.add_theme_constant_override("outline_size", 4)
		var cap_i: int = i
		b.mouse_entered.connect(func() -> void: _set_menu_focus(cap_i, true))
		b.pressed.connect(func() -> void: _activate_menu_index(cap_i))
		menu_vbox.add_child(b)
		_menu_buttons.append(b)

	# Top-Right Dead Cells Promo Card (Right-anchored so it NEVER cuts off!)
	var promo: PanelContainer = PanelContainer.new()
	promo.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	promo.offset_left = -336
	promo.offset_right = -36
	promo.offset_top = 34
	promo.offset_bottom = 294
	var psb: StyleBoxFlat = StyleBoxFlat.new()
	psb.bg_color = Color(0.05, 0.10, 0.20, 0.92)
	psb.border_color = Color(0.45, 0.78, 0.96, 0.42)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(6)
	psb.set_content_margin_all(10)
	promo.add_theme_stylebox_override("panel", psb)
	_title_panel.add_child(promo)

	var pvbox: VBoxContainer = VBoxContainer.new()
	pvbox.add_theme_constant_override("separation", 6)
	promo.add_child(pvbox)

	var phdr: Label = Label.new()
	phdr.text = "World Harvest v2.1 is live!"
	phdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phdr.add_theme_font_size_override("font_size", 16)
	pvbox.add_child(phdr)

	var pimg: TextureRect = TextureRect.new()
	pimg.custom_minimum_size = Vector2(280, 158)
	pimg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pimg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pimg.texture = ResourceLoader.load("res://assets/ui/title_promo_card.png") as Texture2D
	pvbox.add_child(pimg)

	var pcap: Label = Label.new()
	pcap.text = "12 Mutations · Backpack · Minor Forge · Elites & 0–3 BC"
	pcap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pcap.autowrap_mode = TextServer.AUTOWRAP_WORD
	pcap.add_theme_font_size_override("font_size", 12)
	pcap.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98))
	pvbox.add_child(pcap)

	# Bottom-Left Classic Crimson-Ember Tip (Anchored cleanly at bottom, never overflows!)
	var tip_lbl: Label = Label.new()
	tip_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tip_lbl.offset_left = 48
	tip_lbl.offset_right = -48
	tip_lbl.offset_top = -42
	tip_lbl.offset_bottom = -14
	tip_lbl.text = "Best played with keyboard + mouse or gamepad — [B] Backpack · [G] Recycle · [M] Biome Map"
	tip_lbl.add_theme_font_size_override("font_size", 15)
	tip_lbl.add_theme_color_override("font_color", Color(0.95, 0.24, 0.20))
	tip_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
	tip_lbl.add_theme_constant_override("outline_size", 4)
	_title_panel.add_child(tip_lbl)

	# === DEAD CELLS LOADING SCREEN WITH RUNNING HERO (HD 1280x720) ===
	_loading_panel = ColorRect.new()
	_loading_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_loading_panel as ColorRect).color = Color(0.03, 0.05, 0.05, 1.0)
	_loading_panel.visible = false
	_overlay_layer.add_child(_loading_panel)

	var lvbox: VBoxContainer = VBoxContainer.new()
	lvbox.set_anchors_preset(Control.PRESET_CENTER)
	lvbox.offset_left = -420
	lvbox.offset_right = 420
	lvbox.offset_top = -120
	lvbox.offset_bottom = 120
	lvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	lvbox.add_theme_constant_override("separation", 14)
	_loading_panel.add_child(lvbox)

	_load_title = Label.new()
	_load_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_title.add_theme_font_size_override("font_size", 38)
	_load_title.add_theme_color_override("font_color", Color(0.94, 0.99, 1.0))
	lvbox.add_child(_load_title)

	_load_sub = Label.new()
	_load_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_sub.add_theme_font_size_override("font_size", 18)
	_load_sub.add_theme_color_override("font_color", Color(0.98, 0.84, 0.34))
	lvbox.add_child(_load_sub)

	var bar_bg: ColorRect = ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(480, 10)
	bar_bg.color = Color(0.12, 0.16, 0.16, 1.0)
	lvbox.add_child(bar_bg)

	_load_bar_fill = ColorRect.new()
	_load_bar_fill.size = Vector2(36, 10)
	_load_bar_fill.color = Color(0.36, 0.96, 0.56, 1.0)
	bar_bg.add_child(_load_bar_fill)

	_load_tip = Label.new()
	_load_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	_load_tip.add_theme_font_size_override("font_size", 16)
	_load_tip.add_theme_color_override("font_color", Color(0.80, 0.90, 0.84))
	lvbox.add_child(_load_tip)

	var load_lbl: Label = Label.new()
	load_lbl.position = Vector2(1036, 650)
	load_lbl.text = "LOADING..."
	load_lbl.add_theme_font_size_override("font_size", 18)
	load_lbl.add_theme_color_override("font_color", Color(0.50, 0.96, 0.68))
	_loading_panel.add_child(load_lbl)

	_load_hero = Sprite2D.new()
	_load_hero.texture = ResourceLoader.load("res://assets/sprites/hero_sheet.png") as Texture2D
	_load_hero.hframes = 4
	_load_hero.vframes = 2
	_load_hero.frame = 1
	_load_hero.scale = Vector2(1.25, 1.25)
	_load_hero.position = Vector2(1208, 652)
	_load_hero.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_loading_panel.add_child(_load_hero)

	# === SUB-MODAL (Options / Patch Notes / Global Biomes) ===
	_sub_modal = ColorRect.new()
	_sub_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sub_modal.color = Color(0.02, 0.04, 0.04, 0.80)
	_sub_modal.visible = false
	_overlay_layer.add_child(_sub_modal)

	var spanel: PanelContainer = PanelContainer.new()
	spanel.set_anchors_preset(Control.PRESET_CENTER)
	spanel.offset_left = -390
	spanel.offset_right = 390
	spanel.offset_top = -285
	spanel.offset_bottom = 285
	var sstyle: StyleBoxFlat = StyleBoxFlat.new()
	sstyle.bg_color = Color(0.07, 0.10, 0.09, 0.97)
	sstyle.border_color = Color(0.95, 0.80, 0.30, 0.95)
	sstyle.set_border_width_all(3)
	sstyle.set_corner_radius_all(10)
	sstyle.set_content_margin_all(22)
	spanel.add_theme_stylebox_override("panel", sstyle)
	_sub_modal.add_child(spanel)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 14)
	spanel.add_child(outer_v)

	_sub_title = Label.new()
	_sub_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_title.add_theme_font_size_override("font_size", 24)
	_sub_title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.34))
	outer_v.add_child(_sub_title)

	_sub_vbox = VBoxContainer.new()
	_sub_vbox.add_theme_constant_override("separation", 10)
	outer_v.add_child(_sub_vbox)

	# === END SCREEN (DEATH / VICTORY) ===
	_end_panel = ColorRect.new()
	_end_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_end_panel as ColorRect).color = Color(0.04, 0.05, 0.06, 0.90)
	_end_panel.visible = false
	_overlay_layer.add_child(_end_panel)

	var evbox: VBoxContainer = VBoxContainer.new()
	evbox.set_anchors_preset(Control.PRESET_CENTER)
	evbox.offset_left = -380
	evbox.offset_right = 380
	evbox.offset_top = -200
	evbox.offset_bottom = 200
	evbox.alignment = BoxContainer.ALIGNMENT_CENTER
	evbox.add_theme_constant_override("separation", 16)
	_end_panel.add_child(evbox)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 38)
	evbox.add_child(_end_title)

	_end_stats = Label.new()
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_stats.add_theme_font_size_override("font_size", 18)
	_end_stats.add_theme_color_override("font_color", Color(0.90, 0.96, 0.90))
	evbox.add_child(_end_stats)

	var retry_btn: Button = _make_btn("START ANOTHER RUN", Color(0.98, 0.80, 0.28))
	retry_btn.pressed.connect(func() -> void: _start_with_loading(0))
	evbox.add_child(retry_btn)

	var title_btn: Button = _make_btn("RETURN TO TITLE HUD", Color(0.40, 0.86, 0.98))
	title_btn.pressed.connect(_show_title_screen)
	evbox.add_child(title_btn)

	# === PAUSE OVERLAY ===
	_pause_panel = ColorRect.new()
	_pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_pause_panel as ColorRect).color = Color(0.04, 0.06, 0.05, 0.76)
	_pause_panel.visible = false
	_overlay_layer.add_child(_pause_panel)

	var pvbox2: VBoxContainer = VBoxContainer.new()
	pvbox2.set_anchors_preset(Control.PRESET_CENTER)
	pvbox2.offset_left = -240
	pvbox2.offset_right = 240
	pvbox2.offset_top = -160
	pvbox2.offset_bottom = 160
	pvbox2.alignment = BoxContainer.ALIGNMENT_CENTER
	pvbox2.add_theme_constant_override("separation", 14)
	_pause_panel.add_child(pvbox2)

	var plbl: Label = Label.new()
	plbl.text = "PAUSED"
	plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plbl.add_theme_font_size_override("font_size", 34)
	plbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.34))
	pvbox2.add_child(plbl)

	var res_btn: Button = _make_btn("RESUME", Color(0.38, 0.96, 0.54))
	res_btn.pressed.connect(_toggle_pause)
	pvbox2.add_child(res_btn)

	var restart_btn: Button = _make_btn("RESTART RUN", Color(0.96, 0.64, 0.28))
	restart_btn.pressed.connect(func() -> void: _start_with_loading(0))
	pvbox2.add_child(restart_btn)

	var back_title_btn: Button = _make_btn("RETURN TO TITLE HUD", Color(0.40, 0.86, 0.98))
	back_title_btn.pressed.connect(_show_title_screen)
	pvbox2.add_child(back_title_btn)


func _make_btn(txt: String, border_col: Color) -> Button:
	var btn: Button = Button.new()
	btn.text = txt
	btn.add_theme_font_size_override("font_size", 17)
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.16, 0.14, 0.96)
	st.border_color = border_col
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(11)
	btn.add_theme_stylebox_override("normal", st)
	var hov: StyleBoxFlat = st.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.18, 0.27, 0.22, 0.98)
	btn.add_theme_stylebox_override("hover", hov)
	return btn
