extends RefCounted
class_name StorySystem

## 剧情内容推进引擎
##
## 核心职责：
## 1. 章节管理器 — 5个故事章节的前置条件检查与推进
## 2. Flag 系统 — 全局叙事状态跟踪
## 3. 叙事触发器 — 区域进入/对话/战斗胜利/物品获得触发剧情
## 4. 巨变事件 — 特定剧情后改变区域描述/NPC对话/可用任务
## 5. NPC好感度 → 对话选项分支

var _state: Node

func _init(state: Node) -> void:
	_state = state


# ============================================================
# 1. 章节管理器
# ============================================================

## 检测某章节是否满足进入条件
func check_chapter_prerequisites(chapter_id: String) -> Dictionary:
	var chapter := GameData.get_story_chapter(chapter_id)
	if chapter.is_empty():
		return {"ok": false, "reason": "章节不存在"}
	var prereqs: Dictionary = chapter.get("prerequisites", {})
	
	# 等级检测
	var min_level := int(prereqs.get("level", 0))
	if min_level > 0 and int(_state.player.get("level", 1)) < min_level:
		return {"ok": false, "reason": "等级达到 %d 后可进入该章节" % min_level}
	
	# 前置章节检测
	var completed_chapters: Array = prereqs.get("completed_chapters", [])
	for cid in completed_chapters:
		if not _is_chapter_completed(str(cid)):
			return {"ok": false, "reason": "需先完成上一章节"}
	
	# 前置任务检测
	var quest_completed := str(prereqs.get("quest_completed", ""))
	if not quest_completed.is_empty() and not _state.completed_quests.has(quest_completed):
		var quest := GameData.get_quest(quest_completed)
		return {"ok": false, "reason": "需先完成【%s】" % str(quest.get("title", quest_completed))}

	# 「任一条任务完成即可」检测（用于分支互斥的章节，如尾声分支）
	var any_quest_completed: Array = prereqs.get("any_quest_completed", [])
	if not any_quest_completed.is_empty():
		var any_done := false
		for qid in any_quest_completed:
			if _state.completed_quests.has(str(qid)):
				any_done = true
				break
		if not any_done:
			var first_q := GameData.get_quest(str(any_quest_completed[0]))
			return {"ok": false, "reason": "需先完成【%s】等前置剧情" % str(first_q.get("title", str(any_quest_completed[0])))}

	# 前置 Flag 检测
	var required_flags: Array = prereqs.get("required_flags", [])
	for flag in required_flags:
		if not bool(_state.game_flags.get(str(flag), false)):
			return {"ok": false, "reason": "条件尚不满足"}
	
	return {"ok": true, "chapter": chapter}


## 获取当前可进入的章节（按顺序返回第一个可进入但尚未完成的）
func get_current_active_chapter() -> Dictionary:
	for chapter in GameData.get_all_story_chapters():
		var cid := str(chapter.get("id", ""))
		if _is_chapter_completed(cid):
			continue
		var check := check_chapter_prerequisites(cid)
		if check.get("ok", false):
			return chapter
	# 全部完成则返回最后一章
	var chapters := GameData.get_all_story_chapters()
	if not chapters.is_empty():
		# 旧版此处直接返回最后一章：玩家在第二章等级不足于第三章时，HUD 会显示「终章」，
		# 让人以为剧情跳章了。改为返回「下一个尚未完成的章节」，即玩家正在走向的那一章。
		for chapter in chapters:
			if not _is_chapter_completed(str(chapter.get("id", ""))):
				return chapter
		return chapters[chapters.size() - 1]
	return {}


## 获取当前章节ID
func get_current_chapter_id() -> String:
	return str(get_current_active_chapter().get("id", ""))


## 获取当前章节 title
func get_current_chapter_title() -> String:
	var ch := get_current_active_chapter()
	return str(ch.get("title", "自由探索"))


## 获取章节中可触发的待处理事件
func get_pending_chapter_events(chapter_id: String) -> Array[Dictionary]:
	var chapter := GameData.get_story_chapter(chapter_id)
	if chapter.is_empty():
		return []
	var events: Array = chapter.get("events", [])
	var result: Array[Dictionary] = []
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var event_id := str(event.get("id", ""))
		# 跳过已触发的
		if _state.game_flags.has("story_event_%s" % event_id):
			continue
		# 检查是否可触发
		if _check_event_trigger(event):
			result.append(event.duplicate(true))
	return result


## 触发指定章节事件
func trigger_chapter_event(event_id: String) -> bool:
	# 先在所有章节中查找事件
	for chapter in GameData.get_all_story_chapters():
		var events: Array = chapter.get("events", [])
		for event in events:
			if typeof(event) != TYPE_DICTIONARY:
				continue
			if str(event.get("id", "")) != event_id:
				continue
			if _state.game_flags.has("story_event_%s" % event_id):
				return false
			_apply_event_outcomes(event)
			_state.game_flags["story_event_%s" % event_id] = true
			_state.game_flags["last_story_event"] = event_id
			_emit_event_details(event)
			# 剧情战斗事件：先把台词落地，再请求开战（真正的战斗由 main 负责）
			if str(event.get("type", "")) == "battle":
				EventBus.story_battle_requested.emit(event_id)
			_check_chapter_completion(str(chapter.get("id", "")))
			EventBus.quests_changed.emit()
			return true
	return false


## 检查事件触发条件
func _check_event_trigger(event: Dictionary) -> bool:
	var trigger: Dictionary = event.get("trigger", {})
	if trigger.is_empty():
		return false
	var kind := str(trigger.get("kind", ""))
	var tid := str(trigger.get("id", ""))
	match kind:
		"region_enter":
			return _state.current_region_id == tid
		"npc_talk":
			return bool(_state.game_flags.get("talked_%s" % tid, false))
		"quest_completed":
			return _state.completed_quests.has(tid)
		"flag_set":
			return bool(_state.game_flags.get(tid, false))
		"item_obtained":
			return int(_state.inventory.get(tid, 0)) > 0
		"level_reach":
			return int(_state.player.get("level", 1)) >= int(trigger.get("value", 1))
		"always":
			return true
		_:
			return false
	return false


## 应用事件结果
func _apply_event_outcomes(event: Dictionary) -> void:
	var outcomes: Dictionary = event.get("outcomes", {})
	# 设置 flag
	var set_flags: Array = outcomes.get("set_flags", [])
	for flag in set_flags:
		_state.game_flags[str(flag)] = true
	# 添加世界事件
	var world_event: Dictionary = outcomes.get("add_world_event", {})
	if not world_event.is_empty():
		var title := str(world_event.get("title", "剧情事件"))
		var desc := str(world_event.get("description", ""))
		var region_id := str(world_event.get("region_id", _state.current_region_id))
		_state.append_world_event("story", title, desc, region_id, 4)
	# 添加线索
	var clue: Dictionary = outcomes.get("add_clue", {})
	if not clue.is_empty():
		_state.record_adventure_clue("", str(clue.get("title", "")), str(clue.get("description", "")), _state.current_region_id, "剧情")
	# 增加好感度
	var favors: Dictionary = outcomes.get("add_favor", {})
	for npc_name in favors.keys():
		var delta := int(favors[npc_name])
		var mem: Dictionary = _state.get_npc_memory(str(npc_name))
		var old := int(mem.get("favor", 0))
		var new_favor := clampi(old + delta, -100, 100)
		if _state.npc_memory.has(str(npc_name)):
			_state.npc_memory[str(npc_name)]["favor"] = new_favor
	# 添加物品
	var items: Dictionary = outcomes.get("add_items", {})
	for item_id in items.keys():
		_state.add_item(str(item_id), int(items[item_id]))


## 触发战斗事件（由 CombatSystem 调用）
func trigger_event_battle(event_id: String) -> Dictionary:
	for chapter in GameData.get_all_story_chapters():
		var events: Array = chapter.get("events", [])
		for event in events:
			if typeof(event) != TYPE_DICTIONARY:
				continue
			if str(event.get("id", "")) != event_id:
				continue
			var enemy_data: Dictionary = event.get("enemy", {})
			if enemy_data.is_empty():
				return {}
			return {
				"event_id": event_id,
				"main_enemy": str(enemy_data.get("id", "")),
				"count": int(enemy_data.get("count", 1)),
				"minions": _string_array(enemy_data.get("minions", [])),
				"dialogue": event.get("dialogue", [])
			}
	return {}


## 章节完成检测
func _check_chapter_completion(chapter_id: String) -> void:
	var chapter := GameData.get_story_chapter(chapter_id)
	if chapter.is_empty():
		return
	var completion: Dictionary = chapter.get("completion_trigger", {})
	var check_flags: Array = completion.get("check_flags", [])
	for flag in check_flags:
		if not bool(_state.game_flags.get(str(flag), false)):
			return
	_state.game_flags["chapter_%s_completed" % chapter_id] = true
	_state.game_flags["last_completed_chapter"] = chapter_id
	# 发送章节完成消息
	var chapter_name := str(chapter.get("title", chapter_id))
	EventBus.emit_toast("剧情推进：【%s】已完成" % chapter_name)
	# 应用章节完成后的区域变化（cataclysm effects）
	_apply_chapter_cataclysms(chapter_id)


## 章节是否已完成
func _is_chapter_completed(chapter_id: String) -> bool:
	return bool(_state.game_flags.get("chapter_%s_completed" % chapter_id, false))


## 获取已完成章节列表
func get_completed_chapter_ids() -> Array[String]:
	var result: Array[String] = []
	for chapter in GameData.get_all_story_chapters():
		var cid := str(chapter.get("id", ""))
		if _is_chapter_completed(cid):
			result.append(cid)
	return result


## 获取当前剧情阶段描述
func get_current_story_stage_description() -> String:
	var chapter := get_current_active_chapter()
	if chapter.is_empty():
		return "江湖仍在继续"
	return str(chapter.get("description", "探索江湖"))


## 获取剧情进度文本（用于 UI 显示）
func get_story_progress_text() -> String:
	var total := GameData.get_story_chapter_count()
	var completed := get_completed_chapter_ids().size()
	var current := get_current_active_chapter()
	var current_title := str(current.get("title", "序章"))
	var current_subtitle := str(current.get("subtitle", ""))
	if not current_subtitle.is_empty():
		return "剧情进度：%d/%d · %s（%s）" % [completed, total, current_title, current_subtitle]
	return "剧情进度：%d/%d · %s" % [completed, total, current_title]


# ============================================================
# 2. 巨变事件系统（Cataclysm）
# ============================================================

## 章节完成后的世界变化
func _apply_chapter_cataclysms(chapter_id: String) -> void:
	match chapter_id:
		"chapter1":
			_apply_c1_aftermath()
		"chapter2":
			_apply_c2_aftermath()
		"chapter3":
			_apply_c3_aftermath()
		"chapter4":
			_apply_c4_aftermath()
		"chapter5":
			_apply_c5_aftermath()
		"chapter6":
			_apply_c6_aftermath()


func _apply_c1_aftermath() -> void:
	# 血月夜袭后：洛阳氛围变化、暗影司眼线减少、NPC 对话更新
	_state.game_flags["cataclysm_blood_moon"] = true
	_state.append_world_event("cataclysm", "洛阳夜变", "血月夜袭之后，洛阳城的夜市提早收摊，巡逻的捕快比往常多了一倍。百姓低头赶路，不敢久留街头。", "luoyang", 3)
	# 更新区域状态
	_apply_region_story_state("luoyang", {"mood": "紧张", "night_activity": "reduced"})


func _apply_c2_aftermath() -> void:
	# 暗影总坛覆灭后：长安地区暗影势力消退、新 NPC 出现
	_state.game_flags["cataclysm_citadel_fallen"] = true
	_state.append_world_event("cataclysm", "暗影司覆灭", "暗影司总坛被攻破的消息传遍江湖，长安城的暗桩一夜之间跑了大半。酒馆里开始有人大着胆子议论暗影司的旧事。", "changan", 4)
	_apply_region_story_state("changan", {"shadow_influence": "collapsed"})
	# 卧底恢复身份
	_state.game_flags["npc_spy_revealed"] = true


