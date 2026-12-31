extends Node
## Versioned Meta-Progression Save Manager (Schema v4.4, Autoload: SaveManager)
## Handles Hero Talent Tree, Master Equipment Synthesis/Evolution, 8-Gadget Loadout, Units & Machine Upgrades.

const SAVE_PATH := "user://starluck_mary_meta_v4.json"
const SCHEMA_VERSION := "4.4"

signal meta_changed()

var meta: Dictionary = {}

func _ready() -> void:
	load_meta()

func default_meta() -> Dictionary:
	return {
		"meta_schema_version": SCHEMA_VERSION,
		"tokens": 60,
		"difficulty": "normal",
		"selected_chassis": "engineer",
		"unlocked_chassis": { "engineer": true, "twin_train": false, "gambler": false },
		"runs_played": 0,
		"runs_won": 0,
		"best_floor": 0,
		"best_endless_floor": 0,
		"daily_best": {},
		"selected_stage": 1,
		"stage_stars": {},
		"stage_chests_claimed": {},
		"sweep_left": 6,
		"sweep_date": "",
		"tutorial_lobby_done": false,
		"tutorial_battle_done": false,
		"unit_levels": { "shield_guard": 1, "paladin": 1, "archer": 1, "assassin": 1, "pyro_mage": 1, "cleric": 1, "venom_ranger": 1, "dragon_rider": 1 },
		"unlocked_units": { "shield_guard": true, "paladin": true, "archer": true, "assassin": true, "pyro_mage": true, "cleric": true, "venom_ranger": true, "dragon_rider": false },
		"unlocked_gadgets": { "step_fwd": true, "step_back": true, "hi_lo": true, "echo_copy": true, "emp_defuse": true, "time_freeze": false, "wheel_shuffle": false, "hero_lock": false },
		"gadget_levels": { "step_fwd": 1, "step_back": 1, "hi_lo": 1, "echo_copy": 1, "emp_defuse": 1, "time_freeze": 1, "wheel_shuffle": 1, "hero_lock": 1 },
		"equipped_gadgets": ["step_back", "step_fwd", "hi_lo", "echo_copy", "emp_defuse"],
		"hero_talents": { "root": 1, "sword_1": 0, "sword_2": 0, "sword_ult": 0, "dragon_1": 0, "dragon_2": 0, "dragon_ult": 0, "meteor_1": 0, "meteor_2": 0, "meteor_ult": 0 },
		"active_hero_branch": "",
		"machine": { "coin_gen": 0, "castle_hp": 0, "nudge_kit": 0, "army_cap": 0, "token_boost": 0 },
		"equip_uid_next": 10,
		"equipped": { "weapon": 1, "armor": null, "accessory": null },
		"equip_bag": [
			{ "uid": 1, "def_id": "iron_sword", "tier": 1 },
			{ "uid": 2, "def_id": "iron_sword", "tier": 1 },
			{ "uid": 3, "def_id": "flame_emblem", "tier": 1 }
		]
	}

func load_meta() -> void:
	meta = default_meta()
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			meta.merge(parsed, true)
	# Ensure daily sweep refresh
	var dt := Time.get_date_dict_from_system()
	var today := "%04d-%02d-%02d" % [dt["year"], dt["month"], dt["day"]]
	if str(meta.get("sweep_date", "")) != today:
		meta["sweep_date"] = today
		meta["sweep_left"] = 6
	# Auto-heal bloated equip_bag from earlier victory-loop bug
	var bag: Array = meta.get("equip_bag", [])
	if bag.size() > 30:
		var eq_uids := []
		for s in ["weapon", "armor", "accessory"]:
			var u = meta.get("equipped", {}).get(s, null)
			if u != null:
				eq_uids.append(int(u))
		bag.sort_custom(func(a, b):
			var ae := 1 if int(a["uid"]) in eq_uids else 0
			var be := 1 if int(b["uid"]) in eq_uids else 0
			if ae != be:
				return ae > be
			return int(a.get("tier", 1)) > int(b.get("tier", 1))
		)
		meta["equip_bag"] = bag.slice(0, 30)
		save_meta()

