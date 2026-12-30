extends Control
## Mobile-First 9:16 Single-Hand Complete Roguelite Controller
## Flows: Lobby (5 Meta Tabs + 3 Modes) -> Expedition Map -> ATB Little Mary Battle -> Reward / Shop / Camp -> Settlement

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

# View Containers
var screen_stack: Control
var lobby_view: VBoxContainer
var lobby_header_lbl: Label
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
var enemies_box: VBoxContainer
var army_grid: GridContainer
var wheel_buttons: Array[Button] = []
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

const SLOT_ICONS := {
	"shield_guard": "🛡️盾兵", "paladin": "⚜️聖騎", "archer": "🏹弓手", "assassin": "🗡️刺客",
	"pyro_mage": "🧙火法", "cleric": "👼牧師", "venom_ranger": "🧪毒俠", "dragon_rider": "🐉龍騎",
	"hero_art": "👑主角技", "blank_gear": "⚙️空轉", "lucky_train": "⭐送燈",
	"war_horn": "📯號角", "supply_crate": "🪙補給", "boss_bomb": "💣炸彈"
}

const GADGET_SHORT := {
	"step_back": "⏪後1格", "step_fwd": "⏩前1格", "hi_lo": "🎲比大小",
	"echo_copy": "⚡再召", "emp_defuse": "🧲拆彈", "time_freeze": "❄️凍結",
	"wheel_shuffle": "🌀重洗", "hero_lock": "🎯直達"
}

func _ready() -> void:
	theme = ArcadeTheme.build_theme()
	center_machine.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0b1024"), Color("#29376b"), 0, 0, 10))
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
	for i in range(mini(enemy_atb_bars.size(), engine.enemies.size())):
		var bar = enemy_atb_bars[i]
		if is_instance_valid(bar):
			bar.value = float(engine.enemies[i]["atb"])
	for i in range(mini(ally_atb_bars.size(), engine.army.size())):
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

	lobby_view = _make_full_vbox()
	map_view = _make_full_vbox()
	battle_view = _make_full_vbox()
	overlay_view = _make_full_vbox()

	_build_lobby_shell()
	_build_battle_ui()

func _make_full_vbox() -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 8)
	vb.visible = false
	screen_stack.add_child(vb)
	return vb

func _switch_screen(target: String) -> void:
	screen_mode = target
	lobby_view.visible = (target == "lobby")
	map_view.visible = (target == "map")
	battle_view.visible = (target == "battle")
	overlay_view.visible = (target in ["reward", "shop", "camp", "result"])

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
# 1. SINGLE-HAND MOBILE LOBBY (5 Meta Tabs + 3 Modes + Difficulty)
# ==============================================================================
func _build_lobby_shell() -> void:
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 6)
	lobby_header_lbl = Label.new()
	lobby_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_header_lbl.add_theme_font_size_override("font_size", 19)
	top_bar.add_child(lobby_header_lbl)

	var bgm_btn := Button.new()
	bgm_btn.text = "🎵"
	bgm_btn.custom_minimum_size = Vector2(52, 48)
	bgm_btn.pressed.connect(func():
		AudioManager.bgm_enabled = not AudioManager.bgm_enabled
		bgm_btn.text = "🎵" if AudioManager.bgm_enabled else "🔕"
	)
	top_bar.add_child(bgm_btn)

	var sound_btn := Button.new()
	sound_btn.text = "🔊"
	sound_btn.custom_minimum_size = Vector2(52, 48)
	sound_btn.pressed.connect(func():
		AudioManager.sfx_enabled = not AudioManager.sfx_enabled
		sound_btn.text = "🔊" if AudioManager.sfx_enabled else "🔇"
	)
	top_bar.add_child(sound_btn)

	var gift_btn := Button.new()
	gift_btn.text = "🎁+200"
	gift_btn.custom_minimum_size = Vector2(92, 48)
	ArcadeTheme.style_button(gift_btn, "gold")
	gift_btn.pressed.connect(func():
		SaveManager.meta["tokens"] = int(SaveManager.meta["tokens"]) + 200
		AudioManager.play_sfx("coin")
		SaveManager.save_meta()
	)
	top_bar.add_child(gift_btn)
	lobby_view.add_child(top_bar)

	# 5 Thumb-Friendly Meta Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 5)
	for pair in [["talents", "🌳天賦"], ["equip", "👑裝備"], ["gadgets", "🔮魔導"], ["units", "⚔️兵種"], ["machine", "🪙改裝"]]:
		var tb := Button.new()
		tb.text = pair[1]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 52)
		tb.add_theme_font_size_override("font_size", 17)
		var tid: String = pair[0]
		tb.pressed.connect(func(): lobby_tab = tid; AudioManager.play_sfx("tick"); _refresh_lobby())
		tab_row.add_child(tb)
		lobby_tab_btns[tid] = tb
	lobby_view.add_child(tab_row)

	# Scrollable Meta Content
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
		db.custom_minimum_size = Vector2(0, 48)
		var did: String = d_pair[0]
		db.pressed.connect(func():
			SaveManager.meta["difficulty"] = did
			AudioManager.play_sfx("tick")
			SaveManager.save_meta()
		)
		diff_row.add_child(db)
		lobby_diff_btns[did] = db
	lobby_view.add_child(diff_row)

	# 3 Launch Mode Buttons (Bottom Thumb Zone)
	var launch_row := HBoxContainer.new()
	launch_row.add_theme_constant_override("separation", 6)
	for m_pair in [["standard", "🚀 標準遠征", "emerald"], ["endless", "♾️ 無盡爬塔", "violet"], ["daily", "📅 每日挑戰", "cyan"]]:
		var mb := Button.new()
		mb.text = m_pair[1]
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0, 68)
		mb.add_theme_font_size_override("font_size", 18)
		ArcadeTheme.style_button(mb, m_pair[2])
		var mid: String = m_pair[0]
		mb.pressed.connect(func(): _launch_run(mid))
		launch_row.add_child(mb)
	lobby_view.add_child(launch_row)