func _apply_c3_aftermath() -> void:
	# 西域秘境揭秘后：西域商路变化
	_state.game_flags["cataclysm_west_gained"] = true
	_state.append_world_event("cataclysm", "西域风吹", "沙漠之心的归属震动西域，原本依附暗影司的几股沙匪势力开始倒向中原。西域商路重现生机。", "west_region", 3)


func _apply_c4_aftermath() -> void:
	# 最终战后：全江湖翻新
	_state.game_flags["cataclysm_final"] = true
	_state.append_world_event("cataclysm", "天下新章", "户部侍郎落马，朝廷与武林的关系翻开新的一页。七派夜议重开，武林盟开始重建。这是一个旧时代的结束，也是一个新时代的开始。", "luoyang", 5)
	_apply_region_story_state("luoyang", {"mood": "重建", "authority": "武林盟"})
	_apply_region_story_state("changan", {"mood": "平静", "authority": "武林盟与朝廷分治"})
	_apply_region_story_state("qinghe", {"mood": "安宁"})
	# 旧版：章节完成即 _state.trigger_ending()，玩家还没做终局抉择就被判定结局。
	# 现在改成「终局之门打开」：旧案已封，等玩家在苏梦瑶/陈天行面前落下最后一子（见 EXTRA_STORY_CHOICES）。
	_state.game_flags["story_finale_open"] = true
	_state.append_world_event("story", "最后一子",
		"旧案终册已封，江湖暂时安静下来。苏梦瑶在洛阳等一个答案，陈天行也是——你怎么处置这二十年，就是江湖往后二十年的样子。",
		"luoyang", 5)
	EventBus.emit_toast("旧案已封 —— 去洛阳寻苏梦瑶或陈天行，落最后一子")


func _apply_c5_aftermath() -> void:
	# 残部清剿后：西域商路重开，暗影司名单肃清
	_state.game_flags["cataclysm_remnant_settled"] = true
	_state.append_world_event("cataclysm", "残部肃清", "暗影司最后半部账册被追回，名单上的暗桩或被拔除、或被武林盟收押。西域古道上再不见那面蛇缠剑的旗子。", "longxi_desert", 4)
	_apply_region_story_state("longxi_desert", {"mood": "安定", "shadow_influence": "purged"})
	_apply_region_story_state("changan", {"mood": "余波初定"})


func _apply_c6_aftermath() -> void:
	# 青冥归处：全部主线收束
	_state.game_flags["cataclysm_qingming"] = true
	_state.append_world_event("cataclysm", "铁剑还山", "你把完整的玉佩和二十年的恩怨一并带回青冥山。师父青云老人留书下山，江湖从此少了一个少侠，多了一段传说。", "qinghe", 5)
	_apply_region_story_state("qinghe", {"mood": "安宁", "authority": "正道同心"})
	EventBus.emit_toast("主线终章：【青冥归处】已完成 —— 江湖的路，你自己选")


func apply_region_story_state(region_id: String, changes: Dictionary) -> void:
	_apply_region_story_state(region_id, changes)


## 修改区域状态（持久化）
func _apply_region_story_state(region_id: String, changes: Dictionary) -> void:
	if not _state.region_state.has(region_id):
		_state.region_state[region_id] = {"discovered": false, "exploration": 5, "visited": [], "exploration_milestones": []}
	var state: Dictionary = _state.region_state[region_id]
	for key in changes.keys():
		state[str(key)] = changes[key]
	_state.region_state[region_id] = state


## 获取区域受剧情影响后的描述
func get_region_story_description(region_id: String) -> String:
	var region := GameData.get_region(region_id)
	if region.is_empty():
		return ""
	var base := str(region.get("description", ""))
	var state: Dictionary = _state.region_state.get(region_id, {})
	var mood := str(state.get("mood", ""))
	if not mood.is_empty():
		return "%s（当前：%s）" % [base, mood]
	return base


# ============================================================
# 3. NPC 关系与好感度系统增强
# ============================================================

## 25 条江湖传闻（title ≤ 12 字，desc 一到两句），同时是对话面板【风声】的唯一来源。
const RUMORS: Array[Dictionary] = [

	{"kind": "rumor", "title": "十五年前洛阳大火", "desc": "传说那场火烧了整整一夜，苏家老宅的地基至今发黑。有胆大的孩子进去捡过焦铜钱，出来就说屋里有人哭。", "region": "luoyang", "severity": 4},
	{"kind": "rumor", "title": "暗影司的蛇形标记", "desc": "近半年长安城各派门口都被人画过一条蛇缠剑的标记。没人承认是谁画的，查也查不到。", "region": "changan", "severity": 3},
	{"kind": "quest", "title": "八卦门失传卷轴", "desc": "玄机子说门中失了一卷奇门残页，上面的推演术能算人死期。他怀疑是门内有内鬼。", "region": "bagua_sect", "severity": 2},
	{"kind": "quest", "title": "花间派老妪独白", "desc": "花如玉喝醉后说过一句：苏家旧案不该只查暗影司，朝廷的人也脱不了干系。", "region": "flower_sect", "severity": 3},
	{"kind": "quest", "title": "红莲教火烧密令", "desc": "烈火截获了一封烧了半截的密信，落款是一只没有瞳孔的眼睛。他认不出字迹，但认得纸——是宫里的御纸。", "region": "honglian_sect", "severity": 3},
	{"kind": "quest", "title": "那迦派毒圃失窃", "desc": "蛇王养了十年的毒草被人连根刨走。他没报官，只让人传了一句话：偷草的人碰过草，活不过半个月。", "region": "naja_sect", "severity": 2},
	{"kind": "quest", "title": "太极门论道疑云", "desc": "太极真人闭关三日，出来只说了一句：推手的时候我摸到了另一只手——不是人的。", "region": "taiji_sect", "severity": 3},
	{"kind": "quest", "title": "雪山派冰窟回音", "desc": "冰魄说雪崩之后，冰窟里多了三声敲击的回音。她让人堵了洞口，谁也不许再进。", "region": "xueshan_sect", "severity": 3},
	{"kind": "quest", "title": "逍遥宫棋谱残局", "desc": "逍遥子摆下一局残棋，说自己走了三年没解开。谁解开了，他就把逍遥宫的一个秘密说给谁听。", "region": "xiaoyao_sect", "severity": 2},
	{"kind": "rumor", "title": "平安镇无名尸骨", "desc": "镇东荒地去年挖出一具白骨，颈骨有勒痕，身上穿着二十年前的官服。捕快把案子压下了。", "region": "qinghe", "severity": 3},
	{"kind": "rumor", "title": "少林寺闭门谢客", "desc": "少林寺上月忽然关了山门，对外只说修缮。但有人看见半夜有马车从侧门进出，车辙很深。", "region": "songshan_peak", "severity": 3},
	{"kind": "rumor", "title": "临安暗桩交易", "desc": "临安夜市有一个布号，夜里不卖布，只卖消息。一个消息三文钱，真假不保。", "region": "linan", "severity": 2},
	{"kind": "rumor", "title": "襄阳铁匠铺怪刃", "desc": "襄阳城东的铁匠铺接了一单怪活：打一把没有刃的刀。取货的人蒙着脸，给的钱够铺子吃一年。", "region": "jiangling", "severity": 2},
	{"kind": "rumor", "title": "成都药市夺方", "desc": "天府药市有人在收一张古丹方，出价高得离谱。平一指说那是失传的「九转化血方」，不该现世。", "region": "chengdu", "severity": 2},
	{"kind": "rumor", "title": "黄河渡口夜渡", "desc": "黄河渡口的船夫说，每月十五总有人渡河不坐船——踩着水就走过去了。他不敢再看第二眼。", "region": "huanghe_valley", "severity": 3},
	{"kind": "rumor", "title": "秦岭深处鼓声", "desc": "进秦岭采药的药农说，深夜能听见地底有擂鼓声。有人说那是暗影司的地下分舵，有人说是矿脉，没人敢去验证。", "region": "qinling_deep", "severity": 3},
	{"kind": "rumor", "title": "武当山论剑旧约", "desc": "武当山每年重阳都有人在旧剑台上放一壶酒。没人知道是放给谁的，但一直有人放。", "region": "wudang_peak", "severity": 2},
	{"kind": "quest", "title": "西域商人驼铃谜", "desc": "西域商人说沙漠深处有一片废墟，废墟里有一间没门的石室。石室墙上刻着一段话——看得懂的人，能拿到比宝藏更值钱的东西。", "region": "longxi_desert", "severity": 3},
	{"kind": "quest", "title": "药王谷丹方之争", "desc": "药王谷的丹方被人偷抄了一份，抄的人没抄全，缺了最后一味引子。缺的那味，在临安的药市上被人重金悬赏。", "region": "qinling_deep", "severity": 3},
	{"kind": "quest", "title": "魔教残部西迁", "desc": "魔教总坛被破之后，残部一路西迁。有人看见他们在陇西的荒漠里扎营，营火摆成了一个字。", "region": "longxi_desert", "severity": 3},
	{"kind": "rumor", "title": "朝廷密使入蜀", "desc": "一个月前有一队朝廷装束的人进了蜀地，不走官道，专挑山路。巴蜀的老猎人认出其中一个人的靴子是御制的。", "region": "shudao_mtn", "severity": 3},
	{"kind": "rumor", "title": "峨眉山月下剑影", "desc": "峨眉金顶的僧人说，月圆之夜能看见一道白影在舍身崖边练剑。剑光很冷，不像是人的剑法。", "region": "emei_sacred", "severity": 2},
	{"kind": "rumor", "title": "太湖湖心岛石阵", "desc": "太湖的渔民说，湖心岛上不知何时多了一圈石阵。石头很新，不像古迹，但岛上从没人去过。", "region": "taihu_lake", "severity": 2},
	{"kind": "rumor", "title": "华山绝壁刻字", "desc": "华山绝壁上有半片摩崖，字被人凿掉大半，只剩三个字：「断令者」。去年有人想去拓，回来时手抖了半个月。", "region": "huashan_cliff", "severity": 4},
	{"kind": "rumor", "title": "洞庭湖底铁箱", "desc": "洞庭的渔户说，湖底沉着十几口铁箱，箱盖都朝上，像有人特意摆好等人来捞。三年前打捞过一只，里面只有一件官袍。", "region": "dongting_lake", "severity": 2}
]


func seed_initial_rumors() -> void:
	if bool(_state.game_flags.get("story_rumors_seeded", false)):
		return
	_state.game_flags["story_rumors_seeded"] = true
	for r in RUMORS:
		_state.append_world_event(str(r["kind"]), str(r["title"]), str(r["desc"]), str(r["region"]), int(r["severity"]))


## 一句话街谈（≤24 字），给对话面板的「【风声】」用。
## 只从 RUMORS 里取：旧版把世界事件的 title+description 原样拼成
## 「平安镇天色尚明，有人从洛阳城带来消息：初踏江湖，青冥山的轮廓在身后渐渐淡成一笔淡墨。」
## ——前半是天气闲谈、后半是旁白散文，两个信息源挤在一句里，读起来像故障文本。
func get_rumor_hint(seed_text: String = "") -> String:
	if RUMORS.is_empty():
		return ""
	var total := RUMORS.size()
	var idx: int = abs(hash(seed_text)) % total
	for offset in range(total):
		var r: Dictionary = RUMORS[(idx + offset) % total]
		var region_id := str(r.get("region", ""))
		var region := _rumor_region_name(region_id)
		var title := str(r.get("title", ""))
		var text := title if region.is_empty() else "%s：%s" % [region, title]
		if text.length() <= 24:
			return text
	return str(RUMORS[idx].get("title", "")).substr(0, 23)


func _rumor_region_name(region_id: String) -> String:
	if region_id.is_empty():
		return ""
	var region: Dictionary = GameData.get_region(region_id)
	return str(region.get("name", ""))


