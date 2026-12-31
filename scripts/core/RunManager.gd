class_name RunManager
extends RefCounted
## Full Roguelite Expedition Run State Manager (Standard 6F / Endless / Daily Challenge)
## Persists wheel, castle HP, gold, gadget bonuses, map progression, shop, camp, and reward drafts.

var mode: String = "standard" # "standard" | "endless" | "daily"
var difficulty_id: String = "normal"
var seed_str: String = ""
var daily_key: String = ""

var rng: SeededRNG
var wheel: WheelEngine

var chapter_num: int = 1
var floor_num: int = 1
var max_floors: int = 10
var battles_won: int = 0
var castle_max_hp: int = 65
var castle_hp: int = 65
var gold: int = 26
var gadgets_bonus: Dictionary = {}

var current_node_type: String = "battle"
var map_choices: Array[Dictionary] = []
var reward_choices: Array[Dictionary] = []
var dropped_equip: Dictionary = {}
var pending_place_def_id: String = ""
var shop_stock: Array[Dictionary] = []
var shop_reroll_cost: int = 8
var last_earned_tokens: int = 0

func start_new_run(p_mode: String = "standard", p_chapter: int = 1) -> void:
	mode = p_mode
	difficulty_id = str(SaveManager.meta.get("difficulty", "normal"))
	chapter_num = clampi(p_chapter, 1, 6)
	if mode == "daily":
		var dt := Time.get_date_dict_from_system()
		daily_key = "%04d-%02d-%02d" % [dt["year"], dt["month"], dt["day"]]
		seed_str = "DAILY_" + daily_key
		max_floors = 10
	elif mode == "endless":
		daily_key = ""
		seed_str = "ENDLESS_%d" % Time.get_ticks_msec()
		max_floors = 999
	else:
		daily_key = ""
		seed_str = "STD_C%d_%d" % [chapter_num, Time.get_ticks_msec()]
		max_floors = 10

	rng = SeededRNG.new(seed_str)
	wheel = WheelEngine.new(seed_str)
	floor_num = 1
	battles_won = 0
	gadgets_bonus.clear()
	pending_place_def_id = ""
	dropped_equip = {}

	var eq_b := SaveManager.get_master_equip_bonuses()
	var attr_b := SaveManager.get_hero_attr_bonuses()
	var mach: Dictionary = SaveManager.meta.get("machine", {})
	castle_max_hp = int(GameData.config.get("base_castle_hp", 65)) + int(mach.get("castle_hp", 0)) * 12 + int(eq_b.get("castle_hp", 0)) + int(attr_b.get("castle_hp", 0))
	castle_hp = castle_max_hp
	gold = 26 + int(mach.get("coin_gen", 0)) * 2
	generate_floor_nodes()

func get_effective_battle_floor() -> int:
	if mode == "standard":
		return (chapter_num - 1) * 3 + floor_num
	return floor_num

func get_stage_label() -> String:
	if mode == "endless":
		return "無盡星塔 F%d" % floor_num
	if mode == "daily":
		return "每日挑戰 %d/10" % floor_num
	return "第 %d-%d 關（%d/10）" % [chapter_num, floor_num, floor_num]

func generate_floor_nodes() -> void:
	map_choices.clear()
	if mode != "endless" and floor_num >= max_floors:
		map_choices.append({ "type": "boss", "icon": "👑", "title": "第 %d-10 關・最終頭目戰" % chapter_num, "desc": "本章霸主鎮守！擊破即通關並結算本章 3★ 評等！" })
		return
	if mode == "endless" and floor_num % 10 == 0:
		map_choices.append({ "type": "boss", "icon": "👑", "title": "無盡頭目戰 (F%d)" % floor_num, "desc": "十層霸主降臨！擊破必掉精良主人裝備！" })
		return

	if floor_num == 1:
		map_choices.append({ "type": "battle", "icon": "⚔️", "title": "前哨遭遇戰 (%d-1)" % chapter_num, "desc": "展開本章 10 小關遠征！戰後三選一擴充輪盤兵團" })
	elif floor_num == 5 or (mode == "endless" and floor_num % 10 == 5):
		map_choices.append({ "type": "elite", "icon": "💀", "title": "中段菁英強襲 (%d-%d)" % [chapter_num, floor_num], "desc": "中段強敵守關！必掉主人裝備＋豐厚經驗與金幣" })
	elif floor_num in [3, 9]:
		map_choices.append({ "type": "elite", "icon": "💀", "title": "高危菁英戰", "desc": "雙波菁英強敵！必掉主人裝備與大量經驗" })
		map_choices.append({ "type": "camp", "icon": "🔥", "title": "前線營火", "desc": "主城修復 35% HP 或為輪盤格子免費附魔" })
	elif floor_num in [2, 6, 8]:
		map_choices.append({ "type": "battle", "icon": "⚔️", "title": "軍團遭遇戰", "desc": "穩健推進並累積經驗、金幣與輪盤兵格" })
		map_choices.append({ "type": "shop", "icon": "🛒", "title": "星運黑市商店", "desc": "消耗金幣購買新兵格、魔導具充能與附魔" })
	else:
		map_choices.append({ "type": "battle", "icon": "⚔️", "title": "荒野遭遇戰", "desc": "穩定推進小關卡並強化輪盤陣容" })
		map_choices.append({ "type": "elite", "icon": "💀", "title": "精銳突襲戰", "desc": "高風險高回報！必掉主人裝備＋額外經驗" })

