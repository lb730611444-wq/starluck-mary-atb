class_name ATBBattleEngine
extends Node
## Complete Real-Time ATB Battle Engine (Decoupled from UI via Signals)
## Integrates SaveManager (Hero Talent Tree, Master Equipment + Evo ATB, 8 Gadgets, Unit Levels, Machine),
## RunManager persistent wheel/HP/gold, AudioManager retro SFX + mobile haptics.

signal state_changed()
signal battle_log(message: String)
signal vfx_requested(vfx_type: String, payload: Dictionary)
signal action_fx(fx: Dictionary)
signal battle_ended(victory: bool)

var wheel: WheelEngine
var rng: SeededRNG

var floor_num: int = 1
var node_type: String = "battle" # "battle" | "elite" | "boss"
var difficulty_id: String = "normal"
var hero_branch: String = "base" # "base" | "sword" | "dragon" | "meteor"
var bet_cat: String = "front"

var battle_active: bool = false
var paused: bool = false
var spinning: bool = false
var speed_mult: float = 1.0
var enemy_freeze_timer: float = 0.0

var castle_hp: int = 65
var castle_max_hp: int = 65
var gold: int = 28
var fever: int = 0
var coin_frac: float = 0.0
var coin_per_sec: float = 1.6
var poison_timer: float = 0.0

var hero_atb: float = 0.0
var master_atb: float = 0.0
var equip_bonuses: Dictionary = {}

var army_cap: int = 5
var army: Array = []
var waves: Array = []
var wave_idx: int = 0
var enemies: Array = []
var target_idx: int = 0
var next_uid: int = 1

var gadgets: Dictionary = {}
var banner_text: String = "開戰！投幣直接召喚，善用魔導具與主角奧義！"

func start_battle(
	p_floor: int = 1,
	p_diff: String = "normal",
	p_branch: String = "",
	seed_str: String = "",
	p_wheel: WheelEngine = null,
	p_castle_hp: int = -1,
	p_castle_max_hp: int = -1,
	p_gold: int = -1,
	p_node_type: String = "battle",
	p_gadgets_bonus: Dictionary = {}
) -> void:
	floor_num = p_floor
	difficulty_id = p_diff
	node_type = p_node_type
	hero_branch = p_branch if not p_branch.is_empty() else SaveManager.get_active_hero_branch()
	rng = SeededRNG.new(seed_str)
	wheel = p_wheel if p_wheel != null else WheelEngine.new(seed_str)
	wheel.spin_count = 0
	wheel.clear_all_hazards()

	equip_bonuses = SaveManager.get_master_equip_bonuses()
	var attr_b := SaveManager.get_hero_attr_bonuses()
	equip_bonuses["ally_atk"] = int(equip_bonuses.get("ally_atk", 0)) + int(attr_b.get("ally_atk", 0))
	equip_bonuses["ally_spd_pct"] = int(equip_bonuses.get("ally_spd_pct", 0)) + int(attr_b.get("ally_spd_pct", 0))
	equip_bonuses["ult_charge_pct"] = int(equip_bonuses.get("ult_charge_pct", 0)) + int(attr_b.get("ult_charge_pct", 0))
	equip_bonuses["castle_hp"] = int(equip_bonuses.get("castle_hp", 0)) + int(attr_b.get("castle_hp", 0))
	equip_bonuses["coin_per_sec"] = float(equip_bonuses.get("coin_per_sec", 0.0)) + float(attr_b.get("coin_per_sec", 0.0))
	equip_bonuses["hero_dmg_pct"] = int(attr_b.get("hero_dmg_pct", 0))
	equip_bonuses["ally_hp_pct"] = int(attr_b.get("ally_hp_pct", 0))

	var mach: Dictionary = SaveManager.meta.get("machine", {})
	var base_mhp := int(GameData.config.get("base_castle_hp", 65)) + int(mach.get("castle_hp", 0)) * 12 + int(equip_bonuses.get("castle_hp", 0))
	castle_max_hp = p_castle_max_hp if p_castle_max_hp > 0 else base_mhp
	castle_hp = p_castle_hp if p_castle_hp > 0 else castle_max_hp
	gold = p_gold if p_gold >= 0 else (26 + int(mach.get("coin_gen", 0)) * 2)

	fever = 0
	coin_frac = 0.0
	hero_atb = 35.0
	master_atb = 0.0
	coin_per_sec = float(GameData.config.get("base_coin_per_sec", 1.6)) + float(mach.get("coin_gen", 0)) * 0.22 + float(equip_bonuses.get("coin_per_sec", 0.0))
	army_cap = 5 + int(mach.get("army_cap", 0))
	enemy_freeze_timer = 0.0
	battle_active = true
	paused = false
	spinning = false

	army.clear()
	_init_gadgets(p_gadgets_bonus)
	waves = _build_waves(floor_num, node_type)
	wave_idx = 0
	enemies = waves[0]
	target_idx = 0
	banner_text = "F%d Wave 1/%d 開戰！按完直接召喚不等待！" % [floor_num, waves.size()]
	AudioManager.play_sfx("summon")
	emit_signal("battle_log", "⚔️ 第 %d 層（%s）開戰，共 %d 波！" % [floor_num, node_type.to_upper(), waves.size()])
	emit_signal("state_changed")