## 获取 NPC 基于情节和好感度的分支对话
func get_branch_dialogue(npc_name: String) -> Dictionary:
	# 检查是否有剧情对话
	var story_dialogue := _get_story_dialogue_for_npc(npc_name)
	if not story_dialogue.is_empty():
		return story_dialogue
	
	# 检查好感度对应的关系线
	var favor: int = _state.get_npc_favor(npc_name)
	var relation: String = _state.get_npc_relation_label(npc_name)
	
	# 获取基础对话
	var base_lines := GameData.get_dialogue_lines(npc_name)
	if base_lines.is_empty():
		base_lines = ["江湖路远，少侠保重。"]
	
	var favor_line := _get_favor_line(npc_name, favor)
	
	return {
		"type": "casual",
		"relation": relation,
		"favor": favor,
		"lines": base_lines,
		"favor_line": favor_line,
		"is_story": false
	}


## 获取 NPC 在当前剧情阶段的剧情对话
func _get_story_dialogue_for_npc(npc_name: String) -> Dictionary:
	# 从当前章节事件中查找 NPC 对话
	var chapter_id := get_current_chapter_id()
	var chapter := GameData.get_story_chapter(chapter_id)
	if chapter.is_empty():
		return {}
	var events: Array = chapter.get("events", [])
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var event_id := str(event.get("id", ""))
		if _state.game_flags.has("story_event_%s" % event_id):
			continue
		var dialogues: Array = event.get("dialogue", [])
		for d in dialogues:
			if typeof(d) != TYPE_DICTIONARY:
				continue
			if str(d.get("speaker", "")) == npc_name:
				# 这个 NPC 在当前事件中有对话
				return {
					"type": "story",
					"event_id": event_id,
					"lines": [str(d.get("text", "..."))],
					"is_story": true
				}
	return {}


## 好感度影响下的特殊对话
func _get_favor_line(npc_name: String, favor: int) -> String:
	if favor >= 70:
		return "%s 看到你，眼中带着笑意。" % npc_name
	elif favor >= 40:
		return "%s 对你态度友善，愿意多说几句。" % npc_name
	elif favor >= 10:
		return "%s 微微点头，算是打了招呼。" % npc_name
	elif favor < -30:
		return "%s 看你的眼神带着戒备。" % npc_name
	elif favor < -60:
		return "%s 避开你的目光，手按在刀柄上。" % npc_name
	return ""


# ============================================================
# 4. 叙事触发系统（由外部系统调用）
# ============================================================

## 玩家进入新区域时调用
func on_region_enter(region_id: String) -> void:
	if region_id.is_empty():
		return
	# 新存档后 StorySystemNode._ready() 的注入会被 GameState 重置清空，
	# 这里按进区时机补种（幂等，靠 story_rumors_seeded 旗标挡住重复）。
	seed_initial_rumors()
	_dispatch_trigger("region_enter", region_id)


## 玩家完成任务时调用
func on_quest_completed(quest_id: String) -> void:
	if quest_id.is_empty():
		return
	_dispatch_trigger("quest_completed", quest_id)
	_advance_quest_chain(quest_id)
	# 尾声任务完成 = 玩家已走完所有分支，这时候才真正结算结局。
	# 旧版这里没有触发，只有章节完成时才会 trigger_ending()，导致尾声任务完成后毫无反应。
	if GameState.EPILOGUE_QUEST_IDS.has(quest_id):
		trigger_ending()


## 玩家与 NPC 对话时调用
func on_npc_talk(npc_name: String) -> void:
	if npc_name.is_empty():
		return
	_state.game_flags["talked_%s" % npc_name] = true
	_dispatch_trigger("npc_talk", npc_name)


## 获得物品时调用
func on_item_obtained(item_id: String) -> void:
	if item_id.is_empty():
		return
	_dispatch_trigger("item_obtained", item_id)


## 战斗胜利时调用（由 CombatSystem 调用）
func on_battle_won(enemy_id: String) -> void:
	if enemy_id.is_empty():
		return
	_dispatch_trigger("battle_won", enemy_id)


## 玩家升级时调用（level_reach 事件没有信号源，必须在这里兜住）
func on_level_up(new_level: int) -> void:
	_state.game_flags["reached_level_%d" % new_level] = true
	_dispatch_trigger("level_reach", "")


## 统一事件派发：同一次信号触发「所有」匹配事件。
## 旧版每个处理器找到第一个匹配事件就 return，同 trigger 的第二个事件永远不触发。
func _dispatch_trigger(kind: String, target_id: String) -> void:
	for chapter in GameData.get_all_story_chapters():
		var events: Array = chapter.get("events", [])
		for event in events:
			if typeof(event) != TYPE_DICTIONARY:
				continue
			var trigger: Dictionary = event.get("trigger", {})
			if str(trigger.get("kind", "")) != kind:
				continue
			if not target_id.is_empty() and str(trigger.get("id", "")) != target_id:
				continue
			var event_id := str(event.get("id", ""))
			if _state.game_flags.has("story_event_%s" % event_id):
				continue
			trigger_chapter_event(event_id)
	poll_story_events()


## 全局补偿轮询：flag_set / level_reach / always 这类「状态型」触发条件没有任何信号源，
## 旧版从不轮询，因此所有依赖 flag 的链式剧情（终章三连、片尾）永远不会触发。
## 每次最多推进 max_events 个事件以免刷屏，剩下的等下一次轮询继续。
func poll_story_events(max_events: int = 6) -> int:
	if _state == null or max_events <= 0:
		return 0
	# 防重入：触发事件内部会 emit quests_changed，可能再次回到本函数
	if bool(_state.game_flags.get("story_polling", false)):
		return 0
	_state.game_flags["story_polling"] = true
	var triggered := 0
	# 事件之间存在 flag 链（如 c4_court_reveal → c4_old_man_choice → … → c4_epilogue），
	# 单轮遍历只能推进一层，因此反复扫描直到没有新事件可触发（或触及上限）。
	var progressed := true
	while progressed and triggered < max_events:
		progressed = false
		for chapter in GameData.get_all_story_chapters():
			if triggered >= max_events:
				break
			var chapter_id := str(chapter.get("id", ""))
			# 未解锁的章节保持沉默：避免还没走到就提前剧透后续章节
			if not bool(check_chapter_prerequisites(chapter_id).get("ok", false)):
				continue
			var events: Array = chapter.get("events", [])
			for event in events:
				if triggered >= max_events:
					break
				if typeof(event) != TYPE_DICTIONARY:
					continue
				var event_id := str(event.get("id", ""))
				if _state.game_flags.has("story_event_%s" % event_id):
					continue
				if not _check_event_trigger(event):
					continue
				if trigger_chapter_event(event_id):
					triggered += 1
					progressed = true
	_state.game_flags["story_polling"] = false
	return triggered


## 数据驱动接续：任务完成后读 quests.json 的 next_quest 推进任务链。
## 旧版接续是 game_state.gd 里的硬编码字典（story_chain），这里与它幂等共存：
## 字典先跑，本函数发现目标已在进行中就直接跳过，不会重复接任务。
func _advance_quest_chain(quest_id: String) -> void:
	var quest := GameData.get_quest(quest_id)
	if quest.is_empty():
		return
	var next_id := str(quest.get("next_quest", ""))
	if next_id.is_empty():
		return
	var next_quest := GameData.get_quest(next_id)
	if next_quest.is_empty():
		push_warning("[story] next_quest 指向不存在的任务：%s -> %s" % [quest_id, next_id])
		return
	if _state.active_quests.has(next_id) or _state.completed_quests.has(next_id):
		return
	var next_title := str(next_quest.get("title", next_id))
	if bool(next_quest.get("auto_accept", false)):
		if bool(_state.can_accept_quest(next_id)):
			_state.accept_quest(next_id)
		else:
			EventBus.emit_toast("新线索：【%s】——%s" % [next_title, _state.get_quest_block_reason(next_id)])
	else:
		EventBus.emit_toast("新线索：【%s】（可在任务日志中查看）" % next_title)


# ============================================================
# 5. 辅助方法
# ============================================================

func _emit_event_details(event: Dictionary) -> void:
	var title := str(event.get("title", "事件"))
	# 旧版事件台词只弹一条「剧情事件：标题」就丢了 —— 26 段剧情全是白写的。
	# 现在把台词落进「江湖风声」（可随时回看），并用 toast 提示首句，让剧情真正发生。
	var lines := _dialogue_lines(event.get("dialogue", []))
	if lines.is_empty():
		EventBus.emit_toast("剧情事件：%s" % title)
		return
	var region_id := str(_state.current_region_id)
	if _state.has_method("append_world_event"):
		# 江湖风声里的描述会被 NPC 的「风声」台词引用，太长会撑破对话框，取前两句即可
		var summary_lines := lines.slice(0, mini(2, lines.size()))
		_state.append_world_event("story", title, " ".join(summary_lines), region_id, 4)
	EventBus.emit_toast("剧情：%s" % title)
	EventBus.emit_toast(str(lines[0]))