func _refresh_lobby() -> void:
	var br := SaveManager.get_active_hero_branch()
	var br_txt := "⚔️連續劍" if br == "sword" else ("🐉召喚龍" if br == "dragon" else ("☄️流星雨" if br == "meteor" else "👑未覺醒"))
	var diff_id := str(SaveManager.meta.get("difficulty", "normal"))
	lobby_header_lbl.text = "🎰 星運兵團 · 🎟️%d · %s" % [int(SaveManager.meta.get("tokens", 0)), br_txt]
	lobby_header_lbl.add_theme_color_override("font_color", Color("#fde68a"))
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
	respec_btn.text = "♻️ 免費洗點（全額退還代幣）"
	respec_btn.custom_minimum_size = Vector2(0, 46)
	respec_btn.pressed.connect(func(): SaveManager.respec_hero_talents())
	lobby_content.add_child(respec_btn)

	for nid in ["root", "sword_1", "sword_2", "sword_ult", "dragon_1", "dragon_2", "dragon_ult", "meteor_1", "meteor_2", "meteor_ult"]:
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
		lbl.text = "%s (Lv.%d/%d)" % [str(n.get("name", nid)), cur_lv, max_lv]
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(150, 48)
		if cur_lv >= max_lv:
			if bool(n.get("capstone", false)):
				var br := str(n.get("branch", ""))
				btn.text = "✅ 已啟用" if SaveManager.get_active_hero_branch() == br else "⚡ 切換奧義"
				btn.pressed.connect(func(): SaveManager.meta["active_hero_branch"] = br; AudioManager.play_sfx("summon"); SaveManager.save_meta())
			else:
				btn.text = "MAX"
				btn.disabled = true
		else:
			btn.text = "🎟️ %d 升級" % cost if prereq else "🔒 需前置"
			btn.disabled = (not prereq) or int(SaveManager.meta["tokens"]) < cost
			btn.pressed.connect(func(): SaveManager.upgrade_hero_talent(nid))
		row.add_child(btn)
		lobby_content.add_child(row)

