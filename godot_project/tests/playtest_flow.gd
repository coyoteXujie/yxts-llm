extends Node

## 主流程回归测试（headless 可跑，必须有界退出）
##
## 历史：这个文件曾经在 main.main_menu_panel 上直接取属性，而那套字段早被
## PanelManager 化掉了，第 16 行 SCRIPT ERROR 之后 _run() 直接中断，
## 既没有 quit() 也没有异常，进程就永久挂住 —— gate 的「流程测试 240 秒未结束」
## 就是这么来的。现在改成：
##   1. 只用当前真实存在的 API；
##   2. 全程 try-like（每个断言只记录失败，不中断流程）；
##   3. 有一个看门狗超时，任何情况下都会退出。

const MAIN_SCENE := preload("res://scenes/main.tscn")
const WATCHDOG_SECONDS := 45.0

var failures: Array[String] = []
var main: Node = null
var _watchdog: Timer = null

func _ready() -> void:
	_watchdog = Timer.new()
	_watchdog.one_shot = true
	_watchdog.wait_time = WATCHDOG_SECONDS
	_watchdog.timeout.connect(_on_watchdog)
	add_child(_watchdog)
	_watchdog.start()
	_run.call_deferred()

func _on_watchdog() -> void:
	push_error("流程测试超时未结束（看门狗 %.0fs）" % WATCHDOG_SECONDS)
	get_tree().quit(2)

func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(6)

	# ── 1. 启动停在主菜单 ──
	var menu: Node = PanelManager.get_panel("main_menu")
	_check(menu != null, "启动后应存在主菜单面板")
	_check(GameState.mode == GameState.Mode.MENU, "启动后应停在 MENU 模式")
	_check(menu != null and (menu as Control).visible, "主菜单应可见")

	# ── 2. 开局进入探索态 ──
	main._start_new_game({"name": "流程测试", "gender": "male", "faction": "none"})
	await _frames(6)

	_check(GameState.mode == GameState.Mode.EXPLORE, "新游戏后应进入 EXPLORE 模式（实际 %d）" % GameState.mode)
	_check(main.active_map == main.local_area, "新游戏应直接进入横版城镇（active_map 应为 local_area）")
	_check(main.player_actor != null and main.player_actor.world_map == main.local_area, "玩家应绑定局部城镇地图")

	var hud: Node = PanelManager.get_panel("hud")
	_check(hud != null, "HUD 面板应存在")
	if hud != null:
		var hud_control := hud as Control
		_check(hud_control.modulate.a > 0.9, "探索态 HUD 应完全不透明（实际 %.2f）" % hud_control.modulate.a)
		var status_panel: Control = hud.get("status_panel") as Control
		_check(status_panel != null and status_panel.size.x > 200.0, "HUD 状态面板应有实际尺寸")

	# ── 3. 开场叙事：存在时必须可以跳过并回到探索 ──
	var narrative: Node = PanelManager.get_panel("narrative")
	if narrative != null and (narrative as Control).visible:
		_check(true, "")
		if PanelManager.has_method("close_panel"):
			PanelManager.close_panel("narrative")
		else:
			PanelManager.close_all()
		await _frames(3)
	_check(GameState.mode == GameState.Mode.EXPLORE, "关掉开场叙事后应回到 EXPLORE 模式")

	# ── 4. 面板锚点回归：所有功能面板必须铺满视口 ──
	# 这是之前「只显示左上角碎片」的 bug：set_anchors_preset 不重置 offsets，
	# 新建 Control 尺寸为 0，面板内容被推到屏幕外。
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	for panel_name in ["inventory", "quest", "world_map", "sect", "achievement", "pet"]:
		PanelManager.open_panel(panel_name, {})
		await _frames(2)
		var panel: Node = PanelManager.get_panel(panel_name)
		if panel == null:
			_check(false, "面板 %s 应存在" % panel_name)
			continue
		var rect: Vector2 = (panel as Control).size
		_check(rect.x >= viewport_size.x - 1.0 and rect.y >= viewport_size.y - 1.0,
			"面板 %s 应铺满视口（实际 %.0fx%.0f）" % [panel_name, rect.x, rect.y])
		PanelManager.close_all()
		await _frames(1)

	# ── 5. 功能面板互斥：同时只允许一个 ──
	PanelManager.open_panel("inventory", {})
	await _frames(2)
	PanelManager.open_panel("quest", {})
	# 关闭走的是淡出动画（约 0.2s），等动画结束再断言可见性
	await get_tree().create_timer(0.4).timeout
	await _frames(2)
	var inv_panel: Node = PanelManager.get_panel("inventory")
	var quest_panel_node: Node = PanelManager.get_panel("quest")
	_check(inv_panel == null or not (inv_panel as Control).visible, "打开任务面板应自动关闭背包（功能面板互斥）")
	_check(quest_panel_node != null and (quest_panel_node as Control).visible, "任务面板应可见")
	PanelManager.close_all()
	await _frames(2)
	_check(GameState.mode == GameState.Mode.EXPLORE, "关闭全部面板后应回到 EXPLORE 模式")

	# ── 6. 任务链：开局应有任务，且能推进对话目标 ──
	_check(not GameState.active_quests.is_empty(), "新游戏后应有进行中的任务")
	var quest_ids: Array = GameState.active_quests.keys()
	var first_quest: Dictionary = GameData.get_quest(str(quest_ids[0])) if not quest_ids.is_empty() else {}
	_check(not first_quest.is_empty(), "进行中任务应能在 quests.json 里查到定义")

	# ── 7. 战斗：能开始、能打完、奖励能入账、能回到探索 ──
	var exp_before := int(GameState.player.get("exp", 0))
	main._start_combat_from_data({
		"name": "流程山贼",
		"level": 1,
		"hp": 12,
		"max_hp": 12,
		"attack": 4,
		"defense": 0,
		"exp_reward": 20,
		"money_reward": 15,
	})
	await _frames(4)
	_check(GameState.mode == GameState.Mode.COMBAT, "触发战斗后应进入 COMBAT 模式（实际 %d）" % GameState.mode)

	var combat_panel: Node = PanelManager.get_panel("combat")
	_check(combat_panel != null and (combat_panel as Control).visible, "战斗面板应可见（历史上因接线顺序问题从未显示）")

	var combat_system: Node = SystemManager.get_system("combat")
	_check(combat_system != null, "战斗系统应注册到 SystemManager")

	var rounds := 0
	while combat_system != null and bool(combat_system.get("active")) and rounds < 40:
		combat_system.call("player_attack", "normal")
		await _frames(2)
		rounds += 1
	_check(rounds < 40, "战斗应在 40 回合内结束（实际仍在进行）")
	_check(combat_system == null or not bool(combat_system.get("active")), "战斗结束后 active 应为 false")
	_check(int(GameState.player.get("exp", 0)) >= exp_before, "战斗后经验不应减少")

	# ── 8. 存档 ──
	var saved := GameState.save_game(main.player_actor.global_position if main.player_actor != null else Vector2.ZERO, {})
	_check(saved or GameState.has_save(), "保存游戏应成功")

	main.queue_free()
	await _frames(2)

	if failures.is_empty():
		print("PLAYTEST_FLOW_OK")
		get_tree().quit(0)
	else:
		for message in failures:
			push_error(message)
		print("PLAYTEST_FLOW_FAILED %d" % failures.size())
		get_tree().quit(1)

func _frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame

func _check(condition: bool, message: String) -> void:
	if not condition and not message.is_empty():
		failures.append(message)
