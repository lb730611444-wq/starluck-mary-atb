class_name BattleStage2D
extends Control
## Slotbound-Style Animated 2D Pixel-Sprite Battlefield Stage
## Renders transparent chibi pixel-art characters directly on the castle-bridge battlefield:
## - Ground shadows, idle breathing bob, summon rings, melee lunges + slash arcs,
##   flying arrows/fireballs/poison/ice projectiles, white hit-flash + knockback,
##   floating damage numbers, and crisp mini HP/ATB/Ult bars (zero clunky card boxes!).

signal enemy_clicked(enemy_idx: int)

var engine: ATBBattleEngine
var elapsed: float = 0.0

# Animation states keyed by "a_<uid>" or "e_<idx>"
var lunge_timers: Dictionary = {}   # key -> float (0..1)
var hit_timers: Dictionary = {}     # key -> float (0..1)
var summon_timers: Dictionary = {}  # key -> float (0..1)

# Active ephemeral VFX drawn right on the battlefield canvas
var projectiles: Array[Dictionary] = [] # { from, to, t, dur, col, kind }
var slashes: Array[Dictionary] = []     # { pos, t, dur, col, flip }
var pop_texts: Array[Dictionary] = []   # { pos, text, col, t, dur }
var enemy_hitboxes: Array[Rect2] = []

func setup(p_engine: ATBBattleEngine) -> void:
	engine = p_engine
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not engine.action_fx.is_connected(_on_action_fx):
		engine.action_fx.connect(_on_action_fx)

func _gui_input(event: InputEvent) -> void:
	if engine == null:
		return
	var click_pos := Vector2(-1, -1)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		click_pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		click_pos = event.position
	if click_pos.x < 0.0:
		return
	for i: int in range(enemy_hitboxes.size()):
		if enemy_hitboxes[i].has_point(click_pos) and i < engine.enemies.size() and int(engine.enemies[i]["hp"]) > 0:
			engine.target_idx = i
			AudioManager.play_sfx("tick")
			emit_signal("enemy_clicked", i)
			queue_redraw()
			return

func _process(delta: float) -> void:
	if engine == null or not is_visible_in_tree():
		return
	elapsed += delta
	var dt := delta * (engine.speed_mult if not engine.paused else 0.0)

	for dict in [lunge_timers, hit_timers, summon_timers]:
		for k in dict.keys().duplicate():
			dict[k] = float(dict[k]) - delta * 3.4
			if float(dict[k]) <= 0.0:
				dict.erase(k)

	for i: int in range(projectiles.size() - 1, -1, -1):
		var pr: Dictionary = projectiles[i]
		pr["t"] = float(pr["t"]) + maxf(delta, dt)
		if float(pr["t"]) >= float(pr["dur"]):
			projectiles.remove_at(i)

	for i: int in range(slashes.size() - 1, -1, -1):
		var sl: Dictionary = slashes[i]
		sl["t"] = float(sl["t"]) + delta
		if float(sl["t"]) >= float(sl["dur"]):
			slashes.remove_at(i)

	for i: int in range(pop_texts.size() - 1, -1, -1):
		var pt: Dictionary = pop_texts[i]
		pt["t"] = float(pt["t"]) + delta
		if float(pt["t"]) >= float(pt["dur"]):
			pop_texts.remove_at(i)

	queue_redraw()

func _ally_pos(idx: int, u: Dictionary) -> Vector2:
	var w := maxf(320.0, size.x)
	var h := maxf(200.0, size.y)
	var is_front: bool = (str(u["cat"]) == "front")
	# Separate front-row vs back-row cleanly on the left/center bridge
	var same_row_idx := 0
	var same_row_total := 0
	for j: int in range(engine.army.size()):
		if (str(engine.army[j]["cat"]) == "front") == is_front:
			if j < idx:
				same_row_idx += 1
			same_row_total += 1
	var col_x := w * (0.41 if is_front else 0.24)
	var stagger := -16.0 if (same_row_idx % 2 == 1) else 0.0
	var t := (float(same_row_idx) + 0.5) / float(maxi(1, same_row_total))
	var row_y := lerpf(h * 0.42, h * 0.86, t)
	return Vector2(col_x + stagger, row_y)

