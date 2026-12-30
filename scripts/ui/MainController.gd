extends Control
## Langrisser V-Inspired Mobile-First 9:16 Complete Roguelite Controller
## Clean 3-Zone Battle Layout: Top 2D Painted Battlefield Stage + Middle 16-Slot Illustrated Wheel + Bottom Thumb Controls
## Visual Card-Based Lobby, Expedition Map, Reward Draft, Shop, Camp & Settlement.

@onready var engine: ATBBattleEngine = $ATBBattleEngine
@onready var vfx_layer: VFXLayer = $VFXLayer
@onready var left_sidebar: PanelContainer = $SafeArea/Columns/LeftSidebar
@onready var center_machine: PanelContainer = $SafeArea/Columns/CenterMachine
@onready var right_sidebar: PanelContainer = $SafeArea/Columns/RightSidebar

var run_mgr: RunManager = RunManager.new()
var screen_mode: String = "lobby" # "lobby" | "map" | "battle" | "reward" | "shop" | "camp" | "result"
var lobby_tab: String = "talents" # "talents" | "equip" | "gadgets" | "units" | "machine"
var run_won_flag: bool = false
var status_toast: String = ""

# Root & Backdrop
var screen_stack: Control
var bg_tex_rect: TextureRect
var bg_tint: ColorRect
var lobby_view: VBoxContainer
var lobby_header_lbl: Label
var lobby_branch_lbl: Label
var lobby_content: VBoxContainer
var lobby_tab_btns: Dictionary = {}
var lobby_diff_btns: Dictionary = {}
var map_view: VBoxContainer
var battle_view: VBoxContainer
var overlay_view: VBoxContainer

# Battle UI Refs
var hud_label: Label
var castle_hp_bar: ProgressBar
var coin_bar: ProgressBar
var fever_bar: ProgressBar
var master_atb_bar: ProgressBar
var banner_label: Label
var altar_branch_lbl: Label
var enemies_box: VBoxContainer
var army_grid: GridContainer
var wheel_cells: Array[Dictionary] = [] # { "panel": PanelContainer, "tex": TextureRect, "name": Label, "tag": Label, "freeze": ColorRect }
var gadget_row: HBoxContainer
var gadget_buttons: Dictionary = {}
var hilo_bar: HBoxContainer
var fever_btn: Button
var spin_btn: Button
var log_label: RichTextLabel
var pause_btn: Button
var speed_btn: Button
var enemy_atb_bars: Array = []
var ally_atb_bars: Array = []

const SLOT_SHORT := {
	"shield_guard": "重裝盾兵", "paladin": "聖殿騎士", "archer": "精靈弓手", "assassin": "暗影刺客",
	"pyro_mage": "烈焰法師", "cleric": "聖光牧師", "venom_ranger": "淬毒遊俠", "dragon_rider": "聖龍騎士",
	"hero_art": "聖劍奧義", "blank_gear": "齒輪空轉", "lucky_train": "星運送燈",
	"war_horn": "進軍號角", "supply_crate": "王國補給", "boss_bomb": "魔軍炸彈"
}

const GADGET_SHORT := {
	"step_back": "⏪後1格", "step_fwd": "⏩前1格", "hi_lo": "🎲比大小",
	"echo_copy": "⚡再召", "emp_defuse": "🧲拆彈", "time_freeze": "❄️凍結",
	"wheel_shuffle": "🌀重洗", "hero_lock": "🎯直達"
}

func _ready() -> void:
	theme = ArcadeTheme.build_theme()
	center_machine.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#080d1c"), Color("#cfa348"), 0, 0, 0))
	_build_root_views()
	engine.state_changed.connect(_refresh_battle_ui)
	engine.battle_log.connect(_append_log)
	engine.vfx_requested.connect(func(t, p): vfx_layer.play_vfx(t, p, center_machine))
	engine.battle_ended.connect(_on_battle_ended)
	SaveManager.meta_changed.connect(_on_meta_changed)
	_switch_screen("lobby")

func _process(_delta: float) -> void:
	if screen_mode != "battle" or engine.enemies.is_empty():
		return
	coin_bar.value = engine.coin_frac * 100.0
	master_atb_bar.value = engine.master_atb
	for i: int in range(mini(enemy_atb_bars.size(), engine.enemies.size())):
		var bar = enemy_atb_bars[i]
		if is_instance_valid(bar):
			bar.value = float(engine.enemies[i]["atb"])
	for i: int in range(mini(ally_atb_bars.size(), engine.army.size())):
		var bar = ally_atb_bars[i]
		if is_instance_valid(bar):
			bar.value = float(engine.army[i]["atb"])
	_update_live_spin_btn()

func _build_root_views() -> void:
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	right_sidebar.add_child(log_label)

	screen_stack = Control.new()
	screen_stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	center_machine.add_child(screen_stack)

	# Full-bleed Royal Castle Hall backdrop
	bg_tex_rect = TextureRect.new()
	bg_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex_rect.texture = ArcadeTheme.get_art("bg_lobby")
	screen_stack.add_child(bg_tex_rect)

	bg_tint = ColorRect.new()
	bg_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tint.color = Color(0.03, 0.05, 0.12, 0.62)
	bg_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_stack.add_child(bg_tint)

	lobby_view = _make_padded_vbox(10)
	map_view = _make_padded_vbox(14)
	battle_view = _make_padded_vbox(6)
	overlay_view = _make_padded_vbox(14)

	_build_lobby_shell()
	_build_battle_ui()

