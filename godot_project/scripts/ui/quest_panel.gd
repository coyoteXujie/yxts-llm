extends Control
## 任务/江湖日志面板
class_name QuestPanel

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

var quest_focus_button: Button
var clue_focus_button: Button
var clear_target_button: Button

var _tab_buttons: Array[Button] = []
var _list_box: VBoxContainer
var _guide_title: Label
var _guide_body: Label
var _current_tab: int = 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	EventBus.quests_changed.connect(_refresh)
	if not EventBus.world_events_changed.is_connected(_on_world_events_changed):
		EventBus.world_events_changed.connect(_on_world_events_changed)
	EventBus.map_target_changed.connect(func(_region_id: String) -> void:
		if visible:
			_refresh()
	)

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	# 自测钩子：YCTS_QUEST_TAB=1 直接落在「江湖」页，方便截图验证传闻卡片
	var want_tab := OS.get_environment("YCTS_QUEST_TAB")
	if want_tab != "":
		_switch_tab(clampi(int(want_tab), 0, 2))
	show()
	GameState.set_mode(GameState.Mode.JOURNAL)

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

# ════════════════════════════════════════════════════════
# 构建
# ════════════════════════════════════════════════════════
func _build() -> void:
	var shell := PK.make_shell(self, Vector2(1120, 660), "江湖手札", "任务 · 风声 · 人物")
	var body: VBoxContainer = shell["body"]

	# ── 当前指引摘要 ───────────────────────────────────
	var summary_card := PK.accent_card(PK.PAPER_2, PK.GOLD)
	body.add_child(summary_card)
	var summary_box := VBoxContainer.new()
	summary_box.add_theme_constant_override("separation", 5)
	summary_card.add_child(summary_box)

	var summary_top := HBoxContainer.new()
	summary_top.add_theme_constant_override("separation", 8)
	summary_box.add_child(summary_top)
	summary_top.add_child(PK.label("当前", 13, PK.GOLD))
	summary_top.add_child(PK.label("%s" % "—", 16, PK.TEXT))

	_guide_title = summary_top.get_child(1) as Label
	summary_top.add_child(PK.spacer())
	_region_chip_row = HBoxContainer.new()
	_region_chip_row.add_theme_constant_override("separation", 6)
	summary_top.add_child(_region_chip_row)

	_guide_body = PK.label("", 13, PK.TEXT_DIM)
	_guide_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_box.add_child(_guide_body)

	# ── 主区：左列表 + 右指引 ───────────────────────────
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 14)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(middle)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	middle.add_child(left)

	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 6)
	left.add_child(tab_bar)

	var group := ButtonGroup.new()
	var tab_names := ["任务", "江湖", "人物"]
	for i in tab_names.size():
		var button := PK.tab_button(tab_names[i], Vector2(104, 32))
		button.button_group = group
		button.button_pressed = i == 0
		var tab_index := i
		button.pressed.connect(func() -> void: _switch_tab(tab_index))
		tab_bar.add_child(button)
		_tab_buttons.append(button)
	tab_bar.add_child(PK.spacer())

	_scroll_left = PK.scroll()
	left.add_child(_scroll_left)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	_scroll_left.add_child(_list_box)

	# 右侧指引栏
	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(320, 0)
	right.add_theme_stylebox_override("panel", PK.card_style(PK.PAPER_DIM))
	middle.add_child(right)

	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 8)
	right.add_child(right_box)
	right_box.add_child(PK.section_header("江湖指引"))
	_hint_label = PK.label("", 13, PK.TEXT_DIM)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(_hint_label)
	right_box.add_child(PK.divider())

	quest_focus_button = Button.new()
	quest_focus_button.text = "标记任务目标"
	UI_ART.apply_button(quest_focus_button)
	quest_focus_button.custom_minimum_size = Vector2(0, 36)
	quest_focus_button.pressed.connect(_mark_active_quest_target)
	right_box.add_child(quest_focus_button)

	clue_focus_button = Button.new()
	clue_focus_button.text = "标记线索目的地"
	UI_ART.apply_button(clue_focus_button)
	clue_focus_button.custom_minimum_size = Vector2(0, 36)
	clue_focus_button.pressed.connect(_mark_latest_adventure_clue_target)
	right_box.add_child(clue_focus_button)

	clear_target_button = Button.new()
	clear_target_button.text = "清除目的地"
	UI_ART.apply_button(clear_target_button)
	clear_target_button.custom_minimum_size = Vector2(0, 36)
	clear_target_button.pressed.connect(_clear_map_target)
	right_box.add_child(clear_target_button)

	right_box.add_child(PK.spacer())

	var close_button := Button.new()
	close_button.text = "合上手札"
	UI_ART.apply_button(close_button)
	close_button.custom_minimum_size = Vector2(0, 38)
	close_button.pressed.connect(close_panel)
	right_box.add_child(close_button)

