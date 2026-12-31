extends CanvasLayer
## Dead Cells-style HUD & interactive modals:
## - Top-left: HP Bar with orange Rally segment, Elixir Flask charges, Sativa/Indica/Hybrid scroll badges,
##   No-Hit Streak & Curse counters, Trichomes & Gold, Run Timer
## - Top-right: Live room-graph Minimap (press M / Tab for enlarged view!)
## - Bottom-left: Equipped Primary, Secondary, Skill 1 & Skill 2 slots with live cooldown sweeps
## - Modals: Terpene Scroll 3-Choice Picker, Apothecary Shop, Master Cultivator Greenhouse Upgrade Menu
## - Biome Intro Banner & Boss Health Bar

signal modal_closed

var world_ref: Node = null
var _banner_timer: float = 0.0
var _toast_timer: float = 0.0
var _map_expanded: bool = false

var _cd1: float = 0.0
var _max1: float = 1.0
var _cd2: float = 0.0
var _max2: float = 1.0

var _boss_name: String = ""
var _boss_hp: int = 0
var _boss_max: int = 0

var _shop_stock: Array[Dictionary] = []
var _shop_rerolls: int = 0
var _icon_cache: Dictionary = {}

# Dynamic UI containers built cleanly in code so zero theme/scene path breakage
var _root: Control
var _draw_overlay: Control
var _banner_box: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _toast_label: Label
var _modal_backdrop: ColorRect
var _modal_panel: PanelContainer
var _modal_vbox: VBoxContainer


func _ready() -> void:
	_build_ui()
	RunState.stats_changed.connect(_on_state_changed)
	RunState.inventory_changed.connect(_on_state_changed)
	RunState.notification_requested.connect(show_toast)
	var ms: Node = get_node_or_null("/root/MutationSystem")
	if ms and ms.has_signal("mutations_changed"):
		ms.mutations_changed.connect(_on_state_changed)


func bind_world(world: Node) -> void:
	world_ref = world
	if world.player and world.player.has_signal("skill_cooldowns_updated"):
		world.player.skill_cooldowns_updated.connect(_on_cooldowns_updated)
	world.biome_banner_requested.connect(show_biome_banner)
	world.boss_bar_updated.connect(_on_boss_bar_updated)
	world.request_scroll_modal.connect(open_scroll_modal)
	world.request_shop_modal.connect(open_shop_modal)
	world.request_cultivator_modal.connect(open_cultivator_modal)
	if world.has_signal("request_mutations_modal"):
		world.request_mutations_modal.connect(open_mutations_modal)
	if world.has_signal("request_reforger_modal"):
		world.request_reforger_modal.connect(open_reforger_modal)
	if world.has_signal("request_skill_slot_modal"):
		world.request_skill_slot_modal.connect(open_skill_slot_modal)


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Custom 2D HUD canvas for crisp pixel-art bars, slots, and minimap
	_draw_overlay = Control.new()
	_draw_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_overlay.draw.connect(_draw_hud)
	_root.add_child(_draw_overlay)

	# Biome intro banner (1280x720 HD)
	_banner_box = PanelContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_box.offset_left = -360
	_banner_box.offset_right = 360
	_banner_box.offset_top = 62
	_banner_box.offset_bottom = 152
	_banner_box.visible = false
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bstyle: StyleBoxFlat = StyleBoxFlat.new()
	bstyle.bg_color = Color(0.05, 0.08, 0.07, 0.92)
	bstyle.border_color = Color(0.42, 0.96, 0.56, 0.92)
	bstyle.set_border_width_all(3)
	bstyle.set_corner_radius_all(8)
	bstyle.set_content_margin_all(12)
	_banner_box.add_theme_stylebox_override("panel", bstyle)
	_root.add_child(_banner_box)

	var bvbox: VBoxContainer = VBoxContainer.new()
	bvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bvbox.add_theme_constant_override("separation", 4)
	_banner_box.add_child(bvbox)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 28)
	_banner_title.add_theme_color_override("font_color", Color(0.98, 0.88, 0.36))
	_banner_title.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_banner_title.add_theme_constant_override("outline_size", 4)
	bvbox.add_child(_banner_title)
	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 16)
	_banner_sub.add_theme_color_override("font_color", Color(0.82, 0.96, 0.86))
	bvbox.add_child(_banner_sub)

	# Toast notification
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -460
	_toast_label.offset_right = 460
	_toast_label.offset_top = 166
	_toast_label.offset_bottom = 210
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_toast_label.add_theme_font_size_override("font_size", 19)
	_toast_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.96))
	_toast_label.add_theme_constant_override("outline_size", 5)
	_toast_label.visible = false
	_root.add_child(_toast_label)

	# Modal backdrop & dialog panel (Scrolls / Shop / Cultivator)
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.color = Color(0.03, 0.05, 0.04, 0.76)
	_modal_backdrop.visible = false
	_root.add_child(_modal_backdrop)

	_modal_panel = PanelContainer.new()
	_modal_panel.set_anchors_preset(Control.PRESET_CENTER)
	_modal_panel.offset_left = -410
	_modal_panel.offset_right = 410
	_modal_panel.offset_top = -270
	_modal_panel.offset_bottom = 270
	var mstyle: StyleBoxFlat = StyleBoxFlat.new()
	mstyle.bg_color = Color(0.07, 0.10, 0.09, 0.97)
	mstyle.border_color = Color(0.95, 0.80, 0.30, 0.95)
	mstyle.set_border_width_all(3)
	mstyle.set_corner_radius_all(10)
	mstyle.set_content_margin_all(20)
	_modal_panel.add_theme_stylebox_override("panel", mstyle)
	_modal_backdrop.add_child(_modal_panel)

	_modal_vbox = VBoxContainer.new()
	_modal_vbox.add_theme_constant_override("separation", 12)
	_modal_panel.add_child(_modal_vbox)


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_map") and not _modal_backdrop.visible:
		_map_expanded = not _map_expanded
		SoundFX.play("ui_click", -8.0)

	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_box.visible = false

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false

	_draw_overlay.queue_redraw()