func save_meta() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(meta, "\t"))
	emit_signal("meta_changed")

func reset_meta() -> void:
	meta = default_meta()
	save_meta()

# --- Hero Talent Tree ---
func get_talent_cost(node_id: String) -> int:
	var n: Dictionary = GameData.hero_talents.get(node_id, {})
	if n.is_empty():
		return 999
	var cur_lv: int = int(meta["hero_talents"].get(node_id, 0))
	var paid := maxi(0, cur_lv - 1) if node_id == "root" else cur_lv
	return int(n.get("base_cost", 12)) + paid * int(n.get("step_cost", 0))

func is_talent_prereq_met(node_id: String) -> bool:
	var n: Dictionary = GameData.hero_talents.get(node_id, {})
	var req = n.get("req", null)
	if req == null or String(req).is_empty():
		return true
	return int(meta["hero_talents"].get(String(req), 0)) >= 1

func get_active_hero_branch() -> String:
	var ht: Dictionary = meta["hero_talents"]
	var br: String = str(meta.get("active_hero_branch", ""))
	if not br.is_empty() and int(ht.get(br + "_ult", 0)) >= 1:
		return br
	for k in ["sword", "dragon", "meteor"]:
		if int(ht.get(k + "_ult", 0)) >= 1:
			return k
	return "base"

func upgrade_hero_talent(node_id: String) -> bool:
	var n: Dictionary = GameData.hero_talents.get(node_id, {})
	if n.is_empty() or not is_talent_prereq_met(node_id):
		return false
	var cur_lv: int = int(meta["hero_talents"].get(node_id, 0))
	if cur_lv >= int(n.get("max_lv", 1)):
		return false
	var cost := get_talent_cost(node_id)
	if int(meta["tokens"]) < cost:
		return false
	meta["tokens"] = int(meta["tokens"]) - cost
	meta["hero_talents"][node_id] = cur_lv + 1
	if bool(n.get("capstone", false)):
		meta["active_hero_branch"] = str(n.get("branch", ""))
		AudioManager.play_sfx("hero_ult")
	else:
		AudioManager.play_sfx("summon")
	save_meta()
	return true

func respec_hero_talents() -> int:
	var refund := 0
	for nid in GameData.hero_talents.keys():
		var n: Dictionary = GameData.hero_talents[nid]
		var cur_lv: int = int(meta["hero_talents"].get(nid, 0))
		var start_lv := 1 if nid == "root" else 0
		for lv in range(start_lv, cur_lv):
			var paid := maxi(0, lv - 1) if nid == "root" else lv
			refund += int(n.get("base_cost", 12)) + paid * int(n.get("step_cost", 0))
		meta["hero_talents"][nid] = start_lv
	meta["active_hero_branch"] = ""
	meta["tokens"] = int(meta["tokens"]) + refund
	AudioManager.play_sfx("coin")
	save_meta()
	return refund

# --- Master Equipment + Synthesis + Evolution ---
func get_master_equip_bonuses() -> Dictionary:
	var sum := { "ally_atk": 0, "ally_spd_pct": 0, "castle_hp": 0, "coin_per_sec": 0.0, "ult_charge_pct": 0, "thorns_poison": 0, "spin_discount": 0, "kill_ult_boost": 0, "evo_skills": [] }
	var tier_mults := { 1: 1.0, 2: 1.6, 3: 2.35, 4: 3.3, 5: 4.5 }
	for slot in ["weapon", "armor", "accessory"]:
		var uid = meta["equipped"].get(slot, null)
		if uid == null:
			continue
		var item := _find_equip(int(uid))
		if item.is_empty():
			continue
		var def: Dictionary = GameData.equipment.get(item["def_id"], {})
		if def.is_empty():
			continue
		var mult: float = 1.0 if bool(def.get("is_evo", false)) else float(tier_mults.get(int(item["tier"]), 1.0))
		for k in def.get("stats", {}).keys():
			var v = def["stats"][k]
			if k == "coin_per_sec":
				sum[k] = float(sum[k]) + float(v) * mult
			else:
				sum[k] = int(sum[k]) + int(round(float(v) * mult))
		if def.has("evo_skill"):
			sum["evo_skills"].append(str(def["evo_skill"]))
	return sum

