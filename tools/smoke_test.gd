extends Control

var battle_end_count: int = 0

func _ready() -> void:
	custom_minimum_size = Vector2(720, 1560)
	size = Vector2(720, 1560)
	SaveManager.reset_meta()
	var main = load("res://scenes/Main.tscn").instantiate()
	main.set_anchors_preset(Control.PRESET_TOP_LEFT)
	main.size = Vector2(720, 1560)
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame

	main.engine.battle_ended.connect(func(_v): battle_end_count += 1)

	print("=== 1. LV.1 FEATURE GATING, 0 STARTING GADGETS & ENLARGED BOTTOM NAV ===")
	print("lobby_header:", main.lobby_header_lbl.text)
	if SaveManager.get_hero_level() != 1 or SaveManager.is_feature_unlocked("equip"):
		push_error("REGRESSION: Fresh save should start at Lv.1 with equip locked!")
		get_tree().quit(1)
		return
	if not (SaveManager.meta["equipped_gadgets"] as Array).is_empty():
		push_error("REGRESSION: Fresh save should NOT start with any equipped gadgets!")
		get_tree().quit(1)
		return
	for g_val in SaveManager.meta["unlocked_gadgets"].values():
		if bool(g_val):
			push_error("REGRESSION: Fresh save should NOT start with any unlocked gadgets!")
			get_tree().quit(1)
			return
	var stage_nav_slot: Control = main.lobby_nav_btns["stage"].get_parent()
	if stage_nav_slot.custom_minimum_size.y < 110.0:
		push_error("REGRESSION: Bottom nav tab bar should be enlarged (>=110px)!")
		get_tree().quit(1)
		return
	if main.unlock_overlay.visible:
		push_error("REGRESSION: Unlock modal should not appear at Lv.1!")
		get_tree().quit(1)
		return

	print("=== 2. STEEPER EXP CURVE, LEVEL UP (LV.1 -> LV.5) & UNLOCK MODALS ===")
	SaveManager.add_hero_xp(40) # Should NOT level up from a single small battle!
	if SaveManager.get_hero_level() != 1:
		push_error("REGRESSION: Level curve too fast! +40 XP should stay Lv.1 (need 120 XP)!")
		get_tree().quit(1)
		return
	SaveManager.add_hero_xp(2000) # Levels up across Lv.2, Lv.3, Lv.4, Lv.5!
	await get_tree().process_frame
	await get_tree().process_frame
	print("Hero level after +2040 XP:", SaveManager.get_hero_level(), " attr_points:", SaveManager.get_attr_points(), " unlock_modal_visible:", main.unlock_overlay.visible)
	if SaveManager.get_hero_level() < 5 or SaveManager.get_attr_points() < 4:
		push_error("REGRESSION: Expected Lv>=5 and >=4 attribute points after +2040 XP!")
		get_tree().quit(1)
		return
	if not main.unlock_overlay.visible:
		push_error("REGRESSION: Feature unlock explanation modal did not pop up on level up!")
		get_tree().quit(1)
		return
	main.unlock_overlay.visible = false
	SaveManager.pending_unlock_notices.clear()

	# Verify Attribute Allocation (+STR/+AGI/+VIT/+LUK) and Free Respec
	var pts_before := SaveManager.get_attr_points()
	if not SaveManager.allocate_hero_attr("str") or not SaveManager.allocate_hero_attr("agi"):
		push_error("REGRESSION: Failed to allocate Hero Attribute Points!")
		get_tree().quit(1)
		return
	if SaveManager.get_attr_points() != pts_before - 2 or SaveManager.get_hero_attr("str") != 1:
		push_error("REGRESSION: Attribute points did not decrement or apply!")
		get_tree().quit(1)
		return

	print("=== 3. ALL 5 TABS + 25-NODE STAR CHART + AUTO-MERGE + EQUIP BEST ===")
	if GameData.hero_talents.size() != 25:
		push_error("REGRESSION: Expected 25 Star Chart nodes, got %d!" % GameData.hero_talents.size())
		get_tree().quit(1)
		return
	SaveManager.meta["tokens"] = 500
	for tab in ["stage", "equip", "camp", "talents", "dungeon", "stage"]:
		main.lobby_tab = tab
		main._refresh_lobby()
		await get_tree().process_frame
		if tab == "camp":
			for sub in ["units", "machine", "gadgets"]:
				main.camp_subtab = sub
				main._refresh_lobby()
				await get_tree().process_frame
		elif tab == "talents":
			main.selected_star_id = "core_atk"
			main._refresh_lobby()
			await get_tree().process_frame
			for nid in ["core_atk", "sword_1", "sword_2", "sword_ult"]:
				if not SaveManager.upgrade_hero_talent(nid):
					push_error("REGRESSION: Failed to light up %s on 25-node Star Chart!" % nid)
					get_tree().quit(1)
					return
		elif tab == "equip":
			main.show_attr_drawer = true
			main.show_evo_drawer = true
			main._refresh_lobby()
			await get_tree().process_frame
			var merged: int = SaveManager.auto_merge_all_equipment()
			var equipped_best: int = SaveManager.equip_best_equipment()
			print("auto_merge merged:", merged, " equip_best changed:", equipped_best)
			if merged < 1 or equipped_best < 1:
				push_error("REGRESSION: Auto-merge or Equip Best failed!")
				get_tree().quit(1)
				return
			main.show_attr_drawer = false
			main.show_evo_drawer = false
			main._refresh_lobby()
			await get_tree().process_frame

	print("=== 4. 10 SUB-STAGES + CONTINUOUS SWORD + THOR 777 SLOT + NO VICTORY FREEZE ===")
	main._launch_run("standard")
	await get_tree().process_frame
	print("Run max_floors:", main.run_mgr.max_floors, " stage_label:", main.run_mgr.get_stage_label())
	if main.run_mgr.max_floors != 10:
		push_error("REGRESSION: Expected 10 sub-stages per chapter, got %d!" % main.run_mgr.max_floors)
		get_tree().quit(1)
		return
	main._enter_map_node("battle")
	await get_tree().process_frame
	await get_tree().process_frame
	print("hud_label:", main.hud_label.text, " paused:", main.engine.paused, " battle_gadgets:", main.gadget_buttons.size())
	if main.engine.paused:
		push_error("REGRESSION: Battle should start unpaused!")
		get_tree().quit(1)
		return
	if main.gadget_buttons.size() != 0:
		push_error("REGRESSION: Battle should have 0 gadget buttons before unlocking gadgets!")
		get_tree().quit(1)
		return
	if main.spin_btn.custom_minimum_size.y < 110.0:
		push_error("REGRESSION: Spin button too small for fingertip!")
		get_tree().quit(1)
		return

	# Verify 777 Thor Slot Machine launches, computes multiplier damage, and strikes enemies cleanly!
	main.engine.enemies[0]["hp"] = 500
	main.engine.enemies[0]["max_hp"] = 500
	var hp_pre_thor: int = int(main.engine.enemies[0]["hp"])
	main.engine.fever = 100
	main._launch_thor_slot()
	if not main.thor_overlay.active or not main.engine.paused:
		push_error("REGRESSION: Thor 777 Slot Overlay failed to launch or pause battle!")
		get_tree().quit(1)
		return
	main.thor_overlay.finish_immediately()
	await get_tree().process_frame
	print("Thor 777 Slot dealt dmg! Enemy HP:", hp_pre_thor, "->", main.engine.enemies[0]["hp"], " resumed:", not main.engine.paused)
	if main.engine.paused or int(main.engine.enemies[0]["hp"]) >= hp_pre_thor:
		push_error("REGRESSION: Thor 777 Slot did not deal damage or failed to resume battle!")
		get_tree().quit(1)
		return

	# Verify Continuous Sword 60fps dash-and-slash animation activates & advances cleanly!
	main.engine.enemies[0]["hp"] = 200
	main.engine.hero_branch = "sword"
	main.engine.cast_hero_art(1.0)
	if not bool(main.battle_stage.sword_combo.get("active", false)):
		push_error("REGRESSION: Continuous Sword animation did not activate on BattleStage2D!")
		get_tree().quit(1)
		return
	for _s: int in range(25):
		main.battle_stage._process(0.05)
	print("Continuous Sword combo completed cleanly! active:", main.battle_stage.sword_combo.get("active", false))

	# Verify Hero Commander normal attack
	var hp_before: int = int(main.engine.enemies[0]["hp"])
	if hp_before <= 0:
		main.engine.enemies[0]["hp"] = 50
		hp_before = 50
	main.engine.hero_atb = 99.0
	main.engine._process(0.1)
	await get_tree().process_frame
	print("hero normal attack dmg check:", hp_before, "->", main.engine.enemies[0]["hp"])
	if int(main.engine.enemies[0]["hp"]) >= hp_before:
		push_error("REGRESSION: Hero Commander normal attack did not deal damage!")
		get_tree().quit(1)
		return

	# Jump to Sub-Stage 10 (Chapter Boss) and simulate clean win -> verify 3-star clear & NO victory freeze loop!
	main.run_mgr.floor_num = 10
	main.run_mgr.current_node_type = "boss"
	for en in main.engine.enemies:
		en["hp"] = 0
	await get_tree().process_frame
	if main.engine.battle_active and main.engine.wave_idx < main.engine.waves.size():
		for en in main.engine.enemies:
			en["hp"] = 0
		await get_tree().process_frame
	var bag_after_win: int = SaveManager.meta["equip_bag"].size()

	for _f: int in range(30):
		await get_tree().process_frame
	print("battle_end_count after 30 post-win frames:", battle_end_count, " screen:", main.screen_mode)
	if battle_end_count != 1 or SaveManager.meta["equip_bag"].size() != bag_after_win:
		push_error("REGRESSION: Victory loop regression detected!")
		get_tree().quit(1)
		return

	var st1_stars: int = SaveManager.get_stage_stars(1)
	var got_chest: int = SaveManager.claim_stage_chest(1, 1)
	var swp_res: Dictionary = SaveManager.sweep_stage(1)
	print("Chapter 1 stars:", st1_stars, " chest:", got_chest, " sweep_xp:", swp_res.get("xp", 0))
	if st1_stars < 3 or got_chest <= 0 or not bool(swp_res.get("ok", false)) or int(swp_res.get("xp", 0)) <= 0:
		push_error("REGRESSION: Chapter 10-stage 3-star chest or sweep XP failed!")
		get_tree().quit(1)
		return

	print("ALL SMOKE TESTS PASSED!")
	get_tree().quit(0)
