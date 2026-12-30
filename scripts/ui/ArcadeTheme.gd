class_name ArcadeTheme
extends RefCounted
## Langrisser V-Inspired Royal Gilded Fantasy SRPG Theme + Bundled Art & Traditional Chinese Font Loader

const FONT_PATH := "res://assets/fonts/NotoSansTC-Bold.otf"

const ART_MAP := {
	"bg_lobby": "res://assets/art/bg_lobby.jpg",
	"bg_battlefield": "res://assets/art/bg_battlefield.jpg",
	"hero_lord": "res://assets/art/hero_lord.jpg",
	"shield_guard": "res://assets/art/shield_guard.jpg",
	"paladin": "res://assets/art/paladin.jpg",
	"archer": "res://assets/art/archer.jpg",
	"assassin": "res://assets/art/assassin.jpg",
	"pyro_mage": "res://assets/art/pyro_mage.jpg",
	"cleric": "res://assets/art/cleric.jpg",
	"venom_ranger": "res://assets/art/venom_ranger.jpg",
	"dragon_rider": "res://assets/art/elder_dragon.jpg",
	"elder_dragon": "res://assets/art/elder_dragon.jpg",
	"goblin_squad": "res://assets/art/orc_sapper.jpg",
	"orc_sapper": "res://assets/art/orc_sapper.jpg",
	"gold_taxman": "res://assets/art/orc_sapper.jpg",
	"frost_lich": "res://assets/art/frost_lich.jpg",
	"thorn_golem": "res://assets/art/thorn_golem.jpg",
	"elite_warden": "res://assets/art/thorn_golem.jpg",
	"boss_citadel": "res://assets/art/boss_citadel.jpg",
	"hero_art": "res://assets/art/hero_art.jpg",
	"lucky_train": "res://assets/art/lucky_train.jpg",
	"war_horn": "res://assets/art/war_horn.jpg",
	"supply_crate": "res://assets/art/supply_crate.jpg"
}

const SPRITE_MAP := {
	"hero_lord": "res://assets/sprites/hero_lord.png",
	"shield_guard": "res://assets/sprites/shield_guard.png",
	"paladin": "res://assets/sprites/paladin.png",
	"archer": "res://assets/sprites/archer.png",
	"assassin": "res://assets/sprites/assassin.png",
	"pyro_mage": "res://assets/sprites/pyro_mage.png",
	"cleric": "res://assets/sprites/cleric.png",
	"venom_ranger": "res://assets/sprites/venom_ranger.png",
	"dragon_rider": "res://assets/sprites/elder_dragon.png",
	"elder_dragon": "res://assets/sprites/elder_dragon.png",
	"goblin_squad": "res://assets/sprites/gold_taxman.png",
	"gold_taxman": "res://assets/sprites/gold_taxman.png",
	"orc_sapper": "res://assets/sprites/orc_sapper.png",
	"frost_lich": "res://assets/sprites/frost_lich.png",
	"thorn_golem": "res://assets/sprites/thorn_golem.png",
	"elite_warden": "res://assets/sprites/thorn_golem.png",
	"boss_citadel": "res://assets/sprites/boss_citadel.png",
	"hero_art": "res://assets/sprites/hero_art.png",
	"boss_bomb": "res://assets/sprites/boss_bomb.png"
}

static var _cached_theme: Theme = null
static var _cached_font: Font = null
static var _tex_cache: Dictionary = {}
static var _sprite_cache: Dictionary = {}