func stop_battle() -> void:
	battle_active = false
	paused = true
	spinning = false

func _init_gadgets(extra_bonus: Dictionary = {}) -> void:
	gadgets.clear()
	var g_lvs: Dictionary = SaveManager.meta.get("gadget_levels", {})
	var g_unl: Dictionary = SaveManager.meta.get("unlocked_gadgets", {})
	var eq_list: Array = SaveManager.meta.get("equipped_gadgets", [])
	var nudge_lv: int = int(SaveManager.meta.get("machine", {}).get("nudge_kit", 0))
	for gid in eq_list:
		var gstr := str(gid)
		if not GameData.gadgets.has(gstr) or not bool(g_unl.get(gstr, false)):
			continue
		var base_c := int(GameData.gadgets[gstr].get("base_charges", 1))
		var lv_bonus := maxi(0, int(g_lvs.get(gstr, 1)) - 1)
		var mach_bonus := nudge_lv if gstr in ["step_fwd", "step_back"] else 0
		gadgets[gstr] = base_c + lv_bonus + mach_bonus + int(extra_bonus.get(gstr, 0))

func _spawn_enemy(def_id: String, scale: float = 1.0) -> Dictionary:
	var def: Dictionary = GameData.enemies.get(def_id, {})
	var diff: Dictionary = GameData.config.get("difficulties", {}).get(difficulty_id, { "hp_mult": 1.0, "dmg_mult": 1.0, "spd_mult": 1.0 })
	var f_scale := 1.0 + maxf(0.0, float(floor_num - 1)) * 0.16
	var mhp := int(round(float(def.get("hp", 50)) * scale * f_scale * float(diff.get("hp_mult", 1.0))))
	return {
		"def_id": def_id,
		"name": str(def.get("name", def_id)),
		"hp": mhp,
		"max_hp": mhp,
		"shield": 0,
		"poison": 0,
		"reflect": 0,
		"spd": float(def.get("spd", 1.0)) * float(diff.get("spd_mult", 1.0)),
		"dmg_mult": f_scale * float(diff.get("dmg_mult", 1.0)),
		"atb": float(rng.next_int(10, 35)),
		"step": 0,
		"dist": 2,
		"bounty": int(def.get("bounty", 8)),
		"has_rage": bool(def.get("has_rage", false)),
		"rage": 0.0,
		"pattern": def.get("pattern", [])
	}

func _build_waves(f: int, ntype: String) -> Array:
	if ntype == "boss" or f % 6 == 0:
		return [
			[_spawn_enemy("thorn_golem", 0.9), _spawn_enemy("frost_lich", 0.95)],
			[_spawn_enemy("boss_citadel", 1.0), _spawn_enemy("gold_taxman", 0.95)]
		]
	if ntype == "elite" or f % 3 == 0:
		return [
			[_spawn_enemy("frost_lich", 0.95), _spawn_enemy("gold_taxman", 0.95)],
			[_spawn_enemy("elite_warden", 1.0), _spawn_enemy("orc_sapper", 0.9)]
		]
	return [
		[_spawn_enemy("goblin_squad", 0.9), _spawn_enemy("goblin_squad", 0.85)],
		[_spawn_enemy("orc_sapper", 0.95), _spawn_enemy("gold_taxman", 0.85)]
	]

func get_current_spin_cost() -> int:
	return wheel.get_spin_cost(int(GameData.config.get("base_spin_cost", 7)), int(equip_bonuses.get("spin_discount", 0)))

func _process(delta: float) -> void:
	if not battle_active or paused or enemies.is_empty() or castle_hp <= 0:
		return
	var dt := delta * speed_mult
	var dirty := false

	coin_frac += coin_per_sec * dt
	if coin_frac >= 1.0:
		var g := int(floor(coin_frac))
		coin_frac -= g
		gold += g
		dirty = true

	# Master Evolved Equipment ATB Bar
	var evo_skills: Array = equip_bonuses.get("evo_skills", [])
	if not evo_skills.is_empty():
		master_atb += 14.0 * dt
		if master_atb >= 100.0:
			master_atb -= 100.0
			_trigger_master_evo_skills(evo_skills)
			dirty = true

	poison_timer += dt
	if poison_timer >= 2.8:
		poison_timer = 0.0
		for i: int in range(enemies.size()):
			var en: Dictionary = enemies[i]
			if en["hp"] > 0 and en["poison"] > 0:
				_damage_enemy(i, en["poison"], true)
				en["poison"] = maxi(0, en["poison"] - 1)
				dirty = true

	var spd_bonus := 1.0 + float(equip_bonuses.get("ally_spd_pct", 0)) / 100.0

	# Hero Commander Live Normal Attack ATB
	if not _all_enemies_dead():
		hero_atb += 44.0 * spd_bonus * dt
		if hero_atb >= 100.0:
			hero_atb -= 100.0
			_execute_hero_normal_attack()
			dirty = true

	for u in army.duplicate():
		if u["hp"] <= 0:
			continue
		if _all_enemies_dead():
			break
		u["atb"] += float(u["spd"]) * spd_bonus * 29.0 * dt
		if u["atb"] >= 100.0:
			u["atb"] -= 100.0
			_execute_ally_action(u)
			dirty = true

	if _check_wave_or_win():
		return

	if enemy_freeze_timer > 0.0:
		enemy_freeze_timer = maxf(0.0, enemy_freeze_timer - dt)
		if enemy_freeze_timer == 0.0:
			dirty = true
	else:
		for en in enemies:
			if en["hp"] <= 0:
				continue
			en["atb"] += float(en["spd"]) * 28.0 * dt
			if en["atb"] >= 100.0:
				en["atb"] -= 100.0
				_execute_enemy_action(en)
				dirty = true
				if castle_hp <= 0:
					stop_battle()
					AudioManager.play_sfx("fail")
					emit_signal("state_changed")
					emit_signal("battle_ended", false)
					return

	if dirty:
		emit_signal("state_changed")