func _switch_tab(index: int) -> void:
	_current_tab = index
	if index < _tab_buttons.size():
		_tab_buttons[index].button_pressed = true
	_rebuild_list()

var _scroll_left: ScrollContainer
var _region_chip_row: HBoxContainer
var _hint_label: Label

# ════════════════════════════════════════════════════════
# 刷新
# ════════════════════════════════════════════════════════
func _refresh() -> void:
	if _list_box == null:
		return
	_refresh_summary()
	_refresh_quest_focus_button()
	_refresh_clue_focus_button()
	_refresh_clear_target_button()
	_rebuild_list()

func _refresh_summary() -> void:
	var tracker := GameState.get_active_quest_tracker()
	var hint := GameState.get_active_story_quest_hint()
	if tracker.is_empty():
		tracker = "自由探索江湖"
	if GameState.active_quests.is_empty():
		hint = _fallback_next_step()
	if hint.is_empty():
		hint = "下一步：打开舆图寻找任务标记，或与附近 NPC 交谈。"
	# 终局阶段：任务日志必须自己说清楚「现在该去找谁落最后一子」，
	# 否则玩家打完旧案会以为游戏已经结束（旧版结局要靠等级/完成度暗判，玩家完全看不出来）。
	var story: Variant = _story_system()
	if story != null and story.has_method("get_finale_attention_line"):
		var finale_line := str(story.get_finale_attention_line())
		if not finale_line.is_empty():
			hint = "▶ %s" % finale_line
	_guide_title.text = tracker
	_hint_label.text = hint
	# 章节进度行：让玩家一眼看清自己在主线的第几章、整体走到哪一步
	var chapter_line := _chapter_progress_text()
	var body_text := "所在地：%s   ·   %s" % [GameState.current_region_name, _target_summary_text()]
	if not chapter_line.is_empty():
		body_text = "%s\n%s" % [chapter_line, body_text]
	_guide_body.text = body_text

	for c in _region_chip_row.get_children():
		_region_chip_row.remove_child(c)
		c.queue_free()
	_region_chip_row.add_child(PK.chip(GameState.current_region_name, PK.OK, 12))
	var target_id := GameState.map_target_region_id
	if target_id.is_empty():
		_region_chip_row.add_child(PK.chip("目的地未标记", PK.TEXT_DIM, 12))
	else:
		var region := GameData.get_region(target_id)
		var region_name := str(region.get("name", target_id)) if not region.is_empty() else target_id
		_region_chip_row.add_child(PK.chip("目的地：%s" % region_name, PK.GOLD, 12))

## 章节进度文本：第几章 / 总章数 + 当前章标题；由 StorySystem 取当前可进入章节
func _chapter_progress_text() -> String:
	var story: Variant = _story_system()
	if story == null or not story.has_method("get_current_active_chapter"):
		return ""
	var chapter: Dictionary = story.get_current_active_chapter()
	if chapter.is_empty():
		return ""
	var total := _all_chapter_ids().size()
	var idx := int(chapter.get("index", 0))
	var title := str(chapter.get("title", ""))
	var subtitle := str(chapter.get("subtitle", ""))
	var label := title if subtitle.is_empty() else "%s（%s）" % [title, subtitle]
	return "主线进度：第 %d/%d 章 · %s" % [maxi(1, idx + 1), total, label]

## StorySystem 是 RefCounted，不是 Node；这里只能弱取，取不到就当没有
func _story_system():
	if GameState == null:
		return null
	var node: Variant = GameState.get("story_system_node_ref")
	if node == null or not node.has_method("get_story_system"):
		return null
	return node.get_story_system()


## 没有进行中的任务时，直接列出「现在就能接」的委托，别让玩家空转
func _fallback_next_step() -> String:
	var candidates: Array[String] = []
	for quest in GameData.get_available_quests():
		if typeof(quest) != TYPE_DICTIONARY:
			continue
		var quest_id := str(quest.get("id", ""))
		if quest_id.is_empty():
			continue
		if GameState.completed_quests.has(quest_id) or GameState.active_quests.has(quest_id):
			continue
		if not bool(GameState.can_accept_quest(quest_id)):
			continue
		candidates.append("【%s】找%s" % [str(quest.get("title", quest_id)), str(quest.get("giver", "NPC"))])
	var base := ""
	if candidates.is_empty():
		base = "下一步：打开舆图寻找任务标记，或与附近 NPC 交谈。"
	else:
		var shown := candidates
		if shown.size() > 3:
			shown = shown.slice(0, 3)
		base = "下一步：现在就能接的委托 —— %s" % "、".join(shown)
	# 附上抉择后果（按步骤读，让玩家知道分支影响在哪里）
	var cons := _consequence_hint()
	if not cons.is_empty():
		base += "\n⚑ 你已做出的关键抉择：\n" + cons
	return base


