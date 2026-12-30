class_name WheelEngine
extends RefCounted
## Pure Logic Engine for the 16-Slot Little Mary Wheel (Mobile-First Godot 4)
## - Per-battle escalating spin cost (synced with data/config.json)
## - Weighted spin (Magnet + Dragon Talent aura)
## - Adjacency Auras (Hero Art / Cleric / War Horn)
## - Bomb & Freeze hazards + 8 Magic Gadgets

const PERIMETER_COORDS: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0),
	Vector2i(4, 1), Vector2i(4, 2), Vector2i(4, 3),
	Vector2i(4, 4), Vector2i(3, 4), Vector2i(2, 4), Vector2i(1, 4), Vector2i(0, 4),
	Vector2i(0, 3), Vector2i(0, 2), Vector2i(0, 1)
]

var slots: Array[Dictionary] = []
var cursor_idx: int = 0
var spin_count: int = 0
var rng: SeededRNG

func _init(seed_str: String = "") -> void:
	rng = SeededRNG.new(seed_str)
	build_starter_wheel()

func build_starter_wheel() -> void:
	var ids := [
		"shield_guard", "shield_guard", "hero_art", "archer",
		"archer", "blank_gear", "pyro_mage", "supply_crate",
		"paladin", "blank_gear", "cleric", "venom_ranger",
		"blank_gear", "assassin", "war_horn", "lucky_train"
	]
	slots.clear()
	for id in ids:
		slots.append({ "def_id": id, "level": 1, "enchant": "", "frozen": false, "saved_def_id": "" })
	slots[0]["enchant"] = "magnet"
	slots[3]["enchant"] = "magnet"
	slots[6]["enchant"] = "charge"

func get_spin_cost(base_cost: int, equip_discount: int = 0) -> int:
	var n := maxi(0, spin_count)
	var lin: int = int(GameData.config.get("spin_cost_linear_step", 2))
	var qdiv: int = maxi(1, int(GameData.config.get("spin_cost_quad_div", 3)))
	return maxi(4, base_cost - equip_discount + n * lin + int((n * (n - 1)) / qdiv))

func get_slot_category(def_id: String) -> String:
	if def_id == "hero_art":
		return "hero"
	if def_id == "boss_bomb":
		return "curse"
	if def_id == "blank_gear":
		return "blank"
	if def_id in ["lucky_train", "war_horn", "supply_crate"]:
		return "special"
	if GameData.units.has(def_id):
		return str(GameData.units[def_id].get("cat", "front"))
	return "blank"

func get_adjacency_bonus(idx: int) -> Dictionary:
	var left_id: String = slots[(idx + 15) % 16]["def_id"]
	var right_id: String = slots[(idx + 1) % 16]["def_id"]
	var neigh := [left_id, right_id]
	return {
		"lv_bonus": 1 if "hero_art" in neigh else 0,
		"shield_bonus": 10 if "cleric" in neigh else 0,
		"atb_bonus": 25 if "war_horn" in neigh else 0
	}

func get_contiguous_combo(center_idx: int) -> Array[int]:
	var cat := get_slot_category(slots[center_idx]["def_id"])
	if cat in ["blank", "curse", "hero"]:
		return [center_idx]
	var out: Array[int] = [center_idx]
	for d: int in [1, 2]:
		var i: int = (center_idx - d + 16) % 16
		if get_slot_category(slots[i]["def_id"]) == cat and not (i in out):
			out.append(i)
		else:
			break
	for d: int in [1, 2]:
		var i: int = (center_idx + d) % 16
		if get_slot_category(slots[i]["def_id"]) == cat and not (i in out):
			out.append(i)
		else:
			break
	return out

func pick_weighted_target(dragon_t1_lv: int = 0) -> int:
	var weights: Array[float] = []
	var total := 0.0
	for s in slots:
		var w := 3.0 if s["enchant"] == "magnet" else 1.0
		if s["def_id"] == "hero_art" and dragon_t1_lv > 0:
			w += dragon_t1_lv * 0.7
		weights.append(w)
		total += w
	var roll := rng.next_float() * total
	for i in range(16):
		roll -= weights[i]
		if roll <= 0.0:
			return i
	return 0

func plant_bombs(count: int = 1) -> int:
	var planted := 0
	for _k in range(count):
		var cands: Array[int] = []
		for i in range(16):
			var d: String = slots[i]["def_id"]
			if d != "boss_bomb" and d != "lucky_train" and d != "hero_art":
				cands.append(i)
		if cands.is_empty():
			break
		var idx: int = rng.pick(cands)
		slots[idx]["saved_def_id"] = slots[idx]["def_id"]
		slots[idx]["def_id"] = "boss_bomb"
		planted += 1
	return planted

func freeze_random_slots(count: int = 1) -> int:
	var frozen := 0
	for _k in range(count):
		var cands: Array[int] = []
		for i in range(16):
			if not slots[i]["frozen"] and slots[i]["def_id"] != "boss_bomb":
				cands.append(i)
		if cands.is_empty():
			break
		var idx: int = rng.pick(cands)
		slots[idx]["frozen"] = true
		frozen += 1
	return frozen

func clear_all_hazards() -> Dictionary:
	var bombs := 0
	var thawed := 0
	for s in slots:
		if s["def_id"] == "boss_bomb" and not String(s["saved_def_id"]).is_empty():
			s["def_id"] = s["saved_def_id"]
			s["saved_def_id"] = ""
			bombs += 1
		if s["frozen"]:
			s["frozen"] = false
			thawed += 1
	return { "bombs": bombs, "thawed": thawed }

func shuffle_wheel() -> void:
	for i in range(slots.size() - 1, 0, -1):
		var j := rng.next_int(0, i)
		var tmp := slots[i]
		slots[i] = slots[j]
		slots[j] = tmp
	for s in slots:
		s["frozen"] = false

func find_hero_art_idx() -> int:
	for i in range(16):
		if slots[i]["def_id"] == "hero_art":
			return i
	return -1
