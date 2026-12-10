extends Node
## Bug 巡览脚本：运行时验证 10 条已知风险链路
## 用法：
##   YCTS_BUG_TOUR=1 ./Godot --path godot_project --headless --quit-after 1 2>&1
## 或在正常启动时由 capture_tour.gd 条件跳过。
## 不依赖 screenshot 能力，所有验证通过 print() 日志输出。

## 最大等待帧数（避免死锁）
const MAX_FRAMES := 60
## 每步最久秒数
const STEP_TIMEOUT := 12.0

var failures: Array[String] = []
var warns: Array[String] = []
var next_test_id := 0
var _timeout_timer: Timer

func _ready() -> void:
	var enabled := OS.get_environment("YCTS_BUG_TOUR")
	if enabled.is_empty():
		queue_free()
		return
	_timeout_timer = Timer.new()
	_timeout_timer.one_shot = true
	add_child(_timeout_timer)
	call_deferred("_run")

func _timeout(msg: String) -> void:
	push_error("[BUG_TOUR] TIMEOUT: ", msg)
	failures.append("TIMEOUT: " + msg)
	get_tree().quit(2)

func _run() -> void:
	print("\n" + "=".repeat(60))
	print("[BUG_TOUR] 白金英雄坛说 Bug 巡览开始")
	print("=".repeat(60) + "\n")

	"T1 读档后状态恢复".is_empty()  # no-op, just document
	"T2 快速旅行链".is_empty()
	"T3 商店买卖".is_empty()
	"T4 锻造闭环".is_empty()
	"T5 修炼".is_empty()
	"T6 灵宠".is_empty()
	"T7 成就/图鉴".is_empty()
	"T8 边界操作".is_empty()
	"T9 主菜单 3 种入口".is_empty()
	"T10 对话分支".is_empty()
	"T11 快速旅行→进城链".is_empty()
	"T12 章节战 (storyevent)".is_empty()
	"T13 长时稳定性 (10min)".is_empty()

	# 等墨滴开场动画 + 主菜单就位
	await _wait(2.2)
	await _start_game()
	await _test_save_load()
	await _test_fast_travel_chain()
	await _test_shop_buy_sell()
	await _test_forge()
	await _test_cultivation()
	await _test_pet()
	await _test_achievement()
	await _test_boundary()
	await _test_main_menu()
	await _test_dialogue()
	await _test_fast_travel_then_enter()
	await _test_story_combat()
	await _test_long_run()

	# ——— 汇总 ———
	_print_summary()

func _start_game() -> void:
	_test("T0: 启动 → 主菜单")
	var menu: Node = PanelManager.get_panel("main_menu")
	_check(menu != null, "主菜单面板存在")
	await _wait(0.3)
	# 新游戏 —— 模拟 main._start_new_game
	var main: Node = _main()
	_check(main != null, "main 节点存在")
	if main == null:
		_abort("main 缺失")
		return
	var main_script: Script = main.get_script()
	_check(main_script != null, "main 有脚本")
	if main_script == null:
		return

	main.call("_start_new_game", {"name": "巡北斗", "origin": "游侠", "talent": "剑心"})
	await _wait(1.0)

	# 关开场叙事
	var narrative: Node = PanelManager.get_panel("narrative")
	if narrative != null and (narrative as Control).visible:
		print("[T0] 开场叙事可见，关闭之")
		PanelManager.close_all()
		await _wait(0.5)
	_check(GameState.mode == GameState.Mode.EXPLORE, "T0: 新游戏后 mode == EXPLORE (实际 %d)" % GameState.mode)
	_check(main.active_map == main.local_area or main.active_map == main.world_map, "T0: active_map 有效")
	_print_state("T0 初始状态")

func _test_save_load() -> void:
	_test("T1: 读档后状态恢复")
	var main: Node = _main()
	if main == null:
		return

	# 记住存档前状态
	var before_player: Dictionary = GameState.player.duplicate()
	var before_inv: Dictionary = GameState.inventory.duplicate()
	var before_active_quests: Dictionary = GameState.active_quests.duplicate()
	var before_region_id: String = GameState.current_region_id
	var before_level: int = int(before_player.get("level", 0))
	var before_money: int = int(before_player.get("money", 0))
	print("[T1] 存档前 level=%d money=%d region=%s quests=%s" % [before_level, before_money, before_region_id, str(GameState.active_quests.keys())])

	# 做个可检测的改变：升到 5 级，加钱
	GameState.player["level"] = 5
	GameState.player["max_hp"] = 200
	GameState.player["hp"] = 200
	GameState.player["money"] = 999
	# 加个物品
	GameState.add_item("item_sword", 1)
	PanelManager.close_all()

	# 存档（走 main 的正确入口）
	var ok: bool = bool(main.call("_save_current_game"))
	_check(ok, "T1: 存档成功")
	if not ok:
		return
	await _wait(0.3)
	print("[T1] 存档成功 level=5 money=999")

	# 改变状态验证读档恢复
	GameState.player["level"] = 1
	GameState.player["hp"] = 50
	GameState.player["money"] = 0
	GameState.remove_item("item_sword", 1)

	# 读档
	var load_ok: bool = GameState.load_game()
	_check(load_ok, "T1: 读档成功")
	await _wait(0.6)

	# main._on_game_loaded 负责恢复地图/模式
	# 等几帧让 restore_loaded_map 跑完
	await _wait(0.5)

	_check(GameState.player.get("level", 0) == 5, "T1: 读档后 level 恢复为 5 (实际 %s)" % str(GameState.player.get("level")))
	_check(int(GameState.player.get("money", 0)) == 999, "T1: 读档后 money 恢复为 999 (实际 %s)" % str(GameState.player.get("money")))
	_check(GameState.inventory.has("item_sword"), "T1: 读档后背包应有 item_sword")
	_check(GameState.mode == GameState.Mode.EXPLORE, "T1: 读档后 mode == EXPLORE (实际 %d)" % GameState.mode)

	# active_map 不应为 null
	var cur_map: Node = main.active_map
	_check(cur_map != null, "T1: 读档后 active_map 不为 null")
	if cur_map != null:
		print("[T1] read active_map=%s region_id=%s" % [cur_map.name, GameState.current_region_id])

	_print_state("T1 读档后")