func _target_summary_text() -> String:
	var target_summary := GameState.get_map_target_summary()
	if target_summary.is_empty():
		return "地图目的地：未标记"
	return target_summary

func _on_world_events_changed(_events: Array) -> void:
	if visible:
		_refresh()

func _clear_list() -> void:
	for c in _list_box.get_children():
		_list_box.remove_child(c)
		c.queue_free()

func _rebuild_list() -> void:
	if _list_box == null:
		return
	_clear_list()
	match _current_tab:
		0:
			_build_quest_tab()
		1:
			_build_rumor_tab()
		_:
			_build_relation_tab()

# ── 任务页 ──────────────────────────────────────────────
func _build_quest_tab() -> void:
	var active_ids: Array = GameState.active_quests.keys()
	if active_ids.is_empty():
		_list_box.add_child(PK.empty_box("卷", "手札上还是空白", "与镇上的人交谈，或在江湖中走走，故事自会出现"))
		return

	var main_count := 0
	for raw_id in active_ids:
		var quest_id := str(raw_id)
		var quest := GameData.get_quest(quest_id)
		if quest.is_empty():
			continue
		# 新手链（初入平安镇 → 镇东除恶 → 追捕采花大盗 → 英雄试炼）也是主线，
		# 旧版只按 "q_main" 前缀判定，序章四个任务在任务页里被错标成「江湖」支线。
		var is_main := _is_mainline_quest(quest_id)
		if is_main:
			main_count += 1
		_list_box.add_child(_quest_card(quest_id, quest, is_main))

	if not GameState.completed_quests.is_empty():
		_list_box.add_child(PK.section_header("已了结", "%d 桩" % GameState.completed_quests.size()))
		for raw_id in GameState.completed_quests:
			var quest_id := str(raw_id)
			var quest := GameData.get_quest(quest_id)
			if quest.is_empty():
				continue
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", PK.card_style(PK.PAPER_DIM))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)
			row.add_child(PK.label("✓", 14, PK.OK))
			row.add_child(PK.label(str(quest.get("title", quest_id)), 14, PK.TEXT_DIM))
			row.add_child(PK.spacer())
			row.add_child(PK.label("已完成", 12, PK.TEXT_FAINT))
			_list_box.add_child(card)

## 主线判定：q_main* 前缀 + 序章四连（GameState.STORY_QUEST_PRIORITY）+ 当前章 critical_quests
func _is_mainline_quest(quest_id: String) -> bool:
	if quest_id.begins_with("q_main"):
		return true
	if GameState.STORY_QUEST_PRIORITY.has(quest_id):
		return true
	for cid in _all_chapter_ids():
		var chapter := GameData.get_story_chapter(cid)
		if chapter.is_empty():
			continue
		if (chapter.get("critical_quests", []) as Array).has(quest_id):
			return true
	return false

## 所有章节 id 的顺序列表（用于主线下拉/进度展示，新增章节自动纳入）
func _all_chapter_ids() -> Array[String]:
	var ids: Array[String] = ["prologue", "chapter1", "chapter2", "chapter3", "chapter4", "chapter5", "chapter6"]
	return ids

## 任务所属章节（用于「第几章·链」标注），未找到返回空
func _chapter_of_quest(quest_id: String) -> Dictionary:
	for cid in _all_chapter_ids():
		var chapter := GameData.get_story_chapter(cid)
		if chapter.is_empty():
			continue
		if (chapter.get("critical_quests", []) as Array).has(quest_id):
			return chapter
	return {}

## 主线链位置提示：如「第一章·白金之乱 · 第2步」
func _quest_chain_step_text(quest_id: String) -> String:
	var chapter := _chapter_of_quest(quest_id)
	if chapter.is_empty():
		return ""
	var chapter_title := str(chapter.get("title", ""))
	var criticals: Array = chapter.get("critical_quests", [])
	var idx := criticals.find(quest_id)
	var step_text := ""
	if idx >= 0:
		step_text = " · 第%d/%d步" % [idx + 1, criticals.size()]
	return "%s%s" % [chapter_title, step_text]

