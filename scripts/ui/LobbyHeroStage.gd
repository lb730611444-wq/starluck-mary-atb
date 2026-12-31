class_name LobbyHeroStage
extends Control
## Interactive Animated 2D Stage for Lobby Home ("campfire") & Equipment Pedestal ("pedestal")
## Renders breathing Hero sprite, flickering campfire + embers, goblin merchant, or mythic wings halo.

var stage_mode: String = "campfire" # "campfire" | "pedestal"
var has_mythic_evo: bool = false
var active_branch: String = "base"
var elapsed: float = 0.0
var embers: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i: int in range(16):
		embers.append({
			"x": randf_range(-24.0, 24.0),
			"y": randf_range(0.0, 110.0),
			"spd": randf_range(22.0, 48.0),
			"sz": randf_range(2.0, 4.5),
			"phase": randf_range(0.0, TAU)
		})

func configure(p_mode: String, p_mythic: bool, p_branch: String) -> void:
	stage_mode = p_mode
	has_mythic_evo = p_mythic
	active_branch = p_branch
	queue_redraw()

func _process(delta: float) -> void:
	if not visible:
		return
	elapsed += delta
	if stage_mode == "campfire":
		for e in embers:
			e["y"] = float(e["y"]) + float(e["spd"]) * delta
			if float(e["y"]) > 115.0:
				e["y"] = 0.0
				e["x"] = randf_range(-22.0, 22.0)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	if stage_mode == "campfire":
		_draw_campfire_scene(w, h)
	else:
		_draw_pedestal_scene(w, h)

func _draw_campfire_scene(w: float, h: float) -> void:
	var cx := w * 0.5
	var ground_y := h * 0.78
	var flicker := 1.0 + sin(elapsed * 9.5) * 0.06 + cos(elapsed * 15.0) * 0.03

	# Warm Campfire Ground Light Glow
	draw_set_transform(Vector2(cx, ground_y), 0.0, Vector2(1.0, 0.36))
	draw_circle(Vector2.ZERO, 145.0 * flicker, Color(1.0, 0.52, 0.12, 0.14))
	draw_circle(Vector2.ZERO, 92.0 * flicker, Color(1.0, 0.68, 0.18, 0.24))
	draw_circle(Vector2.ZERO, 48.0 * flicker, Color(1.0, 0.85, 0.35, 0.34))
	draw_set_transform(Vector2.ZERO)

	# Hero Commander on Left of Campfire
	var hx := cx - minf(115.0, w * 0.22)
	var hy := ground_y - 2.0
	var bob := sin(elapsed * 2.8) * 3.5
	_draw_ground_shadow(Vector2(hx, hy + 4.0), 44.0)

	if active_branch != "base" or has_mythic_evo:
		var wings := ArcadeTheme.get_icon("wings_emblem")
		if wings != null:
			var wf := 1.0 + sin(elapsed * 3.4) * 0.05
			var ww := 112.0 * wf
			var wh := 78.0 * wf
			draw_texture_rect(wings, Rect2(hx - ww * 0.5, hy - 118.0 + bob, ww, wh), false, Color(1.0, 0.96, 0.82, 0.92))

	var hero_tex := ArcadeTheme.get_sprite("hero_lord")
	if hero_tex != null:
		var sz := 118.0
		var sy := 1.0 + sin(elapsed * 2.8) * 0.025
		draw_texture_rect(hero_tex, Rect2(hx - sz * 0.5, hy - sz * sy + bob, sz, sz * sy), false)

	# Animated Flickering Campfire in Center
	var fire_tex := ArcadeTheme.get_icon("campfire")
	if fire_tex != null:
		var fsz := 84.0 * flicker
		draw_texture_rect(fire_tex, Rect2(cx - fsz * 0.5, ground_y - fsz + 14.0, fsz, fsz), false)

	# Rising Glowing Ember Sparks
	for e in embers:
		var ey := ground_y - 24.0 - float(e["y"])
		var ex := cx + float(e["x"]) + sin(elapsed * 3.5 + float(e["phase"])) * 9.0
		var alpha := clampf(1.0 - float(e["y"]) / 115.0, 0.0, 1.0)
		var col := Color(1.0, 0.82, 0.25, alpha * 0.9) if int(float(e["phase"]) * 10.0) % 2 == 0 else Color(1.0, 0.42, 0.12, alpha * 0.85)
		draw_circle(Vector2(ex, ey), float(e["sz"]), col)

	# Friendly Goblin Merchant on Right of Campfire (facing left toward fire)
	var gx := cx + minf(118.0, w * 0.22)
	var gy := ground_y + 4.0
	var gbob := sin(elapsed * 3.2 + 1.1) * 2.5
	_draw_ground_shadow(Vector2(gx, gy + 4.0), 38.0)
	var gob_tex := ArcadeTheme.get_sprite("gold_taxman")
	if gob_tex != null:
		var gsz := 96.0
		draw_set_transform(Vector2(gx, gy + gbob), 0.0, Vector2(-1.0, 1.0))
		draw_texture_rect(gob_tex, Rect2(-gsz * 0.5, -gsz, gsz, gsz), false)
		draw_set_transform(Vector2.ZERO)

func _draw_pedestal_scene(w: float, h: float) -> void:
	var cx := w * 0.5
	var base_y := h * 0.78
	var bob := sin(elapsed * 2.6) * 4.0

	# Pedestal Shadow
	_draw_ground_shadow(Vector2(cx, base_y + 4.0), 62.0)

	# Golden Mythic Aura Ring if wearing T5 Evo equipment
	if has_mythic_evo:
		var pulse := 1.0 + sin(elapsed * 3.8) * 0.07
		draw_arc(Vector2(cx, base_y - 76.0), 74.0 * pulse, 0.0, TAU, 36, Color(1.0, 0.84, 0.25, 0.55), 3.0)
		draw_circle(Vector2(cx, base_y - 76.0), 64.0 * pulse, Color(1.0, 0.78, 0.2, 0.14))

	# Wings / Branch Crest behind Hero
	var wings := ArcadeTheme.get_icon("wings_emblem")
	if wings != null:
		var wf := 1.0 + sin(elapsed * 3.2) * 0.04
		var ww := 172.0 * wf
		var wh := 116.0 * wf
		var wing_tint := Color(1.0, 0.95, 0.78, 0.96) if active_branch != "base" else Color(0.85, 0.90, 1.0, 0.55)
		draw_texture_rect(wings, Rect2(cx - ww * 0.5, base_y - 148.0 + bob, ww, wh), false, wing_tint)

	# Hero Sprite Large Centerpiece
	var hero_tex := ArcadeTheme.get_sprite("hero_lord")
	if hero_tex != null:
		var sz := minf(164.0, h * 0.66)
		var sy := 1.0 + sin(elapsed * 2.6) * 0.025
		draw_texture_rect(hero_tex, Rect2(cx - sz * 0.5, base_y - sz * sy + bob, sz, sz * sy), false)

func _draw_ground_shadow(pos: Vector2, radius: float) -> void:
	draw_set_transform(pos, 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, radius, Color(0.0, 0.0, 0.0, 0.45))
	draw_set_transform(Vector2.ZERO)