func _enemy_pos(ei: int, en: Dictionary) -> Vector2:
	var w := maxf(320.0, size.x)
	var h := maxf(200.0, size.y)
	var dist := clampi(int(en.get("dist", 2)), 0, 3)
	# Enemies physically march closer toward our army as dist drops 3 -> 0
	var dist_xs: Array[float] = [0.56, 0.65, 0.76, 0.85]
	var dist_x: float = dist_xs[dist]
	var cnt := maxi(1, engine.enemies.size())
	var t := (float(ei) + 0.5) / float(cnt)
	var row_y := lerpf(h * 0.44, h * 0.84, t)
	return Vector2(w * dist_x, row_y)

func _find_ally_pos_by_uid(uid: int) -> Vector2:
	for i: int in range(engine.army.size()):
		if int(engine.army[i]["uid"]) == uid:
			return _ally_pos(i, engine.army[i])
	return Vector2(size.x * 0.30, size.y * 0.64)

func _on_action_fx(fx: Dictionary) -> void:
	if engine == null:
		return
	var kind: String = str(fx.get("type", ""))
	match kind:
		"summon":
			var key := "a_%d" % int(fx.get("uid", 0))
			summon_timers[key] = 1.0
		"hero_attack":
			lunge_timers["hero"] = 1.0
			var br: String = str(fx.get("branch", "base"))
			var ti := int(fx.get("target_idx", 0))
			var from_p := Vector2(maxf(320.0, size.x) * 0.12, maxf(200.0, size.y) * 0.63)
			var to_p := (_enemy_pos(ti, engine.enemies[ti]) if ti >= 0 and ti < engine.enemies.size() else Vector2(size.x * 0.75, size.y * 0.62)) + Vector2(0, -28)
			var hcol := Color("#f97316") if br == "dragon" else (Color("#c084fc") if br == "meteor" else Color("#fde047"))
			var hkind := "fireball" if br in ["dragon", "meteor"] else "sword_wave"
			projectiles.append({ "from": from_p, "to": to_p, "t": 0.0, "dur": 0.25, "col": hcol, "kind": hkind })
			if br == "meteor":
				for oi: int in range(engine.enemies.size()):
					if oi != ti and int(engine.enemies[oi]["hp"]) > 0:
						projectiles.append({ "from": from_p, "to": _enemy_pos(oi, engine.enemies[oi]) + Vector2(0, -28), "t": 0.0, "dur": 0.27, "col": hcol, "kind": "fireball" })
						break
		"ally_attack":
			var uid := int(fx.get("uid", 0))
			var unit_id := str(fx.get("unit_id", ""))
			var ti := int(fx.get("target_idx", 0))
			var from_p := _find_ally_pos_by_uid(uid) + Vector2(18, -28)
			var to_p := (_enemy_pos(ti, engine.enemies[ti]) if ti >= 0 and ti < engine.enemies.size() else Vector2(size.x * 0.75, size.y * 0.62)) + Vector2(0, -28)
			lunge_timers["a_%d" % uid] = 1.0
			if unit_id in ["archer", "venom_ranger", "pyro_mage", "dragon_rider", "elder_dragon"]:
				var pcol := Color("#f97316") if unit_id in ["pyro_mage", "dragon_rider", "elder_dragon"] else (Color("#4ade80") if unit_id == "venom_ranger" else Color("#fde68a"))
				var pkind := "fireball" if unit_id in ["pyro_mage", "dragon_rider", "elder_dragon"] else "arrow"
				projectiles.append({ "from": from_p, "to": to_p, "t": 0.0, "dur": 0.24, "col": pcol, "kind": pkind })
			else:
				slashes.append({ "pos": to_p, "t": 0.0, "dur": 0.22, "col": Color("#fef08a") if bool(fx.get("ult", false)) else Color("#e0f2fe"), "flip": false })
		"ally_heal":
			var uid := int(fx.get("uid", 0))
			var p := _find_ally_pos_by_uid(uid)
			pop_texts.append({ "pos": p + Vector2(0, -56), "text": "+💚", "col": Color("#4ade80"), "t": 0.0, "dur": 0.7 })
		"enemy_attack":
			var ei := int(fx.get("enemy_idx", 0))
			var def_id := str(fx.get("def_id", ""))
			lunge_timers["e_%d" % ei] = 1.0
			var from_p := (_enemy_pos(ei, engine.enemies[ei]) if ei >= 0 and ei < engine.enemies.size() else Vector2(size.x * 0.75, size.y * 0.62)) + Vector2(-18, -28)
			var to_p := Vector2(size.x * 0.10, size.y * 0.62) if bool(fx.get("castle", false)) else (_find_ally_pos_by_uid(int(fx.get("target_uid", 0))) + Vector2(0, -28))
			if def_id == "frost_lich":
				projectiles.append({ "from": from_p, "to": to_p, "t": 0.0, "dur": 0.26, "col": Color("#38bdf8"), "kind": "fireball" })
			else:
				slashes.append({ "pos": to_p, "t": 0.0, "dur": 0.22, "col": Color("#fb7185"), "flip": true })
		"enemy_hit":
			var ei := int(fx.get("enemy_idx", 0))
			hit_timers["e_%d" % ei] = 1.0
			if ei >= 0 and ei < engine.enemies.size():
				var p := _enemy_pos(ei, engine.enemies[ei])
				var dmg := int(fx.get("dmg", 0))
				var prc := bool(fx.get("pierce", false))
				pop_texts.append({ "pos": p + Vector2(randf_range(-16, 16), -66), "text": ("⚡-%d" if prc else "-%d") % dmg, "col": Color("#fde047") if prc else Color("#ff5c5c"), "t": 0.0, "dur": 0.72 })
		"ally_hit":
			var uid := int(fx.get("uid", 0))
			hit_timers["a_%d" % uid] = 1.0
			var p := _find_ally_pos_by_uid(uid)
			pop_texts.append({ "pos": p + Vector2(randf_range(-12, 12), -58), "text": "-%d" % int(fx.get("dmg", 0)), "col": Color("#fda4af"), "t": 0.0, "dur": 0.68 })