func _execute_hero_normal_attack() -> void:
	if _all_enemies_dead():
		return
	fever = mini(100, fever + 5)
	var ht: Dictionary = SaveManager.meta.get("hero_talents", {})
	var root_lv: int = maxi(1, int(ht.get("root", 1)))
	var str_mult: float = 1.0 + float(equip_bonuses.get("hero_dmg_pct", 0)) / 100.0
	var base_dmg: int = int(round(float(7 + root_lv * 2 + int(equip_bonuses.get("ally_atk", 0))) * str_mult))
	var ti := get_alive_target_idx(false)

	match hero_branch:
		"sword":
			var dmg := base_dmg + int(ht.get("sword_1", 0)) * 2
			emit_signal("action_fx", { "type": "hero_attack", "branch": "sword", "target_idx": ti })
			_damage_enemy(ti, dmg)
		"dragon":
			var dmg := base_dmg + int(ht.get("dragon_1", 0))
			emit_signal("action_fx", { "type": "hero_attack", "branch": "dragon", "target_idx": ti })
			_damage_enemy(ti, dmg)
			if not army.is_empty() and bool(army[0]["has_ult"]):
				army[0]["ult"] = minf(100.0, float(army[0]["ult"]) + 8.0)
		"meteor":
			var splash_dmg := maxi(4, int(round(float(base_dmg) * 0.72)))
			emit_signal("action_fx", { "type": "hero_attack", "branch": "meteor", "target_idx": ti })
			var hit_cnt := 0
			for i: int in range(enemies.size()):
				if enemies[i]["hp"] > 0 and hit_cnt < 2:
					_damage_enemy(i, splash_dmg)
					hit_cnt += 1
		_:
			emit_signal("action_fx", { "type": "hero_attack", "branch": "base", "target_idx": ti })
			_damage_enemy(ti, base_dmg)

func _trigger_master_evo_skills(skills: Array) -> void:
	for sk in skills:
		match str(sk):
			"skyfire":
				for i: int in range(enemies.size()):
					if enemies[i]["hp"] > 0:
						_damage_enemy(i, 16, true)
				emit_signal("vfx_requested", "burst", { "color": Color(1.0, 0.45, 0.15) })
				emit_signal("battle_log", "🔥 超進化武技【焚天指揮劍】全體 16 貫穿傷害！")
			"aegis":
				for u in army:
					u["shield"] += 12
				castle_hp = mini(castle_max_hp, castle_hp + 6)
				emit_signal("battle_log", "🛡️ 超進化防具【永恆神盾甲】全軍 +12 護盾 & 主城 +6 HP！")
			"tax":
				gold += 6
				emit_signal("vfx_requested", "float_text", { "text": "+🪙6 帝王稅", "zone": "mid", "color": Color(1.0, 0.85, 0.2) })
				emit_signal("battle_log", "👑 超進化權杖【貪婪帝王】自動徵收 +6 金幣！")
			"plague_det":
				for i: int in range(enemies.size()):
					if enemies[i]["hp"] > 0 and enemies[i]["poison"] > 0:
						_damage_enemy(i, int(enemies[i]["poison"]) * 3, true)
				emit_signal("battle_log", "☠️ 超進化戰衣【劇毒引爆】全敵中毒 3 倍引爆！")
	AudioManager.play_sfx("ult")

func _all_enemies_dead() -> bool:
	for e in enemies:
		if e["hp"] > 0:
			return false
	return true

func _check_wave_or_win() -> bool:
	if not battle_active or not _all_enemies_dead():
		return false
	if wave_idx + 1 < waves.size():
		wave_idx += 1
		enemies = waves[wave_idx]
		target_idx = 0
		banner_text = "🚨 敵軍增援！Wave %d/%d 壓境！" % [wave_idx + 1, waves.size()]
		AudioManager.play_sfx("ult")
		emit_signal("battle_log", banner_text)
		emit_signal("state_changed")
		return false
	stop_battle()
	AudioManager.play_sfx("jackpot")
	emit_signal("battle_log", "🏆 第 %d 層全波次擊破！" % floor_num)
	emit_signal("state_changed")
	emit_signal("battle_ended", true)
	return true