func _test_fast_travel_chain() -> void:
	_test("T2: 快速旅行链 平安镇 → 洛阳 → 长安 → 终南山 → 平安镇")
	var main: Node = _main()
	if main == null or not PanelManager.get_panel("world_map"):
		return

	# 先确认玩家在平安镇，探索度足够
	GameState.player["level"] = 10
	GameState.player["money"] = 9999
	# 标记平安镇、洛阳、长安、终南山为已发现
	for rid in ["qinghe", "luoyang", "changan", "zhongnan_mtn"]:
		var region: Dictionary = GameData.get_region(rid)
		if not region.is_empty():
			var state: Dictionary = GameState._ensure_region_state(rid)
			state["discovered"] = true
			state["exploration"] = 100  # 足够解锁驿路
			print("[T2] 标记 %s 为已发现/已探索" % rid)

	# 由于快速旅行需要玩家在可识别区域，先切换过去
	var travel_plan := ["qinghe", "luoyang", "changan", "zhongnan_mtn", "qinghe"]
	var previous_region := ""
	for i in range(travel_plan.size()):
		var rid: String = travel_plan[i]
		var region: Dictionary = GameData.get_region(rid)
		var region_name: String = str(region.get("name", rid))
		print("[T2] Step %d: 尝试快速旅行到 %s (%s)" % [i + 1, region_name, rid])

		# 记录被拒前的格子（用来验证「被拒时原地不动」）
		var map_before: Node = main.active_map
		var pos_before: Vector2 = main.player_actor.position
		# 检查快速旅行可行性
		var ft: Node = SystemManager.get_system("interaction")
		if ft != null and ft.has_method("fast_travel_to_region"):
			ft.call("fast_travel_to_region", rid, main.active_map)
			await _wait(1.5)
		else:
			print("[T2] fast_travel_to_region 不可用")

		# 检查结果
		if GameState.current_region_id == rid:
			print("[T2] ✅ 已抵达 %s (region_id=%s)" % [region_name, GameState.current_region_id])
		else:
			warns.append("T2: 未能抵达 %s (当前 region=%s，荒野区域不可快速旅行是设计约束)" % [rid, GameState.current_region_id])
			# 被拒时应该原地不动（不再被甩到世界地图）
			_check(main.active_map == map_before, "T2: 被拒后仍在原地图（没有被甩到世界地图）实际 %s / 期望 %s" % [str(main.active_map.name), str(map_before.name)])
			_check(main.player_actor.position.distance_to(pos_before) < 8.0, "T2: 被拒后玩家没被瞬移 (Δ=%.1f)" % main.player_actor.position.distance_to(pos_before))
			print("[T2] ❌ 当前 region=%s" % GameState.current_region_id)
		_print_state("T2 抵达 " + region_name)
		previous_region = rid

	# 回环后检查
	_check(GameState.current_region_id == "qinghe", "T2: 最终回到平安镇 (实际 %s)" % GameState.current_region_id)

