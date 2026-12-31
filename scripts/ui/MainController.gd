extends Control
## Starluck Mary ATB v1.0.0 — Mobile-First 9:16 Roguelite Controller
## Features: Hero Level/EXP & Attribute Points, Interactive 2D Constellation Star Chart (星盤),
## Level-Gated Feature Unlocks with Contextual Modals, 5-Tab RPG Lobby & Fingertip Ergonomics.

@onready var engine: ATBBattleEngine = $ATBBattleEngine
@onready var vfx_layer: VFXLayer = $VFXLayer
@onready var left_sidebar: PanelContainer = $SafeArea/Columns/LeftSidebar
@onready var center_machine: PanelContainer = $SafeArea/Columns/CenterMachine
@onready var right_sidebar: PanelContainer = $SafeArea/Columns/RightSidebar

var run_mgr: RunManager = RunManager.new()
var screen_mode: String = "lobby" # "lobby" | "map" | "battle" | "reward" | "shop" | "camp" | "result"
var lobby_tab: String = "stage" # "camp" | "equip" | "stage" | "talents" | "dungeon"
var camp_subtab: String = "units" # "units" | "machine" | "gadgets"
var equip_filter: String = "all" # "all" | "weapon" | "armor" | "accessory"
var selected_equip_uid: int = -1
var selected_star_id: String = "root"
var show_evo_drawer: bool = false
var show_attr_drawer: bool = false
var run_won_flag: bool = false
var status_toast: String = ""

# Root & Backdrop
var screen_stack: Control
var bg_tex_rect: TextureRect
var bg_tint: ColorRect
var lobby_view: VBoxContainer
var lobby_header_lbl: Label
var lobby_lv_lbl: Label
var lobby_xp_bar: ProgressBar
var lobby_power_lbl: Label
var lobby_token_lbl: Label
var lobby_sweep_lbl: Label
var lobby_attr_btn: Button
var lobby_body: VBoxContainer
var lobby_nav_btns: Dictionary = {}
var lobby_nav_badges: Dictionary = {}
var unlock_overlay: ColorRect
var unlock_card_vb: VBoxContainer
var thor_overlay: ThorSlotOverlay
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
var battle_stage: BattleStage2D
var wheel_cells: Array[Dictionary] = []
var gadget_deck: VBoxContainer
var gadget_buttons: Dictionary = {}
var hilo_bar: HBoxContainer
var fever_btn: Button
var spin_btn: Button
var log_label: RichTextLabel
var pause_btn: Button
var speed_btn: Button

const SLOT_SHORT := {
	"shield_guard": "重裝盾兵", "paladin": "聖殿騎士", "archer": "精靈弓手", "assassin": "暗影刺客",
	"pyro_mage": "烈焰法師", "cleric": "聖光牧師", "venom_ranger": "淬毒遊俠", "dragon_rider": "聖龍騎士",
	"hero_art": "聖劍奧義", "blank_gear": "齒輪空轉", "lucky_train": "雷神777",
	"war_horn": "進軍號角", "supply_crate": "王國補給", "boss_bomb": "魔軍炸彈"
}

const GADGET_SHORT := {
	"step_back": "⏪後1格", "step_fwd": "⏩前1格", "hi_lo": "🎲比大小",
	"echo_copy": "⚡再召", "emp_defuse": "🧲拆彈", "time_freeze": "❄️凍結",
	"wheel_shuffle": "🌀重洗", "hero_lock": "🎯直達"
}

const STAGE_NAMES := {
	1: "微光林地前哨",
	2: "哥布林商道",
	3: "荊棘石像隘口",
	4: "霜骨法師高塔",
	5: "暗影要塞外城",
	6: "堅城霸主王座"
}

const NAV_TAB_DEFS := [
	{ "id": "camp",    "label": "🏕️\n營地", "name": "騎士團營地", "feat": "camp" },
	{ "id": "equip",   "label": "🛡️\n裝備", "name": "主角裝備系統", "feat": "equip" },
	{ "id": "stage",   "label": "🗺️\n關卡", "name": "關卡主頁", "feat": "stage" },
	{ "id": "talents", "label": "✨\n星盤", "name": "主角天賦星盤", "feat": "star_chart" },
	{ "id": "dungeon", "label": "🌀\n副本", "name": "特殊挑戰副本", "feat": "dungeon" }
]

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

	bg_tex_rect = TextureRect.new()
	bg_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex_rect.texture = ArcadeTheme.get_art("bg_campfire_home")
	screen_stack.add_child(bg_tex_rect)

	bg_tint = ColorRect.new()
	bg_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tint.color = Color(0.03, 0.05, 0.12, 0.24)
	bg_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_stack.add_child(bg_tint)

	lobby_view = _make_padded_vbox(0)
	lobby_view.add_theme_constant_override("separation", 0)
	map_view = _make_padded_vbox(14)
	battle_view = _make_padded_vbox(8)
	var bmc: MarginContainer = battle_view.get_parent()
	bmc.add_theme_constant_override("margin_bottom", 14)
	overlay_view = _make_padded_vbox(14)

	_build_lobby_shell()
	_build_battle_ui()
	_build_unlock_modal()

	thor_overlay = ThorSlotOverlay.new()
	thor_overlay.thor_completed.connect(_on_thor_slot_completed)
	screen_stack.add_child(thor_overlay)

func _build_unlock_modal() -> void:
	unlock_overlay = ColorRect.new()
	unlock_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	unlock_overlay.color = Color(0.02, 0.03, 0.08, 0.78)
	unlock_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	unlock_overlay.visible = false
	screen_stack.add_child(unlock_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	unlock_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(650, 0)
	card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0e172ef8"), Color("#fbbf24"), 18, 4, 20))
	center.add_child(card)

	unlock_card_vb = VBoxContainer.new()
	unlock_card_vb.add_theme_constant_override("separation", 14)
	card.add_child(unlock_card_vb)

func _check_pending_unlock_modal() -> void:
	if screen_mode != "lobby" or unlock_overlay == null or unlock_overlay.visible:
		return
	var notice := SaveManager.pop_pending_unlock_notice()
	if notice.is_empty():
		return
	_show_unlock_notice(notice)

func _show_unlock_notice(notice: Dictionary) -> void:
	_clear_children(unlock_card_vb)

	var badge := Label.new()
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 20)
	badge.add_theme_color_override("font_color", Color("#7dd3fc"))
	badge.text = "🎉 主角升級！Lv.%d（已獲得屬性點）" % int(notice.get("new_level", SaveManager.get_hero_level()))
	unlock_card_vb.add_child(badge)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#fde047"))
	title.text = "%s 解鎖新功能：%s" % [str(notice.get("icon", "✨")), str(notice.get("title", ""))]
	unlock_card_vb.add_child(title)

	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 20)
	desc.add_theme_color_override("font_color", Color("#f8fafc"))
	desc.text = str(notice.get("desc", ""))
	unlock_card_vb.add_child(desc)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)

	var close_btn := Button.new()
	close_btn.text = "稍後再看"
	close_btn.custom_minimum_size = Vector2(160, 84)
	close_btn.add_theme_font_size_override("font_size", 19)
	ArcadeTheme.style_button(close_btn, "nav_idle")
	close_btn.pressed.connect(func():
		AudioManager.play_sfx("tick")
		unlock_overlay.visible = false
		_check_pending_unlock_modal()
	)
	btn_row.add_child(close_btn)

	var target_tab := str(notice.get("tab", "stage"))
	var go_btn := Button.new()
	go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_btn.custom_minimum_size = Vector2(0, 84)
	go_btn.add_theme_font_size_override("font_size", 22)
	go_btn.text = "✨ 立即前往體驗 ▶"
	ArcadeTheme.style_button(go_btn, "yellow_cta")
	go_btn.pressed.connect(func():
		AudioManager.play_sfx("summon")
		unlock_overlay.visible = false
		lobby_tab = target_tab
		if target_tab == "equip" and SaveManager.get_attr_points() > 0:
			show_attr_drawer = true
		_refresh_lobby()
	)
	btn_row.add_child(go_btn)
	unlock_card_vb.add_child(btn_row)
	unlock_overlay.visible = true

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

	if target == "battle":
		bg_tex_rect.texture = ArcadeTheme.get_art("bg_lobby")
		bg_tint.color = Color(0.02, 0.04, 0.10, 0.84)
		AudioManager.set_bgm_mode("boss" if run_mgr.current_node_type == "boss" else "battle")
	else:
		engine.stop_battle()
		if thor_overlay != null:
			thor_overlay.active = false
			thor_overlay.visible = false
		AudioManager.set_bgm_mode("lobby")
		if target != "lobby":
			bg_tex_rect.texture = ArcadeTheme.get_art("bg_lobby")
			bg_tint.color = Color(0.03, 0.05, 0.12, 0.60)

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
# 1. MOBILE RPG 5-TAB LOBBY SHELL (TOP BAR + BODY + BOTTOM 5-TAB DOCK)
# ==============================================================================
func _build_lobby_shell() -> void:
	# --- A. Shared Top Resource Bar (Hero Lv + EXP Bar + Combat Power + Fingertip Controls) ---
	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1426e8"), Color("#475569"), 0, 1, 8))
	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 6)
	top_bar.add_child(top_vb)

	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 8)

	var avatar := ArcadeTheme.make_portrait("hero_lord", Vector2(68, 68), Color("#fbbf24"), 2)
	thb.add_child(avatar)

	var id_vb := VBoxContainer.new()
	id_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_vb.add_theme_constant_override("separation", 3)
	lobby_lv_lbl = Label.new()
	lobby_lv_lbl.add_theme_font_size_override("font_size", 16)
	lobby_lv_lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	id_vb.add_child(lobby_lv_lbl)

	lobby_xp_bar = ProgressBar.new()
	lobby_xp_bar.custom_minimum_size = Vector2(0, 10)
	lobby_xp_bar.show_percentage = false
	ArcadeTheme.style_bar(lobby_xp_bar, Color("#38bdf8"), Color("#bae6fd"))
	id_vb.add_child(lobby_xp_bar)

	var pow_pill := PanelContainer.new()
	pow_pill.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#1f1608e0"), Color("#b45309"), 6, 1, 3))
	lobby_power_lbl = Label.new()
	lobby_power_lbl.add_theme_font_size_override("font_size", 15)
	lobby_power_lbl.add_theme_color_override("font_color", Color("#fbbf24"))
	pow_pill.add_child(lobby_power_lbl)
	id_vb.add_child(pow_pill)
	thb.add_child(id_vb)

	lobby_header_lbl = Label.new()
	lobby_header_lbl.visible = false
	thb.add_child(lobby_header_lbl)

	var res_top := HBoxContainer.new()
	res_top.add_theme_constant_override("separation", 6)

	var tok_box := PanelContainer.new()
	tok_box.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#131c30e8"), Color("#eab308"), 8, 1, 6))
	lobby_token_lbl = Label.new()
	lobby_token_lbl.add_theme_font_size_override("font_size", 16)
	lobby_token_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	tok_box.add_child(lobby_token_lbl)
	res_top.add_child(tok_box)

	var swp_box := PanelContainer.new()
	swp_box.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#131c30e8"), Color("#22c55e"), 8, 1, 6))
	lobby_sweep_lbl = Label.new()
	lobby_sweep_lbl.add_theme_font_size_override("font_size", 16)
	lobby_sweep_lbl.add_theme_color_override("font_color", Color("#86efac"))
	swp_box.add_child(lobby_sweep_lbl)
	res_top.add_child(swp_box)
	thb.add_child(res_top)
	top_vb.add_child(thb)

	# Row 2: Comfortable Fingertip Utility Row (🎵 / 🔊 / 📊屬性配點 / 🎁補給+XP)
	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 8)

	var bgm_btn := Button.new()
	bgm_btn.text = "🎵 音樂"
	bgm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_btn.custom_minimum_size = Vector2(0, 50)
	bgm_btn.add_theme_font_size_override("font_size", 15)
	bgm_btn.pressed.connect(func():
		AudioManager.bgm_enabled = not AudioManager.bgm_enabled
		bgm_btn.text = "🎵 音樂" if AudioManager.bgm_enabled else "🔕 靜音"
	)
	var sfx_btn := Button.new()
	sfx_btn.text = "🔊 音效"
	sfx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_btn.custom_minimum_size = Vector2(0, 50)
	sfx_btn.add_theme_font_size_override("font_size", 15)
	sfx_btn.pressed.connect(func():
		AudioManager.sfx_enabled = not AudioManager.sfx_enabled
		sfx_btn.text = "🔊 音效" if AudioManager.sfx_enabled else "🔇 靜音"
	)
	lobby_attr_btn = Button.new()
	lobby_attr_btn.text = "📊 屬性"
	lobby_attr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_attr_btn.custom_minimum_size = Vector2(0, 50)
	lobby_attr_btn.add_theme_font_size_override("font_size", 15)
	lobby_attr_btn.pressed.connect(func():
		if not SaveManager.is_feature_unlocked("equip"):
			status_toast = "🔒 主角達 Lv.2 解鎖屬性配點與裝備！（通關獲取經驗快速升級）"
			AudioManager.play_sfx("tick")
			_refresh_lobby()
			return
		show_attr_drawer = not show_attr_drawer
		AudioManager.play_sfx("tick")
		_refresh_lobby()
	)
	var gift_btn := Button.new()
	gift_btn.text = "🎁 +幣/+XP"
	gift_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gift_btn.custom_minimum_size = Vector2(0, 50)
	gift_btn.add_theme_font_size_override("font_size", 15)
	ArcadeTheme.style_button(gift_btn, "gold")
	gift_btn.pressed.connect(func():
		SaveManager.meta["tokens"] = int(SaveManager.meta["tokens"]) + 200
		var xp_r := SaveManager.add_hero_xp(120)
		status_toast = "🎁 測試補給 +200幣 · +%d XP%s" % [int(xp_r["xp"]), (" · 升級 Lv.%d！" % int(xp_r["level"])) if int(xp_r["levels_gained"]) > 0 else ""]
		AudioManager.play_sfx("coin")
		_refresh_lobby()
	)
	util_row.add_child(bgm_btn)
	util_row.add_child(sfx_btn)
	util_row.add_child(lobby_attr_btn)
	util_row.add_child(gift_btn)
	top_vb.add_child(util_row)
	lobby_view.add_child(top_bar)

	# --- B. Dynamic Tab Body ---
	lobby_body = VBoxContainer.new()
	lobby_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lobby_body.add_theme_constant_override("separation", 0)
	lobby_view.add_child(lobby_body)

	# --- C. Bottom 5-Tab Navigation Dock (Level-Gated + Extra-Large Thumb Targets) ---
	var nav_bar := PanelContainer.new()
	nav_bar.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#121a2df5"), Color("#475569"), 0, 2, 8))
	var nav_hb := HBoxContainer.new()
	nav_hb.add_theme_constant_override("separation", 6)
	for td in NAV_TAB_DEFS:
		var tid: String = str(td["id"])
		var feat_id: String = str(td["feat"])
		var tname: String = str(td["name"])
		var slot := Control.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(0, 114)

		var btn := Button.new()
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.text = str(td["label"])
		btn.add_theme_font_size_override("font_size", 22)
		btn.pressed.connect(func():
			if tid != "stage" and not SaveManager.is_feature_unlocked(feat_id):
				var req_lv := SaveManager.get_feature_unlock_level(feat_id)
				status_toast = "🔒 主角達 Lv.%d 解鎖【%s】（目前 Lv.%d，闖關賺經驗即可升級！）" % [req_lv, tname, SaveManager.get_hero_level()]
				AudioManager.play_sfx("tick")
				_refresh_lobby()
				return
			lobby_tab = tid
			status_toast = ""
			AudioManager.play_sfx("tick")
			_refresh_lobby()
		)
		slot.add_child(btn)

		var badge := Label.new()
		badge.text = "!"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.custom_minimum_size = Vector2(32, 32)
		badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -34
		badge.offset_right = -2
		badge.offset_top = 2
		badge.offset_bottom = 34
		badge.add_theme_font_size_override("font_size", 17)
		badge.add_theme_color_override("font_color", Color("#ffffff"))
		badge.add_theme_stylebox_override("normal", ArcadeTheme.make_box(Color("#dc2626"), Color("#fef2f2"), 16, 2, 0))
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.visible = false
		slot.add_child(badge)

		nav_hb.add_child(slot)
		lobby_nav_btns[tid] = btn
		lobby_nav_badges[tid] = badge
	nav_bar.add_child(nav_hb)
	lobby_view.add_child(nav_bar)