func _find_equip(uid: int) -> Dictionary:
	for it in meta["equip_bag"]:
		if int(it["uid"]) == uid:
			return it
	return {}

func grant_random_equip(tier: int = 1) -> Dictionary:
	var pool: Array[String] = []
	for k in GameData.equipment.keys():
		if bool(GameData.equipment[k].get("base_drop", false)):
			pool.append(k)
	var def_id: String = pool[randi() % pool.size()]
	var uid := int(meta.get("equip_uid_next", 10))
	meta["equip_uid_next"] = uid + 1
	var item := { "uid": uid, "def_id": def_id, "tier": tier }
	meta["equip_bag"].append(item)
	save_meta()
	return item

func forge_chest(count: int = 1) -> Array:
	var cost := 15 if count == 1 else 40
	if int(meta["tokens"]) < cost:
		return []
	meta["tokens"] = int(meta["tokens"]) - cost
	var out := []
	for k in range(count):
		var tier := 2 if (randf() < (0.55 if count == 3 and k == 2 else 0.25)) else 1
		out.append(grant_random_equip(tier))
	AudioManager.play_sfx("jackpot")
	return out

func toggle_equip_item(uid: int) -> void:
	var item := _find_equip(uid)
	if item.is_empty():
		return
	var slot: String = str(GameData.equipment[item["def_id"]]["slot"])
	if meta["equipped"].get(slot) == uid:
		meta["equipped"][slot] = null
	else:
		meta["equipped"][slot] = uid
	AudioManager.play_sfx("summon")
	save_meta()

func merge_same_equipment(def_id: String, tier: int) -> bool:
	if tier >= 4:
		return false
	var matches: Array = []
	for it in meta["equip_bag"]:
		if it["def_id"] == def_id and int(it["tier"]) == tier:
			matches.append(it)
	if matches.size() < 2:
		return false
	var keep: Dictionary = matches[0]
	var sac: Dictionary = matches[1]
	keep["tier"] = tier + 1
	var slot: String = str(GameData.equipment[def_id]["slot"])
	if meta["equipped"].get(slot) == int(sac["uid"]):
		meta["equipped"][slot] = int(keep["uid"])
	meta["equip_bag"].erase(sac)
	AudioManager.play_sfx("jackpot")
	save_meta()
	return true

func evolve_equipment(recipe_id: String) -> bool:
	for rec in GameData.equip_evolutions:
		if rec["id"] != recipe_id:
			continue
		var need: Array = rec["need"]
		var min_t: int = int(rec.get("min_tier", 2))
		var a: Dictionary = {}
		var b: Dictionary = {}
		for it in meta["equip_bag"]:
			if a.is_empty() and it["def_id"] == need[0] and int(it["tier"]) >= min_t:
				a = it
			elif b.is_empty() and it["def_id"] == need[1] and int(it["tier"]) >= min_t and (a.is_empty() or int(it["uid"]) != int(a["uid"])):
				b = it
		if a.is_empty() or b.is_empty():
			return false
		for s in ["weapon", "armor", "accessory"]:
			if meta["equipped"].get(s) == int(a["uid"]) or meta["equipped"].get(s) == int(b["uid"]):
				meta["equipped"][s] = null
		meta["equip_bag"].erase(a)
		meta["equip_bag"].erase(b)
		var uid := int(meta.get("equip_uid_next", 10))
		meta["equip_uid_next"] = uid + 1
		var res_id: String = str(rec["result"])
		meta["equip_bag"].append({ "uid": uid, "def_id": res_id, "tier": 5 })
		meta["equipped"][str(GameData.equipment[res_id]["slot"])] = uid
		AudioManager.play_sfx("hero_ult")
		save_meta()
		return true
	return false