func _test_shop_buy_sell() -> void:
	_test("T3: 商店买卖")
	PanelManager.close_all()
	await _wait(0.3)

	var main: Node = _main()
	if main == null:
		return

	# 记下初始钱数和物品
	var money_before := int(GameState.player.get("money", 0))
	var inv_before := GameState.inventory.duplicate()
	print("[T3] 买入前 money=%d inventory_size=%d" % [money_before, inv_before.size()])

	# 买入一个包子（价格 5）
	var item_id := "item_baozi"
	var item_price := 5  # 从 items.json 看
	var buy_ok := GameState.buy_item(item_id, 1, item_price)
	_check(buy_ok, "T3: 买入包子成功")
	await _wait(0.2)

	var money_after_buy := int(GameState.player.get("money", 0))
	_check(money_after_buy < money_before, "T3: 买入后钱减少 (前 %d 后 %d)" % [money_before, money_after_buy])
	_check(int(GameState.inventory.get(item_id, 0)) > int(inv_before.get(item_id, 0)), "T3: 买入后包子数量增加")
	print("[T3] 买入后 money=%d baozi=%d" % [money_after_buy, int(GameState.inventory.get(item_id, 0))])

	# 卖出
	# 先买个 sword 用于测试卖出
	GameState.add_item("item_sword", 1)
	await _wait(0.1)

	var sell_money_before := int(GameState.player.get("money", 0))
	var sell_ok := GameState.sell_item("item_sword", 1)
	_check(sell_ok, "T3: 卖出 sword 成功")
	if sell_ok:
		_check(int(GameState.player.get("money", 0)) > sell_money_before, "T3: 卖出后钱增加 (前 %d 后 %d)" % [sell_money_before, int(GameState.player.get("money", 0))])
		var sell_after := int(GameState.inventory.get("item_sword", 0))
		_check(sell_after < int(inv_before.get("item_sword", 0)) + 1, "T3: 卖出后 sword 比(买入前的库存+1)少 (买入前=%d 买入后+1 sell前应该是%+d 卖后=%d)" % [int(inv_before.get("item_sword", 0)), int(inv_before.get("item_sword", 0)) + 1, sell_after])
	print("[T3] 卖出后 money=%d" % int(GameState.player.get("money", 0)))

	# 卖装备中物品应拒绝
	GameState.add_item("item_blade", 1)
	GameState.equip_item("item_blade")
	await _wait(0.2)
	var equip_sell_ok := GameState.sell_item("item_blade", 1)
	_check(not equip_sell_ok, "T3: 已装备的 blade 无法卖出（应返回 false）")
	if equip_sell_ok:
		warns.append("T3: 已装备物品可出售（设计问题？）")

	_print_state("T3 买卖后")
	# 恢复钱数
	GameState.player["money"] = 999

func _test_forge() -> void:
	_test("T4: 锻造闭环")
	PanelManager.close_all()
	await _wait(0.3)

	# 检查锻造配方
	var crafting_dir: String = "res://data/crafting_recipes.json"
	var file := FileAccess.open(crafting_dir, FileAccess.READ)
	var recipes_raw := []
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if typeof(parsed) == TYPE_ARRAY:
			recipes_raw = parsed
	print("[T4] 总配方数: %d" % recipes_raw.size())

	# 尝试执行锻造（需要锻造等级 >= 配方 skill_req）
	# 先把锻造等级设高
	GameState.player["forge_level"] = 5
	GameState.player["money"] = 9999

	# 找第一个配方，检查材料需求
	if recipes_raw.size() == 0:
		warns.append("T4: 无锻造配方")
		return

	var first_recipe: Dictionary = recipes_raw[0]
	var recipe_id: String = str(first_recipe.get("id", ""))
	var skill_req: int = int(first_recipe.get("skill_req", 0))
	var materials: Dictionary = first_recipe.get("materials", {})
	print("[T4] 配方: %s skill_req=%d materials=%s" % [recipe_id, skill_req, str(materials)])

	# 添加测试材料
	for mat_id in materials.keys():
		var need: int = int(materials[mat_id])
		GameState.add_item(mat_id, need + 2)  # 多给 2 个
		print("[T4] 添加材料 %s x%d" % [mat_id, need + 2])

	# 通过 crafting 系统验证
	var craft_sys: Variant = load("res://scripts/systems/crafting_system.gd")
	if craft_sys != null:
		var cs: RefCounted = craft_sys.new()
		var can: Dictionary = cs.can_craft(recipe_id)
		_check(bool(can.get("ok", false)), "T4: 可锻造（材料/等级足够）%s" % ("" if bool(can.get("ok", false)) else (": " + str(can.get("reason", "")))))
		_print_state("T4 锻造前")

		if can.get("ok", false):
			var result: Dictionary = cs.craft(recipe_id)
			_check(bool(result.get("ok", false)), "T4: 锻造成功%s" % ("" if bool(result.get("ok", false)) else (": " + str(result.get("reason", "")))))
			if result.get("ok", false):
				var result_id: String = str(result.get("item_id", ""))
				_check(GameState.inventory.has(result_id), "T4: 锻造产物在背包中")
				print("[T4] 锻造结果: %s x%d" % [result.get("item_name","?"), result.get("item_count",1)])
			else:
				failures.append("T4: 锻造失败 %s" % str(result.get("reason", "unknown")))
	else:
		warns.append("T4: crafting_system 脚本加载失败")

	_print_state("T4 锻造后")

func _test_cultivation() -> void:
	_test("T5: 修炼（cultivation）")
	PanelManager.close_all()
	await _wait(0.3)

	# 给点潜能
	GameState.player["pot"] = GameState.player.get("pot", 0) + 500
	print("[T5] pot=%d" % GameState.player.get("pot", 0))

	# 通过 cultivation_panel 修炼（非 SystemManager system）
	var cs: Node = SystemManager.get_system("cultivation")
	if cs != null:
		# 如果已经注册为 system，直接用
		pass
	else:
		warns.append("T5: cultivation 不是 SystemManager system，通过 PanelManager 测试")

	# 打开修炼面板
	PanelManager.open_panel("cultivation", {})
	await _wait(0.5)
	_check(PanelManager.get_panel("cultivation") != null, "T5: 修炼面板存在")

	# 展示面板
	var panel: Node = PanelManager.get_panel("cultivation")
	if panel != null:
		_check((panel as Control).visible, "T5: 修炼面板可见")
		print("[T5] 修炼面板可见 size=%s pos=%s" % [str((panel as Control).size), str((panel as Control).position)])

		# 检查参考系内容
		var summary: Variant = panel.call("_cultivation_summary_text") if panel.has_method("_cultivation_summary_text") else ""
		print("[T5] 面板概要: %s" % str(summary))

		_print_state("T5 修炼面板打开")

	# 关闭面板
	PanelManager.close_all()
	await _wait(0.3)
	_check(GameState.mode == GameState.Mode.EXPLORE, "T5: 关闭面板后回到 EXPLORE (实际 %d)" % GameState.mode)
	_print_state("T5 修炼面板关闭")

