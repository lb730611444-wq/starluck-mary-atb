class_name SeededRNG
extends RefCounted
## Deterministic Seeded RNG for Daily Challenges (DAILY-YYYY-MM-DD) & Replays.

var _rng := RandomNumberGenerator.new()

func _init(seed_text: String = "") -> void:
	if seed_text.is_empty():
		_rng.randomize()
	else:
		_rng.seed = hash(seed_text)

func next_float() -> float:
	return _rng.randf()

func next_int(from_val: int, to_val: int) -> int:
	return _rng.randi_range(from_val, to_val)

func pick(items: Array):
	if items.is_empty():
		return null
	return items[_rng.randi_range(0, items.size() - 1)]