# --- 8 Gadgets Codex & Loadout ---
func unlock_or_upgrade_gadget(gid: String) -> bool:
	var g: Dictionary = GameData.gadgets.get(gid, {})
	if g.is_empty():
		return false
	if not bool(meta["unlocked_gadgets"].get(gid, false)):
		var ucost := int(g.get("unlock_cost", 20))
		if int(meta["tokens"]) < ucost:
			return false
		meta["tokens"] = int(meta["tokens"]) - ucost
		meta["unlocked_gadgets"][gid] = true
		meta["gadget_levels"][gid] = 1
		if meta["equipped_gadgets"].size() < 5 and not (gid in meta["equipped_gadgets"]):
			meta["equipped_gadgets"].append(gid)
		AudioManager.play_sfx("jackpot")
		save_meta()
		return true
	var lv := int(meta["gadget_levels"].get(gid, 1))
	if lv >= int(g.get("max_lv", 3)):
		return false
	var cost := int(g.get("upg_base", 14)) + (lv - 1) * int(g.get("upg_step", 16))
	if int(meta["tokens"]) < cost:
		return false
	meta["tokens"] = int(meta["tokens"]) - cost
	meta["gadget_levels"][gid] = lv + 1
	AudioManager.play_sfx("summon")
	save_meta()
	return true

func toggle_equip_gadget(gid: String) -> void:
	if not bool(meta["unlocked_gadgets"].get(gid, false)):
		return
	var eq: Array = meta["equipped_gadgets"]
	if gid in eq:
		if eq.size() > 1:
			eq.erase(gid)
	else:
		if eq.size() >= 5:
			eq.pop_front()
		eq.append(gid)
	AudioManager.play_sfx("summon")
	save_meta()

# --- Units & Machine ---
func upgrade_unit(uid: String) -> bool:
	var u: Dictionary = GameData.units.get(uid, {})
	if u.is_empty():
		return false
	if not bool(meta["unlocked_units"].get(uid, false)):
		var uc := int(u.get("unlock_cost", 40))
		if int(meta["tokens"]) < uc:
			return false
		meta["tokens"] = int(meta["tokens"]) - uc
		meta["unlocked_units"][uid] = true
		meta["unit_levels"][uid] = 1
		AudioManager.play_sfx("jackpot")
		save_meta()
		return true
	var lv := int(meta["unit_levels"].get(uid, 1))
	if lv >= 5:
		return false
	var cost := 12 + (lv - 1) * 14
	if int(meta["tokens"]) < cost:
		return false
	meta["tokens"] = int(meta["tokens"]) - cost
	meta["unit_levels"][uid] = lv + 1
	AudioManager.play_sfx("summon")
	save_meta()
	return true

func upgrade_machine(mid: String, base_cost: int, step_cost: int, max_lv: int) -> bool:
	var lv := int(meta["machine"].get(mid, 0))
	if lv >= max_lv:
		return false
	var cost := base_cost + lv * step_cost
	if int(meta["tokens"]) < cost:
		return false
	meta["tokens"] = int(meta["tokens"]) - cost
	meta["machine"][mid] = lv + 1
	AudioManager.play_sfx("summon")
	save_meta()
	return true

func settle_run(mode: String, floor_reached: int, battles_won: int, won: bool, daily_key: String = "") -> int:
	var diff: Dictionary = GameData.config.get("difficulties", {}).get(str(meta.get("difficulty", "normal")), { "token_mult": 1.0 })
	var base := floor_reached * 10 + battles_won * 6 + (45 if won else 0)
	var earned := int(round(float(base) * (1.0 + float(meta["machine"].get("token_boost", 0)) * 0.25) * float(diff.get("token_mult", 1.0))))
	meta["tokens"] = int(meta["tokens"]) + earned
	meta["runs_played"] = int(meta["runs_played"]) + 1
	if won:
		meta["runs_won"] = int(meta["runs_won"]) + 1
	if floor_reached > int(meta["best_floor"]):
		meta["best_floor"] = floor_reached
	if mode == "endless" and floor_reached > int(meta.get("best_endless_floor", 0)):
		meta["best_endless_floor"] = floor_reached
	if mode == "daily" and not daily_key.is_empty():
		var score := floor_reached * 100 + battles_won * 50 + (300 if won else 0)
		if score > int(meta["daily_best"].get(daily_key, 0)):
			meta["daily_best"][daily_key] = score
	save_meta()
	return earned

