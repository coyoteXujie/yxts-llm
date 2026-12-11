extends Node2D
## 主控制脚本 — 模块加载器
## 职责仅限：游戏对象创建、系统/面板注册、输入路由、生命周期桥接

const HUD_ALPHA_OPEN := 0.0
const HUD_ALPHA_CLOSED := 1.0

var _onboarding_shown: Dictionary = {}

const WORLD_MAP_SCRIPT := preload("res://scripts/world/world_map.gd")
const LOCAL_AREA_SCRIPT := preload("res://scripts/world/local_area_map.gd")
const PLAYER_SCRIPT := preload("res://scripts/entities/player.gd")
const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const COMBAT_SYSTEM_SCRIPT := preload("res://scripts/systems/combat_system.gd")
const INTERACTION_SCRIPT := preload("res://scripts/systems/interaction_manager.gd")
const MAP_TRANSITION_SCRIPT := preload("res://scripts/systems/map_transition_manager.gd")
const SECT_SYSTEM_SCRIPT := preload("res://scripts/systems/sect_system.gd")
const ACHIEVEMENT_SYSTEM_SCRIPT := preload("res://scripts/systems/achievement_system.gd")
const PET_SYSTEM_SCRIPT := preload("res://scripts/systems/pet_system.gd")
const INK_SPLASH_SCRIPT := preload("res://scripts/ui/ink_splash_overlay.gd")
const LIGHTING_MANAGER_SCRIPT := preload("res://scripts/systems/lighting_manager.gd")
const CULTIVATION_SCRIPT := preload("res://scripts/systems/cultivation_system.gd")
const RANDOM_ENCOUNTER_SCRIPT := preload("res://scripts/systems/random_encounter_system.gd")
const NPC_RELATION_SCRIPT := preload("res://scripts/systems/npc_relation_system.gd")
const REPUTATION_SCRIPT := preload("res://scripts/systems/reputation_system.gd")
const CURRENCY_SYSTEM_SCRIPT := preload("res://scripts/systems/currency_system.gd")
const DYNAMIC_MARKET_SCRIPT := preload("res://scripts/systems/dynamic_market_system.gd")
const NPC_LIFE_SCRIPT := preload("res://scripts/systems/npc_life_system.gd")

const NEW_GAME_STARTS_IN_LOCAL_TOWN := true

var world_map: Node
var local_area: Node
var active_map: Node
var player_actor: Node
var camera: Camera2D
var game_started := false
var atmosphere_layer: Node
var _encounter_accum := 0.0