func sync_after_battle(engine: ATBBattleEngine, victory: bool) -> void:
	castle_hp = engine.castle_hp
	gold = engine.gold
	if victory:
		battles_won += 1
		var hp_ratio: float = float(castle_hp) / float(maxi(1, castle_max_hp))
		if mode == "standard" and floor_num >= max_floors:
			SaveManager.record_stage_clear(chapter_num, hp_ratio)
		var xp_base := 22 + chapter_num * 8 + floor_num * 3 + (14 if current_node_type == "elite" else (35 if current_node_type == "boss" else 0))
		SaveManager.add_hero_xp(xp_base)
		dropped_equip = {}
		var drop_chance := 1.0 if current_node_type in ["elite", "boss"] else 0.30
		if rng.next_float() <= drop_chance:
			var tier := 2 if current_node_type == "boss" else (2 if current_node_type == "elite" and rng.next_float() < 0.4 else 1)
			dropped_equip = SaveManager.grant_random_equip(tier)
		_generate_reward_choices()

func _generate_reward_choices() -> void:
	reward_choices.clear()
	var pool: Array[String] = []
	for uid in GameData.units.keys():
		if bool(GameData.units[uid].get("summon_only", false)):
			continue
		if bool(SaveManager.meta["unlocked_units"].get(uid, true)):
			pool.append(uid)
	pool.append_array(["lucky_train", "war_horn", "supply_crate"])

	var picked: Array[String] = []
	for _i in range(3):
		if pool.is_empty():
			break
		var idx := rng.next_int(0, pool.size() - 1)
		var def_id: String = pool[idx]
		pool.remove_at(idx)
		picked.append(def_id)
		var title := str(GameData.units[def_id]["name"]) if GameData.units.has(def_id) else _special_name(def_id)
		var desc := "置入輪盤或直接升級現有格子 (+25% 戰力)"
		reward_choices.append({ "def_id": def_id, "title": title, "desc": desc })

func _special_name(def_id: String) -> String:
	match def_id:
		"lucky_train": return "⭐送燈列車"
		"war_horn": return "📯戰爭號角"
		"supply_crate": return "🪙金幣補給箱"
		_: return def_id

func place_or_upgrade_slot(slot_idx: int, def_id: String) -> String:
	if slot_idx < 0 or slot_idx >= wheel.slots.size():
		return ""
	var s: Dictionary = wheel.slots[slot_idx]
	if s["def_id"] == def_id:
		s["level"] = mini(3, int(s["level"]) + 1)
		AudioManager.play_sfx("jackpot")
		return "升級 #%d 格至 Lv.%d！" % [slot_idx + 1, int(s["level"])]
	if s["def_id"] == "hero_art":
		return "無法覆蓋主角固有技格！"
	s["def_id"] = def_id
	s["level"] = 1
	s["frozen"] = false
	s["saved_def_id"] = ""
	AudioManager.play_sfx("summon")
	return "已將 #%d 格改裝完成！" % [slot_idx + 1]

func advance_floor() -> bool:
	if mode != "endless" and floor_num >= max_floors:
		return false
	floor_num += 1
	generate_floor_nodes()
	return true