func _populate_equip_tab() -> void:
	var forge_row := HBoxContainer.new()
	var f1 := Button.new()
	f1.text = "⚒️ 鍛造 1 件 (🎟️15)"
	f1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f1.custom_minimum_size = Vector2(0, 50)
	f1.pressed.connect(func(): SaveManager.forge_chest(1))
	var f3 := Button.new()
	f3.text = "⚒️ 三連鍛造 (🎟️40)"
	f3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f3.custom_minimum_size = Vector2(0, 50)
	f3.pressed.connect(func(): SaveManager.forge_chest(3))
	forge_row.add_child(f1); forge_row.add_child(f3)
	lobby_content.add_child(forge_row)

	# Evolution Recipes
	var evo_title := Label.new()
	evo_title.text = "✨ T5 超進化合成配方（需兩件 T2+）"
	lobby_content.add_child(evo_title)
	for rec in GameData.equip_evolutions:
		var res_def: Dictionary = GameData.equipment.get(rec["result"], {})
		var n0: String = str(GameData.equipment.get(rec["need"][0], {}).get("name", rec["need"][0]))
		var n1: String = str(GameData.equipment.get(rec["need"][1], {}).get("name", rec["need"][1]))
		var eb := Button.new()
		eb.text = "⚡ %s = %s(T2+) + %s(T2+)" % [str(res_def.get("name", rec["result"])), n0, n1]
		eb.custom_minimum_size = Vector2(0, 46)
		eb.pressed.connect(func(): SaveManager.evolve_equipment(str(rec["id"])))
		lobby_content.add_child(eb)

	# Bag Items + Same-Item Merge
	var counts := {}
	for it in SaveManager.meta["equip_bag"]:
		var key := "%s|%d" % [it["def_id"], int(it["tier"])]
		counts[key] = int(counts.get(key, 0)) + 1

	for it in SaveManager.meta["equip_bag"]:
		var def: Dictionary = GameData.equipment.get(it["def_id"], {})
		var slot: String = str(def.get("slot", "weapon"))
		var is_eq: bool = (SaveManager.meta["equipped"].get(slot) == int(it["uid"]))
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s [T%d] (%s) %s" % [str(def.get("name", it["def_id"])), int(it["tier"]), slot, "✅裝備中" if is_eq else ""]
		row.add_child(lbl)

		var eq_btn := Button.new()
		eq_btn.text = "卸下" if is_eq else "裝備"
		eq_btn.custom_minimum_size = Vector2(84, 44)
		var uid := int(it["uid"])
		eq_btn.pressed.connect(func(): SaveManager.toggle_equip_item(uid))
		row.add_child(eq_btn)

		var key := "%s|%d" % [it["def_id"], int(it["tier"])]
		if int(counts.get(key, 0)) >= 2 and int(it["tier"]) < 4:
			var mg_btn := Button.new()
			mg_btn.text = "合成T%d" % (int(it["tier"]) + 1)
			mg_btn.custom_minimum_size = Vector2(96, 44)
			var did := str(it["def_id"])
			var tr := int(it["tier"])
			mg_btn.pressed.connect(func(): SaveManager.merge_same_equipment(did, tr))
			row.add_child(mg_btn)
		lobby_content.add_child(row)

func _populate_gadgets_tab() -> void:
	var eq_list: Array = SaveManager.meta.get("equipped_gadgets", [])
	var info := Label.new()
	info.text = "🔮 魔導具選配（已攜帶 %d / 5，戰鬥中顯示於拇指熱鍵列）" % eq_list.size()
	lobby_content.add_child(info)

	for gid in GameData.gadgets.keys():
		var g: Dictionary = GameData.gadgets[gid]
		var unlocked: bool = bool(SaveManager.meta["unlocked_gadgets"].get(gid, false))
		var lv: int = int(SaveManager.meta["gadget_levels"].get(gid, 1))
		var equipped: bool = gid in eq_list
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  %s" % [str(GADGET_SHORT.get(gid, g["name"])), ("Lv.%d/%d %s" % [lv, int(g.get("max_lv", 3)), "✅攜帶" if equipped else ""]) if unlocked else "🔒未解鎖"]
		row.add_child(lbl)

		if unlocked:
			var tog := Button.new()
			tog.text = "卸下" if equipped else "攜帶"
			tog.custom_minimum_size = Vector2(78, 44)
			tog.pressed.connect(func(): SaveManager.toggle_equip_gadget(gid))
			row.add_child(tog)

		var ub := Button.new()
		ub.custom_minimum_size = Vector2(120, 44)
		if not unlocked:
			var uc := int(g.get("unlock_cost", 20))
			ub.text = "解鎖 🎟️%d" % uc
			ub.disabled = int(SaveManager.meta["tokens"]) < uc
		elif lv >= int(g.get("max_lv", 3)):
			ub.text = "MAX"
			ub.disabled = true
		else:
			var c := int(g.get("upg_base", 14)) + (lv - 1) * int(g.get("upg_step", 16))
			ub.text = "升級 🎟️%d" % c
			ub.disabled = int(SaveManager.meta["tokens"]) < c
		ub.pressed.connect(func(): SaveManager.unlock_or_upgrade_gadget(gid))
		row.add_child(ub)
		lobby_content.add_child(row)