func _ready() -> void:
	randomize()
	_register_inputs()

	# ── 1. 游戏世界对象 ──
	world_map = WORLD_MAP_SCRIPT.new()
	add_child(world_map)
	local_area = LOCAL_AREA_SCRIPT.new()
	local_area.hide()
	add_child(local_area)
	active_map = world_map

	player_actor = PLAYER_SCRIPT.new()
	player_actor.world_map = active_map
	player_actor.position = GameState.player_position
	add_child(player_actor)

	camera = Camera2D.new()
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	player_actor.add_child(camera)
	camera.make_current()

	# ── 2. UI 层级与面板注册 ──
	_setup_ui_layers()

	# ── 3. 系统注册（SystemManager） ──
	var combat_sys := COMBAT_SYSTEM_SCRIPT.new()
	add_child(combat_sys)
	SystemManager.register_system("combat", combat_sys)

	var sect_sys := SECT_SYSTEM_SCRIPT.new()
	sect_sys.name = "SectSystem"
	add_child(sect_sys)
	SystemManager.register_system("sect", sect_sys)

	var ach_sys := ACHIEVEMENT_SYSTEM_SCRIPT.new()
	ach_sys.name = "AchievementSystem"
	add_child(ach_sys)
	SystemManager.register_system("achievement", ach_sys)

	var pet_sys := PET_SYSTEM_SCRIPT.new()
	pet_sys.name = "PetSystem"
	add_child(pet_sys)
	SystemManager.register_system("pet", pet_sys)

	SystemManager.register_system("interaction", INTERACTION_SCRIPT.new())
	SystemManager.register_system("map_transition", MAP_TRANSITION_SCRIPT.new())

	var lighting_manager := LIGHTING_MANAGER_SCRIPT.new()
	add_child(lighting_manager)
	SystemManager.register_system("lighting", lighting_manager)

	var cultivation_sys := CULTIVATION_SCRIPT.new()
	cultivation_sys.name = "CultivationSystem"
	add_child(cultivation_sys)
	SystemManager.register_system("cultivation", cultivation_sys)

	var encounter_sys := RANDOM_ENCOUNTER_SCRIPT.new()
	encounter_sys.name = "RandomEncounterSystem"
	add_child(encounter_sys)
	SystemManager.register_system("encounter", encounter_sys)

	var relation_sys := NPC_RELATION_SCRIPT.new()
	relation_sys.name = "NpcRelationSystem"
	add_child(relation_sys)
	SystemManager.register_system("npc_relation", relation_sys)

	var reputation_sys := REPUTATION_SCRIPT.new()
	reputation_sys.name = "ReputationSystem"
	add_child(reputation_sys)
	SystemManager.register_system("reputation", reputation_sys)

	var currency_sys := CURRENCY_SYSTEM_SCRIPT.new()
	currency_sys.name = "CurrencySystem"
	add_child(currency_sys)
	SystemManager.register_system("currency", currency_sys)

	var market_sys := DYNAMIC_MARKET_SCRIPT.new()
	market_sys.name = "DynamicMarketSystem"
	add_child(market_sys)
	SystemManager.register_system("dynamic_market", market_sys)

	var npc_life_sys := NPC_LIFE_SCRIPT.new()
	npc_life_sys.name = "NpcLifeSystem"
	add_child(npc_life_sys)
	SystemManager.register_system("npc_life", npc_life_sys)

	if not EventBus.encounter_triggered.is_connected(_on_encounter_triggered):
		EventBus.encounter_triggered.connect(_on_encounter_triggered)
	# 叙事引擎必须在启动时就存在：它是章节/剧情事件/结局的唯一驱动器，
	# 之前靠对话面板首次打开时懒加载，导致开局阶段的剧情事件全部错过。
	var story_node_script: Variant = load("res://scripts/systems/story_system_node.gd")
	if story_node_script != null and story_node_script.has_method("ensure_instance"):
		story_node_script.call("ensure_instance", get_tree())

	SystemManager.init_all()

	# 战斗面板 ↔ 战斗系统 接线（必须在系统注册之后，否则 get_system 返回 null）
	_wire_combat_panel()

	# 桥接：为 InteractionManager 注入运行时节点引用
	_wire_interaction_references()

	var map_transition: Node = SystemManager.get_system("map_transition")
	if map_transition != null and map_transition.has_method("initialize"):
		map_transition.call("initialize", world_map, local_area, player_actor, camera)

	# 向 AtmosphereLayer 传递 lighting_manager 引用
	if atmosphere_layer != null and atmosphere_layer.has_method("set_lighting_manager"):
		atmosphere_layer.call("set_lighting_manager", lighting_manager)

	# ── 4. 信号连接 ──
	combat_sys.combat_finished.connect(_on_combat_finished)
	AudioManager.play_bgm("main_menu")
	EventBus.mode_changed.connect(_on_mode_changed_bgm)
	EventBus.mode_changed.connect(_on_mode_changed_hud)
	PanelManager.panel_opened.connect(_on_panel_opened_onboarding)
	PanelManager.panel_opened.connect(func(_n): _refresh_hud_visibility())
	PanelManager.all_panels_closed.connect(_refresh_hud_visibility)

	# 地图切换后同步 active_map —— 之前 transition_completed 信号无人监听，
	# 进城镇/商铺后 active_map 仍指向世界地图，导致区域名、交互目标、
	# 镜头限制、存档坐标全部读取错误的地图（玩家站在平安镇街头却显示终南山）。
	var map_transition_sys: Node = SystemManager.get_system("map_transition")
	if map_transition_sys != null and map_transition_sys.has_signal("transition_completed"):
		map_transition_sys.connect("transition_completed", _on_map_transition_completed)
	PanelManager.panel_closed.connect(_on_any_panel_closed)
	EventBus.dialogue_requested.connect(func(npc): PanelManager.open_panel("dialogue", {"npc": npc}))
	EventBus.combat_requested.connect(_start_combat_from_data)
	if not EventBus.story_battle_requested.is_connected(_on_story_battle_requested):
		EventBus.story_battle_requested.connect(_on_story_battle_requested)
	EventBus.shop_requested.connect(func(npc): PanelManager.open_panel("shop", {"npc": npc}))
	EventBus.game_loaded.connect(_on_game_loaded)
	EventBus.quest_completed.connect(_on_quest_completed)
	EventBus.map_target_changed.connect(_on_map_target_changed)

	# ── 5. 墨滴开场 → 主菜单 ──
	var ink_splash := INK_SPLASH_SCRIPT.new()
	var ui_layer: Node = _ui_layer_node()
	ui_layer.add_child(ink_splash)
	ink_splash.splash_finished.connect(func():
		PanelManager.open_panel("main_menu", {"show_saved": false})
	)
	ink_splash.start_splash()