func _refresh_lobby() -> void:
	# Guard against staying on a locked tab (e.g. after reset)
	if lobby_tab != "stage" and not SaveManager.is_feature_unlocked(lobby_tab):
		lobby_tab = "stage"

	if lobby_tab == "stage":
		bg_tex_rect.texture = ArcadeTheme.get_art("bg_campfire_home")
		bg_tint.color = Color(0.02, 0.04, 0.09, 0.16)
	else:
		bg_tex_rect.texture = ArcadeTheme.get_art("bg_lobby")
		bg_tint.color = Color(0.03, 0.05, 0.12, 0.68)

	# Update Shared Top Bar with Real Hero Level & EXP Progress
	var lv := SaveManager.get_hero_level()
	var xp := SaveManager.get_hero_xp()
	var next_xp := SaveManager.get_xp_for_next_level(lv)
	var pts := SaveManager.get_attr_points()
	var power := SaveManager.compute_combat_power()
	var tokens := int(SaveManager.meta.get("tokens", 0))
	var sweeps := int(SaveManager.meta.get("sweep_left", 6))
	lobby_lv_lbl.text = "Lv.%d 指揮官  (XP %d/%d)" % [lv, xp, next_xp]
	lobby_xp_bar.max_value = float(maxi(1, next_xp))
	lobby_xp_bar.value = float(xp)
	lobby_power_lbl.text = "⚔️ 戰力: %s" % SaveManager.format_power(power)
	lobby_token_lbl.text = "🎟️ %d" % tokens
	lobby_sweep_lbl.text = "⚡ %d/6" % sweeps
	lobby_header_lbl.text = "Lv.%d · 🎟️ %d · 戰力 %s · 屬性點 %d" % [lv, tokens, SaveManager.format_power(power), pts]

	if not SaveManager.is_feature_unlocked("equip"):
		lobby_attr_btn.text = "🔒Lv.2 屬性"
		ArcadeTheme.style_button(lobby_attr_btn, "nav_idle")
	elif pts > 0:
		lobby_attr_btn.text = "📊 屬性 (+%d)!" % pts
		ArcadeTheme.style_button(lobby_attr_btn, "emerald")
	else:
		lobby_attr_btn.text = "📊 屬性配點"
		ArcadeTheme.style_button(lobby_attr_btn, "cyan" if not show_attr_drawer else "gold")

	# Update Bottom 5-Tab Active / Locked State + Red '!' Badges
	var badges := {
		"camp": SaveManager.is_feature_unlocked("camp") and SaveManager.has_affordable_camp(),
		"equip": SaveManager.is_feature_unlocked("equip") and (SaveManager.has_mergeable_or_evolvable_equip() or pts > 0),
		"stage": SaveManager.has_unclaimed_chest(),
		"talents": SaveManager.is_feature_unlocked("star_chart") and (SaveManager.has_affordable_talent() or pts > 0),
		"dungeon": false
	}
	for td in NAV_TAB_DEFS:
		var tid: String = str(td["id"])
		var feat_id: String = str(td["feat"])
		var btn: Button = lobby_nav_btns[tid]
		var unlocked: bool = (tid == "stage") or SaveManager.is_feature_unlocked(feat_id)
		var is_act: bool = (tid == lobby_tab)
		if not unlocked:
			var req_lv := SaveManager.get_feature_unlock_level(feat_id)
			var short_nm := str(td["label"]).split("\n")[1]
			btn.text = "🔒Lv.%d\n%s" % [req_lv, short_nm]
			ArcadeTheme.style_button(btn, "nav_idle")
			btn.offset_top = 4.0
		else:
			btn.text = str(td["label"])
			ArcadeTheme.style_button(btn, "nav_active" if is_act else "nav_idle")
			btn.offset_top = -6.0 if is_act else 4.0
		var bd: Label = lobby_nav_badges[tid]
		bd.visible = bool(badges.get(tid, false))

	_clear_children(lobby_body)
	if show_attr_drawer and SaveManager.is_feature_unlocked("equip"):
		lobby_body.add_child(_make_attr_allocation_panel())
	match lobby_tab:
		"stage": _render_stage_home_tab()
		"equip": _render_equip_paperdoll_tab()
		"camp": _render_camp_tab()
		"talents": _render_talents_wrapper_tab()
		"dungeon": _render_dungeon_tab()

	call_deferred("_check_pending_unlock_modal")

func _make_attr_allocation_panel() -> PanelContainer:
	var pts := SaveManager.get_attr_points()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d1832f5"), Color("#38bdf8"), 0, 2, 10))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#fde047"))
	title.text = "📊 主角屬性配點  ·  可用點數：%d（每升1級 +1）" % pts
	hdr.add_child(title)

	var reset_b := Button.new()
	reset_b.text = "♻️重置"
	reset_b.custom_minimum_size = Vector2(96, 48)
	reset_b.add_theme_font_size_override("font_size", 15)
	ArcadeTheme.style_button(reset_b, "cyan")
	reset_b.pressed.connect(func(): SaveManager.respec_hero_attrs())
	hdr.add_child(reset_b)

	var hide_b := Button.new()
	hide_b.text = "✕"
	hide_b.custom_minimum_size = Vector2(54, 48)
	hide_b.add_theme_font_size_override("font_size", 18)
	ArcadeTheme.style_button(hide_b, "crimson")
	hide_b.pressed.connect(func(): show_attr_drawer = false; _refresh_lobby())
	hdr.add_child(hide_b)
	vb.add_child(hdr)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	var attr_defs := [
		["str", "💪 力量", "主角傷+12% · 軍攻+1"],
		["agi", "⚡ 敏捷", "攻速+6% · 集氣+6%"],
		["vit", "❤️ 體質", "主城+15血 · 兵血+6%"],
		["luk", "🍀 幸運", "產幣+0.08 · 獎/經+8%"]
	]
	for ad in attr_defs:
		var ak: String = ad[0]
		var val := SaveManager.get_hero_attr(ak)
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#132040e8"), Color("#475569"), 8, 1, 6))
		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 6)
		var lb := Label.new()
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.add_theme_font_size_override("font_size", 14)
		lb.text = "%s：%d\n%s" % [ad[1], val, ad[2]]
		chb.add_child(lb)
		var add_b := Button.new()
		add_b.text = "+1"
		add_b.custom_minimum_size = Vector2(72, 56)
		add_b.add_theme_font_size_override("font_size", 20)
		add_b.disabled = pts <= 0
		if pts > 0:
			ArcadeTheme.style_button(add_b, "emerald")
		add_b.pressed.connect(func(): SaveManager.allocate_hero_attr(ak))
		chb.add_child(add_b)
		cell.add_child(chb)
		grid.add_child(cell)
	vb.add_child(grid)
	p.add_child(vb)
	return p

func _make_tab_scroller(pad: int = 10) -> VBoxContainer:
	var mc := MarginContainer.new()
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mc.add_theme_constant_override("margin_left", pad)
	mc.add_theme_constant_override("margin_right", pad)
	mc.add_theme_constant_override("margin_top", pad)
	mc.add_theme_constant_override("margin_bottom", pad)
	lobby_body.add_child(mc)

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mc.add_child(sc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)
	return vb

func _has_mythic_equipped() -> bool:
	var eq_b := SaveManager.get_master_equip_bonuses()
	return not (eq_b.get("evo_skills", []) as Array).is_empty()

