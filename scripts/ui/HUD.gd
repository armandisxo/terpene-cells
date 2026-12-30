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


func bind_world(world: Node) -> void:
	world_ref = world
	if world.player and world.player.has_signal("skill_cooldowns_updated"):
		world.player.skill_cooldowns_updated.connect(_on_cooldowns_updated)
	world.biome_banner_requested.connect(show_biome_banner)
	world.boss_bar_updated.connect(_on_boss_bar_updated)
	world.request_scroll_modal.connect(open_scroll_modal)
	world.request_shop_modal.connect(open_shop_modal)
	world.request_cultivator_modal.connect(open_cultivator_modal)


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
	_modal_panel.offset_left = -390
	_modal_panel.offset_right = 390
	_modal_panel.offset_top = -240
	_modal_panel.offset_bottom = 240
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


func open_scroll_modal() -> void:
	_clear_modal()
	_add_modal_header("TERPENE SCROLL OF POWER", "Choose one landrace stat to amplify:")

	for st in [GameData.StatType.SATIVA, GameData.StatType.INDICA, GameData.StatType.HYBRID]:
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


func open_shop_modal(tier: int) -> void:
	_clear_modal()
	_shop_stock = [
		RunState.roll_loot_weapon(tier, "primary"),
		RunState.roll_loot_weapon(tier, "secondary"),
		RunState.roll_loot_skill(tier),
	]
	_add_modal_header("GLOBAL APOTHECARY  (Gold: %d)" % RunState.gold, "Spend Gold on higher-tier regional gear or herbal tonic:")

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
			btn.custom_minimum_size = Vector2(0, 56)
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

	var heal_btn: Button = _make_styled_button("Herbal Tonic (+50% HP) — 75 Gold", Color(0.40, 0.98, 0.56))
	var ftex: Texture2D = _get_icon("elixir_flask")
	if ftex:
		heal_btn.icon = ftex
		heal_btn.expand_icon = true
		heal_btn.custom_minimum_size = Vector2(0, 48)
	heal_btn.pressed.connect(func() -> void:
		if RunState.spend_gold(75):
			SoundFX.play("heal", -3.0)
			RunState.heal(int(round(float(RunState.max_hp) * 0.5)))
			heal_btn.disabled = true
		else:
			SoundFX.play("hurt", -8.0)
	)
	_modal_vbox.add_child(heal_btn)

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

	# Currency + Flawless Kill Streak + Curse + Timer
	var cy: float = sy + 36.0
	var stats_line: String = "Trichomes: %d    Gold: %d    Streak: %d" % [RunState.trichomes, RunState.gold, RunState.no_hit_streak]
	c.draw_string_outline(font, Vector2(bx, cy + 14), stats_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, outline_dark)
	c.draw_string(font, Vector2(bx, cy + 14), stats_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.92, 0.98, 0.88))
	if RunState.curse_remaining > 0:
		var curse_str: String = "CURSED! %d kills to lift (1-HIT FATAL)" % RunState.curse_remaining
		c.draw_rect(Rect2(bx - 4, cy + 20, 326, 24), Color(0.14, 0.03, 0.18, 0.88))
		c.draw_string_outline(font, Vector2(bx + 4, cy + 37), curse_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, outline_dark)
		c.draw_string(font, Vector2(bx + 4, cy + 37), curse_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.98, 0.42, 0.92))

	# Speedrun timer top-center
	var mins: int = int(RunState.run_time) / 60
	var secs: int = int(RunState.run_time) % 60
	var t_str: String = "%02d:%02d" % [mins, secs]
	c.draw_string_outline(font, Vector2(560, 34), t_str, HORIZONTAL_ALIGNMENT_CENTER, 160, 18, 4, outline_dark)
	c.draw_string(font, Vector2(560, 34), t_str, HORIZONTAL_ALIGNMENT_CENTER, 160, 18, Color(0.92, 0.96, 0.92, 0.95))

	# === BOTTOM-LEFT: DEAD CELLS WEAPONS & SKILLS HOTBAR (FULL READABLE NAMES) ===
	var slot_y: float = 626.0
	var slot_w: float = 194.0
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
		var x: float = 22.0 + float(i) * (slot_w + 12.0)
		var col: Color = it.get("rarity_color", it.get("color", Color.WHITE))
		c.draw_rect(Rect2(x, slot_y, slot_w, slot_h), Color(0.05, 0.08, 0.09, 0.92))
		c.draw_rect(Rect2(x, slot_y, slot_w, slot_h), col, false, 2.2)

		var icon_tex: Texture2D = _get_icon(str(it.get("id", "")))
		if icon_tex:
			c.draw_texture_rect(icon_tex, Rect2(x + 8, slot_y + 12, 52, 52), false, Color.WHITE)

		if float(sl["cd"]) > 0.0:
			var frac: float = clampf(float(sl["cd"]) / maxf(0.01, float(sl["max"])), 0.0, 1.0)
			c.draw_rect(Rect2(x + 2, slot_y + 2 + (slot_h - 4.0) * (1.0 - frac), slot_w - 4.0, (slot_h - 4.0) * frac), Color(0.02, 0.02, 0.04, 0.72))

		var tx: float = x + 66.0
		var k_str: String = "[%s]" % sl["key"]
		c.draw_string(font, Vector2(tx, slot_y + 20), k_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		var iname: String = str(it.get("name", "")).substr(0, 15)
		c.draw_string(font, Vector2(tx, slot_y + 40), iname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		if float(sl["cd"]) > 0.0:
			c.draw_string(font, Vector2(tx, slot_y + 60), "%.1fs" % float(sl["cd"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.85, 0.35))
		else:
			var r_str: String = str(it.get("rarity", "Common"))
			var r_badge: String = " S" if r_str.begins_with("Leg") else (" ++" if r_str.begins_with("Rare") else (" +" if r_str.begins_with("Unc") else ""))
			c.draw_string(font, Vector2(tx, slot_y + 60), "Lv.%d%s" % [int(it.get("tier", 1)), r_badge], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

	# Controls hint bottom-right inside dark pill
	var hint_str: String = "WASD:Move  Space:Jump/2x  S+Space:Slam  Shift:Roll  F:Use  M:Map"
	c.draw_rect(Rect2(852, 676, 412, 26), Color(0.04, 0.06, 0.07, 0.82))
	c.draw_string(font, Vector2(858, 694), hint_str, HORIZONTAL_ALIGNMENT_RIGHT, 400, 12, Color(0.84, 0.92, 0.86, 0.95))

	# === BOSS / MID-BOSS HEALTH BAR ===
	if _boss_max > 0 and _boss_hp > 0:
		var bbar_w: float = 540.0
		var bbar_x: float = (1280.0 - bbar_w) * 0.5
		var bbar_y: float = 576.0
		c.draw_rect(Rect2(bbar_x - 3, bbar_y - 3, bbar_w + 6, 24), Color(0.05, 0.03, 0.07, 0.94))
		var bfrac: float = clampf(float(_boss_hp) / float(_boss_max), 0.0, 1.0)
		c.draw_rect(Rect2(bbar_x, bbar_y, bbar_w * bfrac, 18), Color(0.92, 0.24, 0.56))
		c.draw_rect(Rect2(bbar_x, bbar_y, bbar_w, 18), Color(1.0, 0.84, 0.34, 0.85), false, 2.0)
		c.draw_string_outline(font, Vector2(bbar_x, bbar_y - 8), _boss_name, HORIZONTAL_ALIGNMENT_CENTER, bbar_w, 18, 4, outline_dark)
		c.draw_string(font, Vector2(bbar_x, bbar_y - 8), _boss_name, HORIZONTAL_ALIGNMENT_CENTER, bbar_w, 18, Color(1.0, 0.88, 0.36))

	# === TOP-RIGHT: LIVE DEAD CELLS MINIMAP ===
	_draw_minimap(c, font)


func _draw_minimap(c: Control, font: Font) -> void:
	if not world_ref or world_ref.level_data.is_empty():
		return
	var rooms: Dictionary = world_ref.level_data["rooms"]
	var min_r: Vector2i = world_ref.level_data["min_room"]
	var cell_w: float = 44.0 if _map_expanded else 26.0
	var cell_h: float = 28.0 if _map_expanded else 16.0
	var map_w: float = 420.0 if _map_expanded else 224.0
	var map_h: float = 256.0 if _map_expanded else 136.0
	var ox: float = 1280.0 - map_w - 18.0
	var oy: float = 18.0

	c.draw_rect(Rect2(ox, oy, map_w, map_h), Color(0.04, 0.06, 0.06, 0.86))
	c.draw_rect(Rect2(ox, oy, map_w, map_h), Color(0.38, 0.86, 0.54, 0.85), false, 2.0)

	for pos in rooms.keys():
		var rnode: Dictionary = rooms[pos]
		var discovered: bool = bool(rnode.get("discovered", false))
		var rtype: String = str(rnode["type"])
		var rx: float = ox + 20.0 + float(pos.x - min_r.x) * (cell_w + 5.0)
		var ry: float = oy + 22.0 + float(pos.y - min_r.y) * (cell_h + 5.0)
		if rx + cell_w > ox + map_w - 8.0 or ry + cell_h > oy + map_h - 24.0:
			continue

		var col: Color = Color(0.24, 0.44, 0.34, 0.88) if discovered else Color(0.14, 0.18, 0.18, 0.48)
		if discovered:
			match rtype:
				"start":
					col = Color(0.36, 0.86, 0.54)
				"treasure", "scroll_shrine":
					col = Color(0.98, 0.82, 0.24)
				"ldtk_secret":
					col = Color(0.24, 0.96, 0.88)
				"cursed":
					col = Color(0.84, 0.30, 0.94)
				"shop":
					col = Color(0.32, 0.82, 0.96)
				"midboss":
					col = Color(0.96, 0.38, 0.72)
				"exit", "boss":
					col = Color(0.96, 0.32, 0.36)
		c.draw_rect(Rect2(rx, ry, cell_w, cell_h), col)

		# Player indicator dot
		if world_ref.player and is_instance_valid(world_ref.player):
			var wr: Rect2 = rnode["world_rect"]
			if wr.has_point(world_ref.player.global_position):
				c.draw_circle(Vector2(rx + cell_w * 0.5, ry + cell_h * 0.5), 4.5, Color.WHITE)

	c.draw_string(font, Vector2(ox + 10, oy + map_h - 8), "[M] Biome Map", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.80, 0.96, 0.86))