# --- v0.9.0 Combat Power, 3-Star Stage Rewards, Sweep, Auto-Merge & Red-Dot Helpers ---
func get_hero_level() -> int:
	var lv := 1
	var ht: Dictionary = meta.get("hero_talents", {})
	for k in ht.keys():
		lv += int(ht[k])
	var mach: Dictionary = meta.get("machine", {})
	for k in mach.keys():
		lv += int(mach[k])
	lv += int(meta.get("best_floor", 0)) * 2
	return lv

func compute_combat_power() -> int:
	var p := 1200
	var eq_b := get_master_equip_bonuses()
	p += int(eq_b.get("ally_atk", 0)) * 280
	p += int(eq_b.get("castle_hp", 0)) * 45
	p += int(eq_b.get("ally_spd_pct", 0)) * 65
	p += int(eq_b.get("ult_charge_pct", 0)) * 55
	p += int(eq_b.get("thorns_poison", 0)) * 240
	p += int(round(float(eq_b.get("coin_per_sec", 0.0)) * 1800.0))
	p += (eq_b.get("evo_skills", []) as Array).size() * 2500

	var ht: Dictionary = meta.get("hero_talents", {})
	for nid in ht.keys():
		p += int(ht[nid]) * 380
	var ul: Dictionary = meta.get("unit_levels", {})
	var uu: Dictionary = meta.get("unlocked_units", {})
	for uid in ul.keys():
		if bool(uu.get(uid, false)):
			p += int(ul[uid]) * 260
	var gl: Dictionary = meta.get("gadget_levels", {})
	var ug: Dictionary = meta.get("unlocked_gadgets", {})
	for gid in gl.keys():
		if bool(ug.get(gid, false)):
			p += int(gl[gid]) * 190
	var mach: Dictionary = meta.get("machine", {})
	for mid in mach.keys():
		p += int(mach[mid]) * 320
	return p

func format_power(p: int) -> String:
	if p >= 10000:
		return "%.1fK" % (float(p) / 1000.0)
	return str(p)

func get_max_unlocked_stage() -> int:
	return clampi(int(meta.get("best_floor", 0)) + 1, 1, 6)

func get_stage_stars(stage_num: int) -> int:
	var ss: Dictionary = meta.get("stage_stars", {})
	return int(ss.get(str(stage_num), 0))

func record_stage_clear(stage_num: int, hp_ratio: float) -> int:
	var stars := 1
	if hp_ratio >= 0.80:
		stars = 3
	elif hp_ratio >= 0.40:
		stars = 2
	var ss: Dictionary = meta.get("stage_stars", {})
	var key := str(stage_num)
	if stars > int(ss.get(key, 0)):
		ss[key] = stars
		meta["stage_stars"] = ss
	if stage_num > int(meta.get("best_floor", 0)):
		meta["best_floor"] = stage_num
	save_meta()
	return stars

func is_stage_chest_claimed(stage_num: int, star_req: int) -> bool:
	var sc: Dictionary = meta.get("stage_chests_claimed", {})
	var key := "%d_%d" % [stage_num, star_req]
	return bool(sc.get(key, false))

func get_stage_chest_reward(stage_num: int, star_req: int) -> int:
	var base := 15 if star_req == 1 else (25 if star_req == 2 else 40)
	return base + (stage_num - 1) * 5

func claim_stage_chest(stage_num: int, star_req: int) -> int:
	if get_stage_stars(stage_num) < star_req:
		return 0
	if is_stage_chest_claimed(stage_num, star_req):
		return 0
	var sc: Dictionary = meta.get("stage_chests_claimed", {})
	sc["%d_%d" % [stage_num, star_req]] = true
	meta["stage_chests_claimed"] = sc
	var reward := get_stage_chest_reward(stage_num, star_req)
	meta["tokens"] = int(meta["tokens"]) + reward
	AudioManager.play_sfx("jackpot")
	save_meta()
	return reward