# ==============================================================================
# TAB 3: 🗺️ 關卡主頁 (CAMPFIRE HOME + 3-STAR CHESTS + SWEEP + 5-GADGET DOCK)
# ==============================================================================
func _render_stage_home_tab() -> void:
	var max_st := SaveManager.get_max_unlocked_stage()
	var sel_st := clampi(int(SaveManager.meta.get("selected_stage", max_st)), 1, max_st)
	SaveManager.meta["selected_stage"] = sel_st
	var stars := SaveManager.get_stage_stars(sel_st)
	var diff_id := str(SaveManager.meta.get("difficulty", "normal"))
	var diff_tag := "普通" if diff_id == "normal" else ("困難" if diff_id == "hard" else "地獄")

	var wrap := MarginContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("margin_left", 10)
	wrap.add_theme_constant_override("margin_right", 10)
	wrap.add_theme_constant_override("margin_top", 10)
	wrap.add_theme_constant_override("margin_bottom", 8)
	lobby_body.add_child(wrap)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	wrap.add_child(vb)

	# 1. Central Animated Campfire Stage (Upper Visual Showcase)
	var stage_box := Control.new()
	stage_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_box.custom_minimum_size = Vector2(0, 210)

	var camp_stage := LobbyHeroStage.new()
	camp_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	camp_stage.configure("campfire", _has_mythic_equipped(), SaveManager.get_active_hero_branch())
	stage_box.add_child(camp_stage)

	if not status_toast.is_empty():
		var toast_panel := PanelContainer.new()
		toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		toast_panel.offset_top = -48
		toast_panel.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1428e8"), Color("#fbbf24"), 10, 2, 6))
		var tlbl := Label.new()
		tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tlbl.add_theme_font_size_override("font_size", 16)
		tlbl.add_theme_color_override("font_color", Color("#fef08a"))
		tlbl.text = status_toast
		toast_panel.add_child(tlbl)
		stage_box.add_child(toast_panel)
	vb.add_child(stage_box)

	# 2. Stage Selector Ribbon (Moved Downward into Comfortable Single-Thumb Zone!)
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1322e4"), Color("#d4a84b"), 12, 2, 8))
	var rhb := HBoxContainer.new()
	rhb.add_theme_constant_override("separation", 8)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	prev_btn.custom_minimum_size = Vector2(72, 68)
	prev_btn.add_theme_font_size_override("font_size", 24)
	prev_btn.disabled = sel_st <= 1
	ArcadeTheme.style_button(prev_btn, "cyan")
	prev_btn.pressed.connect(func():
		SaveManager.meta["selected_stage"] = maxi(1, sel_st - 1)
		AudioManager.play_sfx("tick")
		SaveManager.save_meta()
	)
	rhb.add_child(prev_btn)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 4)
	var st_lbl := Label.new()
	st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st_lbl.add_theme_font_size_override("font_size", 21)
	st_lbl.add_theme_color_override("font_color", Color("#fef3c7"))
	st_lbl.text = "[%s] 第 %d 章 · %s (10小關)" % [diff_tag, sel_st, str(STAGE_NAMES.get(sel_st, "星運前線"))]
	title_vb.add_child(st_lbl)

	var star_row := HBoxContainer.new()
	star_row.alignment = BoxContainer.ALIGNMENT_CENTER
	star_row.add_theme_constant_override("separation", 10)
	var star_lbl := Label.new()
	star_lbl.add_theme_font_size_override("font_size", 24)
	star_lbl.add_theme_color_override("font_color", Color("#fbbf24") if stars > 0 else Color("#94a3b8"))
	star_lbl.text = "★ ".repeat(stars) + "☆ ".repeat(3 - stars)
	star_row.add_child(star_lbl)

	var diff_btn := Button.new()
	diff_btn.text = ("🟢普通" if diff_id == "normal" else ("🟠困難x1.4" if diff_id == "hard" else "🔴地獄x1.9")) + " ▾"
	diff_btn.custom_minimum_size = Vector2(154, 48)
	diff_btn.add_theme_font_size_override("font_size", 16)
	ArcadeTheme.style_button(diff_btn, "emerald" if diff_id == "normal" else ("gold" if diff_id == "hard" else "crimson"))
	diff_btn.pressed.connect(func():
		var order := ["normal", "hard", "hell"]
		var nxt: String = order[(order.find(diff_id) + 1) % 3]
		SaveManager.meta["difficulty"] = nxt
		AudioManager.play_sfx("tick")
		SaveManager.save_meta()
	)
	star_row.add_child(diff_btn)
	title_vb.add_child(star_row)
	rhb.add_child(title_vb)

	var next_btn := Button.new()
	next_btn.text = "▶"
	next_btn.custom_minimum_size = Vector2(72, 68)
	next_btn.add_theme_font_size_override("font_size", 24)
	next_btn.disabled = sel_st >= max_st
	ArcadeTheme.style_button(next_btn, "cyan")
	next_btn.pressed.connect(func():
		SaveManager.meta["selected_stage"] = mini(max_st, sel_st + 1)
		AudioManager.play_sfx("tick")
		SaveManager.save_meta()
	)
	rhb.add_child(next_btn)
	ribbon.add_child(rhb)
	vb.add_child(ribbon)

	# 3. 3-Star Milestone Reward Chests Ribbon
	var chest_panel := PanelContainer.new()
	chest_panel.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0b1324d8"), Color("#475569"), 12, 2, 8))
	var ch_hb := HBoxContainer.new()
	ch_hb.add_theme_constant_override("separation", 8)
	var chest_defs := [
		[1, "1★ 通關獎勵"],
		[2, "2★ 40%血量"],
		[3, "3★ 80%開掃蕩"]
	]
	for cd in chest_defs:
		var req: int = cd[0]
		var desc_txt: String = cd[1]
		var claimed := SaveManager.is_stage_chest_claimed(sel_st, req)
		var can_claim := (stars >= req) and (not claimed)
		var rew := SaveManager.get_stage_chest_reward(sel_st, req)

		var cbtn := Button.new()
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.custom_minimum_size = Vector2(0, 110)
		var bg_c := Color("#291c08f0") if can_claim else (Color("#12261de0") if claimed else Color("#111a2de0"))
		var bd_c := Color("#fbbf24") if can_claim else (Color("#22c55e") if claimed else Color("#475569"))
		cbtn.add_theme_stylebox_override("normal", ArcadeTheme.make_box(bg_c, bd_c, 10, 3 if can_claim else 2, 4))
		cbtn.add_theme_stylebox_override("hover", ArcadeTheme.make_box(bg_c.lightened(0.08), Color("#fef08a"), 10, 3, 4))
		cbtn.pressed.connect(func():
			if can_claim:
				var got := SaveManager.claim_stage_chest(sel_st, req)
				status_toast = "🎁 領取第 %d 章 %d★ 寶箱：+%d 星運代幣！" % [sel_st, req, got]
				_refresh_lobby()
			elif claimed:
				status_toast = "✅ 第 %d 章 %d★ 寶箱已領取完畢！" % [sel_st, req]
				_refresh_lobby()
			else:
				status_toast = "🔒 需通關第 %d 章 10 小關並達成 %s 才可開啟（獎勵 +%d 幣）" % [sel_st, desc_txt, rew]
				AudioManager.play_sfx("tick")
				_refresh_lobby()
		)

		var cvb := VBoxContainer.new()
		cvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_theme_constant_override("separation", 3)

		var icon_tr := TextureRect.new()
		icon_tr.texture = ArcadeTheme.get_icon("chest_open" if claimed else "chest_closed")
		icon_tr.custom_minimum_size = Vector2(54, 54)
		icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(icon_tr)

		var clbl := Label.new()
		clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		clbl.add_theme_font_size_override("font_size", 14)
		clbl.add_theme_color_override("font_color", Color("#fde047") if can_claim else (Color("#86efac") if claimed else Color("#cbd5e1")))
		clbl.text = ("✨領+%d幣" % rew) if can_claim else ("✅已領取" if claimed else "%s (+%d)" % [desc_txt, rew])
		clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(clbl)

		cbtn.add_child(cvb)
		ch_hb.add_child(cbtn)
	chest_panel.add_child(ch_hb)
	vb.add_child(chest_panel)

	# 4. Big Yellow '開始闖關' + Blue '掃蕩' Action Row (Chunky Thumb Targets)
	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 10)

	var play_btn := Button.new()
	play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_btn.size_flags_stretch_ratio = 1.6
	play_btn.custom_minimum_size = Vector2(0, 92)
	play_btn.add_theme_font_size_override("font_size", 24)
	play_btn.text = "⚔️ 開始闖關 (第%d章·10關)" % sel_st
	ArcadeTheme.style_button(play_btn, "yellow_cta")
	play_btn.pressed.connect(func(): _launch_run("standard"))
	cta_row.add_child(play_btn)

	var sweep_left := int(SaveManager.meta.get("sweep_left", 0))
	var can_sweep := stars >= 3 and sweep_left > 0
	var sweep_btn := Button.new()
	sweep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sweep_btn.size_flags_stretch_ratio = 1.0
	sweep_btn.custom_minimum_size = Vector2(0, 92)
	sweep_btn.add_theme_font_size_override("font_size", 20)
	sweep_btn.text = "⚡ 掃蕩 (%d/6)" % sweep_left if stars >= 3 else "🔒 掃蕩\n(需3★)"
	sweep_btn.disabled = not can_sweep
	if can_sweep:
		ArcadeTheme.style_button(sweep_btn, "blue_sweep")
	sweep_btn.pressed.connect(func():
		var res := SaveManager.sweep_stage(sel_st)
		if bool(res.get("ok", false)):
			var eq_d: Dictionary = res.get("equip", {})
			var extra := ""
			if not eq_d.is_empty():
				var ename := str(GameData.equipment.get(eq_d["def_id"], {}).get("name", eq_d["def_id"]))
				extra = " ＋獲得【%s T%d】！" % [ename, int(eq_d["tier"])]
			status_toast = "⚡ 掃蕩第 %d 關！+%d幣 · +%d XP%s" % [sel_st, int(res.get("tokens", 0)), int(res.get("xp", 0)), extra]
		else:
			status_toast = str(res.get("msg", "無法掃蕩"))
		_refresh_lobby()
	)
	cta_row.add_child(sweep_btn)
	vb.add_child(cta_row)

	# 5. Bottom 5-Slot Equipped Magic Gadgets Quick-Bar
	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#121d33ec"), Color("#64748b"), 12, 2, 6))
	var dhb := HBoxContainer.new()
	dhb.add_theme_constant_override("separation", 6)

	var br := SaveManager.get_active_hero_branch()
	var br_icon := "⚔️" if br == "sword" else ("🐉" if br == "dragon" else ("☄️" if br == "meteor" else "👑"))
	var orb_btn := Button.new()
	orb_btn.text = br_icon + "\n星盤"
	orb_btn.custom_minimum_size = Vector2(78, 78)
	orb_btn.add_theme_font_size_override("font_size", 16)
	ArcadeTheme.style_button(orb_btn, "crimson")
	orb_btn.pressed.connect(func():
		if not SaveManager.is_feature_unlocked("star_chart"):
			status_toast = "🔒 主角達 Lv.4 解鎖【主角天賦星盤】（覺醒連續劍／召喚龍／流星雨）！"
			AudioManager.play_sfx("tick")
			_refresh_lobby()
			return
		lobby_tab = "talents"
		AudioManager.play_sfx("tick")
		_refresh_lobby()
	)
	dhb.add_child(orb_btn)

	var eq_g: Array = SaveManager.meta.get("equipped_gadgets", [])
	for i: int in range(5):
		var gbtn := Button.new()
		gbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gbtn.custom_minimum_size = Vector2(0, 78)
		gbtn.add_theme_font_size_override("font_size", 14)
		if i < eq_g.size():
			var gid := str(eq_g[i])
			var glv := int(SaveManager.meta["gadget_levels"].get(gid, 1))
			gbtn.text = "%s\nLv.%d" % [str(GADGET_SHORT.get(gid, gid)), glv]
			ArcadeTheme.style_button(gbtn, "cyan")
		else:
			gbtn.text = "🔒待解鎖" if not SaveManager.is_feature_unlocked("camp") else "空槽"
			ArcadeTheme.style_button(gbtn, "nav_idle")
		gbtn.pressed.connect(func():
			if not SaveManager.is_feature_unlocked("camp"):
				status_toast = "🔒 主角達 Lv.3 解鎖【營地・魔導工坊】即可強化與更換魔導具！"
				AudioManager.play_sfx("tick")
				_refresh_lobby()
				return
			lobby_tab = "camp"
			camp_subtab = "gadgets"
			AudioManager.play_sfx("tick")
			_refresh_lobby()
		)
		dhb.add_child(gbtn)

	dock.add_child(dhb)
	vb.add_child(dock)

