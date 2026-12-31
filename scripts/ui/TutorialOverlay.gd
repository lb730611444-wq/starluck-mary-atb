class_name TutorialOverlay
extends Control
## Interactive 6-Step Spotlight Tutorial Overlay (Lobby 1-3 + Battle 4-6)
## Uses dimmed cutout spotlight + pulsing gold highlight + large fingertip-friendly buttons.

signal step_changed(phase: String, step_idx: int)
signal tutorial_finished(phase: String, skipped: bool)

var active_phase: String = "" # "lobby" | "battle"
var current_idx: int = 0
var elapsed: float = 0.0
var spot_norm: Rect2 = Rect2(0.05, 0.2, 0.9, 0.3)

var card_panel: PanelContainer
var step_badge_lbl: Label
var title_lbl: Label
var body_lbl: Label
var next_btn: Button
var skip_btn: Button

const LOBBY_STEPS := [
	{
		"badge": "新手教學 1 / 6 · 歡迎指揮官",
		"title": "🔥 森林營火主頁與 3★ 寶箱",
		"body": "歡迎來到《星運兵團小瑪莉》！\n在戰鬥中轉動 16 格小瑪莉輪盤即可「立即召喚」兵種作戰。\n通關時維持 40% / 80% 以上血量可獲得 2★ / 3★，開啟上方免費寶箱並解鎖「⚡快速掃蕩」！",
		"spot": Rect2(0.02, 0.14, 0.96, 0.56),
		"card_pos": "bottom",
		"next_txt": "下一步：查看裝備 ▶"
	},
	{
		"badge": "新手教學 2 / 6 · 裝備強化",
		"title": "🛡️ 紙娃娃裝備與一鍵合成進化",
		"body": "這裡可為主角穿戴【武器／防具／飾品】大幅提升全軍戰力！\n・點擊下方 5 欄彩色圖示格即可檢視與穿戴\n・兩件同名裝備可直接按「⚡一鍵合成」升階\n・湊齊兩件指定 T2+ 裝備還能「✨超進化」為 T5 神話神裝！",
		"spot": Rect2(0.02, 0.09, 0.96, 0.45),
		"card_pos": "bottom",
		"next_txt": "下一步：出擊準備 ▶"
	},
	{
		"badge": "新手教學 3 / 6 · 流派與出征",
		"title": "⚔️ 魔導具、天賦與開始闖關",
		"body": "・底部「🏕️營地」可升級兵種、機台產幣與配置 5 種戰術魔導具\n・底部「🌳天賦」可解鎖主角三大奧義：【連續劍／召喚龍／流星雨】\n・按下黃色大按鈕「⚔️ 開始闖關」就會進入實戰操作教學！",
		"spot": Rect2(0.02, 0.70, 0.96, 0.29),
		"card_pos": "top",
		"next_txt": "了解了！前往關卡 ⚔️"
	}
]

const BATTLE_STEPS := [
	{
		"badge": "實戰教學 4 / 6 · 即時戰場",
		"title": "🎯 ATB 自動交戰＋點擊鎖定集火",
		"body": "上方為即時 ATB 戰場（教學期間已貼心暫停敵軍）：\n・主角與您召喚的士兵會隨進度條自動普攻與放大招\n・直接點擊上方任一怪物小人，即可掛上黃圈「🎯鎖定集火」優先擊殺！",
		"spot": Rect2(0.01, 0.01, 0.98, 0.34),
		"card_pos": "bottom",
		"next_txt": "下一步：投幣召喚 ▶"
	},
	{
		"badge": "實戰教學 5 / 6 · 核心玩法",
		"title": "🪙 投幣直接召喚＋FEVER 火車",
		"body": "點擊最下方超大金色「🪙 投幣直接召喚」按鈕：\n・金幣會隨時間自動累積，輪盤停下瞬間立即召喚兵種出戰！\n・每次轉動皆會增加中央紫色 FEVER 條，滿 100% 免費發動「🚂 3 燈火車」連續召喚！",
		"spot": Rect2(0.01, 0.87, 0.98, 0.12),
		"card_pos": "middle",
		"next_txt": "下一步：戰術魔導具 ▶"
	},
	{
		"badge": "實戰教學 6 / 6 · 逆轉道具",
		"title": "🔮 雙排超大戰術魔導具按鈕",
		"body": "投幣按鈕上方的雙排大按鈕就是您的戰術魔導具：\n・⏪後1格 / ⏩前1格：微調停燈位置，精準搶奪主角奧義格！\n・🎲比大小：押中讓剛抽到的兵種雙倍登場！\n・⚡再召 / 🧲拆彈：再次召喚強兵或拆除頭目炸彈！",
		"spot": Rect2(0.01, 0.70, 0.98, 0.17),
		"card_pos": "top",
		"next_txt": "開始實戰！⚔️"
	}
]

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_card()