func _make_padded_vbox(pad: int) -> VBoxContainer:
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.add_theme_constant_override("margin_left", pad)
	mc.add_theme_constant_override("margin_right", pad)
	mc.add_theme_constant_override("margin_top", pad)
	mc.add_theme_constant_override("margin_bottom", pad)
	mc.visible = false
	screen_stack.add_child(mc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	mc.add_child(vb)
	return vb

func _set_view_visible(vb: VBoxContainer, vis: bool) -> void:
	vb.get_parent().visible = vis

func _switch_screen(target: String) -> void:
	screen_mode = target
	_set_view_visible(lobby_view, target == "lobby")
	_set_view_visible(map_view, target == "map")
	_set_view_visible(battle_view, target == "battle")
	_set_view_visible(overlay_view, target in ["reward", "shop", "camp", "result"])

	bg_tint.color = Color(0.02, 0.04, 0.10, 0.84) if target == "battle" else Color(0.03, 0.05, 0.12, 0.58)
	if target == "battle":
		AudioManager.set_bgm_mode("boss" if run_mgr.current_node_type == "boss" else "battle")
	else:
		AudioManager.set_bgm_mode("lobby")

	match target:
		"lobby": _refresh_lobby()
		"map": _render_map()
		"battle":
			_rebuild_battle_gadget_strip()
			_refresh_battle_ui()
		"reward": _render_reward()
		"shop": _render_shop()
		"camp": _render_camp()
		"result": _render_result()

func _on_meta_changed() -> void:
	if screen_mode == "lobby":
		_refresh_lobby()

# ==============================================================================
# 1. LANGRISSER V ROYAL KNIGHT HALL LOBBY
# ==============================================================================
func _build_lobby_shell() -> void:
	# Hero Showcase Banner Card
	var hero_banner := PanelContainer.new()
	hero_banner.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1630e8"), Color("#e6b84c"), 12, 2, 10))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.add_child(ArcadeTheme.make_portrait("hero_lord", Vector2(88, 88), Color("#fce181"), 3))

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 4)
	var title_lbl := Label.new()
	title_lbl.text = "星運聖劍騎士團"
	title_lbl.add_theme_font_size_override("font_size", 24)
	title_lbl.add_theme_color_override("font_color", Color("#fce181"))
	info_vb.add_child(title_lbl)

	lobby_header_lbl = Label.new()
	lobby_header_lbl.add_theme_font_size_override("font_size", 18)
	lobby_header_lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	info_vb.add_child(lobby_header_lbl)

	lobby_branch_lbl = Label.new()
	lobby_branch_lbl.add_theme_font_size_override("font_size", 15)
	lobby_branch_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	info_vb.add_child(lobby_branch_lbl)
	hb.add_child(info_vb)

	var util_vb := VBoxContainer.new()
	util_vb.add_theme_constant_override("separation", 5)
	var util_top := HBoxContainer.new()
	util_top.add_theme_constant_override("separation", 4)
	var bgm_btn := Button.new()
	bgm_btn.text = "🎵"
	bgm_btn.custom_minimum_size = Vector2(46, 40)
	bgm_btn.pressed.connect(func():
		AudioManager.bgm_enabled = not AudioManager.bgm_enabled
		bgm_btn.text = "🎵" if AudioManager.bgm_enabled else "🔕"
	)
	var sound_btn := Button.new()
	sound_btn.text = "🔊"
	sound_btn.custom_minimum_size = Vector2(46, 40)
	sound_btn.pressed.connect(func():
		AudioManager.sfx_enabled = not AudioManager.sfx_enabled
		sound_btn.text = "🔊" if AudioManager.sfx_enabled else "🔇"
	)
	util_top.add_child(bgm_btn); util_top.add_child(sound_btn)
	util_vb.add_child(util_top)

	var gift_btn := Button.new()
	gift_btn.text = "🎁 +200幣"
	gift_btn.custom_minimum_size = Vector2(96, 42)
	gift_btn.add_theme_font_size_override("font_size", 15)
	ArcadeTheme.style_button(gift_btn, "gold")
	gift_btn.pressed.connect(func():
		SaveManager.meta["tokens"] = int(SaveManager.meta["tokens"]) + 200
		AudioManager.play_sfx("coin")
		SaveManager.save_meta()
	)
	util_vb.add_child(gift_btn)
	hb.add_child(util_vb)
	hero_banner.add_child(hb)
	lobby_view.add_child(hero_banner)

	# 5 Royal Crimson/Gold Navigation Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 5)
	for pair in [["talents", "🌳天賦"], ["equip", "👑裝備"], ["gadgets", "🔮魔導"], ["units", "⚔️兵種"], ["machine", "🪙改裝"]]:
		var tb := Button.new()
		tb.text = pair[1]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 50)
		tb.add_theme_font_size_override("font_size", 16)
		var tid: String = pair[0]
		tb.pressed.connect(func(): lobby_tab = tid; AudioManager.play_sfx("tick"); _refresh_lobby())
		tab_row.add_child(tb)
		lobby_tab_btns[tid] = tb
	lobby_view.add_child(tab_row)

	# Scrollable Visual Card Area
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lobby_content = VBoxContainer.new()
	lobby_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_content.add_theme_constant_override("separation", 8)
	sc.add_child(lobby_content)
	lobby_view.add_child(sc)

	# Difficulty Selector
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	for d_pair in [["normal", "🟢 普通"], ["hard", "🟠 困難 x1.4"], ["hell", "🔴 地獄 x1.9"]]:
		var db := Button.new()
		db.text = d_pair[1]
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.custom_minimum_size = Vector2(0, 44)
		db.add_theme_font_size_override("font_size", 16)
		var did: String = d_pair[0]
		db.pressed.connect(func():
			SaveManager.meta["difficulty"] = did
			AudioManager.play_sfx("tick")
			SaveManager.save_meta()
		)
		diff_row.add_child(db)
		lobby_diff_btns[did] = db
	lobby_view.add_child(diff_row)

	# 3 Embossed Expedition Launch Buttons
	var launch_row := HBoxContainer.new()
	launch_row.add_theme_constant_override("separation", 6)
	for m_pair in [["standard", "⚔️ 標準遠征", "gold"], ["endless", "♾️ 無盡爬塔", "violet"], ["daily", "📅 每日挑戰", "emerald"]]:
		var mb := Button.new()
		mb.text = m_pair[1]
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0, 68)
		mb.add_theme_font_size_override("font_size", 19)
		ArcadeTheme.style_button(mb, m_pair[2])
		var mid: String = m_pair[0]
		mb.pressed.connect(func(): _launch_run(mid))
		launch_row.add_child(mb)
	lobby_view.add_child(launch_row)

func _refresh_lobby() -> void:
	var br := SaveManager.get_active_hero_branch()
	var br_txt := "⚔️ 連續劍（破甲連斬）" if br == "sword" else ("🐉 召喚龍（遠古聖龍）" if br == "dragon" else ("☄️ 流星雨（星殞轟炸）" if br == "meteor" else "👑 尚未覺醒奧義（點滿天賦解鎖）"))
	var diff_id := str(SaveManager.meta.get("difficulty", "normal"))
	lobby_header_lbl.text = "🎟️ 星運代幣：%d   ·   最高層：F%d" % [int(SaveManager.meta.get("tokens", 0)), int(SaveManager.meta.get("best_floor", 0))]
	lobby_branch_lbl.text = "當前聖劍流派：" + br_txt
	for tid in lobby_tab_btns.keys():
		ArcadeTheme.style_button(lobby_tab_btns[tid], "tab_active" if tid == lobby_tab else "tab_idle")
	for did in lobby_diff_btns.keys():
		ArcadeTheme.style_button(lobby_diff_btns[did], "gold" if did == diff_id else "tab_idle")
	_clear_children(lobby_content)

	match lobby_tab:
		"talents": _populate_talents_tab()
		"equip": _populate_equip_tab()
		"gadgets": _populate_gadgets_tab()
		"units": _populate_units_tab()
		"machine": _populate_machine_tab()

func _populate_talents_tab() -> void:
	var respec_btn := Button.new()
	respec_btn.text = "♻️ 免費洗點（全額退還星運代幣）"
	respec_btn.custom_minimum_size = Vector2(0, 44)
	ArcadeTheme.style_button(respec_btn, "cyan")
	respec_btn.pressed.connect(func(): SaveManager.respec_hero_talents())
	lobby_content.add_child(respec_btn)

	var sections := [
		["核心領主", Color("#e6b84c"), "hero_lord", ["root"]],
		["⚔️ 劍聖路線・連續劍", Color("#ef4444"), "hero_art", ["sword_1", "sword_2", "sword_ult"]],
		["🐉 龍騎路線・召喚龍", Color("#f59e0b"), "elder_dragon", ["dragon_1", "dragon_2", "dragon_ult"]],
		["☄️ 星詠路線・流星雨", Color("#a855f7"), "pyro_mage", ["meteor_1", "meteor_2", "meteor_ult"]]
	]
	for sec in sections:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d1732e8"), sec[1], 12, 2, 8))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 8)
		sh.add_child(ArcadeTheme.make_portrait(sec[2], Vector2(44, 44), sec[1], 2))
		var st := Label.new()
		st.text = sec[0]
		st.add_theme_font_size_override("font_size", 18)
		st.add_theme_color_override("font_color", sec[1])
		sh.add_child(st)
		vb.add_child(sh)

		for nid in sec[3]:
			var n: Dictionary = GameData.hero_talents.get(nid, {})
			if n.is_empty():
				continue
			var cur_lv: int = int(SaveManager.meta["hero_talents"].get(nid, 0))
			var max_lv: int = int(n.get("max_lv", 1))
			var cost := SaveManager.get_talent_cost(nid)
			var prereq := SaveManager.is_talent_prereq_met(nid)
			var row := HBoxContainer.new()
			var lbl := Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.text = "%s  Lv.%d/%d" % [str(n.get("name", nid)), cur_lv, max_lv]
			row.add_child(lbl)

			var btn := Button.new()
			btn.custom_minimum_size = Vector2(138, 44)
			btn.add_theme_font_size_override("font_size", 15)
			if cur_lv >= max_lv:
				if bool(n.get("capstone", false)):
					var br := str(n.get("branch", ""))
					var active := SaveManager.get_active_hero_branch() == br
					btn.text = "✅ 已裝備" if active else "⚡ 切換奧義"
					ArcadeTheme.style_button(btn, "emerald" if active else "gold")
					btn.pressed.connect(func(): SaveManager.meta["active_hero_branch"] = br; AudioManager.play_sfx("summon"); SaveManager.save_meta())
				else:
					btn.text = "★ MAX"
					btn.disabled = true
			else:
				btn.text = "🎟️ %d 升級" % cost if prereq else "🔒 需前置"
				btn.disabled = (not prereq) or int(SaveManager.meta["tokens"]) < cost
				if not btn.disabled:
					ArcadeTheme.style_button(btn, "gold" if bool(n.get("capstone", false)) else "cyan")
				var nid_c: String = nid
				btn.pressed.connect(func(): SaveManager.upgrade_hero_talent(nid_c))
			row.add_child(btn)
			vb.add_child(row)
		card.add_child(vb)
		lobby_content.add_child(card)

