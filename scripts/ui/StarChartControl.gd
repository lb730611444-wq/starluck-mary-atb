class_name StarChartControl
extends Control
## Nioh-2-Inspired 25-Node Radial Astrolabe Star Chart (星盤)
## Features: Radiant golden core sun, 3 concentric zodiac rings, 25 interconnected skill orbs,
## double-ring outer Capstone Medallions, touch drag-to-pan, and zoom controls!

signal node_selected(node_id: String)

# Polar-derived radial coordinates around (0.50, 0.50) across 3 concentric rings
const NODE_POS := {
	"root":       Vector2(0.50, 0.50),

	# Inner Ring 1 (radius ~0.165, 6 evenly spaced nodes)
	"core_eco":   Vector2(0.50, 0.33),
	"dragon_1":   Vector2(0.64, 0.41),
	"core_spd":   Vector2(0.66, 0.56),
	"meteor_1":   Vector2(0.50, 0.67),
	"core_atk":   Vector2(0.34, 0.56),
	"sword_1":    Vector2(0.36, 0.41),

	# Middle Ring 2 (radius ~0.30, branching pairs + core offshoots)
	"core_luck":  Vector2(0.50, 0.19),
	"dragon_2":   Vector2(0.74, 0.31),
	"dragon_2b":  Vector2(0.79, 0.43),
	"core_ult":   Vector2(0.80, 0.62),
	"meteor_2":   Vector2(0.41, 0.79),
	"meteor_2b":  Vector2(0.59, 0.79),
	"core_hp":    Vector2(0.20, 0.62),
	"sword_2b":   Vector2(0.21, 0.43),
	"sword_2":    Vector2(0.26, 0.31),

	# Outer Ring 3 (radius ~0.43, specialist sub-nodes + 3 GIANT Capstone Medallions)
	"sword_ult":  Vector2(0.16, 0.16),
	"sword_2c":   Vector2(0.34, 0.18),
	"sword_3":    Vector2(0.09, 0.37),

	"dragon_ult": Vector2(0.84, 0.16),
	"dragon_2c":  Vector2(0.66, 0.18),
	"dragon_3":   Vector2(0.91, 0.37),

	"meteor_ult": Vector2(0.50, 0.92),
	"meteor_2c":  Vector2(0.29, 0.88),
	"meteor_3":   Vector2(0.71, 0.88)
}

const NODE_META := {
	"root":       { "short": "覺醒",   "col": Color("#fde047"), "kind": "core" },
	"core_atk":   { "short": "戰意",   "col": Color("#f87171"), "kind": "orb"  },
	"core_hp":    { "short": "壁壘",   "col": Color("#4ade80"), "kind": "orb"  },
	"core_spd":   { "short": "迅捷",   "col": Color("#38bdf8"), "kind": "orb"  },
	"core_ult":   { "short": "蓄能",   "col": Color("#60a5fa"), "kind": "orb"  },
	"core_eco":   { "short": "祝禱",   "col": Color("#facc15"), "kind": "orb"  },
	"core_luck":  { "short": "星運",   "col": Color("#fbbf24"), "kind": "orb"  },

	"sword_1":    { "short": "銳刃",   "col": Color("#f87171"), "kind": "orb"  },
	"sword_2":    { "short": "破甲",   "col": Color("#ef4444"), "kind": "orb"  },
	"sword_2b":   { "short": "疾風",   "col": Color("#fb7185"), "kind": "orb"  },
	"sword_2c":   { "short": "嗜血",   "col": Color("#dc2626"), "kind": "orb"  },
	"sword_3":    { "short": "劍極",   "col": Color("#fda4af"), "kind": "orb"  },
	"sword_ult":  { "short": "連續劍", "col": Color("#ef4444"), "kind": "cap"  },

	"dragon_1":   { "short": "龍血",   "col": Color("#fbbf24"), "kind": "orb"  },
	"dragon_2":   { "short": "龍焰",   "col": Color("#f59e0b"), "kind": "orb"  },
	"dragon_2b":  { "short": "龍鱗",   "col": Color("#fb923c"), "kind": "orb"  },
	"dragon_2c":  { "short": "龍威",   "col": Color("#ea580c"), "kind": "orb"  },
	"dragon_3":   { "short": "霸體",   "col": Color("#fcd34d"), "kind": "orb"  },
	"dragon_ult": { "short": "召喚龍", "col": Color("#f59e0b"), "kind": "cap"  },

	"meteor_1":   { "short": "星輝",   "col": Color("#c084fc"), "kind": "orb"  },
	"meteor_2":   { "short": "天星",   "col": Color("#a855f7"), "kind": "orb"  },
	"meteor_2b":  { "short": "餘燼",   "col": Color("#d946ef"), "kind": "orb"  },
	"meteor_2c":  { "short": "坍縮",   "col": Color("#9333ea"), "kind": "orb"  },
	"meteor_3":   { "short": "超星",   "col": Color("#e879f9"), "kind": "orb"  },
	"meteor_ult": { "short": "流星雨", "col": Color("#a855f7"), "kind": "cap"  }
}