func _process(delta: float) -> void:
	GameState.advance_time(delta)
	_encounter_accum += delta
	if _encounter_accum >= 5.0 and GameState.can_explore():
		_encounter_accum = 0.0
		_tick_random_encounter()
	player_actor.movement_enabled = GameState.can_explore()
	_update_camera_limits()
	var interaction: Node = SystemManager.get_system("interaction")
	if interaction == null:
		return
	# pending_quest_summaries check
	if interaction.get("pending_quest_summaries") != null:
		var summaries: Array = interaction.get("pending_quest_summaries")
		if summaries != null and not summaries.is_empty() and GameState.can_explore():
			interaction.call("try_show_pending_quest_summary")
	if not GameState.can_explore():
		if interaction.has_method("clear_explore_state"):
			interaction.call("clear_explore_state")
		return
	if interaction.has_method("update_explore_context"):
		interaction.call("update_explore_context", active_map)
	if interaction.has_method("update_ambient_npc_lines"):
		interaction.call("update_ambient_npc_lines", delta, active_map)
	if interaction.has_method("update_explore_prompt"):
		interaction.call("update_explore_prompt", active_map)
	if interaction.has_method("handle_explore_actions"):
		interaction.call("handle_explore_actions")

func _tick_random_encounter() -> void:
	var enc: Node = SystemManager.get_system("encounter")
	if enc == null or not enc.has_method("tick"):
		return
	var region := GameData.get_region(GameState.current_region_id)
	enc.call("tick", {
		"region_id": GameState.current_region_id,
		"region_type": str(region.get("type", "")),
		"level": int(GameState.player.get("level", 1)),
		"day": GameState.day,
		"hour": GameState.hour,
		"game_minutes": GameState.day * 1440 + int(GameState.hour * 60.0),
		"weather": GameState.weather,
		"karma": int(GameState.player.get("daode", 0)),
		"daode": int(GameState.player.get("daode", 0))
	})

func _on_encounter_triggered(payload: Dictionary) -> void:
	if payload.is_empty():
		return
	var title := str(payload.get("title", "江湖奇遇"))
	var desc := str(payload.get("description", ""))
	EventBus.emit_toast("奇遇·%s：%s" % [title, desc])
	# 战斗型奇遇暂只提示（无敌人数据，避免空战）；其余类型结算首个抉择效果（MVP）
	if str(payload.get("event_type", "")) == "combat":
		return
	var choices: Array = payload.get("choices", [])
	if choices.is_empty():
		return
	var first: Dictionary = choices[0]
	var effects: Variant = first.get("effects", {})
	if typeof(effects) == TYPE_DICTIONARY:
		_apply_encounter_effects(effects)

func _apply_encounter_effects(effects: Dictionary) -> void:
	if effects.is_empty():
		return
	if effects.has("money_delta"):
		GameState.player["money"] = int(GameState.player.get("money", 0)) + int(effects["money_delta"])
	if effects.has("daode_delta"):
		GameState.player["daode"] = int(GameState.player.get("daode", 0)) + int(effects["daode_delta"])
	if effects.has("exp"):
		GameState.reward_player(int(effects["exp"]), 0)
	var item_id := str(effects.get("item_id", ""))
	if not item_id.is_empty():
		GameState.add_item(item_id, int(effects.get("item_qty", 1)))
	var quest_id := str(effects.get("start_quest", ""))
	if not quest_id.is_empty():
		GameState.accept_quest(quest_id)
	EventBus.player_changed.emit(GameState.player)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_cancel()
		get_viewport().set_input_as_handled()
		return
	# 叙事/章节卡走的是自己的淡入（不经 PanelManager 的栈），所以 has_open_panel()
	# 为 false、mode 还可能停在 EXPLORE —— 结果 B/J/M 这些热键能在全屏叙事卡底下
	# 把面板开出来，两层模态叠死，玩家只能点「继续」才出得来。这里直接挡掉。
	var narrative_panel: Node = PanelManager.get_panel("narrative")
	if narrative_panel != null and (narrative_panel as CanvasItem).visible:
		get_viewport().set_input_as_handled()
		return
	if not GameState.can_explore():
		return
	var action_panels := {
		"inventory": "inventory", "journal": "quest", "cultivation": "cultivation",
		"world_map": "world_map", "sect": "sect", "achievement": "achievement", "pet": "pet",
		"bank": "bank"
	}
	for action in action_panels:
		if event.is_action_pressed(action):
			PanelManager.close_all()
			PanelManager.open_panel(action_panels[action])
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("enter_area"):
		var interaction: Node = SystemManager.get_system("interaction")
		if interaction != null and interaction.has_method("handle_enter_area"):
			interaction.call("handle_enter_area", active_map)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_save"):
		_save_current_game()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_load"):
		GameState.load_game()
		get_viewport().set_input_as_handled()