func _on_state_changed() -> void:
	_draw_overlay.queue_redraw()


func _on_cooldowns_updated(c1: float, m1: float, c2: float, m2: float) -> void:
	_cd1 = c1
	_max1 = m1
	_cd2 = c2
	_max2 = m2


func _on_boss_bar_updated(bname: String, chp: int, mhp: int) -> void:
	_boss_name = bname
	_boss_hp = chp
	_boss_max = mhp


func show_biome_banner(title: String, sub: String) -> void:
	_banner_title.text = title.to_upper()
	_banner_sub.text = sub
	_banner_box.visible = true
	_banner_timer = 3.6


func show_toast(text: String, col: Color) -> void:
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", col)
	_toast_label.visible = true
	_toast_timer = 2.6


func open_scroll_modal(allowed_stats: Array = []) -> void:
	_clear_modal()
	var stat_choices: Array = allowed_stats if allowed_stats.size() > 0 else [
		GameData.StatType.SATIVA,
		GameData.StatType.INDICA,
		GameData.StatType.HYBRID,
	]
	if allowed_stats.size() == 2:
		_add_modal_header("DUAL-STAT LANDRACE SCROLL", "Choose one of two regional terpene stats:")
	else:
		_add_modal_header("TERPENE SCROLL OF POWER", "Choose one landrace stat to amplify:")

	for raw_st in stat_choices:
		var st: int = int(raw_st)
		var meta: Dictionary = GameData.STAT_META[st]
		var lvl: int = int(RunState.stat_levels.get(st, 1))
		var btn: Button = _make_styled_button(
			"%s (%s Lv.%d -> %d)  |  %s" % [meta["name"], meta["terpene"], lvl, lvl + 1, meta["desc"]],
			meta["color"]
		)
		var captured_st: int = st
		btn.pressed.connect(func() -> void:
			SoundFX.play("scroll", -4.0)
			RunState.apply_scroll(captured_st)
			_close_modal()
		)
		_modal_vbox.add_child(btn)

	_modal_backdrop.visible = true


func open_shop_modal(tier: int, is_reroll: bool = false) -> void:
	_clear_modal()
	if not is_reroll:
		_shop_rerolls = 0
	_shop_stock = [
		RunState.roll_loot_weapon(tier, "primary"),
		RunState.roll_loot_weapon(tier, "secondary"),
		RunState.roll_loot_skill(tier),
	]
	_add_modal_header("GLOBAL APOTHECARY  (Gold: %d)" % RunState.gold, "Spend Gold on higher-tier regional gear, herbal tonic, or reroll stock:")

	for item in _shop_stock:
		var price: int = int(item.get("price", 150)) + (tier - 1) * 35
		var rarity_tag: String = str(item.get("rarity", "Common"))
		var affix_txt: String = AffixSystem.get_affix_summary(item, true)
		var btn_label: String = "[%s] %s (Lv.%d) — %d Gold" % [rarity_tag, item["name"], int(item["tier"]), price]
		if affix_txt != "":
			btn_label += "\n" + affix_txt
		else:
			btn_label += " | " + str(item.get("desc", ""))
		var accent_col: Color = item.get("rarity_color", item.get("color", Color.WHITE))
		var btn: Button = _make_styled_button(btn_label, accent_col)
		var itex: Texture2D = _get_icon(str(item.get("id", "")))
		if itex:
			btn.icon = itex
			btn.expand_icon = true
			btn.custom_minimum_size = Vector2(0, 52)
		var cap_item: Dictionary = item
		var cap_price: int = price
		btn.pressed.connect(func() -> void:
			if RunState.spend_gold(cap_price):
				SoundFX.play("coin", -3.0)
				RunState.equip_item(cap_item)
				btn.disabled = true
				btn.text = "PURCHASED — %s" % cap_item["name"]
			else:
				SoundFX.play("hurt", -8.0)
				RunState.notify("Not enough Gold!", Color(1.0, 0.42, 0.42))
		)
		_modal_vbox.add_child(btn)

	var util_row: HBoxContainer = HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 10)
	_modal_vbox.add_child(util_row)

	var heal_btn: Button = _make_styled_button("Herbal Tonic (+50% HP) — 75g", Color(0.40, 0.98, 0.56))
	heal_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ftex: Texture2D = _get_icon("elixir_flask")
	if ftex:
		heal_btn.icon = ftex
		heal_btn.expand_icon = true
		heal_btn.custom_minimum_size = Vector2(0, 44)
	heal_btn.pressed.connect(func() -> void:
		if RunState.spend_gold(75):
			SoundFX.play("heal", -3.0)
			RunState.heal(int(round(float(RunState.max_hp) * 0.5)))
			heal_btn.disabled = true
		else:
			SoundFX.play("hurt", -8.0)
	)
	util_row.add_child(heal_btn)

	var rerolls_left: int = maxi(0, 3 - _shop_rerolls)
	var reroll_btn: Button = _make_styled_button("Reroll Stock — 50g (%d left)" % rerolls_left, Color(0.45, 0.88, 0.98))
	reroll_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reroll_btn.disabled = rerolls_left <= 0
	var cap_tier: int = tier
	reroll_btn.pressed.connect(func() -> void:
		if _shop_rerolls < 3 and RunState.spend_gold(50):
			_shop_rerolls += 1
			SoundFX.play("scroll", -4.0)
			call_deferred("open_shop_modal", cap_tier, true)
		else:
			SoundFX.play("hurt", -8.0)
			RunState.notify("Not enough Gold to reroll!", Color(1.0, 0.42, 0.42))
	)
	util_row.add_child(reroll_btn)

	var close_btn: Button = _make_styled_button("Leave Shop", Color(0.7, 0.72, 0.75))
	close_btn.pressed.connect(_close_modal)
	_modal_vbox.add_child(close_btn)
	_modal_backdrop.visible = true