const EDGES := [
	["root", "core_eco"], ["core_eco", "core_luck"],
	["root", "core_spd"], ["core_spd", "core_ult"],
	["root", "core_atk"], ["core_atk", "core_hp"],

	["root", "sword_1"], ["sword_1", "sword_2"], ["sword_1", "sword_2b"],
	["sword_2", "sword_ult"], ["sword_2", "sword_2c"], ["sword_2b", "sword_3"],

	["root", "dragon_1"], ["dragon_1", "dragon_2"], ["dragon_1", "dragon_2b"],
	["dragon_2", "dragon_ult"], ["dragon_2", "dragon_2c"], ["dragon_2b", "dragon_3"],

	["root", "meteor_1"], ["meteor_1", "meteor_2"], ["meteor_1", "meteor_2b"],
	["meteor_2", "meteor_ult"], ["meteor_2", "meteor_2c"], ["meteor_2b", "meteor_3"]
]

var selected_id: String = "root"
var zoom_scale: float = 1.0
var pan_offset: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drag_moved: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _pan_start: Vector2 = Vector2.ZERO

var elapsed: float = 0.0
var bg_stars: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	for i: int in range(85):
		bg_stars.append({
			"x": randf(), "y": randf(),
			"r": randf_range(0.9, 2.5),
			"p": randf_range(0.0, TAU),
			"s": randf_range(1.2, 3.6)
		})

func set_zoom(z: float) -> void:
	zoom_scale = clampf(z, 1.0, 1.65)
	_clamp_pan()
	queue_redraw()

func reset_view() -> void:
	zoom_scale = 1.0
	pan_offset = Vector2.ZERO
	queue_redraw()

func _clamp_pan() -> void:
	var max_p := size * maxf(0.0, (zoom_scale - 1.0) * 0.55)
	pan_offset.x = clampf(pan_offset.x, -max_p.x, max_p.x)
	pan_offset.y = clampf(pan_offset.y, -max_p.y, max_p.y)

func _process(delta: float) -> void:
	if visible:
		elapsed += delta
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_drag_moved = false
			_drag_start = event.position
			_pan_start = pan_offset
		else:
			if _dragging and not _drag_moved:
				_try_select_at(event.position)
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var delta_v: Vector2 = event.position - _drag_start
		if delta_v.length() > 10.0:
			_drag_moved = true
		if _drag_moved and zoom_scale > 1.02:
			pan_offset = _pan_start + delta_v
			_clamp_pan()
			queue_redraw()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_dragging = true
			_drag_moved = false
			_drag_start = event.position
			_pan_start = pan_offset
		else:
			if _dragging and not _drag_moved:
				_try_select_at(event.position)
			_dragging = false
	elif event is InputEventScreenDrag and _dragging:
		var delta_v: Vector2 = event.position - _drag_start
		if delta_v.length() > 10.0:
			_drag_moved = true
		if _drag_moved and zoom_scale > 1.02:
			pan_offset = _pan_start + delta_v
			_clamp_pan()
			queue_redraw()