func _populate_equip_tab() -> void:
	var forge_row := HBoxContainer.new()
	forge_row.add_theme_constant_override("separation", 8)
	var f1 := Button.new()
	f1.text = "⚒️ 鍛造 1 件 (🎟️15)"
	f1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f1.custom_minimum_size = Vector2(0, 52)
	ArcadeTheme.style_button(f1, "cyan")
	f1.pressed.connect(func(): SaveManager.forge_chest(1))
	var f3 := Button.new()
	f3.text = "⚒️ 三連鍛造 (🎟️40)"
	f3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f3.custom_minimum_size = Vector2(0, 52)
	ArcadeTheme.style_button(f3, "gold")
	f3.pressed.connect(func(): SaveManager.forge_chest(3))
	forge_row.add_child(f1); forge_row.add_child(f3)
	lobby_content.add_child(forge_row)

	# Evolution Recipes Panel
	var evo_panel := PanelContainer.new()
	evo_panel.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#1d1033e8"), Color("#e6b84c"), 12, 2, 8))
	var evo_vb := VBoxContainer.new()
	evo_vb.add_theme_constant_override("separation", 6)
	var evo_t := Label.new()
	evo_t.text = "✨ T5 神話超進化鍛造配方（需兩件 T2+）"
	evo_t.add_theme_color_override("font_color", Color("#fce181"))
	evo_vb.add_child(evo_t)
	for rec in GameData.equip_evolutions:
		var res_def: Dictionary = GameData.equipment.get(rec["result"], {})
		var n0: String = str(GameData.equipment.get(rec["need"][0], {}).get("name", rec["need"][0]))
		var n1: String = str(GameData.equipment.get(rec["need"][1], {}).get("name", rec["need"][1]))
		var eb := Button.new()
		eb.text = "⚡ %s = %s + %s" % [str(res_def.get("name", rec["result"])), n0, n1]
		eb.custom_minimum_size = Vector2(0, 44)
		eb.add_theme_font_size_override("font_size", 15)
		ArcadeTheme.style_button(eb, "violet")
		var rid := str(rec["id"])
		eb.pressed.connect(func(): SaveManager.evolve_equipment(rid))
		evo_vb.add_child(eb)
	evo_panel.add_child(evo_vb)
	lobby_content.add_child(evo_panel)

	var tier_cols := { 1: Color("#94a3b8"), 2: Color("#38bdf8"), 3: Color("#c084fc"), 4: Color("#f59e0b"), 5: Color("#fb7185") }
	var counts := {}
	for it in SaveManager.meta["equip_bag"]:
		var key := "%s|%d" % [it["def_id"], int(it["tier"])]
		counts[key] = int(counts.get(key, 0)) + 1

	for it in SaveManager.meta["equip_bag"]:
		var def: Dictionary = GameData.equipment.get(it["def_id"], {})
		var slot: String = str(def.get("slot", "weapon"))
		var tier: int = int(it["tier"])
		var is_eq: bool = (SaveManager.meta["equipped"].get(slot) == int(it["uid"]))
		var icard := PanelContainer.new()
		icard.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0e1a36e8"), tier_cols.get(tier, Color("#cfa348")), 10, 2, 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s [T%d]\n部位：%s %s" % [str(def.get("name", it["def_id"])), tier, slot.to_upper(), "✅ 穿戴中" if is_eq else ""]
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", tier_cols.get(tier, Color.WHITE))
		row.add_child(lbl)

		var eq_btn := Button.new()
		eq_btn.text = "卸下" if is_eq else "裝備"
		eq_btn.custom_minimum_size = Vector2(78, 46)
		ArcadeTheme.style_button(eq_btn, "crimson" if is_eq else "emerald")
		var uid := int(it["uid"])
		eq_btn.pressed.connect(func(): SaveManager.toggle_equip_item(uid))
		row.add_child(eq_btn)

		var key := "%s|%d" % [it["def_id"], tier]
		if int(counts.get(key, 0)) >= 2 and tier < 4:
			var mg_btn := Button.new()
			mg_btn.text = "合成T%d" % (tier + 1)
			mg_btn.custom_minimum_size = Vector2(92, 46)
			ArcadeTheme.style_button(mg_btn, "gold")
			var did := str(it["def_id"])
			mg_btn.pressed.connect(func(): SaveManager.merge_same_equipment(did, tier))
			row.add_child(mg_btn)
		icard.add_child(row)
		lobby_content.add_child(icard)

func _populate_gadgets_tab() -> void:
	var eq_list: Array = SaveManager.meta.get("equipped_gadgets", [])
	var info := Label.new()
	info.text = "🔮 戰術魔導具配置（已攜帶 %d / 5）" % eq_list.size()
	info.add_theme_color_override("font_color", Color("#fce181"))
	lobby_content.add_child(info)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for gid in GameData.gadgets.keys():
		var g: Dictionary = GameData.gadgets[gid]
		var unlocked: bool = bool(SaveManager.meta["unlocked_gadgets"].get(gid, false))
		var lv: int = int(SaveManager.meta["gadget_levels"].get(gid, 1))
		var equipped: bool = gid in eq_list
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(
			Color("#152a54e8") if equipped else Color("#0c152ce0"),
			Color("#fce181") if equipped else Color("#52638a"),
			10, 2, 8
		))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		var title := Label.new()
		title.text = "%s\n%s" % [str(GADGET_SHORT.get(gid, g["name"])), ("Lv.%d/%d %s" % [lv, int(g.get("max_lv", 3)), "✅攜帶" if equipped else "未帶"]) if unlocked else "🔒 未解鎖"]
		title.add_theme_font_size_override("font_size", 16)
		vb.add_child(title)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 5)
		if unlocked:
			var tog := Button.new()
			tog.text = "卸下" if equipped else "攜帶"
			tog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tog.custom_minimum_size = Vector2(0, 42)
			ArcadeTheme.style_button(tog, "crimson" if equipped else "emerald")
			var gid_c: String = gid
			tog.pressed.connect(func(): SaveManager.toggle_equip_gadget(gid_c))
			btn_row.add_child(tog)

		var ub := Button.new()
		ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ub.custom_minimum_size = Vector2(0, 42)
		ub.add_theme_font_size_override("font_size", 14)
		if not unlocked:
			var uc := int(g.get("unlock_cost", 20))
			ub.text = "解鎖🎟️%d" % uc
			ub.disabled = int(SaveManager.meta["tokens"]) < uc
			if not ub.disabled:
				ArcadeTheme.style_button(ub, "gold")
		elif lv >= int(g.get("max_lv", 3)):
			ub.text = "MAX"
			ub.disabled = true
		else:
			var c := int(g.get("upg_base", 14)) + (lv - 1) * int(g.get("upg_step", 16))
			ub.text = "升🎟️%d" % c
			ub.disabled = int(SaveManager.meta["tokens"]) < c
			if not ub.disabled:
				ArcadeTheme.style_button(ub, "cyan")
		var gid_u: String = gid
		ub.pressed.connect(func(): SaveManager.unlock_or_upgrade_gadget(gid_u))
		btn_row.add_child(ub)
		vb.add_child(btn_row)
		card.add_child(vb)
		grid.add_child(card)
	lobby_content.add_child(grid)

