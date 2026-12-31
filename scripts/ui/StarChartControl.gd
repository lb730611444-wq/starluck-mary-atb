class_name StarChartControl
extends Control
## Interactive 2D Constellation Star Chart (星盤) for Hero Talent Tree
## Supports fingertip tap selection, glowing constellation links, rotating astrolabe rings & 3 capstone branches.

signal node_selected(node_id: String)

const NODE_POS := {
	"root": Vector2(0.50, 0.46),
	"sword_1": Vector2(0.32, 0.36),
	"sword_2": Vector2(0.20, 0.24),
	"sword_ult": Vector2(0.14, 0.11),
	"dragon_1": Vector2(0.68, 0.36),
	"dragon_2": Vector2(0.80, 0.24),
	"dragon_ult": Vector2(0.86, 0.11),
	"meteor_1": Vector2(0.40, 0.64),
	"meteor_2": Vector2(0.58, 0.76),
	"meteor_ult": Vector2(0.46, 0.89)
}

const NODE_META := {
	"root":       { "short": "領主核心", "branch": "core",   "col": Color("#fbbf24"), "big": true  },
	"sword_1":    { "short": "破甲劍氣", "branch": "sword",  "col": Color("#f87171"), "big": false },
	"sword_2":    { "short": "連斬加速", "branch": "sword",  "col": Color("#ef4444"), "big": false },
	"sword_ult":  { "short": "⚔️連續劍", "branch": "sword",  "col": Color("#fb7185"), "big": true  },
	"dragon_1":   { "short": "龍裔覺醒", "branch": "dragon", "col": Color("#fbbf24"), "big": false },
	"dragon_2":   { "short": "遠古龍息", "branch": "dragon", "col": Color("#f59e0b"), "big": false },
	"dragon_ult": { "short": "🐉召喚龍", "branch": "dragon", "col": Color("#fcd34d"), "big": true  },
	"meteor_1":   { "short": "星辰共鳴", "branch": "meteor", "col": Color("#c084fc"), "big": false },
	"meteor_2":   { "short": "隕星齊射", "branch": "meteor", "col": Color("#a855f7"), "big": false },
	"meteor_ult": { "short": "☄️流星雨", "branch": "meteor", "col": Color("#e879f9"), "big": true  }
}

const EDGES := [
	["root", "sword_1"], ["sword_1", "sword_2"], ["sword_2", "sword_ult"],
	["root", "dragon_1"], ["dragon_1", "dragon_2"], ["dragon_2", "dragon_ult"],
	["root", "meteor_1"], ["meteor_1", "meteor_2"], ["meteor_2", "meteor_ult"]
]

var selected_id: String = "root"
var elapsed: float = 0.0
var bg_stars: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	for i: int in range(64):
		bg_stars.append({
			"x": randf(),
			"y": randf(),
			"r": randf_range(1.0, 2.6),
			"p": randf_range(0.0, TAU),
			"s": randf_range(1.2, 3.5)
		})

func _process(delta: float) -> void:
	if visible:
		elapsed += delta
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	var pos := Vector2(-1, -1)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		pos = event.position
	if pos.x < 0.0:
		return
	var best_id := ""
	var best_dist := 62.0 # Generous fingertip hit radius
	for nid in NODE_POS.keys():
		var np := _node_screen_pos(nid)
		var d := pos.distance_to(np)
		if d < best_dist:
			best_dist = d
			best_id = str(nid)
	if not best_id.is_empty():
		selected_id = best_id
		AudioManager.play_sfx("tick")
		emit_signal("node_selected", best_id)
		queue_redraw()