func build_shop_stock() -> void:
	shop_stock.clear()
	shop_reroll_cost = 8
	var unlocked_u: Array[String] = []
	for uid in GameData.units.keys():
		if not bool(GameData.units[uid].get("summon_only", false)) and bool(SaveManager.meta["unlocked_units"].get(uid, true)):
			unlocked_u.append(uid)
	for _i in range(2):
		if unlocked_u.is_empty():
			break
		var uid: String = rng.pick(unlocked_u)
		shop_stock.append({ "kind": "slot", "def_id": uid, "name": "兵格：%s" % str(GameData.units[uid]["name"]), "price": 14, "sold": false })
	var eq_g: Array = SaveManager.meta.get("equipped_gadgets", ["step_fwd", "hi_lo"])
	if not eq_g.is_empty():
		var gid: String = str(rng.pick(eq_g))
		var gname: String = str(GameData.gadgets.get(gid, {}).get("name", gid))
		var gprice: int = int(GameData.gadgets.get(gid, {}).get("shop_price", 12))
		shop_stock.append({ "kind": "gadget", "gid": gid, "name": "魔導充能：%s +1" % gname, "price": gprice, "sold": false })
	shop_stock.append({ "kind": "enchant", "enchant": "magnet", "name": "🧲 磁吸附魔（隨機兵格 x3 權重）", "price": 12, "sold": false })
	shop_stock.append({ "kind": "heal", "amount": 25, "name": "🏰 緊急修繕（主城 +25 HP）", "price": 10, "sold": false })

func buy_shop_item(idx: int) -> Dictionary:
	if idx < 0 or idx >= shop_stock.size():
		return { "ok": false, "msg": "無效商品" }
	var it: Dictionary = shop_stock[idx]
	if bool(it["sold"]):
		return { "ok": false, "msg": "已售罄" }
	var price := int(it["price"])
	if gold < price:
		AudioManager.play_sfx("fail")
		return { "ok": false, "msg": "金幣不足！" }
	gold -= price
	it["sold"] = true
	AudioManager.play_sfx("coin")
	match str(it["kind"]):
		"slot":
			pending_place_def_id = str(it["def_id"])
			return { "ok": true, "need_place": true, "msg": "請選擇要替換或升級的輪盤格子！" }
		"gadget":
			var gid := str(it["gid"])
			gadgets_bonus[gid] = int(gadgets_bonus.get(gid, 0)) + 1
			return { "ok": true, "msg": "已永久追加本局【%s】次數 +1！" % str(it["name"]) }
		"enchant":
			var cands: Array[int] = []
			for i in range(16):
				if wheel.slots[i]["enchant"] != "magnet" and wheel.slots[i]["def_id"] != "blank_gear":
					cands.append(i)
			if not cands.is_empty():
				var pick_i: int = rng.pick(cands)
				wheel.slots[pick_i]["enchant"] = "magnet"
			return { "ok": true, "msg": "已為輪盤注入磁吸附魔！" }
		"heal":
			castle_hp = mini(castle_max_hp, castle_hp + int(it["amount"]))
			return { "ok": true, "msg": "主城修復完成！" }
	return { "ok": true, "msg": "購買完成" }

func camp_heal() -> String:
	var heal := int(round(float(castle_max_hp) * 0.35))
	castle_hp = mini(castle_max_hp, castle_hp + heal)
	AudioManager.play_sfx("summon")
	return "🔥 營火休整！主城恢復 +%d HP（%d/%d）" % [heal, castle_hp, castle_max_hp]

func camp_enchant_random() -> String:
	var cands: Array[int] = []
	for i in range(16):
		if wheel.slots[i]["def_id"] != "blank_gear" and wheel.slots[i]["enchant"].is_empty():
			cands.append(i)
	if cands.is_empty():
		gold += 12
		AudioManager.play_sfx("coin")
		return "🔥 輪盤已滿附魔，改贈 +12 金幣！"
	var idx: int = rng.pick(cands)
	wheel.slots[idx]["enchant"] = "magnet"
	AudioManager.play_sfx("jackpot")
	return "🔥 營火祝福！#%d 格獲得【🧲磁吸】附魔！" % [idx + 1]

func finish_run(won: bool) -> int:
	last_earned_tokens = SaveManager.settle_run(mode, floor_num, battles_won, won, daily_key)
	AudioManager.play_sfx("jackpot" if won else "fail")
	return last_earned_tokens