func _draw() -> void:
	if engine == null:
		return
	var w := size.x
	var h := size.y
	if w <= 10.0 or h <= 10.0:
		return

	# 1. Hero Lord Chibi Sprite standing guard on the left castle ramparts + Live Normal Attack ATB
	var hero_tex := ArcadeTheme.get_sprite("hero_lord")
	if hero_tex != null:
		var h_lt := float(lunge_timers.get("hero", 0.0))
		var h_lunge := sin(h_lt * PI) * 26.0
		var hero_base := Vector2(w * 0.095 + h_lunge, h * 0.70)
		var bob := sin(elapsed * 4.2) * 2.5
		_draw_shadow(hero_base, 25.0)
		var hsz := 72.0
		draw_texture_rect(hero_tex, Rect2(hero_base.x - hsz * 0.5, hero_base.y - hsz + bob, hsz, hsz), false)
		var hfont := ArcadeTheme.get_font()
		var hbw := 48.0
		var hbx := hero_base.x - hbw * 0.5
		var hby := hero_base.y - hsz - 8.0 + bob * 0.4
		draw_string(hfont, Vector2(hbx, hby - 4.0), "👑主人", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fde047"))
		_draw_mini_bar(hbx, hby, hbw, 4.5, float(engine.hero_atb) / 100.0, Color("#facc15"))

	# 2. Draw Ally Pixel Sprites (sorted by Y for clean 2.5D depth)
	var ally_draw_list: Array = []
	for i: int in range(engine.army.size()):
		var u: Dictionary = engine.army[i]
		ally_draw_list.append({ "idx": i, "u": u, "pos": _ally_pos(i, u) })
	ally_draw_list.sort_custom(func(a, b): return a["pos"].y < b["pos"].y)

	for item in ally_draw_list:
		var u: Dictionary = item["u"]
		var base: Vector2 = item["pos"]
		var key := "a_%d" % int(u["uid"])
		var lt := float(lunge_timers.get(key, 0.0))
		var ht := float(hit_timers.get(key, 0.0))
		var st := float(summon_timers.get(key, 0.0))

		var lunge_x := sin(lt * PI) * 28.0
		var knock_x := -sin(ht * PI) * 10.0
		var bob := absf(sin(elapsed * 5.2 + float(int(u["uid"])) * 1.3)) * -4.0
		var is_dragon := (str(u["unit_id"]) in ["elder_dragon", "dragon_rider"])
		var sp_sz := (86.0 if is_dragon else (70.0 if int(u["star"]) >= 2 else 62.0))
		var pop_s := 1.0 + sin(st * PI) * 0.35

		var draw_pos := base + Vector2(lunge_x + knock_x, 0.0)
		_draw_shadow(draw_pos, sp_sz * 0.34)
		if st > 0.0:
			draw_arc(draw_pos, 26.0 * (1.2 - st * 0.4), 0.0, TAU, 24, Color(1.0, 0.88, 0.3, st), 2.5)

		var tex := ArcadeTheme.get_sprite(str(u["unit_id"]))
		if tex != null:
			var rw := sp_sz * pop_s
			var rh := sp_sz * pop_s
			var mod := Color(2.2, 2.2, 2.2, 1.0) if ht > 0.45 else Color.WHITE
			draw_texture_rect(tex, Rect2(draw_pos.x - rw * 0.5, draw_pos.y - rh + bob, rw, rh), false, mod)

		# Sleek Mini Floating Bars (HP + ATB + Ult) above sprite head
		var bw := 46.0
		var bx := draw_pos.x - bw * 0.5
		var by := draw_pos.y - sp_sz - 12.0 + bob * 0.4
		_draw_mini_bar(bx, by, bw, 5.0, float(u["hp"]) / float(maxi(1, int(u["max_hp"]))), Color("#22c55e"))
		_draw_mini_bar(bx, by + 6.0, bw, 3.0, float(u["atb"]) / 100.0, Color("#38bdf8"))
		if bool(u["has_ult"]):
			_draw_mini_bar(bx, by + 10.0, bw, 3.0, float(u["ult"]) / 100.0, Color("#facc15"))
		if int(u["shield"]) > 0:
			draw_arc(draw_pos + Vector2(0, -sp_sz * 0.45), sp_sz * 0.44, 0.0, TAU, 24, Color("#7dd3fc", 0.75), 2.0)

	# 3. Draw Enemy Pixel Sprites + Click Hitboxes
	enemy_hitboxes.clear()
	for ei: int in range(engine.enemies.size()):
		var en: Dictionary = engine.enemies[ei]
		var base := _enemy_pos(ei, en)
		var is_boss := (str(en["def_id"]) == "boss_citadel" or bool(en.get("has_rage", false)))
		var sp_sz := 94.0 if is_boss else 70.0
		enemy_hitboxes.append(Rect2(base.x - sp_sz * 0.55, base.y - sp_sz * 1.1, sp_sz * 1.1, sp_sz * 1.2))
		if int(en["hp"]) <= 0:
			continue

		var key := "e_%d" % ei
		var lt := float(lunge_timers.get(key, 0.0))
		var ht := float(hit_timers.get(key, 0.0))
		var lunge_x := -sin(lt * PI) * 28.0
		var knock_x := sin(ht * PI) * 11.0
		var bob := absf(sin(elapsed * 4.5 + float(ei) * 1.7)) * -3.5
		var draw_pos := base + Vector2(lunge_x + knock_x, 0.0)

		_draw_shadow(draw_pos, sp_sz * 0.36)
		# Pulsing golden target lock ring under focused enemy
		if ei == engine.target_idx:
			var pulse := 1.0 + sin(elapsed * 8.0) * 0.1
			draw_arc(draw_pos, sp_sz * 0.38 * pulse, 0.0, TAU, 28, Color("#fde047", 0.92), 3.0)

		var tex := ArcadeTheme.get_sprite(str(en["def_id"]))
		if tex != null:
			var mod := Color(2.3, 2.3, 2.3, 1.0) if ht > 0.45 else (Color(0.65, 0.92, 1.2, 1.0) if engine.enemy_freeze_timer > 0.0 else Color.WHITE)
			draw_texture_rect(tex, Rect2(draw_pos.x - sp_sz * 0.5, draw_pos.y - sp_sz + bob, sp_sz, sp_sz), false, mod)

		if int(en["shield"]) > 0:
			draw_arc(draw_pos + Vector2(0, -sp_sz * 0.45), sp_sz * 0.46, 0.0, TAU, 24, Color("#93c5fd", 0.8), 2.5)

		# Enemy Floating Name + HP / ATB / Rage mini bars
		var bw := 66.0 if is_boss else 54.0
		var bx := draw_pos.x - bw * 0.5
		var by := draw_pos.y - sp_sz - 16.0 + bob * 0.4
		var font := ArcadeTheme.get_font()
		var status := ""
		if int(en["poison"]) > 0:
			status += " ☠%d" % int(en["poison"])
		if int(en["shield"]) > 0:
			status += " 🛡%d" % int(en["shield"])
		var label_txt := "%s%s" % [str(en["name"]), status]
		draw_string(font, Vector2(bx - 12.0, by - 4.0), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fef08a") if ei == engine.target_idx else Color("#fecdd3"))
		_draw_mini_bar(bx, by, bw, 6.0, float(en["hp"]) / float(maxi(1, int(en["max_hp"]))), Color("#ef4444"))
		_draw_mini_bar(bx, by + 7.0, bw, 3.5, float(en["atb"]) / 100.0, Color("#38bdf8") if engine.enemy_freeze_timer > 0.0 else Color("#f59e0b"))
		if bool(en.get("has_rage", false)):
			_draw_mini_bar(bx, by + 11.5, bw, 3.5, float(en.get("rage", 0.0)) / 100.0, Color("#d946ef"))

	# 4. Draw Flying Projectiles (Arrows, Fireballs, Poison Bolts, Frost Shards)
	for pr in projectiles:
		var p := clampf(float(pr["t"]) / float(pr["dur"]), 0.0, 1.0)
		var f_pos: Vector2 = pr["from"]
		var t_pos: Vector2 = pr["to"]
		var cur := f_pos.lerp(t_pos, p)
		cur.y -= sin(p * PI) * 24.0
		var col: Color = pr["col"]
		var pkind: String = str(pr["kind"])
		if pkind == "sword_wave":
			draw_arc(cur, 18.0, -1.05, 1.05, 14, Color(col.r, col.g, col.b, 0.95), 6.0)
			draw_arc(cur + Vector2(3.0, 0.0), 15.0, -0.9, 0.9, 12, Color("#fffbeb"), 2.5)
		elif pkind == "fireball":
			draw_circle(cur, 9.0, Color(col.r, col.g, col.b, 0.45))
			draw_circle(cur, 5.5, col)
			draw_circle(cur, 2.8, Color("#fffbeb"))
		else:
			var dir := (t_pos - f_pos).normalized()
			draw_line(cur - dir * 14.0, cur + dir * 6.0, col, 3.0)
			draw_circle(cur + dir * 6.0, 3.0, Color("#ffffff"))

	# 5. Draw Melee Slash Arcs
	for sl in slashes:
		var p := clampf(float(sl["t"]) / float(sl["dur"]), 0.0, 1.0)
		var c: Vector2 = sl["pos"]
		var col: Color = sl["col"]
		var a := 1.0 - p
		var ang0 := -1.1 if not bool(sl["flip"]) else (PI - 1.1)
		var ang1 := 1.1 if not bool(sl["flip"]) else (PI + 1.1)
		draw_arc(c, 22.0 + p * 14.0, ang0, ang1, 16, Color(col.r, col.g, col.b, a), 5.0 * a + 1.5)

	# 6. Draw Crisp Floating Damage Numbers directly over sprites
	var dfont := ArcadeTheme.get_font()
	for pt in pop_texts:
		var p := clampf(float(pt["t"]) / float(pt["dur"]), 0.0, 1.0)
		var pos: Vector2 = pt["pos"] + Vector2(0.0, -p * 34.0)
		var col: Color = pt["col"]
		var alpha := 1.0 - maxf(0.0, (p - 0.55) / 0.45)
		draw_string(dfont, pos + Vector2(2, 2), str(pt["text"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 19, Color(0, 0, 0, alpha))
		draw_string(dfont, pos, str(pt["text"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 19, Color(col.r, col.g, col.b, alpha))

func _draw_shadow(pos: Vector2, rx: float) -> void:
	var pts := PackedVector2Array()
	var ry := rx * 0.34
	for k: int in range(16):
		var ang := float(k) * TAU / 16.0
		pts.append(pos + Vector2(cos(ang) * rx, sin(ang) * ry))
	draw_colored_polygon(pts, Color(0.0, 0.0, 0.0, 0.42))

func _draw_mini_bar(x: float, y: float, w: float, h: float, ratio: float, col: Color) -> void:
	var r := clampf(ratio, 0.0, 1.0)
	draw_rect(Rect2(x - 1.0, y - 1.0, w + 2.0, h + 2.0), Color(0.02, 0.04, 0.08, 0.85))
	if r > 0.0:
		draw_rect(Rect2(x, y, w * r, h), col)