func open_cultivator_modal() -> void:
	_clear_modal()
	_add_modal_header("MASTER CULTIVATOR  (Trichomes: %d)" % RunState.trichomes, "Invest harvested Trichomes into permanent Greenhouse upgrades:")

	for upg in GameData.GREENHOUSE_UPGRADES:
		var uid: String = str(upg["id"])
		var lvl: int = int(RunState.greenhouse_levels.get(uid, 0))
		var max_l: int = int(upg["max_level"])
		var cost: int = int(upg["cost"]) + lvl * 10
		var label_str: String = "%s (Lv.%d/%d) — %d Trichomes | %s" % [upg["name"], lvl, max_l, cost, upg["desc"]]
		if lvl >= max_l:
			label_str = "%s (MAXED) | %s" % [upg["name"], upg["desc"]]
		var btn: Button = _make_styled_button(label_str, Color(0.38, 0.96, 0.85))
		btn.disabled = lvl >= max_l
		var cap_uid: String = uid
		btn.pressed.connect(func() -> void:
			if RunState.purchase_greenhouse_upgrade(cap_uid):
				SoundFX.play("scroll", -4.0)
				call_deferred("open_cultivator_modal")
		)
		_modal_vbox.add_child(btn)

	var close_btn: Button = _make_styled_button("Return to Greenhouse", Color(0.75, 0.82, 0.78))
	close_btn.pressed.connect(_close_modal)
	_modal_vbox.add_child(close_btn)
	_modal_backdrop.visible = true


func open_mutations_modal() -> void:
	_clear_modal()
	var active_count: int = MutationSystem.active_mutations.size()
	_add_modal_header(
		"THE TERPENE ALCHEMIST  (Active: %d / %d)" % [active_count, MutationSystem.MAX_ACTIVE_MUTATIONS],
		"Equip up to 3 Dead Cells-style Mutations — Reset anytime for 100 Gold (Gold: %d):" % RunState.gold
	)

	var scroll_box: ScrollContainer = ScrollContainer.new()
	scroll_box.custom_minimum_size = Vector2(720, 290)
	scroll_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_vbox.add_child(scroll_box)

	var list_vb: VBoxContainer = VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 6)
	scroll_box.add_child(list_vb)

	for raw_m in MutationSystem.get_all_mutations():
		var m: Dictionary = raw_m as Dictionary
		var mid: String = str(m.get("id", ""))
		var is_active: bool = MutationSystem.has_mutation(mid)
		var cat: String = str(m.get("category", "colorless")).substr(0, 3).to_upper()
		var status_tag: String = "[ACTIVE] " if is_active else ""
		var lbl: String = "%s[%s] %s (%s) — %s" % [
			status_tag,
			cat,
			str(m.get("name", mid)),
			str(m.get("short", "")),
			str(m.get("desc", "")),
		]
		var btn: Button = _make_styled_button(lbl, m.get("color", Color.WHITE))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD
		btn.disabled = is_active or not MutationSystem.can_add_mutation()
		var cap_mid: String = mid
		btn.pressed.connect(func() -> void:
			if MutationSystem.add_mutation(cap_mid):
				SoundFX.play("scroll", -4.0)
				RunState.notify("Mutation Equipped: %s!" % str(m.get("name", cap_mid)), m.get("color", Color.WHITE))
				call_deferred("open_mutations_modal")
		)
		list_vb.add_child(btn)

	var foot_row: HBoxContainer = HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 10)
	_modal_vbox.add_child(foot_row)

	var reset_btn: Button = _make_styled_button("Reset All Mutations (100 Gold)", Color(0.98, 0.56, 0.34))
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.disabled = active_count == 0
	reset_btn.pressed.connect(func() -> void:
		if RunState.spend_gold(100):
			MutationSystem.clear_mutations()
			SoundFX.play("scroll", -4.0)
			RunState.notify("Mutations Reset!", Color(0.98, 0.84, 0.36))
			call_deferred("open_mutations_modal")
		else:
			SoundFX.play("hurt", -8.0)
			RunState.notify("Need 100 Gold to reset mutations!", Color(1.0, 0.42, 0.42))
	)
	foot_row.add_child(reset_btn)

	var close_btn: Button = _make_styled_button("Return to Greenhouse", Color(0.75, 0.82, 0.78))
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(_close_modal)
	foot_row.add_child(close_btn)
	_modal_backdrop.visible = true


