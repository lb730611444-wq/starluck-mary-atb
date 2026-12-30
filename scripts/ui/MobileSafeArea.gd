extends MarginContainer
## Mobile Safe Area Adapter (iPhone Dynamic Island / Notch + Android Punch-Hole + Home Bar)
## Automatically adjusts top/bottom/side margins based on DisplayServer.get_display_safe_area().

@export var min_padding: int = 8

func _ready() -> void:
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()

func _apply_safe_area() -> void:
	var screen_size := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if screen_size.x <= 0 or screen_size.y <= 0:
		_set_margins(min_padding, min_padding, min_padding, min_padding)
		return
	var vp_size := get_viewport_rect().size
	var sx := vp_size.x / float(screen_size.x)
	var sy := vp_size.y / float(screen_size.y)

	var m_left := maxi(min_padding, int(round(safe.position.x * sx)))
	var m_top := maxi(min_padding, int(round(safe.position.y * sy)))
	var m_right := maxi(min_padding, int(round((screen_size.x - safe.end.x) * sx)))
	var m_bottom := maxi(min_padding, int(round((screen_size.y - safe.end.y) * sy)))
	_set_margins(m_left, m_top, m_right, m_bottom)

func _set_margins(l: int, t: int, r: int, b: int) -> void:
	add_theme_constant_override("margin_left", l)
	add_theme_constant_override("margin_top", t)
	add_theme_constant_override("margin_right", r)
	add_theme_constant_override("margin_bottom", b)