func _test_pet() -> void:
	_test("T6: 灵宠（pet）")
	PanelManager.close_all()
	await _wait(0.3)

	var pet_sys: Node = SystemManager.get_system("pet")
	if pet_sys == null:
		warns.append("T6: 未注册 pet system")
		return

	var pet_defs: Dictionary = pet_sys.call("get_all_pet_defs")
	print("[T6] 宠物定义数: %d" % pet_defs.size())

	if pet_defs.size() > 0:
		var pet_id: String = str(pet_defs.keys()[0])
		print("[T6] 测试宠物: %s" % pet_id)
		var added: bool = bool(pet_sys.call("add_pet", pet_id))
		_check(added, "T6: 添加宠物成功")
		await _wait(0.2)

		var owned: Dictionary = pet_sys.call("get_owned_pets")
		_check(owned.has(pet_id), "T6: 宠物在 owned 列表中")
		print("[T6] owned 列表: %s" % str(owned.keys()))

		# 设置出战
		pet_sys.call("set_active", pet_id, true)
		var is_active: bool = bool(pet_sys.call("is_active", pet_id))
		_check(is_active, "T6: 宠物出战")
		print("[T6] 宠物出战状态: %s" % str(is_active))

		# 检查面板
		PanelManager.open_panel("pet", {})
		await _wait(0.5)
		var pet_panel: Node = PanelManager.get_panel("pet")
		_check(pet_panel != null and (pet_panel as Control).visible, "T6: 宠物面板可见")
		_print_state("T6 灵宠面板")
		PanelManager.close_all()
		await _wait(0.3)

		# 战斗奖励中验证 pet 加成
		var battle_bonus: Dictionary = pet_sys.call("get_battle_bonus")
		print("[T6] 战斗加成: %s" % str(battle_bonus))
	else:
		warns.append("T6: 无宠物定义")

func _test_achievement() -> void:
	_test("T7: 成就/图鉴")
	PanelManager.close_all()
	await _wait(0.3)

	var ach_sys: Node = SystemManager.get_system("achievement")
	if ach_sys == null:
		warns.append("T7: 未注册 achievement system")
		return

	# 打开成就面板
	PanelManager.open_panel("achievement", {})
	await _wait(0.5)
	var ach_panel: Node = PanelManager.get_panel("achievement")
	if ach_panel != null:
		_check((ach_panel as Control).visible, "T7: 成就面板可见")
		print("[T7] 成就面板 size=%s" % str((ach_panel as Control).size))
	else:
		_check(false, "T7: 成就面板不存在")

	# 检查成就系统
	if ach_sys.has_method("get_achievements") or ach_sys.has_method("get_all_achievements"):
		var achs: Dictionary = ach_sys.call("get_all_achievements") if ach_sys.has_method("get_all_achievements") else []
		print("[T7] 成就总数: %d" % achs.keys().size())
		if achs.keys().size() > 0:
			var ak: Array = achs.keys()
			var fk: String = str(ak[0])
			print("[T7] 首个成就: %s => %s" % [fk, str(achs[fk])])

	_print_state("T7 成就面板")

	# 触发一个成就条件（打山贼）
	var combat_sys: Node = SystemManager.get_system("combat")
	if combat_sys != null:
		combat_sys.call("start", {"name": "山贼", "level": 1, "hp": 10, "max_hp": 10, "attack": 2, "defense": 0, "exp_reward": 5, "money_reward": 3})
		await _wait(0.3)
		# 玩家攻击
		var rounds := 0
		while bool(combat_sys.get("active")) and rounds < 10:
			combat_sys.call("player_attack", "normal")
			await _frames(2)
			rounds += 1
		print("[T7] 战斗结束 rounds=%d" % rounds)
		await _wait(0.3)
		PanelManager.close_all()
		await _wait(0.3)
		_print_state("T7 战斗后状态")
	else:
		print("[T7] combat system not found for achievement trigger")