## 把事件台词（[{speaker,text}]）压成「说话人：台词」行，供江湖风声回看
func _dialogue_lines(value) -> Array[String]:
	var result: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		return result
	for entry in value:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var text := str(entry.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		var speaker := str(entry.get("speaker", "")).strip_edges()
		result.append(text if speaker.is_empty() else "%s：%s" % [speaker, text])
	return result


func _string_array(value) -> Array[String]:
	if typeof(value) != TYPE_ARRAY:
		return []
	var result: Array[String] = []
	for item in value:
		result.append(str(item))
	return result


# ============================================================
# 保留的原有功能（道德、门派等，通过 GameState 委托）
# ============================================================

## 武学「臻于化境」的判定等级（旧版误用不存在的 GameData.get_skill_max_level）
const SKILL_MASTER_LEVEL := 5
## 商贾结局所需银两：必须高于主线的全部收入，才算「刻意走商道」
const MERCHANT_ENDING_MONEY := 12000

const DAODE_MIN := -100
const DAODE_MAX := 100
const DAODE_TIER_LABELS := {
	3: "正气凛然",
	2: "侠义心肠",
	1: "行事端正",
	0: "中立",
	-1: "行事偏激",
	-2: "歹毒狠辣",
	-3: "罪大恶极"
}
const NPC_ATTITUDE_TABLE := {
	"good": ["极度友好", "友好", "客气", "中立", "警惕", "敌视", "追杀"],
	"evil": ["敌视", "警惕", "中立", "客气", "友好", "极度友好", "崇拜"],
	"neutral": ["尊敬", "客气", "正常", "正常", "警惕", "畏惧", "恐惧"]
}

const STORY_CHOICE_DEFINITIONS := [
	{
		"id": "choice_conclave_public",
		"group": "conclave_path",
		"flag": "story_conclave_public",
		"npcs": ["苏梦瑶", "太极真人"],
		"title": "公开断令",
		"description": "把断令证据交给七派公开夜议，换取正道信任，但也会惊动暗影司。",
		"requires_completed": ["q_main_broken_token"],
		"blocks_completed": ["q_main_wulin_conclave"],
		"region_id": "luoyang",
		"event_title": "断令公议",
		"event_description": "你主张公开断令证据，七派可信之人开始以明面名义聚拢。",
		"memory": "你主张公开断令证据，愿把七派信任放在明处。",
		"daode": 4,
		"money": 0,
		"items": {}
	},
	{
		"id": "choice_conclave_secret",
		"group": "conclave_path",
		"flag": "story_conclave_secret",
		"npcs": ["苏梦瑶", "陈天行"],
		"title": "暗查旧账",
		"description": "暂不公开断令，先沿苏家旧账暗查暗影司线人，可少惊动敌人但会让七派疑心更重。",
		"requires_completed": ["q_main_broken_token"],
		"blocks_completed": ["q_main_wulin_conclave"],
		"region_id": "changan",
		"event_title": "旧账暗查",
		"event_description": "你决定暂压断令，借陈天行旧账暗查暗影司线人。",
		"memory": "你选择暂压断令，沿苏家旧账暗中追查。",
		"daode": 1,
		"money": 80,
		"items": {"item_shengji": 1}
	},
	{
		"id": "choice_conclave_betray",
		"group": "conclave_path",
		"flag": "story_conclave_betray",
		"npcs": ["赵无极", "陈天行"],
		"title": "倒戈投敌",
		"description": "把断令证据私下交给暗影司线人，换取功法与银两，七派信任就此断裂。",
		"requires_completed": ["q_main_broken_token"],
		"blocks_completed": ["q_main_wulin_conclave"],
		"region_id": "changan",
		"event_title": "倒戈投敌",
		"event_description": "你把断令证据暗送暗影司，换得一笔横财与一门邪功，七派明面上的信任再无从谈起。",
		"memory": "你选择倒戈投敌，把断令证据卖给了暗影司。",
		"daode": -60,
		"money": 300,
		"items": {"item_shengji": 2}
	},
	{
		"id": "choice_epilogue_mercy",
		"group": "epilogue_path",
		"flag": "story_epilogue_mercy",
		"npcs": ["苏梦瑶", "太极真人"],
		"title": "清算有度",
		"description": "封存旧案后只清点首恶和暗线证据，给被胁迫的小人物留一条改过路。",
		"requires_completed": ["q_main_old_case_closure"],
		"blocks_completed": ["q_main_epilogue_mercy", "q_main_epilogue_reckoning"],
		"region_id": "luoyang",
		"event_title": "清算有度",
		"event_description": "你决定把旧案清算压在首恶与铁证上，七派开始收束余波而不是扩大仇怨。",
		"memory": "你选择清算有度，愿给被胁迫的人留一条回头路。",
		"daode": 8,
		"money": 0,
		"items": {"item_dan": 1}
	},
	{
		"id": "choice_epilogue_reckoning",
		"group": "epilogue_path",
		"flag": "story_epilogue_reckoning",
		"npcs": ["陈天行", "赵无极"],
		"title": "追剿残影",
		"description": "趁暗影司总坛新破继续清剿残部，换来更干净的江湖，但会把许多旧怨翻到明面。",
		"requires_completed": ["q_main_old_case_closure"],
		"blocks_completed": ["q_main_epilogue_mercy", "q_main_epilogue_reckoning"],
		"region_id": "changan",
		"event_title": "追剿残影",
		"event_description": "你决定趁势追剿暗影司残部，武林盟与几路暗线开始连夜清查。",
		"memory": "你选择追剿残影，宁可翻出旧怨也不让暗影司残部蛰伏。",
		"daode": 2,
		"money": 160,
		"items": {"item_shengji": 1}
	},
	{
		"id": "choice_epilogue_massacre",
		"group": "epilogue_path",
		"flag": "story_epilogue_massacre",
		"npcs": ["赵无极", "陈天行"],
		"title": "赶尽杀绝",
		"description": "不分首恶从犯，连同知情百姓一并灭口，永绝后患，但血债累累。",
		"requires_completed": ["q_main_old_case_closure"],
		"blocks_completed": ["q_main_epilogue_mercy", "q_main_epilogue_reckoning"],
		"region_id": "changan",
		"event_title": "赶尽杀绝",
		"event_description": "你下令连根拔起，知情者无论首从一并灭口，江湖一时噤声，血债却记在了你头上。",
		"memory": "你选择赶尽杀绝，连知情百姓也不放过。",
		"daode": -175,
		"money": 400,
		"items": {"item_dan": 2, "item_shengji": 1}
	},
	{
		"id": "choice_court_oath",
		"group": "finale_path",
		"flag": "story_court_oath",
		"npcs": ["陈天行", "赵无极", "老夫子"],
		"title": "投效朝廷",
		"description": "把账册与沙漠之心一并呈上户部，换一纸六扇门的令牌。旧案到此为止，你成了庙堂插在江湖里的那根钉子。",
		"requires_completed": ["q_main_old_case_closure"],
		"blocks_completed": ["q_main_epilogue_mercy", "q_main_epilogue_reckoning"],
		"region_id": "luoyang",
		"event_title": "铁令在手",
		"event_description": "你把旧案的所有卷宗封进官箱，换上六扇门的腰牌。从此江湖的规矩，要让位于庙堂的律令。",
		"memory": "你投效朝廷，把旧案卷宗交了出去。",
		"daode": -30,
		"money": 1500,
		"items": {"item_shengji": 2},
		"joined_court": true,
		"immediate_ending": true
	},
	{
		"id": "choice_epilogue_walkaway",
		"group": "epilogue_path",
		"flag": "story_epilogue_walkaway",
		"npcs": ["逍遥子", "苏梦瑶", "赵无极"],
		"title": "事了拂衣",
		"description": "旧案既封，你不领功、不追剿，也不投庙堂，把剑埋进青冥山的松土里，从此江湖只传你的名字。",
		"requires_completed": ["q_main_old_case_closure"],
		"blocks_completed": ["q_main_epilogue_mercy", "q_main_epilogue_reckoning"],
		"region_id": "luoyang",
		"event_title": "事了拂衣",
		"event_description": "你把终册副本留在武林盟，自己空手走出洛阳城门。没人拦你，也没人送行。",
		"memory": "你选择事了拂衣，把功劳和仇怨都留在洛阳。",
		"daode": 0,
		"money": 0,
		"items": {},
		"immediate_ending": true
	},
	{
		"id": "choice_remnant_pursue",
		"group": "remnant_path",
		"flag": "story_remnant_pursue",
		"npcs": ["苏梦瑶", "陈天行"],
		"title": "追入西域",
		"description": "亲自追着半部账册入西域古道，在残部重建暗影司之前截住那条线。",
		"requires_completed": ["q_main_remnant_clue"],
		"blocks_completed": ["q_main_remnant_hunt"],
		"region_id": "longxi_desert",
		"event_title": "追入西域",
		"event_description": "你决定亲自追入西域古道。苏梦瑶替你备好干粮，陈天行把说书人的醒木塞给你：路上若闷，就替我讲两段。",
		"memory": "你选择亲自追入西域，把暗影司残部堵在沙漠里。",
		"daode": 6,
		"money": 0,
		"items": {"item_dan": 1},
		"start_quest": "q_main_remnant_hunt"
	},
	{
		"id": "choice_remnant_settle",
		"group": "remnant_path",
		"flag": "story_remnant_settle",
		"npcs": ["苏梦瑶", "太极真人"],
		"title": "以盟压残",
		"description": "不亲自犯险，请武林盟发七派通缉，以明面之力把残部压回西域。",
		"requires_completed": ["q_main_remnant_clue"],
		"blocks_completed": ["q_main_remnant_hunt"],
		"region_id": "luoyang",
		"event_title": "以盟压残",
		"event_description": "你请太极真人以武林盟名义发出通缉，七派联手封了西域商路与渡口。残部被困死在沙海里，账册由武林盟收押。",
		"memory": "你选择借武林盟之力围堵残部，不去亲手追猎。",
		"daode": 3,
		"money": 200,
		"items": {"item_shengji": 1},
		"start_quest": "q_main_remnant_hunt"
	}
]

const ENDING_DEFINITIONS := [
	{
		"id": "ending_justice",
		"title": "正义结局 · 武林盟主",
		"description": "你横刀立于聚贤庄的盟主台上，七派掌门依次拱手致礼。\n\n那些被暗影司抹去的名字——苏家一门、洛阳冤狱的屈死骨、江湖上失踪的散人——在你的追查下终于重见天日。断令公文被你拓印百份，分发各派存档，朝廷再不敢暗设厅堂。\n\n你订下《武林新约》：各派恩怨由盟会调停，不得株连；旧案只追首恶，胁从不问。赵无极将玄铁令交到你手中时只说了一句：「这把椅子，你坐得稳。」\n\n江湖从此多了一个规矩：凡事过了盟主那关，才算过了。盟主台上你回望，台下站着平阿四的药童、捕快的老搭档、阎商的镖师——他们不是来观礼的，是来认这条新的规矩。有人劝你把断令原卷烧了，说留着是祸根。你只回一句：祸根留着，才好让人记得这祸是怎么来的。这句话被写进了《武林新约》的第一条注脚。",
		"epitaph": "正气长存，盟印在手。"
	},
	{
		"id": "ending_righteous",
		"title": "正派结局 · 一代大侠",
		"description": "你没有坐上盟主那把椅子，但你的名字比盟主传得更远。\n\n从平安镇到长安，从秦岭深谷到陇西荒漠，你管过的每一桩闲事都被人记在心里。药农说你的剑快，但救人更快；西域商队的驼铃匠人说，你替他挡过沙匪，分文不取。\n\n你帮平阿四的医馆筹过药钱，替阎商的商号驱过山贼。捕快巡城时，有人问及旧案，他总说：「那位大侠来过了，案子结了。」\n\n多年以后，江湖游侠提起你，比的不是谁的武功高，而是谁见过你的面——见过你的人，都算是走过运的。你留下的那本行脚簿被临安书坊刻印成册，卖三文一本。买的人多半不是练武的，只是想知道一个人怎么能一辈子不亏心。有个说书人把你的故事说了三十年，每回说到平安镇那场雨，台下的老人还是会抬手擦眼睛。你的剑挂在墙上落了灰，倒是那本行脚簿，被翻得起了毛边。",
		"epitaph": "侠名远播，青史留痕。"
	},
	{
		"id": "ending_neutral",
		"title": "中立结局 · 隐士高人",
		"description": "事了之后，你把断令文书放在旧案馆的梁上，拍拍手走了。\n\n江湖上没人知道你去了哪里。有人说在太湖的湖心岛见过一个独坐的人影，面前的残局已摆了三年；也有人说逍遥宫外那棵老梅树下，每年新雪上都有一行脚印——雪停之前就走了。\n\n你没有选边站——既未投效朝廷，也未与七派深交。你虽收了暗影司的旧档，却没有拿去换任何人的利益。那枚断令在你手里捂了许久，最后被你丢进了秦岭深谷的裂缝里。\n\n后来有人在那里建了一座无名祠，供的不是神，是一个连名字都没留下的人。那枚断令后来被人从谷底捞了上来，摆在无名祠的供桌上。去的人不多，但每个去的人都会在那张残棋前坐一会儿。太湖的渔民后来改了口，说岛上的石阵是留给有心人看的——看的人来了又走，石阵一直没散。",
		"epitaph": "逍遥物外，不系名利。"
	},
	{
		"id": "ending_dark",
		"title": "邪派结局 · 魔教教主",
		"description": "你坐上魔教总坛的石座时，下面跪着的不再是残部，而是被你打服的七派叛徒和暗影司旧部。\n\n你用断令的末尾几页换来了暗影司的密谍名录——然后一条一条地清算那些不肯归顺的线人。烈火站在你左首，蛇王在右，花如玉为你斟上了第一杯庆功酒。\n\n你挥师向北，连破少林、武当的山门。太极真人闭门不出，冰魄率雪山派弟子投降。七派私下议和你提出的条件：每年纳贡，子弟入教受训。\n\n从此江湖上只剩一个声音——你从石座上往下看的时候，觉得这幅画面恰到好处。有人在你座下跪了三年，抬头时才发现石座上的不是人，是一道规矩。规矩不认恩，也不认仇，只认强弱。七派每年纳贡的银车从山门下过，车辙压出两道深沟，十年之后还在。你从石座上往下看的时候，觉得这幅画面恰到好处。",
		"epitaph": "魔焰滔天，教令如山。"
	},
	{
		"id": "ending_evil",
		"title": "邪恶结局 · 武林公敌",
		"description": "你太贪，太狠，不给人留活路。七派忍了你很久，终于忍不下去了。\n\n追捕令传遍南北：洛阳平安镇的何喜贴了你的画像，长安巡捕亲自带队搜捕，连远在陇西的西域商人都收到了密信——「此人面善心黑，见则避之。」\n\n你烧过药王谷的药田，抢过阎商的镖银，把平一指的医馆砸成废墟。你踩了每一条线，越了每一道界，直到江湖上再没有一个肯收留你的人。\n\n最后围剿你的人，是你曾经放过一次的暗影刺客——他回来报恩的方式，是在你被围攻时为你挡了一箭。但这也不够换你一条命了。你的名字后来成了骂人的话。江湖上骂人最狠的一句是：「你莫不是要让那一位再来一趟？」何喜临死前说，他贴过一百张你的画像，只有一张画得像——那一张他留给了自己。可惜一百张里没有一张画得出你后来做的事。",
		"epitaph": "千夫所指，百死难赎。"
	},
	{
		"id": "ending_court",
		"title": "朝廷结局 · 鹰犬之途",
		"description": "你接了六扇门的令牌，成了穿官靴的江湖人。\n\n这个位置不算高，但你拿得到别人拿不到的东西——暗影司的完整名单、各派安插在朝中的眼线，以及一份被重新撰写过的断令。朝廷要的不是公道，是要让「暗影司」三个字从所有卷宗里消失。你帮了这个忙。\n\n作为回报，你得到了临安夜市那家布号的经营权——卖消息的摊子，背后站着你。朝中有人想查旧案，得先过了你这一关。七派掌门见你表面客气，背地里牙咬得咯咯响，但没人敢动你。\n\n江湖称你为「铁袖」——袖中有铁令，翻手为云，覆手为雨。你死那天六扇门降了半旗，江湖上没人哭。临安夜市那家布号照旧开门，只是从那天起，真的只卖布了。江湖人后来编了句顺口溜：宁走夜路撞鬼，不惹铁袖一回。令牌在你袖中磨得发亮，像一块不会说话的旧伤。",
		"epitaph": "铁令在手，江湖低头。"
	},
	{
		"id": "ending_merchant",
		"title": "商贾结局 · 富甲一方",
		"description": "你把剑卖了，买下了一支商队。\n\n这是你最不江湖的选择，却做得比谁都熟练。你跟着阎商的驼队走了一趟陇西，学会了看风向、认驼印、在漫天风沙里定方向。你在临安收了布号的股，在长安盘了半条街的铺面，在成都药市上买断了三味最紧俏的药材。\n\n朝廷征粮需要你运，七派铸钱需要你的银号过手。你搭的桥，两边都走。烈火和蛇王打架，你给他们同时供货——左手的刀，右手的药，各不耽误。\n\n后来有人在黄河渡口看见你——你换了布衣，蹲在码头边跟船夫分一壶酒，怀里揣着一本新账册。江湖的刀光剑影，与你这账册上的出入相比，不过是一笔小数目。你的账册后来被人从黄河渡口捞上来，纸都泡烂了。可懂行的人一看那笔迹就说：这是那位的手笔，错不了。你临终把银号交给伙计时只交代一句：利可以薄，账不能假。",
		"epitaph": "银两过手，天下入彀。"
	},
	{
		"id": "ending_grandmaster",
		"title": "宗师结局 · 开宗立派",
		"description": "你将毕生所学融会贯通，自创一派。\n\n开派那天来的人不多——逍遥子送了一局残棋做贺礼，太极真人写了「自性为法」四字，冰魄派人搬来一块千年玄冰，说「供在你山门前，镇场子用。」\n\n你收了七个徒弟：三个是江湖散人的孤儿，两个是药王谷送来的学徒，还有一个是西域商人从沙漠里捡回来的孩子，最后一个——是你自己。你把毕生的笔记重新写了一遍，每一条心法都注解得清清楚楚，连断令的重重阴谋也写进了门规的引篇：要让后世知道，这派不是凭空开的，是从一堆旧案灰烬里长出来的。\n\n后世论及武学源流，皆以你这一代为分水岭。你的拳经剑谱被奉为圭臬，而那座山门上的对联，是你自己题的八个字：「见过黑暗，才开此门。」山门前的玄冰化了一半，弟子们没补。他们说化掉的那一半，正是留给后来人的位置。",
		"epitaph": "一脉开宗，百代师表。"
	}
]

const CONTEXTUAL_DIALOGUES := {
	"苏梦瑶": [
		{"after": "q_intro_town", "lines": ["平安镇的青石板路我走过很多次，但从没在这里找到过苏家的消息。", "你若愿意帮我追查洛阳旧案，花间派不会亏待你。", "别急，先在镇上站稳脚跟——江湖的事，不是一天能翻完的。"]},
		{"after": "q_clear_thugs", "lines": ["镇东的事我听说了一些——你出手很快，但那几个恶徒不过是冰山一角。", "背后的线还在暗处，你若想往下查，先留意洛阳方向的消息。", "花间派在洛阳有人，你若有需要，我可以替你递一句话。"]},
		{"min_favor": 50, "lines": ["你在镇上做的那些事，花间派的姐妹们都看在眼里。", "苏家旧案没那么简单，你愿意信我，我便信你。", "有些话我从不对外人说——但你不一样。"]},
		{"after": "q_main_luoyang_ashes", "lines": ["洛阳旧火的线索总算有了着落，多亏你肯追查。", "母亲留下的玉佩花纹和断令对上了，这绝不是巧合。", "暗影司的人不会善罢甘休，你接下来要小心水路。"]},
		{"after": "q_main_after_shadow", "lines": ["苏家的账册终于翻到了最后一页，多谢你。", "旧案终册落印在即，但你心里要有数——有些事不是一纸文书能了的。", "无论最后怎么收束，花间派欠你一个人情。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册已落印，苏家冤屈总算有了一个交代。", "江湖的路还长，往后若需要花间派助力，你只管开口。", "母亲若泉下有知，该瞑目了。"]},
		{"after": "q_main_remnant_clue", "lines": ["陈观海死前把半部账册抄了副本，交给了西域驼队，名单上还有没清算的人。", "去西域之前，先找陈天行核对路线——他比谁都清楚暗影司的走法。", "这一趟若回不来……算了，你向来是回得来的。"]},
		{"after": "q_main_last_page", "lines": ["账册追回，名单上的人也终于有了了断。多谢你。", "你要回青冥山见师父？有些话，或许只有他亲口说才作数。", "苏家的旧灯，我替你一直留着。"]}
	],
	"陈天行": [
		{"after": "q_intro_town", "lines": ["平安镇的说书人见得多、讲得多，但也有些事只能在桌底下讲。", "洛阳旧火的事你若感兴趣，夜里来客栈，我给你讲一段外围的故事。", "听说你在打听暗处的事——小心，有些话传了不该传的人，你的命就不值钱了。"]},
		{"after": "q_clear_thugs", "lines": ["镇东那几个恶徒是被人雇的——雇他们的人出手不算大方，但也够买几条人命。", "你若继续追查，背后的人很快会知道你的名字。", "说书人有一句话送给你：江湖上的第一课，不是怎么出招，是怎么看出谁在出招。"]},
		{"min_favor": 50, "lines": ["你在这镇上走得越深，越会发现说书人的话里藏了多少东西。", "有些故事我不能写在纸上，只能当面说给你听。", "暗处的眼睛不只一双——你现在也是被看的人了。"]},
		{"after": "q_main_shadow_letters", "lines": ["两封密信到手了？好，暗影司的暗线终于被拽到了明面上。", "密信上的暗号和七派门规有关，这不是巧合，是有人故意留下破绽。", "接下来别走官道，暗影司的眼线盯着呢。"]},
		{"after": "q_main_broken_token", "lines": ["断令花纹对上了武林盟旧卷，七派夜议有了真正的证据。", "你做了我做不到的事——我只会说书，你却把故事变成了铁案。", "夜议之后，暗影司不会再安坐了，你要做好准备。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册落印了，说书人终于可以把这段故事讲完了。", "你选了哪条路收尾，我都知道——江湖没有不透风的墙。", "长安城还是老样子，但你我都知道，暗处的棋局已经翻了。"]},
		{"after": "q_main_remnant_clue", "lines": ["苏梦瑶也收到消息了？好，半部账册的事我来核实——驼队的脚程比信差慢，我们来得及。", "西域那条路你走过一次了，再走一趟，熟路也熟人心。", "说书人把账册的事隐去没讲——等追回来了，我再补上这一段。"]},
		{"after": "q_main_last_page", "lines": ["最后一页账纸追回来了，暗影司前后二十年的事，终于能彻底合上卷宗。", "你要回青冥山？替我给青云老人带句话：说书人的故事，再不讲就凉了。", "长安城的茶楼还留着你那桌，你什么时候回来都行。"]}
	],
	"赵无极": [
		{"min_favor": 40, "lines": ["你在洛阳的名声不小——该知道的人，都已经知道了。", "武林盟的门槛高，但你若愿意，我可以为你引路。", "洛阳旧案的水很深，踩下去之前，先想清楚自己要站在哪一边。"]},
		{"after": "q_main_broken_token", "lines": ["断令归卷，证据确凿，武林盟不能再装聋作哑了。", "夜议的事我在安排，七派中可信的人不多，但够用。", "你若想在武林盟留一条路，这时候出力是最好的时机。"]},
		{"after": "q_main_wulin_conclave", "lines": ["夜议成局，暗影司的幕布终于被撕开了一角。", "七派各怀心事，但至少在暗影司这件事上，他们站到了一起。", "接下来打总坛，武林盟能给的支援我会给，但你不要指望太多。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册落印，武林盟的卷宗里终于补上了这一页。", "你做的选择，我无权评判——江湖人各有各的规矩。", "若日后还需要武林盟出面，拿着这封信来找我。"]}
	],
	"玄机子": [
		{"after": "q_hero_trial", "lines": ["八卦门的推演之术告诉我，你命中有三条路可选。", "你的根骨不错，但心性才是决定你能走多远的东西。", "若你愿意，我可以传你几手奇门基础——走江湖用得着。"]},
		{"min_favor": 50, "lines": ["推演之数越算越明——你的命格和别人不一样。", "这门里的事，我都看在眼里。你身上有一种……不属于这里的气息。", "你若有心探究自己的来历，来后山找我。"]},
		{"after": "q_main_sect_warnings", "lines": ["七派都收到了风声，暗影司的手伸得太长了。", "八卦门的阵法被外人窥过阵眼，这件事不简单。", "你若要查暗影司的布局，先学会看谁在故意走错步。"]},
		{"after": "q_main_wulin_conclave", "lines": ["夜议成局，七派终于肯把暗处的棋子摆到桌上。", "我已布下奇门观测阵，暗影司总坛的方位不会太远。", "打总坛之前，先破他们的阵眼，否则进去容易出来难。"]},
		{"after": "q_main_shadow_citadel", "lines": ["影司总坛暂破，暗影司的阵法根基已经动摇。", "但阵眼不会只有一处，残部仍在暗处收拢棋子。", "你若要彻底了结，就别让他们有时间重新布阵。"]}
	],
	"花如玉": [
		{"after": "q_main_luoyang_ashes", "lines": ["苏家旧宅的火，烧的不只是房子，是十几条人命。", "花间派和苏家有些旧缘，你若要查，我可以给你指路。", "你若闻到甜香，先闭气——那是花间的暗号，也是暗影司的陷阱。"]},
		{"min_favor": 45, "lines": ["花间派的暗哨遍布七派，你说的每一句话，该听见的人都听见了。", "你身上有股不寻常的气味——不是花香，是旧卷的墨臭。你去过苏家老宅？", "肯查旧案的人不多，肯往深处查的更少。你算一个。"]},
		{"after": "q_main_after_shadow", "lines": ["总坛余烬未灭，暗影司残部还在暗处收拢旧线。", "苏家旧案的最后几页，需要的不是证据，是一个了断。", "花间派的易容术你若用得上，尽管来找我。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册落印，花间派终于可以把这段旧事翻过去了。", "苏梦瑶欠你的，也是花间派欠你的，日后自有回报。", "你身上的甜香味淡了，看来暗影司的影子离你远了些。"]},
		{"after": "q_main_remnant_clue", "lines": ["残部把半部账册携往西域，那本册子若落进沙匪手里，名单上的人就全完了。", "西域的路我熟，你若去，花间暗线可以替你接应。", "小心沙海里的毒物——不是每一种都有解药。"]},
		{"after": "q_main_last_page", "lines": ["账册追回来了就好……名单上的那些名字，终于可以不再提了。", "你要回青冥山？也好，旧案在你师父那里画上句号。", "花间派的暗线中有人认得青云老人的笔迹。"]}
	],
	"烈火": [
		{"min_favor": 40, "lines": ["红莲教的火不烧自己人——既然你扛得住，那就跟着。", "你身上的血性我看得见，比那些只会动嘴的正道强。", "暗处有人买刀，买家是你我都惹不起的主。退不退，你说了算。"]},
		{"after": "q_main_shadow_watchers", "lines": ["暗影司的眼线被你拔掉了一只，痛快！", "红莲教的弟兄等这一天等了太久，血债该有个了断。", "打总坛的时候叫上我，我要亲手烧了他们的门。"]},
		{"after": "q_main_shadow_citadel", "lines": ["影司总坛破了，暗影司的火终究没有红莲的旺！", "残部还在逃，我带弟兄们去清剿，你先歇着。", "旧案的事你看着办，但血债要用血来还。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册落印了？哼，纸上的了断不算了断。", "红莲教的人死在暗影司手里的，可不是一纸文书能还的。", "你做的选择我不评，但江湖的血，迟早要还的。"]}
	],
	"蛇王": [
		{"min_favor": 40, "lines": ["那迦派不讲情面，只讲实在。你替我们办过事，我便记你一账。", "长安城的水比你们江湖人以为的深得多，暗影司不过浮在水面的几条蛇。", "你若想知道什么叫真正的毒，来那迦派的毒殿走一趟。"]},
		{"after": "q_main_shadow_letters", "lines": ["密信到手了？暗影司的暗号我认得，那是那迦派旧术的变体。", "你追查暗影司的路子不错，但别忽略暗处还有眼睛。", "长安来的黑衣人换了三次靴底，走的不是官道，是水路。"]},
		{"after": "q_main_broken_token", "lines": ["断令归卷了，七派的证据总算齐了。", "暗影司的布局被人窥破，他们会狗急跳墙。", "你要打总坛？那迦派的毒殿里有些东西你用得上。"]},
		{"after": "q_main_shadow_citadel", "lines": ["影司总坛破了，暗处的棋子总算被掀了一半。", "残部在逃，其中几个身上的毒我会替你料理。", "旧案怎么收尾是你的事，但那迦派不会忘记谁帮过谁。"]}
	],
	"太极真人": [
		{"min_favor": 40, "lines": ["太极门讲的是以柔克刚，你浑身都是锋芒——但也未必是坏事。", "你这一身根骨若入了魔道，江湖就要多个祸害；若走了正道，便是七派之福。", "洛阳旧案的余烬未熄，你若要查，先问我几个问题——答对了，我再告诉你。"]},
		{"after": "q_main_wulin_conclave", "lines": ["夜议成局，七派总算同心了一回。", "推手之道在于借力打力，暗影司的攻势越急，破绽越大。", "你要打总坛，太极门派弟子策应，但主攻还是得靠你。"]},
		{"after": "q_main_shadow_citadel", "lines": ["影司总坛暂破，七派终于有了喘息之机。", "阴阳有消长，暗影司残部蛰伏，不代表事了。", "旧案的终册要落印，需要有人把最后的证据送上山。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册落印，太极门见证此事，已记入门规。", "你做的选择不论正邪，都是你自己的因果。", "江湖的路还长，年轻人，守住本心。"]}
	],
	"冰魄": [
		{"min_favor": 45, "lines": ["雪山派的规矩多，但你办事利落，我看得顺眼。", "你身上没有那些虚伪正道的热乎气，我喜欢冷的人。", "暗影司在雪岭也有分舵——你想查的话，我先借你一件御寒的宝物。"]},
		{"after": "q_main_sect_warnings", "lines": ["七派风声渐紧，雪山派也收到了暗影司的消息。", "雪岭的寒意已吹到山门，这不是寻常江湖风声。", "你若要查暗影司，先学会在冰面上分辨脚印的真假。"]},
		{"after": "q_main_shadow_citadel", "lines": ["影司总坛破了，暗处的寒意终于淡了些。", "雪山弟子参与了总坛之战，表现不错。", "旧案的终册要落印，雪山派不会缺席。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册落印，雪山派的冰面上终于可以清静一阵。", "你做的选择我不评说，但雪地不会说谎。", "心定则剑稳，年轻人，别让功名乱了你的剑路。"]}
	],
	"逍遥子": [
		{"min_favor": 50, "lines": ["逍遥宫远在天外，但我看人的眼光从没错过。", "你这一路走来，棋越下越大了——希望你别在中盘认输。", "暗影司的棋局不止总坛那一手，收尾之前，先想想谁还没落子。"]},
		{"after": "q_main_broken_token", "lines": ["断令归卷了？好，七派总算有了真正的证据。", "我站得远些反而看得清——暗影司的布局比你们想的深。", "夜议之前，你要想清楚谁该去、谁不该去。"]},
		{"after": "q_main_shadow_citadel", "lines": ["影司总坛破了，暗影司的棋局被掀了一半。", "旁观者清——残部不会散，他们会换一种方式蛰伏。", "旧案怎么收尾，你心里要有数。"]},
		{"after": "q_main_old_case_closure", "lines": ["旧案终册落印了，这一局总算有了了断。", "你选了哪条路收尾，我都知道——逍遥宫的消息从不是白来的。", "江湖的路还长，你若想歇歇，逍遥宫的棋阁随时为你开门。"]}
	],
	"平阿四": [
		{"min_favor": 30, "lines": ["客官你最近在镇上走动得勤，有些人我可不敢替你递话了。", "那封带血的信……我后来又收到过两封，地址都是洛阳。", "我这铺子虽是歇脚的地方，但耳朵比眼睛好使。你多来坐坐，话就多了。"]},
		{"after": "q_deliver_letter", "lines": ["那封信的事我后来想过了——收信的人若真不想露面，你逼也没用。", "洛阳方向的客商最近来得少了，但每次来都会问一句：镇上有没有新面孔。", "你自个儿小心，我这铺子虽小，但认得的脸我都记得住。"]}
	],
	"捕快": [
		{"min_favor": 30, "lines": ["镇上最近不太平，来的生面孔多了，报案的少了——这不是好兆头。", "你递过来的几件东西我都收着了，有用没用暂时不好说。", "衙门里的事我不能全告诉你，但有一句：洛阳的卷宗被人动过。"]},
		{"after": "q_flower_thief", "lines": ["采花大盗被拿下了，镇上消停了一阵——但你知道的，太平底下不干净。", "你若还愿意替衙门跑腿，我这里压着几封没处送的信。", "暗处有人递了话：别查洛阳的旧案。我就偏要查。"]}
	],
	"西域商人": [
		{"after": "q_west_treasure_1", "lines": ["这古地图是我从西域一个老喇嘛手里收来的，据说藏着沙海深处的秘密。", "碎片一共有三块，我只拿到一块——剩下的就得靠你自己去找了。", "沙漠里不太平，你要小心那些蝎子，还有比蝎子更危险的人。"]},
		{"after": "q_west_treasure_2", "lines": ["三块碎片都凑齐了？好得很！让我把它拼起来看看……", "看来秘境入口就在沙漠古道最深处，这把钥匙你拿着。", "守门的家伙不是善茬，你要是没把握就多准备些丹药。"]},
		{"after": "q_west_treasure_4", "lines": ["沙漠之心……我跑西域三十年，还是头一回亲眼见到这东西。", "你的造化不小，这趟我没白等。以后有什么西域的生意，我第一个找你。", "沙漠的风吹不散缘分，后会有期，少侠。"]}
	],
	"药童": [
		{"after": "q_yaowang_1", "lines": ["多谢你帮我采药，这些药材够师父用一阵子了。", "药王谷的规矩多，师父说外人进来要先试药——你可敢一试？", "你放心，我配的药死不了人，最多躺两天。"]},
		{"after": "q_yaowang_2", "lines": ["你居然扛住了八珍玉露的药性！师父说得没错，你体质异于常人。", "谷外来了些毒蛛，把药田祸害得不轻，你能帮帮我吗？", "药王谷的灵药若是被糟蹋了，可没第二处能采到。"]},
		{"after": "q_yaowang_4", "lines": ["这丹方是药王谷祖师爷传下来的，你既是有缘人，就交给你了。", "用它炼出的九转玉露丹能生死人肉白骨——但切记，药能救人也能杀人。", "师父说，真正的医者不是靠药方，是靠心。"]}
	],
	"神偷": [
		{"after": "q_thief_1", "lines": ["哈，那捕头又派人来追我了？告诉赵德，凭他的本事抓不住我。", "我偷的东西都是为富不仁的家伙，劫富济贫，有什么不对？", "你要是想抓我，先问问我这把轻功答不答应。"]},
		{"after": "q_thief_2", "lines": ["你倒是有点本事，居然追到了长安。不过那几件东西已经出手了。", "你要那几件破玩意儿？行啊，有本事自己找回来。", "我在旧宅等你——你要是真能打赢我，我随你处置。"]}
	],
	"卧底": [
		{"after": "q_mojiao_3", "lines": ["总算等到接头的人了……我在魔教潜伏了三年，这日子不是人过的。", "魔教的势力比你们想的要大得多，他们在朝廷里也有人。", "这是分舵的令牌，你拿着它小心行事，别让弟兄们白死了。"]},
		{"after": "q_mojiao_5", "lines": ["分舵被破的消息已经传到总坛了，护法震怒，正召集所有精锐。", "你要趁他还没完全部署好就打过去，这是唯一的机会。", "总坛的机关我都画了图，你拿着。这一战，不是他死就是我们亡。"]}
	]
}
const DAODE_REACTIVE_LINES := {
	"苏梦瑶": {3: "你一身正气，连花间派的人都说你是可托之人。", 2: "侠名远播，苏家的事多亏有你这样的侠义之人肯管。", -2: "你身上的戾气太重了，苏家要的不是以暴制暴。", -3: "你和暗影司的人有什么两样？苏家不敢沾你的边。"},
	"陈天行": {3: "你这身正气，连暗影司都怕你三分——好事。", 2: "侠义之名传得快，说书人正好拿你当主角。", -2: "你身上的刀光太盛，我若不说书，怕是要替你讲几句遮掩的话。", -3: "你做的那些事，暗处的影子都比从前淡了——因为你就是新的影子。"},
	"赵无极": {3: "你一身正气，武林盟若得你助力，是江湖之福。", 2: "侠名在外，武林盟的门对你随时是开的。", -2: "你的手段太狠了，武林盟不能明面上与你为伍。", -3: "你已是江湖公敌，武林盟若不拿你，便是失职。"},
	"玄机子": {3: "正气凛然之人，八卦门的阵法也会为你开一条正路。", 2: "侠义心肠，奇门之道最喜有德者得之。", -2: "你身上的煞气太重，我的阵法容不下你这股戾气。", -3: "你已入魔道，八卦门弟子见你当以阵困之。"},
	"花如玉": {3: "你一身正气，花间派愿意把旧案托付给你。", 2: "侠名远播，花间派的姐妹们都信你。", -2: "你身上的戾气太重，花间派不敢与你走得太近。", -3: "你和暗影司一样狠，花间派不会引狼入室。"},
	"烈火": {3: "你一身正气？哼，正道的火烧不死人，红莲的火才烧得干净。", 2: "侠义之人，你的火不够旺，烧不穿暗影司的壳。", -2: "你身上的血腥味我闻到了——好，这才是该有的味道。", -3: "你比红莲教还狠，我服你，来，我们一起烧！"},
	"蛇王": {3: "正气凛然？那迦派不与正道中人为伍，你走吧。", 2: "侠义之名，在那迦派听来不过是另一种伪装。", -2: "你身上的阴气不轻，那迦派倒可以与你谈谈。", -3: "你比我还会用毒——不是药毒，是心毒，那迦派欢迎你。"},
	"太极真人": {3: "你一身正气，太极门上下都看在眼里，愿与你论道。", 2: "侠名远播，年轻人，太极门愿与你结交。", -2: "你身上的戾气太重，太极门不能与你为伍。", -3: "你已入了魔道，太极门弟子见你当拔剑。"},
	"冰魄": {3: "你一身正气，雪山派的冰面上永远留你一席之地。", 2: "侠义之名，雪山派愿意认你这个朋友。", -2: "你的心不够静，雪山派不愿收一身戾气之人。", -3: "你身上的煞气比暴风雪还重，雪山派不欢迎你。"},
	"逍遥子": {3: "正气凛然，难得，逍遥宫的棋阁随时为你开门。", 2: "侠名在外，逍遥宫愿意为你留一盏茶。", -2: "你身上的戾气不轻，逍遥宫的棋局容不下你这步棋。", -3: "你已是江湖的乱局，逍遥宫不愿与你对弈。"},
	"西域商人": {3: "正气凛然之人，西域商路也会为你敞开大门。", 2: "侠义之名传遍西域，商队的伙计们都愿意给你折扣。", -2: "你身上的煞气太重，西域名商不敢与你交易。", -3: "你已成了沙匪一般的人物，西域商路不会欢迎你。"},
	"药童": {3: "你一身正气，药王谷的灵药都愿意与你亲近。", 2: "侠名远播，药童说你是好人的时候眼睛是亮的。", -2: "你身上的戾气太重，药田的花都蔫了……", -3: "你这样的人，药王谷的丹炉容不下你的邪气。"},
	"神偷": {3: "你正气凛然？哼，正道上的人最无趣了。", 2: "侠义之人，你我不过路数不同罢了。", -2: "你够狠，道上的人会给你几分面子。", -3: "你比我还狠，这江湖真是后浪推前浪。"},
	"卧底": {3: "你一身正气，我在魔教潜伏多年等的就是你这样的人。", 2: "侠义之名，让我觉得这三年的卧底没有白费。", -2: "你身上的杀气太重，我分不清你是敌是友。", -3: "你和魔教中人有什么两样？我白等了三年。"}
}
const STORY_CHOICE_ACKNOWLEDGMENTS := {
	"story_conclave_public": {"苏梦瑶": "断令公议的事，七派欠你一个人情，我也算。", "太极真人": "公开断令是正道之举，太极门记你一功。"},
	"story_conclave_secret": {"苏梦瑶": "你沿旧账暗查暗影司线人，这条路虽慢但稳，我信你。", "陈天行": "暗查旧账的事我参与了，说书人嘴里也留了一半没讲。"},
	"story_conclave_betray": {"赵无极": "你把断令卖给了暗影司？武林盟的卷宗里已经写了你的名字。", "陈天行": "你倒戈投敌的事我知道了——说书人不讲你的故事，但暗处的人都在讲。"},
	"story_epilogue_mercy": {"苏梦瑶": "你愿意给被胁迫的人留一条回头路，苏家的事总算有了一个仁义的收束。", "太极真人": "清算有度，是正道该有的模样，太极门愿为你作证。"},
	"story_epilogue_reckoning": {"陈天行": "追剿残影的事干得漂亮，暗影司再想蛰伏就没那么容易了。", "赵无极": "你趁势追剿残部，武林盟替你记一功——但旧怨翻到明面，你也要收拾得住。"},
	"story_epilogue_massacre": {"赵无极": "你下令赶尽杀绝的事，武林盟不会替你背，江湖人也都在看。", "陈天行": "连知情百姓也不放过……说书人不讲这种故事，但暗处的人都在讲你。"},
	"story_remnant_pursue": {"苏梦瑶": "你追入西域亲自截账册，这份心意我记下了。", "陈天行": "沙漠里的风够烈，你这一趟走得值——残部的线全断了。"},
	"story_remnant_settle": {"苏梦瑶": "以盟压残，不亲手涉险——稳妥的选择，但残部躲在暗处，账册未必全了。", "太极真人": "通缉令已发，残部跑不远。武林盟的剑虽然钝，但能压得住人。"}
}

func get_available_story_choices(npc_name: String = "") -> Array:
	var choices: Array = []
	for entry in STORY_CHOICE_DEFINITIONS:
		var choice: Dictionary = entry
		if not _story_choice_matches_npc(choice, npc_name):
			continue
		if not _story_choice_available(choice):
			continue
		choices.append(choice.duplicate(true))
	return choices


func choose_story_branch(choice_id: String) -> bool:
	var choice := _story_choice_by_id(choice_id)
	if choice.is_empty() or not _story_choice_available(choice):
		return false
	var group := str(choice.get("group", ""))
	var group_flag := _story_choice_group_flag(group)
	if not group.is_empty():
		_state.game_flags[group_flag] = str(choice.get("id", ""))
	var flag := str(choice.get("flag", ""))
	if not flag.is_empty():
		_state.game_flags[flag] = true
	var daode_delta := int(choice.get("daode", 0))
	if daode_delta != 0:
		change_daode(daode_delta)
	var money_delta := int(choice.get("money", 0))
	if money_delta != 0:
		_state.add_money(money_delta)
	var items: Dictionary = choice.get("items", {})
	for item_id in items.keys():
		_state.add_item(str(item_id), int(items[item_id]))
	_state._apply_story_choice_memory(choice)
	if bool(choice.get("joined_court", false)):
		_state.game_flags["joined_court"] = true
	_state.append_world_event("story_choice", str(choice.get("event_title", choice.get("title", "剧情抉择"))), str(choice.get("event_description", choice.get("description", ""))), str(choice.get("region_id", _state.current_region_id)), 4)
	EventBus.player_changed.emit(_state.player)
	EventBus.quests_changed.emit()
	EventBus.emit_toast("剧情抉择：%s" % str(choice.get("title", choice_id)))
	# 抉择之后必须有人接续：或立刻结算结局，或开启对应的尾声任务。
	apply_choice_followup(choice_id)
	return true


## 抉择结算：把「选择」变成「下一步」
## 旧版的死结：剧情抉择只写 flag，没有任何代码去接尾声任务，
## 于是 q_main_epilogue_mercy / q_main_epilogue_reckoning 永远停在未接取，结局判不出来。
func apply_choice_followup(choice_id: String) -> void:
	var choice := _story_choice_by_id(choice_id)
	if choice.is_empty():
		choice = {}
	# 处理 sets_flags（choices_available 示意图分支时设置额外旗标，用于触发章节完成等）
	var sets_flags: Array = choice.get("sets_flags", [])
	for sf in sets_flags:
		_state.game_flags[str(sf)] = true

	if bool(choice.get("immediate_ending", false)):
		trigger_finale_ending()
		return
	var quest_id := str(choice.get("start_quest", ""))
	if quest_id.is_empty():
		if bool(_state.game_flags.get("story_epilogue_mercy", false)):
			quest_id = "q_main_epilogue_mercy"
		elif bool(_state.game_flags.get("story_epilogue_reckoning", false)):
			quest_id = "q_main_epilogue_reckoning"
		elif bool(_state.game_flags.get("story_epilogue_massacre", false)) or bool(_state.game_flags.get("story_court_oath", false)) or bool(_state.game_flags.get("story_epilogue_walkaway", false)):
			trigger_finale_ending()
			return
	if quest_id.is_empty():
		return
	if _state.completed_quests.has(quest_id) or _state.active_quests.has(quest_id):
		return
	if bool(_state.can_accept_quest(quest_id)):
		_state.accept_quest(quest_id)
	else:
		_state._start_quest_silently(quest_id)
		EventBus.emit_toast("尾声：【%s】已记入任务日志" % str(GameData.get_quest(quest_id).get("title", quest_id)))
	EventBus.quests_changed.emit()


## 终局结算：不依赖 is_main_story_completed()，
## 因为「投效朝廷 / 赶尽杀绝」这两条路是当场给出结局，而不是再跑一个尾声任务。
func trigger_finale_ending() -> void:
	if bool(_state.game_flags.get("ending_triggered", false)):
		return
	_state.game_flags["ending_triggered"] = true
	var ending := get_ending()
	_state.save_ng_plus_snapshot()
	_state.set_mode(GameState.Mode.ENDING)
	EventBus.emit_toast("结局：%s" % str(ending.get("title", "")))
	EventBus.ending_triggered.emit(ending)


## 终局是否还有事可做（给 HUD / 对话框做可发现性提示）
func get_finale_attention_line() -> String:
	if bool(_state.game_flags.get("ending_triggered", false)):
		return ""
	if not bool(_state.game_flags.get("story_finale_open", false)):
		return ""
	# 旧版这里是 bool(flag) or str(flag)...——story_choice_epilogue_path 存的是字符串，
	# bool("mercy") 在 GDScript 4 里会抛「Nonexistent 'bool' constructor」，每次都刷一条 SCRIPT ERROR。
	if not str(_state.game_flags.get("story_choice_epilogue_path", "")).is_empty():
		return "尾声进行中：去寻苏梦瑶或陈天行交代最后一程"
	return "旧案已封 —— 去洛阳寻苏梦瑶或陈天行落最后一子"


func get_story_choice_status_lines() -> Array[String]:
	var lines: Array[String] = []
	for entry in STORY_CHOICE_DEFINITIONS:
		var choice: Dictionary = entry
		var flag := str(choice.get("flag", ""))
		if not flag.is_empty() and bool(_state.game_flags.get(flag, false)):
			lines.append("%s：%s" % [str(choice.get("title", flag)), str(choice.get("description", ""))])
	return lines


func _story_choice_by_id(choice_id: String) -> Dictionary:
	for entry in STORY_CHOICE_DEFINITIONS:
		var choice: Dictionary = entry
		if str(choice.get("id", "")) == choice_id:
			return choice.duplicate(true)
	return {}


func _story_choice_matches_npc(choice: Dictionary, npc_name: String) -> bool:
	if npc_name.is_empty():
		return true
	var npcs: Array = choice.get("npcs", [])
	return npcs.has(npc_name)


func _story_choice_available(choice: Dictionary) -> bool:
	var group := str(choice.get("group", ""))
	if not group.is_empty() and not str(_state.game_flags.get(_story_choice_group_flag(group), "")).is_empty():
		return false
	var flag := str(choice.get("flag", ""))
	if not flag.is_empty() and bool(_state.game_flags.get(flag, false)):
		return false
	var required_completed: Array = choice.get("requires_completed", [])
	for quest_id in required_completed:
		if not _state.completed_quests.has(str(quest_id)):
			return false
	var blocked_completed: Array = choice.get("blocks_completed", [])
	for quest_id in blocked_completed:
		if _state.completed_quests.has(str(quest_id)):
			return false
	return true


func _story_choice_group_flag(group: String) -> String:
	return "story_choice_%s" % group


func _current_story_stage() -> String:
	if _state.completed_quests.has("q_main_last_page"):
		return "青冥归处"
	if _state.completed_quests.has("q_main_remnant_hunt"):
		return "残部余痕"
	if _state.completed_quests.has("q_main_epilogue_mercy"):
		return "江湖留灯"
	if _state.completed_quests.has("q_main_epilogue_reckoning"):
		return "残影清剿"
	if bool(_state.game_flags.get("story_epilogue_mercy", false)):
		return "江湖留灯"
	if bool(_state.game_flags.get("story_epilogue_reckoning", false)):
		return "残影清剿"
	if _state.completed_quests.has("q_main_old_case_closure"):
		return "旧案终册"
	if _state.completed_quests.has("q_main_after_shadow"):
		return "总坛余烬"
	if _state.completed_quests.has("q_main_shadow_citadel"):
		return "影司总坛余波"
	if _state.completed_quests.has("q_main_blood_moon"):
		return "影司总坛"
	if _state.completed_quests.has("q_main_hidden_master"):
		return "血月残印"
	if _state.completed_quests.has("q_main_wulin_conclave"):
		return "暗影司幕后主使"
	if _state.completed_quests.has("q_main_broken_token"):
		return "七派夜议"
	if _state.completed_quests.has("q_main_shadow_watchers"):
		return "断令和暗影眼线"
	if _state.completed_quests.has("q_main_shadow_letters"):
		return "七派暗号"
	if _state.completed_quests.has("q_main_faction_oath"):
		return "初入江湖·门庭初定"
	if _state.completed_quests.has("q_main_choose_path"):
		return "初入江湖·择路"
	if _state.completed_quests.has("q_hero_trial"):
		return "洛阳旧案"
	if not _state.active_quest.is_empty() and _state.active_quest != "初入平安镇":
		return _state.active_quest
	return "平安镇新来的少侠"


func change_daode(delta: int) -> void:
	if delta == 0:
		return
	var current := int(_state.player.get("daode", 0))
	var next := clampi(current + delta, DAODE_MIN, DAODE_MAX)
	if next == current:
		return
	_state.player["daode"] = next
	EventBus.player_changed.emit(_state.player)


func get_daode_tier() -> int:
	var daode := int(_state.player.get("daode", 0))
	if daode >= 80: return 3
	if daode >= 50: return 2
	if daode >= 20: return 1
	if daode >= -20: return 0
	if daode >= -50: return -1
	if daode >= -80: return -2
	return -3


func get_daode_tier_label() -> String:
	return str(DAODE_TIER_LABELS.get(get_daode_tier(), "中立"))


func get_contextual_dialogue_lines(npc_name: String) -> Array:
	if not CONTEXTUAL_DIALOGUES.has(npc_name):
		return []
	var phases: Array = CONTEXTUAL_DIALOGUES[npc_name]
	var favor: int = int(_state.get_npc_favor(npc_name))
	for i in range(phases.size() - 1, -1, -1):
		var phase: Dictionary = phases[i]
		var after_quest := str(phase.get("after", ""))
		var min_favor := int(phase.get("min_favor", -999))
		var max_favor := int(phase.get("max_favor", 999))
		if not after_quest.is_empty() and not _state.completed_quests.has(after_quest):
			continue
		if min_favor > -999 and favor < min_favor:
			continue
		if max_favor < 999 and favor > max_favor:
			continue
		# 无任何门槛条件的阶段也跳过（纯占位不输出）
		if after_quest.is_empty() and min_favor == -999:
			continue
		return phase.get("lines", [])
	return []


func get_daode_reactive_line(npc_data: Dictionary) -> String:
	var npc_name := str(npc_data.get("name", ""))
	if not DAODE_REACTIVE_LINES.has(npc_name):
		return ""
	var tier := get_daode_tier()
	if absi(tier) < 2:
		return ""
	var lines: Dictionary = DAODE_REACTIVE_LINES[npc_name]
	if lines.has(tier):
		return str(lines[tier])
	return ""


func get_story_choice_acknowledgment(npc_name: String) -> String:
	for flag in STORY_CHOICE_ACKNOWLEDGMENTS:
		if not bool(_state.game_flags.get(flag, false)):
			continue
		var acks: Dictionary = STORY_CHOICE_ACKNOWLEDGMENTS[flag]
		if acks.has(npc_name):
			return str(acks[npc_name])
	return ""


func is_main_story_completed() -> bool:
	for quest_id in GameState.EPILOGUE_QUEST_IDS:
		if _state.completed_quests.has(quest_id):
			return true
	return false


func get_ending() -> Dictionary:
	var ending: Dictionary = _resolve_ending().duplicate(true)
	var recap := build_ending_recap()
	ending["recap"] = "\n\n".join(recap)
	ending["recap_lines"] = recap
	return ending


## 结局回溯：只用真实存在的旗标/数据，把玩家做过的关键选择写回结局正文。
## 不编造不存在的旗标——这里出现的每个 key 都能在 STORY_CHOICE_DEFINITIONS 或主线任务完成记录里找到来源。
func build_ending_recap() -> Array[String]:
	var parts: Array[String] = []
	# 显式标类型：_state 是无类型引用，:= 从 Variant 推断会直接编译失败
	var flags: Dictionary = _state.game_flags

	if bool(flags.get("story_conclave_public", false)):
		parts.append("【武林夜议】你把断令摊在七派面前，宁可得罪暗处的人，也要让证据见光。")
	elif bool(flags.get("story_conclave_secret", false)):
		parts.append("【武林夜议】你把断令压进袖中，独自沿苏家的旧账往深处走。")
	elif bool(flags.get("story_conclave_betray", false)):
		parts.append("【武林夜议】你把断令卖给了暗影司——那一夜之后，七派再没人肯与你同桌喝酒。")

	if bool(flags.get("story_epilogue_mercy", false)):
		parts.append("【旧案清算】你封存旧卷，只清首恶与铁证，给被胁迫的人留了回头路。")
	elif bool(flags.get("story_epilogue_reckoning", false)):
		parts.append("【旧案清算】你选择追剿残影，把暗处的钉子一颗一颗拔干净，哪怕翻出旧怨。")
	elif bool(flags.get("story_epilogue_massacre", false)):
		parts.append("【旧案清算】你连根拔起，血洗了暗影司的旧堂；案卷清了，人心也凉了。")

	if bool(flags.get("story_court_oath", false)) or bool(flags.get("joined_court", false)):
		parts.append("【终局投名】你在六扇门递了投名状，从此江湖事按庙堂的规矩办。")

	if bool(flags.get("story_epilogue_walkaway", false)):
		parts.append("【终局言志】事了拂衣去——盟主位、教主座、六扇门，你一个都没要。")

	if bool(flags.get("story_remnant_pursue", false)):
		parts.append("【残部余痕】你亲自追入西域古道，在残部重建暗影司之前截断了那条线。")
	elif bool(flags.get("story_remnant_settle", false)):
		parts.append("【残部余痕】你借武林盟之力围堵残部，让七派的通缉令替你走完了西域那条路。")

	if bool(flags.get("story_qingming_returned", false)):
		parts.append("【青冥归处】你带着完整的玉佩回到青冥山，师父青云老人终于说出了二十年的往事——铁剑还山，恩怨了了。")

	if bool(flags.get("story_finale_open", false)):
		parts.append("【天山之后】你没有把最后一道门封上，留了一个口子给后来人。")

	if bool(flags.get("story_event_c3_heart_of_desert", false)):
		parts.append("【沙海石室】你读完了废墟石壁上那段话，沙漠从此在你心里留了一块地方。")
	if bool(flags.get("story_event_c1_blood_moon", false)):
		parts.append("【血月之夜】你在洛阳的雨里见过血月的影子，从此再没把「巧合」二字当真。")

	var quests_done: int = _state.completed_quests.size()
	if quests_done >= 75:
		parts.append("【江湖行迹】你走遍南北，办完了 %d 桩事——这条路上的石头，几乎都被你的脚印压热过。" % quests_done)
	elif quests_done >= 45:
		parts.append("【江湖行迹】你一共办完了 %d 桩事，算不上事事周到，但求问心无愧。" % quests_done)
	elif quests_done >= 20:
		parts.append("【江湖行迹】你只办完了 %d 桩事，许多人的名字你听过，却没来得及上门。" % quests_done)

	var daode := int(_state.player.get("daode", 0))
	parts.append("【名望】你最终的名望被江湖称作「%s」（%+d）。" % [get_daode_tier_label(), daode])

	var faction_id := str(_state.player.get("faction", "none"))
	if not faction_id.is_empty() and faction_id != "none":
		parts.append("【门庭】江湖同道记得你是%s门下的人。" % GameData.get_faction_name(faction_id))

	var companion := _find_best_companion()
	if not companion.is_empty():
		parts.append("【挚交】一路同行最久的是%s——你在后日谈里，仍愿与他（她）再喝一杯茶。" % str(companion.get("label", "")))

	if int(_state.game_flags.get("ng_plus_count", 0)) > 0:
		parts.append("【周目】这不是你第一次走这条路——带着前尘的第 %d 个周目在此告一段落。" % int(_state.game_flags.get("ng_plus_count", 0)))

	return parts


## 回顾整局的最亲密同伴：从 npc_memory 里挑好感最高的名字。
func _find_best_companion() -> Dictionary:
	var best_name := ""
	var best_favor := 0
	for npc_name in _state.npc_memory:
		var mem: Dictionary = _state.npc_memory[npc_name]
		var favor := int(mem.get("favor", 0))
		if favor > best_favor:
			best_favor = favor
			best_name = str(npc_name)
	if best_name.is_empty() or best_favor < 30:
		return {}
	return {
		"name": best_name,
		"favor": best_favor,
		"label": "%s（%s）" % [best_name, _state.get_npc_relation_label(best_name)]
	}


## 结局总结：供 NG+ 继承界面与调试使用；不改动现有呼叫方的返回值。
func build_ending_summary() -> Dictionary:
	var ending := get_ending()
	var companion := _find_best_companion()
	return {
		"ending_id": str(ending.get("id", "")),
		"ending_title": str(ending.get("title", "")),
		"ending_epitaph": str(ending.get("epitaph", "")),
		"daode": int(_state.player.get("daode", 0)),
		"daode_tier": get_daode_tier_label(),
		"faction": str(_state.player.get("faction", "none")),
		"faction_name": GameData.get_faction_name(str(_state.player.get("faction", "none"))),
		"best_companion": companion,
		"major_choices": get_story_choice_status_lines(),
		"completed_quests": _state.completed_quests.size(),
		"ng_plus_count": int(_state.game_flags.get("ng_plus_count", 0)),
		"recap_lines": ending.get("recap_lines", []),
		"recap": str(ending.get("recap", ""))
	}


func _resolve_ending() -> Dictionary:
	var daode := int(_state.player.get("daode", 0))
	var money := int(_state.player.get("money", 0))
	# 判定顺序即「优先级」：只有真正与众不同的路线才该压过道德结局。
	if bool(_state.game_flags.get("joined_court", false)):
		return ENDING_DEFINITIONS[5]
	# 玩家在终局明说「事了拂衣去」，就不再让道德数字替他决定（中立结局的可达路径）
	if bool(_state.game_flags.get("story_epilogue_walkaway", false)):
		return ENDING_DEFINITIONS[2]
	if _all_skills_mastered():
		return ENDING_DEFINITIONS[7]
	# 商贾结局排在道德之前，但门槛按「把支线生意做满」定（主线只有 7100~8700 两，支线全清约 14800 两），
	# 避免旧版 10000 门槛被主线单线收入击穿、把所有人的结局都吃成商贾。
	if money >= MERCHANT_ENDING_MONEY: return ENDING_DEFINITIONS[6]
	if daode >= 80: return ENDING_DEFINITIONS[0]
	if daode >= 50: return ENDING_DEFINITIONS[1]
	if daode <= -80: return ENDING_DEFINITIONS[4]
	if daode <= -50: return ENDING_DEFINITIONS[3]
	return ENDING_DEFINITIONS[2]


func _all_skills_mastered() -> bool:
	if _state.learned_skills.is_empty():
		return false
	var learned_count := 0
	var mastered_count := 0
	for skill_id in _state.learned_skills.keys():
		var level := int(_state.learned_skills[skill_id])
		if level <= 0:
			continue
		learned_count += 1
		# 旧版这里调用了 GameData.get_skill_max_level()——该函数全仓库不存在，
		# 一旦走到 get_ending() 就会抛 Invalid call，结局永远出不来。
		# 改为本地阈值：任一武学练到 SKILL_MASTER_LEVEL 级即算「臻于化境」。
		if level >= SKILL_MASTER_LEVEL:
			mastered_count += 1
	if learned_count == 0:
		return false
	return mastered_count >= learned_count and learned_count >= 4


func trigger_ending() -> void:
	if not is_main_story_completed():
		return
	if bool(_state.game_flags.get("ending_triggered", false)):
		return
	_state.game_flags["ending_triggered"] = true
	var ending := get_ending()
	_state.save_ng_plus_snapshot()
	_state.set_mode(GameState.Mode.ENDING)
	EventBus.emit_toast("结局：%s" % str(ending.get("title", "")))
	EventBus.ending_triggered.emit(ending)


func get_faction_alignment(faction_id: String) -> String:
	return str(GameData.FACTION_ALIGNMENT.get(faction_id, "neutral"))


func get_npc_attitude(npc_data: Dictionary) -> String:
	var npc_align := get_faction_alignment(str(npc_data.get("faction", "none")))
	var tier := get_daode_tier()
	var idx := clampi(3 - tier, 0, 6)
	var row: Array = NPC_ATTITUDE_TABLE.get(npc_align, NPC_ATTITUDE_TABLE["neutral"])
	return str(row[idx])


func join_faction(faction_id: String) -> bool:
	if faction_id == "none":
		return false
	if str(_state.player.get("faction", "none")) != "none" and str(_state.player.get("faction", "none")) != faction_id:
		EventBus.emit_toast("你已有门派")
		return false
	_state.player["faction"] = faction_id
	_state.game_flags["has_faction"] = true
	if faction_id == "court":
		_state.game_flags["joined_court"] = true
	var skills := GameData.get_faction_skills(faction_id)
	if not skills.is_empty():
		_state.learn_skill(str(skills[0]), 1)
	EventBus.player_changed.emit(_state.player)
	EventBus.emit_toast("拜入%s" % GameData.get_faction_name(faction_id))
	return true
