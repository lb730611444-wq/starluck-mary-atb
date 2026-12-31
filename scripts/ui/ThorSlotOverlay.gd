class_name ThorSlotOverlay
extends ColorRect
## 雷神之錘 777 連消倍數拉霸 (Thor's Hammer 6x4 Scatter-Pay Tumbling Multiplier Slot Machine)
## Inspired by Gates of Olympus / 雷神之錘:
## - 6x4 (24-cell) jewel, 777 & Thor relic grid with 3 Free Spins
## - 4+ identical symbols anywhere on screen scatter-pay, flash & tumble down for chain cascades!
## - Glowing Multiplier Orbs (2x / 5x / 10x / 25x / 50x / 100x / 500x) zap into TOTAL MULTIPLIER!
## - Converts final (Base Score x Multiplier) into devastating AoE Thor Lightning damage in battle!

signal thor_completed(final_dmg: int, total_mult: int, total_cascades: int)

const COLS: int = 6
const ROWS: int = 4
const TOTAL_CELLS: int = 24

const SYMBOLS := {
	"seven":   { "icon": "7️⃣", "name": "777",  "val": 4.8, "bg": Color("#4c0519e8"), "bd": Color("#fde047") },
	"hammer":  { "icon": "🔨", "name": "雷錘", "val": 3.4, "bg": Color("#0c2a4de8"), "bd": Color("#38bdf8") },
	"helm":    { "icon": "👑", "name": "戰盔", "val": 2.6, "bg": Color("#3b2206e8"), "bd": Color("#fbbf24") },
	"ruby":    { "icon": "🔴", "name": "紅寶", "val": 1.9, "bg": Color("#3f0d1ae8"), "bd": Color("#fb7185") },
	"purple":  { "icon": "🟣", "name": "紫晶", "val": 1.6, "bg": Color("#2e1065e8"), "bd": Color("#c084fc") },
	"emerald": { "icon": "💚", "name": "翠玉", "val": 1.4, "bg": Color("#052e16e8"), "bd": Color("#4ade80") },
	"diamond": { "icon": "💎", "name": "藍鑽", "val": 1.2, "bg": Color("#082f49e8"), "bd": Color("#7dd3fc") }
}

const MULT_TIERS := [
	{ "val": 2,   "bg": Color("#15803df2"), "bd": Color("#86efac"), "txt": Color("#f0fdf4") },
	{ "val": 5,   "bg": Color("#1d4ed8f2"), "bd": Color("#93c5fd"), "txt": Color("#eff6ff") },
	{ "val": 10,  "bg": Color("#0284c7f2"), "bd": Color("#67e8f9"), "txt": Color("#ecfeff") },
	{ "val": 25,  "bg": Color("#7e22cef2"), "bd": Color("#e879f9"), "txt": Color("#faf5ff") },
	{ "val": 50,  "bg": Color("#db2777f2"), "bd": Color("#f9a8d4"), "txt": Color("#fdf2f8") },
	{ "val": 100, "bg": Color("#dc2626f5"), "bd": Color("#fde047"), "txt": Color("#fffbeb") },
	{ "val": 500, "bg": Color("#b45309fa"), "bd": Color("#fef08a"), "txt": Color("#ffffff") }
]

var base_power: float = 2.0
var luk_bonus: int = 0
var spins_left: int = 3
var total_base_score: float = 0.0
var total_mult: int = 1
var collected_mult_sum: int = 0
var total_cascades: int = 0
var active: bool = false
var fast_resolve: bool = false
var grid_data: Array = [] # 24 entries: { kind: "sym"|"mult", id: String, mult: int, used: bool }

# UI refs
var formula_lbl: Label
var mult_badge_lbl: Label
var spin_badge_lbl: Label
var status_lbl: Label
var cells: Array = [] # 24 Dictionaries { panel, lbl, sub }
var skip_btn: Button

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.05, 0.14, 0.88)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()