func open_reforger_modal() -> void:
	_clear_modal()
	_add_modal_header(
		"RESIN REFORGER — MINOR FORGE  (Gold: %d)" % RunState.gold,
		"Reroll item affixes (85 Gold) or upgrade weapon quality + -> ++ -> S (160 Gold):"
	)

	var forge_slots: Array = [
		{"key": "primary", "label": "Primary", "item": RunState.primary_weapon, "can_upgrade": true},
		{"key": "secondary", "label": "Secondary", "item": RunState.secondary_weapon, "can_upgrade": true},
		{"key": "skill_1", "label": "Skill 1", "item": RunState.skill_1, "can_upgrade": false},
		{"key": "skill_2", "label": "Skill 2", "item": RunState.skill_2, "can_upgrade": false},
	]
	for raw_fs in forge_slots:
		var fs: Dictionary = raw_fs as Dictionary
		var it: Dictionary = fs["item"]
		var skey: String = str(fs["key"])
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_modal_vbox.add_child(row)

		var afx: String = AffixSystem.get_affix_summary(it, true)
		var title_txt: String = "%s: [%s] %s (Lv.%d)" % [
			str(fs["label"]),
			str(it.get("rarity", "Common")),
			str(it.get("name", "Empty")),
			int(it.get("tier", 1)),
		]
		if afx != "":
			title_txt += "\n" + afx
		var reforge_btn: Button = _make_styled_button(title_txt + "   |   Reforge (85g)", it.get("rarity_color", Color(0.45, 0.92, 1.0)))
		reforge_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reforge_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		reforge_btn.pressed.connect(func() -> void:
			if RunState.reforge_equipped_slot(skey, 85):
				SoundFX.play("scroll", -4.0)
				call_deferred("open_reforger_modal")
			else:
				SoundFX.play("hurt", -8.0)
		)
		row.add_child(reforge_btn)

		if bool(fs["can_upgrade"]):
			var ridx: int = int(it.get("rarity_index", 0))
			var up_txt: String = "MAX (S)" if ridx >= 3 else "Upgrade +/++/S (160g)"
			var up_btn: Button = _make_styled_button(up_txt, Color(0.98, 0.84, 0.30))
			up_btn.disabled = ridx >= 3
			up_btn.pressed.connect(func() -> void:
				if RunState.upgrade_equipped_slot(skey, 160):
					SoundFX.play("scroll", -3.0)
					call_deferred("open_reforger_modal")
				else:
					SoundFX.play("hurt", -8.0)
			)
			row.add_child(up_btn)

	var close_btn: Button = _make_styled_button("Return to Greenhouse", Color(0.75, 0.82, 0.78))
	close_btn.pressed.connect(_close_modal)
	_modal_vbox.add_child(close_btn)
	_modal_backdrop.visible = true


func _clear_modal() -> void:
	for c in _modal_vbox.get_children():
		c.queue_free()


func _add_modal_header(title: String, sub: String) -> void:
	var t: Label = Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color(0.98, 0.86, 0.34))
	_modal_vbox.add_child(t)

	var s: Label = Label.new()
	s.text = sub
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_font_size_override("font_size", 15)
	s.add_theme_color_override("font_color", Color(0.84, 0.92, 0.86))
	_modal_vbox.add_child(s)


func _make_styled_button(txt: String, accent: Color) -> Button:
	var btn: Button = Button.new()
	btn.text = txt
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 0.96))
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.12, 0.16, 0.15, 0.96)
	st.border_color = accent
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(10)
	btn.add_theme_stylebox_override("normal", st)
	var hov: StyleBoxFlat = st.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.20, 0.28, 0.24, 0.98)
	btn.add_theme_stylebox_override("hover", hov)
	return btn


func _close_modal() -> void:
	_modal_backdrop.visible = false
	if world_ref and world_ref.has_method("close_modals"):
		world_ref.close_modals()
	modal_closed.emit()


func _get_icon(icon_id: String) -> Texture2D:
	if icon_id == "":
		return null
	if not _icon_cache.has(icon_id):
		var path: String = "res://assets/icons/%s.png" % icon_id
		if ResourceLoader.exists(path):
			_icon_cache[icon_id] = ResourceLoader.load(path) as Texture2D
		else:
			_icon_cache[icon_id] = null
	return _icon_cache[icon_id] as Texture2D


