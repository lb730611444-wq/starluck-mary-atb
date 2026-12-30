extends Node
## Centralized Audio Manager (Autoload: AudioManager)
## Wire AudioStreamPlayer nodes for SFX & BGM buses during Phase 1 audio polish.

var muted: bool = false

func play_sfx(_event_name: String) -> void:
	if muted:
		return
	# Hook AudioStreamPlayer pool by event name ("tick", "coin", "summon", "ult", "hero_ult", "jackpot", "hit")
	pass
