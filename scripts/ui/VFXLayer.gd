class_name VFXLayer
extends Control
## Juicy 60fps Mobile VFX Overlay (Floating Pop Numbers, Hero Cut-in Banners, Slashes, Dragon Shockwave, Meteors, Shake)

func play_vfx(vfx_type: String, payload: Dictionary, shake_target: Control = null) -> void:
	match vfx_type:
		"float_text":
			_spawn_float_text(str(payload.get("text", "")), str(payload.get("zone", "enemy")), payload.get("color", Color.WHITE))
		"hero_cutin":
			_play_cutin(str(payload.get("title", "⚡ 奧義爆發！")), payload.get("color", Color("#f59e0b")))
		"slashes":
			_play_cutin("⚔️ 奧義・連續劍！", Color("#ef4444"))
			_play_slashes(int(payload.get("count", 7)))
			if shake_target:
				_shake_control(shake_target, 11.0)
		"dragon":
			_play_cutin("🐉 奧義・遠古聖龍降臨！", Color("#f59e0b"))
			_play_dragon_roar()
			if shake_target:
				_shake_control(shake_target, 13.0)
		"meteors":
			_play_cutin("☄️ 奧義・星殞流星雨！", Color("#a855f7"))
			_play_meteors(int(payload.get("waves", 5)))
			if shake_target:
				_shake_control(shake_target, 12.0)
		"thor_strike":
			var tm := int(payload.get("mult", 1))
			var td := int(payload.get("dmg", 0))
			_play_cutin("⚡ 雷神降臨！%dx 倍數天雷 (-%d)！" % [tm, td], Color("#0284c7"))
			_play_burst(Color(0.25, 0.85, 1.0, 0.55))
			if shake_target:
				_shake_control(shake_target, 15.0)
		"burst":
			_play_burst(payload.get("color", Color(1.0, 0.78, 0.2)))
		"shake":
			if shake_target:
				_shake_control(shake_target, 8.0)

func _spawn_float_text(text: String, zone: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color("#050814"))
	lbl.add_theme_constant_override("outline_size", 6)
	var x := size.x * (randf_range(0.55, 0.84) if zone == "enemy" else (randf_range(0.08, 0.36) if zone == "ally" else randf_range(0.32, 0.62)))
	var y := size.y * randf_range(0.14, 0.28)
	lbl.position = Vector2(x, y)
	lbl.scale = Vector2(0.55, 0.55)
	add_child(lbl)

	var tw := create_tween()
	tw.tween_property(lbl, "scale", Vector2(1.18, 1.18), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(lbl, "position:y", y - 64.0, 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "scale", Vector2(1.0, 1.0), 0.12)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.55).set_delay(0.18).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)

func _play_cutin(title: String, col: Color) -> void:
	var strip := PanelContainer.new()
	strip.custom_minimum_size = Vector2(size.x, 82.0)
	strip.size = Vector2(size.x, 82.0)
	strip.position = Vector2(-size.x, size.y * 0.22)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_stylebox_override("panel", ArcadeTheme.make_box(Color(col.r * 0.35, col.g * 0.35, col.b * 0.35, 0.94), Color("#fce181"), 0, 3, 10))
	var lbl := Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", Color("#fffbeb"))
	lbl.add_theme_color_override("font_outline_color", Color("#050814"))
	lbl.add_theme_constant_override("outline_size", 6)
	strip.add_child(lbl)
	add_child(strip)

	var tw := create_tween()
	tw.tween_property(strip, "position:x", 0.0, 0.14).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.46)
	tw.tween_property(strip, "position:x", size.x, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.tween_callback(strip.queue_free)

func _play_slashes(count: int) -> void:
	_play_burst(Color(1.0, 0.25, 0.25, 0.36))
	var n := mini(12, maxi(4, count))
	for i in range(n):
		var is_fin := (i == n - 1)
		var bar := ColorRect.new()
		bar.size = Vector2(360.0 if is_fin else 240.0, 14.0 if is_fin else 8.0)
		bar.pivot_offset = bar.size * 0.5
		bar.color = Color("#fef08a") if (is_fin or i % 2 == 0) else Color("#f87171")
		bar.position = Vector2(size.x * randf_range(0.42, 0.72), size.y * randf_range(0.11, 0.27))
		bar.rotation_degrees = -38.0 if i % 2 == 0 else 38.0
		bar.scale = Vector2(0.1, 1.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		var tw := create_tween()
		tw.tween_interval(i * 0.095)
		tw.tween_property(bar, "scale:x", 1.55 if is_fin else 1.35, 0.11).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(bar, "modulate:a", 0.0, 0.30 if is_fin else 0.22)
		tw.tween_callback(bar.queue_free)
		if is_fin:
			var bar2 := ColorRect.new()
			bar2.size = Vector2(360.0, 14.0)
			bar2.pivot_offset = bar2.size * 0.5
			bar2.color = Color("#fde047")
			bar2.position = bar.position
			bar2.rotation_degrees = 42.0
			bar2.scale = Vector2(0.1, 1.0)
			bar2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(bar2)
			var tw2 := create_tween()
			tw2.tween_interval(i * 0.095)
			tw2.tween_property(bar2, "scale:x", 1.55, 0.11).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw2.parallel().tween_property(bar2, "modulate:a", 0.0, 0.34)
			tw2.tween_callback(bar2.queue_free)

func _play_dragon_roar() -> void:
	_play_burst(Color(1.0, 0.72, 0.12, 0.45))
	var icon := TextureRect.new()
	icon.texture = ArcadeTheme.get_art("elder_dragon")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon.size = Vector2(180.0, 180.0)
	icon.position = Vector2(size.x * 0.5 - 90.0, size.y * 0.14)
	icon.pivot_offset = Vector2(90.0, 90.0)
	icon.scale = Vector2(0.35, 0.35)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	var tw := create_tween()
	tw.tween_property(icon, "scale", Vector2(1.25, 1.25), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(icon, "modulate:a", 0.0, 0.55).set_delay(0.22)
	tw.chain().tween_callback(icon.queue_free)

func _play_meteors(waves: int) -> void:
	_play_burst(Color(0.65, 0.35, 1.0, 0.45))
	for i in range(waves * 2):
		var m := Label.new()
		m.text = "☄️"
		m.add_theme_font_size_override("font_size", 42)
		var tx := size.x * randf_range(0.45, 0.85)
		var ty := size.y * randf_range(0.12, 0.30)
		m.position = Vector2(tx + 120.0, ty - 140.0)
		add_child(m)
		var tw := create_tween()
		tw.tween_interval(i * 0.055)
		tw.tween_property(m, "position", Vector2(tx, ty), 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(m, "modulate:a", 0.0, 0.42)
		tw.tween_callback(m.queue_free)

func _play_burst(col: Color) -> void:
	var flash := ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(col.r, col.g, col.b, 0.38)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "modulate:a", 0.0, 0.42)
	tw.tween_callback(flash.queue_free)

func _shake_control(target: Control, amp: float = 8.0) -> void:
	var origin := target.position
	var tw := create_tween()
	tw.tween_property(target, "position", origin + Vector2(-amp, amp * 0.5), 0.045)
	tw.tween_property(target, "position", origin + Vector2(amp, -amp * 0.5), 0.045)
	tw.tween_property(target, "position", origin + Vector2(-amp * 0.6, -amp * 0.4), 0.045)
	tw.tween_property(target, "position", origin, 0.045)
