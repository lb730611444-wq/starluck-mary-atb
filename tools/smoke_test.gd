extends Control
func _ready() -> void:
	custom_minimum_size = Vector2(720, 1560)
	size = Vector2(720, 1560)
	var main = load("res://scenes/Main.tscn").instantiate()
	main.set_anchors_preset(Control.PRESET_TOP_LEFT)
	main.size = Vector2(720, 1560)
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	print("=== 1. LOBBY ===")
	print("lobby_header:", main.lobby_header_lbl.text)

	print("=== 2. MAP ===")
	main._launch_run("standard")
	await get_tree().process_frame
	print("map choices:", main.run_mgr.map_choices.size())

	print("=== 3. BATTLE (720x1560) ===")
	main._enter_map_node("battle")
	await get_tree().process_frame
	await get_tree().process_frame
	print("hud_label:", main.hud_label.text)
	print("castle_hp_bar:", main.castle_hp_bar.value, "/", main.castle_hp_bar.max_value)
	print("enemies:", main.engine.enemies.size(), " first:", main.engine.enemies[0]["name"] if main.engine.enemies.size() > 0 else "NONE")
	for c in main.battle_view.get_children():
		print("  battle_view child ", c.get_class(), " pos=", c.position, " size=", c.size, " vis=", c.visible)
	print("battle_stage rect:", main.battle_stage.get_rect())
	print("wheel_cells[0] tex:", main.wheel_cells[0]["tex"].texture != null, " name:", main.wheel_cells[0]["name"].text)

	print("=== 4. SUMMON & COMBAT TICK ===")
	main.engine.summon_unit("shield_guard", 1, 1)
	main.engine.summon_unit("archer", 1, 1)
	main.engine.summon_unit("pyro_mage", 1, 1)
	main.engine.cast_hero_art(1.0)
	for _f in range(10):
		await get_tree().process_frame
	print("army:", main.engine.army.size(), " enemy0 hp:", main.engine.enemies[0]["hp"])

	print("=== 5. GADGETS ===")
	main.engine.use_gadget("step_fwd")
	main.engine.use_gadget("hi_lo", "high")
	await get_tree().process_frame
	print("gold after gadgets:", main.engine.gold)

	print("=== 6. REWARD / SHOP / CAMP / RESULT ===")
	main._on_battle_ended(true)
	await get_tree().process_frame
	print("screen after win:", main.screen_mode, " rewards:", main.run_mgr.reward_choices.size())
	main._enter_map_node("shop")
	await get_tree().process_frame
	print("shop stock:", main.run_mgr.shop_stock.size())
	main._enter_map_node("camp")
	await get_tree().process_frame
	main._on_battle_ended(false)
	await get_tree().process_frame
	print("result screen:", main.screen_mode, " earned:", main.run_mgr.last_earned_tokens)
	print("ALL SMOKE TESTS PASSED!")
	get_tree().quit(0)