func _handle_cancel() -> void:
	if GameState.mode == GameState.Mode.COMBAT:
		var combat_panel: Node = PanelManager.get_panel("combat")
		if combat_panel != null and combat_panel.has_method("is_result_visible") and combat_panel.call("is_result_visible"):
			combat_panel.call("close_result_panel")
		else:
			EventBus.emit_toast("战斗中无法打开菜单")
	elif GameState.mode == GameState.Mode.MENU:
		if game_started:
			_resume_from_menu()
		else:
			PanelManager.open_panel("main_menu", {"show_saved": false})
	elif GameState.mode == GameState.Mode.EXPLORE:
		PanelManager.open_panel("main_menu", {"show_saved": true})
	elif GameState.mode == GameState.Mode.DIALOGUE:
		# 对话面板不走 PanelManager.open_panel（interaction 直接调 dialogue.show_npc），
		# 所以它不在面板栈里 —— close_top_panel() 什么都关不掉，模式永远停在 DIALOGUE：
		# HUD 隐藏、B/J/M/Esc 全部失效，玩家跟第一个人说完话就卡死。这里直接关对话。
		var dialogue_panel: Node = PanelManager.get_panel("dialogue")
		if dialogue_panel != null and dialogue_panel.has_method("close_panel"):
			dialogue_panel.call("close_panel")
		elif not PanelManager.has_open_panel():
			GameState.set_mode(GameState.Mode.EXPLORE)
	else:
		PanelManager.close_top_panel()
		# 兜底：面板栈空但模式仍是阻塞态（例如面板自己 hide 了没改模式），把控制权还给玩家
		if not PanelManager.has_open_panel() and not GameState.can_explore():
			GameState.set_mode(GameState.Mode.EXPLORE)

func _start_new_game(config: Dictionary) -> void:
	game_started = true
	GameState.new_game(config)
	var player_name: String = str(config.get("name", "少侠"))
	world_map.call("reset_npcs")
	world_map.call("set_target_region", GameState.map_target_region_id)
	var map_transition: Node = SystemManager.get_system("map_transition")
	var started_in_town := false
	if NEW_GAME_STARTS_IN_LOCAL_TOWN and map_transition != null and map_transition.has_method("try_enter_new_game_start_region"):
		started_in_town = map_transition.call("try_enter_new_game_start_region")
	if not started_in_town and map_transition != null and map_transition.has_method("switch_to_world_map"):
		map_transition.call("switch_to_world_map", GameState.player_position)
	_update_current_region()
	PanelManager.close_all()
	# 新游戏必须显式进入探索模式：之前依赖面板关闭时隐式恢复，
	# 导致 mode 停留在 MENU，HUD 因「菜单模式」被永久隐藏。
	GameState.set_mode(GameState.Mode.EXPLORE)
	# 开场叙事必须最后播放：之前 open_panel("narrative") 后面紧跟 close_all()，
	# 序章面板被立刻关掉，玩家从来没看到过开场故事。
	PanelManager.open_panel("narrative", {"player_name": player_name})

func _resume_from_menu() -> void:
	if not game_started:
		PanelManager.open_panel("main_menu", {"show_saved": false})
		return
	PanelManager.close_all()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _on_combat_finished(result: Dictionary) -> void:
	var interaction: Node = SystemManager.get_system("interaction")
	if interaction == null:
		return
	var enemy_actor: Node = interaction.get("active_enemy_actor") as Node
	if bool(result.get("victory", false)):
		var story_sys: Node = _story_node()
		if story_sys != null and story_sys.has_method("on_battle_won"):
			var beaten := str(result.get("enemy_name", ""))
			if beaten.is_empty():
				beaten = str(result.get("enemy", {}).get("name", "")) if typeof(result.get("enemy")) == TYPE_DICTIONARY else ""
			if not beaten.is_empty():
				story_sys.call("on_battle_won", beaten)
	if bool(result.get("victory", false)) and enemy_actor != null and is_instance_valid(enemy_actor):
		var enemy_data: Dictionary = enemy_actor.get("data") if enemy_actor.get("data") != null else {}
		var enemy_id: int = int(enemy_data.get("id", -1))
		GameState.mark_enemy_defeated(enemy_id)
		if active_map != null and active_map.has_method("unregister_npc"):
			active_map.call("unregister_npc", enemy_actor)
		enemy_actor.queue_free()
	interaction.set("active_enemy_actor", null)