func _build_card() -> void:
	card_panel = PanelContainer.new()
	card_panel.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0e172ef8"), Color("#fbbf24"), 16, 4, 16))
	add_child(card_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card_panel.add_child(vb)

	step_badge_lbl = Label.new()
	step_badge_lbl.add_theme_font_size_override("font_size", 16)
	step_badge_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	vb.add_child(step_badge_lbl)

	title_lbl = Label.new()
	title_lbl.add_theme_font_size_override("font_size", 25)
	title_lbl.add_theme_color_override("font_color", Color("#fde047"))
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(title_lbl)

	body_lbl = Label.new()
	body_lbl.add_theme_font_size_override("font_size", 19)
	body_lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(body_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)

	skip_btn = Button.new()
	skip_btn.text = "跳過教學"
	skip_btn.custom_minimum_size = Vector2(148, 82)
	skip_btn.add_theme_font_size_override("font_size", 18)
	ArcadeTheme.style_button(skip_btn, "nav_idle")
	skip_btn.pressed.connect(_on_skip)
	btn_row.add_child(skip_btn)

	next_btn = Button.new()
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.custom_minimum_size = Vector2(0, 82)
	next_btn.add_theme_font_size_override("font_size", 22)
	ArcadeTheme.style_button(next_btn, "yellow_cta")
	next_btn.pressed.connect(_on_next)
	btn_row.add_child(next_btn)

	vb.add_child(btn_row)

func start_phase(phase: String) -> void:
	active_phase = phase
	current_idx = 0
	visible = true
	_apply_current_step()

func _get_steps() -> Array:
	return LOBBY_STEPS if active_phase == "lobby" else BATTLE_STEPS

func _apply_current_step() -> void:
	var steps := _get_steps()
	if current_idx < 0 or current_idx >= steps.size():
		visible = false
		emit_signal("tutorial_finished", active_phase, false)
		return

	var st: Dictionary = steps[current_idx]
	step_badge_lbl.text = str(st["badge"])
	title_lbl.text = str(st["title"])
	body_lbl.text = str(st["body"])
	next_btn.text = str(st["next_txt"])
	spot_norm = st["spot"]

	var cpos := str(st.get("card_pos", "bottom"))
	card_panel.anchor_left = 0.03
	card_panel.anchor_right = 0.97
	card_panel.offset_left = 0
	card_panel.offset_right = 0
	if cpos == "top":
		card_panel.anchor_top = 0.14
		card_panel.anchor_bottom = 0.14
		card_panel.offset_top = 0
		card_panel.offset_bottom = 360
	elif cpos == "middle":
		card_panel.anchor_top = 0.36
		card_panel.anchor_bottom = 0.36
		card_panel.offset_top = 0
		card_panel.offset_bottom = 360
	else:
		card_panel.anchor_top = 0.56
		card_panel.anchor_bottom = 0.56
		card_panel.offset_top = 0
		card_panel.offset_bottom = 370

	emit_signal("step_changed", active_phase, current_idx)
	queue_redraw()

func _on_next() -> void:
	AudioManager.play_sfx("tick")
	current_idx += 1
	_apply_current_step()

func _on_skip() -> void:
	AudioManager.play_sfx("tick")
	visible = false
	emit_signal("tutorial_finished", active_phase, true)

func _process(delta: float) -> void:
	if visible:
		elapsed += delta
		queue_redraw()

func _draw() -> void:
	if not visible:
		return
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return

	var sr := Rect2(spot_norm.position.x * w, spot_norm.position.y * h, spot_norm.size.x * w, spot_norm.size.y * h)
	var scrim := Color(0.01, 0.02, 0.06, 0.72)

	# 4 scrim rectangles leaving the spotlight area crystal-clear!
	draw_rect(Rect2(0.0, 0.0, w, sr.position.y), scrim)
	draw_rect(Rect2(0.0, sr.end.y, w, maxf(0.0, h - sr.end.y)), scrim)
	draw_rect(Rect2(0.0, sr.position.y, sr.position.x, sr.size.y), scrim)
	draw_rect(Rect2(sr.end.x, sr.position.y, maxf(0.0, w - sr.end.x), sr.size.y), scrim)

	# Pulsing glowing gold spotlight border
	var pulse := 0.72 + sin(elapsed * 5.0) * 0.28
	draw_rect(sr.grow(3.0), Color(1.0, 0.85, 0.20, pulse * 0.45), false, 8.0)
	draw_rect(sr, Color(1.0, 0.92, 0.35, pulse), false, 4.0)