func _populate_units_tab() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for uid in GameData.units.keys():
		var u: Dictionary = GameData.units[uid]
		if bool(u.get("summon_only", false)):
			continue
		var unlocked: bool = bool(SaveManager.meta["unlocked_units"].get(uid, false))
		var lv: int = int(SaveManager.meta["unit_levels"].get(uid, 1))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d1836eb"), Color("#cfa348") if unlocked else Color("#4b5563"), 10, 2, 8))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 8)
		top_hb.add_child(ArcadeTheme.make_portrait(uid, Vector2(68, 68), Color("#fce181") if unlocked else Color("#475569"), 2))
		var stat_lbl := Label.new()
		stat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stat_lbl.add_theme_font_size_override("font_size", 15)
		stat_lbl.text = "%s\n%s\nHP %d · ATK %d" % [
			str(u.get("name", uid)),
			("Lv.%d / 5" % lv) if unlocked else "🔒 未解鎖",
			int(u.get("base_hp", 20)), int(u.get("base_atk", 5))
		]
		top_hb.add_child(stat_lbl)
		vb.add_child(top_hb)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_size_override("font_size", 15)
		if not unlocked:
			var uc := int(u.get("unlock_cost", 40))
			btn.text = "🔓 解鎖兵種 (🎟️%d)" % uc
			btn.disabled = int(SaveManager.meta["tokens"]) < uc
			if not btn.disabled:
				ArcadeTheme.style_button(btn, "gold")
		elif lv >= 5:
			btn.text = "★ 滿級精銳"
			btn.disabled = true
		else:
			var c := 12 + (lv - 1) * 14
			btn.text = "⬆️ 強化訓練 (🎟️%d)" % c
			btn.disabled = int(SaveManager.meta["tokens"]) < c
			if not btn.disabled:
				ArcadeTheme.style_button(btn, "emerald")
		var uid_c: String = uid
		btn.pressed.connect(func(): SaveManager.upgrade_unit(uid_c))
		vb.add_child(btn)
		card.add_child(vb)
		grid.add_child(card)
	lobby_content.add_child(grid)

func _populate_machine_tab() -> void:
	var items := [
		["coin_gen", "🪙 產幣機芯", "戰鬥每秒自動產幣 +0.22", 14, 16, 5],
		["castle_hp", "🏰 要塞城牆", "我方主城最大生命 +12", 12, 14, 5],
		["nudge_kit", "⚙️ 戰術步進", "前後1格魔導具每戰各 +1 次", 18, 22, 3],
		["army_cap", "🚩 軍團編制", "場上同時出戰上限 +1", 22, 26, 3],
		["token_boost", "🎟️ 皇家賞金", "戰後結算星運代幣 +25%", 20, 24, 4]
	]
	for it in items:
		var mid: String = it[0]
		var lv := int(SaveManager.meta["machine"].get(mid, 0))
		var max_lv := int(it[5])
		var cost := int(it[3]) + lv * int(it[4])
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0e1938e8"), Color("#cfa348"), 10, 2, 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var pips := "★".repeat(lv) + "☆".repeat(max_lv - lv)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  %s\n%s" % [it[1], pips, it[2]]
		lbl.add_theme_font_size_override("font_size", 16)
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(126, 50)
		if lv >= max_lv:
			btn.text = "MAX"
			btn.disabled = true
		else:
			btn.text = "改裝 🎟️%d" % cost
			btn.disabled = int(SaveManager.meta["tokens"]) < cost
			if not btn.disabled:
				ArcadeTheme.style_button(btn, "gold")
		var c_base := int(it[3])
		var c_step := int(it[4])
		btn.pressed.connect(func(): SaveManager.upgrade_machine(mid, c_base, c_step, max_lv))
		row.add_child(btn)
		card.add_child(row)
		lobby_content.add_child(card)

func _launch_run(mode: String) -> void:
	run_mgr.start_new_run(mode)
	AudioManager.play_sfx("summon")
	_switch_screen("map")

# ==============================================================================
# 2. TACTICAL EXPEDITION MAP SCREEN
# ==============================================================================
func _render_map() -> void:
	_clear_children(map_view)
	var hdr_card := PanelContainer.new()
	hdr_card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c152ee8"), Color("#e6b84c"), 12, 2, 12))
	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", Color("#fce181"))
	hdr.text = "🗺️ 戰棋遠征路線  ·  第 %d%s 關\n🏰 主城 %d/%d   ·   🪙 %d 金幣" % [
		run_mgr.floor_num,
		("" if run_mgr.mode == "endless" else "/%d" % run_mgr.max_floors),
		run_mgr.castle_hp, run_mgr.castle_max_hp, run_mgr.gold
	]
	hdr_card.add_child(hdr)
	map_view.add_child(hdr_card)

	if not status_toast.is_empty():
		var toast := Label.new()
		toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast.add_theme_color_override("font_color", Color("#6ee7b7"))
		toast.text = status_toast
		map_view.add_child(toast)
		status_toast = ""

	for node in run_mgr.map_choices:
		var ntype: String = str(node["type"])
		var art_k := "boss_citadel" if ntype == "boss" else ("thorn_golem" if ntype == "elite" else ("supply_crate" if ntype == "shop" else ("cleric" if ntype == "camp" else "orc_sapper")))
		var bcol := Color("#fb7185") if ntype in ["boss", "elite"] else (Color("#34d399") if ntype == "camp" else (Color("#f5c249") if ntype == "shop" else Color("#60a5fa")))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0f1b3af0"), bcol, 12, 2, 10))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.add_child(ArcadeTheme.make_portrait(art_k, Vector2(84, 84), bcol, 2))
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tl := Label.new()
		tl.text = "%s %s" % [node["icon"], node["title"]]
		tl.add_theme_font_size_override("font_size", 21)
		tl.add_theme_color_override("font_color", Color("#fce181"))
		var dl := Label.new()
		dl.text = str(node["desc"])
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 15)
		vb.add_child(tl); vb.add_child(dl)
		hb.add_child(vb)

		var go := Button.new()
		go.text = "進軍 ▶"
		go.custom_minimum_size = Vector2(98, 72)
		ArcadeTheme.style_button(go, "crimson" if ntype in ["boss", "elite"] else ("emerald" if ntype == "camp" else "gold"))
		go.pressed.connect(func(): _enter_map_node(ntype))
		hb.add_child(go)
		card.add_child(hb)
		map_view.add_child(card)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.add_child(spacer)

	var back_btn := Button.new()
	back_btn.text = "🏛️ 撤軍返回騎士團大廳"
	back_btn.custom_minimum_size = Vector2(0, 56)
	ArcadeTheme.style_button(back_btn, "crimson")
	back_btn.pressed.connect(func(): _switch_screen("lobby"))
	map_view.add_child(back_btn)

func _enter_map_node(ntype: String) -> void:
	run_mgr.current_node_type = ntype
	match ntype:
		"shop":
			run_mgr.build_shop_stock()
			_switch_screen("shop")
		"camp":
			_switch_screen("camp")
		_:
			_switch_screen("battle")
			engine.start_battle(
				run_mgr.floor_num,
				run_mgr.difficulty_id,
				SaveManager.get_active_hero_branch(),
				"%s_F%d" % [run_mgr.seed_str, run_mgr.floor_num],
				run_mgr.wheel,
				run_mgr.castle_hp,
				run_mgr.castle_max_hp,
				run_mgr.gold,
				ntype,
				run_mgr.gadgets_bonus
			)