func _on_quest_completed(summary: Dictionary) -> void:
	var interaction: Node = SystemManager.get_system("interaction")
	if interaction != null:
		var summaries: Array = interaction.get("pending_quest_summaries")
		if summaries != null:
			summaries.append(summary.duplicate(true))
	call_deferred("_try_deferred_quest_pending")

func _try_deferred_quest_pending() -> void:
	if GameState.can_explore():
		var interaction: Node = SystemManager.get_system("interaction")
		if interaction != null and interaction.has_method("try_show_pending_quest_summary"):
			interaction.call("try_show_pending_quest_summary")

func _start_combat_from_data(enemy: Dictionary) -> void:
	var interaction: Node = SystemManager.get_system("interaction")
	if interaction != null and interaction.has_method("clear_explore_state"):
		interaction.call("clear_explore_state")
	var combat_sys: Node = SystemManager.get_system("combat")
	if combat_sys != null and combat_sys.has_method("start"):
		combat_sys.call("start", enemy)

## 取叙事系统节点（可能挂在 /root/StorySystemNode，也可能以 system 形式注册）
func _story_node() -> Node:
	var ref: Node = GameState.story_system_node_ref
	if ref != null and is_instance_valid(ref):
		return ref
	return SystemManager.get_system("story")

## 有待打的剧情战斗（面板还开着时先挂着，等回到探索再开战）
var _pending_story_battle := ""

## 取真正的 StorySystem 实例（node 只是包装器，事件查询/触发都在内层）
func _story_system() -> Variant:
	var node: Node = _story_node()
	if node != null and node.has_method("get_story_system"):
		var inner: Variant = node.call("get_story_system")
		if inner != null:
			return inner
	return GameState.story_system

## 章节战斗事件（story_chapters.json type=battle）→ 真战斗
func _on_story_battle_requested(event_id: String) -> void:
	if GameState.mode == GameState.Mode.COMBAT:
		return
	# 有面板开着（序章题签 / 对话 / 功能面板）时先挂起：
	# 否则战斗会在叙事卡片底下开打，玩家看不明白自己在打谁。
	if PanelManager.has_open_panel():
		_pending_story_battle = event_id
		return
	var story_sys: Variant = _story_system()
	var payload: Dictionary = {}
	if story_sys != null and story_sys.has_method("trigger_event_battle"):
		payload = story_sys.call("trigger_event_battle", event_id) as Dictionary
	if payload.is_empty():
		return
	var enemy_name := str(payload.get("main_enemy", ""))
	if enemy_name.is_empty():
		return
	var enemy: Dictionary = GameData.get_npc_by_name(enemy_name)
	if enemy.is_empty():
		# 数据里没有这个敌人才兜底，正常都应该能查到
		enemy = {
			"name": enemy_name, "level": 20, "hp": 500, "max_hp": 500,
			"attack": 34, "defense": 12, "damage": 30,
			"exp_reward": 150, "money_reward": 90
		}
	else:
		enemy = enemy.duplicate(true)
		var max_hp := int(enemy.get("max_hp", enemy.get("hp", 100)))
		enemy["max_hp"] = max_hp
		enemy["hp"] = max_hp
	enemy["is_story_battle"] = true
	enemy["story_event_id"] = event_id
	EventBus.emit_toast("战起 —— %s" % enemy_name)
	_start_combat_from_data(enemy)

func _on_game_loaded(_snapshot: Dictionary) -> void:
	game_started = true
	var interaction: Node = SystemManager.get_system("interaction")
	if interaction != null:
		var summaries: Array = interaction.get("pending_quest_summaries")
		if summaries != null:
			summaries.clear()
	world_map.call("reset_npcs")
	world_map.call("apply_defeated_enemies")
	world_map.call("set_target_region", GameState.map_target_region_id)
	var map_transition: Node = SystemManager.get_system("map_transition")
	if map_transition != null and map_transition.has_method("restore_loaded_map"):
		if not map_transition.call("restore_loaded_map", _snapshot) and map_transition.has_method("switch_to_world_map"):
			map_transition.call("switch_to_world_map", GameState.player_position)
	_update_current_region()
	PanelManager.close_all()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _on_mode_changed_bgm(next_mode: int) -> void:
	match next_mode:
		GameState.Mode.MENU:
			AudioManager.play_bgm("main_menu")
		GameState.Mode.COMBAT:
			AudioManager.play_bgm("combat")
		GameState.Mode.EXPLORE:
			AudioManager.play_bgm("explore", 0.5)

