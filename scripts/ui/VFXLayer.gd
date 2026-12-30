class_name VFXLayer
extends Control
## Lightweight 60fps Mobile VFX Overlay (Floating Numbers, Sword Slashes, Meteors, Burst, Shake)

func play_vfx(vfx_type: String, payload: Dictionary, shake_target: Control = null) -> void:
	match vfx_type:
		"float_text":
			_spawn_float_text(str(payload.get("text", "")), str(payload.get("zone", "enemy")), payload.get("color", Color.WHITE))
		"slashes":
			_play_slashes(int(payload.get("count", 7)))
			if shake_target:
				_shake_control(shake_target)
		"meteors":
			_play_meteors(int(payload.get("waves", 5)))
			if shake_target:
				_shake_control(shake_target)
		"burst":
			_play_burst(payload.get("color", Color(1.0, 0.78, 0.2)))
		"shake":
			if shake_target:
				_shake_control(shake_target)

func _spawn_float_text(text: String, zone: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	var x := size.x * randf_range(0.28, 0.72)
	var y := size.y * (randf_range(0.26, 0.38) if zone == "enemy" else (randf_range(0.46, 0.56) if zone == "ally" else 0.38))
	lbl.position = Vector2(x, y)
	add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", y - 64.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)

func _play_slashes(count: int) -> void:
	_play_burst(Color(1.0, 0.25, 0.25, 0.55))
	for i in range(mini(10, count)):
		var bar := ColorRect.new()
		bar.size = Vector2(220.0, 6.0)
		bar.pivot_offset = bar.size * 0.5
		bar.color = Color(1.0, 0.35, 0.25, 0.95)
		bar.position = Vector2(size.x * randf_range(0.25, 0.65), size.y * randf_range(0.26, 0.42))
		bar.rotation_degrees = randf_range(-55.0, 55.0)
		bar.scale = Vector2(0.2, 1.0)
		add_child(bar)
		var tw := create_tween()
		tw.tween_interval(i * 0.045)
		tw.tween_property(bar, "scale:x", 1.35, 0.14)
		tw.parallel().tween_property(bar, "modulate:a", 0.0, 0.26)
		tw.tween_callback(bar.queue_free)

func _play_meteors(waves: int) -> void:
	_play_burst(Color(0.65, 0.35, 1.0, 0.55))
	for i in range(waves * 2):
		var m := Label.new()
		m.text = "☄️"
		m.add_theme_font_size_override("font_size", 34)
		var tx := size.x * randf_range(0.22, 0.72)
		var ty := size.y * randf_range(0.28, 0.44)
		m.position = Vector2(tx + 90.0, ty - 110.0)
		add_child(m)
		var tw := create_tween()
		tw.tween_interval(i * 0.06)
		tw.tween_property(m, "position", Vector2(tx, ty), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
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

func _shake_control(target: Control) -> void:
	var origin := target.position
	var tw := create_tween()
	tw.tween_property(target, "position", origin + Vector2(-8, 4), 0.05)
	tw.tween_property(target, "position", origin + Vector2(8, -4), 0.05)
	tw.tween_property(target, "position", origin + Vector2(-5, -3), 0.05)
	tw.tween_property(target, "position", origin, 0.05)