func get_alive_target_idx(lowest_hp: bool = false) -> int:
	var best := -1
	for i in range(enemies.size()):
		if enemies[i]["hp"] <= 0:
			continue
		if not lowest_hp and i == target_idx:
			return i
		if best == -1 or (lowest_hp and enemies[i]["hp"] < enemies[best]["hp"]):
			best = i
	return best if best >= 0 else 0

func _damage_enemy(idx: int, dmg: int, pierce: bool = false) -> void:
	if idx < 0 or idx >= enemies.size():
		return
	var en: Dictionary = enemies[idx]
	if en["hp"] <= 0:
		return
	var rem := dmg
	if not pierce and en["shield"] > 0:
		var blk := mini(en["shield"], rem)
		en["shield"] -= blk
		rem -= blk
	en["hp"] = maxi(0, en["hp"] - rem)
	if rem > 0:
		AudioManager.play_sfx("hit")
		emit_signal("action_fx", { "type": "enemy_hit", "enemy_idx": idx, "dmg": rem, "pierce": pierce })
	if en["reflect"] > 0 and not army.is_empty() and not pierce:
		_damage_ally(army[0], en["reflect"])
	if en["hp"] <= 0:
		gold += int(en["bounty"])
		var kb := int(equip_bonuses.get("kill_ult_boost", 0))
		if kb > 0:
			for u in army:
				if u["has_ult"]:
					u["ult"] = minf(100.0, float(u["ult"]) + float(kb))
		AudioManager.play_sfx("coin")
		emit_signal("vfx_requested", "float_text", { "text": "+🪙%d" % en["bounty"], "zone": "enemy", "color": Color(1.0, 0.85, 0.2) })
		emit_signal("battle_log", "💰 擊殺【%s】掉落 +%d 金幣！" % [en["name"], en["bounty"]])

func _damage_ally(u: Dictionary, raw_dmg: int) -> void:
	var dmg := raw_dmg
	if u["shield"] > 0:
		var blk := mini(u["shield"], dmg)
		u["shield"] -= blk
		dmg -= blk
	u["hp"] -= dmg
	if u["has_ult"]:
		var u_mult := 1.0 + float(equip_bonuses.get("ult_charge_pct", 0)) / 100.0
		u["ult"] = minf(100.0, float(u["ult"]) + 20.0 * u_mult)
	if dmg > 0:
		emit_signal("action_fx", { "type": "ally_hit", "uid": int(u["uid"]), "dmg": dmg })
	if u["hp"] <= 0:
		army.erase(u)
		emit_signal("battle_log", "💨 我方【%s】陣亡！" % u["name"])

func _execute_ally_action(u: Dictionary) -> void:
	var def: Dictionary = GameData.units.get(u["unit_id"], {})
	if u["has_ult"] and float(u["ult"]) >= 100.0:
		u["ult"] = 0.0
		var bd := maxi(8, int(u["atk"]))
		banner_text = "⚡ 必殺技！【%s】發動【%s】！" % [u["name"], str(def.get("ult_name", "必殺"))]
		AudioManager.play_sfx("ult")
		emit_signal("battle_log", banner_text)
		emit_signal("vfx_requested", "burst", { "color": Color(1.0, 0.78, 0.2) })
		emit_signal("action_fx", { "type": "ally_attack", "uid": int(u["uid"]), "unit_id": str(u["unit_id"]), "target_idx": get_alive_target_idx(false), "ult": true })
		for i: int in range(enemies.size()):
			if enemies[i]["hp"] > 0:
				_damage_enemy(i, int(round(bd * 2.3)))
		return

	if u["has_ult"]:
		var u_mult := 1.0 + float(equip_bonuses.get("ult_charge_pct", 0)) / 100.0
		u["ult"] = minf(100.0, float(u["ult"]) + 36.0 * u_mult)
	if int(u["heal"]) > 0:
		for x in army:
			if x["hp"] < x["max_hp"]:
				x["hp"] = mini(x["max_hp"], x["hp"] + int(u["heal"]))
				emit_signal("action_fx", { "type": "ally_heal", "uid": int(x["uid"]) })
				break
	if int(u["atk"]) > 0:
		if bool(def.get("aoe_atk", false)):
			var first_ti := get_alive_target_idx(false)
			emit_signal("action_fx", { "type": "ally_attack", "uid": int(u["uid"]), "unit_id": str(u["unit_id"]), "target_idx": first_ti, "ult": false })
			for i: int in range(enemies.size()):
				if enemies[i]["hp"] > 0:
					_damage_enemy(i, int(u["atk"]))
		else:
			var ti := get_alive_target_idx(bool(def.get("target_lowest", false)))
			emit_signal("action_fx", { "type": "ally_attack", "uid": int(u["uid"]), "unit_id": str(u["unit_id"]), "target_idx": ti, "ult": false })
			_damage_enemy(ti, int(u["atk"]))
			if int(u["poison"]) > 0 and ti < enemies.size() and enemies[ti]["hp"] > 0:
				enemies[ti]["poison"] += int(u["poison"])