## HUD 可见度：由「是否有面板打开」+ 当前模式共同决定
## 之前只监听 mode_changed，导致面板关闭后 HUD 永久残留半透明（几乎看不清）
func _refresh_hud_visibility() -> void:
	var hud_node: Node = _hud_node()
	if hud_node == null:
		return
	var c := hud_node as Control
	if c == null:
		return
	var blocking_modes := [
		GameState.Mode.MENU, GameState.Mode.CHARACTER_CREATION, GameState.Mode.COMBAT,
		GameState.Mode.INVENTORY, GameState.Mode.JOURNAL, GameState.Mode.SHOP,
		GameState.Mode.CULTIVATION, GameState.Mode.FORGE, GameState.Mode.MAP,
		GameState.Mode.SECT, GameState.Mode.ACHIEVEMENT, GameState.Mode.PET,
		GameState.Mode.DIALOGUE, GameState.Mode.ENDING
	]
	var hidden := PanelManager.has_open_panel() or blocking_modes.has(GameState.mode)
	# 之前这里用 modulate.a 的补间做淡出，但 HUD 同时也会被别处（面板关闭
	# 动画的收尾回调）把 alpha 硬写回 1.0，结果是「序章/对话卡片底下还透着
	# HUD 的状态条与按键提示」。可见性改成可见位，权威、不会被覆盖。
	c.visible = not hidden
	if not hidden:
		c.modulate.a = HUD_ALPHA_CLOSED
	if OS.has_environment("YCTS_HUD_DEBUG"):
		print("[HUDVIS] hidden=%s mode=%d open=%s visible=%s" % [hidden, GameState.mode, PanelManager.has_open_panel(), c.visible])

func _on_mode_changed_hud(_next_mode: int) -> void:
	_refresh_hud_visibility()

## 地图切换完成：同步当前活动地图并刷新所有依赖它的状态
func _on_map_transition_completed() -> void:
	var current_map: Node = player_actor.world_map as Node
	if current_map == null:
		return
	active_map = current_map
	_update_current_region()
	_update_camera_limits()
	_wire_interaction_references()
	_refresh_hud_visibility()
	_push_active_map_to_hud()

## 为 InteractionManager 注入运行时节点引用（唯一入口，避免参数个数不一致）
func _wire_interaction_references() -> void:
	var interaction: Node = SystemManager.get_system("interaction")
	if interaction == null or not interaction.has_method("setup_references"):
		return
	var combat_sys: Node = SystemManager.get_system("combat")
	interaction.call("setup_references", world_map, local_area, player_actor, _hud_node(),
		PanelManager.get_panel("dialogue"), PanelManager.get_panel("shop"),
		PanelManager.get_panel("combat"), PanelManager.get_panel("discovery"),
		combat_sys, SystemManager.get_system("map_transition"))

## 任何面板关闭后：重新评估 HUD 可见度
func _on_any_panel_closed(panel_name: String) -> void:
	# 任何面板关闭后都要把模式收回到「可以走动」的状态。
	# 之前只有序章面板自己 emit narrative_finished 才 set_mode(EXPLORE)，
	# 用 Esc 关掉序章（或任何把 mode 设成 MENU/PAUSE 的面板）就会永久卡在
	# MENU：HUD 因为「菜单模式」被隐藏，玩家看到的是没有界面的街道。
	if game_started and not PanelManager.has_open_panel():
		if panel_name != "main_menu" and panel_name != "ending_credits":
			if GameState.mode == GameState.Mode.MENU \
					or GameState.mode == GameState.Mode.DIALOGUE:
				GameState.set_mode(GameState.Mode.EXPLORE)
	_refresh_hud_visibility()
	# 面板都关掉了，把挂起的剧情战斗放出来
	if not _pending_story_battle.is_empty() and not PanelManager.has_open_panel() \
			and GameState.mode == GameState.Mode.EXPLORE:
		var queued := _pending_story_battle
		_pending_story_battle = ""
		_on_story_battle_requested(queued)

## 新手引导：首次打开面板时弹出工具提示
func _on_panel_opened_onboarding(panel_name: String) -> void:
	if _onboarding_shown.has(panel_name):
		return
	_onboarding_shown[panel_name] = true
	var hints := {
		"inventory": "按 B 打开背包 · 使用或丢弃物品 · 装备带属性的武器/防具",
		"quest": "按 J 打开任务 · 追踪目标 · 查看探索记录和传闻",
		"cultivation": "按 K 打开修炼 · 消耗潜能提升修为",
		"world_map": "按 M 打开地图 · 点击区域标记目的地或快速旅行",
		"sect": "按 U 打开门派 · 查看贡献与门派任务",
		"achievement": "按 Y 打开图鉴 · 查看成就与收集进度",
		"pet": "按 P 打开灵宠 · 出战、喂食与升级",
		"forge": "铁匠铺锻造装备 · 收集材料打造神兵",
	}
	var hint: String = hints.get(panel_name, "")
	if not hint.is_empty():
		EventBus.emit_toast("💡 " + hint)

