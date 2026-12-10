extends Node
class_name StorySystemNode

## 叙事引擎运行时节点 — 持久化 StorySystem，连接 GameState 事件

var story_system: StorySystem

func _ready() -> void:
	story_system = StorySystem.new(GameState)
	# 监听关键 GameState 事件
	# 向 GameState 注册自身引用，避免 game_state 重复构造 StorySystem
	GameState.story_system_node_ref = self
	EventBus.quest_completed.connect(_on_quest_completed_ev)
	EventBus.player_changed.connect(_on_player_changed)
	# 断链修复：region_changed 之前无人转发，导致所有 region_enter 剧情事件（含序章 arrival）永不触发
	if not EventBus.region_changed.is_connected(_on_region_changed_ev):
		EventBus.region_changed.connect(_on_region_changed_ev)
	# 状态型剧情轮询：quests/inventory 变化时补偿检查 flag_set / level_reach / always 事件
	if not EventBus.quests_changed.is_connected(_on_quests_changed_ev):
		EventBus.quests_changed.connect(_on_quests_changed_ev)
	if not EventBus.inventory_changed.is_connected(_on_inventory_changed_ev):
		EventBus.inventory_changed.connect(_on_inventory_changed_ev)
	# 结局收尾：旧版本 ending_triggered 信号没有任何接收者，通关后只弹一条 toast 就停在
	# ENDING 模式（黑屏）。这里把结局文案真正送到 EndingPanel。
	if not EventBus.ending_triggered.is_connected(_on_ending_triggered):
		EventBus.ending_triggered.connect(_on_ending_triggered)
	# 种子江湖传闻：首次启动时注入初始传闻，使江湖页进游戏就有内容
	if story_system != null and story_system.has_method("seed_initial_rumors"):
		story_system.seed_initial_rumors()

## 信号桥 — EventBus.region_changed 携带 region/state 字典
func _on_region_changed_ev(region: Dictionary, _state: Dictionary) -> void:
	var region_id := str(region.get("id", ""))
	if not region_id.is_empty():
		on_region_enter(region_id)

## 代理方法 — 暴露 StorySystem 的核心接口
func get_story_system() -> StorySystem:
	return story_system

## 进入新区域时触发剧情
func on_region_enter(region_id: String) -> void:
	story_system.on_region_enter(region_id)

## 完成任务时触发剧情+世界变化
func on_quest_completed(quest_id: String) -> void:
	story_system.on_quest_completed(quest_id)
	# 检查章节自动推进
	_check_chapter_progression()

## 与 NPC 对话时触发
func on_npc_talk(npc_name: String) -> void:
	story_system.on_npc_talk(npc_name)

## 获得物品时触发
func on_item_obtained(item_id: String) -> void:
	story_system.on_item_obtained(item_id)

## 战斗胜利时触发
func on_battle_won(enemy_id: String) -> void:
	story_system.on_battle_won(enemy_id)

## 等级提升 → 触发 level_reach 剧情 + 检查章节推进
func on_level_up(new_level: int) -> void:
	story_system.on_level_up(new_level)
	_check_chapter_progression()

## 信号桥 — EventBus.quest_completed 携带 summary
func _on_quest_completed_ev(summary: Dictionary) -> void:
	var quest_id := str(summary.get("quest_id", ""))
	if not quest_id.is_empty():
		on_quest_completed(quest_id)

## 信号桥 — quests_changed / inventory_changed：驱动「状态型」剧情轮询
## 旧版只有 region/quest/talk 三个信号，flag_set / level_reach / always 类事件永远不会被检查。
func _on_quests_changed_ev() -> void:
	_tick_state_driven_events()

func _on_inventory_changed_ev(_inventory: Dictionary) -> void:
	_tick_state_driven_events()

func _tick_state_driven_events() -> void:
	if GameState.mode == GameState.Mode.MENU or GameState.mode == GameState.Mode.CHARACTER_CREATION:
		return
	_ensure_region_bootstrap()
	var triggered: int = story_system.poll_story_events()
	if triggered > 0:
		_check_chapter_progression()

## 开局补一次「进入当前区域」：新游戏时玩家直接站在平安镇，region_changed 不会发出，
## 导致 prologue_arrival（region_enter qinghe）这类开场事件永远不触发。
## 用 story_region_boot_<id> 记一次，之后仍由 region_changed 正常驱动。
func _ensure_region_bootstrap() -> void:
	var region_id := str(GameState.current_region_id)
	if region_id.is_empty():
		return
	var boot_flag := "story_region_boot_%s" % region_id
	if bool(GameState.game_flags.get(boot_flag, false)):
		return
	GameState.game_flags[boot_flag] = true
	on_region_enter(region_id)

## 信号桥 — EventBus.player_changed 检查等级变化
var _last_known_level := 1
func _on_player_changed(player_data: Dictionary) -> void:
	var new_level := int(player_data.get("level", 1))
	if new_level > _last_known_level:
		on_level_up(new_level)
	_last_known_level = new_level