# ==============================================================================
# TAB 2: 🛡️ 裝備 (PAPER-DOLL PEDESTAL + 5-COL COLORED-TIER ICON GRID)
# ==============================================================================
func _render_equip_paperdoll_tab() -> void:
	# 1. Top Sunlit Stone Pedestal Showcase (Weapon / Armor | Hero | Accessory / Evo)
	var ped_panel := PanelContainer.new()
	ped_panel.custom_minimum_size = Vector2(0, 320)
	ped_panel.clip_contents = true
	ped_panel.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#102016"), Color("#475569"), 0, 2, 0))

	var ped_bg := TextureRect.new()
	ped_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ped_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ped_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	ped_bg.texture = ArcadeTheme.get_art("bg_equip_pedestal")
	ped_panel.add_child(ped_bg)

	var ped_mc := MarginContainer.new()
	ped_mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	ped_mc.add_theme_constant_override("margin_left", 10)
	ped_mc.add_theme_constant_override("margin_right", 10)
	ped_mc.add_theme_constant_override("margin_top", 10)
	ped_mc.add_theme_constant_override("margin_bottom", 8)
	ped_panel.add_child(ped_mc)

	var ped_hb := HBoxContainer.new()
	ped_hb.add_theme_constant_override("separation", 8)
	ped_mc.add_child(ped_hb)

	# Left Column: Weapon + Armor
	var left_col := VBoxContainer.new()
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.add_theme_constant_override("separation", 14)
	left_col.add_child(_make_equipped_slot_box("weapon", "武器"))
	left_col.add_child(_make_equipped_slot_box("armor", "防具"))
	ped_hb.add_child(left_col)

	# Center Column: Animated Breathing Hero on Pedestal + Stat Plate
	var center_col := VBoxContainer.new()
	center_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_col.add_theme_constant_override("separation", 4)

	var ped_stage := LobbyHeroStage.new()
	ped_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ped_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ped_stage.configure("pedestal", _has_mythic_equipped(), SaveManager.get_active_hero_branch())
	center_col.add_child(ped_stage)

	var eq_b := SaveManager.get_master_equip_bonuses()
	var stat_plate := PanelContainer.new()
	stat_plate.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d1526d8"), Color("#94a3b8"), 8, 2, 5))
	var stat_lbl := Label.new()
	stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat_lbl.add_theme_font_size_override("font_size", 13)
	stat_lbl.add_theme_color_override("font_color", Color("#fef3c7"))
	stat_lbl.text = "⚔️攻+%d · 🏰血+%d · ⚡速+%d%% · 🪙+%.2f/s" % [
		int(eq_b.get("ally_atk", 0)), int(eq_b.get("castle_hp", 0)),
		int(eq_b.get("ally_spd_pct", 0)), float(eq_b.get("coin_per_sec", 0.0))
	]
	stat_plate.add_child(stat_lbl)
	center_col.add_child(stat_plate)
	ped_hb.add_child(center_col)

	# Right Column: Accessory + Evo Crest
	var right_col := VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_theme_constant_override("separation", 14)
	right_col.add_child(_make_equipped_slot_box("accessory", "飾品"))
	right_col.add_child(_make_evo_crest_box(eq_b.get("evo_skills", [])))
	ped_hb.add_child(right_col)

	lobby_body.add_child(ped_panel)

	# 2. Action Strip (Row 1: 👑一鍵穿最強 + ⚡一鍵合成 | Row 2: ⚒️鍛造 + ⚒️三連 + ✨超進化)
	var act_bar := PanelContainer.new()
	act_bar.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#131d32f5"), Color("#475569"), 0, 1, 8))
	var act_vb := VBoxContainer.new()
	act_vb.add_theme_constant_override("separation", 6)

	var row_top := HBoxContainer.new()
	row_top.add_theme_constant_override("separation", 8)

	var best_btn := Button.new()
	best_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	best_btn.custom_minimum_size = Vector2(0, 68)
	best_btn.add_theme_font_size_override("font_size", 20)
	best_btn.text = "👑 一鍵穿最強"
	ArcadeTheme.style_button(best_btn, "emerald")
	best_btn.pressed.connect(func():
		var chg := SaveManager.equip_best_equipment()
		if chg > 0:
			status_toast = "👑 已自動換上全欄位最強裝備（更新 %d 處）！" % chg
		else:
			status_toast = "✅ 目前穿戴的已經是全欄位最強裝備！"
		_refresh_lobby()
	)
	row_top.add_child(best_btn)

	var merge_btn := Button.new()
	merge_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merge_btn.custom_minimum_size = Vector2(0, 68)
	merge_btn.add_theme_font_size_override("font_size", 20)
	merge_btn.text = "⚡ 一鍵合成 !" if SaveManager.has_mergeable_or_evolvable_equip() else "⚡ 一鍵合成"
	ArcadeTheme.style_button(merge_btn, "wood_merge")
	merge_btn.pressed.connect(func():
		var cnt := SaveManager.auto_merge_all_equipment()
		if cnt > 0:
			status_toast = "⚡ 一鍵合成完成！共進階 %d 件裝備！" % cnt
		else:
			status_toast = "目前沒有可合成的同名同階裝備（兩件同名可升階）"
			AudioManager.play_sfx("tick")
		_refresh_lobby()
	)
	row_top.add_child(merge_btn)
	act_vb.add_child(row_top)

	var ahb := HBoxContainer.new()
	ahb.add_theme_constant_override("separation", 8)

	var f1 := Button.new()
	f1.text = "⚒️ 單鍛 (🎟️15)"
	f1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f1.custom_minimum_size = Vector2(0, 60)
	f1.add_theme_font_size_override("font_size", 17)
	ArcadeTheme.style_button(f1, "cyan")
	f1.disabled = int(SaveManager.meta["tokens"]) < 15
	f1.pressed.connect(func():
		var res := SaveManager.forge_chest(1)
		if not res.is_empty():
			selected_equip_uid = int(res[0]["uid"])
			status_toast = "⚒️ 鍛造獲得【%s T%d】！" % [str(GameData.equipment[res[0]["def_id"]]["name"]), int(res[0]["tier"])]
			_refresh_lobby()
	)
	ahb.add_child(f1)

	var f3 := Button.new()
	f3.text = "⚒️ 三連 (🎟️40)"
	f3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f3.custom_minimum_size = Vector2(0, 60)
	f3.add_theme_font_size_override("font_size", 17)
	ArcadeTheme.style_button(f3, "gold")
	f3.disabled = int(SaveManager.meta["tokens"]) < 40
	f3.pressed.connect(func():
		var res := SaveManager.forge_chest(3)
		if not res.is_empty():
			selected_equip_uid = int(res[res.size() - 1]["uid"])
			status_toast = "⚒️ 三連鍛造完成！快點擊一鍵合成或一鍵穿最強！"
			_refresh_lobby()
	)
	ahb.add_child(f3)

	var evo_ready := false
	for rec in GameData.equip_evolutions:
		if SaveManager.can_evolve_recipe(rec):
			evo_ready = true
			break
	var evo_btn := Button.new()
	evo_btn.text = ("✨超進化!" if evo_ready else "✨超進化") + (" ▲" if show_evo_drawer else " ▼")
	evo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	evo_btn.custom_minimum_size = Vector2(0, 60)
	evo_btn.add_theme_font_size_override("font_size", 17)
	ArcadeTheme.style_button(evo_btn, "violet")
	evo_btn.pressed.connect(func():
		show_evo_drawer = not show_evo_drawer
		AudioManager.play_sfx("tick")
		_refresh_lobby()
	)
	ahb.add_child(evo_btn)
	act_vb.add_child(ahb)
	act_bar.add_child(act_vb)
	lobby_body.add_child(act_bar)

	# 3. Optional T5 Mythic Evolution Drawer
	if show_evo_drawer:
		var ed := PanelContainer.new()
		ed.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#1d1033f2"), Color("#f59e0b"), 0, 2, 8))
		var evb := VBoxContainer.new()
		evb.add_theme_constant_override("separation", 6)
		var et := Label.new()
		et.text = "✨ T5 神話超進化配方（消耗兩件指定 T2+ 裝備）"
		et.add_theme_font_size_override("font_size", 15)
		et.add_theme_color_override("font_color", Color("#fde047"))
		evb.add_child(et)
		for rec in GameData.equip_evolutions:
			var r_ok := SaveManager.can_evolve_recipe(rec)
			var res_id: String = str(rec["result"])
			var res_name: String = str(GameData.equipment.get(res_id, {}).get("name", res_id))
			var n0: String = str(GameData.equipment.get(rec["need"][0], {}).get("name", rec["need"][0]))
			var n1: String = str(GameData.equipment.get(rec["need"][1], {}).get("name", rec["need"][1]))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var ic := TextureRect.new()
			ic.texture = ArcadeTheme.get_icon(res_id)
			ic.custom_minimum_size = Vector2(44, 44)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(ic)
			var lb := Label.new()
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.add_theme_font_size_override("font_size", 15)
			lb.text = "%s = %s + %s" % [res_name, n0, n1]
			row.add_child(lb)
			var eb := Button.new()
			eb.text = "⚡進化" if r_ok else "缺料"
			eb.custom_minimum_size = Vector2(104, 54)
			eb.add_theme_font_size_override("font_size", 16)
			eb.disabled = not r_ok
			if r_ok:
				ArcadeTheme.style_button(eb, "gold")
			var rid := str(rec["id"])
			eb.pressed.connect(func():
				if SaveManager.evolve_equipment(rid):
					status_toast = "✨ 神話誕生！已進化【%s】並自動裝備！" % res_name
					show_evo_drawer = false
					_refresh_lobby()
			)
			row.add_child(eb)
			evb.add_child(row)
		ed.add_child(evb)
		lobby_body.add_child(ed)

	# 4. Filter Strip + Bag Capacity Counter
	var bag: Array = SaveManager.meta.get("equip_bag", [])
	var fbar := PanelContainer.new()
	fbar.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1424f0"), Color("#334155"), 0, 1, 6))
	var fhb := HBoxContainer.new()
	fhb.add_theme_constant_override("separation", 6)
	for fp in [["all", "全部"], ["weapon", "武器"], ["armor", "防具"], ["accessory", "飾品"]]:
		var fid: String = fp[0]
		var fb := Button.new()
		fb.text = fp[1]
		fb.custom_minimum_size = Vector2(96, 52)
		fb.add_theme_font_size_override("font_size", 16)
		ArcadeTheme.style_button(fb, "gold" if fid == equip_filter else "nav_idle")
		fb.pressed.connect(func():
			equip_filter = fid
			AudioManager.play_sfx("tick")
			_refresh_lobby()
		)
		fhb.add_child(fb)
	var cap_lbl := Label.new()
	cap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cap_lbl.add_theme_font_size_override("font_size", 16)
	cap_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	cap_lbl.text = "🎒 %d/30" % bag.size()
	fhb.add_child(cap_lbl)
	fbar.add_child(fhb)
	lobby_body.add_child(fbar)

	# 5. Selected Item Inspector Bar (or Toast)
	var sel_item := _resolve_selected_equip()
	if not sel_item.is_empty():
		lobby_body.add_child(_make_equip_inspector_bar(sel_item))

	# 6. Bottom 5-Column Colored-Tier Icon Grid Inventory
	var inv_vb := _make_tab_scroller(8)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)

	var counts := {}
	for it in bag:
		var k := "%s|%d" % [str(it["def_id"]), int(it["tier"])]
		counts[k] = int(counts.get(k, 0)) + 1

	var sorted_bag := bag.duplicate()
	sorted_bag.sort_custom(func(a, b):
		var sa: String = str(GameData.equipment.get(a["def_id"], {}).get("slot", "weapon"))
		var sb_s: String = str(GameData.equipment.get(b["def_id"], {}).get("slot", "weapon"))
		var is_eq_a := 1 if SaveManager.meta["equipped"].get(sa) == int(a["uid"]) else 0
		var is_eq_b := 1 if SaveManager.meta["equipped"].get(sb_s) == int(b["uid"]) else 0
		if is_eq_a != is_eq_b:
			return is_eq_a > is_eq_b
		if int(a["tier"]) != int(b["tier"]):
			return int(a["tier"]) > int(b["tier"])
		return int(a["uid"]) < int(b["uid"])
	)

	for it in sorted_bag:
		var def: Dictionary = GameData.equipment.get(it["def_id"], {})
		var slot: String = str(def.get("slot", "weapon"))
		if equip_filter != "all" and slot != equip_filter:
			continue
		grid.add_child(_make_inventory_icon_tile(it, counts))

	# Fill trailing empty dark slots to look like a tidy 5-column grid
	var rem := grid.get_child_count() % 5
	if rem != 0 or grid.get_child_count() < 15:
		var target_cells := maxi(15, grid.get_child_count() + ((5 - rem) % 5))
		for _e: int in range(grid.get_child_count(), target_cells):
			var empty := PanelContainer.new()
			empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty.custom_minimum_size = Vector2(0, 114)
			empty.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0f172ab0"), Color("#1e293b"), 10, 2, 4))
			grid.add_child(empty)

	inv_vb.add_child(grid)