static func get_art(key: String) -> Texture2D:
	if _tex_cache.has(key):
		return _tex_cache[key]
	var path: String = str(ART_MAP.get(key, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	_tex_cache[key] = tex
	return tex

static func get_sprite(key: String) -> Texture2D:
	if _sprite_cache.has(key):
		return _sprite_cache[key]
	var path: String = str(SPRITE_MAP.get(key, ""))
	if not path.is_empty() and ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_sprite_cache[key] = tex
		return tex
	return get_art(key)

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
	t.default_font = get_font()
	t.default_font_size = 18

	# Ornate Royal Navy & Gilded Gold Base Panel
	t.set_stylebox("panel", "PanelContainer", make_box(Color("#0c152ce8"), Color("#cfa348"), 10, 2, 8))

	# Embossed Langrisser-style Royal Buttons
	t.set_stylebox("normal", "Button", make_box(Color("#15254cf0"), Color("#c89b3c"), 10, 2, 8))
	t.set_stylebox("hover", "Button", make_box(Color("#1f3770f5"), Color("#f5d77f"), 10, 2, 8))
	t.set_stylebox("pressed", "Button", make_box(Color("#0d1936f5"), Color("#fff0b3"), 10, 2, 8))
	t.set_stylebox("disabled", "Button", make_box(Color("#121724d8"), Color("#3e465c"), 10, 1, 8))
	t.set_color("font_color", "Button", Color("#fbf3dc"))
	t.set_color("font_hover_color", "Button", Color("#ffffff"))
	t.set_color("font_pressed_color", "Button", Color("#fde68a"))
	t.set_color("font_disabled_color", "Button", Color("#76829e"))

	t.set_color("font_color", "Label", Color("#fbf3dc"))
	t.set_color("font_outline_color", "Label", Color("#070b18"))
	t.set_constant("outline_size", "Label", 3)

	t.set_stylebox("background", "ProgressBar", make_box(Color("#070c1be8"), Color("#7a5c22"), 6, 1, 0))
	t.set_stylebox("fill", "ProgressBar", make_box(Color("#e6a825"), Color("#fff0b3"), 6, 1, 0))

	_cached_theme = t
	return _cached_theme

static func make_box(bg: Color, border: Color, radius: int = 10, border_w: int = 2, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	if pad > 0:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad
	return sb

static func make_portrait(art_key: String, sz: Vector2, border_col: Color = Color("#e6b84c"), border_w: int = 2) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = sz
	var sb := make_box(Color("#090f20"), border_col, 8, border_w, 2)
	frame.add_theme_stylebox_override("panel", sb)
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.texture = get_art(art_key)
	frame.add_child(tr)
	return frame

static func style_button(btn: Button, kind: String) -> void:
	match kind:
		"gold":
			btn.add_theme_stylebox_override("normal", make_box(Color("#b87314"), Color("#fce181"), 12, 3, 8))
			btn.add_theme_stylebox_override("hover", make_box(Color("#d98b1e"), Color("#fff7cc"), 12, 3, 8))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#8c5308"), Color("#ffffff"), 12, 3, 8))
			btn.add_theme_color_override("font_color", Color("#fffbeb"))
		"emerald":
			btn.add_theme_stylebox_override("normal", make_box(Color("#136647"), Color("#e6c465"), 12, 2, 8))
			btn.add_theme_stylebox_override("hover", make_box(Color("#19855c"), Color("#fce181"), 12, 2, 8))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#0c4530"), Color("#ffffff"), 12, 2, 8))
			btn.add_theme_color_override("font_color", Color("#f2fff9"))
		"cyan":
			btn.add_theme_stylebox_override("normal", make_box(Color("#143563f0"), Color("#d4a84b"), 10, 2, 6))
			btn.add_theme_stylebox_override("hover", make_box(Color("#1d4a87f5"), Color("#fae087"), 10, 2, 6))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#0c2345f5"), Color("#ffffff"), 10, 2, 6))
			btn.add_theme_color_override("font_color", Color("#f5f9ff"))
		"violet":
			btn.add_theme_stylebox_override("normal", make_box(Color("#4c1d73f0"), Color("#f0c869"), 12, 2, 8))
			btn.add_theme_stylebox_override("hover", make_box(Color("#662999f5"), Color("#fff0b3"), 12, 2, 8))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#32114df5"), Color("#ffffff"), 12, 2, 8))
			btn.add_theme_color_override("font_color", Color("#fdf4ff"))
		"crimson":
			btn.add_theme_stylebox_override("normal", make_box(Color("#871928f0"), Color("#f0b85b"), 12, 2, 8))
			btn.add_theme_stylebox_override("hover", make_box(Color("#a82032f5"), Color("#ffe49e"), 12, 2, 8))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#5c0f19f5"), Color("#ffffff"), 12, 2, 8))
			btn.add_theme_color_override("font_color", Color("#fff5f5"))
		"tab_active":
			btn.add_theme_stylebox_override("normal", make_box(Color("#9e2030"), Color("#fce181"), 10, 2, 6))
			btn.add_theme_color_override("font_color", Color("#fffbeb"))
		"tab_idle":
			btn.add_theme_stylebox_override("normal", make_box(Color("#0f1c3be0"), Color("#735a2b"), 10, 1, 6))
			btn.add_theme_color_override("font_color", Color("#d6ceb8"))

static func style_bar(bar: ProgressBar, fill_col: Color, border_col: Color) -> void:
	bar.add_theme_stylebox_override("background", make_box(Color("#070b18e6"), Color("#5c4720"), 5, 1, 0))
	bar.add_theme_stylebox_override("fill", make_box(fill_col, border_col, 5, 1, 0))

static func style_wheel_frame(panel: PanelContainer, def_id: String, is_cursor: bool, is_frozen: bool) -> void:
	var bg := Color("#121e3e")
	var bd := Color("#997430")
	if def_id == "hero_art":
		bg = Color("#3b1a6e")
		bd = Color("#facc15")
	elif def_id == "boss_bomb":
		bg = Color("#5e101c")
		bd = Color("#fb7185")
	elif def_id in ["lucky_train", "supply_crate", "war_horn"]:
		bg = Color("#4a2d0a")
		bd = Color("#f5c249")
	elif def_id == "blank_gear":
		bg = Color("#0c1121")
		bd = Color("#39435e")
	if is_frozen:
		bg = Color("#0c4a6e")
		bd = Color("#7dd3fc")
	if is_cursor:
		bg = Color("#7a520b")
		bd = Color("#fff08a")
	var sb := make_box(bg, bd, 8, 4 if is_cursor else 2, 2)
	if is_cursor:
		sb.shadow_color = Color(1.0, 0.85, 0.25, 0.85)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2.ZERO
	panel.add_theme_stylebox_override("panel", sb)