func _on_map_target_changed(region_id: String) -> void:
	if world_map != null:
		world_map.call("set_target_region", region_id)

## 战斗面板与战斗系统接线（系统注册完成后调用）
func _wire_combat_panel() -> void:
	var combat_panel: Node = PanelManager.get_panel("combat")
	var combat_sys: Node = SystemManager.get_system("combat")
	if combat_panel == null or combat_sys == null:
		return
	if combat_panel.has_method("set_combat_system"):
		combat_panel.call("set_combat_system", combat_sys)

func _push_active_map_to_hud() -> void:
	var hud_node: Node = _hud_node()
	if hud_node != null and hud_node.has_method("set_active_map"):
		hud_node.call("set_active_map", active_map, player_actor)

func _update_current_region() -> void:
	if active_map == null or player_actor == null:
		return
	var tile: Vector2i = active_map.world_to_tile(player_actor.position)
	var region: Dictionary = {}
	# 身处城镇/商铺内部时，玩家坐标是「室内局部坐标」，用世界坐标反查会落到
	# 完全无关的区域（实测站在平安镇街头却显示终南山）。室内必须直接取
	# local_area 当前加载的区域数据。
	if active_map == local_area:
		var local_region: Dictionary = local_area.get("current_region")
		if not local_region.is_empty():
			region = local_region
			if local_area.has_method("get_world_reference_tile"):
				tile = local_area.call("get_world_reference_tile", player_actor.position)
	if region.is_empty():
		region = active_map.get_region_at_world_position(player_actor.position)
	GameState.update_current_region(region, tile)

func _save_current_game() -> bool:
	var map_transition: Node = SystemManager.get_system("map_transition")
	if map_transition == null or not map_transition.has_method("current_world_save_position"):
		return false
	var save_pos: Vector2 = map_transition.call("current_world_save_position", active_map)
	if map_transition.has_method("build_save_context"):
		var save_ctx: Dictionary = map_transition.call("build_save_context", active_map)
		return GameState.save_game(save_pos, save_ctx)
	return GameState.save_game(save_pos, {})

func _update_camera_limits() -> void:
	var map_transition: Node = SystemManager.get_system("map_transition")
	if map_transition != null and map_transition.has_method("update_camera_limits"):
		map_transition.call("update_camera_limits", active_map)

# ── UI 层级与面板注册 ──

func _setup_ui_layers() -> void:
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 3
	ui_layer.name = "UILayer"
	add_child(ui_layer)

	# 全局主题：字体/字号/配色统一，同时修掉默认主题缺中文字形（显示成方框）的问题。
	# Control 的子节点会继承 ui_root 的 theme，所以挂一层全屏 Control 就够了。
	var theme_root := Control.new()
	theme_root.name = "ThemeRoot"
	theme_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_root.theme = load("res://scripts/ui/ui_theme.gd").build_theme()
	ui_layer.add_child(theme_root)

	var atm_layer_node := CanvasLayer.new()
	atm_layer_node.layer = 1
	add_child(atm_layer_node)
	var AtmosphereLayer := preload("res://scripts/ui/atmosphere_layer.gd")
	var atmosphere_layer := AtmosphereLayer.new()
	atm_layer_node.add_child(atmosphere_layer)
	self.atmosphere_layer = atmosphere_layer

	var weather_layer_node := CanvasLayer.new()
	weather_layer_node.layer = 2
	add_child(weather_layer_node)
	var WeatherOverlay := preload("res://scripts/ui/weather_overlay.gd")
	var weather_overlay := WeatherOverlay.new()
	weather_layer_node.add_child(weather_overlay)
	atmosphere_layer.weather_overlay = weather_overlay

	# 注册所有面板
	var panel_defs := {
		"hud": HUD_SCRIPT.new(),
		"dialogue": preload("res://scripts/ui/dialogue_panel.gd").new(),
		"combat": preload("res://scripts/ui/combat_panel.gd").new(),
		"inventory": preload("res://scripts/ui/inventory_panel.gd").new(),
		"quest": preload("res://scripts/ui/quest_panel.gd").new(),
		"shop": preload("res://scripts/ui/shop_panel.gd").new(),
		"cultivation": preload("res://scripts/ui/cultivation_panel.gd").new(),
		"forge": preload("res://scripts/ui/forge_panel.gd").new(),
		"world_map": preload("res://scripts/ui/world_map_panel.gd").new(),
		"discovery": preload("res://scripts/ui/discovery_panel.gd").new(),
		"character_creation": preload("res://scripts/ui/character_creation_panel.gd").new(),
		"main_menu": preload("res://scripts/ui/main_menu_panel.gd").new(),
		"narrative": preload("res://scripts/ui/opening_narrative_panel.gd").new(),
		"sect": preload("res://scripts/ui/sect_panel.gd").new(),
		"achievement": preload("res://scripts/ui/achievement_panel.gd").new(),
		"pet": preload("res://scripts/ui/pet_panel.gd").new(),
		"bank": preload("res://scripts/ui/bank_panel.gd").new()
	}
	for panel_name in panel_defs:
		var panel: Node = panel_defs[panel_name] as Node
		ui_layer.add_child(panel)
		PanelManager.register_panel(panel_name, panel)

	# 战斗面板的系统引用在 _wire_combat_panel() 中完成（此时系统尚未注册）

	# 面板信号连接
	var main_menu: Node = PanelManager.get_panel("main_menu")
	main_menu.new_game_requested.connect(func(): PanelManager.open_panel("character_creation"))
	main_menu.continue_requested.connect(_on_continue_game)
	main_menu.resume_requested.connect(_resume_from_menu)
	main_menu.save_requested.connect(_on_save_from_menu)

	var char_create: Node = PanelManager.get_panel("character_creation")
	char_create.character_created.connect(_start_new_game)

	var world_map_panel: Node = PanelManager.get_panel("world_map")
	world_map_panel.focus_region_requested.connect(_on_focus_region)
	world_map_panel.fast_travel_requested.connect(_on_fast_travel)
	world_map_panel.clear_target_requested.connect(_on_clear_target)

	var narrative_panel: Node = PanelManager.get_panel("narrative")
	narrative_panel.narrative_finished.connect(_on_narrative_finished)