func _make_equipped_slot_box(slot: String, label_txt: String) -> Button:
	var uid = SaveManager.meta["equipped"].get(slot, null)
	var item := {}
	if uid != null:
		for it in SaveManager.meta.get("equip_bag", []):
			if int(it["uid"]) == int(uid):
				item = it
				break
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(96, 96)
	var tier := int(item.get("tier", 0))
	var bg_c := ArcadeTheme.get_tier_bg(tier) if tier > 0 else Color("#0f172acc")
	var bd_c := ArcadeTheme.get_tier_color(tier) if tier > 0 else Color("#475569")
	btn.add_theme_stylebox_override("normal", ArcadeTheme.make_box(bg_c, bd_c, 10, 3 if tier > 0 else 2, 4))
	btn.add_theme_stylebox_override("hover", ArcadeTheme.make_box(bg_c.lightened(0.1), Color("#fef08a"), 10, 3, 4))

	if not item.is_empty():
		var tr := TextureRect.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 6; tr.offset_top = 6; tr.offset_right = -6; tr.offset_bottom = -18
		tr.texture = ArcadeTheme.get_icon(str(item["def_id"]))
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tr)

		var tl := Label.new()
		tl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		tl.offset_top = -24
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.add_theme_font_size_override("font_size", 14)
		tl.add_theme_color_override("font_color", Color("#fef08a") if tier == 5 else Color("#ffffff"))
		tl.text = "%s T%d" % [label_txt, tier]
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tl)

		var sel_u := int(item["uid"])
		btn.pressed.connect(func():
			selected_equip_uid = sel_u
			AudioManager.play_sfx("tick")
			_refresh_lobby()
		)
	else:
		btn.text = label_txt + "\n(空)"
		btn.add_theme_font_size_override("font_size", 15)
		btn.pressed.connect(func():
			equip_filter = slot
			AudioManager.play_sfx("tick")
			_refresh_lobby()
		)
	return btn

func _make_evo_crest_box(evo_skills: Array) -> Button:
	var has_evo := not evo_skills.is_empty()
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(96, 96)
	var bg_c := Color("#581c87e8") if has_evo else Color("#0f172acc")
	var bd_c := Color("#fbbf24") if has_evo else Color("#475569")
	btn.add_theme_stylebox_override("normal", ArcadeTheme.make_box(bg_c, bd_c, 10, 3 if has_evo else 2, 4))
	btn.text = ("✨神話\n已覺醒" if has_evo else "🔒神話\n超進化")
	btn.add_theme_font_size_override("font_size", 15)
	btn.pressed.connect(func():
		show_evo_drawer = not show_evo_drawer
		AudioManager.play_sfx("tick")
		_refresh_lobby()
	)
	return btn

func _resolve_selected_equip() -> Dictionary:
	var bag: Array = SaveManager.meta.get("equip_bag", [])
	if bag.is_empty():
		return {}
	if selected_equip_uid >= 0:
		for it in bag:
			if int(it["uid"]) == selected_equip_uid:
				return it
	selected_equip_uid = int(bag[0]["uid"])
	return bag[0]

func _make_equip_inspector_bar(it: Dictionary) -> PanelContainer:
	var def: Dictionary = GameData.equipment.get(it["def_id"], {})
	var tier := int(it["tier"])
	var slot := str(def.get("slot", "weapon"))
	var uid := int(it["uid"])
	var is_eq: bool = (SaveManager.meta["equipped"].get(slot) == uid)

	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#121c33f5"), ArcadeTheme.get_tier_color(tier), 0, 2, 8))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)

	var ic_box := PanelContainer.new()
	ic_box.custom_minimum_size = Vector2(60, 60)
	ic_box.add_theme_stylebox_override("panel", ArcadeTheme.make_box(ArcadeTheme.get_tier_bg(tier), ArcadeTheme.get_tier_color(tier), 8, 2, 4))
	var ic := TextureRect.new()
	ic.texture = ArcadeTheme.get_icon(str(it["def_id"]))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic_box.add_child(ic)
	hb.add_child(ic_box)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	var nm := Label.new()
	nm.add_theme_font_size_override("font_size", 17)
	nm.add_theme_color_override("font_color", ArcadeTheme.get_tier_color(tier))
	var slot_cn := "武器" if slot == "weapon" else ("防具" if slot == "armor" else "飾品")
	nm.text = "%s [T%d · %s] %s" % [str(def.get("name", it["def_id"])), tier, slot_cn, "✅穿戴中" if is_eq else ""]
	info.add_child(nm)

	var st_lbl := Label.new()
	st_lbl.add_theme_font_size_override("font_size", 14)
	st_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))
	st_lbl.text = _format_equip_stats(def, tier) if status_toast.is_empty() else status_toast
	info.add_child(st_lbl)
	hb.add_child(info)

	var eq_btn := Button.new()
	eq_btn.text = "卸下" if is_eq else "裝備"
	eq_btn.custom_minimum_size = Vector2(96, 64)
	eq_btn.add_theme_font_size_override("font_size", 18)
	ArcadeTheme.style_button(eq_btn, "crimson" if is_eq else "emerald")
	eq_btn.pressed.connect(func():
		status_toast = ""
		SaveManager.toggle_equip_item(uid)
	)
	hb.add_child(eq_btn)

	# Count duplicates for single merge button
	var dup_cnt := 0
	for b_it in SaveManager.meta.get("equip_bag", []):
		if str(b_it["def_id"]) == str(it["def_id"]) and int(b_it["tier"]) == tier:
			dup_cnt += 1
	if dup_cnt >= 2 and tier < 4:
		var mg_btn := Button.new()
		mg_btn.text = "合T%d" % (tier + 1)
		mg_btn.custom_minimum_size = Vector2(96, 64)
		mg_btn.add_theme_font_size_override("font_size", 18)
		ArcadeTheme.style_button(mg_btn, "gold")
		var did := str(it["def_id"])
		mg_btn.pressed.connect(func():
			status_toast = "✨ 合成升階成功！"
			SaveManager.merge_same_equipment(did, tier)
		)
		hb.add_child(mg_btn)

	p.add_child(hb)
	return p

func _format_equip_stats(def: Dictionary, tier: int) -> String:
	var tier_mults := { 1: 1.0, 2: 1.6, 3: 2.35, 4: 3.3, 5: 4.5 }
	var mult: float = 1.0 if bool(def.get("is_evo", false)) else float(tier_mults.get(tier, 1.0))
	var parts: Array[String] = []
	var stats: Dictionary = def.get("stats", {})
	for k in stats.keys():
		var val := float(stats[k]) * mult
		match str(k):
			"ally_atk": parts.append("全軍攻+%d" % int(round(val)))
			"castle_hp": parts.append("主城血+%d" % int(round(val)))
			"ally_spd_pct": parts.append("攻速+%d%%" % int(round(val)))
			"ult_charge_pct": parts.append("集氣+%d%%" % int(round(val)))
			"coin_per_sec": parts.append("產幣+%.2f/s" % val)
			"thorns_poison": parts.append("反傷毒+%d" % int(round(val)))
			"spin_discount": parts.append("轉費-%d" % int(round(val)))
			"kill_ult_boost": parts.append("擊殺氣+%d" % int(round(val)))
	return " · ".join(parts)

func _make_inventory_icon_tile(it: Dictionary, counts: Dictionary) -> Button:
	var def: Dictionary = GameData.equipment.get(it["def_id"], {})
	var tier := int(it["tier"])
	var uid := int(it["uid"])
	var slot := str(def.get("slot", "weapon"))
	var is_eq: bool = (SaveManager.meta["equipped"].get(slot) == uid)
	var is_sel: bool = (uid == selected_equip_uid)
	var can_merge: bool = (tier < 4 and int(counts.get("%s|%d" % [str(it["def_id"]), tier], 0)) >= 2)

	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 114)
	var bd_col := Color("#ffffff") if is_sel else ArcadeTheme.get_tier_color(tier)
	btn.add_theme_stylebox_override("normal", ArcadeTheme.make_box(ArcadeTheme.get_tier_bg(tier), bd_col, 10, 4 if is_sel else 2, 4))
	btn.add_theme_stylebox_override("hover", ArcadeTheme.make_box(ArcadeTheme.get_tier_bg(tier).lightened(0.12), Color("#fef08a"), 10, 3, 4))
	btn.pressed.connect(func():
		status_toast = ""
		selected_equip_uid = uid
		AudioManager.play_sfx("tick")
		_refresh_lobby()
	)

	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.offset_left = 10; tr.offset_top = 10; tr.offset_right = -10; tr.offset_bottom = -20
	tr.texture = ArcadeTheme.get_icon(str(it["def_id"]))
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(tr)

	if is_eq:
		var eq_tag := Label.new()
		eq_tag.text = "裝"
		eq_tag.set_anchors_preset(Control.PRESET_TOP_LEFT)
		eq_tag.offset_left = 4; eq_tag.offset_top = 3; eq_tag.offset_right = 30; eq_tag.offset_bottom = 25
		eq_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		eq_tag.add_theme_font_size_override("font_size", 12)
		eq_tag.add_theme_color_override("font_color", Color("#ffffff"))
		eq_tag.add_theme_stylebox_override("normal", ArcadeTheme.make_box(Color("#16a34a"), Color("#dcfce7"), 6, 1, 1))
		eq_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(eq_tag)
	elif can_merge:
		var dot := Label.new()
		dot.text = "▲"
		dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		dot.offset_left = -24; dot.offset_top = 3; dot.offset_right = -4; dot.offset_bottom = 23
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.add_theme_font_size_override("font_size", 12)
		dot.add_theme_color_override("font_color", Color("#fef08a"))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(dot)

	var tl := Label.new()
	tl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tl.offset_top = -22
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 13)
	tl.add_theme_color_override("font_color", Color("#fde047") if tier == 5 else Color("#f8fafc"))
	tl.text = "T%d %s" % [tier, str(def.get("name", "")).substr(0, 3)]
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(tl)
	return btn

# ==============================================================================
# TAB 1: 🏕️ 營地 (SUB-TABS: 兵種 / 改裝 / 魔導)
# ==============================================================================
func _render_camp_tab() -> void:
	var sub_bar := PanelContainer.new()
	sub_bar.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d1528ee"), Color("#475569"), 0, 1, 8))
	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 8)
	for sp in [["units", "⚔️ 兵種營地"], ["machine", "🪙 機台改裝"], ["gadgets", "🔮 魔導工坊"]]:
		var sid: String = sp[0]
		var sb := Button.new()
		sb.text = sp[1]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 62)
		sb.add_theme_font_size_override("font_size", 18)
		ArcadeTheme.style_button(sb, "tab_active" if sid == camp_subtab else "tab_idle")
		sb.pressed.connect(func():
			camp_subtab = sid
			AudioManager.play_sfx("tick")
			_refresh_lobby()
		)
		shb.add_child(sb)
	sub_bar.add_child(shb)
	lobby_body.add_child(sub_bar)

	var content_vb := _make_tab_scroller(10)
	match camp_subtab:
		"units": _populate_units_tab(content_vb)
		"machine": _populate_machine_tab(content_vb)
		"gadgets": _populate_gadgets_tab(content_vb)

# ==============================================================================
# TAB 4: 🌳 天賦 (HERO TALENT TREE)
# ==============================================================================
func _render_talents_wrapper_tab() -> void:
	var content_vb := _make_tab_scroller(10)
	_populate_talents_tab(content_vb)

# ==============================================================================
# TAB 5: 🌀 副本 (ENDLESS TOWER + DAILY CHALLENGE)
# ==============================================================================
func _render_dungeon_tab() -> void:
	var vb := _make_tab_scroller(12)

	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", Color("#fce181"))
	hdr.text = "🌀 特殊挑戰副本大廳"
	vb.add_child(hdr)

	# Difficulty Selector
	var diff_id := str(SaveManager.meta.get("difficulty", "normal"))
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	for d_pair in [["normal", "🟢 普通 x1.0"], ["hard", "🟠 困難 x1.4"], ["hell", "🔴 地獄 x1.9"]]:
		var did: String = d_pair[0]
		var db := Button.new()
		db.text = d_pair[1]
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.custom_minimum_size = Vector2(0, 60)
		db.add_theme_font_size_override("font_size", 17)
		ArcadeTheme.style_button(db, "gold" if did == diff_id else "tab_idle")
		db.pressed.connect(func():
			SaveManager.meta["difficulty"] = did
			AudioManager.play_sfx("tick")
			SaveManager.save_meta()
		)
		diff_row.add_child(db)
	vb.add_child(diff_row)

	# Card 1: Endless Tower
	var best_end := int(SaveManager.meta.get("best_endless_floor", 0))
	vb.add_child(_make_dungeon_card(
		"boss_citadel", Color("#a855f7"), "♾️ 無盡星塔（極限爬層）",
		"歷史最高紀錄：第 %d 層\n・無樓層上限，敵軍隨層數指數進化\n・每 10 層鎮守無盡霸主（每 5 層菁英），擊破必掉精良裝備\n・每多推進 1 層額外結算 +10 星運代幣" % best_end,
		"♾️ 進入無盡爬塔", "violet", func(): _launch_run("endless")
	))

	# Card 2: Daily Challenge
	var dt := Time.get_date_dict_from_system()
	var dkey := "%04d-%02d-%02d" % [dt["year"], dt["month"], dt["day"]]
	var dbest := int(SaveManager.meta.get("daily_best", {}).get(dkey, 0))
	vb.add_child(_make_dungeon_card(
		"lucky_train", Color("#10b981"), "📅 每日星運挑戰（%s）" % dkey,
		"今日最高積分：%d 分\n・全服同日固定隨機種子，考驗輪盤與魔導具營運\n・固定 10 小關完整遠征，通關贈送豐厚代幣與裝備\n・可重複挑戰刷新當日最佳成績" % dbest,
		"📅 開始每日挑戰", "emerald", func(): _launch_run("daily")
	))

