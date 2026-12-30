extends Control
## Mobile-First 9:16 Playable Battle Controller (Press F5 in Godot 4 to Play!)
## Builds the 16-slot Little Mary perimeter wheel, center live ATB arena,
## 5-gadget thumb strip (with inline Hi-Lo chooser), Hero Art switcher, and Spin/FEVER controls.

@onready var engine: ATBBattleEngine = $ATBBattleEngine
@onready var vfx_layer: VFXLayer = $VFXLayer
@onready var left_sidebar: PanelContainer = $Columns/LeftSidebar
@onready var center_machine: PanelContainer = $Columns/CenterMachine
@onready var right_sidebar: PanelContainer = $Columns/RightSidebar

var hud_label: Label
var coin_bar: ProgressBar
var fever_bar: ProgressBar
var banner_label: Label
var enemies_box: VBoxContainer
var army_grid: GridContainer
var wheel_buttons: Array[Button] = []
var gadget_buttons: Dictionary = {}
var hilo_bar: HBoxContainer
var fever_btn: Button
var spin_btn: Button
var log_label: RichTextLabel
var hero_branch_btns: Dictionary = {}

const SLOT_ICONS := {
	"shield_guard": "🛡️盾兵", "paladin": "⚜️聖騎", "archer": "🏹弓手", "assassin": "🗡️刺客",
	"pyro_mage": "🧙火法", "cleric": "👼牧師", "venom_ranger": "🧪毒俠", "dragon_rider": "🐉龍騎",
	"hero_art": "👑主角技", "blank_gear": "⚙️空轉", "lucky_train": "⭐送燈",
	"war_horn": "📯號角", "supply_crate": "🪙補給", "boss_bomb": "💣炸彈"
}

func _ready() -> void:
	_build_mobile_ui()
	engine.state_changed.connect(_refresh_ui)
	engine.battle_log.connect(_append_log)
	engine.vfx_requested.connect(func(t, p): vfx_layer.play_vfx(t, p, center_machine))
	engine.battle_ended.connect(_on_battle_ended)
	engine.start_battle(1, "normal", "sword")

func _process(_delta: float) -> void:
	if engine.enemies.is_empty():
		return
	coin_bar.value = engine.coin_frac * 100.0
	_update_live_spin_btn()