# ==============================================================================
# 3. 3-ZONE SPACIOUS 9:16 BATTLE SCREEN (TOP STAGE + MIDDLE WHEEL + BOTTOM THUMB)
# ==============================================================================
func _build_battle_ui() -> void:
	# --- ZONE 1: TOP FULL-WIDTH 2D BATTLEFIELD STAGE (~400px) ---
	var stage_panel := PanelContainer.new()
	stage_panel.custom_minimum_size = Vector2(0, 395)
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_stretch_ratio = 1.05
	stage_panel.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#090f20"), Color("#cfa348"), 12, 2, 0))
	battle_view.add_child(stage_panel)

	var stage_root := Control.new()
	stage_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_panel.add_child(stage_root)

	var stage_bg := TextureRect.new()
	stage_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stage_bg.texture = ArcadeTheme.get_art("bg_battlefield")
	stage_root.add_child(stage_bg)

	var stage_shade := ColorRect.new()
	stage_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_shade.color = Color(0.02, 0.04, 0.10, 0.42)
	stage_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_root.add_child(stage_shade)

	var stage_margin := MarginContainer.new()
	stage_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_margin.add_theme_constant_override("margin_left", 8)
	stage_margin.add_theme_constant_override("margin_right", 8)
	stage_margin.add_theme_constant_override("margin_top", 6)
	stage_margin.add_theme_constant_override("margin_bottom", 6)
	stage_root.add_child(stage_margin)

	var stage_vb := VBoxContainer.new()
	stage_vb.add_theme_constant_override("separation", 6)
	stage_margin.add_child(stage_vb)

	# Slim Royal HUD Bar
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 5)
	hud_label = Label.new()
	hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_label.add_theme_font_size_override("font_size", 17)
	hud_label.add_theme_color_override("font_color", Color("#fce181"))
	top_h.add_child(hud_label)

	speed_btn = Button.new()
	speed_btn.text = "1x"
	speed_btn.custom_minimum_size = Vector2(52, 38)
	speed_btn.add_theme_font_size_override("font_size", 15)
	speed_btn.pressed.connect(func():
		engine.speed_mult = 1.5 if engine.speed_mult < 1.2 else (2.0 if engine.speed_mult < 1.8 else 1.0)
		speed_btn.text = "%.1fx" % engine.speed_mult if engine.speed_mult == 1.5 else "%dx" % int(engine.speed_mult)
		AudioManager.play_sfx("tick")
	)
	top_h.add_child(speed_btn)

	var b_bgm := Button.new()
	b_bgm.text = "🎵"
	b_bgm.custom_minimum_size = Vector2(44, 38)
	b_bgm.pressed.connect(func():
		AudioManager.bgm_enabled = not AudioManager.bgm_enabled
		b_bgm.text = "🎵" if AudioManager.bgm_enabled else "🔕"
	)
	top_h.add_child(b_bgm)

	pause_btn = Button.new()
	pause_btn.text = "⏸️"
	pause_btn.custom_minimum_size = Vector2(44, 38)
	pause_btn.pressed.connect(func(): engine.paused = not engine.paused; pause_btn.text = "▶" if engine.paused else "⏸️")
	top_h.add_child(pause_btn)
	stage_vb.add_child(top_h)

	castle_hp_bar = ProgressBar.new()
	castle_hp_bar.custom_minimum_size = Vector2(0, 14)
	castle_hp_bar.show_percentage = false
	ArcadeTheme.style_bar(castle_hp_bar, Color("#10b981"), Color("#6ee7b7"))
	stage_vb.add_child(castle_hp_bar)

	# Spacious Split Battlefield: Left Allies vs Right Enemies!
	var field_hb := HBoxContainer.new()
	field_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field_hb.add_theme_constant_override("separation", 10)
	stage_vb.add_child(field_hb)

	# Left: Ally Squad Portraits (3x2 grid)
	var ally_sc := ScrollContainer.new()
	ally_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ally_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ally_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	army_grid = GridContainer.new()
	army_grid.columns = 3
	army_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	army_grid.add_theme_constant_override("h_separation", 5)
	army_grid.add_theme_constant_override("v_separation", 5)
	ally_sc.add_child(army_grid)
	field_hb.add_child(ally_sc)

	# Right: Clickable Enemy Monster Cards
	enemies_box = VBoxContainer.new()
	enemies_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemies_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	enemies_box.add_theme_constant_override("separation", 6)
	field_hb.add_child(enemies_box)

	# --- ZONE 2: MIDDLE 16-SLOT ILLUSTRATED LITTLE MARY WHEEL (~430px) ---
	var board_holder := Control.new()
	board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_holder.size_flags_stretch_ratio = 1.25
	board_holder.custom_minimum_size = Vector2(0, 410)
	battle_view.add_child(board_holder)

	wheel_cells.clear()
	for i: int in range(16):
		var c := WheelEngine.PERIMETER_COORDS[i]
		var slot_p := PanelContainer.new()
		slot_p.anchor_left = c.x * 0.2; slot_p.anchor_right = (c.x + 1) * 0.2
		slot_p.anchor_top = c.y * 0.2; slot_p.anchor_bottom = (c.y + 1) * 0.2
		slot_p.offset_left = 2; slot_p.offset_right = -2
		slot_p.offset_top = 2; slot_p.offset_bottom = -2
		board_holder.add_child(slot_p)

		var inner := Control.new()
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_p.add_child(inner)

		var tex := TextureRect.new()
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		inner.add_child(tex)

		var freeze_ov := ColorRect.new()
		freeze_ov.set_anchors_preset(Control.PRESET_FULL_RECT)
		freeze_ov.color = Color(0.25, 0.78, 1.0, 0.45)
		freeze_ov.visible = false
		inner.add_child(freeze_ov)

		var ribbon := ColorRect.new()
		ribbon.anchor_left = 0.0; ribbon.anchor_right = 1.0
		ribbon.anchor_top = 0.68; ribbon.anchor_bottom = 1.0
		ribbon.color = Color(0.03, 0.06, 0.14, 0.84)
		inner.add_child(ribbon)

		var name_lbl := Label.new()
		name_lbl.anchor_left = 0.0; name_lbl.anchor_right = 1.0
		name_lbl.anchor_top = 0.66; name_lbl.anchor_bottom = 1.0
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 12)
		inner.add_child(name_lbl)

		var tag_lbl := Label.new()
		tag_lbl.anchor_left = 0.0; tag_lbl.anchor_right = 1.0
		tag_lbl.anchor_top = 0.0; tag_lbl.anchor_bottom = 0.34
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag_lbl.add_theme_font_size_override("font_size", 12)
		tag_lbl.add_theme_color_override("font_color", Color("#fef08a"))
		inner.add_child(tag_lbl)

		wheel_cells.append({ "panel": slot_p, "tex": tex, "name": name_lbl, "tag": tag_lbl, "freeze": freeze_ov })

	# Majestic Center 3x3 Hero Command Altar (NO CRAMPING!)
	var altar := PanelContainer.new()
	altar.anchor_left = 0.2; altar.anchor_right = 0.8
	altar.anchor_top = 0.2; altar.anchor_bottom = 0.8
	altar.offset_left = 6; altar.offset_right = -6
	altar.offset_top = 6; altar.offset_bottom = -6
	altar.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0b132bf0"), Color("#e6b84c"), 12, 2, 8))
	board_holder.add_child(altar)

	var altar_vb := VBoxContainer.new()
	altar_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	altar_vb.add_theme_constant_override("separation", 6)
	altar.add_child(altar_vb)

	var hero_top := HBoxContainer.new()
	hero_top.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_top.add_theme_constant_override("separation", 8)
	hero_top.add_child(ArcadeTheme.make_portrait("hero_lord", Vector2(68, 68), Color("#fce181"), 2))
	var ht_vb := VBoxContainer.new()
	ht_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	altar_branch_lbl = Label.new()
	altar_branch_lbl.add_theme_font_size_override("font_size", 17)
	altar_branch_lbl.add_theme_color_override("font_color", Color("#fce181"))
	var sub_tip := Label.new()
	sub_tip.text = "點擊上方怪物可鎖定集火 🎯"
	sub_tip.add_theme_font_size_override("font_size", 12)
	sub_tip.add_theme_color_override("font_color", Color("#93c5fd"))
	ht_vb.add_child(altar_branch_lbl); ht_vb.add_child(sub_tip)
	hero_top.add_child(ht_vb)
	altar_vb.add_child(hero_top)

	banner_label = Label.new()
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.add_theme_font_size_override("font_size", 14)
	banner_label.add_theme_color_override("font_color", Color("#fef08a"))
	altar_vb.add_child(banner_label)

	# Labeled Coin / FEVER / Evo meters inside Center Altar
	var m_vb := VBoxContainer.new()
	m_vb.add_theme_constant_override("separation", 4)
	coin_bar = ProgressBar.new()
	coin_bar.custom_minimum_size = Vector2(0, 12)
	coin_bar.show_percentage = false
	ArcadeTheme.style_bar(coin_bar, Color("#f59e0b"), Color("#fde68a"))
	fever_bar = ProgressBar.new()
	fever_bar.custom_minimum_size = Vector2(0, 14)
	ArcadeTheme.style_bar(fever_bar, Color("#9333ea"), Color("#f0abfc"))
	master_atb_bar = ProgressBar.new()
	master_atb_bar.custom_minimum_size = Vector2(0, 10)
	master_atb_bar.show_percentage = false
	ArcadeTheme.style_bar(master_atb_bar, Color("#06b6d4"), Color("#67e8f9"))
	m_vb.add_child(coin_bar); m_vb.add_child(fever_bar); m_vb.add_child(master_atb_bar)
	altar_vb.add_child(m_vb)

	# --- ZONE 3: BOTTOM THUMB ZONE ---
	gadget_row = HBoxContainer.new()
	gadget_row.add_theme_constant_override("separation", 5)
	battle_view.add_child(gadget_row)

	hilo_bar = HBoxContainer.new()
	hilo_bar.visible = false
	hilo_bar.add_theme_constant_override("separation", 8)
	for pick in [["high", "🔴 押大 (4・5・6)", "crimson"], ["low", "🔵 押小 (1・2・3)", "cyan"]]:
		var hb := Button.new()
		hb.text = pick[1]
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.custom_minimum_size = Vector2(0, 52)
		ArcadeTheme.style_button(hb, pick[2])
		var p_val: String = pick[0]
		hb.pressed.connect(func(): hilo_bar.visible = false; engine.use_gadget("hi_lo", p_val))
		hilo_bar.add_child(hb)
	battle_view.add_child(hilo_bar)

	fever_btn = Button.new()
	fever_btn.text = "🚂 FEVER 100%%！免費 3 燈火車（不漲價）"
	fever_btn.custom_minimum_size = Vector2(0, 56)
	fever_btn.visible = false
	fever_btn.add_theme_font_size_override("font_size", 18)
	ArcadeTheme.style_button(fever_btn, "violet")
	fever_btn.pressed.connect(func(): _spin_wheel(true))
	battle_view.add_child(fever_btn)

	spin_btn = Button.new()
	spin_btn.custom_minimum_size = Vector2(0, 76)
	spin_btn.add_theme_font_size_override("font_size", 22)
	ArcadeTheme.style_button(spin_btn, "gold")
	spin_btn.pressed.connect(func(): _spin_wheel(false))
	battle_view.add_child(spin_btn)