func _make_dungeon_card(art_key: String, accent: Color, title_txt: String, desc_txt: String, btn_txt: String, btn_style: String, cb: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0e1730eb"), accent, 14, 2, 12))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.add_child(ArcadeTheme.make_portrait(art_key, Vector2(96, 96), accent, 3))

	var tvb := VBoxContainer.new()
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tvb.add_theme_constant_override("separation", 4)
	var tl := Label.new()
	tl.text = title_txt
	tl.add_theme_font_size_override("font_size", 20)
	tl.add_theme_color_override("font_color", accent.lightened(0.25))
	tvb.add_child(tl)

	var dl := Label.new()
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD
	dl.add_theme_font_size_override("font_size", 15)
	dl.add_theme_color_override("font_color", Color("#e2e8f0"))
	dl.text = desc_txt
	tvb.add_child(dl)
	top.add_child(tvb)
	vb.add_child(top)

	var btn := Button.new()
	btn.text = btn_txt
	btn.custom_minimum_size = Vector2(0, 78)
	btn.add_theme_font_size_override("font_size", 22)
	ArcadeTheme.style_button(btn, btn_style)
	btn.pressed.connect(cb)
	vb.add_child(btn)

	card.add_child(vb)
	return card

# ==============================================================================
# SHARED CONTENT BUILDERS (TALENTS / GADGETS / UNITS / MACHINE)
# ==============================================================================
func _get_talent_desc(nid: String) -> String:
	match nid:
		"root": return "星盤核心【領主覺醒】：主角普攻與奧義威力大幅成長（每級 +22% 奧義倍率）"
		"core_atk": return "核心星環【戰意鼓舞】：全軍攻擊力永久 +1／級，奠定前線火力優勢"
		"core_hp": return "核心星環【鋼鐵壁壘】：我方主城最大生命永久 +18／級，提高容錯率"
		"core_spd": return "核心星環【迅捷號令】：全軍攻擊速度與 ATB 充能 +5%／級"
		"core_ult": return "核心星環【星辰蓄能】：高階兵種與主角集氣速度 +10%／級"
		"core_eco": return "核心星環【黃金祝禱】：戰鬥中每秒自動產幣 +0.12／級，轉盤更順暢"
		"core_luck": return "核心星環【星運眷顧】：戰後代幣與主角經驗收益 +12%／級"

		"sword_1": return "劍聖內環【銳刃劍氣】：連續劍斬擊次數 +1／級，主角普攻劍氣傷害強化"
		"sword_2": return "劍聖中環【破甲連斬】：連續劍每斬基礎威力 +3／級，強力貫穿敵軍護盾"
		"sword_2b": return "劍聖中環【疾風劍意】：全軍攻速 +4%／級，加速前排進攻節奏"
		"sword_2c": return "劍聖外環【嗜血劍鋒】：連續劍發動時額外回復主城血量與金幣（每級強化）"
		"sword_3": return "劍聖外環【劍聖極意】：連續劍斬擊次數 +1／級並大幅提升終結一閃爆發！"
		"sword_ult": return "終極大星【⚔️ 連續劍】：主角瞬步穿梭敵陣發動多段殘影連斬與終結十字斬，擊殺追加連擊與金幣，全軍 ATB +30%！"

		"dragon_1": return "龍騎內環【龍血共鳴】：遠古聖龍生命 +15%／級，並提升輪盤停中主角奧義格權重"
		"dragon_2": return "龍騎中環【龍焰吐息】：遠古聖龍攻擊力與灼燒吐息威力大幅強化"
		"dragon_2b": return "龍騎中環【龍鱗神盾】：全軍最大生命永久 +7%／級，強化聖龍與我軍坦度"
		"dragon_2c": return "龍騎外環【龍威震懾】：召喚聖龍降臨瞬間震飛全場敵軍並削弱敵軍 ATB！"
		"dragon_3": return "龍騎外環【古龍霸體】：召喚聖龍獲得雙倍護盾與更高起始集氣，進場即吐息！"
		"dragon_ult": return "終極大星【🐉 召喚龍】：召喚三星遠古聖龍降臨前排，自帶護盾與 70%+ 集氣橫掃戰場！"

		"meteor_1": return "星詠內環【星輝聚能】：流星雨轟炸波數 +1／級，持續覆蓋壓制敵軍陣線"
		"meteor_2": return "星詠中環【天星轟擊】：每顆隕星範圍傷害強化，迅速清理海怪群"
		"meteor_2b": return "星詠中環【星隕餘燼】：流星雨附加額外灼毒效果，持續燒蝕頭目血量"
		"meteor_2c": return "星詠外環【重力坍縮】：流星雨衝擊使敵軍 ATB 倒退並減緩推進速度！"
		"meteor_3": return "星詠外環【超新星爆發】：流星雨終局追加毀滅性超新星全場震爆！"
		"meteor_ult": return "終極大星【☄️ 流星雨】：召喚多波星殞轟炸全場敵軍並附加灼燒與重力壓制！"
		_: return "點亮星辰以喚醒主角隱藏力量"

func _populate_talents_tab(target_vb: VBoxContainer) -> void:
	var br := SaveManager.get_active_hero_branch()
	var br_txt := "⚔️ 連續劍（劍聖星宿）" if br == "sword" else ("🐉 召喚龍（龍騎星宿）" if br == "dragon" else ("☄️ 流星雨（星詠星宿）" if br == "meteor" else "👑 尚未覺醒（點亮任一終極大星）"))

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	var br_lbl := Label.new()
	br_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br_lbl.add_theme_font_size_override("font_size", 17)
	br_lbl.add_theme_color_override("font_color", Color("#fde047"))
	br_lbl.text = "✨ 25格星盤 · " + br_txt
	hdr_row.add_child(br_lbl)

	var respec_btn := Button.new()
	respec_btn.text = "♻️ 重置星盤"
	respec_btn.custom_minimum_size = Vector2(138, 56)
	respec_btn.add_theme_font_size_override("font_size", 16)
	ArcadeTheme.style_button(respec_btn, "cyan")
	respec_btn.pressed.connect(func(): SaveManager.respec_hero_talents())
	hdr_row.add_child(respec_btn)
	target_vb.add_child(hdr_row)

	# Interactive 25-Node Radial Astrolabe Star Chart Canvas (Nioh-2 Inspired)
	var chart_frame := PanelContainer.new()
	chart_frame.custom_minimum_size = Vector2(0, 470)
	chart_frame.clip_contents = true
	chart_frame.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#070b1e"), Color("#cfa348"), 14, 3, 2))
	var chart := StarChartControl.new()
	chart.set_anchors_preset(Control.PRESET_FULL_RECT)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart.selected_id = selected_star_id
	chart.node_selected.connect(func(nid: String):
		selected_star_id = nid
		_refresh_lobby()
	)
	chart_frame.add_child(chart)
	target_vb.add_child(chart_frame)

	# Fingertip Zoom & Pan Toolbar for 25-Node Astrolabe
	var z_row := HBoxContainer.new()
	z_row.add_theme_constant_override("separation", 8)
	var z_hint := Label.new()
	z_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	z_hint.add_theme_font_size_override("font_size", 14)
	z_hint.add_theme_color_override("font_color", Color("#94a3b8"))
	z_hint.text = "👆 點擊星辰查看／放大後可拖曳滑動星盤"
	z_row.add_child(z_hint)

	var zin := Button.new()
	zin.text = "🔍放大"
	zin.custom_minimum_size = Vector2(98, 52)
	zin.add_theme_font_size_override("font_size", 16)
	ArcadeTheme.style_button(zin, "cyan")
	zin.pressed.connect(func():
		AudioManager.play_sfx("tick")
		chart.set_zoom(chart.zoom_scale + 0.25)
	)
	z_row.add_child(zin)

	var zout := Button.new()
	zout.text = "🔎縮小"
	zout.custom_minimum_size = Vector2(98, 52)
	zout.add_theme_font_size_override("font_size", 16)
	ArcadeTheme.style_button(zout, "nav_idle")
	zout.pressed.connect(func():
		AudioManager.play_sfx("tick")
		chart.set_zoom(chart.zoom_scale - 0.25)
	)
	z_row.add_child(zout)

	var zrst := Button.new()
	zrst.text = "🎯置中"
	zrst.custom_minimum_size = Vector2(98, 52)
	zrst.add_theme_font_size_override("font_size", 16)
	ArcadeTheme.style_button(zrst, "gold")
	zrst.pressed.connect(func():
		AudioManager.play_sfx("tick")
		chart.reset_view()
	)
	z_row.add_child(zrst)
	target_vb.add_child(z_row)

	# Selected Star Node Inspector Card
	var nid: String = selected_star_id if GameData.hero_talents.has(selected_star_id) else "root"
	var n: Dictionary = GameData.hero_talents.get(nid, {})
	var cur_lv: int = int(SaveManager.meta["hero_talents"].get(nid, 0))
	var max_lv: int = int(n.get("max_lv", 1))
	var cost := SaveManager.get_talent_cost(nid)
	var prereq := SaveManager.is_talent_prereq_met(nid)
	var accent: Color = StarChartControl.NODE_META.get(nid, {}).get("col", Color("#fbbf24"))

	var insp := PanelContainer.new()
	insp.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d1732f5"), accent, 14, 3, 12))
	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 8)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	var nm_lbl := Label.new()
	nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm_lbl.add_theme_font_size_override("font_size", 21)
	nm_lbl.add_theme_color_override("font_color", accent.lightened(0.2))
	nm_lbl.text = "✦ %s  (Lv.%d / %d)" % [str(n.get("name", nid)), cur_lv, max_lv]
	top_hb.add_child(nm_lbl)

	var tip_lbl := Label.new()
	tip_lbl.add_theme_font_size_override("font_size", 14)
	tip_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	tip_lbl.text = "共 25 格星辰"
	top_hb.add_child(tip_lbl)
	ivb.add_child(top_hb)

	var desc_lbl := Label.new()
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 17)
	desc_lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
	desc_lbl.text = _get_talent_desc(nid)
	ivb.add_child(desc_lbl)

	var act_btn := Button.new()
	act_btn.custom_minimum_size = Vector2(0, 74)
	act_btn.add_theme_font_size_override("font_size", 21)
	if cur_lv >= max_lv:
		if bool(n.get("capstone", false)):
			var b_id := str(n.get("branch", ""))
			var active := SaveManager.get_active_hero_branch() == b_id
			act_btn.text = "✅ 已啟動此終極星宿奧義" if active else "⚡ 切換啟動此奧義"
			ArcadeTheme.style_button(act_btn, "emerald" if active else "gold")
			act_btn.pressed.connect(func():
				SaveManager.meta["active_hero_branch"] = b_id
				AudioManager.play_sfx("summon")
				SaveManager.save_meta()
			)
		else:
			act_btn.text = "★ 此星辰已完全點亮 (MAX)"
			act_btn.disabled = true
	else:
		act_btn.text = ("✨ 點亮星辰 (🎟️ %d 代幣)" % cost) if prereq else "🔒 需先點亮連線的前置星辰"
		act_btn.disabled = (not prereq) or int(SaveManager.meta["tokens"]) < cost
		if not act_btn.disabled:
			ArcadeTheme.style_button(act_btn, "yellow_cta" if bool(n.get("capstone", false)) else "emerald")
		var nid_c: String = nid
		act_btn.pressed.connect(func(): SaveManager.upgrade_hero_talent(nid_c))
	ivb.add_child(act_btn)
	insp.add_child(ivb)
	target_vb.add_child(insp)

	# Inline Attribute Allocation Panel if not already pinned at top
	if not show_attr_drawer:
		target_vb.add_child(_make_attr_allocation_panel())