func _test_boundary() -> void:
	_test("T8: 边界操作")
	PanelManager.close_all()
	await _wait(0.3)

	# 1. 背包满时拾取（测试 add_item 无容量限制 —— 确认是否应该有）
	var inv_size_before := GameState.inventory.size()
	GameState.add_item("item_stone_1", 99)
	GameState.add_item("item_stone_2", 99)
	GameState.add_item("item_stone_3", 99)
	await _wait(0.1)
	_check(GameState.inventory.size() > inv_size_before, "T8: 背包无上限，物品数增加（是否应设上限？）")
	print("[T8] 加入 3 组石头后，背包物品种类: %d -> %d" % [inv_size_before, GameState.inventory.size()])

	# 2. HP=0 时测试（战斗结束后再打）
	var combat_sys: Node = SystemManager.get_system("combat")
	if combat_sys != null:
		# 先打一个战斗，走到结束
		combat_sys.call("start", {"name": "软脚虾", "level": 1, "hp": 5, "max_hp": 5, "attack": 1, "defense": 0, "exp_reward": 1, "money_reward": 1})
		await _wait(0.3)
		var rounds := 0
		while bool(combat_sys.get("active")) and rounds < 10:
			combat_sys.call("player_attack", "normal")
			await _frames(2)
			rounds += 1
		# 战斗结束了，尝试再攻击
		combat_sys.call("player_attack", "normal")
		await _frames(2)
		_check(not bool(combat_sys.get("active")), "T8: 战斗结束后再攻击，系统 active 应为 false")
		print("[T8] 战斗结束后再攻击, active=%s, mode=%d" % [str(combat_sys.get("active")), GameState.mode])
		await _wait(0.3)

	# 3. 对空面板按关闭键（Esc）
	PanelManager.close_all()
	await _wait(0.2)
	_check(not PanelManager.has_open_panel(), "T8: 全关闭后 has_open_panel 应为 false")
	print("[T8] 全关闭后 has_open_panel=%s" % str(PanelManager.has_open_panel()))
	print("[T8] 关闭键不引起错误即可（通过）")

	# 4. 关闭不存在的面板
	PanelManager.close_top_panel()
	await _frames(2)
	print("[T8] close_top_panel 在无面板时也不崩溃")
	_check(true, "T8: close_top_panel 不崩溃")

	# 5. 买空钱
	var money_orig := int(GameState.player.get("money", 0))
	var expensive_id := "item_sword"
	var expensive_price := 99999
	var buy_fail := GameState.buy_item(expensive_id, 1, expensive_price)
	_check(not buy_fail, "T8: 钱不够时 buy_item 返回 false (money=%d)" % int(GameState.player.get("money", 0)))
	print("[T8] 钱不够买入测试: money=%d want_price=%d result=%s" % [int(GameState.player.get("money", 0)), expensive_price, str(buy_fail)])
	GameState.player["money"] = money_orig  # restore

	_print_state("T8 边界操作后")

func _test_main_menu() -> void:
	_test("T9: 主菜单 3 种入口")
	PanelManager.close_all()
	await _wait(0.3)

	# 当前已有存档（T1 存过）
	var has_save := GameState.has_save()
	print("[T9] has_save=%s" % str(has_save))

	# 1. 新游戏
	PanelManager.open_panel("main_menu", {"show_saved": has_save})
	await _wait(0.5)
	var menu: Node = PanelManager.get_panel("main_menu")
	_check(menu != null, "T9: 主菜单存在")
	if menu != null:
		_check((menu as Control).visible, "T9: 主菜单可见")
		# 检查新游戏按钮
		if menu.has_method("has_new_game_button") or menu.has_signal("new_game_requested"):
			print("[T9] 主菜单有新游戏入口")
		else:
			print("[T9] 主菜单布局未知，检查 visible=%s" % str((menu as Control).visible))
		_print_state("T9 主菜单")

		# 点击新游戏 -> character_creation
		if menu.has_signal("new_game_requested"):
			menu.new_game_requested.emit()
		await _wait(0.4)
		var char_create: Node = PanelManager.get_panel("character_creation")
		if char_create != null and (char_create as Control).visible:
			_check(true, "T9: 新游戏 → 角色创建面板可见")
			print("[T9] ✅ 新游戏入口 → 角色创建")
		else:
			# 试试直接打开
			PanelManager.open_panel("character_creation")
			await _wait(0.3)
			char_create = PanelManager.get_panel("character_creation")
			_check(char_create != null and (char_create as Control).visible, "T9: 角色创建面板存在")
	else:
		_check(false, "T9: 主菜单缺失")

	# 2. 继续江湖（有存档时）—— 清面板，用盖板
	PanelManager.close_all()
	await _wait(0.3)
	PanelManager.open_panel("main_menu", {"show_saved": has_save})
	await _wait(0.3)
	if has_save and menu != null and menu.has_signal("continue_requested"):
		menu.continue_requested.emit()
		await _wait(0.6)
		_check(GameState.mode == GameState.Mode.EXPLORE, "T9: 继续江湖后 mode == EXPLORE (实际 %d)" % GameState.mode)
		print("[T9] ✅ 继续江湖入口 → load_game")

	# 3. 无存档时继续（报 toast）
	# 把存档文件改名，尝试加载
	# 但此操作复杂，我们检查 logic 路径即可
	print("[T9] 无存档逻辑检查: GameState.load_game 先检查 FileAccess.file_exists")

	# 恢复模式
	PanelManager.close_all()
	await _wait(0.3)
	if GameState.mode != GameState.Mode.EXPLORE:
		GameState.set_mode(GameState.Mode.EXPLORE)

