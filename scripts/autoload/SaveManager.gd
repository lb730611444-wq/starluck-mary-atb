extends Node
## Versioned Meta-Progression Save Manager (Schema v4.4, Autoload: SaveManager)

const SAVE_PATH := "user://starluck_mary_meta_v4.json"
const SCHEMA_VERSION := "4.4"

var meta: Dictionary = {}

func _ready() -> void:
	load_meta()

func default_meta() -> Dictionary:
	return {
		"meta_schema_version": SCHEMA_VERSION,
		"tokens": 30,
		"difficulty": "normal",
		"selected_chassis": "engineer",
		"unlocked_chassis": { "engineer": true, "twin_train": false, "gambler": false },
		"runs_played": 0,
		"runs_won": 0,
		"best_floor": 0,
		"best_endless_floor": 0,
		"daily_best": {},
		"unit_levels": { "shield_guard": 1, "paladin": 1, "archer": 1, "assassin": 1, "pyro_mage": 1, "cleric": 1, "venom_ranger": 1, "dragon_rider": 1 },
		"unlocked_units": { "shield_guard": true, "paladin": true, "archer": true, "assassin": true, "pyro_mage": true, "cleric": true, "venom_ranger": true, "dragon_rider": false },
		"unlocked_gadgets": { "step_fwd": true, "step_back": true, "hi_lo": true, "echo_copy": true, "emp_defuse": true, "time_freeze": false, "wheel_shuffle": false, "hero_lock": false },
		"gadget_levels": { "step_fwd": 1, "step_back": 1, "hi_lo": 1, "echo_copy": 1, "emp_defuse": 1, "time_freeze": 1, "wheel_shuffle": 1, "hero_lock": 1 },
		"equipped_gadgets": ["step_back", "step_fwd", "hi_lo", "echo_copy", "emp_defuse"],
		"hero_talents": { "root": 1, "sword_1": 0, "sword_2": 0, "sword_ult": 0, "dragon_1": 0, "dragon_2": 0, "dragon_ult": 0, "meteor_1": 0, "meteor_2": 0, "meteor_ult": 0 },
		"active_hero_branch": "",
		"machine": { "coin_gen": 0, "castle_hp": 0, "nudge_kit": 0, "army_cap": 0, "token_boost": 0 },
		"equipped": { "weapon": 1, "armor": null, "accessory": null },
		"equip_bag": [
			{ "uid": 1, "def_id": "iron_sword", "tier": 1 },
			{ "uid": 2, "def_id": "iron_sword", "tier": 1 },
			{ "uid": 3, "def_id": "flame_emblem", "tier": 1 }
		]
	}

func load_meta() -> void:
	meta = default_meta()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		meta.merge(parsed, true)

func save_meta() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(meta, "\t"))