func _populate_gadgets_tab(target_vb: VBoxContainer) -> void:
	var eq_list: Array = SaveManager.meta.get("equipped_gadgets", [])
	var info := Label.new()
	info.text = "🔮 戰術魔導具配置（已攜帶 %d / 5，同步顯示於主頁技能列）" % eq_list.size()
	info.add_theme_font_size_override("font_size", 16)
	info.add_theme_color_override("font_color", Color("#fce181"))
	target_vb.add_child(info)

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
			10, 2, 10
		))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)
		var title := Label.new()
		title.text = "%s\n%s" % [str(GADGET_SHORT.get(gid, g["name"])), ("Lv.%d/%d %s" % [lv, int(g.get("max_lv", 3)), "✅攜帶" if equipped else "未帶"]) if unlocked else "🔒 未解鎖"]
		title.add_theme_font_size_override("font_size", 17)
		vb.add_child(title)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 6)
		if unlocked:
			var tog := Button.new()
			tog.text = "卸下" if equipped else "攜帶"
			tog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tog.custom_minimum_size = Vector2(0, 62)
			tog.add_theme_font_size_override("font_size", 17)
			ArcadeTheme.style_button(tog, "crimson" if equipped else "emerald")
			var gid_c: String = gid
			tog.pressed.connect(func(): SaveManager.toggle_equip_gadget(gid_c))
			btn_row.add_child(tog)

		var ub := Button.new()
		ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ub.custom_minimum_size = Vector2(0, 62)
		ub.add_theme_font_size_override("font_size", 16)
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
	target_vb.add_child(grid)

func _populate_units_tab(target_vb: VBoxContainer) -> void:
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
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0d1836eb"), Color("#cfa348") if unlocked else Color("#4b5563"), 10, 2, 10))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 8)
		top_hb.add_child(ArcadeTheme.make_portrait(uid, Vector2(68, 68), Color("#fce181") if unlocked else Color("#475569"), 2))
		var stat_lbl := Label.new()
		stat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stat_lbl.add_theme_font_size_override("font_size", 16)
		stat_lbl.text = "%s\n%s\nHP %d · ATK %d" % [
			str(u.get("name", uid)),
			("Lv.%d / 5" % lv) if unlocked else "🔒 未解鎖",
			int(u.get("base_hp", 20)), int(u.get("base_atk", 5))
		]
		top_hb.add_child(stat_lbl)
		vb.add_child(top_hb)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 62)
		btn.add_theme_font_size_override("font_size", 17)
		if not unlocked:
			var uc := int(u.get("unlock_cost", 40))
			btn.text = "🔓 解鎖 (🎟️%d)" % uc
			btn.disabled = int(SaveManager.meta["tokens"]) < uc
			if not btn.disabled:
				ArcadeTheme.style_button(btn, "gold")
		elif lv >= 5:
			btn.text = "★ 滿級精銳"
			btn.disabled = true
		else:
			var c := 12 + (lv - 1) * 14
			btn.text = "⬆️ 強化 (🎟️%d)" % c
			btn.disabled = int(SaveManager.meta["tokens"]) < c
			if not btn.disabled:
				ArcadeTheme.style_button(btn, "emerald")
		var uid_c: String = uid
		btn.pressed.connect(func(): SaveManager.upgrade_unit(uid_c))
		vb.add_child(btn)
		card.add_child(vb)
		grid.add_child(card)
	target_vb.add_child(grid)

func _populate_machine_tab(target_vb: VBoxContainer) -> void:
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
		lbl.add_theme_font_size_override("font_size", 17)
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(150, 66)
		btn.add_theme_font_size_override("font_size", 17)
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
		target_vb.add_child(card)

func _launch_run(mode: String) -> void:
	var start_st := int(SaveManager.meta.get("selected_stage", 1)) if mode == "standard" else 1
	run_mgr.start_new_run(mode, start_st)
	AudioManager.play_sfx("summon")
	_switch_screen("map")

# ==============================================================================
# 2. TACTICAL EXPEDITION MAP SCREEN (10 SUB-STAGES + LOWER THUMB-ZONE CARDS)
# ==============================================================================
func _render_map() -> void:
	_clear_children(map_view)
	var hdr_card := PanelContainer.new()
	hdr_card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c152ee8"), Color("#e6b84c"), 12, 2, 12))
	var hdr_vb := VBoxContainer.new()
	hdr_vb.add_theme_constant_override("separation", 8)

	var top_bar_row := HBoxContainer.new()
	top_bar_row.add_theme_constant_override("separation", 10)

	var hdr := Label.new()
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hdr.add_theme_font_size_override("font_size", 20)
	hdr.add_theme_color_override("font_color", Color("#fce181"))
	hdr.text = "🗺️ %s\n🏰 主城 %d/%d  ·  🪙 %d 幣" % [
		run_mgr.get_stage_label(),
		run_mgr.castle_hp, run_mgr.castle_max_hp, run_mgr.gold
	]
	top_bar_row.add_child(hdr)

	var retreat_btn := Button.new()
	retreat_btn.text = "🏛️ 撤軍"
	retreat_btn.custom_minimum_size = Vector2(132, 66)
	retreat_btn.add_theme_font_size_override("font_size", 19)
	ArcadeTheme.style_button(retreat_btn, "crimson")
	retreat_btn.pressed.connect(func(): _switch_screen("lobby"))
	top_bar_row.add_child(retreat_btn)
	hdr_vb.add_child(top_bar_row)

	# 10-Step Sub-Stage Progress Stepper (Visualizes 1..10 with Mid-Boss 5 & Boss 10)
	if run_mgr.mode != "endless":
		var step_row := HBoxContainer.new()
		step_row.add_theme_constant_override("separation", 4)
		for st: int in range(1, 11):
			var pip := PanelContainer.new()
			pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pip.custom_minimum_size = Vector2(0, 38)
			var is_done := st < run_mgr.floor_num
			var is_cur := st == run_mgr.floor_num
			var bg_c := Color("#14532de8") if is_done else (Color("#78350ff5") if is_cur else Color("#111827d8"))
			var bd_c := Color("#4ade80") if is_done else (Color("#fde047") if is_cur else (Color("#f87171") if st in [5, 10] else Color("#334155")))
			pip.add_theme_stylebox_override("panel", ArcadeTheme.make_box(bg_c, bd_c, 6, 2 if is_cur else 1, 2))
			var pl := Label.new()
			pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pl.add_theme_font_size_override("font_size", 13)
			pl.add_theme_color_override("font_color", Color("#fef08a") if is_cur else (Color("#86efac") if is_done else Color("#cbd5e1")))
			pl.text = "✅" if is_done else ("👑" if st == 10 else ("💀" if st == 5 else str(st)))
			pip.add_child(pl)
			step_row.add_child(pip)
		hdr_vb.add_child(step_row)

	hdr_card.add_child(hdr_vb)
	map_view.add_child(hdr_card)

	if not status_toast.is_empty():
		var toast := Label.new()
		toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		toast.add_theme_font_size_override("font_size", 17)
		toast.add_theme_color_override("font_color", Color("#6ee7b7"))
		toast.text = status_toast
		map_view.add_child(toast)
		status_toast = ""

	# Expandable Spacer ABOVE node cards -> pushes all selectable stage cards into the lower thumb zone!
	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.add_child(top_spacer)

	var hint_lbl := Label.new()
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.add_theme_font_size_override("font_size", 16)
	hint_lbl.add_theme_color_override("font_color", Color("#93c5fd"))
	hint_lbl.text = "👇 選擇下一站進軍路線（單手拇指操作區）"
	map_view.add_child(hint_lbl)

	for node in run_mgr.map_choices:
		var ntype: String = str(node["type"])
		var art_k := "boss_citadel" if ntype == "boss" else ("thorn_golem" if ntype == "elite" else ("supply_crate" if ntype == "shop" else ("cleric" if ntype == "camp" else "orc_sapper")))
		var bcol := Color("#fb7185") if ntype in ["boss", "elite"] else (Color("#34d399") if ntype == "camp" else (Color("#f5c249") if ntype == "shop" else Color("#60a5fa")))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0f1b3af0"), bcol, 12, 2, 12))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.add_child(ArcadeTheme.make_portrait(art_k, Vector2(88, 88), bcol, 2))
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tl := Label.new()
		tl.text = "%s %s" % [node["icon"], node["title"]]
		tl.add_theme_font_size_override("font_size", 22)
		tl.add_theme_color_override("font_color", Color("#fce181"))
		var dl := Label.new()
		dl.text = str(node["desc"])
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 16)
		vb.add_child(tl); vb.add_child(dl)
		hb.add_child(vb)

		var go := Button.new()
		go.text = "進軍 ▶"
		go.custom_minimum_size = Vector2(132, 90)
		go.add_theme_font_size_override("font_size", 21)
		ArcadeTheme.style_button(go, "crimson" if ntype in ["boss", "elite"] else ("emerald" if ntype == "camp" else "gold"))
		go.pressed.connect(func(): _enter_map_node(ntype))
		hb.add_child(go)
		card.add_child(hb)
		map_view.add_child(card)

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
				run_mgr.get_effective_battle_floor(),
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
	# --- ZONE 1: TOP FULL-WIDTH 2D BATTLEFIELD STAGE ---
	var stage_panel := PanelContainer.new()
	stage_panel.custom_minimum_size = Vector2(0, 290)
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_panel.size_flags_stretch_ratio = 0.88
	stage_panel.clip_contents = true
	stage_panel.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#090f20"), Color("#cfa348"), 12, 2, 0))
	battle_view.add_child(stage_panel)

	var stage_root := Control.new()
	stage_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_root.clip_contents = true
	stage_panel.add_child(stage_root)

	var stage_bg := TextureRect.new()
	stage_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stage_bg.clip_contents = true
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

	# Royal HUD Bar (Fingertip-Friendly Utility Controls)
	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 6)
	hud_label = Label.new()
	hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_label.add_theme_font_size_override("font_size", 18)
	hud_label.add_theme_color_override("font_color", Color("#fce181"))
	top_h.add_child(hud_label)

	speed_btn = Button.new()
	speed_btn.text = "1x"
	speed_btn.custom_minimum_size = Vector2(74, 56)
	speed_btn.add_theme_font_size_override("font_size", 19)
	speed_btn.pressed.connect(func():
		engine.speed_mult = 1.5 if engine.speed_mult < 1.2 else (2.0 if engine.speed_mult < 1.8 else 1.0)
		speed_btn.text = "%.1fx" % engine.speed_mult if engine.speed_mult == 1.5 else "%dx" % int(engine.speed_mult)
		AudioManager.play_sfx("tick")
	)
	top_h.add_child(speed_btn)

	var b_bgm := Button.new()
	b_bgm.text = "🎵"
	b_bgm.custom_minimum_size = Vector2(68, 56)
	b_bgm.add_theme_font_size_override("font_size", 20)
	b_bgm.pressed.connect(func():
		AudioManager.bgm_enabled = not AudioManager.bgm_enabled
		b_bgm.text = "🎵" if AudioManager.bgm_enabled else "🔕"
	)
	top_h.add_child(b_bgm)

	pause_btn = Button.new()
	pause_btn.text = "⏸️"
	pause_btn.custom_minimum_size = Vector2(68, 56)
	pause_btn.add_theme_font_size_override("font_size", 20)
	pause_btn.pressed.connect(func(): engine.paused = not engine.paused; pause_btn.text = "▶" if engine.paused else "⏸️")
	top_h.add_child(pause_btn)
	stage_vb.add_child(top_h)

	castle_hp_bar = ProgressBar.new()
	castle_hp_bar.custom_minimum_size = Vector2(0, 14)
	castle_hp_bar.show_percentage = false
	ArcadeTheme.style_bar(castle_hp_bar, Color("#10b981"), Color("#6ee7b7"))
	stage_vb.add_child(castle_hp_bar)

	# Live Animated 2D Chibi Pixel-Sprite Battlefield Stage (Slotbound-Style!)
	battle_stage = BattleStage2D.new()
	battle_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	battle_stage.setup(engine)
	stage_vb.add_child(battle_stage)

	# --- ZONE 2: MIDDLE 16-SLOT PIXEL-SPRITE LITTLE MARY WHEEL ---
	var board_holder := Control.new()
	board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_holder.size_flags_stretch_ratio = 1.05
	board_holder.custom_minimum_size = Vector2(0, 385)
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
		tex.anchor_left = 0.08; tex.anchor_right = 0.92
		tex.anchor_top = 0.04; tex.anchor_bottom = 0.72
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		inner.add_child(tex)

		var freeze_ov := ColorRect.new()
		freeze_ov.set_anchors_preset(Control.PRESET_FULL_RECT)
		freeze_ov.color = Color(0.25, 0.78, 1.0, 0.45)
		freeze_ov.visible = false
		inner.add_child(freeze_ov)

		var ribbon := ColorRect.new()
		ribbon.anchor_left = 0.0; ribbon.anchor_right = 1.0
		ribbon.anchor_top = 0.70; ribbon.anchor_bottom = 1.0
		ribbon.color = Color(0.03, 0.06, 0.14, 0.84)
		inner.add_child(ribbon)

		var name_lbl := Label.new()
		name_lbl.anchor_left = 0.0; name_lbl.anchor_right = 1.0
		name_lbl.anchor_top = 0.68; name_lbl.anchor_bottom = 1.0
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

	# Majestic Center 3x3 Hero Command Altar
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
	hero_top.add_child(ArcadeTheme.make_portrait("hero_lord", Vector2(64, 64), Color("#fce181"), 2))
	var ht_vb := VBoxContainer.new()
	ht_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	altar_branch_lbl = Label.new()
	altar_branch_lbl.add_theme_font_size_override("font_size", 17)
	altar_branch_lbl.add_theme_color_override("font_color", Color("#fce181"))
	var sub_tip := Label.new()
	sub_tip.text = "點擊上方怪物小人鎖定集火 🎯"
	sub_tip.add_theme_font_size_override("font_size", 13)
	sub_tip.add_theme_color_override("font_color", Color("#93c5fd"))
	ht_vb.add_child(altar_branch_lbl); ht_vb.add_child(sub_tip)
	hero_top.add_child(ht_vb)
	altar_vb.add_child(hero_top)

	banner_label = Label.new()
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.add_theme_font_size_override("font_size", 15)
	banner_label.add_theme_color_override("font_color", Color("#fef08a"))
	altar_vb.add_child(banner_label)

	# Labeled Coin / FEVER / Evo meters inside Center Altar
	var m_vb := VBoxContainer.new()
	m_vb.add_theme_constant_override("separation", 5)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 6)
	var c_lbl := Label.new()
	c_lbl.text = "🪙產幣"
	c_lbl.custom_minimum_size = Vector2(62, 0)
	c_lbl.add_theme_font_size_override("font_size", 13)
	c_lbl.add_theme_color_override("font_color", Color("#fde68a"))
	coin_bar = ProgressBar.new()
	coin_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coin_bar.custom_minimum_size = Vector2(0, 14)
	coin_bar.show_percentage = false
	ArcadeTheme.style_bar(coin_bar, Color("#f59e0b"), Color("#fde68a"))
	c_row.add_child(c_lbl); c_row.add_child(coin_bar)

	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 6)
	var f_lbl := Label.new()
	f_lbl.text = "⚡雷神"
	f_lbl.custom_minimum_size = Vector2(62, 0)
	f_lbl.add_theme_font_size_override("font_size", 13)
	f_lbl.add_theme_color_override("font_color", Color("#67e8f9"))
	fever_bar = ProgressBar.new()
	fever_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fever_bar.custom_minimum_size = Vector2(0, 18)
	ArcadeTheme.style_bar(fever_bar, Color("#0284c7"), Color("#67e8f9"))
	f_row.add_child(f_lbl); f_row.add_child(fever_bar)

	master_atb_bar = ProgressBar.new()
	master_atb_bar.custom_minimum_size = Vector2(0, 10)
	master_atb_bar.show_percentage = false
	ArcadeTheme.style_bar(master_atb_bar, Color("#06b6d4"), Color("#67e8f9"))
	m_vb.add_child(c_row); m_vb.add_child(f_row); m_vb.add_child(master_atb_bar)
	altar_vb.add_child(m_vb)

	# --- ZONE 3: ERGONOMIC FINGERTIP THUMB CONTROL DECK ---
	gadget_deck = VBoxContainer.new()
	gadget_deck.add_theme_constant_override("separation", 8)
	battle_view.add_child(gadget_deck)

	hilo_bar = HBoxContainer.new()
	hilo_bar.visible = false
	hilo_bar.add_theme_constant_override("separation", 10)
	for pick in [["high", "🔴 押大 (4・5・6)", "crimson"], ["low", "🔵 押小 (1・2・3)", "cyan"]]:
		var hb := Button.new()
		hb.text = pick[1]
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.custom_minimum_size = Vector2(0, 84)
		hb.add_theme_font_size_override("font_size", 21)
		ArcadeTheme.style_button(hb, pick[2])
		var p_val: String = pick[0]
		hb.pressed.connect(func(): hilo_bar.visible = false; engine.use_gadget("hi_lo", p_val))
		hilo_bar.add_child(hb)
	battle_view.add_child(hilo_bar)

	fever_btn = Button.new()
	fever_btn.text = "⚡ 雷神降臨！777 連消倍數拉霸（超高傷害）"
	fever_btn.custom_minimum_size = Vector2(0, 92)
	fever_btn.visible = false
	fever_btn.add_theme_font_size_override("font_size", 21)
	ArcadeTheme.style_button(fever_btn, "cyan")
	fever_btn.pressed.connect(_launch_thor_slot)
	battle_view.add_child(fever_btn)

	spin_btn = Button.new()
	spin_btn.custom_minimum_size = Vector2(0, 118)
	spin_btn.add_theme_font_size_override("font_size", 27)
	ArcadeTheme.style_button(spin_btn, "gold")
	spin_btn.pressed.connect(func(): _spin_wheel(false))
	battle_view.add_child(spin_btn)

