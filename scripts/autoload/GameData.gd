extends Node
## Data-Driven Content Registry (Autoload: GameData)
## Loads base JSON tables from res://data/ and supports additive DLC/patch overlays.

var config: Dictionary = {}
var units: Dictionary = {}
var mythic_recipes: Array = []
var hero_talents: Dictionary = {}
var gadgets: Dictionary = {}
var equipment: Dictionary = {}
var equip_evolutions: Array = []
var enemies: Dictionary = {}

func _ready() -> void:
	reload_all()

func reload_all() -> void:
	config = _load_json("res://data/config.json")
	var u_data := _load_json("res://data/units.json")
	units.clear()
	for u in u_data.get("units", []):
		units[u["id"]] = u
	mythic_recipes = u_data.get("mythic_recipes", [])

	var t_data := _load_json("res://data/hero_talents.json")
	hero_talents.clear()
	for n in t_data.get("nodes", []):
		hero_talents[n["id"]] = n

	var g_data := _load_json("res://data/gadgets.json")
	gadgets.clear()
	for g in g_data.get("gadgets", []):
		gadgets[g["id"]] = g

	var eq_data := _load_json("res://data/equipment.json")
	equipment.clear()
	for it in eq_data.get("items", []):
		equipment[it["id"]] = it
	equip_evolutions = eq_data.get("evolutions", [])

	var en_data := _load_json("res://data/enemies.json")
	enemies.clear()
	for e in en_data.get("enemies", []):
		enemies[e["id"]] = e

func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("GameData missing file: %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}