## 后果提示：把玩家已做出的关键抉择翻译成一句通俗提示，附在当前任务卡上。
## 只读真实存在的 flag，不编造；没有相关抉择时返回空串。
func _consequence_hint() -> String:
	var hints: Array[String] = []
	if GameState.game_flags.get("story_conclave_public", false):
		hints.append("七派夜议你选择了「公开断令」——正道信任更深，但暗影司也记住了你。")
	elif GameState.game_flags.get("story_conclave_secret", false):
		hints.append("七派夜议你选择了「暗查旧账」——暗线拔得更干净，七派却多了一层疑心。")
	elif GameState.game_flags.get("story_conclave_betray", false):
		hints.append("七派夜议你选择了「倒戈投敌」——换来了横财与邪功，七派信任就此断裂。")
	if GameState.game_flags.get("story_epilogue_mercy", false):
		hints.append("旧案清算你选择了「清算有度」——给被胁迫的人留了回头路。")
	elif GameState.game_flags.get("story_epilogue_reckoning", false):
		hints.append("旧案清算你选择了「追剿残影」——旧怨被翻到明面，江湖更冷也更干净。")
	if GameState.game_flags.get("story_remnant_pursue", false):
		hints.append("残部余痕你选择了「追入西域」——名单上的暗桩被你亲手截断。")
	elif GameState.game_flags.get("story_remnant_settle", false):
		hints.append("残部余痕你选择了「以盟压残」——七派的通缉令替你走完了西域那条路。")
	return "\n".join(hints)