func _draw_hud() -> void:
	var font: Font = ThemeDB.fallback_font
	var c: Control = _draw_overlay
	var outline_dark: Color = Color(0.02, 0.03, 0.04, 0.95)

	# === TOP-LEFT: HP + RALLY BAR + FLASK + SCROLLS (1280x720 HD) ===
	var bx: float = 22.0
	var by: float = 18.0
	var bw: float = 316.0
	var bh: float = 24.0
	c.draw_rect(Rect2(bx - 3, by - 3, bw + 6, bh + 6), Color(0.04, 0.06, 0.07, 0.92))

	var hp_frac: float = clampf(float(RunState.hp) / float(maxi(1, RunState.max_hp)), 0.0, 1.0)
	var rally_frac: float = clampf((float(RunState.hp) + RunState.rally_hp) / float(maxi(1, RunState.max_hp)), 0.0, 1.0)
	# Orange Dead Cells Rally recoverable bar
	if rally_frac > hp_frac:
		c.draw_rect(Rect2(bx, by, bw * rally_frac, bh), Color(0.98, 0.62, 0.18))
	# Main HP bar
	c.draw_rect(Rect2(bx, by, bw * hp_frac, bh), Color(0.26, 0.86, 0.44))
	c.draw_rect(Rect2(bx, by, bw, bh), Color(0.84, 0.96, 0.86, 0.65), false, 2.0)
	var hp_str: String = "HP %d / %d" % [RunState.hp, RunState.max_hp]
	c.draw_string_outline(font, Vector2(bx + 10, by + 18), hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 3, outline_dark)
	c.draw_string(font, Vector2(bx + 10, by + 18), hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

	# Elixir Flask icons [H]
	var fx: float = bx
	var fy: float = by + 32.0
	var flask_tex: Texture2D = _get_icon("elixir_flask")
	for i in range(RunState.flask_max):
		var full: bool = i < RunState.flask_charges
		var r_flask: Rect2 = Rect2(fx + float(i) * 32.0, fy, 28, 28)
		if flask_tex:
			c.draw_texture_rect(flask_tex, r_flask, false, Color.WHITE if full else Color(0.32, 0.36, 0.38, 0.55))
		else:
			var fc: Color = Color(0.35, 0.98, 0.58) if full else Color(0.20, 0.25, 0.24)
			c.draw_rect(Rect2(fx + float(i) * 28.0, fy + 2.0, 20, 24), fc)
	var flask_lbl: String = "[H] Elixir Flask"
	c.draw_string_outline(font, Vector2(fx + float(RunState.flask_max) * 32.0 + 8.0, fy + 20.0), flask_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, outline_dark)
	c.draw_string(font, Vector2(fx + float(RunState.flask_max) * 32.0 + 8.0, fy + 20.0), flask_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.98, 0.86))

	# Sativa / Indica / Hybrid Scroll Counters
	var sx: float = bx
	var sy: float = fy + 36.0
	var stat_list: Array[int] = [GameData.StatType.SATIVA, GameData.StatType.INDICA, GameData.StatType.HYBRID]
	for idx in range(stat_list.size()):
		var st: int = stat_list[idx]
		var meta: Dictionary = GameData.STAT_META[st]
		var col: Color = meta["color"]
		var lvl: int = int(RunState.stat_levels.get(st, 1))
		var rx: float = sx + float(idx) * 102.0
		c.draw_rect(Rect2(rx, sy, 92, 28), Color(0.06, 0.09, 0.10, 0.88))
		c.draw_rect(Rect2(rx, sy, 92, 28), col, false, 2.0)
		var slbl: String = "%s  %d" % [meta["short"], lvl]
		c.draw_string_outline(font, Vector2(rx + 10, sy + 20), slbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, outline_dark)
		c.draw_string(font, Vector2(rx + 10, sy + 20), slbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)

	# Currency (with Trichome & Gold Coin sprites!) + Flawless Kill Streak + Curse + Active Mutations + 3 BC Malaise
	var cy: float = sy + 36.0
	var tri_tex: Texture2D = _get_icon("trichome_cell")
	var coin_tex: Texture2D = _get_icon("gold_coin")
	var cur_x: float = bx
	if tri_tex:
		c.draw_texture_rect(tri_tex, Rect2(cur_x, cy - 2, 20, 20), false, Color.WHITE)
		cur_x += 23.0
	var tri_str: String = "Trichomes: %d" % RunState.trichomes
	c.draw_string_outline(font, Vector2(cur_x, cy + 14), tri_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, outline_dark)
	c.draw_string(font, Vector2(cur_x, cy + 14), tri_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.54, 0.98, 0.88))
	cur_x += 126.0
	if coin_tex:
		c.draw_texture_rect(coin_tex, Rect2(cur_x, cy - 1, 19, 19), false, Color.WHITE)
		cur_x += 22.0
	var gold_str: String = "Gold: %d   Streak: %d" % [RunState.gold, RunState.no_hit_streak]
	c.draw_string_outline(font, Vector2(cur_x, cy + 14), gold_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, outline_dark)
	c.draw_string(font, Vector2(cur_x, cy + 14), gold_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.98, 0.88, 0.44))

	var next_y: float = cy + 24.0
	if RunState.curse_remaining > 0:
		var curse_str: String = "CURSED! %d kills to lift (1-HIT FATAL)" % RunState.curse_remaining
		c.draw_rect(Rect2(bx - 4, next_y, 326, 24), Color(0.14, 0.03, 0.18, 0.88))
		c.draw_string_outline(font, Vector2(bx + 4, next_y + 17), curse_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, outline_dark)
		c.draw_string(font, Vector2(bx + 4, next_y + 17), curse_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.98, 0.42, 0.92))
		next_y += 28.0

	# Active Mutation Badges (up to 3 pills)
	if MutationSystem and not MutationSystem.active_mutations.is_empty():
		var mx: float = bx
		for raw_mid in MutationSystem.active_mutations:
			var mid: String = str(raw_mid)
			var mdata: Dictionary = MutationSystem.get_mutation_data(mid)
			var mcol: Color = mdata.get("color", Color(0.85, 0.95, 0.9))
			var mname: String = str(mdata.get("name", mid)).substr(0, 14)
			var pw: float = 114.0
			c.draw_rect(Rect2(mx, next_y, pw, 22), Color(0.06, 0.08, 0.10, 0.88))
			c.draw_rect(Rect2(mx, next_y, pw, 22), mcol, false, 1.8)
			c.draw_string(font, Vector2(mx + 6, next_y + 15), mname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, mcol)
			mx += pw + 6.0
		next_y += 28.0

	# 3 BC Blight Malaise Gauge
	if RunState.active_boss_cells >= 3:
		var mfrac: float = clampf(RunState.malaise / 100.0, 0.0, 1.0)
		c.draw_rect(Rect2(bx - 2, next_y, 244, 18), Color(0.08, 0.03, 0.10, 0.90))
		c.draw_rect(Rect2(bx, next_y + 2, 240.0 * mfrac, 14), Color(0.86, 0.24, 0.92))
		c.draw_rect(Rect2(bx, next_y + 2, 240.0, 14), Color(0.98, 0.56, 1.0, 0.75), false, 1.5)
		var mlbl: String = "BLIGHT MALAISE %d%%" % int(round(RunState.malaise))
		c.draw_string_outline(font, Vector2(bx + 8, next_y + 13), mlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 2, outline_dark)
		c.draw_string(font, Vector2(bx + 8, next_y + 13), mlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.88, 1.0))

	# Speedrun timer + Boss Terpene Cell badge top-center
	var mins: int = int(RunState.run_time) / 60
	var secs: int = int(RunState.run_time) % 60
	var t_str: String = "%02d:%02d%s" % [mins, secs, " [PAUSED]" if RunState.in_greenhouse else ""]
	c.draw_string_outline(font, Vector2(530, 32), t_str, HORIZONTAL_ALIGNMENT_CENTER, 220, 18, 4, outline_dark)
	c.draw_string(font, Vector2(530, 32), t_str, HORIZONTAL_ALIGNMENT_CENTER, 220, 18, Color(0.92, 0.96, 0.92, 0.95))

	var bc_cfg: Dictionary = RunState.get_bc_config()
	var bc_str: String = str(bc_cfg.get("name", "0 BC"))
	var bc_col: Color = Color(0.98, 0.44, 0.94) if RunState.active_boss_cells > 0 else Color(0.66, 0.92, 0.76)
	var bc_tex: Texture2D = _get_icon("boss_terpene_cell")
	if bc_tex:
		c.draw_texture_rect(bc_tex, Rect2(552, 38, 18, 18), false, Color.WHITE if RunState.active_boss_cells > 0 else Color(0.75, 0.95, 0.85, 0.82))
	c.draw_string_outline(font, Vector2(530, 52), bc_str, HORIZONTAL_ALIGNMENT_CENTER, 220, 13, 3, outline_dark)
	c.draw_string(font, Vector2(530, 52), bc_str, HORIZONTAL_ALIGNMENT_CENTER, 220, 13, bc_col)

	# === BOTTOM-LEFT: DEAD CELLS WEAPONS, SKILLS & FADED 5TH BACKPACK SLOT ===
	var slot_y: float = 626.0
	var slot_w: float = 186.0
	var slot_h: float = 76.0
	var slots: Array[Dictionary] = [
		{"key": "J / LMB", "item": RunState.primary_weapon, "cd": 0.0, "max": 1.0},
		{"key": "K / RMB", "item": RunState.secondary_weapon, "cd": 0.0, "max": 1.0},
		{"key": "Q", "item": RunState.skill_1, "cd": _cd1, "max": _max1},
		{"key": "E", "item": RunState.skill_2, "cd": _cd2, "max": _max2},
	]
	for i in range(slots.size()):
		var sl: Dictionary = slots[i]
		var it: Dictionary = sl["item"]
		var x: float = 22.0 + float(i) * (slot_w + 8.0)
		var col: Color = it.get("rarity_color", it.get("color", Color.WHITE))
		c.draw_rect(Rect2(x, slot_y, slot_w, slot_h), Color(0.05, 0.08, 0.09, 0.92))
		c.draw_rect(Rect2(x, slot_y, slot_w, slot_h), col, false, 2.2)

		var icon_tex: Texture2D = _get_icon(str(it.get("id", "")))
		if icon_tex:
			c.draw_texture_rect(icon_tex, Rect2(x + 8, slot_y + 12, 50, 50), false, Color.WHITE)

		if float(sl["cd"]) > 0.0:
			var frac: float = clampf(float(sl["cd"]) / maxf(0.01, float(sl["max"])), 0.0, 1.0)
			c.draw_rect(Rect2(x + 2, slot_y + 2 + (slot_h - 4.0) * (1.0 - frac), slot_w - 4.0, (slot_h - 4.0) * frac), Color(0.02, 0.02, 0.04, 0.72))

		var tx: float = x + 64.0
		var k_str: String = "[%s]%s" % [sl["key"], " CLR" if bool(it.get("colorless", false)) else ""]
		c.draw_string(font, Vector2(tx, slot_y + 20), k_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
		var iname: String = str(it.get("name", "")).substr(0, 14)
		c.draw_string(font, Vector2(tx, slot_y + 40), iname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		if float(sl["cd"]) > 0.0:
			c.draw_string(font, Vector2(tx, slot_y + 60), "%.1fs" % float(sl["cd"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.85, 0.35))
		else:
			var r_str: String = str(it.get("rarity", "Common"))
			var r_badge: String = " S" if r_str.begins_with("Leg") else (" ++" if r_str.begins_with("Rare") else (" +" if r_str.begins_with("Unc") else ""))
			c.draw_string(font, Vector2(tx, slot_y + 60), "Lv.%d%s" % [int(it.get("tier", 1)), r_badge], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

	# Faded 5th Backpack Slot ([B] Swap)
	var bp_x: float = 800.0
	var bp_w: float = 162.0
	var bp_it: Dictionary = RunState.backpack_item
	var bp_col: Color = Color(0.54, 0.86, 0.98, 0.76)
	c.draw_rect(Rect2(bp_x, slot_y, bp_w, slot_h), Color(0.05, 0.08, 0.11, 0.74))
	c.draw_rect(Rect2(bp_x, slot_y, bp_w, slot_h), bp_col, false, 1.8)
	if not bp_it.is_empty():
		var bp_icon: Texture2D = _get_icon(str(bp_it.get("id", "")))
		if bp_icon:
			c.draw_texture_rect(bp_icon, Rect2(bp_x + 6, slot_y + 15, 44, 44), false, Color(1.0, 1.0, 1.0, 0.82))
		c.draw_string(font, Vector2(bp_x + 56, slot_y + 20), "[B] BACKPACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, bp_col)
		c.draw_string(font, Vector2(bp_x + 56, slot_y + 40), str(bp_it.get("name", "")).substr(0, 12), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.90, 0.95, 1.0, 0.88))
		var bp_sub: String = "Roll-Parry!" if (RunState.has_shield_in_backpack() and MutationSystem and MutationSystem.has_mutation("resin_shell")) else ("Lv.%d Stowed" % int(bp_it.get("tier", 1)))
		var bp_sub_col: Color = Color(0.76, 0.50, 1.0) if bp_sub == "Roll-Parry!" else Color(0.70, 0.84, 0.92, 0.85)
		c.draw_string(font, Vector2(bp_x + 56, slot_y + 60), bp_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, bp_sub_col)
	else:
		c.draw_string(font, Vector2(bp_x + 12, slot_y + 34), "[B] BACKPACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, bp_col)
		c.draw_string(font, Vector2(bp_x + 12, slot_y + 54), "Empty", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.65, 0.72, 0.76, 0.75))

	# Controls hint bottom-right inside compact 2-line dark pill (zero overlap)
	c.draw_rect(Rect2(972, 654, 290, 48), Color(0.04, 0.06, 0.07, 0.84))
	c.draw_string(font, Vector2(980, 673), "WASD:Move  Space:Jump/2x  Shift:Roll", HORIZONTAL_ALIGNMENT_LEFT, 276, 11, Color(0.84, 0.92, 0.86, 0.95))
	c.draw_string(font, Vector2(980, 693), "S+Space:Slam  F:Use  B:Bag  G:Recycle  M:Map", HORIZONTAL_ALIGNMENT_LEFT, 276, 11, Color(0.76, 0.90, 0.94, 0.95))

	# === BOSS / MID-BOSS HEALTH BAR (Consistent Top-Center Below Timer) ===
	if _boss_max > 0 and _boss_hp > 0:
		var bbar_w: float = 480.0
		var bbar_x: float = (1280.0 - bbar_w) * 0.5
		var bbar_y: float = 78.0
		c.draw_rect(Rect2(bbar_x - 3, bbar_y - 3, bbar_w + 6, 24), Color(0.05, 0.03, 0.07, 0.94))
		var bfrac: float = clampf(float(_boss_hp) / float(_boss_max), 0.0, 1.0)
		c.draw_rect(Rect2(bbar_x, bbar_y, bbar_w * bfrac, 18), Color(0.92, 0.24, 0.56))
		c.draw_rect(Rect2(bbar_x, bbar_y, bbar_w, 18), Color(1.0, 0.84, 0.34, 0.85), false, 2.0)
		c.draw_string_outline(font, Vector2(bbar_x, bbar_y - 6), _boss_name, HORIZONTAL_ALIGNMENT_CENTER, bbar_w, 16, 4, outline_dark)
		c.draw_string(font, Vector2(bbar_x, bbar_y - 6), _boss_name, HORIZONTAL_ALIGNMENT_CENTER, bbar_w, 16, Color(1.0, 0.88, 0.36))
		var bhp_txt: String = "%d / %d" % [_boss_hp, _boss_max]
		c.draw_string_outline(font, Vector2(bbar_x, bbar_y + 14), bhp_txt, HORIZONTAL_ALIGNMENT_CENTER, bbar_w, 12, 3, outline_dark)
		c.draw_string(font, Vector2(bbar_x, bbar_y + 14), bhp_txt, HORIZONTAL_ALIGNMENT_CENTER, bbar_w, 12, Color.WHITE)

	# === TOP-RIGHT: LIVE DEAD CELLS MINIMAP ===
	_draw_minimap(c, font)


func open_skill_slot_modal(gear: Dictionary, pickup_node: Node) -> void:
	_clear_modal()
	var gname: String = "[%s] %s (Lv.%d)" % [str(gear.get("rarity", "Common")), str(gear.get("name", "Skill")), int(gear.get("tier", 1))]
	_add_modal_header("EQUIP SKILL: %s" % gname, "Choose which active skill slot to replace, or recycle for Gold:")

	var s1_name: String = "%s (Lv.%d)" % [str(RunState.skill_1.get("name", "Empty")), int(RunState.skill_1.get("tier", 1))]
	var btn_q: Button = _make_styled_button("Replace [Q]: %s" % s1_name, Color(0.98, 0.84, 0.32))
	btn_q.pressed.connect(func() -> void:
		RunState.equip_item(gear, 1)
		SoundFX.play("scroll", -4.0)
		if is_instance_valid(pickup_node):
			pickup_node.queue_free()
		_close_modal()
	)
	_modal_vbox.add_child(btn_q)

	var s2_name: String = "%s (Lv.%d)" % [str(RunState.skill_2.get("name", "Empty")), int(RunState.skill_2.get("tier", 1))]
	var btn_e: Button = _make_styled_button("Replace [E]: %s" % s2_name, Color(0.40, 0.96, 0.62))
	btn_e.pressed.connect(func() -> void:
		RunState.equip_item(gear, 2)
		SoundFX.play("scroll", -4.0)
		if is_instance_valid(pickup_node):
			pickup_node.queue_free()
		_close_modal()
	)
	_modal_vbox.add_child(btn_e)

	var rval: int = RunState.get_recycle_gold_value(gear)
	var btn_rec: Button = _make_styled_button("Recycle for +%d Gold" % rval, Color(1.0, 0.82, 0.28))
	btn_rec.pressed.connect(func() -> void:
		RunState.recycle_item(gear)
		SoundFX.play("coin", -4.0)
		if is_instance_valid(pickup_node):
			pickup_node.queue_free()
		_close_modal()
	)
	_modal_vbox.add_child(btn_rec)

	var btn_cancel: Button = _make_styled_button("Leave on Ground", Color(0.70, 0.74, 0.78))
	btn_cancel.pressed.connect(_close_modal)
	_modal_vbox.add_child(btn_cancel)
	_modal_backdrop.visible = true


func _draw_minimap(c: Control, font: Font) -> void:
	if not world_ref or world_ref.level_data.is_empty():
		return
	var rooms: Dictionary = world_ref.level_data["rooms"]
	var tiles: PackedInt32Array = world_ref.level_data.get("tiles", PackedInt32Array())
	var w_tiles: int = int(world_ref.level_data.get("width_tiles", 0))
	var h_tiles: int = int(world_ref.level_data.get("height_tiles", 0))
	if w_tiles <= 0 or h_tiles <= 0 or tiles.is_empty():
		return

	var map_w: float = 640.0 if _map_expanded else 248.0
	var map_h: float = 360.0 if _map_expanded else 148.0
	var ox: float = (1280.0 - map_w) * 0.5 if _map_expanded else (1280.0 - map_w - 18.0)
	var oy: float = 132.0 if _map_expanded else 18.0

	c.draw_rect(Rect2(ox, oy, map_w, map_h), Color(0.08, 0.11, 0.17, 0.94))
	c.draw_rect(Rect2(ox, oy, map_w, map_h), Color(0.42, 0.86, 0.62, 0.88), false, 2.0)

	var foot_h: float = 46.0 if _map_expanded else 24.0
	var pad: float = 18.0 if _map_expanded else 10.0
	var avail_w: float = map_w - pad * 2.0
	var avail_h: float = map_h - pad - foot_h
	var t_px: float = minf(avail_w / float(w_tiles), avail_h / float(h_tiles))
	t_px = maxf(1.2, minf(t_px, 4.2 if _map_expanded else 2.2))
	var draw_w: float = float(w_tiles) * t_px
	var draw_h: float = float(h_tiles) * t_px
	var base_x: float = ox + (map_w - draw_w) * 0.5
	var base_y: float = oy + pad * 0.6 + (avail_h - draw_h) * 0.5

	# Pass 1: Draw carved tile silhouettes per room (Dead Cells crisp blue/themed halls + white wall borders!)
	var step_t: int = 1 if _map_expanded or w_tiles <= 140 else 2
	for pos in rooms.keys():
		var rnode: Dictionary = rooms[pos]
		var discovered: bool = bool(rnode.get("discovered", false))
		var rtype: String = str(rnode["type"])
		var o_tile: Vector2i = rnode["tile_origin"]
		var fill_col: Color = Color(0.20, 0.34, 0.68, 0.95) if discovered else Color(0.14, 0.20, 0.32, 0.34)
		var plat_col: Color = Color(0.56, 0.64, 0.94, 0.92) if discovered else Color(0.26, 0.34, 0.48, 0.32)
		if discovered:
			match rtype:
				"start":
					fill_col = Color(0.24, 0.66, 0.48, 0.96)
				"treasure", "chest_alcove", "scroll_shrine":
					fill_col = Color(0.76, 0.58, 0.16, 0.96)
				"ldtk_secret", "secret_alcove":
					fill_col = Color(0.16, 0.66, 0.68, 0.96)
				"cursed":
					fill_col = Color(0.62, 0.24, 0.78, 0.96)
				"shop":
					fill_col = Color(0.20, 0.58, 0.78, 0.96)
				"midboss":
					fill_col = Color(0.74, 0.24, 0.52, 0.96)
				"exit", "boss":
					fill_col = Color(0.76, 0.22, 0.28, 0.96)
		elif rtype == "ldtk_secret" or rtype == "secret_alcove":
			fill_col = Color(0.16, 0.56, 0.58, 0.32)

		var rw_t: int = w_tiles if rtype == "greenhouse" else BiomeGenerator.ROOM_W
		var rh_t: int = h_tiles if rtype == "greenhouse" else BiomeGenerator.ROOM_H
		for ty in range(0, rh_t, step_t):
			for tx in range(0, rw_t, step_t):
				var gx: int = o_tile.x + tx
				var gy: int = o_tile.y + ty
				var tv: int = tiles[gy * w_tiles + gx]
				var px: float = base_x + float(gx) * t_px
				var py: float = base_y + float(gy) * t_px
				var sz: float = t_px * float(step_t) + 0.4
				if tv == BiomeGenerator.Tile.SOLID:
					if not discovered:
						continue
					# Crisp white architectural border if adjacent to open air!
					var adj_open: bool = false
					if gx > 0 and tiles[gy * w_tiles + (gx - 1)] != BiomeGenerator.Tile.SOLID:
						adj_open = true
					elif gx + 1 < w_tiles and tiles[gy * w_tiles + (gx + 1)] != BiomeGenerator.Tile.SOLID:
						adj_open = true
					elif gy > 0 and tiles[(gy - 1) * w_tiles + gx] != BiomeGenerator.Tile.SOLID:
						adj_open = true
					elif gy + 1 < h_tiles and tiles[(gy + 1) * w_tiles + gx] != BiomeGenerator.Tile.SOLID:
						adj_open = true
					if adj_open:
						c.draw_rect(Rect2(px, py, sz, sz), Color(0.92, 0.96, 1.0, 0.95))
				elif tv == BiomeGenerator.Tile.PLATFORM:
					c.draw_rect(Rect2(px, py, sz, sz), plat_col)
				else:
					c.draw_rect(Rect2(px, py, sz, sz), fill_col)

		# Expanded [M] room-type badge centered in discovered special rooms
		if _map_expanded and (discovered or rtype == "ldtk_secret" or rtype == "secret_alcove"):
			var tag: String = ""
			match rtype:
				"start":
					tag = "S"
				"treasure", "chest_alcove", "scroll_shrine":
					tag = "*"
				"ldtk_secret", "secret_alcove":
					tag = "+"
				"cursed":
					tag = "!"
				"shop":
					tag = "$"
				"midboss":
					tag = "M"
				"exit":
					tag = "E"
				"boss":
					tag = "B"
			if tag != "":
				var bpos: Vector2 = Vector2(
					base_x + (float(o_tile.x) + float(BiomeGenerator.ROOM_W) * 0.5) * t_px - 4.0,
					base_y + (float(o_tile.y) + float(BiomeGenerator.ROOM_H) * 0.62) * t_px
				)
				c.draw_string_outline(font, bpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0.04, 0.06, 0.10, 0.95))
				c.draw_string(font, bpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

	# Exact tile-accurate live player dot
	if world_ref.player and is_instance_valid(world_ref.player):
		var p_tx: float = world_ref.player.global_position.x / float(GameData.TILE_SIZE)
		var p_ty: float = (world_ref.player.global_position.y - 12.0) / float(GameData.TILE_SIZE)
		var pdot: Vector2 = Vector2(base_x + p_tx * t_px, base_y + p_ty * t_px)
		c.draw_circle(pdot, 5.2 if _map_expanded else 3.8, Color(0.05, 0.09, 0.14))
		c.draw_circle(pdot, 3.8 if _map_expanded else 2.6, Color(0.42, 1.0, 0.68))

	if _map_expanded:
		c.draw_string(font, Vector2(ox + 14, oy + map_h - 26), "S:Start  *:Chest/Scroll  $:Shop  +:Secret  !:Curse  E/B:Exit/Boss", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.84, 0.94, 0.98))
	c.draw_string(font, Vector2(ox + 12, oy + map_h - 8), "[M] Close Map" if _map_expanded else "[M] Biome Map", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.80, 0.96, 0.92))