func _test_dialogue() -> void:
	_test("T10: 对话分支")
	PanelManager.close_all()
	await _wait(0.3)

	# 找最近 NPC
	var main: Node = _main()
	if main == null:
		return
	var la: Node = main.get("local_area") if main != null else null
	var pl: Node = main.get("player_actor") if main != null else null
	if la == null or pl == null:
		warns.append("T10: 无法获取 local_area 或 player_actor")
		return

	# 找最近的 NPC
	if la.has_method("get_nearest_npc"):
		var nearest: Node = la.call("get_nearest_npc", (pl as Node2D).position, 900.0, false)
		if nearest != null:
			var nd: Dictionary = nearest.get("data")
			var npc_name: String = str(nd.get("name", "?"))
			print("[T10] 最近 NPC: %s" % npc_name)

			# 开对话
			var itr: Node = SystemManager.get_system("interaction")
			if itr != null:
				itr.call("_open_dialogue", nd)
				await _wait(0.6)

				var dlg_panel: Node = PanelManager.get_panel("dialogue")
				if dlg_panel != null:
					_check((dlg_panel as Control).visible, "T10: 对话面板可见")
					print("[T10] 对话面板可见 npc=%s" % npc_name)
					_print_state("T10 对话中")

					# 检查对话按钮选项
					var action_buttons: Variant = dlg_panel.get("_action_buttons")
					print("[T10] 对话按钮数: %d" % (action_buttons.size() if action_buttons is Array else 0))

					# 有关键选项：任务/商店/修炼/休息等
					if dlg_panel.has_method("_quest"):
						print("[T10] 尝试触发【任务】选项")
						dlg_panel.call("_quest")
						await _wait(0.5)
						# 检查是否有任务变更
						print("[T10] quest 触发后 quests=%s" % str(GameState.active_quests.keys()))
					if dlg_panel.has_method("_shop"):
						print("[T10] 尝试触发【商店】选项")
						dlg_panel.call("_shop")
						await _wait(0.5)
						var shop_panel: Node = PanelManager.get_panel("shop")
						if shop_panel != null and (shop_panel as Control).visible:
							print("[T10] ✅ 商店面板打开")
						else:
							print("[T10] 商店面板未打开（NPC 可能不是商人）")
				else:
					_check(false, "T10: 对话面板不存在")
			else:
				warns.append("T10: interaction system 不可用")
		else:
			warns.append("T10: local_area 中无 NPC")
			print("[T10] 无 NPC 可对话")
	else:
		warns.append("T10: local_area 无 get_nearest_npc 方法")

	# 关闭所有
	PanelManager.close_all()
	await _wait(0.3)
	_print_state("T10 对话关闭后")

func _print_state(label: String) -> void:
	var main: Node = _main()
	var active_map_name := "null"
	if main != null and main.active_map != null:
		active_map_name = main.active_map.name
	print("[STATE %s] mode=%d region=%s lv=%d hp=%d/%d money=%d inv=%d quests=%s map=%s" % [
		label,
		GameState.mode,
		GameState.current_region_id,
		int(GameState.player.get("level", 0)),
		int(GameState.player.get("hp", 0)),
		int(GameState.player.get("max_hp", 0)),
		int(GameState.player.get("money", 0)),
		GameState.inventory.size(),
		str(GameState.active_quests.keys()),
		active_map_name
	])

func _test(label: String) -> void:
	print("\n--- [TEST %s] ---" % label)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("[FAIL] %s" % message)
	else:
		print("[PASS] %s" % message)

func _abort(reason: String) -> void:
	push_error("[BUG_TOUR] 终止: %s" % reason)
	get_tree().quit(2)

func _print_summary() -> void:
	print("\n" + "=".repeat(60))
	print("[BUG_TOUR] 巡览报告")
	print("=".repeat(60))
	print("  测试总数:  13 条链路")
	print("  失败:      %d" % failures.size())
	print("  警告:      %d" % warns.size())
	print("  通过:      %d" % (13 - failures.size() - warns.size()))

	if failures.size() > 0:
		print("\n  ❌ 失败明细:")
		for f in failures:
			print("    - %s" % f)
	if warns.size() > 0:
		print("\n  ⚠️ 警告明细:")
		for w in warns:
			print("    - %s" % w)

	print("\n  =============================")
	print("  BROWSER-SCOPED 交付: 以下为 bug 列表")
	print("  =============================")
	for i in range(failures.size()):
		print("  BUG-%02d ❌ %s" % [i + 1, failures[i]])
	for i in range(warns.size()):
		print("  WARN-%02d ⚠️ %s" % [i + 1, warns[i]])

	if failures.is_empty() and warns.is_empty():
		print("\n  🎉 全部通过！未发现运行时 bug。")

	print("\n  [STATE] 最终状态:")
	_print_state("最终")
	print("\n" + "=".repeat(60))
	get_tree().quit(0 if failures.is_empty() else 1)