func _execute_enemy_action(en: Dictionary) -> void:
	en["shield"] = 0
	en["reflect"] = 0
	var has_front := false
	for u in army:
		if u["cat"] == "front":
			has_front = true
			break
	if en["dist"] > (1 if has_front else 0):
		en["dist"] -= 1
	var mult: float = float(en["dmg_mult"])

	if bool(en["has_rage"]):
		if float(en["rage"]) >= 100.0:
			en["rage"] = 0.0
			wheel.plant_bombs(1)
			var rd := int(round(14.0 * mult))
			for u in army.duplicate():
				_damage_ally(u, rd)
			if army.is_empty():
				castle_hp = maxi(0, castle_hp - rd)
			AudioManager.play_sfx("fail")
			emit_signal("vfx_requested", "shake", {})
			banner_text = "💀 狂暴必殺！【%s】轟炸並塞入炸彈！" % en["name"]
			emit_signal("battle_log", banner_text)
			return
		en["rage"] = minf(100.0, float(en["rage"]) + 35.0)

	var pat: Array = en["pattern"]
	if pat.is_empty():
		return
	var intent: Dictionary = pat[int(en["step"]) % pat.size()]
	en["step"] += 1
	var itype: String = str(intent.get("type", "attack"))
	var val := int(round(float(intent.get("val", 10)) * mult))

	match itype:
		"plant_bomb":
			wheel.plant_bombs(int(intent.get("count", 1)))
			_enemy_hit(en, val)
		"freeze_slot":
			wheel.freeze_random_slots(1)
			emit_signal("vfx_requested", "float_text", { "text": "❄️ 冰封轉盤!", "zone": "mid", "color": Color(0.45, 0.85, 1.0) })
			_enemy_hit(en, val)
		"tax_steal":
			var st := mini(gold, int(intent.get("steal", 3)))
			gold -= st
			emit_signal("vfx_requested", "float_text", { "text": "-🪙%d" % st, "zone": "mid", "color": Color(1.0, 0.8, 0.2) })
			_enemy_hit(en, val)
		"reflect_shield":
			en["shield"] += int(round(float(intent.get("shield", 14)) * mult))
			en["reflect"] = int(intent.get("reflect", 4))
			_enemy_hit(en, val)
		"aoe":
			if army.is_empty():
				castle_hp = maxi(0, castle_hp - val)
			else:
				for u in army.duplicate():
					_damage_ally(u, val)
		"summon_charge":
			if enemies.size() < 3:
				enemies.append(_spawn_enemy("orc_sapper", 0.85))
				emit_signal("battle_log", "👑 頭目召喚了【獸人爆破兵】增援！")
		_:
			if itype == "shield_attack":
				en["shield"] += int(round(float(intent.get("shield", 10)) * mult))
			_enemy_hit(en, val)

func _enemy_hit(en: Dictionary, dmg: int) -> void:
	var ei := enemies.find(en)
	var tp := int(equip_bonuses.get("thorns_poison", 0))
	if tp > 0 and en["hp"] > 0:
		en["poison"] += tp
	if not army.is_empty():
		var target: Dictionary = army[0]
		for u in army:
			if u["cat"] == "front":
				target = u
				break
		emit_signal("action_fx", { "type": "enemy_attack", "enemy_idx": ei, "def_id": str(en["def_id"]), "target_uid": int(target["uid"]), "castle": false })
		_damage_ally(target, dmg)
	else:
		var cdmg := int(round(float(dmg) * (1.5 if en["dist"] == 0 else 1.0)))
		castle_hp = maxi(0, castle_hp - cdmg)
		fever = mini(100, fever + 14)
		AudioManager.play_sfx("fail")
		emit_signal("action_fx", { "type": "enemy_attack", "enemy_idx": ei, "def_id": str(en["def_id"]), "castle": true })
		emit_signal("vfx_requested", "shake", {})
		emit_signal("vfx_requested", "float_text", { "text": "🏰-%d" % cdmg, "zone": "ally", "color": Color(1.0, 0.25, 0.25) })