func _populate_units_tab() -> void:
	for uid in GameData.units.keys():
		var u: Dictionary = GameData.units[uid]
		if bool(u.get("summon_only", false)):
			continue
		var unlocked: bool = bool(SaveManager.meta["unlocked_units"].get(uid, false))
		var lv: int = int(SaveManager.meta["unit_levels"].get(uid, 1))
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s  (Lv.%d/5)" % [str(u.get("name", uid)), lv] if unlocked else "%s 🔒" % str(u.get("name", uid))
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(130, 44)
		if not unlocked:
			var uc := int(u.get("unlock_cost", 40))
			btn.text = "解鎖 🎟️%d" % uc
			btn.disabled = int(SaveManager.meta["tokens"]) < uc
		elif lv >= 5:
			btn.text = "MAX"
			btn.disabled = true
		else:
			var c := 12 + (lv - 1) * 14
			btn.text = "升級 🎟️%d" % c
			btn.disabled = int(SaveManager.meta["tokens"]) < c
		btn.pressed.connect(func(): SaveManager.upgrade_unit(uid))
		row.add_child(btn)
		lobby_content.add_child(row)

func _populate_machine_tab() -> void:
	var items := [
		["coin_gen", "🪙 產幣機芯 (+0.22幣/秒)", 14, 16, 5],
		["castle_hp", "🏰 主城加固 (+12 HP)", 12, 14, 5],
		["nudge_kit", "⚙️ 步進擴充 (前後1格各+1次)", 18, 22, 3],
		["army_cap", "🚩 軍團編制 (出戰上限+1)", 22, 26, 3],
		["token_boost", "🎟️ 代幣加成 (結算+25%)", 20, 24, 4]
	]
	for it in items:
		var mid: String = it[0]
		var lv := int(SaveManager.meta["machine"].get(mid, 0))
		var cost := int(it[2]) + lv * int(it[3])
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s (Lv.%d/%d)" % [it[1], lv, int(it[4])]
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(130, 46)
		if lv >= int(it[4]):
			btn.text = "MAX"
			btn.disabled = true
		else:
			btn.text = "改裝 🎟️%d" % cost
			btn.disabled = int(SaveManager.meta["tokens"]) < cost
		btn.pressed.connect(func(): SaveManager.upgrade_machine(mid, int(it[2]), int(it[3]), int(it[4])))
		row.add_child(btn)
		lobby_content.add_child(row)

func _launch_run(mode: String) -> void:
	run_mgr.start_new_run(mode)
	AudioManager.play_sfx("summon")
	_switch_screen("map")