func _on_continue_game() -> void:
	if not GameState.load_game():
		PanelManager.open_panel("main_menu", {"show_saved": game_started})

func _on_save_from_menu() -> void:
	if not game_started:
		return
	if _save_current_game():
		var main_menu: Node = PanelManager.get_panel("main_menu")
		if main_menu != null and main_menu.has_method("refresh_menu_state"):
			main_menu.call("refresh_menu_state")

func _on_narrative_finished() -> void:
	var main_menu: Node = PanelManager.get_panel("main_menu")
	if main_menu != null:
		main_menu.hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _on_focus_region(region_id: String) -> void:
	var region: Dictionary = GameData.get_region(region_id)
	if region.is_empty():
		return
	GameState.set_map_target_region(region_id)
	world_map.call("set_target_region", region_id)
	PanelManager.close_all()
	EventBus.emit_toast("已标记目的地：%s" % str(region.get("name", region_id)))

func _on_clear_target() -> void:
	if GameState.map_target_region_id.is_empty():
		EventBus.emit_toast("当前没有地图目的地")
		return
	GameState.set_map_target_region("")
	world_map.call("set_target_region", "")
	EventBus.emit_toast("已清除地图目的地")

func _on_fast_travel(region_id: String) -> void:
	var interaction: Node = SystemManager.get_system("interaction")
	if interaction != null and interaction.has_method("fast_travel_to_region"):
		interaction.call("fast_travel_to_region", region_id, active_map)

# ── 辅助 ──

func _hud_node() -> Node:
	return PanelManager.get_panel("hud")

func _ui_layer_node() -> Node:
	for child in get_children():
		if child is CanvasLayer and child.name == "UILayer":
			return child
	return null

# ── 输入注册 ──

func _register_inputs() -> void:
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("interact", [KEY_T, KEY_ENTER])
	_add_key_action("enter_area", [KEY_E])
	_add_key_action("attack", [KEY_F])
	_add_key_action("inventory", [KEY_B])
	_add_key_action("journal", [KEY_J])
	_add_key_action("cultivation", [KEY_K])
	_add_key_action("world_map", [KEY_M])
	_add_key_action("quick_save", [KEY_F5])
	_add_key_action("quick_load", [KEY_F9])
	_add_key_action("ui_cancel", [KEY_ESCAPE])
	_add_key_action("sect", [KEY_U])
	_add_key_action("achievement", [KEY_Y])
	_add_key_action("pet", [KEY_P])
	_add_key_action("bank", [KEY_G])

func _add_key_action(action_name: String, keys: Array[int]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key in keys:
		var already_exists := false
		for event in InputMap.action_get_events(action_name):
			if event is InputEventKey and event.physical_keycode == key:
				already_exists = true
				break
		if already_exists:
			continue
		var key_event := InputEventKey.new()
		key_event.physical_keycode = key
		InputMap.action_add_event(action_name, key_event)