func _try_select_at(pos: Vector2) -> void:
	var best_id := ""
	var best_dist := 46.0 * zoom_scale
	for nid in NODE_POS.keys():
		var np := _node_screen_pos(str(nid))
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
	var center := size * 0.5
	var base := Vector2(n.x * size.x, n.y * size.y)
	return center + (base - center) * zoom_scale + pan_offset

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return

	# Deep Nioh-2 Cosmic Astrolabe Sky
	draw_rect(Rect2(0.0, 0.0, w, h), Color("#060918"))
	var center := size * 0.5 + pan_offset
	var min_dim := minf(w, h) * zoom_scale

	# Soft Nebulae & Golden Core Sunburst
	draw_circle(center, min_dim * 0.16, Color(1.0, 0.85, 0.35, 0.24))
	draw_circle(center, min_dim * 0.10, Color(1.0, 0.94, 0.65, 0.36))
	draw_circle(_node_screen_pos("sword_ult"), min_dim * 0.16, Color(0.95, 0.22, 0.28, 0.12))
	draw_circle(_node_screen_pos("dragon_ult"), min_dim * 0.16, Color(0.98, 0.62, 0.10, 0.12))
	draw_circle(_node_screen_pos("meteor_ult"), min_dim * 0.16, Color(0.66, 0.28, 0.96, 0.13))

	# Twinkling Distant Starfield
	for st in bg_stars:
		var a := 0.22 + 0.55 * (0.5 + 0.5 * sin(elapsed * float(st["s"]) + float(st["p"])))
		draw_circle(Vector2(float(st["x"]) * w, float(st["y"]) * h), float(st["r"]), Color(0.88, 0.94, 1.0, a))

	# Concentric Astrolabe Rings + Rotating Rune Ticks
	for ring_frac in [0.17, 0.31, 0.44]:
		draw_arc(center, min_dim * ring_frac, 0.0, TAU, 72, Color(0.88, 0.75, 0.42, 0.22), 1.5)
	for t: int in range(36):
		var ang := float(t) * (TAU / 36.0) + elapsed * 0.04
		var p1 := center + Vector2(cos(ang), sin(ang)) * (min_dim * 0.425)
		var p2 := center + Vector2(cos(ang), sin(ang)) * (min_dim * 0.445)
		draw_line(p1, p2, Color(0.95, 0.84, 0.48, 0.25), 1.4)

	var ht: Dictionary = SaveManager.meta.get("hero_talents", {})
	var active_br := SaveManager.get_active_hero_branch()

	# Constellation Beams
	for edge in EDGES:
		var a_id: String = edge[0]
		var b_id: String = edge[1]
		var pa := _node_screen_pos(a_id)
		var pb := _node_screen_pos(b_id)
		var lv_a := int(ht.get(a_id, 0))
		var lv_b := int(ht.get(b_id, 0))
		var col: Color = NODE_META[b_id]["col"]
		if lv_a > 0 and lv_b > 0:
			draw_line(pa, pb, Color(col.r, col.g, col.b, 0.36), 7.0 * zoom_scale)
			draw_line(pa, pb, col.lightened(0.28), 2.8 * zoom_scale)
		elif lv_a > 0:
			draw_line(pa, pb, Color(col.r, col.g, col.b, 0.48), 2.0 * zoom_scale)
		else:
			draw_line(pa, pb, Color(0.40, 0.48, 0.65, 0.30), 1.5 * zoom_scale)

	# Draw All 25 Star Nodes
	var font := ArcadeTheme.get_font()
	for nid_k in NODE_POS.keys():
		var nid := str(nid_k)
		var pos := _node_screen_pos(nid)
		var info: Dictionary = NODE_META[nid]
		var def: Dictionary = GameData.hero_talents.get(nid, {})
		var cur_lv := int(ht.get(nid, 0))
		var max_lv := int(def.get("max_lv", 1))
		var prereq := SaveManager.is_talent_prereq_met(nid)
		var cost := SaveManager.get_talent_cost(nid)
		var can_buy := (cur_lv < max_lv) and prereq and int(SaveManager.meta.get("tokens", 0)) >= cost
		var kind: String = str(info["kind"])
		var is_cap := (kind == "cap")
		var is_active_ult := is_cap and cur_lv >= 1 and str(def.get("branch", "")) == active_br
		var base_col: Color = info["col"]
		var r: float = (26.0 if is_cap else (22.0 if kind == "core" else 14.5)) * zoom_scale

		# Nioh-2 Style Double-Ring Medallion Halo for Capstones
		if is_cap:
			var halo_col := base_col if cur_lv > 0 else Color("#64748b")
			draw_circle(pos, r + 9.0 * zoom_scale, Color(halo_col.r, halo_col.g, halo_col.b, 0.18))
			draw_arc(pos, r + 9.0 * zoom_scale, 0.0, TAU, 36, Color(halo_col.r, halo_col.g, halo_col.b, 0.72), 2.0)
			if is_active_ult:
				var p_r := r + 13.0 * zoom_scale + sin(elapsed * 4.5) * 3.0
				draw_arc(pos, p_r, 0.0, TAU, 36, Color("#fef08a"), 2.8)
		elif cur_lv > 0:
			draw_circle(pos, r + 5.5 * zoom_scale, Color(base_col.r, base_col.g, base_col.b, 0.28))
		elif can_buy:
			var pa_f := 0.35 + 0.45 * (0.5 + 0.5 * sin(elapsed * 5.2))
			draw_arc(pos, r + 5.0 * zoom_scale, 0.0, TAU, 24, Color(1.0, 0.92, 0.45, pa_f), 2.2)

		# Selected Spinning Reticle
		if nid == selected_id:
			var rot := elapsed * 1.6
			draw_arc(pos, r + 7.0 * zoom_scale, rot, rot + PI * 0.75, 18, Color("#ffffff"), 2.8)
			draw_arc(pos, r + 7.0 * zoom_scale, rot + PI, rot + PI * 1.75, 18, Color("#fde047"), 2.8)

		# Orb Core Body
		var fill_c := base_col if cur_lv > 0 else (Color("#1a2744") if prereq else Color("#0c1324"))
		var bd_c := Color("#fffbeb") if cur_lv >= max_lv else (base_col if prereq else Color("#475569"))
		draw_circle(pos, r, fill_c)
		draw_arc(pos, r, 0.0, TAU, 28, bd_c, 2.5 if not is_cap else 3.2)

		# Inner Sparkle
		if cur_lv > 0:
			var sp := r * 0.56
			draw_line(pos - Vector2(sp, 0), pos + Vector2(sp, 0), Color("#ffffff"), 2.0)
			draw_line(pos - Vector2(0, sp), pos + Vector2(0, sp), Color("#ffffff"), 2.0)
			draw_circle(pos, r * 0.28, Color("#fffbeb"))
		elif not prereq:
			draw_circle(pos, 3.5 * zoom_scale, Color("#64748b"))

		# Compact Crisp Label
		var fsz := int(round((13.0 if is_cap else 11.0) * clampf(zoom_scale, 1.0, 1.25)))
		var txt := "%s %d/%d" % [str(info["short"]), cur_lv, max_lv] if (is_cap or zoom_scale >= 1.25 or nid == selected_id) else str(info["short"])
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsz).x
		var tx := clampf(pos.x - tw * 0.5, 4.0, w - tw - 4.0)
		var ty := pos.y + r + float(fsz) + 3.0
		if ty > h - 4.0:
			ty = pos.y - r - 6.0
		draw_string_outline(font, Vector2(tx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 3, Color("#040712"))
		draw_string(font, Vector2(tx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color("#fef08a") if cur_lv > 0 else Color("#cbd5e1"))