func summon_unit(unit_id: String, eff_lv: int = 1, star: int = 1, bet_boost: bool = false, adj: Dictionary = {}) -> void:
	var def: Dictionary = GameData.units.get(unit_id, {})
	if def.is_empty():
		return
	var meta_lv: int = int(SaveManager.meta.get("unit_levels", {}).get(unit_id, 1))
	var sm := 1.85 if star == 2 else 1.0
	var lvb := 1.0 + float(eff_lv - 1) * 0.25 + float(meta_lv - 1) * 0.14
	var bm := 1.25 if bet_boost else 1.0
	var hp_bonus_m := 1.0 + float(equip_bonuses.get("ally_hp_pct", 0)) / 100.0
	var mhp := int(round(float(def.get("base_hp", 20)) * lvb * sm * bm * hp_bonus_m))
	var atk := int(round(float(def.get("base_atk", 5)) * lvb * sm * bm)) + int(equip_bonuses.get("ally_atk", 0))
	var heal := int(round(float(def.get("base_heal", 0)) * lvb * sm * bm))
	var has_ult := bool(def.get("always_ult", false)) or star >= 2 or eff_lv >= 2 or meta_lv >= 3

	if army.size() >= army_cap:
		for u in army:
			u["hp"] = mini(u["max_hp"], u["hp"] + 6)
			if u["has_ult"]:
				u["ult"] = minf(100.0, float(u["ult"]) + 20.0)
		AudioManager.play_sfx("coin")
		return

	var unit := {
		"uid": next_uid,
		"unit_id": unit_id,
		"name": str(def.get("name", unit_id)),
		"cat": str(def.get("cat", "front")),
		"star": star,
		"hp": mhp,
		"max_hp": mhp,
		"shield": int(adj.get("shield_bonus", 0)),
		"atk": atk,
		"heal": heal,
		"poison": int(def.get("base_poison", 0)),
		"spd": float(def.get("spd", 1.0)),
		"atb": minf(95.0, (60.0 if bet_boost else 20.0) + float(adj.get("atb_bonus", 0))),
		"has_ult": has_ult,
		"ult": 20.0 if has_ult else 0.0
	}
	next_uid += 1
	army.append(unit)
	army.sort_custom(func(a, b): return (0 if a["cat"] == "front" else 1) < (0 if b["cat"] == "front" else 1))
	AudioManager.play_sfx("summon")
	emit_signal("action_fx", { "type": "summon", "uid": int(unit["uid"]) })

func cast_hero_art(power_mult: float = 1.0) -> void:
	fever = mini(100, fever + 16)
	var ht: Dictionary = SaveManager.meta.get("hero_talents", {})
	var root_lv: int = maxi(1, int(ht.get("root", 1)))
	var str_mult := 1.0 + float(equip_bonuses.get("hero_dmg_pct", 0)) / 100.0
	var mult := (1.0 + float(root_lv - 1) * 0.22) * power_mult * str_mult
	AudioManager.play_sfx("hero_ult")
	match hero_branch:
		"sword":
			var slashes := 6 + int(ht.get("sword_1", 0)) + int(ht.get("sword_3", 0)) * 2
			var done := 0
			var sword_hits: Array[Dictionary] = []
			var lifesteal_lv := int(ht.get("sword_2c", 0))
			var fin_bonus := 2.4 + float(int(ht.get("sword_3", 0))) * 0.35
			while done < slashes and not _all_enemies_dead():
				done += 1
				var ti := get_alive_target_idx(true)
				var was_alive: bool = int(enemies[ti]["hp"]) > 0
				var is_fin := (done == slashes)
				var dmg := int(round((13.0 + int(ht.get("sword_2", 0)) * 3.0) * mult * (fin_bonus if is_fin else 1.0)))
				_damage_enemy(ti, dmg, is_fin)
				var killed: bool = was_alive and int(enemies[ti]["hp"]) <= 0
				sword_hits.append({ "target_idx": ti, "dmg": dmg, "finisher": is_fin, "kill": killed })
				if killed:
					slashes += 2
					gold += 4
					if lifesteal_lv > 0:
						castle_hp = mini(castle_max_hp, castle_hp + lifesteal_lv * 4)
			if not sword_hits.is_empty():
				sword_hits[sword_hits.size() - 1]["finisher"] = true
			for u in army:
				u["atb"] = minf(99.0, float(u["atb"]) + 30.0)
			emit_signal("action_fx", { "type": "hero_sword_combo", "hits": sword_hits })
			emit_signal("vfx_requested", "slashes", { "count": done })
			banner_text = "⚔️ 主角奧義【連續劍】%d 連斬！全軍 ATB +30%%！" % done
			emit_signal("battle_log", banner_text)
		"dragon":
			var d_def: Dictionary = GameData.units.get("elder_dragon", {})
			var d_hp_m := 1.0 + int(ht.get("dragon_1", 0)) * 0.15 + int(ht.get("dragon_3", 0)) * 0.25
			var d_sh := 22 + int(ht.get("dragon_2b", 0)) * 10 + int(ht.get("dragon_3", 0)) * 14
			var d_poi := 2 + int(ht.get("dragon_2c", 0)) * 2
			var drg := {
				"uid": next_uid, "unit_id": "elder_dragon", "name": "遠古聖龍", "cat": "front", "star": 3,
				"hp": int(round(float(d_def.get("base_hp", 88)) * d_hp_m)),
				"max_hp": int(round(float(d_def.get("base_hp", 88)) * d_hp_m)),
				"shield": d_sh, "atk": int(round((float(d_def.get("base_atk", 18)) + int(ht.get("dragon_2", 0)) * 4.0) * mult)),
				"heal": 0, "poison": d_poi, "spd": 1.22, "atb": 45.0, "has_ult": true, "ult": 70.0
			}
			next_uid += 1
			army.push_front(drg)
			if int(ht.get("dragon_2c", 0)) > 0:
				for en in enemies:
					if en["hp"] > 0:
						en["atb"] = maxf(0.0, float(en["atb"]) - float(int(ht.get("dragon_2c", 0))) * 22.0)
			emit_signal("vfx_requested", "dragon", {})
			banner_text = "🐉 主角奧義【召喚龍】遠古聖龍降臨前線（70%%集氣）！"
			emit_signal("battle_log", banner_text)
		"meteor":
			var waves_c := 4 + int(ht.get("meteor_1", 0)) + int(ht.get("meteor_3", 0))
			var wdmg := int(round((10.0 + int(ht.get("meteor_2", 0)) * 2.5 + int(ht.get("meteor_3", 0)) * 3.0) * mult))
			var burn_p := int(ht.get("meteor_2b", 0)) * 2
			var slow_a := float(int(ht.get("meteor_2c", 0))) * 18.0
			for _w in range(waves_c):
				for i in range(enemies.size()):
					if enemies[i]["hp"] > 0:
						_damage_enemy(i, wdmg)
						if burn_p > 0:
							enemies[i]["poison"] += burn_p
						if slow_a > 0.0:
							enemies[i]["atb"] = maxf(0.0, float(enemies[i]["atb"]) - slow_a)
						enemies[i]["poison"] += 1
						enemies[i]["dist"] = 3
			wheel.clear_all_hazards()
			gold += 8
			fever = mini(100, fever + 25)
			emit_signal("vfx_requested", "meteors", { "waves": waves_c })
			banner_text = "☄️ 主角奧義【流星雨】%d波星殞轟炸＋全敵擊退＋8幣！" % waves_c
			emit_signal("battle_log", banner_text)
		_:
			# Base Hero Art (before unlocking any capstone)
			var ti := get_alive_target_idx(true)
			_damage_enemy(ti, int(round(18.0 * mult)), true)
			for u in army:
				u["atb"] = minf(99.0, float(u["atb"]) + 20.0)
			emit_signal("vfx_requested", "slashes", { "count": 3 })
			banner_text = "👑 領主劍氣！貫穿傷害＋全軍 ATB +20%%（大廳點滿天賦解鎖奧義）"
			emit_signal("battle_log", banner_text)