func _rebuild_battle_gadget_strip() -> void:
	_clear_children(gadget_row)
	gadget_buttons.clear()
	var eq_g: Array = SaveManager.meta.get("equipped_gadgets", ["step_back", "step_fwd", "hi_lo", "echo_copy", "emp_defuse"])
	for gid in eq_g:
		var g_str := str(gid)
		var gb := Button.new()
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(0, 60)
		gb.add_theme_font_size_override("font_size", 14)
		ArcadeTheme.style_button(gb, "cyan")
		gb.pressed.connect(func(): _on_gadget_pressed(g_str))
		gadget_row.add_child(gb)
		gadget_buttons[g_str] = gb

func _on_gadget_pressed(gid: String) -> void:
	if gid == "hi_lo":
		hilo_bar.visible = not hilo_bar.visible
		return
	hilo_bar.visible = false
	engine.use_gadget(gid)

func _spin_wheel(is_train: bool) -> void:
	if engine.spinning:
		return
	if is_train:
		if engine.fever < 100:
			return
		engine.fever = 0
	else:
		var cost := engine.get_current_spin_cost()
		if engine.gold < cost:
			return
		engine.gold -= cost
		engine.wheel.spin_count += 1
		AudioManager.play_sfx("coin")

	engine.spinning = true
	hilo_bar.visible = false
	var dragon_t1 := int(SaveManager.meta.get("hero_talents", {}).get("dragon_1", 0))
	var target := engine.wheel.pick_weighted_target(dragon_t1)
	var steps := maxi(16, 16 + ((target - engine.wheel.cursor_idx + 16) % 16))
	for s: int in range(1, steps + 1):
		engine.wheel.cursor_idx = (engine.wheel.cursor_idx + 1) % 16
		AudioManager.play_sfx("tick")
		_refresh_battle_ui()
		var p := float(s) / float(steps)
		var delay := 0.075 if p > 0.85 else (0.04 if p > 0.7 else 0.017)
		await get_tree().create_timer(delay / engine.speed_mult).timeout

	engine.spinning = false
	var queue: Array[int] = engine.wheel.get_contiguous_combo(engine.wheel.cursor_idx)
	if is_train:
		for k: int in [1, 2]:
			var ti: int = (engine.wheel.cursor_idx - k + 16) % 16
			if not (ti in queue):
				queue.append(ti)
	engine.resolve_slots(queue)