func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(686, 0)
	frame.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#07122ef8"), Color("#fbbf24"), 18, 4, 14))
	center.add_child(frame)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	frame.add_child(vb)

	# 1. Electric Title Banner
	var hdr_p := PanelContainer.new()
	hdr_p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0f2557f5"), Color("#38bdf8"), 12, 2, 8))
	var hdr_vb := VBoxContainer.new()
	hdr_vb.add_theme_constant_override("separation", 4)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#fef08a"))
	title.text = "⚡ 雷神之錘 777 連消倍數拉霸 ⚡"
	hdr_vb.add_child(title)

	formula_lbl = Label.new()
	formula_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	formula_lbl.add_theme_font_size_override("font_size", 21)
	formula_lbl.add_theme_color_override("font_color", Color("#67e8f9"))
	formula_lbl.text = "基礎 0  ×  倍率 1x  =  ⚡ 0 雷擊傷害"
	hdr_vb.add_child(formula_lbl)
	hdr_p.add_child(hdr_vb)
	vb.add_child(hdr_p)

	# 2. Counters Row (TOTAL MULTIPLIER + SPINS LEFT)
	var stat_hb := HBoxContainer.new()
	stat_hb.add_theme_constant_override("separation", 10)

	var mult_box := PanelContainer.new()
	mult_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mult_box.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#3b1706f2"), Color("#fbbf24"), 10, 3, 8))
	mult_badge_lbl = Label.new()
	mult_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mult_badge_lbl.add_theme_font_size_override("font_size", 24)
	mult_badge_lbl.add_theme_color_override("font_color", Color("#fde047"))
	mult_badge_lbl.text = "🔥 總倍率：1x"
	mult_box.add_child(mult_badge_lbl)
	stat_hb.add_child(mult_box)

	var spin_box := PanelContainer.new()
	spin_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin_box.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#1e1b4bf2"), Color("#a855f7"), 10, 3, 8))
	spin_badge_lbl = Label.new()
	spin_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_badge_lbl.add_theme_font_size_override("font_size", 24)
	spin_badge_lbl.add_theme_color_override("font_color", Color("#e9d5ff"))
	spin_badge_lbl.text = "🎰 免費轉數：3"
	spin_box.add_child(spin_badge_lbl)
	stat_hb.add_child(spin_box)
	vb.add_child(stat_hb)

	# 3. 6x4 Tumbling Reel Grid
	var board_p := PanelContainer.new()
	board_p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#040917f5"), Color("#cfa348"), 12, 3, 8))
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	cells.clear()
	for i: int in range(TOTAL_CELLS):
		var cp := PanelContainer.new()
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp.custom_minimum_size = Vector2(96, 98)
		cp.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color("#0c1830"), Color("#334155"), 12, 2, 2))
		var cvb := VBoxContainer.new()
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_theme_constant_override("separation", 0)
		var ml := Label.new()
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ml.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ml.add_theme_font_size_override("font_size", 34)
		var sl := Label.new()
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.add_theme_font_size_override("font_size", 13)
		sl.add_theme_color_override("font_color", Color("#cbd5e1"))
		cvb.add_child(ml)
		cvb.add_child(sl)
		cp.add_child(cvb)
		grid.add_child(cp)
		cells.append({ "panel": cp, "lbl": ml, "sub": sl })
	board_p.add_child(grid)
	vb.add_child(board_p)

	# 4. Live Cascade Status Line
	status_lbl = Label.new()
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 19)
	status_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	status_lbl.text = "⚡ 雷神降臨！4 個以上相同符號即消除並累計倍數球！"
	vb.add_child(status_lbl)

	# 5. Fast-Finish / Instant Strike Button
	skip_btn = Button.new()
	skip_btn.text = "⚡ 加速結算・立即降雷轟擊！"
	skip_btn.custom_minimum_size = Vector2(0, 82)
	skip_btn.add_theme_font_size_override("font_size", 22)
	ArcadeTheme.style_button(skip_btn, "yellow_cta")
	skip_btn.pressed.connect(func():
		fast_resolve = true
		AudioManager.play_sfx("hero_ult")
	)
	vb.add_child(skip_btn)

func start_thor_bonus(p_base_power: float, p_luk: int = 0) -> void:
	base_power = maxf(1.2, p_base_power)
	luk_bonus = maxi(0, p_luk)
	spins_left = 3
	total_base_score = 0.0
	total_mult = 1
	collected_mult_sum = 0
	total_cascades = 0
	fast_resolve = false
	active = true
	visible = true
	_refresh_header()
	AudioManager.play_sfx("hero_ult")
	_run_bonus_sequence()

func finish_immediately() -> void:
	if not active:
		return
	fast_resolve = true
	# Synchronously simulate any remaining spins if called from headless tests
	while spins_left > 0:
		spins_left -= 1
		_fill_random_grid(true)
		_resolve_grid_sync()
	_complete_bonus()

func _compute_final_damage() -> int:
	# Smooth high-impact scaling so 2x..500x multipliers feel awesome & become a true primary damage source
	var mult_factor := 1.0 + float(maxi(0, total_mult - 1)) * 0.14
	var raw := maxf(18.0, total_base_score * base_power * mult_factor)
	return maxi(22, int(round(raw)))