func _node_screen_pos(nid: String) -> Vector2:
	var n: Vector2 = NODE_POS.get(nid, Vector2(0.5, 0.5))
	return Vector2(n.x * size.x, n.y * size.y)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return

	# Deep Cosmic Astrolabe Sky
	draw_rect(Rect2(0.0, 0.0, w, h), Color("#070b1e"))
	var center := Vector2(w * 0.5, h * 0.46)
	var min_dim := minf(w, h)

	# Nebula Soft Halos for the 3 Constellations
	draw_circle(Vector2(w * 0.22, h * 0.22), min_dim * 0.24, Color(0.95, 0.25, 0.30, 0.08))
	draw_circle(Vector2(w * 0.78, h * 0.22), min_dim * 0.24, Color(0.98, 0.65, 0.12, 0.08))
	draw_circle(Vector2(w * 0.50, h * 0.78), min_dim * 0.26, Color(0.68, 0.30, 0.96, 0.09))

	# Twinkling Distant Starfield
	for st in bg_stars:
		var a := 0.25 + 0.55 * (0.5 + 0.5 * sin(elapsed * float(st["s"]) + float(st["p"])))
		draw_circle(Vector2(float(st["x"]) * w, float(st["y"]) * h), float(st["r"]), Color(0.88, 0.94, 1.0, a))

	# Slowly Rotating Astrolabe Rings & Compass Ticks
	for ring_r in [min_dim * 0.20, min_dim * 0.35, min_dim * 0.48]:
		draw_arc(center, ring_r, 0.0, TAU, 64, Color(0.85, 0.70, 0.35, 0.16), 1.5)
	for t: int in range(24):
		var ang := float(t) * (TAU / 24.0) + elapsed * 0.06
		var p1 := center + Vector2(cos(ang), sin(ang)) * (min_dim * 0.455)
		var p2 := center + Vector2(cos(ang), sin(ang)) * (min_dim * 0.48)
		draw_line(p1, p2, Color(0.95, 0.80, 0.42, 0.22), 1.5)

	var ht: Dictionary = SaveManager.meta.get("hero_talents", {})
	var active_br := SaveManager.get_active_hero_branch()

	# Constellation Connecting Beams
	for edge in EDGES:
		var a_id: String = edge[0]
		var b_id: String = edge[1]
		var pa := _node_screen_pos(a_id)
		var pb := _node_screen_pos(b_id)
		var lv_a := int(ht.get(a_id, 0))
		var lv_b := int(ht.get(b_id, 0))
		var col: Color = NODE_META[b_id]["col"]
		if lv_a > 0 and lv_b > 0:
			draw_line(pa, pb, Color(col.r, col.g, col.b, 0.35), 9.0)
			draw_line(pa, pb, col.lightened(0.25), 3.5)
		elif lv_a > 0:
			draw_line(pa, pb, Color(col.r, col.g, col.b, 0.45), 2.5)
		else:
			draw_line(pa, pb, Color(0.35, 0.42, 0.58, 0.32), 2.0)

	# Draw All 10 Star Nodes
	var font := ArcadeTheme.get_font()
	for nid in NODE_POS.keys():
		var pos := _node_screen_pos(nid)
		var info: Dictionary = NODE_META[nid]
		var def: Dictionary = GameData.hero_talents.get(nid, {})
		var cur_lv := int(ht.get(nid, 0))
		var max_lv := int(def.get("max_lv", 1))
		var prereq := SaveManager.is_talent_prereq_met(nid)
		var cost := SaveManager.get_talent_cost(nid)
		var can_buy := (cur_lv < max_lv) and prereq and int(SaveManager.meta.get("tokens", 0)) >= cost
		var is_cap := bool(def.get("capstone", false))
		var is_active_ult := is_cap and cur_lv >= 1 and str(def.get("branch", "")) == active_br
		var base_col: Color = info["col"]
		var r: float = 27.0 if bool(info["big"]) else 20.0

		# Outer Glow if Lit, Active Capstone, or Affordable
		if is_active_ult:
			var p_rad := r + 12.0 + sin(elapsed * 4.5) * 3.0
			draw_circle(pos, p_rad, Color(base_col.r, base_col.g, base_col.b, 0.32))
			draw_arc(pos, p_rad, 0.0, TAU, 32, Color("#fef08a"), 2.5)
		elif cur_lv > 0:
			draw_circle(pos, r + 8.0, Color(base_col.r, base_col.g, base_col.b, 0.25))
		elif can_buy:
			var p_a := 0.30 + 0.35 * (0.5 + 0.5 * sin(elapsed * 5.0))
			draw_arc(pos, r + 7.0, 0.0, TAU, 24, Color(1.0, 0.92, 0.45, p_a), 2.5)

		# Selected Orbit Ring
		if nid == selected_id:
			var rot := elapsed * 1.4
			draw_arc(pos, r + 10.0, rot, rot + PI * 0.75, 18, Color("#ffffff"), 3.0)
			draw_arc(pos, r + 10.0, rot + PI, rot + PI * 1.75, 18, Color("#fde047"), 3.0)

		# Star Disc Body
		var fill_c := base_col if cur_lv > 0 else (Color("#1e2d4f") if prereq else Color("#0f172a"))
		var bd_c := Color("#fffbeb") if cur_lv >= max_lv else (base_col if prereq else Color("#475569"))
		draw_circle(pos, r, fill_c)
		draw_arc(pos, r, 0.0, TAU, 28, bd_c, 3.0)

		# Inner 4-Point Star Sparkle when lit
		if cur_lv > 0:
			var sp := r * 0.62
			draw_line(pos - Vector2(sp, 0), pos + Vector2(sp, 0), Color("#ffffff"), 2.5)
			draw_line(pos - Vector2(0, sp), pos + Vector2(0, sp), Color("#ffffff"), 2.5)
			draw_circle(pos, r * 0.28, Color("#fffbeb"))
		elif not prereq:
			draw_circle(pos, 5.0, Color("#64748b"))

		# Label & Level below node
		var txt := "%s %d/%d" % [str(info["short"]), cur_lv, max_lv]
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 14).x
		var tx := clampf(pos.x - tw * 0.5, 6.0, w - tw - 6.0)
		var ty := pos.y + r + 18.0
		if ty > h - 6.0:
			ty = pos.y - r - 8.0
		draw_string_outline(font, Vector2(tx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color("#040712"))
		draw_string(font, Vector2(tx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#fef08a") if cur_lv > 0 else Color("#cbd5e1"))