func _refresh_battle_ui() -> void:
	if screen_mode != "battle" or engine.wheel == null:
		return
	hud_label.text = "🏰%d/%d · 🪙%d · ⚔️%d/%d · F%d W%d/%d" % [
		engine.castle_hp, engine.castle_max_hp, engine.gold,
		engine.army.size(), engine.army_cap, engine.floor_num, engine.wave_idx + 1, engine.waves.size()
	]
	castle_hp_bar.max_value = float(maxi(1, engine.castle_max_hp))
	castle_hp_bar.value = float(engine.castle_hp)
	var hp_ratio := float(engine.castle_hp) / float(maxi(1, engine.castle_max_hp))
	ArcadeTheme.style_bar(castle_hp_bar, Color("#10b981") if hp_ratio > 0.4 else Color("#ef4444"), Color("#6ee7b7") if hp_ratio > 0.4 else Color("#fca5a5"))

	var hero_short := "⚔️ 連續劍" if engine.hero_branch == "sword" else ("🐉 召喚龍" if engine.hero_branch == "dragon" else ("☄️ 流星雨" if engine.hero_branch == "meteor" else "👑 領主劍氣"))
	altar_branch_lbl.text = "聖劍奧義：" + hero_short
	fever_bar.value = engine.fever
	master_atb_bar.visible = not engine.equip_bonuses.get("evo_skills", []).is_empty()
	banner_label.text = engine.banner_text
	fever_btn.visible = engine.fever >= 100 and not engine.spinning

	# Refresh 16 Illustrated Wheel Cells
	for i: int in range(16):
		var s: Dictionary = engine.wheel.slots[i]
		var def_id: String = s["def_id"]
		var cell: Dictionary = wheel_cells[i]
		var adj := engine.wheel.get_adjacency_bonus(i)
		var has_aura: bool = (int(adj["lv_bonus"]) > 0 or int(adj["shield_bonus"]) > 0 or int(adj["atb_bonus"]) > 0) and GameData.units.has(def_id)

		var tex_node: TextureRect = cell["tex"]
		tex_node.texture = ArcadeTheme.get_art(def_id)
		var name_lbl: Label = cell["name"]
		name_lbl.text = hero_short if def_id == "hero_art" else str(SLOT_SHORT.get(def_id, def_id))
		var tags := ""
		if str(s.get("enchant", "")) == "magnet":
			tags += "🧲"
		if has_aura:
			tags += "✨"
		if int(s.get("level", 1)) > 1:
			tags += "L%d" % int(s["level"])
		var tag_lbl: Label = cell["tag"]
		tag_lbl.text = tags
		var fz: ColorRect = cell["freeze"]
		fz.visible = bool(s["frozen"])
		ArcadeTheme.style_wheel_frame(cell["panel"], def_id, i == engine.wheel.cursor_idx, bool(s["frozen"]))

	# Refresh Right Side: Spacious Clickable Enemy Portrait Cards
	_clear_children(enemies_box)
	enemy_atb_bars.clear()
	for ei: int in range(engine.enemies.size()):
		var en: Dictionary = engine.enemies[ei]
		var dead := int(en["hp"]) <= 0
		var is_target := (ei == engine.target_idx and not dead)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(
			Color("#1b1024e8") if not dead else Color("#0e111cb0"),
			Color("#fde047") if is_target else (Color("#f43f5e") if not dead else Color("#334155")),
			10, 3 if is_target else 2, 5
		))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var port := ArcadeTheme.make_portrait(str(en["def_id"]), Vector2(58, 58), Color("#fde047") if is_target else Color("#f43f5e"), 2)
		if dead:
			port.modulate = Color(0.35, 0.35, 0.35, 0.7)
		hb.add_child(port)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 3)

		var status_str := ""
		if int(en["shield"]) > 0:
			status_str += " 🛡️%d" % int(en["shield"])
		if int(en["poison"]) > 0:
			status_str += " ☠️%d" % int(en["poison"])
		var dist_str := "⚠️貼臉" if int(en["dist"]) == 0 else "距%d" % int(en["dist"])

		var hdr_btn := Button.new()
		hdr_btn.flat = true
		hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		hdr_btn.add_theme_font_size_override("font_size", 14)
		hdr_btn.add_theme_color_override("font_color", Color("#64748b") if dead else (Color("#fef08a") if is_target else Color("#fecdd3")))
		hdr_btn.text = "%s%s %s%s" % ["🎯" if is_target else "", en["name"], dist_str, status_str]
		var idx_cap := ei
		hdr_btn.pressed.connect(func():
			if int(engine.enemies[idx_cap]["hp"]) > 0:
				engine.target_idx = idx_cap
				AudioManager.play_sfx("tick")
				_refresh_battle_ui()
		)
		vb.add_child(hdr_btn)

		var hp_lbl := Label.new()
		hp_lbl.text = "HP %d / %d" % [int(en["hp"]), int(en["max_hp"])]
		hp_lbl.add_theme_font_size_override("font_size", 12)
		vb.add_child(hp_lbl)

		var hp_b := ProgressBar.new()
		hp_b.custom_minimum_size = Vector2(0, 9)
		hp_b.show_percentage = false
		hp_b.max_value = float(maxi(1, int(en["max_hp"])))
		hp_b.value = float(en["hp"])
		ArcadeTheme.style_bar(hp_b, Color("#ef4444"), Color("#fca5a5"))
		vb.add_child(hp_b)

		var atb_b := ProgressBar.new()
		atb_b.custom_minimum_size = Vector2(0, 6)
		atb_b.show_percentage = false
		atb_b.max_value = 100.0
		atb_b.value = float(en["atb"])
		ArcadeTheme.style_bar(atb_b, Color("#38bdf8") if engine.enemy_freeze_timer > 0.0 else Color("#f59e0b"), Color("#fde68a"))
		vb.add_child(atb_b)
		enemy_atb_bars.append(atb_b)

		if bool(en.get("has_rage", false)) and not dead:
			var rage_b := ProgressBar.new()
			rage_b.custom_minimum_size = Vector2(0, 5)
			rage_b.show_percentage = false
			rage_b.max_value = 100.0
			rage_b.value = float(en.get("rage", 0.0))
			ArcadeTheme.style_bar(rage_b, Color("#c026d3"), Color("#f0abfc"))
			vb.add_child(rage_b)

		hb.add_child(vb)
		card.add_child(hb)
		enemies_box.add_child(card)

	# Refresh Left Side: Compact Illustrated Ally Unit Portrait Tiles (3-col, zero clutter!)
	_clear_children(army_grid)
	ally_atb_bars.clear()
	for u in engine.army:
		var is_front: bool = (str(u["cat"]) == "front")
		var bcol := Color("#60a5fa") if is_front else Color("#34d399")
		var ucard := PanelContainer.new()
		ucard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ucard.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1833e6"), bcol, 8, 2, 3))
		var uvb := VBoxContainer.new()
		uvb.add_theme_constant_override("separation", 2)

		var p_holder := Control.new()
		p_holder.custom_minimum_size = Vector2(0, 62)
		var p_tex := TextureRect.new()
		p_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		p_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		p_tex.texture = ArcadeTheme.get_art(str(u["unit_id"]))
		p_holder.add_child(p_tex)

		var hp_badge := Label.new()
		hp_badge.anchor_left = 0.0; hp_badge.anchor_right = 1.0
		hp_badge.anchor_top = 0.65; hp_badge.anchor_bottom = 1.0
		hp_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_badge.add_theme_font_size_override("font_size", 11)
		var star_t := "★%d " % int(u["star"]) if int(u["star"]) > 1 else ""
		hp_badge.text = "%s%d" % [star_t, int(u["hp"])]
		p_holder.add_child(hp_badge)
		uvb.add_child(p_holder)

		var uhp := ProgressBar.new()
		uhp.custom_minimum_size = Vector2(0, 6)
		uhp.show_percentage = false
		uhp.max_value = float(maxi(1, int(u["max_hp"])))
		uhp.value = float(u["hp"])
		ArcadeTheme.style_bar(uhp, Color("#22c55e"), Color("#86efac"))
		uvb.add_child(uhp)

		var uatb := ProgressBar.new()
		uatb.custom_minimum_size = Vector2(0, 5)
		uatb.show_percentage = false
		uatb.max_value = 100.0
		uatb.value = float(u["atb"])
		ArcadeTheme.style_bar(uatb, Color("#38bdf8"), Color("#bae6fd"))
		uvb.add_child(uatb)
		ally_atb_bars.append(uatb)

		if bool(u["has_ult"]):
			var uult := ProgressBar.new()
			uult.custom_minimum_size = Vector2(0, 5)
			uult.show_percentage = false
			uult.max_value = 100.0
			uult.value = float(u["ult"])
			ArcadeTheme.style_bar(uult, Color("#facc15"), Color("#fef08a"))
			uvb.add_child(uult)

		ucard.add_child(uvb)
		army_grid.add_child(ucard)

	for gid in gadget_buttons.keys():
		var cnt: int = int(engine.gadgets.get(gid, 0))
		gadget_buttons[gid].text = "%s\n(%d)" % [str(GADGET_SHORT.get(gid, gid)), cnt]
		gadget_buttons[gid].disabled = engine.spinning or cnt <= 0

	_update_live_spin_btn()

func _update_live_spin_btn() -> void:
	if engine.wheel == null:
		return
	var cost := engine.get_current_spin_cost()
	var can_spin := (not engine.spinning) and (engine.gold >= cost)
	spin_btn.disabled = not can_spin
	spin_btn.text = "🎰 聖劍輪盤跑燈中..." if engine.spinning else ("🪙 投幣 %d 直接召喚（第%d抽）" % [cost, engine.wheel.spin_count + 1] if can_spin else "🪙 軍費積蓄中 (%d / %d)" % [engine.gold, cost])

func _on_battle_ended(victory: bool) -> void:
	run_mgr.sync_after_battle(engine, victory)
	if not victory:
		run_won_flag = false
		run_mgr.finish_run(false)
		_switch_screen("result")
		return
	if run_mgr.mode != "endless" and run_mgr.floor_num >= run_mgr.max_floors:
		run_won_flag = true
		run_mgr.finish_run(true)
		_switch_screen("result")
		return
	_switch_screen("reward")

