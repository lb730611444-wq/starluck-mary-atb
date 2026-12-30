#!/usr/bin/env python3
"""
Starluck Mary ATB — Automated 1,000-Run Balance Simulator
Reads res://data/*.json directly to validate:
  - Win rates across Normal / Hard / Hell difficulties
  - Average battle duration, spin count, and escalating coin curve
  - Relative power of the 3 Hero Art capstones (連續劍 / 召喚龍 / 流星雨)
"""
import json
import math
import os
import random
from statistics import mean

DATA_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data")


def load_json(name):
    with open(os.path.join(DATA_DIR, name), encoding="utf-8") as f:
        return json.load(f)


CFG = load_json("config.json")
UNITS = {u["id"]: u for u in load_json("units.json")["units"]}
ENEMIES = {e["id"]: e for e in load_json("enemies.json")["enemies"]}


def spin_cost(base_cost, n):
    lin = CFG.get("spin_cost_linear_step", 2)
    qdiv = CFG.get("spin_cost_quad_div", 3)
    return max(4, base_cost + lin * n + (n * (n - 1)) // qdiv)


def simulate_run(rng, difficulty="normal", hero_branch="sword", meta_lv=2, coin_lv=1):
    diff = CFG["difficulties"][difficulty]
    ch = CFG["chassis"]["engineer"]
    max_hp = CFG["base_castle_hp"] + 12  # Lv.1 wall
    hp = max_hp
    gold = 20 + 8  # Lv.1 token boost
    army_cap = CFG["base_army_cap"]
    coin_rate = CFG["base_coin_per_sec"] + coin_lv * CFG["coin_per_sec_per_lv"]

    wheel = [
        "shield_guard", "shield_guard", "hero_art", "archer",
        "archer", "blank_gear", "pyro_mage", "supply_crate",
        "paladin", "blank_gear", "cleric", "venom_ranger",
        "blank_gear", "assassin", "war_horn", "lucky_train",
    ]
    total_spins = 0
    total_hero_arts = 0
    max_floor = 0

    for floor in range(1, 7):
        max_floor = floor
        if gold < 16:
            gold = 16
        node_type = "boss" if floor == 6 else ("elite" if floor == 3 else "battle")
        floor_scale = 1.0 + (floor - 1) * 0.16

        def make_en(eid, sc=1.0):
            d = ENEMIES[eid]
            mhp = round(d["hp"] * sc * floor_scale * diff["hp_mult"])
            return {
                "id": eid, "hp": mhp, "max_hp": mhp, "shield": 0, "poison": 0, "reflect": 0,
                "spd": d["spd"] * diff["spd_mult"], "dmg_mult": floor_scale * diff["dmg_mult"],
                "atb": rng.randint(10, 35), "step": 0, "dist": 2, "bounty": d["bounty"],
                "has_rage": d.get("has_rage", False), "rage": 0, "pat": d["pattern"],
            }

        if node_type == "boss":
            waves = [[make_en("thorn_golem", 0.9), make_en("frost_lich", 0.95)],
                     [make_en("boss_citadel", 1.0), make_en("gold_taxman", 0.95)]]
        elif node_type == "elite":
            waves = [[make_en("frost_lich", 0.95), make_en("gold_taxman", 0.95)],
                     [make_en("elite_warden", 1.0), make_en("orc_sapper", 0.9)]]
        elif floor <= 2:
            waves = [[make_en("goblin_squad", 0.9), make_en("goblin_squad", 0.85)],
                     [make_en("orc_sapper", 0.95), make_en("gold_taxman", 0.85)]]
        else:
            waves = [[make_en("thorn_golem", 0.92), make_en("frost_lich", 0.95)],
                     [make_en("iron_ogre", 1.0), make_en("orc_sapper", 1.0)]]

        army = []
        wave_idx = 0
        enemies = waves[0]
        spin_n = 0
        fever = 0
        gadgets = {"step": 4, "hi_lo": 2, "echo": 1, "emp": 1}
        bombs = 0
        coin_frac = 0.0
        poison_t = 0.0
        dt = 0.1

        def hit_enemy(idx, dmg, pierce=False):
            nonlocal gold
            en = enemies[idx]
            if en["hp"] <= 0:
                return
            rem = dmg
            if not pierce and en["shield"] > 0:
                blk = min(en["shield"], rem)
                en["shield"] -= blk
                rem -= blk
            en["hp"] = max(0, en["hp"] - rem)
            if en["hp"] <= 0:
                gold += en["bounty"]

        def summon(uid, star=1):
            d = UNITS[uid]
            sm = 1.85 if star == 2 else 1.0
            mhp = round((d["base_hp"] + (meta_lv - 1) * d.get("hp_per_lv", 0)) * sm)
            atk = round((d.get("base_atk", 0) + (meta_lv - 1) * d.get("atk_per_lv", 0)) * sm) if d.get("base_atk", 0) > 0 else 0
            heal = round((d.get("base_heal", 0) + (meta_lv - 1) * d.get("heal_per_lv", 0)) * sm) if d.get("base_heal", 0) > 0 else 0
            has_ult = bool(d.get("always_ult") or meta_lv >= 3 or star >= 2)
            if len(army) >= army_cap:
                for u in army:
                    u["hp"] = min(u["max_hp"], u["hp"] + 6)
                return
            army.append({
                "id": uid, "cat": d["cat"], "hp": mhp, "max_hp": mhp, "shield": 4,
                "atk": atk, "heal": heal, "poison": d.get("base_poison", 0),
                "spd": d["spd"], "aoe": d.get("aoe_atk", False), "atb": 25.0,
                "has_ult": has_ult, "ult": 20.0 if has_ult else 0.0,
            })

        def cast_hero():
            nonlocal gold, fever, bombs, total_hero_arts
            total_hero_arts += 1
            fever = min(100, fever + 18)
            dmg_mult = 1.35
            if hero_branch == "sword":
                slashes = 7
                done = 0
                while done < slashes and any(e["hp"] > 0 for e in enemies):
                    done += 1
                    alive = [i for i, e in enumerate(enemies) if e["hp"] > 0]
                    ti = min(alive, key=lambda i: enemies[i]["hp"])
                    was = enemies[ti]["hp"] > 0
                    hit_enemy(ti, round(14 * dmg_mult * (2.5 if done == slashes else 1.0)), done == slashes)
                    if was and enemies[ti]["hp"] <= 0:
                        slashes += 2
                        gold += 4
                for u in army:
                    u["atb"] = min(99, u["atb"] + 30)
            elif hero_branch == "dragon":
                ex = next((u for u in army if u["id"] == "elder_dragon"), None)
                if ex:
                    ex["hp"] = ex["max_hp"]
                    ex["shield"] += 25
                    for i, e in enumerate(enemies):
                        if e["hp"] > 0:
                            hit_enemy(i, round(ex["atk"] * 2.6))
                else:
                    d = UNITS["elder_dragon"]
                    army.insert(0, {
                        "id": "elder_dragon", "cat": "front", "hp": d["base_hp"], "max_hp": d["base_hp"],
                        "shield": 22, "atk": d["base_atk"], "heal": 0, "poison": 2, "spd": d["spd"],
                        "aoe": True, "atb": 45.0, "has_ult": True, "ult": 70.0,
                    })
            elif hero_branch == "meteor":
                for _ in range(5):
                    for i, e in enumerate(enemies):
                        if e["hp"] > 0:
                            hit_enemy(i, round(10.5 * dmg_mult))
                            e["poison"] += 1
                            e["dist"] = 3
                bombs = 0
                gold += 8
                fever = min(100, fever + 25)

        def trigger_slot(slot_id):
            nonlocal gold, fever
            if slot_id == "hero_art":
                cast_hero()
            elif slot_id in UNITS:
                summon(slot_id, 1)
                fever = min(100, fever + 10)
            elif slot_id == "lucky_train":
                gold += 8
                fever = min(100, fever + 28)
            elif slot_id == "supply_crate":
                gold += 10
            elif slot_id == "war_horn":
                for u in army:
                    if u["atk"] > 0:
                        u["atk"] += 3
                    u["atb"] = min(99, u["atb"] + 45)
            else:
                gold += 1
                fever = min(100, fever + 10)

        for _tick in range(1200):  # max 120s per battle
            coin_frac += coin_rate * dt
            if coin_frac >= 1.0:
                g = int(coin_frac)
                coin_frac -= g
                gold += g

            # Player AI: defuse bombs, use FEVER train, spin when affordable, use gadgets strategically
            if bombs >= 1 and gadgets["emp"] > 0:
                gadgets["emp"] -= 1
                gold += bombs * 10
                fever = min(100, fever + bombs * 25)
                bombs = 0
            if fever >= 100:
                fever = 0
                idx = rng.randrange(16)
                for k in range(3):
                    trigger_slot(wheel[(idx - k) % 16])
            else:
                c = spin_cost(ch["spin_cost"], spin_n)
                if gold >= c and (len(army) < army_cap or spin_n < 5):
                    gold -= c
                    spin_n += 1
                    total_spins += 1
                    weights = [3.0 if i in (0, 3) else 1.0 for i in range(16)]
                    idx = rng.choices(range(16), weights=weights, k=1)[0]
                    trigger_slot(wheel[idx])
                    if wheel[idx] == "hero_art" and gadgets["echo"] > 0:
                        gadgets["echo"] -= 1
                        trigger_slot("hero_art")
                    elif gadgets["step"] > 0 and wheel[(idx + 1) % 16] == "hero_art":
                        gadgets["step"] -= 1
                        trigger_slot("hero_art")
                    elif gadgets["hi_lo"] > 0 and wheel[idx] in UNITS:
                        gadgets["hi_lo"] -= 1
                        if rng.random() < ch["gamble_rate"]:
                            summon(wheel[idx], 2)
                        else:
                            gold += 3

            poison_t += dt
            if poison_t >= 2.8:
                poison_t = 0.0
                for i, e in enumerate(enemies):
                    if e["hp"] > 0 and e["poison"] > 0:
                        hit_enemy(i, e["poison"], True)
                        e["poison"] -= 1

            for u in list(army):
                if u["hp"] <= 0:
                    continue
                if all(e["hp"] <= 0 for e in enemies):
                    break
                u["atb"] += u["spd"] * 29.0 * dt
                if u["atb"] >= 100.0:
                    u["atb"] -= 100.0
                    if u["has_ult"] and u["ult"] >= 100.0:
                        u["ult"] = 0.0
                        for i, e in enumerate(enemies):
                            if e["hp"] > 0:
                                hit_enemy(i, round(max(8, u["atk"]) * 2.2))
                    else:
                        if u["has_ult"]:
                            u["ult"] = min(100.0, u["ult"] + 36.0)
                        if u["heal"] > 0:
                            inj = [x for x in army if x["hp"] < x["max_hp"]]
                            if inj:
                                inj[0]["hp"] = min(inj[0]["max_hp"], inj[0]["hp"] + u["heal"])
                        if u["atk"] > 0:
                            if u["aoe"]:
                                for i, e in enumerate(enemies):
                                    if e["hp"] > 0:
                                        hit_enemy(i, u["atk"])
                            else:
                                alive = [i for i, e in enumerate(enemies) if e["hp"] > 0]
                                if alive:
                                    hit_enemy(alive[0], u["atk"])
                                    if u["poison"] > 0:
                                        enemies[alive[0]]["poison"] += u["poison"]

            if all(e["hp"] <= 0 for e in enemies):
                if wave_idx + 1 < len(waves):
                    wave_idx += 1
                    enemies = waves[wave_idx]
                else:
                    break

            for en in enemies:
                if en["hp"] <= 0:
                    continue
                en["atb"] += en["spd"] * 28.0 * dt
                if en["atb"] >= 100.0:
                    en["atb"] -= 100.0
                    en["shield"] = 0
                    has_front = any(u["cat"] == "front" for u in army)
                    if en["dist"] > (1 if has_front else 0):
                        en["dist"] -= 1
                    mult = en["dmg_mult"]
                    if en["has_rage"]:
                        if en["rage"] >= 100:
                            en["rage"] = 0
                            bombs += 1
                            rd = round(16 * mult)
                            if army:
                                for u in list(army):
                                    u["hp"] -= max(0, rd - u["shield"])
                                    u["shield"] = max(0, u["shield"] - rd)
                                army = [u for u in army if u["hp"] > 0]
                            else:
                                hp = max(0, hp - rd)
                            continue
                        en["rage"] = min(100, en["rage"] + 35)
                    intent = en["pat"][en["step"] % len(en["pat"])]
                    en["step"] += 1
                    t = intent["type"]
                    if t == "plant_bomb":
                        bombs += intent.get("count", 1)
                    if t == "tax_steal":
                        gold = max(0, gold - intent.get("steal", 4))
                    if t == "aoe":
                        v = round(intent["val"] * mult)
                        if army:
                            for u in list(army):
                                u["hp"] -= max(0, v - u["shield"])
                                u["shield"] = max(0, u["shield"] - v)
                            army = [u for u in army if u["hp"] > 0]
                        else:
                            hp = max(0, hp - v)
                    elif t != "summon_charge":
                        if t in ("shield_attack", "reflect_shield"):
                            en["shield"] += round(intent.get("shield", 12) * mult)
                        v = round(intent.get("val", 12) * mult)
                        target = next((u for u in army if u["cat"] == "front"), army[0] if army else None)
                        if target:
                            blk = min(target["shield"], v)
                            target["shield"] -= blk
                            target["hp"] -= (v - blk)
                            if target["hp"] <= 0:
                                army.remove(target)
                        else:
                            hp = max(0, hp - round(v * (1.5 if en["dist"] == 0 else 1.0)))
                    if hp <= 0:
                        return {"won": False, "floor": floor, "spins": total_spins, "hero_arts": total_hero_arts}

        # Between floors: recruit upgrade + camp heal on F4
        gold += 30 if node_type == "boss" else (15 if node_type == "elite" else 8)
        if floor == 4:
            hp = min(max_hp, hp + round(max_hp * 0.35))
        if "blank_gear" in wheel:
            wheel[wheel.index("blank_gear")] = rng.choice(["shield_guard", "archer", "pyro_mage", "cleric", "assassin"])

    return {"won": True, "floor": max_floor, "spins": total_spins, "hero_arts": total_hero_arts}


def main():
    rng = random.Random(20261230)
    print("=== Starluck Mary ATB — 1,000-Run Balance Report ===")
    print(f"{'Difficulty':<10} {'Branch':<8} {'MetaLv':<6} {'WinRate':>8} {'AvgFloor':>9} {'AvgSpins':>9} {'AvgHeroArt':>11}")
    print("-" * 68)
    for diff, mlv in [("normal", 1), ("normal", 3), ("hard", 3), ("hell", 4)]:
        for br in ["sword", "dragon", "meteor"]:
            runs = [simulate_run(rng, diff, br, meta_lv=mlv, coin_lv=mlv - 1) for _ in range(100)]
            wr = sum(1 for r in runs if r["won"]) / len(runs) * 100
            print(f"{diff:<10} {br:<8} Lv.{mlv:<3} {wr:7.1f}% {mean(r['floor'] for r in runs):9.2f} {mean(r['spins'] for r in runs):9.1f} {mean(r['hero_arts'] for r in runs):11.2f}")


if __name__ == "__main__":
    main()