# ==============================================================================
# 2. EXPEDITION MAP SCREEN
# ==============================================================================
func _render_map() -> void:
	_clear_children(map_view)
	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.text = "🗺️ 遠征路線  F%d%s\n🏰 %d/%d  ·  🪙 %d 金幣" % [
		run_mgr.floor_num,
		("" if run_mgr.mode == "endless" else "/%d" % run_mgr.max_floors),
		run_mgr.castle_hp, run_mgr.castle_max_hp, run_mgr.gold
	]
	map_view.add_child(hdr)

	if not status_toast.is_empty():
		var toast := Label.new()
		toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast.text = status_toast
		map_view.add_child(toast)
		status_toast = ""

	for node in run_mgr.map_choices:
		var nb := Button.new()
		nb.custom_minimum_size = Vector2(0, 110)
		nb.add_theme_font_size_override("font_size", 20)
		nb.text = "%s %s\n%s" % [node["icon"], node["title"], node["desc"]]
		var ntype: String = str(node["type"])
		var style_k := "crimson" if ntype in ["boss", "elite"] else ("emerald" if ntype == "camp" else ("gold" if ntype == "shop" else "cyan"))
		ArcadeTheme.style_button(nb, style_k)
		nb.pressed.connect(func(): _enter_map_node(ntype))
		map_view.add_child(nb)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.add_child(spacer)

	var back_btn := Button.new()
	back_btn.text = "🏛️ 放棄本次遠征並返回大廳"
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
# 3. LIVE ATB LITTLE MARY BATTLE SCREEN
# ==============================================================================
func _build_battle_ui() -> void:
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 5)
	hud_label = Label.new()
	hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_label.add_theme_font_size_override("font_size", 18)
	hud_label.add_theme_color_override("font_color", Color("#fde68a"))
	top_h.add_child(hud_label)

	speed_btn = Button.new()
	speed_btn.text = "1x"
	speed_btn.custom_minimum_size = Vector2(54, 44)
	speed_btn.pressed.connect(func():
		engine.speed_mult = 1.5 if engine.speed_mult < 1.2 else (2.0 if engine.speed_mult < 1.8 else 1.0)
		speed_btn.text = "%.1fx" % engine.speed_mult if engine.speed_mult == 1.5 else "%dx" % int(engine.speed_mult)
		AudioManager.play_sfx("tick")
	)
	top_h.add_child(speed_btn)

	var b_bgm := Button.new()
	b_bgm.text = "🎵"
	b_bgm.custom_minimum_size = Vector2(48, 44)
	b_bgm.pressed.connect(func():
		AudioManager.bgm_enabled = not AudioManager.bgm_enabled
		b_bgm.text = "🎵" if AudioManager.bgm_enabled else "🔕"
	)
	top_h.add_child(b_bgm)

	pause_btn = Button.new()
	pause_btn.text = "⏸️"
	pause_btn.custom_minimum_size = Vector2(48, 44)
	pause_btn.pressed.connect(func(): engine.paused = not engine.paused; pause_btn.text = "▶" if engine.paused else "⏸️")
	top_h.add_child(pause_btn)
	battle_view.add_child(top_h)

	# Castle HP Bar
	castle_hp_bar = ProgressBar.new()
	castle_hp_bar.custom_minimum_size = Vector2(0, 20)
	castle_hp_bar.show_percentage = false
	ArcadeTheme.style_bar(castle_hp_bar, Color("#10b981"), Color("#6ee7b7"))
	battle_view.add_child(castle_hp_bar)

	var meters := HBoxContainer.new()
	meters.add_theme_constant_override("separation", 6)
	coin_bar = ProgressBar.new()
	coin_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coin_bar.custom_minimum_size = Vector2(0, 14)
	coin_bar.show_percentage = false
	ArcadeTheme.style_bar(coin_bar, Color("#f59e0b"), Color("#fde68a"))
	fever_bar = ProgressBar.new()
	fever_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fever_bar.custom_minimum_size = Vector2(0, 14)
	ArcadeTheme.style_bar(fever_bar, Color("#a855f7"), Color("#f0abfc"))
	master_atb_bar = ProgressBar.new()
	master_atb_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	master_atb_bar.custom_minimum_size = Vector2(0, 14)
	master_atb_bar.show_percentage = false
	ArcadeTheme.style_bar(master_atb_bar, Color("#06b6d4"), Color("#67e8f9"))
	meters.add_child(coin_bar); meters.add_child(fever_bar); meters.add_child(master_atb_bar)
	battle_view.add_child(meters)

	var board_holder := Control.new()
	board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_holder.custom_minimum_size = Vector2(0, 560)
	battle_view.add_child(board_holder)

	wheel_buttons.clear()
	for i in range(16):
		var c := WheelEngine.PERIMETER_COORDS[i]
		var slot_btn := Button.new()
		slot_btn.anchor_left = c.x * 0.2; slot_btn.anchor_right = (c.x + 1) * 0.2
		slot_btn.anchor_top = c.y * 0.2; slot_btn.anchor_bottom = (c.y + 1) * 0.2
		slot_btn.offset_left = 3; slot_btn.offset_right = -3
		slot_btn.offset_top = 3; slot_btn.offset_bottom = -3
		slot_btn.add_theme_font_size_override("font_size", 15)
		board_holder.add_child(slot_btn)
		wheel_buttons.append(slot_btn)

	var arena := PanelContainer.new()
	arena.anchor_left = 0.2; arena.anchor_right = 0.8
	arena.anchor_top = 0.2; arena.anchor_bottom = 0.8
	arena.offset_left = 6; arena.offset_right = -6
	arena.offset_top = 6; arena.offset_bottom = -6
	arena.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d152e"), Color("#38bdf8"), 14, 2, 6))
	board_holder.add_child(arena)

	var arena_vbox := VBoxContainer.new()
	arena_vbox.add_theme_constant_override("separation", 5)
	arena.add_child(arena_vbox)

	enemies_box = VBoxContainer.new()
	enemies_box.add_theme_constant_override("separation", 4)
	arena_vbox.add_child(enemies_box)

	var army_sc := ScrollContainer.new()
	army_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	army_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	army_grid = GridContainer.new()
	army_grid.columns = 2
	army_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	army_grid.add_theme_constant_override("h_separation", 4)
	army_grid.add_theme_constant_override("v_separation", 4)
	army_sc.add_child(army_grid)
	arena_vbox.add_child(army_sc)

	banner_label = Label.new()
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.add_theme_font_size_override("font_size", 14)
	banner_label.add_theme_color_override("font_color", Color("#fef08a"))
	arena_vbox.add_child(banner_label)

	gadget_row = HBoxContainer.new()
	gadget_row.add_theme_constant_override("separation", 5)
	battle_view.add_child(gadget_row)

	hilo_bar = HBoxContainer.new()
	hilo_bar.visible = false
	for pick in [["high", "🔴 押大 (4・5・6)", "crimson"], ["low", "🔵 押小 (1・2・3)", "cyan"]]:
		var hb := Button.new()
		hb.text = pick[1]
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.custom_minimum_size = Vector2(0, 56)
		ArcadeTheme.style_button(hb, pick[2])
		var p_val: String = pick[0]
		hb.pressed.connect(func(): hilo_bar.visible = false; engine.use_gadget("hi_lo", p_val))
		hilo_bar.add_child(hb)
	battle_view.add_child(hilo_bar)

	fever_btn = Button.new()
	fever_btn.text = "🚂 FEVER 100%%！免費 3 燈火車（不漲價）"
	fever_btn.custom_minimum_size = Vector2(0, 62)
	fever_btn.visible = false
	fever_btn.add_theme_font_size_override("font_size", 19)
	ArcadeTheme.style_button(fever_btn, "violet")
	fever_btn.pressed.connect(func(): _spin_wheel(true))
	battle_view.add_child(fever_btn)

	spin_btn = Button.new()
	spin_btn.custom_minimum_size = Vector2(0, 84)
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
		gb.custom_minimum_size = Vector2(0, 68)
		gb.add_theme_font_size_override("font_size", 15)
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
	for s in range(1, steps + 1):
		engine.wheel.cursor_idx = (engine.wheel.cursor_idx + 1) % 16
		AudioManager.play_sfx("tick")
		_refresh_battle_ui()
		var p := float(s) / float(steps)
		var delay := 0.08 if p > 0.85 else (0.042 if p > 0.7 else 0.018)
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

	fever_bar.value = engine.fever
	master_atb_bar.visible = not engine.equip_bonuses.get("evo_skills", []).is_empty()
	banner_label.text = engine.banner_text
	fever_btn.visible = engine.fever >= 100 and not engine.spinning

	var hero_short := "⚔️連續劍" if engine.hero_branch == "sword" else ("🐉召喚龍" if engine.hero_branch == "dragon" else ("☄️流星雨" if engine.hero_branch == "meteor" else "👑領主技"))
	for i in range(16):
		var s: Dictionary = engine.wheel.slots[i]
		var def_id: String = s["def_id"]
		var adj := engine.wheel.get_adjacency_bonus(i)
		var has_aura: bool = (int(adj["lv_bonus"]) > 0 or int(adj["shield_bonus"]) > 0 or int(adj["atb_bonus"]) > 0) and GameData.units.has(def_id)
		var txt: String = hero_short if def_id == "hero_art" else str(SLOT_ICONS.get(def_id, def_id))
		var tags := ""
		if str(s.get("enchant", "")) == "magnet":
			tags += "🧲"
		if has_aura:
			tags += "✨"
		if int(s.get("level", 1)) > 1:
			tags += "L%d" % int(s["level"])
		if not tags.is_empty():
			txt += "\n" + tags
		if bool(s["frozen"]):
			txt = "❄️" + txt
		wheel_buttons[i].text = txt
		ArcadeTheme.style_wheel_slot(wheel_buttons[i], def_id, i == engine.wheel.cursor_idx, bool(s["frozen"]))

	# Rebuild Rich Clickable Enemy Cards (Tap to focus fire!)
	_clear_children(enemies_box)
	enemy_atb_bars.clear()
	for ei in range(engine.enemies.size()):
		var en: Dictionary = engine.enemies[ei]
		var dead := int(en["hp"]) <= 0
		var is_target := (ei == engine.target_idx and not dead)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(
			Color("#1e1326") if not dead else Color("#121521"),
			Color("#facc15") if is_target else (Color("#fb7185") if not dead else Color("#334155")),
			10, 2 if is_target else 1, 5
		))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		var status_str := ""
		if int(en["shield"]) > 0:
			status_str += " 🛡️%d" % int(en["shield"])
		if int(en["poison"]) > 0:
			status_str += " ☠️%d" % int(en["poison"])
		if int(en["reflect"]) > 0:
			status_str += " 🌵%d" % int(en["reflect"])
		var dist_str := "⚠️貼臉" if int(en["dist"]) == 0 else "距%d" % int(en["dist"])

		var hdr_btn := Button.new()
		hdr_btn.flat = true
		hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		hdr_btn.add_theme_font_size_override("font_size", 14)
		hdr_btn.add_theme_color_override("font_color", Color("#64748b") if dead else (Color("#fef08a") if is_target else Color("#fda4af")))
		hdr_btn.text = "%s%s  %d/%d  %s%s" % ["🎯 " if is_target else "👹 ", en["name"], en["hp"], en["max_hp"], dist_str, status_str]
		var idx_cap := ei
		hdr_btn.pressed.connect(func():
			if int(engine.enemies[idx_cap]["hp"]) > 0:
				engine.target_idx = idx_cap
				AudioManager.play_sfx("tick")
				_refresh_battle_ui()
		)
		vb.add_child(hdr_btn)

		var hp_b := ProgressBar.new()
		hp_b.custom_minimum_size = Vector2(0, 10)
		hp_b.show_percentage = false
		hp_b.max_value = float(maxi(1, int(en["max_hp"])))
		hp_b.value = float(en["hp"])
		ArcadeTheme.style_bar(hp_b, Color("#ef4444"), Color("#fca5a5"))
		vb.add_child(hp_b)

		var atb_b := ProgressBar.new()
		atb_b.custom_minimum_size = Vector2(0, 7)
		atb_b.show_percentage = false
		atb_b.max_value = 100.0
		atb_b.value = float(en["atb"])
		ArcadeTheme.style_bar(atb_b, Color("#38bdf8") if engine.enemy_freeze_timer > 0.0 else Color("#f59e0b"), Color("#fde68a"))
		vb.add_child(atb_b)
		enemy_atb_bars.append(atb_b)

		if bool(en.get("has_rage", false)) and not dead:
			var rage_b := ProgressBar.new()
			rage_b.custom_minimum_size = Vector2(0, 6)
			rage_b.show_percentage = false
			rage_b.max_value = 100.0
			rage_b.value = float(en.get("rage", 0.0))
			ArcadeTheme.style_bar(rage_b, Color("#c026d3"), Color("#f0abfc"))
			vb.add_child(rage_b)

		card.add_child(vb)
		enemies_box.add_child(card)

	# Rebuild Rich 2-Column Ally Unit Cards (HP + ATB + Ult Charge)
	_clear_children(army_grid)
	ally_atb_bars.clear()
	for u in engine.army:
		var is_front: bool = (str(u["cat"]) == "front")
		var ucard := PanelContainer.new()
		ucard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ucard.add_theme_stylebox_override("panel", ArcadeTheme.make_box(
			Color("#11263d") if is_front else Color("#122e2a"),
			Color("#38bdf8") if is_front else Color("#34d399"),
			8, 1, 4
		))
		var uvb := VBoxContainer.new()
		uvb.add_theme_constant_override("separation", 2)
		var star_txt := "★%d" % int(u["star"]) if int(u["star"]) > 1 else ""
		var sh_txt := "🛡️%d" % int(u["shield"]) if int(u["shield"]) > 0 else ""
		var ulbl := Label.new()
		ulbl.add_theme_font_size_override("font_size", 13)
		ulbl.add_theme_color_override("font_color", Color("#e0f2fe") if is_front else Color("#d1fae5"))
		ulbl.text = "%s%s%s %d" % ["🛡️" if is_front else "🏹", u["name"], star_txt, int(u["hp"])] + (" " + sh_txt if not sh_txt.is_empty() else "")
		uvb.add_child(ulbl)

		var uhp := ProgressBar.new()
		uhp.custom_minimum_size = Vector2(0, 7)
		uhp.show_percentage = false
		uhp.max_value = float(maxi(1, int(u["max_hp"])))
		uhp.value = float(u["hp"])
		ArcadeTheme.style_bar(uhp, Color("#22c55e"), Color("#86efac"))
		uvb.add_child(uhp)

		var uatb := ProgressBar.new()
		uatb.custom_minimum_size = Vector2(0, 6)
		uatb.show_percentage = false
		uatb.max_value = 100.0
		uatb.value = float(u["atb"])
		ArcadeTheme.style_bar(uatb, Color("#38bdf8"), Color("#bae6fd"))
		uvb.add_child(uatb)
		ally_atb_bars.append(uatb)

		if bool(u["has_ult"]):
			var uult := ProgressBar.new()
			uult.custom_minimum_size = Vector2(0, 6)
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
	spin_btn.text = "🎰 跑燈中..." if engine.spinning else ("🪙 投幣 %d 直接召喚（第%d抽）" % [cost, engine.wheel.spin_count + 1] if can_spin else "🪙 儲幣中 (%d / %d)" % [engine.gold, cost])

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
# 4. REWARD DRAFT / SHOP / CAMP / RESULT OVERLAYS
# ==============================================================================
func _render_reward() -> void:
	_clear_children(overlay_view)
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#fde68a"))
	title.text = "🎁 戰利品三選一（F%d 勝利！）" % run_mgr.floor_num
	overlay_view.add_child(title)

	if not run_mgr.dropped_equip.is_empty():
		var eq_def: Dictionary = GameData.equipment.get(run_mgr.dropped_equip["def_id"], {})
		var drop_lbl := Label.new()
		drop_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		drop_lbl.add_theme_color_override("font_color", Color("#f0abfc"))
		drop_lbl.text = "👑 額外掉落主人裝備：【%s [T%d]】（已收入大廳裝備庫）" % [str(eq_def.get("name", "")), int(run_mgr.dropped_equip["tier"])]
		overlay_view.add_child(drop_lbl)

	if run_mgr.pending_place_def_id.is_empty():
		for ch in run_mgr.reward_choices:
			var cb := Button.new()
			cb.custom_minimum_size = Vector2(0, 108)
			cb.add_theme_font_size_override("font_size", 20)
			cb.text = "%s\n%s" % [ch["title"], ch["desc"]]
			ArcadeTheme.style_button(cb, "cyan")
			var did: String = str(ch["def_id"])
			cb.pressed.connect(func(): run_mgr.pending_place_def_id = did; _render_reward())
			overlay_view.add_child(cb)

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
	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", Color("#fde68a"))
	hdr.text = "🛒 星運黑市商店  ·  🪙 %d 金幣  ·  🏰 %d/%d" % [run_mgr.gold, run_mgr.castle_hp, run_mgr.castle_max_hp]
	overlay_view.add_child(hdr)

	if not run_mgr.pending_place_def_id.is_empty():
		_render_slot_picker(func(): _render_shop())
		return

	if not status_toast.is_empty():
		var t := Label.new()
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_color_override("font_color", Color("#6ee7b7"))
		t.text = status_toast
		overlay_view.add_child(t)

	for i in range(run_mgr.shop_stock.size()):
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

	var leave_btn := Button.new()
	leave_btn.text = "➡️ 離開商店，前往下一層"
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
	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", Color("#fde68a"))
	hdr.text = "🔥 前線營火  ·  🏰 %d/%d HP" % [run_mgr.castle_hp, run_mgr.castle_max_hp]
	overlay_view.add_child(hdr)

	var heal_btn := Button.new()
	heal_btn.text = "💚 主城緊急修復（恢復 35% 最大生命）"
	heal_btn.custom_minimum_size = Vector2(0, 92)
	ArcadeTheme.style_button(heal_btn, "emerald")
	heal_btn.pressed.connect(func():
		status_toast = run_mgr.camp_heal()
		run_mgr.advance_floor()
		_switch_screen("map")
	)
	overlay_view.add_child(heal_btn)

	var ench_btn := Button.new()
	ench_btn.text = "🧲 營火免費附魔（隨機兵格獲得 x3 磁吸權重）"
	ench_btn.custom_minimum_size = Vector2(0, 92)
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
	hint.add_theme_color_override("font_color", Color("#7dd3fc"))
	hint.text = "👇 點選輪盤任一格置入【%s】（點相同兵格則直接升級！）" % str(SLOT_ICONS.get(run_mgr.pending_place_def_id, run_mgr.pending_place_def_id))
	overlay_view.add_child(hint)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for i in range(16):
		var s: Dictionary = run_mgr.wheel.slots[i]
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 82)
		b.disabled = (s["def_id"] == "hero_art")
		b.text = "#%d %s\nLv.%d" % [i + 1, str(SLOT_ICONS.get(s["def_id"], s["def_id"])), int(s["level"])]
		ArcadeTheme.style_wheel_slot(b, str(s["def_id"]), false, false)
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
	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 28)
	hdr.add_theme_color_override("font_color", Color("#fde68a") if run_won_flag else Color("#fda4af"))
	hdr.text = ("🏆 遠征大捷！" if run_won_flag else "💀 主城淪陷！") + "\n抵達層數：F%d  ·  勝場：%d\n🎟️ 結算獲得 +%d 星運代幣" % [
		run_mgr.floor_num, run_mgr.battles_won, run_mgr.last_earned_tokens
	]
	overlay_view.add_child(hdr)

	var retry_btn := Button.new()
	retry_btn.text = "🔄 立即再戰一局"
	retry_btn.custom_minimum_size = Vector2(0, 82)
	retry_btn.add_theme_font_size_override("font_size", 20)
	ArcadeTheme.style_button(retry_btn, "emerald")
	retry_btn.pressed.connect(func(): _launch_run(run_mgr.mode))
	overlay_view.add_child(retry_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "🏛️ 返回大廳升級天賦 / 合成裝備"
	lobby_btn.custom_minimum_size = Vector2(0, 82)
	lobby_btn.add_theme_font_size_override("font_size", 20)
	ArcadeTheme.style_button(lobby_btn, "gold")
	lobby_btn.pressed.connect(func(): _switch_screen("lobby"))
	overlay_view.add_child(lobby_btn)

func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()

func _append_log(msg: String) -> void:
	log_label.append_text(msg + "\n")
