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
var slashes: Array[Dictionary] = []     # { pos, t, dur, col, flip, radius?, thick?, cross? }
var pop_texts: Array[Dictionary] = []   # { pos, text, col, t, dur }
var enemy_hitboxes: Array[Rect2] = []

# Animated Hero Continuous Sword (連續劍) 60fps Dash-and-Multi-Slash Sequence
var sword_combo: Dictionary = {
	"active": false,
	"hits": [],
	"idx": 0,
	"timer": 0.0,
	"phase": "idle",
	"hero_pos": Vector2.ZERO,
	"start_pos": Vector2.ZERO,
	"target_pos": Vector2.ZERO
}
var hero_afterimages: Array[Dictionary] = [] # { pos, alpha, col }
var shockwaves: Array[Dictionary] = []       # { pos, t, dur, col, max_r }
var lightning_bolts: Array[Dictionary] = []  # { pts, t, dur, col }

func setup(p_engine: ATBBattleEngine) -> void:
	engine = p_engine
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not engine.action_fx.is_connected(_on_action_fx):
		engine.action_fx.connect(_on_action_fx)

func _hero_home_pos() -> Vector2:
	var w := maxf(320.0, size.x)
	var h := maxf(200.0, size.y)
	return Vector2(w * 0.095, h * 0.70)

func _resolve_combo_target_pos(hit: Dictionary) -> Vector2:
	var w := maxf(320.0, size.x)
	var h := maxf(200.0, size.y)
	var ti := int(hit.get("target_idx", 0))
	if engine != null and ti >= 0 and ti < engine.enemies.size():
		return _enemy_pos(ti, engine.enemies[ti]) + Vector2(-34.0, 0.0)
	return Vector2(w * 0.68, h * 0.64)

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

	for i: int in range(hero_afterimages.size() - 1, -1, -1):
		var ai: Dictionary = hero_afterimages[i]
		ai["alpha"] = float(ai["alpha"]) - delta * 4.2
		if float(ai["alpha"]) <= 0.0:
			hero_afterimages.remove_at(i)

	for i: int in range(shockwaves.size() - 1, -1, -1):
		var sw: Dictionary = shockwaves[i]
		sw["t"] = float(sw["t"]) + delta
		if float(sw["t"]) >= float(sw["dur"]):
			shockwaves.remove_at(i)

	for i: int in range(lightning_bolts.size() - 1, -1, -1):
		var lb: Dictionary = lightning_bolts[i]
		lb["t"] = float(lb["t"]) + delta
		if float(lb["t"]) >= float(lb["dur"]):
			lightning_bolts.remove_at(i)

	_update_sword_combo(delta)
	queue_redraw()