func _quest_card(quest_id: String, quest: Dictionary, is_main: bool) -> PanelContainer:
	var accent := PK.STORY if is_main else PK.SIDE
	var card := PK.accent_card(PK.PAPER_2, accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	var chain_text := _quest_chain_step_text(quest_id)
	if chain_text.is_empty():
		head.add_child(PK.chip("主线" if is_main else "江湖", accent, 11))
	else:
		head.add_child(PK.chip(chain_text, accent, 11))
	var title := PK.label(str(quest.get("title", quest_id)), 17, PK.TEXT)
	head.add_child(title)
	head.add_child(PK.spacer())
	head.add_child(PK.label("进行中", 12, PK.GOLD))

	var description := str(quest.get("description", ""))
	if not description.is_empty():
		var desc_label := PK.label(description, 13, PK.TEXT_DIM)
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(desc_label)

	# 限时提示：任务系统已注册时读取剩余时限，未注册则静默跳过，不影响面板
	var deadline_text := _quest_deadline_text(quest_id)
	if not deadline_text.is_empty():
		var deadline_label := PK.label(deadline_text, 12, PK.WARN)
		deadline_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(deadline_label)

	# 目标进度
	var objectives: Array = quest.get("objectives", [])
	for objective in objectives:
		var objective_data: Dictionary = objective
		var label_text := str(objective_data.get("label", objective_data.get("type", "目标")))
		var required := int(objective_data.get("count", 1))
		var progress_value := _objective_progress(quest_id, objective_data)
		var done := progress_value >= required
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		row.add_child(PK.label("✔" if done else "○", 13, PK.OK if done else PK.TEXT_FAINT))
		row.add_child(PK.label(label_text, 13, PK.TEXT if done else PK.TEXT_DIM))
		row.add_child(PK.spacer())
		row.add_child(PK.progress_bar(progress_value, required, PK.OK if done else accent, 88, 5))
		row.add_child(PK.label("完成" if done else "%d/%d" % [progress_value, required], 12, PK.OK if done else PK.TEXT_FAINT))

	# 下一步去哪 —— 任务卡上必须写死方向，不然玩家只能翻描述瞎猜
	var next_lines: Array[String] = []
	var next_hint := str(quest.get("next_hint", ""))
	if not next_hint.is_empty():
		next_lines.append("下一步：%s" % next_hint)
	var next_quest_id := str(quest.get("next_quest", ""))
	if not next_quest_id.is_empty():
		var next_quest := GameData.get_quest(next_quest_id)
		if not next_quest.is_empty():
			var next_title := str(next_quest.get("title", next_quest_id))
			var block_reason := GameState.get_quest_block_reason(next_quest_id)
			if GameState.active_quests.has(next_quest_id):
				# 已经在任务日志里（多线并行时可读性更好）
				next_lines.append("并行：【%s】进行中" % next_title)
			elif block_reason.is_empty():
				next_lines.append("后续：【%s】已在任务日志，随时可接" % next_title)
			elif bool(next_quest.get("auto_accept", false)) and block_reason.contains(str(quest.get("title", quest_id))):
				# 只差本任务这一环 → 完成后会自动接上，不要让玩家以为还要手动跑一趟
				next_lines.append("后续：【%s】（完成本任务后自动接取）" % next_title)
			else:
				next_lines.append("后续：【%s】——%s" % [next_title, block_reason])
	if not next_lines.is_empty():
		var next_label := PK.label("\n".join(next_lines), 12, Color(0.86, 0.78, 0.52, 0.95))
		next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(next_label)

	# 奖励
	var rewards := GameState.get_quest_reward_lines(quest_id)
	if not rewards.is_empty():
		var reward_label := PK.label("酬谢：" + " · ".join(rewards), 12, Color(0.760, 0.660, 0.440, 0.9))
		reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(reward_label)

	# 抉择后果：只挂在「当前第一条主线任务」上，避免每张卡重复刷屏
	var is_primary := false
	var active_keys := GameState.active_quests.keys()
	if not active_keys.is_empty() and str(active_keys[0]) == quest_id:
		is_primary = true
	if is_main and is_primary:
		var consequence := _consequence_hint()
		if not consequence.is_empty():
			var cons_label := PK.label("⚑ 你的抉择：" + consequence, 12, Color(0.78, 0.62, 0.52, 0.95))
			cons_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(cons_label)

	return card

## 限时任务剩余时间提示：通过 SystemManager 弱取任务系统，未注册时返回空串。
func _quest_deadline_text(quest_id: String) -> String:
	if SystemManager == null or not SystemManager.has_system("quest"):
		return ""
	var quest_system: Variant = SystemManager.get_system("quest")
	if quest_system == null or not quest_system.has_method("get_quest_remaining_hours"):
		return ""
	var remaining := float(quest_system.get_quest_remaining_hours(quest_id, GameState.day, GameState.hour))
	if remaining < 0.0:
		return ""
	if remaining < 1.0:
		return "⏳ 时限将尽，任务即将判负"
	return "⏳ 剩余时限：%.1f 时辰" % remaining

func _objective_progress(quest_id: String, objective: Dictionary) -> int:
	var state: Dictionary = GameState.active_quests.get(quest_id, {})
	var progress: Dictionary = state.get("progress", {})
	var key := ""
	var obj_type := str(objective.get("type", ""))
	var target := str(objective.get("target", ""))
	key = "%s:%s" % [obj_type, target]
	if progress.has(key):
		return int(progress[key])
	# 退化匹配：任意键包含 target
	for raw_key in progress.keys():
		if str(raw_key).contains(target) and not target.is_empty():
			return int(progress[raw_key])
	return 0

# ── 江湖页 ──────────────────────────────────────────────
func _build_rumor_tab() -> void:
	# 江湖页是传闻的唯一出口：进页面前补一次种子（幂等，与 StorySystemNode 启动时的注入互为兜底）
	var ss_node := GameState.story_system_node_ref
	if ss_node != null and ss_node.has_method("get_story_system"):
		var story_system: Variant = ss_node.get_story_system()
		if story_system != null and story_system.has_method("seed_initial_rumors"):
			story_system.seed_initial_rumors()
	var has_content := false
	var clues := GameState.get_adventure_clues(8)
	if not clues.is_empty():
		has_content = true
		_list_box.add_child(PK.section_header("奇遇线索", "%d 条" % clues.size()))
		for clue in clues:
			var clue_entry: Dictionary = clue
			_list_box.add_child(_clue_card(clue_entry))

	var trade_records := GameState.get_trade_records(5)
	if not trade_records.is_empty():
		has_content = true
		_list_box.add_child(PK.section_header("跑商履历", "商誉 %s（%d）" % [GameState.get_trade_reputation_title(), GameState.trade_reputation]))
		for raw in trade_records:
			var record: Dictionary = raw
			var card := PK.accent_card(PK.PAPER_2, PK.WARN)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)
			row.add_child(PK.label("第%d日" % int(record.get("day", GameState.day)), 12, PK.TEXT_FAINT))
			row.add_child(PK.label("%s → %s" % [str(record.get("source_region_name", "来路")), str(record.get("target_region_name", "目的地"))], 14, PK.TEXT))
			row.add_child(PK.label("%s x%d" % [str(record.get("item_name", "货物")), int(record.get("count", 1))], 13, PK.TEXT_DIM))
			row.add_child(PK.spacer())
			row.add_child(PK.chip("利 %d 两" % int(record.get("profit", 0)), PK.OK, 11))
			_list_box.add_child(card)

	var events := GameState.get_recent_world_events(24)
	if not events.is_empty():
		has_content = true
		var story_events: Array[Dictionary] = []
		var quest_events: Array[Dictionary] = []
		var other_events: Array[Dictionary] = []
		for raw_event in events:
			var event: Dictionary = raw_event
			var kind := str(event.get("kind", ""))
			if kind == "story" or kind == "story_choice":
				story_events.append(event)
			elif kind == "quest":
				quest_events.append(event)
			else:
				other_events.append(event)
		_list_box.add_child(PK.section_header("江湖风声"))
		if not story_events.is_empty():
			_list_box.add_child(PK.label("── 主线风声 ──", 12, Color(0.700, 0.600, 0.420, 0.9)))
			for event in story_events:
				_list_box.add_child(_event_card(event, PK.STORY))
		if not quest_events.is_empty():
			_list_box.add_child(PK.label("── 江湖轶事 ──", 12, Color(0.700, 0.600, 0.420, 0.9)))
			for event in quest_events:
				_list_box.add_child(_event_card(event, PK.SIDE))
		if not other_events.is_empty():
			_list_box.add_child(PK.label("── 四方见闻 ──", 12, Color(0.700, 0.600, 0.420, 0.9)))
			for event in other_events:
				_list_box.add_child(_event_card(event, PK.TEXT_FAINT))

	if not has_content:
		_list_box.add_child(PK.empty_box("风", "江湖还很安静", "走远些，风声与传闻自会进到你的手札里"))

