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

	print("=== 1. LV.1 FEATURE GATING & NO OLD TUTORIAL ===")
	print("lobby_header:", main.lobby_header_lbl.text)
	if SaveManager.get_hero_level() != 1 or SaveManager.is_feature_unlocked("equip"):
		push_error("REGRESSION: Fresh save should start at Lv.1 with equip locked!")
		get_tree().quit(1)
		return
	if main.unlock_overlay.visible:
		push_error("REGRESSION: Unlock modal should not appear at Lv.1!")
		get_tree().quit(1)
		return

	print("=== 2. LEVEL UP (LV.1 -> LV.5), ATTRIBUTE POINTS & UNLOCK MODALS ===")
	SaveManager.add_hero_xp(500) # Levels up across Lv.2, Lv.3, Lv.4, Lv.5!
	await get_tree().process_frame
	await get_tree().process_frame
	print("Hero level after +500 XP:", SaveManager.get_hero_level(), " attr_points:", SaveManager.get_attr_points(), " unlock_modal_visible:", main.unlock_overlay.visible)
	if SaveManager.get_hero_level() < 5 or SaveManager.get_attr_points() < 4:
		push_error("REGRESSION: Expected Lv>=5 and >=4 attribute points after +500 XP!")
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

	print("=== 3. ALL 5 TABS + INTERACTIVE STAR CHART (星盤) + AUTO-MERGE ===")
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
			main.selected_star_id = "sword_1"
			main._refresh_lobby()
			await get_tree().process_frame
			if not SaveManager.upgrade_hero_talent("sword_1"):
				push_error("REGRESSION: Failed to light up sword_1 on Star Chart!")
				get_tree().quit(1)
				return
		elif tab == "equip":
			main.show_attr_drawer = true
			main.show_evo_drawer = true
			main._refresh_lobby()
			await get_tree().process_frame
			var merged: int = SaveManager.auto_merge_all_equipment()
			print("auto_merge_all_equipment merged:", merged)
			if merged < 1:
				push_error("REGRESSION: Starter duplicate iron_sword did not auto-merge!")
				get_tree().quit(1)
				return
			main.show_attr_drawer = false
			main.show_evo_drawer = false
			main._refresh_lobby()
			await get_tree().process_frame

	print("=== 4. BATTLE + FINGERTIP BUTTONS + HERO NORMAL ATTACK + NO VICTORY FREEZE ===")
	main._launch_run("standard")
	await get_tree().process_frame
	main._enter_map_node("battle")
	await get_tree().process_frame
	await get_tree().process_frame
	print("hud_label:", main.hud_label.text, " paused:", main.engine.paused)
	if main.engine.paused:
		push_error("REGRESSION: Battle should start unpaused (old tutorial removed)!")
		get_tree().quit(1)
		return
	if main.spin_btn.custom_minimum_size.y < 110.0:
		push_error("REGRESSION: Spin button too small for fingertip!")
		get_tree().quit(1)
		return
	for gb in main.gadget_buttons.values():
		if gb.custom_minimum_size.y < 80.0:
			push_error("REGRESSION: Battle gadget button too small for fingertip!")
			get_tree().quit(1)
			return

	var hp_before: int = int(main.engine.enemies[0]["hp"])
	main.engine.hero_atb = 99.0
	main.engine._process(0.1)
	await get_tree().process_frame
	print("hero normal attack dmg check:", hp_before, "->", main.engine.enemies[0]["hp"])
	if int(main.engine.enemies[0]["hp"]) >= hp_before:
		push_error("REGRESSION: Hero Commander normal attack did not deal damage!")
		get_tree().quit(1)
		return

	# Simulate real Wave 1 + Wave 2 kills through _process() to verify NO victory freeze loop!
	for en in main.engine.enemies:
		en["hp"] = 0
	await get_tree().process_frame
	assert(main.engine.wave_idx == 1, "Expected Wave 2!")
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
	print("Stage 1 stars:", st1_stars, " chest:", got_chest, " sweep_xp:", swp_res.get("xp", 0))
	if st1_stars < 3 or got_chest <= 0 or not bool(swp_res.get("ok", false)) or int(swp_res.get("xp", 0)) <= 0:
		push_error("REGRESSION: Star chest or sweep XP failed!")
		get_tree().quit(1)
		return

	print("ALL v1.0.0 SMOKE TESTS PASSED!")
	get_tree().quit(0)