func _build_mobile_ui() -> void:
	# Right sidebar live combat log (auto-visible on PC wide-screen)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	right_sidebar.add_child(log_label)

	# Main 9:16 Portrait Mobile Column inside CenterMachine
	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 8)
	center_machine.add_child(root_vbox)

	# 1. Top Mobile HUD + Hero Branch Quick Switcher
	hud_label = Label.new()
	hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_label.add_theme_font_size_override("font_size", 22)
	root_vbox.add_child(hud_label)

	var meters := HBoxContainer.new()
	coin_bar = ProgressBar.new()
	coin_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coin_bar.custom_minimum_size = Vector2(0, 18)
	coin_bar.show_percentage = false
	fever_bar = ProgressBar.new()
	fever_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fever_bar.custom_minimum_size = Vector2(0, 18)
	meters.add_child(coin_bar)
	meters.add_child(fever_bar)
	root_vbox.add_child(meters)

	var top_bar := HBoxContainer.new()
	for b_pair in [["sword", "⚔️連續劍"], ["dragon", "🐉召喚龍"], ["meteor", "☄️流星雨"]]:
		var btn := Button.new()
		btn.text = b_pair[1]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.pressed.connect(func(): engine.hero_branch = b_pair[0]; _refresh_ui())
		top_bar.add_child(btn)
		hero_branch_btns[b_pair[0]] = btn
	var pause_btn := Button.new()
	pause_btn.text = "⏸️"
	pause_btn.custom_minimum_size = Vector2(58, 44)
	pause_btn.pressed.connect(func(): engine.paused = not engine.paused; pause_btn.text = "▶" if engine.paused else "⏸️")
	top_bar.add_child(pause_btn)
	root_vbox.add_child(top_bar)

	# 2. 5x5 Little Mary Perimeter Wheel + Center ATB Arena
	var board_holder := Control.new()
	board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_holder.custom_minimum_size = Vector2(0, 620)
	root_vbox.add_child(board_holder)

	wheel_buttons.clear()
	for i in range(16):
		var c := WheelEngine.PERIMETER_COORDS[i]
		var slot_btn := Button.new()
		slot_btn.anchor_left = c.x * 0.2
		slot_btn.anchor_right = (c.x + 1) * 0.2
		slot_btn.anchor_top = c.y * 0.2
		slot_btn.anchor_bottom = (c.y + 1) * 0.2
		slot_btn.offset_left = 3; slot_btn.offset_right = -3
		slot_btn.offset_top = 3; slot_btn.offset_bottom = -3
		slot_btn.add_theme_font_size_override("font_size", 18)
		board_holder.add_child(slot_btn)
		wheel_buttons.append(slot_btn)

	# Center 3x3 ATB Arena
	var arena := PanelContainer.new()
	arena.anchor_left = 0.2; arena.anchor_right = 0.8
	arena.anchor_top = 0.2; arena.anchor_bottom = 0.8
	arena.offset_left = 6; arena.offset_right = -6
	arena.offset_top = 6; arena.offset_bottom = -6
	board_holder.add_child(arena)

	var arena_vbox := VBoxContainer.new()
	arena_vbox.add_theme_constant_override("separation", 6)
	arena.add_child(arena_vbox)

	enemies_box = VBoxContainer.new()
	enemies_box.add_theme_constant_override("separation", 4)
	arena_vbox.add_child(enemies_box)

	army_grid = GridContainer.new()
	army_grid.columns = 3
	army_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arena_vbox.add_child(army_grid)

	banner_label = Label.new()
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.add_theme_font_size_override("font_size", 16)
	arena_vbox.add_child(banner_label)

	# 3. Bottom Thumb Zone: 5 Equipped Magic Gadgets + Inline Hi-Lo + FEVER + Spin Button
	var g_row := HBoxContainer.new()
	g_row.add_theme_constant_override("separation", 6)
	for gid in ["step_back", "step_fwd", "hi_lo", "echo_copy", "hero_lock"]:
		var gb := Button.new()
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(0, 68)
		gb.add_theme_font_size_override("font_size", 18)
		gb.pressed.connect(func(): _on_gadget_pressed(gid))
		g_row.add_child(gb)
		gadget_buttons[gid] = gb
	root_vbox.add_child(g_row)

	hilo_bar = HBoxContainer.new()
	hilo_bar.visible = false
	for pick in [["high", "🔴 押大 (4・5・6)"], ["low", "🔵 押小 (1・2・3)"]]:
		var hb := Button.new()
		hb.text = pick[1]
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.custom_minimum_size = Vector2(0, 56)
		hb.pressed.connect(func(): hilo_bar.visible = false; engine.use_gadget("hi_lo", pick[0]))
		hilo_bar.add_child(hb)
	root_vbox.add_child(hilo_bar)

	fever_btn = Button.new()
	fever_btn.text = "🚂 FEVER 100%%！免費 3 燈火車（不漲價）"
	fever_btn.custom_minimum_size = Vector2(0, 64)
	fever_btn.visible = false
	fever_btn.add_theme_font_size_override("font_size", 20)
	fever_btn.pressed.connect(func(): _spin_wheel(true))
	root_vbox.add_child(fever_btn)

	spin_btn = Button.new()
	spin_btn.custom_minimum_size = Vector2(0, 84)
	spin_btn.add_theme_font_size_override("font_size", 24)
	spin_btn.pressed.connect(func(): _spin_wheel(false))
	root_vbox.add_child(spin_btn)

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

	engine.spinning = true
	hilo_bar.visible = false
	var target := engine.wheel.pick_weighted_target(0)
	var steps := maxi(16, 16 + ((target - engine.wheel.cursor_idx + 16) % 16))
	for s in range(1, steps + 1):
		engine.wheel.cursor_idx = (engine.wheel.cursor_idx + 1) % 16
		_refresh_ui()
		var p := float(s) / float(steps)
		var delay := 0.085 if p > 0.85 else (0.045 if p > 0.7 else 0.02)
		await get_tree().create_timer(delay / engine.speed_mult).timeout

	engine.spinning = false
	var queue: Array[int] = engine.wheel.get_contiguous_combo(engine.wheel.cursor_idx)
	if is_train:
		for k in [1, 2]:
			var ti := (engine.wheel.cursor_idx - k + 16) % 16
			if not (ti in queue):
				queue.append(ti)
	engine.resolve_slots(queue)