func _clue_card(clue: Dictionary) -> PanelContainer:
	var resolved := bool(clue.get("resolved", false))
	var accent := PK.TEXT_FAINT if resolved else PK.DAILY
	var card := PK.accent_card(PK.PAPER_2, accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	head.add_child(PK.label("第%d日" % int(clue.get("day", GameState.day)), 12, PK.TEXT_FAINT))
	var region_name := str(clue.get("region_name", ""))
	if not region_name.is_empty():
		head.add_child(PK.chip(region_name, PK.GOLD, 11))
	head.add_child(PK.label(str(clue.get("title", "未名线索")), 15, PK.TEXT))
	head.add_child(PK.spacer())
	if resolved:
		head.add_child(PK.chip("已追到", PK.OK, 11))
	var target_region := str(clue.get("target_region_name", ""))
	if not target_region.is_empty() and not resolved:
		head.add_child(PK.chip("指向 %s" % target_region, PK.DAILY, 11))

	var description := str(clue.get("description", ""))
	if not description.is_empty():
		var desc := PK.label(description, 13, PK.TEXT_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(desc)
	var delivery := _clue_delivery_hint(clue)
	if not delivery.is_empty():
		var hint := PK.label(delivery, 12, PK.WARN)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	return card

func _event_card(event: Dictionary, accent: Color) -> PanelContainer:
	var card := PK.accent_card(PK.PAPER_2, accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	head.add_child(PK.label("第%d日" % int(event.get("day", GameState.day)), 12, PK.TEXT_FAINT))
	var region := str(event.get("region_name", ""))
	if not region.is_empty():
		head.add_child(PK.chip(region, PK.GOLD, 11))
	head.add_child(PK.label(str(event.get("title", "传闻")), 15, PK.TEXT))

	var description := str(event.get("description", ""))
	if not description.is_empty():
		var is_story := accent == PK.STORY
		var text := _story_event_literary_touch(str(event.get("title", "传闻")), description) if is_story else description
		var desc := PK.label(text, 13, PK.TEXT_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(desc)
	return card

# ── 人物页 ──────────────────────────────────────────────
func _build_relation_tab() -> void:
	var names: Array = GameState.CORE_RUMOR_NPCS
	var any := false
	for raw_name in names:
		var npc_name := str(raw_name)
		var npc := GameData.get_npc_by_name(npc_name)
		if npc.is_empty():
			continue
		any = true
		var memory := GameState.get_npc_memory(npc_name)
		var relation := GameState.get_npc_relation_label(npc_name)
		var favor := int(memory.get("favor", 0))
		var faction := GameData.get_faction_name(str(npc.get("faction", "none")))

		var accent := PK.OK if favor > 0 else (PK.BAD if favor < 0 else PK.TEXT_FAINT)
		var card := PK.accent_card(PK.PAPER_2, accent)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		card.add_child(box)

		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		box.add_child(head)
		head.add_child(PK.glyph_box("侠", PK.GOLD, 30, 14))
		head.add_child(PK.label(npc_name, 16, PK.TEXT))
		head.add_child(PK.label(faction, 12, PK.TEXT_FAINT))
		head.add_child(PK.spacer())
		head.add_child(PK.chip(relation, accent, 11))
		head.add_child(PK.label("%+d" % favor if favor != 0 else "0", 13, accent))

		var memories: Array = memory.get("memories", [])
		if memories.is_empty():
			box.add_child(PK.label("暂无特别记忆。", 12, PK.TEXT_FAINT))
		else:
			var start: int = max(0, memories.size() - 2)
			for index in range(start, memories.size()):
				box.add_child(PK.label("· %s" % str(memories[index]), 12, PK.TEXT_DIM))

	if not any:
		_list_box.add_child(PK.empty_box("人", "尚未结识江湖人", "多与人攀谈，人情往来会在此留下痕迹"))

# ════════════════════════════════════════════════════════
# 数据辅助（沿用原逻辑）
# ════════════════════════════════════════════════════════
func _clue_delivery_hint(clue: Dictionary) -> String:
	if str(clue.get("source", "")) != "market":
		return ""
	var item_id := _market_item_id_from_clue(str(clue.get("id", "")))
	if item_id.is_empty():
		return ""
	var item := GameData.get_item(item_id)
	if item.is_empty():
		return ""
	var target_region := str(clue.get("target_region_name", ""))
	var target_text := "，前往%s交割" % target_region if not target_region.is_empty() else ""
	var resolved_text := "已交割" if bool(clue.get("resolved", false)) else "待交割"
	var count := _market_delivery_count_for_item(item_id)
	var count_text := " x%d" % count if count > 1 else ""
	return "需带：%s%s%s（%s）" % [str(item.get("name", item_id)), count_text, target_text, resolved_text]

func _market_item_id_from_clue(clue_id: String) -> String:
	var item_pos := clue_id.find("item_")
	if item_pos < 0:
		return ""
	return clue_id.substr(item_pos)

func _market_delivery_count_for_item(item_id: String) -> int:
	if item_id.is_empty():
		return 0
	var item := GameData.get_item(item_id)
	if item.is_empty():
		return 0
	var base_price := int(item.get("price", 18))
	if base_price <= 10:
		return 4
	if base_price <= 20:
		return 3
	if base_price <= 60:
		return 2
	return 1

func _story_event_literary_touch(title: String, description: String) -> String:
	var enriched := {
		"平安镇初闻": "你在平安镇醒来，客栈檐角的铜铃在风里轻响。\n江湖风声还只是几句闲话，但暗处的影子已经动了。",
		"江湖初成": "神秘人败退时留下了一句话——「洛阳的旧火，烧了十五年还没灭。」\n洛阳旧案和暗影司的名字，第一次连在了一起。",
		"洛阳旧火重燃": "苏家旧宅遗址的焦木下，\n有人发现了一块刻着残月的玉佩。\n武林盟的旧卷不再安静，有人连夜翻开了泛黄的纸页。",
		"暗影书信现世": "两封密信被截获，信上的暗号与七派门规如出一辙。\n山门之间的信任，第一次有了裂纹。\n是谁在替暗影司传信？",
		"七派风声渐紧": "太极、雪山、逍遥都听见了暗处的脚步声。\n夜路开始不太平，有人在暗处说：\n「七派里，有暗影司的眼睛。」",
		"暗影眼线暴露": "黑衣大盗败退时，腰间掉下半截密令。\n暗影司藏在路上的眼睛，少了一只。",
		"断令归卷": "断令的花纹与武林盟旧卷的落款严丝合缝。\n七派夜议，终于有了拿得出手的证据。\n有人开始紧张了。",
		"武林夜议成局": description,
		"血月残印现世": "血月使者败退，暗影司的旧账里第一次露出一个名字——\n「无面主事」。没有人见过他的脸，\n但他留下的每一道残印，都指向同一条路。",
		"无面账册归卷": "无面君失手，苏家账册落入你手。\n账册最后一页画着一幅地形图——\n暗影司总坛的方位，终于浮出水面。",
		"影司总坛暂破": "暗影司影主败退，总坛暗道被七派合力封堵。\n江湖各派，终于有了短暂的喘息。\n但余烬未灭，暗处的火种还在燃烧。",
		"总坛余烬未灭": "苏梦瑶、陈天行与花间暗线开始清点暗影司残部。\n苏家旧账，终于能翻到最后几页了。",
		"旧案终册落印": "武林盟与七派共同落印，苏家旧案暂得收束。\n卷宗封面上多了一行小字：\n「此案见证者——%s。江湖有眼，公道在人心。」" % GameState.player.get("name", "无名少侠"),
		"江湖留灯": "你选择封存旧案。\n苏梦瑶在苏家旧宅的废墟上，点了一盏灯。\n她说：有些伤疤不必揭开，但要让后人记得这里曾经亮过。",
		"残影清剿": "你选择追剿到底。\n陈天行放下说书人的醒木，拿起了剑。\n他说：故事还没讲完——暗处的影子，一个都不能留。",
		"清算有度": "七派共同封存旧案，只清点首恶和铁证。\n几处被胁迫的暗线得以改过，\n江湖在这一夜，少了一场血雨腥风。",
		"追剿残影": "武林盟连夜清查暗影司残部，\n几条蛰伏多年的旧怨被翻到明面。\n有人在暗处说：旧案虽了，但新的账册，才刚刚翻开。"
	}
	if enriched.has(title):
		return enriched[title]
	return description

# ── 地图目标按钮逻辑（保持原样） ─────────────────────────
func _latest_adventure_clue_with_target() -> Dictionary:
	var clues := GameState.get_adventure_clues(0)
	for index in range(clues.size() - 1, -1, -1):
		var clue: Dictionary = clues[index]
		if bool(clue.get("resolved", false)):
			continue
		var target_region_id := str(clue.get("target_region_id", ""))
		if not target_region_id.is_empty() and not GameData.get_region(target_region_id).is_empty():
			return clue
	return {}

func _refresh_clue_focus_button() -> void:
	if clue_focus_button == null:
		return
	var clue := _latest_adventure_clue_with_target()
	if clue.is_empty():
		clue_focus_button.text = "标记线索目的地"
		clue_focus_button.disabled = true
		clue_focus_button.tooltip_text = "暂无带目标区域的奇遇线索"
		return
	var target_region_name := str(clue.get("target_region_name", ""))
	if target_region_name.is_empty():
		target_region_name = str(GameData.get_region(str(clue.get("target_region_id", ""))).get("name", "目的地"))
	clue_focus_button.text = "标记：%s" % target_region_name
	clue_focus_button.disabled = false
	clue_focus_button.tooltip_text = "把最近奇遇线索标记到世界地图"

func _refresh_clear_target_button() -> void:
	if clear_target_button == null:
		return
	var target_region_id := GameState.map_target_region_id
	if target_region_id.is_empty():
		clear_target_button.text = "清除目的地"
		clear_target_button.disabled = true
		clear_target_button.tooltip_text = "当前没有地图目的地"
		return
	var target_region := GameData.get_region(target_region_id)
	var target_name := str(target_region.get("name", target_region_id)) if not target_region.is_empty() else target_region_id
	clear_target_button.text = "清除：%s" % target_name
	clear_target_button.disabled = false
	clear_target_button.tooltip_text = "清除当前地图目的地"

func _refresh_quest_focus_button() -> void:
	if quest_focus_button == null:
		return
	var region := GameState.get_active_quest_target_region()
	if region.is_empty():
		quest_focus_button.text = "标记任务目标"
		quest_focus_button.disabled = true
		quest_focus_button.tooltip_text = "当前任务暂无可标记区域"
		return
	var region_name := str(region.get("name", region.get("id", "目标")))
	quest_focus_button.text = "任务：%s" % region_name
	quest_focus_button.disabled = false
	var target_label := GameState.get_active_quest_target_label()
	quest_focus_button.tooltip_text = "把%s标记到世界地图" % target_label if not target_label.is_empty() else "把当前任务目标标记到世界地图"

func _mark_active_quest_target() -> void:
	var region := GameState.get_active_quest_target_region()
	if region.is_empty():
		EventBus.emit_toast("当前任务暂无可标记区域")
		_refresh_quest_focus_button()
		return
	var region_id := str(region.get("id", ""))
	var region_name := str(region.get("name", region_id))
	GameState.set_map_target_region(region_id)
	EventBus.emit_toast("已标记任务目标：%s" % region_name)
	_refresh()

func _mark_latest_adventure_clue_target() -> void:
	var clue := _latest_adventure_clue_with_target()
	if clue.is_empty():
		EventBus.emit_toast("暂无可标记的奇遇线索")
		_refresh_clue_focus_button()
		return
	var target_region_id := str(clue.get("target_region_id", ""))
	var target_region_name := str(clue.get("target_region_name", ""))
	if target_region_name.is_empty():
		target_region_name = str(GameData.get_region(target_region_id).get("name", target_region_id))
	GameState.set_map_target_region(target_region_id)
	EventBus.emit_toast("已标记奇遇目的地：%s" % target_region_name)
	_refresh()

func _clear_map_target() -> void:
	if GameState.map_target_region_id.is_empty():
		EventBus.emit_toast("当前没有地图目的地")
		_refresh_clear_target_button()
		return
	GameState.set_map_target_region("")
	EventBus.emit_toast("已清除地图目的地")
	_refresh()