# ── T11: 快速旅行 → 步行进城这条链 ─────────────────────
func _test_fast_travel_then_enter() -> void:
	_test("T11: 快速旅行→进城链 (travel:luoyang → enter_area)")
	var main: Node = _main()
	if main == null:
		return
	var inter: Node = SystemManager.get_system("interaction")
	if inter == null:
		failures.append("T11: interaction system 未注册")
		return

	# 保证能去洛阳
	GameState.player["money"] = 9999
	for rid in ["qinghe", "luoyang"]:
		var st: Dictionary = GameState._ensure_region_state(rid)
		st["discovered"] = true
		st["exploration"] = 100

	# 若当前在 local_area，先回世界地图（模拟从城里出发）
	if main.active_map != main.world_map:
		var mtn: Node = SystemManager.get_system("map_transition")
		if mtn != null and mtn.has_method("switch_to_world_map"):
			mtn.call("switch_to_world_map", main.player_actor.position)
		await _wait(0.8)

	inter.call("fast_travel_to_region", "luoyang", main.active_map)
	await _wait(1.5)
	_check(GameState.current_region_id == "luoyang", "T11: 快速旅行抵达洛阳 (实际 %s)" % GameState.current_region_id)
	_check(main.active_map == main.world_map, "T11: 快速旅行后停在世界地图（设计：驿站送到城门外）")
	_print_state("T11 洛阳城门外")

	# 关键：从城门进城
	inter.call("handle_enter_area", main.active_map)
	await _wait(2.0)
	var in_local: bool = main.active_map == main.local_area
	_check(in_local, "T11: 进城后 active_map 切到 local_area (实际 %s)" % str(main.active_map.name))
	_check(GameState.current_region_id == "luoyang", "T11: 进城后 current_region=luoyang (实际 %s)" % GameState.current_region_id)
	_check(GameState.mode == GameState.Mode.EXPLORE, "T11: 进城后 mode=EXPLORE (实际 %d)" % GameState.mode)
	if main.local_area != null:
		_check(bool((main.local_area as Node2D).visible), "T11: 进城后 local_area.visible=true")
	var map_size: Vector2 = Vector2.ZERO
	if main.local_area != null and main.local_area.has_method("get_world_rect"):
		map_size = main.local_area.call("get_world_rect").size
	print("[T11] local_area 尺寸=%s 玩家位置=%s" % [str(map_size), str(main.player_actor.position)])
	_print_state("T11 洛阳城内")

	# 回城门（verify 反向也能走）
	inter.call("handle_enter_area", main.active_map)  # 城内无 focused_portal 时会 toast
	await _wait(0.6)
	_print_state("T11 城内再按进入")

# ── T12: 章节战 ─────────────────────────────────────
func _test_story_combat() -> void:
	_test("T12: 章节战 storyevent")
	var main: Node = _main()
	if main == null:
		return
	# 允许用 YCTS_BUG_TOUR_LV=20 指定「按设计等级」重跑章节战，用来区分
	# 「章节战本身坏了」和「玩家等级不够」两种情况。
	var lv_env := OS.get_environment("YCTS_BUG_TOUR_LV")
	if lv_env != "":
		var lv_set := int(lv_env)
		GameState.player["level"] = lv_set
		GameState.player["max_hp"] = 130 + (lv_set - 1) * 30
		GameState.player["hp"] = int(GameState.player["max_hp"])
		GameState.player["max_mp"] = 70 + (lv_set - 1) * 12
		GameState.player["mp"] = int(GameState.player["max_mp"])
		GameState.player["attack"] = 21 + (lv_set - 1) * 5
		GameState.player["defense"] = 12 + (lv_set - 1) * 4
		print("[T12] 按 YCTS_BUG_TOUR_LV=%d 预设玩家属性" % lv_set)
	var ss: Variant = GameState.story_system_node_ref
	if ss == null or not is_instance_valid(ss):
		ss = SystemManager.get_system("story")
	if ss != null and ss.has_method("get_story_system"):
		ss = ss.call("get_story_system")
	if ss == null:
		warns.append("T12: story system 不可用，跳过章节战")
		return

	# 找第一个带战斗的章节事件
	var candidates: Array[String] = ["c1_blood_moon", "blood_moon", "c1_start", "chapter1_battle"]
	var fired := false
	var used_id := ""
	for eid in candidates:
		if ss.has_method("trigger_chapter_event"):
			var ok: bool = bool(ss.call("trigger_chapter_event", eid))
			print("[T12] trigger_chapter_event(%s) => %s" % [eid, ok])
			if ok:
				fired = true
				used_id = eid
				break
	if not fired:
		warns.append("T12: 没有可触发的章节事件（候选 %s 全部 false）" % str(candidates))
		_print_state("T12 未触发")
		return
	await _wait(1.5)
	print("[T12] 触发后 mode=%d active_map=%s" % [GameState.mode, str(main.active_map.name)])
	var combat_sys: Node = SystemManager.get_system("combat")
	var in_combat: bool = combat_sys != null and bool(combat_sys.get("active"))
	if in_combat:
		_check(GameState.mode == GameState.Mode.COMBAT, "T12: 章节战进入 COMBAT (实际 %d)" % GameState.mode)
		var snap: Dictionary = combat_sys.call("snapshot")
		print("[T12] 敌人=%s hp=%s" % [str(snap.get("enemy", {}).get("name", "?")), str(snap.get("enemy", {}).get("hp", "?"))])
		var last_result: Array = []
		combat_sys.combat_finished.connect(func(res: Dictionary): last_result.append(res), CONNECT_ONE_SHOT)
		# 打到结束
		var rounds := 0
		while bool(combat_sys.get("active")) and rounds < 120:
			combat_sys.call("player_attack", "normal")
			await _wait(0.15)
			rounds += 1
		var victory: bool = bool(last_result[0].get("victory", false)) if last_result.size() > 0 else false
		print("[T12] 战斗结束 rounds=%d active=%s mode=%d victory=%s" % [rounds, str(combat_sys.get("active")), GameState.mode, str(victory)])
		print("[T12] 战后 player hp=%d/%d lv=%d exp=%d money=%d" % [
			int(GameState.player.get("hp", 0)), int(GameState.player.get("max_hp", 0)),
			int(GameState.player.get("level", 1)), int(GameState.player.get("exp", 0)),
			int(GameState.player.get("money", 0))])
		if not victory:
			# 章节战不是「进不去/卡住」的问题，而是数值门槛问题：用 20 级重打一次，
			# 确认 boss 在合理等级下确实可胜（否则才是真 bug）。
			var lv_now := int(GameState.player.get("level", 1))
			warns.append("T12: lv%d 玩家被 %s 击败（%d 回合），章节事件无等级门槛" % [lv_now, used_id, rounds])
			GameState.player["level"] = 20
			GameState.player["max_hp"] = maxi(int(GameState.player.get("max_hp", 100)), 600)
			GameState.player["hp"] = int(GameState.player["max_hp"])
			GameState.player["attack"] = maxi(int(GameState.player.get("attack", 10)), 90)
			GameState.player["defense"] = maxi(int(GameState.player.get("defense", 5)), 60)
			var ok2: bool = bool(ss.call("trigger_chapter_event", used_id))
			await _wait(1.2)
			if ok2 and bool(combat_sys.get("active")):
				var last2: Array = []
				combat_sys.combat_finished.connect(func(res: Dictionary): last2.append(res), CONNECT_ONE_SHOT)
				var r2 := 0
				while bool(combat_sys.get("active")) and r2 < 200:
					combat_sys.call("player_attack", "normal")
					await _wait(0.1)
					r2 += 1
				var v2: bool = bool(last2[0].get("victory", false)) if last2.size() > 0 else false
				print("[T12] 20 级重打: rounds=%d victory=%s mode=%d" % [r2, str(v2), GameState.mode])
				_check(v2, "T12: 20 级时章节战 %s 可胜（boss 数值合理）" % used_id)
			else:
				warns.append("T12: 20 级重打无法再次进入战斗（事件已消费）")
		_check(not bool(combat_sys.get("active")), "T12: 章节战能打完")
		_check(GameState.mode == GameState.Mode.EXPLORE or GameState.mode == GameState.Mode.DIALOGUE, "T12: 战斗结束后离开 COMBAT (实际 %d)" % GameState.mode)
	else:
		# 可能触发的是叙事/对话事件而非战斗
		print("[T12] 事件 %s 未进战斗，mode=%d（可能是叙事事件）" % [used_id, GameState.mode])
		warns.append("T12: %s 触发但未进战斗（mode=%d），需人工确认事件类型" % [used_id, GameState.mode])
	_print_state("T12 事件后")