func _refresh_ui() -> void:
	hud_label.text = "🏰 %d/%d  ·  🪙 %d  ·  ⚔️ %d/%d  ·  F%d W%d/%d" % [
		engine.castle_hp, engine.castle_max_hp, engine.gold,
		engine.army.size(), engine.army_cap, engine.floor_num, engine.wave_idx + 1, engine.waves.size()
	]
	fever_bar.value = engine.fever
	banner_label.text = engine.banner_text
	fever_btn.visible = engine.fever >= 100 and not engine.spinning

	for b_id in hero_branch_btns.keys():
		hero_branch_btns[b_id].modulate = Color(1.0, 0.88, 0.4) if engine.hero_branch == b_id else Color(0.8, 0.8, 0.8)

	# Update 16 wheel slots
	var hero_short := "⚔️連續劍" if engine.hero_branch == "sword" else ("🐉召喚龍" if engine.hero_branch == "dragon" else "☄️流星雨")
	for i in range(16):
		var s: Dictionary = engine.wheel.slots[i]
		var def_id: String = s["def_id"]
		var txt: String = hero_short if def_id == "hero_art" else str(SLOT_ICONS.get(def_id, def_id))
		if bool(s["frozen"]):
			txt = "❄️\n" + txt
		wheel_buttons[i].text = txt
		wheel_buttons[i].modulate = Color(1.0, 0.92, 0.35) if i == engine.wheel.cursor_idx else Color.WHITE

	# Update enemies
	for c in enemies_box.get_children():
		c.queue_free()
	for en in engine.enemies:
		var lbl := Label.new()
		lbl.text = "%s  HP %d/%d  ATB %d%%  距%d" % [en["name"], en["hp"], en["max_hp"], int(en["atb"]), int(en["dist"])]
		lbl.modulate = Color(0.5, 0.5, 0.5) if en["hp"] <= 0 else Color.WHITE
		enemies_box.add_child(lbl)

	# Update army
	for c in army_grid.get_children():
		c.queue_free()
	for u in engine.army:
		var lbl := Label.new()
		lbl.text = "%s\nHP %d\n⚡%d%%" % [u["name"], u["hp"], int(u["ult"])]
		army_grid.add_child(lbl)

	# Update gadgets
	var g_labels := { "step_back": "⏪後1格", "step_fwd": "⏩前1格", "hi_lo": "🎲比大小", "echo_copy": "⚡再召", "hero_lock": "🎯直達" }
	for gid in gadget_buttons.keys():
		var cnt: int = int(engine.gadgets.get(gid, 0))
		gadget_buttons[gid].text = "%s\n(%d)" % [g_labels[gid], cnt]
		gadget_buttons[gid].disabled = engine.spinning or cnt <= 0

	_update_live_spin_btn()

func _update_live_spin_btn() -> void:
	var cost := engine.get_current_spin_cost()
	var can_spin := (not engine.spinning) and (engine.gold >= cost)
	spin_btn.disabled = not can_spin
	spin_btn.text = "🎰 跑燈中..." if engine.spinning else ("🪙 投幣 %d 直接召喚（第%d抽）" % [cost, engine.wheel.spin_count + 1] if can_spin else "🪙 儲幣中 (%d / %d)" % [engine.gold, cost])

func _append_log(msg: String) -> void:
	log_label.append_text(msg + "\n")

func _on_battle_ended(victory: bool) -> void:
	if victory:
		var next_f := engine.floor_num + 1
		banner_label.text = "🏆 勝利！2 秒後自動進入第 %d 層..." % next_f
		await get_tree().create_timer(2.0).timeout
		engine.start_battle(next_f, engine.difficulty_id, engine.hero_branch)
	else:
		banner_label.text = "💀 主城淪陷！3 秒後重新挑戰第 1 層..."
		await get_tree().create_timer(3.0).timeout
		engine.start_battle(1, engine.difficulty_id, engine.hero_branch)