func _update_sword_combo(delta: float) -> void:
	if not bool(sword_combo.get("active", false)):
		return
	var phase: String = str(sword_combo.get("phase", "idle"))
	var t: float = float(sword_combo.get("timer", 0.0)) + delta
	sword_combo["timer"] = t
	var s_pos: Vector2 = sword_combo["start_pos"]
	var t_pos: Vector2 = sword_combo["target_pos"]

	if phase == "dash":
		var hits: Array = sword_combo["hits"]
		var idx: int = int(sword_combo["idx"])
		if idx >= hits.size():
			sword_combo["phase"] = "return"
			sword_combo["timer"] = 0.0
			sword_combo["start_pos"] = sword_combo["hero_pos"]
			sword_combo["target_pos"] = _hero_home_pos()
			return
		var cur_hit: Dictionary = hits[idx]
		var is_fin: bool = bool(cur_hit.get("finisher", false))
		var step_dur: float = 0.165 if is_fin else 0.105
		var p: float = clampf(t / step_dur, 0.0, 1.0)
		var prev_pos: Vector2 = sword_combo["hero_pos"]
		var cur_pos: Vector2 = s_pos.lerp(t_pos, clampf(p * 1.85, 0.0, 1.0))
		sword_combo["hero_pos"] = cur_pos
		if cur_pos.distance_to(prev_pos) > 8.0 or randf() < 0.45:
			hero_afterimages.append({
				"pos": cur_pos,
				"alpha": 0.85,
				"col": Color("#fde047") if is_fin else Color("#fb7185")
			})
		if t >= step_dur:
			# Execute slash impact!
			var ti: int = int(cur_hit.get("target_idx", 0))
			var dmg: int = int(cur_hit.get("dmg", 0))
			var impact_pos: Vector2 = t_pos + Vector2(32.0, -34.0)
			hit_timers["e_%d" % ti] = 1.0
			AudioManager.play_sfx("hero_ult" if is_fin else "attack")
			slashes.append({
				"pos": impact_pos,
				"t": 0.0,
				"dur": 0.34 if is_fin else 0.24,
				"col": Color("#fde047") if is_fin else (Color("#f87171") if idx % 2 == 0 else Color("#fbbf24")),
				"flip": (idx % 2 == 1),
				"radius": 52.0 if is_fin else 36.0,
				"thick": 9.5 if is_fin else 6.5,
				"cross": is_fin
			})
			var txt := ("💥 終結一閃 -%d" % dmg) if is_fin else ("⚔️ %d連斬 -%d" % [idx + 1, dmg])
			pop_texts.append({
				"pos": impact_pos + Vector2(randf_range(-14.0, 14.0), -28.0 - float(idx % 3) * 14.0),
				"text": txt,
				"col": Color("#fde047") if is_fin else Color("#fca5a5"),
				"t": 0.0,
				"dur": 0.92 if is_fin else 0.70
			})
			if is_fin:
				shockwaves.append({ "pos": impact_pos, "t": 0.0, "dur": 0.38, "col": Color("#fde047"), "max_r": 95.0 })
				shockwaves.append({ "pos": impact_pos, "t": 0.0, "dur": 0.30, "col": Color("#ef4444"), "max_r": 64.0 })
			else:
				shockwaves.append({ "pos": impact_pos, "t": 0.0, "dur": 0.20, "col": Color("#fca5a5"), "max_r": 42.0 })

			var next_idx := idx + 1
			sword_combo["idx"] = next_idx
			sword_combo["timer"] = 0.0
			sword_combo["start_pos"] = cur_pos
			if next_idx < hits.size():
				var next_t := _resolve_combo_target_pos(hits[next_idx])
				# Alternate dashing left/right around enemy for anime sword-dance feel
				var side_off := Vector2(36.0 if next_idx % 2 == 1 else -36.0, randf_range(-14.0, 10.0))
				sword_combo["target_pos"] = next_t + Vector2(34.0, 0.0) + side_off
			else:
				sword_combo["phase"] = "return"
				sword_combo["target_pos"] = _hero_home_pos()
	elif phase == "return":
		var ret_dur: float = 0.22
		var p: float = clampf(t / ret_dur, 0.0, 1.0)
		var cur_pos: Vector2 = s_pos.lerp(t_pos, 1.0 - pow(1.0 - p, 2.0))
		sword_combo["hero_pos"] = cur_pos
		if randf() < 0.5:
			hero_afterimages.append({ "pos": cur_pos, "alpha": 0.65, "col": Color("#38bdf8") })
		if p >= 1.0:
			sword_combo["active"] = false
			sword_combo["phase"] = "idle"
			sword_combo["hero_pos"] = _hero_home_pos()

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
		"hero_sword_combo":
			var hits: Array = fx.get("hits", [])
			if not hits.is_empty():
				var home := _hero_home_pos()
				sword_combo["active"] = true
				sword_combo["hits"] = hits.duplicate(true)
				sword_combo["idx"] = 0
				sword_combo["timer"] = 0.0
				sword_combo["phase"] = "dash"
				sword_combo["hero_pos"] = home
				sword_combo["start_pos"] = home
				sword_combo["target_pos"] = _resolve_combo_target_pos(hits[0])
				shockwaves.append({ "pos": home + Vector2(0, -32), "t": 0.0, "dur": 0.28, "col": Color("#fde047"), "max_r": 58.0 })
				queue_redraw()
		"thor_lightning":
			var targets: Array = fx.get("targets", [])
			var tdmg: int = int(fx.get("dmg", 0))
			var tmult: int = int(fx.get("mult", 1))
			for ti_v in targets:
				var ti: int = int(ti_v)
				var base_p: Vector2 = _enemy_pos(ti, engine.enemies[ti]) if (ti >= 0 and ti < engine.enemies.size()) else Vector2(size.x * 0.72, size.y * 0.65)
				var hit_p: Vector2 = base_p + Vector2(0.0, -34.0)
				hit_timers["e_%d" % ti] = 1.0
				var pts := PackedVector2Array()
				var top_p := Vector2(hit_p.x + randf_range(-34.0, 34.0), -10.0)
				for seg: int in range(7):
					var f := float(seg) / 6.0
					var p := top_p.lerp(hit_p, f)
					if seg > 0 and seg < 6:
						p.x += randf_range(-24.0, 24.0)
					pts.append(p)
				lightning_bolts.append({ "pts": pts, "t": 0.0, "dur": 0.55, "col": Color("#38bdf8") })
				shockwaves.append({ "pos": hit_p, "t": 0.0, "dur": 0.42, "col": Color("#38bdf8"), "max_r": 86.0 })
				shockwaves.append({ "pos": hit_p, "t": 0.0, "dur": 0.32, "col": Color("#fde047"), "max_r": 56.0 })
				pop_texts.append({
					"pos": hit_p + Vector2(0.0, -38.0),
					"text": "⚡雷神 %dx -%d" % [tmult, tdmg],
					"col": Color("#67e8f9"),
					"t": 0.0,
					"dur": 1.05
				})
			queue_redraw()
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

	# 1. Hero Lord Chibi Sprite (either guarding castle ramparts OR dashing in Continuous Sword combo!)
	var hero_tex := ArcadeTheme.get_sprite("hero_lord")
	var combo_active := bool(sword_combo.get("active", false))
	if hero_tex != null:
		# Draw golden/crimson dash afterimages first
		for ai in hero_afterimages:
			var ap: Vector2 = ai["pos"]
			var aa: float = clampf(float(ai["alpha"]), 0.0, 1.0)
			var ac: Color = ai["col"]
			var ahsz := 76.0
			draw_texture_rect(hero_tex, Rect2(ap.x - ahsz * 0.5, ap.y - ahsz, ahsz, ahsz), false, Color(ac.r, ac.g, ac.b, aa * 0.65))

		var hero_base: Vector2
		var bob := 0.0
		var hsz := 72.0
		if combo_active:
			hero_base = sword_combo["hero_pos"]
			hsz = 82.0
			draw_circle(hero_base + Vector2(0, -36), 34.0, Color(1.0, 0.82, 0.25, 0.22))
			draw_arc(hero_base + Vector2(0, -36), 36.0, 0.0, TAU, 24, Color("#fde047", 0.85), 2.5)
		else:
			var h_lt := float(lunge_timers.get("hero", 0.0))
			var h_lunge := sin(h_lt * PI) * 26.0
			hero_base = _hero_home_pos() + Vector2(h_lunge, 0.0)
			bob = sin(elapsed * 4.2) * 2.5
		_draw_shadow(hero_base, 25.0)
		var h_mod := Color(1.35, 1.25, 0.95, 1.0) if combo_active else Color.WHITE
		draw_texture_rect(hero_tex, Rect2(hero_base.x - hsz * 0.5, hero_base.y - hsz + bob, hsz, hsz), false, h_mod)
		var hfont := ArcadeTheme.get_font()
		var hbw := 48.0
		var hbx := hero_base.x - hbw * 0.5
		var hby := hero_base.y - hsz - 8.0 + bob * 0.4
		draw_string(hfont, Vector2(hbx, hby - 4.0), "⚔️連斬中!" if combo_active else "👑主人", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fde047"))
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

	# 5. Draw Expanding Shockwave Rings, Thor Lightning Bolts & Slash Arcs
	for sw in shockwaves:
		var sp := clampf(float(sw["t"]) / float(sw["dur"]), 0.0, 1.0)
		var sc: Vector2 = sw["pos"]
		var scol: Color = sw["col"]
		var sa := (1.0 - sp) * 0.9
		var rad := lerpf(12.0, float(sw.get("max_r", 60.0)), 1.0 - pow(1.0 - sp, 2.0))
		draw_arc(sc, rad, 0.0, TAU, 32, Color(scol.r, scol.g, scol.b, sa), 4.5 * sa + 1.0)

	for lb in lightning_bolts:
		var lp := clampf(float(lb["t"]) / float(lb["dur"]), 0.0, 1.0)
		var la := 1.0 - lp
		var pts: PackedVector2Array = lb["pts"]
		var lcol: Color = lb["col"]
		if pts.size() >= 2:
			draw_polyline(pts, Color(lcol.r, lcol.g, lcol.b, la * 0.55), 16.0 * la + 4.0)
			draw_polyline(pts, Color(0.95, 0.99, 1.0, la), 5.5 * la + 1.5)
			draw_circle(pts[pts.size() - 1], 24.0 * la + 6.0, Color(0.55, 0.95, 1.0, la * 0.65))

	for sl in slashes:
		var p := clampf(float(sl["t"]) / float(sl["dur"]), 0.0, 1.0)
		var c: Vector2 = sl["pos"]
		var col: Color = sl["col"]
		var a := 1.0 - p
		var base_r: float = float(sl.get("radius", 22.0))
		var base_th: float = float(sl.get("thick", 5.0))
		var ang0 := -1.15 if not bool(sl["flip"]) else (PI - 1.15)
		var ang1 := 1.15 if not bool(sl["flip"]) else (PI + 1.15)
		draw_arc(c, base_r + p * 18.0, ang0, ang1, 18, Color(col.r, col.g, col.b, a), base_th * a + 2.0)
		draw_arc(c, base_r * 0.88 + p * 14.0, ang0 * 0.85, ang1 * 0.85, 16, Color(1.0, 0.98, 0.9, a * 0.85), maxf(1.5, base_th * 0.4 * a))
		if bool(sl.get("cross", false)):
			var span := (base_r + 18.0) * (0.65 + p * 0.45)
			var x_col := Color(col.r, col.g, col.b, a)
			var core_col := Color(1.0, 0.99, 0.92, a)
			draw_line(c + Vector2(-span, -span * 0.72), c + Vector2(span, span * 0.72), x_col, 9.0 * a + 2.0)
			draw_line(c + Vector2(-span, -span * 0.72), c + Vector2(span, span * 0.72), core_col, 3.5 * a + 1.0)
			draw_line(c + Vector2(span, -span * 0.72), c + Vector2(-span, span * 0.72), x_col, 9.0 * a + 2.0)
			draw_line(c + Vector2(span, -span * 0.72), c + Vector2(-span, span * 0.72), core_col, 3.5 * a + 1.0)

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
