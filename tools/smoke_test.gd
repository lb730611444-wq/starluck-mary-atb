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

	print("=== 1. LOBBY TUTORIAL (STEPS 1-3) & 5-TAB UI COVERAGE ===")
	print("lobby_header:", main.lobby_header_lbl.text)
	if not main.tutorial_overlay.visible:
		push_error("REGRESSION: Lobby tutorial did not auto-start on fresh save!")
		get_tree().quit(1)
		return
	for _t: int in range(3):
		main.tutorial_overlay._on_next()
		await get_tree().process_frame
	if main.tutorial_overlay.visible or not bool(SaveManager.meta.get("tutorial_lobby_done", false)):
		push_error("REGRESSION: Lobby tutorial did not complete cleanly!")
		get_tree().quit(1)
		return
	for tab in ["stage", "equip", "camp", "talents", "dungeon", "stage"]:
		main.lobby_tab = tab
		main._refresh_lobby()
		await get_tree().process_frame
		if tab == "camp":
			for sub in ["units", "machine", "gadgets"]:
				main.camp_subtab = sub
				main._refresh_lobby()
				await get_tree().process_frame
		elif tab == "equip":
			main.show_evo_drawer = true
			main._refresh_lobby()
			await get_tree().process_frame
			var merged: int = SaveManager.auto_merge_all_equipment()
			print("auto_merge_all_equipment merged:", merged)
			if merged < 1:
				push_error("REGRESSION: Starter duplicate iron_sword did not auto-merge!")
				get_tree().quit(1)
				return
			main.show_evo_drawer = false
			main._refresh_lobby()
			await get_tree().process_frame

	print("=== 2. MAP & BATTLE 1 + BATTLE TUTORIAL (STEPS 4-6) + FINGERTIP BUTTON CHECK ===")
	main._launch_run("standard")
	await get_tree().process_frame
	main._enter_map_node("battle")
	await get_tree().process_frame
	await get_tree().process_frame
	print("hud_label:", main.hud_label.text)
	print("battle tutorial active:", main.tutorial_overlay.visible, " paused:", main.engine.paused)
	if not main.tutorial_overlay.visible or not main.engine.paused:
		push_error("REGRESSION: Battle tutorial did not auto-pause combat on first battle!")
		get_tree().quit(1)
		return
	for _bt: int in range(3):
		main.tutorial_overlay._on_next()
		await get_tree().process_frame
	if main.tutorial_overlay.visible or main.engine.paused:
		push_error("REGRESSION: Battle tutorial did not unpause combat after finishing!")
		get_tree().quit(1)
		return
	print("spin_btn size:", main.spin_btn.size, " gadget count:", main.gadget_buttons.size())
	if main.spin_btn.custom_minimum_size.y < 110.0:
		push_error("REGRESSION: Spin button too small for fingertip!")
		get_tree().quit(1)
		return
	for gb in main.gadget_buttons.values():
		if gb.custom_minimum_size.y < 80.0:
			push_error("REGRESSION: Battle gadget button too small for fingertip!")
			get_tree().quit(1)
			return

	# Verify Hero Commander live ATB normal attack triggers and damages enemy 0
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
	await get_tree().process_frame # Advances to Wave 2
	assert(main.engine.wave_idx == 1, "Expected Wave 2!")
	for en in main.engine.enemies:
		en["hp"] = 0
	await get_tree().process_frame # Triggers Victory once
	var bag_after_win: int = SaveManager.meta["equip_bag"].size()

	# Pump 30 extra frames after victory — battle_end_count MUST stay 1 and equip_bag MUST NOT grow!
	for _f: int in range(30):
		await get_tree().process_frame
	print("battle_end_count after 30 post-win frames:", battle_end_count, " screen:", main.screen_mode)
	if battle_end_count != 1:
		push_error("REGRESSION: battle_ended fired %d times instead of 1!" % battle_end_count)
		get_tree().quit(1)
		return
	if SaveManager.meta["equip_bag"].size() != bag_after_win:
		push_error("REGRESSION: equip_bag grew after victory!")
		get_tree().quit(1)
		return

	# Verify Stage 1 earned 3 stars, star chest claim works, and quick sweep works!
	var st1_stars: int = SaveManager.get_stage_stars(1)
	print("Stage 1 earned stars:", st1_stars)
	if st1_stars < 3:
		push_error("REGRESSION: Expected 3 stars on full HP clear, got %d!" % st1_stars)
		get_tree().quit(1)
		return
	var got_chest: int = SaveManager.claim_stage_chest(1, 1)
	var swp_res: Dictionary = SaveManager.sweep_stage(1)
	print("Chest 1 reward:", got_chest, " Sweep ok:", swp_res.get("ok", false))
	if got_chest <= 0 or not bool(swp_res.get("ok", false)):
		push_error("REGRESSION: Star chest claim or quick sweep failed!")
		get_tree().quit(1)
		return

	print("=== 3. REWARD -> F2 -> DEFEAT -> LOBBY -> RUN 2 ===")
	main.run_mgr.advance_floor()
	main._switch_screen("map")
	await get_tree().process_frame
	main._enter_map_node("battle")
	await get_tree().process_frame
	main.engine.summon_unit("shield_guard", 1, 1)
	main.engine.summon_unit("archer", 1, 1)
	main.engine.cast_hero_art(1.0)
	main.engine.use_gadget("step_fwd")
	main.engine.use_gadget("hi_lo", "high")
	await get_tree().process_frame

	# Simulate defeat cleanly and verify 2nd run launches with zero errors
	main.engine.castle_hp = 0
	main.engine.stop_battle()
	main._on_battle_ended(false)
	for _f: int in range(15):
		await get_tree().process_frame
	assert(main.screen_mode == "result", "Expected result screen")
	main._switch_screen("lobby")
	await get_tree().process_frame
	main._launch_run("standard")
	main._enter_map_node("battle")
	await get_tree().process_frame
	assert(main.engine.battle_active and main.engine.enemies.size() > 0, "Expected 2nd run battle active")

	print("ALL SMOKE TESTS PASSED!")
	get_tree().quit(0)
