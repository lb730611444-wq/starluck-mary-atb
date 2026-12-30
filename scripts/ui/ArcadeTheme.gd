class_name ArcadeTheme
extends RefCounted
## Mobile-First Neon Arcade Theme + Bundled Traditional Chinese & Color Emoji Font Chain

const FONT_PATH := "res://assets/fonts/NotoSansTC-Bold.otf"

static var _cached_theme: Theme = null
static var _cached_font: Font = null

static func get_font() -> Font:
	if _cached_font != null:
		return _cached_font
	var emoji_fb := SystemFont.new()
	emoji_fb.font_names = PackedStringArray(["Noto Color Emoji", "Apple Color Emoji", "Segoe UI Emoji", "sans-serif"])
	var tc_fb := SystemFont.new()
	tc_fb.font_names = PackedStringArray(["Noto Sans CJK TC", "Noto Sans TC", "PingFang TC", "Microsoft JhengHei", "sans-serif"])

	if ResourceLoader.exists(FONT_PATH):
		var ff := load(FONT_PATH) as FontFile
		if ff != null:
			ff.allow_system_fallback = true
			ff.fallbacks = [emoji_fb, tc_fb]
			_cached_font = ff
			return _cached_font

	tc_fb.fallbacks = [emoji_fb]
	_cached_font = tc_fb
	return _cached_font

static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()
	var f := get_font()
	t.default_font = f
	t.default_font_size = 18

	# Base PanelContainer style
	var panel_sb := make_box(Color("#121a33"), Color("#2c3c6e"), 14, 2, 10)
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Base Button styles
	t.set_stylebox("normal", "Button", make_box(Color("#1c274d"), Color("#3e5394"), 12, 2, 10))
	t.set_stylebox("hover", "Button", make_box(Color("#253466"), Color("#60a5fa"), 12, 2, 10))
	t.set_stylebox("pressed", "Button", make_box(Color("#131c38"), Color("#fbbf24"), 12, 2, 10))
	t.set_stylebox("disabled", "Button", make_box(Color("#141929"), Color("#262f47"), 12, 1, 10))
	t.set_color("font_color", "Button", Color("#f8fafc"))
	t.set_color("font_hover_color", "Button", Color("#ffffff"))
	t.set_color("font_pressed_color", "Button", Color("#fde68a"))
	t.set_color("font_disabled_color", "Button", Color("#64748b"))

	# Labels
	t.set_color("font_color", "Label", Color("#f1f5f9"))

	# ProgressBar
	var pb_bg := make_box(Color("#0c1226"), Color("#2c3c6e"), 8, 1, 0)
	var pb_fill := make_box(Color("#f59e0b"), Color("#fde68a"), 8, 1, 0)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	_cached_theme = t
	return _cached_theme

static func make_box(bg: Color, border: Color, radius: int = 12, border_w: int = 2, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	if pad > 0:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad
	return sb

static func style_button(btn: Button, kind: String) -> void:
	match kind:
		"gold":
			btn.add_theme_stylebox_override("normal", make_box(Color("#d97706"), Color("#fde68a"), 14, 2, 10))
			btn.add_theme_stylebox_override("hover", make_box(Color("#f59e0b"), Color("#fef3c7"), 14, 2, 10))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#b45309"), Color("#ffffff"), 14, 2, 10))
			btn.add_theme_color_override("font_color", Color("#fffbeb"))
		"emerald":
			btn.add_theme_stylebox_override("normal", make_box(Color("#059669"), Color("#6ee7b7"), 14, 2, 10))
			btn.add_theme_stylebox_override("hover", make_box(Color("#10b981"), Color("#a7f3d0"), 14, 2, 10))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#047857"), Color("#ffffff"), 14, 2, 10))
			btn.add_theme_color_override("font_color", Color("#ecfdf5"))
		"cyan":
			btn.add_theme_stylebox_override("normal", make_box(Color("#0e3a5c"), Color("#38bdf8"), 12, 2, 6))
			btn.add_theme_stylebox_override("hover", make_box(Color("#155e75"), Color("#7dd3fc"), 12, 2, 6))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#082f49"), Color("#fde047"), 12, 2, 6))
			btn.add_theme_color_override("font_color", Color("#e0f2fe"))
		"violet":
			btn.add_theme_stylebox_override("normal", make_box(Color("#581c87"), Color("#d8b4fe"), 14, 2, 10))
			btn.add_theme_stylebox_override("hover", make_box(Color("#7e22ce"), Color("#f3e8ff"), 14, 2, 10))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#3b0764"), Color("#fde047"), 14, 2, 10))
			btn.add_theme_color_override("font_color", Color("#faf5ff"))
		"crimson":
			btn.add_theme_stylebox_override("normal", make_box(Color("#7f1d1d"), Color("#fda4af"), 14, 2, 10))
			btn.add_theme_stylebox_override("hover", make_box(Color("#991b1b"), Color("#fecdd3"), 14, 2, 10))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#450a0a"), Color("#ffffff"), 14, 2, 10))
			btn.add_theme_color_override("font_color", Color("#fff1f2"))
		"tab_active":
			btn.add_theme_stylebox_override("normal", make_box(Color("#2563eb"), Color("#93c5fd"), 10, 2, 6))
			btn.add_theme_color_override("font_color", Color("#ffffff"))
		"tab_idle":
			btn.add_theme_stylebox_override("normal", make_box(Color("#162040"), Color("#33417a"), 10, 1, 6))
			btn.add_theme_color_override("font_color", Color("#cbd5e1"))

static func style_bar(bar: ProgressBar, fill_col: Color, border_col: Color) -> void:
	bar.add_theme_stylebox_override("background", make_box(Color("#090e1f"), Color("#263566"), 8, 1, 0))
	bar.add_theme_stylebox_override("fill", make_box(fill_col, border_col, 8, 1, 0))

static func style_wheel_slot(btn: Button, def_id: String, is_cursor: bool, is_frozen: bool) -> void:
	var bg := Color("#182347")
	var bd := Color("#3b4d8a")
	if def_id == "hero_art":
		bg = Color("#4c1d95")
		bd = Color("#facc15")
	elif def_id == "boss_bomb":
		bg = Color("#5f1018")
		bd = Color("#fb7185")
	elif def_id in ["lucky_train", "supply_crate", "war_horn"]:
		bg = Color("#422006")
		bd = Color("#f59e0b")
	elif def_id == "blank_gear":
		bg = Color("#11172a")
		bd = Color("#283457")
	if is_frozen:
		bg = Color("#0c4a6e")
		bd = Color("#7dd3fc")
	if is_cursor:
		bg = bg.lightened(0.28)
		bd = Color("#fde047")
	var sb := make_box(bg, bd, 10, 3 if is_cursor else 2, 2)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
	btn.add_theme_color_override("font_color", Color("#fef08a") if is_cursor else Color("#f8fafc"))
