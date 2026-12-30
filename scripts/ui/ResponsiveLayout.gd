extends Control
## Cross-Platform Responsive Layout Controller
## Portrait Mobile (aspect < 1.15): Single-hand 9:16 center machine only.
## PC Wide-screen (aspect >= 1.15): Expands Left (Recipes/Factions) & Right (Inspector/Log) panels.

@export var left_sidebar: Control
@export var right_sidebar: Control
@export var wide_aspect_threshold: float = 1.15

func _ready() -> void:
	get_viewport().size_changed.connect(_update_layout)
	_update_layout()

func _update_layout() -> void:
	var vp_size := get_viewport_rect().size
	if vp_size.y <= 0.0:
		return
	var is_wide := (vp_size.x / vp_size.y) >= wide_aspect_threshold
	if left_sidebar:
		left_sidebar.visible = is_wide
	if right_sidebar:
		right_sidebar.visible = is_wide