func resolve_slots(slot_indices: Array[int], tag: String = "") -> void:
	if not battle_active or wheel == null:
		return
	var main_idx := wheel.cursor_idx
	var main_def: String = wheel.slots[main_idx]["def_id"]
	var main_cat := wheel.get_slot_category(main_def)
	var bet_hit := (main_cat == bet_cat) or (main_def == "hero_art" and bet_cat == "special")

	for idx in slot_indices:
		var s: Dictionary = wheel.slots[idx]
		var def_id: String = s["def_id"]
		if bool(s["frozen"]):
			s["frozen"] = false
			emit_signal("vfx_requested", "float_text", { "text": "❄️ 破冰!", "zone": "mid", "color": Color(0.5, 0.85, 1.0) })
			continue
		var adj := wheel.get_adjacency_bonus(idx)
		if def_id == "boss_bomb":
			AudioManager.play_sfx("fail")
			emit_signal("vfx_requested", "shake", {})
			for u in army.duplicate():
				_damage_ally(u, 12)
			if not String(s["saved_def_id"]).is_empty():
				s["def_id"] = s["saved_def_id"]
				s["saved_def_id"] = ""
		elif def_id == "hero_art":
			cast_hero_art(1.25 if (idx == main_idx and bet_hit) else 1.0)
		elif GameData.units.has(def_id):
			var eff_lv := mini(3, int(s["level"]) + int(adj["lv_bonus"]))
			summon_unit(def_id, eff_lv, 1, idx == main_idx and bet_hit, adj)
			fever = mini(100, fever + 14)
		elif def_id == "lucky_train":
			gold += 8
			fever = mini(100, fever + 45)
			AudioManager.play_sfx("jackpot")
			banner_text = "⚡ 命中【雷神777】！雷神充能 +45%% ＆ +8 幣！"
		elif def_id == "supply_crate":
			gold += 10
			for u in army:
				u["hp"] = mini(u["max_hp"], u["hp"] + 8)
			AudioManager.play_sfx("coin")
		elif def_id == "war_horn":
			for u in army:
				if u["atk"] > 0:
					u["atk"] += 3
				u["atb"] = minf(99.0, float(u["atb"]) + 45.0)
			AudioManager.play_sfx("ult")
		else:
			gold += 1
			fever = mini(100, fever + 12)

	if not tag.is_empty():
		emit_signal("battle_log", "🔮 [%s] 觸發完成！" % tag)
	emit_signal("state_changed")
	_check_wave_or_win()

func get_thor_base_power() -> float:
	var lv := SaveManager.get_hero_level()
	var str_mult := 1.0 + float(equip_bonuses.get("hero_dmg_pct", 0)) / 100.0
	return (1.6 + float(lv - 1) * 0.35 + float(int(equip_bonuses.get("ally_atk", 0))) * 0.28 + float(floor_num) * 0.14) * str_mult