func _refresh_header() -> void:
	var est_dmg := _compute_final_damage() if total_base_score > 0.0 else 0
	formula_lbl.text = "基礎 %.1f  ×  總倍率 %dx  =  ⚡ %d 傷害" % [total_base_score * base_power, total_mult, est_dmg]
	mult_badge_lbl.text = "🔥 總倍率：%dx" % total_mult
	spin_badge_lbl.text = "🎰 剩餘轉數：%d" % spins_left

func _roll_cell(allow_mult: bool = true) -> Dictionary:
	# Chance of spawning a glowing Thor Multiplier Orb (2x .. 500x)
	var orb_chance := clampf(0.13 + float(luk_bonus) * 0.008, 0.13, 0.24)
	if allow_mult and randf() < orb_chance:
		var r := randf()
		var luck_shift := minf(0.12, float(luk_bonus) * 0.012)
		var tier_idx := 0
		if r < 0.025 + luck_shift * 0.25:
			tier_idx = 6 # 500x!
		elif r < 0.08 + luck_shift * 0.55:
			tier_idx = 5 # 100x!
		elif r < 0.18 + luck_shift * 0.8:
			tier_idx = 4 # 50x
		elif r < 0.34 + luck_shift:
			tier_idx = 3 # 25x
		elif r < 0.58:
			tier_idx = 2 # 10x
		elif r < 0.80:
			tier_idx = 1 # 5x
		else:
			tier_idx = 0 # 2x
		var m_val: int = int(MULT_TIERS[tier_idx]["val"])
		return { "kind": "mult", "id": "mult", "mult": m_val, "tier_idx": tier_idx, "used": false }

	# Regular symbols weighted so 4+ scatter combos cascade often
	var pool: Array[String] = ["diamond", "diamond", "emerald", "emerald", "purple", "purple", "ruby", "ruby", "helm", "hammer", "seven"]
	var sid: String = pool[randi() % pool.size()]
	return { "kind": "sym", "id": sid, "mult": 0, "tier_idx": 0, "used": false }

func _fill_random_grid(guarantee_match: bool = false) -> void:
	grid_data.clear()
	for _i: int in range(TOTAL_CELLS):
		grid_data.append(_roll_cell(true))
	if guarantee_match:
		# Ensure at least one exciting scatter match + 1 multiplier orb so every spin has fireworks
		var sym_keys := ["seven", "hammer", "helm", "ruby", "purple", "emerald", "diamond"]
		var chosen: String = sym_keys[randi() % sym_keys.size()]
		var idxs: Array[int] = []
		for k: int in range(TOTAL_CELLS):
			idxs.append(k)
		idxs.shuffle()
		for m: int in range(5):
			grid_data[idxs[m]] = { "kind": "sym", "id": chosen, "mult": 0, "tier_idx": 0, "used": false }
		var has_orb := false
		for cell in grid_data:
			if str(cell["kind"]) == "mult":
				has_orb = true
				break
		if not has_orb:
			grid_data[idxs[5]] = _roll_cell(true)
			grid_data[idxs[5]]["kind"] = "mult"
			if int(grid_data[idxs[5]]["mult"]) <= 0:
				var ti := 2 if randf() < 0.45 else 1
				grid_data[idxs[5]]["mult"] = int(MULT_TIERS[ti]["val"])
				grid_data[idxs[5]]["tier_idx"] = ti

func _render_grid(highlight_ids: Array[String] = [], zap_orbs: bool = false) -> void:
	for i: int in range(mini(TOTAL_CELLS, grid_data.size())):
		var d: Dictionary = grid_data[i]
		var ui: Dictionary = cells[i]
		var p: PanelContainer = ui["panel"]
		var ml: Label = ui["lbl"]
		var sl: Label = ui["sub"]
		if str(d["kind"]) == "mult":
			var ti := clampi(int(d.get("tier_idx", 0)), 0, MULT_TIERS.size() - 1)
			var mt: Dictionary = MULT_TIERS[ti]
			var bg: Color = Color("#fef08a") if zap_orbs else mt["bg"]
			var bd: Color = Color("#ffffff") if zap_orbs else mt["bd"]
			p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(bg, bd, 46, 4 if zap_orbs else 3, 2))
			ml.add_theme_font_size_override("font_size", 26 if int(d["mult"]) >= 100 else 30)
			ml.add_theme_color_override("font_color", Color("#0f172a") if zap_orbs else mt["txt"])
			ml.text = "%dx" % int(d["mult"])
			sl.text = "⚡雷倍" if not bool(d.get("used", false)) else "✅已吸"
			sl.add_theme_color_override("font_color", Color("#0f172a") if zap_orbs else Color("#fef08a"))
		else:
			var sid: String = str(d["id"])
			var sdef: Dictionary = SYMBOLS.get(sid, SYMBOLS["diamond"])
			var lit: bool = sid in highlight_ids
			var bg: Color = Color("#fde047ee") if lit else sdef["bg"]
			var bd: Color = Color("#ffffff") if lit else sdef["bd"]
			p.add_theme_stylebox_override("panel", ArcadeTheme.make_box(bg, bd, 12, 4 if lit else 2, 2))
			ml.add_theme_font_size_override("font_size", 36 if lit else 32)
			ml.add_theme_color_override("font_color", Color("#ffffff"))
			ml.text = str(sdef["icon"])
			sl.text = "💥消除!" if lit else str(sdef["name"])
			sl.add_theme_color_override("font_color", Color("#0f172a") if lit else Color("#e2e8f0"))