func sweep_stage(stage_num: int) -> Dictionary:
	var left := int(meta.get("sweep_left", 0))
	if left <= 0:
		return { "ok": false, "msg": "今日掃蕩次數已用盡！" }
	if get_stage_stars(stage_num) < 3:
		return { "ok": false, "msg": "需以 80% 以上血量達成 3★ 才能掃蕩！" }
	meta["sweep_left"] = left - 1
	var diff: Dictionary = GameData.config.get("difficulties", {}).get(str(meta.get("difficulty", "normal")), { "token_mult": 1.0 })
	var tokens := int(round(float(18 + stage_num * 6) * float(diff.get("token_mult", 1.0))))
	meta["tokens"] = int(meta["tokens"]) + tokens
	var dropped := {}
	if randf() < 0.38:
		var tier := 2 if stage_num >= 4 and randf() < 0.4 else 1
		dropped = grant_random_equip(tier)
	else:
		save_meta()
	AudioManager.play_sfx("jackpot")
	return { "ok": true, "tokens": tokens, "equip": dropped }

func auto_merge_all_equipment() -> int:
	var merged := 0
	var did_work := true
	while did_work:
		did_work = false
		var counts := {}
		for it in meta["equip_bag"]:
			var t := int(it.get("tier", 1))
			if t >= 4:
				continue
			var key := "%s|%d" % [str(it["def_id"]), t]
			counts[key] = int(counts.get(key, 0)) + 1
		for key in counts.keys():
			if int(counts[key]) >= 2:
				var parts: PackedStringArray = str(key).split("|")
				if merge_same_equipment(parts[0], int(parts[1])):
					merged += 1
					did_work = true
					break
	return merged

func can_evolve_recipe(rec: Dictionary) -> bool:
	var need: Array = rec.get("need", [])
	if need.size() < 2:
		return false
	var min_t: int = int(rec.get("min_tier", 2))
	var a_uid := -1
	var found_b := false
	for it in meta.get("equip_bag", []):
		if a_uid < 0 and str(it["def_id"]) == str(need[0]) and int(it["tier"]) >= min_t:
			a_uid = int(it["uid"])
		elif not found_b and str(it["def_id"]) == str(need[1]) and int(it["tier"]) >= min_t and int(it["uid"]) != a_uid:
			found_b = true
	return a_uid >= 0 and found_b

func has_mergeable_or_evolvable_equip() -> bool:
	var counts := {}
	for it in meta.get("equip_bag", []):
		var t := int(it.get("tier", 1))
		if t < 4:
			var key := "%s|%d" % [str(it["def_id"]), t]
			counts[key] = int(counts.get(key, 0)) + 1
			if int(counts[key]) >= 2:
				return true
	for rec in GameData.equip_evolutions:
		if can_evolve_recipe(rec):
			return true
	return false

func has_unclaimed_chest() -> bool:
	for st: int in range(1, 7):
		var stars := get_stage_stars(st)
		for req: int in [1, 2, 3]:
			if stars >= req and not is_stage_chest_claimed(st, req):
				return true
	return false

func has_affordable_talent() -> bool:
	var tok := int(meta.get("tokens", 0))
	for nid in GameData.hero_talents.keys():
		var n: Dictionary = GameData.hero_talents[nid]
		var cur_lv: int = int(meta["hero_talents"].get(nid, 0))
		if cur_lv < int(n.get("max_lv", 1)) and is_talent_prereq_met(nid) and tok >= get_talent_cost(nid):
			return true
	return false

func has_affordable_camp() -> bool:
	var tok := int(meta.get("tokens", 0))
	for uid in GameData.units.keys():
		var u: Dictionary = GameData.units[uid]
		if bool(u.get("summon_only", false)):
			continue
		if not bool(meta["unlocked_units"].get(uid, false)):
			if tok >= int(u.get("unlock_cost", 40)):
				return true
		else:
			var lv := int(meta["unit_levels"].get(uid, 1))
			if lv < 5 and tok >= 12 + (lv - 1) * 14:
				return true
	return false