func apply_thor_slot_burst(total_dmg: int, mult_total: int, cascades: int) -> void:
	if not battle_active:
		return
	var pierce: bool = (mult_total >= 15)
	var struck_indices: Array[int] = []
	for i: int in range(enemies.size()):
		if int(enemies[i]["hp"]) > 0:
			struck_indices.append(i)
			_damage_enemy(i, total_dmg, pierce)
			if int(enemies[i]["hp"]) > 0:
				enemies[i]["atb"] = maxf(0.0, float(enemies[i]["atb"]) - 28.0)
	AudioManager.play_sfx("hero_ult")
	emit_signal("action_fx", { "type": "thor_lightning", "targets": struck_indices, "dmg": total_dmg, "mult": mult_total })
	emit_signal("vfx_requested", "thor_strike", { "dmg": total_dmg, "mult": mult_total, "cascades": cascades })
	banner_text = "⚡ 雷神 777 降臨！%dx 倍數天雷（%d 連消）全體轟擊 %d 傷害！" % [mult_total, cascades, total_dmg]
	emit_signal("battle_log", banner_text)
	emit_signal("state_changed")
	_check_wave_or_win()

func use_gadget(gid: String, hi_lo_pick: String = "") -> void:
	if not battle_active or spinning or int(gadgets.get(gid, 0)) <= 0:
		return
	match gid:
		"step_fwd":
			gadgets[gid] -= 1
			wheel.cursor_idx = (wheel.cursor_idx + 1) % 16
			AudioManager.play_sfx("tick")
			resolve_slots(wheel.get_contiguous_combo(wheel.cursor_idx), "⏩往前1格")
		"step_back":
			gadgets[gid] -= 1
			wheel.cursor_idx = (wheel.cursor_idx + 15) % 16
			AudioManager.play_sfx("tick")
			resolve_slots(wheel.get_contiguous_combo(wheel.cursor_idx), "⏪往後1格")
		"echo_copy":
			gadgets[gid] -= 1
			resolve_slots(wheel.get_contiguous_combo(wheel.cursor_idx), "⚡鏡像再召")
		"emp_defuse":
			var res := wheel.clear_all_hazards()
			if res["bombs"] == 0 and res["thawed"] == 0:
				AudioManager.play_sfx("fail")
				return
			gadgets[gid] -= 1
			var g_gain: int = int(res["bombs"]) * 10 + int(res["thawed"]) * 4
			gold += g_gain
			fever = mini(100, fever + int(res["bombs"]) * 25 + int(res["thawed"]) * 10)
			AudioManager.play_sfx("jackpot")
			banner_text = "🧲 磁波拆彈清場！+%d 金幣！" % g_gain
			emit_signal("state_changed")
		"time_freeze":
			gadgets[gid] -= 1
			enemy_freeze_timer = maxf(enemy_freeze_timer, 4.5)
			AudioManager.play_sfx("ult")
			emit_signal("vfx_requested", "burst", { "color": Color(0.35, 0.82, 1.0) })
			banner_text = "❄️ 時間凍結！全敵 ATB 靜止 4.5 秒！"
			emit_signal("state_changed")
		"wheel_shuffle":
			gadgets[gid] -= 1
			wheel.shuffle_wheel()
			gold += 6
			for u in army:
				if u["has_ult"]:
					u["ult"] = minf(100.0, float(u["ult"]) + 25.0)
			AudioManager.play_sfx("jackpot")
			banner_text = "🌀 全盤重洗解凍！全軍集氣 +25%% ＆ +6 幣！"
			emit_signal("state_changed")
		"hero_lock":
			var h_idx := wheel.find_hero_art_idx()
			if h_idx < 0:
				return
			gadgets[gid] -= 1
			wheel.cursor_idx = h_idx
			wheel.slots[h_idx]["frozen"] = false
			resolve_slots([h_idx], "🎯主角直達")
		"hi_lo":
			gadgets[gid] -= 1
			var won := rng.next_float() < 0.55
			var die := (rng.next_int(4, 6) if hi_lo_pick == "high" else rng.next_int(1, 3)) if won else (rng.next_int(1, 3) if hi_lo_pick == "high" else rng.next_int(4, 6))
			var cur_id: String = wheel.slots[wheel.cursor_idx]["def_id"]
			if won:
				AudioManager.play_sfx("jackpot")
				if cur_id == "hero_art":
					cast_hero_art(1.5)
				elif GameData.units.has(cur_id):
					summon_unit(cur_id, 2, 2, false, wheel.get_adjacency_bonus(wheel.cursor_idx))
					banner_text = "🎲 骰出 %d 命中！直召 ★2 集氣菁英！" % die
				else:
					gold += 14
					fever = mini(100, fever + 35)
					banner_text = "🎲 骰出 %d 命中！大獎 +14 金幣！" % die
			else:
				AudioManager.play_sfx("fail")
				gold += 3
				fever = mini(100, fever + 15)
				banner_text = "🎲 骰出 %d 未中，保底 +3 金幣！" % die
			emit_signal("state_changed")
			_check_wave_or_win()