## 检查章节是否应当推进（每章的开场叙事只播一次）
func _check_chapter_progression() -> void:
	var current_chapter: Dictionary = story_system.get_current_active_chapter()
	if current_chapter.is_empty():
		return
	var cid := str(current_chapter.get("id", ""))
	if cid.is_empty() or story_system._is_chapter_completed(cid):
		return
	# 旧版用「是否已有完成章节」判断，导致序章与第一章的开场叙事永远不显示；
	# 改为按章节一次性 flag 记录，首章也会正常播报。
	var intro_flag := "story_chapter_intro_%s" % cid
	if bool(GameState.game_flags.get(intro_flag, false)):
		return
	GameState.game_flags[intro_flag] = true
	_show_chapter_transition(current_chapter)

## 运行时自举：旧版本没有任何地方实例化本节点（main.gd / project.godot 都没有），
## 于是 story_system_node_ref 永远是 null —— region_enter / npc_talk / quest_completed
## 剧情事件、章节推进、结局全部不运行。这里提供一个幂等入口，由必然启动的 UI 面板调用。
static func ensure_instance(tree: SceneTree) -> Node:
	if tree == null:
		return null
	if GameState.story_system_node_ref != null and is_instance_valid(GameState.story_system_node_ref):
		return GameState.story_system_node_ref
	var root: Node = tree.root
	var existing: Node = root.get_node_or_null("StorySystemNode")
	if existing != null:
		return existing
	var script_ref: Variant = load("res://scripts/systems/story_system_node.gd")
	if script_ref == null:
		return null
	var node: Node = script_ref.new()
	node.name = "StorySystemNode"
	# 调用点可能在某个节点的 _ready 里（此时父节点正在装配子节点），必须延迟挂载
	root.add_child.call_deferred(node)
	return node


## 结局收尾：把 get_ending() 的标题 / 正文 / 碑文送到结局面板
var _ending_panel: Control


func _on_ending_triggered(ending: Dictionary) -> void:
	# 信号可能在事件触发链中途发出，延迟一帧再建 UI，避免在信号回调里改场景树
	call_deferred("_show_ending_panel", ending)


func _show_ending_panel(ending: Dictionary) -> void:
	if _ending_panel == null or not is_instance_valid(_ending_panel):
		# autoload 不能直接引用 class_name，改用动态 load（与 GameState.trigger_ending 一致）
		var script_ref: Variant = load("res://scripts/ui/ending_panel.gd")
		if script_ref == null:
			return
		_ending_panel = script_ref.new()
		_ending_panel.name = "EndingPanelRuntime"
		# 必须挂到 UI 的 CanvasLayer 上：直接挂 current_scene（Node2D）会落在 layer 0，
		# 被 HUD/各面板所在的 UILayer(layer 3) 整个盖住 —— 结局打出来玩家看不到。
		var host: Node = null
		var scene: Node = get_tree().current_scene
		if scene != null:
			for child in scene.get_children():
				if child is CanvasLayer and child.name == "UILayer":
					host = child
					break
		if host == null:
			var layer := CanvasLayer.new()
			layer.name = "EndingLayer"
			layer.layer = 20
			(scene if scene != null else get_tree().root).add_child(layer)
			host = layer
		host.add_child(_ending_panel)
	var payload := ending
	if payload.is_empty():
		payload = {
			"id": "ending_neutral",
			"title": "结局 · 江湖余响",
			"description": "十年旧案在你手中收束。你收剑入鞘，走出衙门时天刚亮，街市上已经有人在叫卖。江湖往后还有很长的路，但这一桩，算了结了。",
			"epitaph": "剑归鞘，事归了。"
		}
	if _ending_panel.has_method("show_ending"):
		_ending_panel.call("show_ending", payload)


## 显示章节过渡叙事
func _show_chapter_transition(chapter: Dictionary) -> void:
	var title := str(chapter.get("title", ""))
	var narrative := str(chapter.get("opening_narrative", ""))
	# 过渡页副标题取 story_chapters.json 的章节 subtitle（如「铁剑出青冥」），
	# 旧版面板里写死「江湖又翻过一页」，四章全一样，玩家分不清推进到哪。
	var subtitle := str(chapter.get("subtitle", ""))
	if narrative.is_empty():
		return
	# 使用叙事面板显示章节过渡（复用 opening_narrative_panel）
	var narrative_panel: Variant = PanelManager.get_panel("narrative")
	if narrative_panel != null and narrative_panel.has_method("show_chapter_transition"):
		narrative_panel.call("show_chapter_transition", title, narrative, subtitle)
	else:
		# 没有叙事面板实现时，章节开场叙事也不能丢：标题 toast + 全文落进江湖风声
		EventBus.emit_toast("━━━ %s ━━━" % title)
		if GameState.has_method("append_world_event"):
			GameState.append_world_event("story", title, narrative, str(GameState.current_region_id), 5)