func _rebuild_battle_gadget_strip() -> void:
	_clear_children(gadget_deck)
	gadget_buttons.clear()
	var g_unl: Dictionary = SaveManager.meta.get("unlocked_gadgets", {})
	var raw_eq: Array = SaveManager.meta.get("equipped_gadgets", [])
	var eq_g: Array[String] = []
	for g in raw_eq:
		var gs := str(g)
		if bool(g_unl.get(gs, false)):
			eq_g.append(gs)

	if eq_g.is_empty():
		var hint_p := PanelContainer.new()
		hint_p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1528cc"), Color("#334155"), 10, 1, 8))
		var hlbl := Label.new()
		hlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hlbl.add_theme_font_size_override("font_size", 15)
		hlbl.add_theme_color_override("font_color", Color("#94a3b8"))
		hlbl.text = "🔮 尚未攜帶魔導具（主角 Lv.3 解鎖營地魔導工坊後購買攜帶）"
		hint_p.add_child(hlbl)
		gadget_deck.add_child(hint_p)
		return

	# Ergonomic 2-row wide fingertip layout: up to 3 wide buttons on Row 1 + remaining on Row 2
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	gadget_deck.add_child(row1)
	if eq_g.size() > 3:
		gadget_deck.add_child(row2)
	for i: int in range(eq_g.size()):
		var g_str := eq_g[i]
		var gb := Button.new()
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(0, 84)
		gb.add_theme_font_size_override("font_size", 19)
		ArcadeTheme.style_button(gb, "cyan")
		gb.pressed.connect(func(): _on_gadget_pressed(g_str))
		if i < 3:
			row1.add_child(gb)
		else:
			row2.add_child(gb)
		gadget_buttons[g_str] = gb

func _on_gadget_pressed(gid: String) -> void:
	if gid == "hi_lo":
		hilo_bar.visible = not hilo_bar.visible
		return
	hilo_bar.visible = false
	engine.use_gadget(gid)

func _launch_thor_slot() -> void:
	if not engine.battle_active or engine.spinning or engine.fever < 100 or thor_overlay == null or thor_overlay.active:
		return
	engine.fever = 0
	engine.paused = true
	hilo_bar.visible = false
	fever_btn.visible = false
	_refresh_battle_ui()
	thor_overlay.start_thor_bonus(engine.get_thor_base_power(), SaveManager.get_hero_attr("luk"))

func _on_thor_slot_completed(final_dmg: int, total_mult: int, cascades: int) -> void:
	if screen_mode != "battle" or not engine.battle_active:
		return
	engine.paused = false
	pause_btn.text = "⏸️"
	engine.apply_thor_slot_burst(final_dmg, total_mult, cascades)
	_refresh_battle_ui()

func _spin_wheel(is_train: bool) -> void:
	if not engine.battle_active or engine.spinning:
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
		if not engine.battle_active or screen_mode != "battle":
			engine.spinning = false
			return
		engine.wheel.cursor_idx = (engine.wheel.cursor_idx + 1) % 16
		AudioManager.play_sfx("tick")
		_refresh_battle_ui()
		var p := float(s) / float(steps)
		var delay := 0.075 if p > 0.85 else (0.04 if p > 0.7 else 0.017)
		await get_tree().create_timer(delay / engine.speed_mult).timeout

	if not engine.battle_active or screen_mode != "battle":
		engine.spinning = false
		return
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
	var st_short := ("F%d" % run_mgr.floor_num) if run_mgr.mode == "endless" else ("%d-%d" % [run_mgr.chapter_num, run_mgr.floor_num])
	hud_label.text = "🏰%d/%d · 🪙%d · ⚔️%d/%d · %s W%d/%d" % [
		engine.castle_hp, engine.castle_max_hp, engine.gold,
		engine.army.size(), engine.army_cap, st_short, engine.wave_idx + 1, engine.waves.size()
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

	# Refresh 16 Pixel-Sprite Wheel Cells
	for i: int in range(16):
		var s: Dictionary = engine.wheel.slots[i]
		var def_id: String = s["def_id"]
		var cell: Dictionary = wheel_cells[i]
		var adj := engine.wheel.get_adjacency_bonus(i)
		var has_aura: bool = (int(adj["lv_bonus"]) > 0 or int(adj["shield_bonus"]) > 0 or int(adj["atb_bonus"]) > 0) and GameData.units.has(def_id)

		var tex_node: TextureRect = cell["tex"]
		tex_node.texture = ArcadeTheme.get_sprite(def_id)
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

	for gid in gadget_buttons.keys():
		var cnt: int = int(engine.gadgets.get(gid, 0))
		gadget_buttons[gid].text = "%s  (%d)" % [str(GADGET_SHORT.get(gid, gid)), cnt]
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
	title.text = "🏆 %s 大捷！挑選戰利品強化輪盤" % run_mgr.get_stage_label()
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
			pick_b.custom_minimum_size = Vector2(124, 86)
			pick_b.add_theme_font_size_override("font_size", 20)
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
		skip_btn.custom_minimum_size = Vector2(0, 76)
		skip_btn.add_theme_font_size_override("font_size", 20)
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
		sb.custom_minimum_size = Vector2(0, 78)
		sb.add_theme_font_size_override("font_size", 19)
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
	leave_btn.custom_minimum_size = Vector2(0, 78)
	leave_btn.add_theme_font_size_override("font_size", 20)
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
	heal_btn.custom_minimum_size = Vector2(0, 102)
	heal_btn.add_theme_font_size_override("font_size", 21)
	ArcadeTheme.style_button(heal_btn, "emerald")
	heal_btn.pressed.connect(func():
		status_toast = run_mgr.camp_heal()
		run_mgr.advance_floor()
		_switch_screen("map")
	)
	overlay_view.add_child(heal_btn)

	var ench_btn := Button.new()
	ench_btn.text = "🧲 營火秘法附魔（隨機兵格獲得 x3 磁吸權重）"
	ench_btn.custom_minimum_size = Vector2(0, 102)
	ench_btn.add_theme_font_size_override("font_size", 21)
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
		b.custom_minimum_size = Vector2(0, 114)
		b.disabled = (did == "hero_art")
		ArcadeTheme.style_button(b, "violet" if did == "hero_art" else "cyan")

		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		var pt := TextureRect.new()
		pt.custom_minimum_size = Vector2(58, 58)
		pt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pt.texture = ArcadeTheme.get_sprite(did)
		pt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb := Label.new()
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 14)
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
	hdr.text = ("🏆 聖劍遠征大捷！" if run_won_flag else "💀 王國要塞淪陷！") + "\n抵達進度：%s  ·  勝場：%d\n🎟️ 結算獲得 +%d 星運代幣" % [
		run_mgr.get_stage_label(), run_mgr.battles_won, run_mgr.last_earned_tokens
	]
	vb.add_child(hdr)
	card.add_child(vb)
	overlay_view.add_child(card)

	var retry_btn := Button.new()
	retry_btn.text = "⚔️ 立即再度出征"
	retry_btn.custom_minimum_size = Vector2(0, 90)
	retry_btn.add_theme_font_size_override("font_size", 23)
	ArcadeTheme.style_button(retry_btn, "emerald")
	retry_btn.pressed.connect(func(): _launch_run(run_mgr.mode))
	overlay_view.add_child(retry_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "🏛️ 返回大廳鍛造裝備／點亮天賦"
	lobby_btn.custom_minimum_size = Vector2(0, 90)
	lobby_btn.add_theme_font_size_override("font_size", 23)
	ArcadeTheme.style_button(lobby_btn, "gold")
	lobby_btn.pressed.connect(func(): _switch_screen("lobby"))
	overlay_view.add_child(lobby_btn)

func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()

func _append_log(msg: String) -> void:
	log_label.append_text(msg + "\n")