func _find_winning_symbols() -> Array[String]:
	var counts: Dictionary = {}
	for d in grid_data:
		if str(d["kind"]) == "sym":
			var sid: String = str(d["id"])
			counts[sid] = int(counts.get(sid, 0)) + 1
	var winners: Array[String] = []
	for sid in counts.keys():
		if int(counts[sid]) >= 4:
			winners.append(str(sid))
	return winners

func _tumble_replace(winners: Array[String]) -> float:
	var popped_score := 0.0
	for col: int in range(COLS):
		var survivors: Array = []
		for row: int in range(ROWS - 1, -1, -1):
			var idx := row * COLS + col
			var d: Dictionary = grid_data[idx]
			if str(d["kind"]) == "sym" and (str(d["id"]) in winners):
				var sdef: Dictionary = SYMBOLS.get(str(d["id"]), SYMBOLS["diamond"])
				popped_score += float(sdef["val"])
			else:
				survivors.append(d)
		# Fill from top with fresh tumbled symbols
		while survivors.size() < ROWS:
			survivors.append(_roll_cell(true))
		for row: int in range(ROWS - 1, -1, -1):
			grid_data[row * COLS + col] = survivors[ROWS - 1 - row]
	return popped_score

func _absorb_orbs() -> int:
	var added := 0
	for d in grid_data:
		if str(d["kind"]) == "mult" and not bool(d.get("used", false)):
			d["used"] = true
			added += int(d["mult"])
	if added > 0:
		collected_mult_sum += added
		total_mult = maxi(1, collected_mult_sum)
	return added

func _resolve_grid_sync() -> void:
	var spin_hit := false
	var safety := 0
	while safety < 8:
		safety += 1
		var winners := _find_winning_symbols()
		if winners.is_empty():
			break
		spin_hit = true
		total_cascades += 1
		total_base_score += _tumble_replace(winners)
	if spin_hit:
		_absorb_orbs()

func _run_bonus_sequence() -> void:
	while spins_left > 0 and active:
		spins_left -= 1
		_refresh_header()
		status_lbl.text = "🎰 雷神拉霸轉動中（剩餘 %d 轉）..." % spins_left
		_fill_random_grid(true)
		_render_grid()
		AudioManager.play_sfx("coin")
		if not fast_resolve:
			await get_tree().create_timer(0.26).timeout
		if not active:
			return

		var spin_hit := false
		var safety := 0
		while safety < 8 and active:
			safety += 1
			var winners := _find_winning_symbols()
			if winners.is_empty():
				break
			spin_hit = true
			total_cascades += 1
			_render_grid(winners, false)
			AudioManager.play_sfx("jackpot")
			status_lbl.text = "💥 連消 x%d！符號閃電爆破掉落！" % total_cascades
			if not fast_resolve:
				await get_tree().create_timer(0.26).timeout
			if not active:
				return
			total_base_score += _tumble_replace(winners)
			_render_grid()
			_refresh_header()
			if not fast_resolve:
				await get_tree().create_timer(0.18).timeout
			if not active:
				return

		if spin_hit and active:
			var orb_gain := _absorb_orbs()
			if orb_gain > 0:
				_render_grid([], true)
				_refresh_header()
				AudioManager.play_sfx("hero_ult")
				status_lbl.text = "⚡ 雷神吸收倍數球 +%dx！總倍率躍升至 %dx！" % [orb_gain, total_mult]
				if not fast_resolve:
					await get_tree().create_timer(0.36).timeout
				if not active:
					return

	if active:
		var dmg := _compute_final_damage()
		status_lbl.text = "⚡ 雷神之錘充能完畢！降下 %dx 倍數天雷（⚡ %d 全體傷害）！" % [total_mult, dmg]
		_refresh_header()
		if not fast_resolve:
			await get_tree().create_timer(0.45).timeout
		if active:
			_complete_bonus()

func _complete_bonus() -> void:
	if not active:
		return
	active = false
	visible = false
	var final_dmg := _compute_final_damage()
	emit_signal("thor_completed", final_dmg, total_mult, total_cascades)