# ==============================================================================
# 4. ILLUSTRATED REWARD DRAFT / SHOP / CAMP / RESULT SCREENS
# ==============================================================================
func _render_reward() -> void:
	_clear_children(overlay_view)
	var hdr_box := PanelContainer.new()
	hdr_box.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c152ee8"), Color("#e6b84c"), 12, 2, 12))
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#fce181"))
	title.text = "🏆 第 %d 關大捷！挑選戰利品強化輪盤" % run_mgr.floor_num
	hdr_box.add_child(title)
	overlay_view.add_child(hdr_box)

	if not run_mgr.dropped_equip.is_empty():
		var eq_def: Dictionary = GameData.equipment.get(run_mgr.dropped_equip["def_id"], {})
		var drop_p := PanelContainer.new()
		drop_p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#2a1347e8"), Color("#f0abfc"), 10, 2, 8))
		var drop_lbl := Label.new()
		drop_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		drop_lbl.add_theme_color_override("font_color", Color("#f5d0fe"))
		drop_lbl.text = "👑 戰利品掉落主人裝備：【%s [T%d]】（已收入大廳裝備庫）" % [str(eq_def.get("name", "")), int(run_mgr.dropped_equip["tier"])]
		drop_p.add_child(drop_lbl)
		overlay_view.add_child(drop_p)

	if run_mgr.pending_place_def_id.is_empty():
		for ch in run_mgr.reward_choices:
			var did: String = str(ch["def_id"])
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0e1c3ef0"), Color("#e6b84c"), 12, 2, 10))
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 12)
			hb.add_child(ArcadeTheme.make_portrait(did, Vector2(88, 88), Color("#fce181"), 2))
			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var tl := Label.new()
			tl.text = str(ch["title"])
			tl.add_theme_font_size_override("font_size", 21)
			tl.add_theme_color_override("font_color", Color("#fce181"))
			var dl := Label.new()
			dl.text = str(ch["desc"])
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dl.add_theme_font_size_override("font_size", 15)
			vb.add_child(tl); vb.add_child(dl)
			hb.add_child(vb)

			var pick_b := Button.new()
			pick_b.text = "選擇 ▶"
			pick_b.custom_minimum_size = Vector2(96, 72)
			ArcadeTheme.style_button(pick_b, "emerald")
			pick_b.pressed.connect(func(): run_mgr.pending_place_def_id = did; _render_reward())
			hb.add_child(pick_b)
			card.add_child(hb)
			overlay_view.add_child(card)

		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		overlay_view.add_child(spacer)

		var skip_btn := Button.new()
		skip_btn.text = "🪙 跳過獎勵，改領 +10 金幣前進"
		skip_btn.custom_minimum_size = Vector2(0, 62)
		ArcadeTheme.style_button(skip_btn, "gold")
		skip_btn.pressed.connect(func():
			run_mgr.gold += 10
			run_mgr.advance_floor()
			_switch_screen("map")
		)
		overlay_view.add_child(skip_btn)
	else:
		_render_slot_picker(func():
			run_mgr.advance_floor()
			_switch_screen("map")
		)

func _render_shop() -> void:
	_clear_children(overlay_view)
	var hdr_p := PanelContainer.new()
	hdr_p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c152ee8"), Color("#e6b84c"), 12, 2, 10))
	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 21)
	hdr.add_theme_color_override("font_color", Color("#fce181"))
	hdr.text = "🛒 王國黑市商店  ·  🪙 %d 金幣  ·  🏰 %d/%d" % [run_mgr.gold, run_mgr.castle_hp, run_mgr.castle_max_hp]
	hdr_p.add_child(hdr)
	overlay_view.add_child(hdr_p)

	if not run_mgr.pending_place_def_id.is_empty():
		_render_slot_picker(func(): _render_shop())
		return

	if not status_toast.is_empty():
		var t := Label.new()
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_color_override("font_color", Color("#6ee7b7"))
		t.text = status_toast
		overlay_view.add_child(t)

	for i: int in range(run_mgr.shop_stock.size()):
		var it: Dictionary = run_mgr.shop_stock[i]
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(0, 68)
		sb.disabled = bool(it["sold"]) or run_mgr.gold < int(it["price"])
		sb.text = "%s — %s" % [it["name"], "已售罄" if bool(it["sold"]) else "🪙 %d" % int(it["price"])]
		ArcadeTheme.style_button(sb, "cyan")
		var idx := i
		sb.pressed.connect(func():
			var res := run_mgr.buy_shop_item(idx)
			status_toast = str(res.get("msg", ""))
			_render_shop()
		)
		overlay_view.add_child(sb)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay_view.add_child(spacer)

	var leave_btn := Button.new()
	leave_btn.text = "➡️ 離開商店，前往下一關"
	leave_btn.custom_minimum_size = Vector2(0, 66)
	ArcadeTheme.style_button(leave_btn, "emerald")
	leave_btn.pressed.connect(func():
		status_toast = ""
		run_mgr.advance_floor()
		_switch_screen("map")
	)
	overlay_view.add_child(leave_btn)

func _render_camp() -> void:
	_clear_children(overlay_view)
	var hdr_p := PanelContainer.new()
	hdr_p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c152ee8"), Color("#e6b84c"), 12, 2, 12))
	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", Color("#fce181"))
	hdr.text = "🔥 騎士團營火  ·  🏰 %d/%d HP" % [run_mgr.castle_hp, run_mgr.castle_max_hp]
	hdr_p.add_child(hdr)
	overlay_view.add_child(hdr_p)

	var heal_btn := Button.new()
	heal_btn.text = "💚 聖光修復要塞（恢復 35% 最大生命）"
	heal_btn.custom_minimum_size = Vector2(0, 96)
	ArcadeTheme.style_button(heal_btn, "emerald")
	heal_btn.pressed.connect(func():
		status_toast = run_mgr.camp_heal()
		run_mgr.advance_floor()
		_switch_screen("map")
	)
	overlay_view.add_child(heal_btn)

	var ench_btn := Button.new()
	ench_btn.text = "🧲 營火秘法附魔（隨機兵格獲得 x3 磁吸權重）"
	ench_btn.custom_minimum_size = Vector2(0, 96)
	ArcadeTheme.style_button(ench_btn, "violet")
	ench_btn.pressed.connect(func():
		status_toast = run_mgr.camp_enchant_random()
		run_mgr.advance_floor()
		_switch_screen("map")
	)
	overlay_view.add_child(ench_btn)

func _render_slot_picker(on_done: Callable) -> void:
	var hint := Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", Color("#fce181"))
	hint.text = "👇 點選輪盤任一格置入【%s】（點同兵種則升級！）" % str(SLOT_SHORT.get(run_mgr.pending_place_def_id, run_mgr.pending_place_def_id))
	overlay_view.add_child(hint)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for i: int in range(16):
		var s: Dictionary = run_mgr.wheel.slots[i]
		var did: String = str(s["def_id"])
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 108)
		b.disabled = (did == "hero_art")
		ArcadeTheme.style_button(b, "violet" if did == "hero_art" else "cyan")

		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		var pt := TextureRect.new()
		pt.custom_minimum_size = Vector2(54, 54)
		pt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pt.texture = ArcadeTheme.get_art(did)
		pt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb := Label.new()
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 13)
		lb.text = "#%d %s L%d" % [i + 1, str(SLOT_SHORT.get(did, did)), int(s["level"])]
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(pt); vb.add_child(lb)
		b.add_child(vb)

		var idx := i
		b.pressed.connect(func():
			status_toast = run_mgr.place_or_upgrade_slot(idx, run_mgr.pending_place_def_id)
			run_mgr.pending_place_def_id = ""
			on_done.call()
		)
		grid.add_child(b)
	overlay_view.add_child(grid)

func _render_result() -> void:
	_clear_children(overlay_view)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c152ee8"), Color("#fce181") if run_won_flag else Color("#fb7185"), 14, 3, 18))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	var port_hb := HBoxContainer.new()
	port_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	port_hb.add_child(ArcadeTheme.make_portrait("hero_lord" if run_won_flag else "boss_citadel", Vector2(128, 128), Color("#fce181"), 3))
	vb.add_child(port_hb)

	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 26)
	hdr.add_theme_color_override("font_color", Color("#fce181") if run_won_flag else Color("#fda4af"))
	hdr.text = ("🏆 聖劍遠征大捷！" if run_won_flag else "💀 王國要塞淪陷！") + "\n抵達關卡：F%d  ·  勝場：%d\n🎟️ 結算獲得 +%d 星運代幣" % [
		run_mgr.floor_num, run_mgr.battles_won, run_mgr.last_earned_tokens
	]
	vb.add_child(hdr)
	card.add_child(vb)
	overlay_view.add_child(card)

	var retry_btn := Button.new()
	retry_btn.text = "⚔️ 立即再度出征"
	retry_btn.custom_minimum_size = Vector2(0, 78)
	retry_btn.add_theme_font_size_override("font_size", 21)
	ArcadeTheme.style_button(retry_btn, "emerald")
	retry_btn.pressed.connect(func(): _launch_run(run_mgr.mode))
	overlay_view.add_child(retry_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "🏛️ 返回大廳鍛造裝備／點亮天賦"
	lobby_btn.custom_minimum_size = Vector2(0, 78)
	lobby_btn.add_theme_font_size_override("font_size", 21)
	ArcadeTheme.style_button(lobby_btn, "gold")
	lobby_btn.pressed.connect(func(): _switch_screen("lobby"))
	overlay_view.add_child(lobby_btn)

func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()

func _append_log(msg: String) -> void:
	log_label.append_text(msg + "\n")