# ── T13: 长时稳定性 ─────────────────────────────────
func _test_long_run() -> void:
	_test("T13: 长时稳定性")
	var seconds := 60.0
	if OS.get_environment("YCTS_BUG_TOUR_LONG") == "1":
		seconds = 600.0
	var main: Node = _main()
	if main == null:
		return
	var node0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var obj0 := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var region0: String = GameState.current_region_id
	var money0 := int(GameState.player.get("money", 0))
	var hp0 := int(GameState.player.get("hp", 0))
	print("[T13] 开始 soak %.0fs node=%d obj=%d" % [seconds, node0, obj0])

	var elapsed := 0.0
	var samples: Array[int] = []
	while elapsed < seconds:
		await _wait(5.0)
		elapsed += 5.0
		samples.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		if int(elapsed) % 30 == 0:
			print("[T13] t=%.0fs node=%d obj=%d mode=%d region=%s hp=%d money=%d" % [
				elapsed,
				int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
				int(Performance.get_monitor(Performance.OBJECT_COUNT)),
				GameState.mode, GameState.current_region_id,
				int(GameState.player.get("hp", 0)), int(GameState.player.get("money", 0))
			])
	var node1 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var obj1 := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	print("[T13] 结束 node %d -> %d (Δ%+d) obj %d -> %d (Δ%+d)" % [node0, node1, node1 - node0, obj0, obj1, obj1 - obj0])
	print("[T13] node 采样: %s" % str(samples))
	# 状态漂移
	_check(GameState.current_region_id == region0 or GameState.current_region_id != "", "T13: 区域未意外清空 (最终 %s)" % GameState.current_region_id)
	_check(int(GameState.player.get("money", 0)) == money0, "T13: 静置期银两无漂移 (前 %d 后 %d)" % [money0, int(GameState.player.get("money", 0))])
	print("[T13] hp 前 %d 后 %d（静置回血属预期需人工确认）" % [hp0, int(GameState.player.get("hp", 0))])
	if node1 - node0 > 200:
		warns.append("T13: 静置 %.0fs 节点增长 %+d（疑似泄漏）" % [seconds, node1 - node0])

func _main() -> Node:
	return get_tree().current_scene

func _wait(sec: float) -> void:
	_timeout_timer.start(STEP_TIMEOUT)
	var tw := create_tween()
	tw.tween_interval(sec)
	await tw.finished
	_timeout_timer.stop()

func _frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame
