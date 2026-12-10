extends Node
## 开发期截图巡览工具（仅当环境变量 YCTS_SHOTS 存在时启用，不参与正常游戏）
##
## 用法：
##   YCTS_SHOTS=/tmp/my_shots ./Godot ... --path godot_project --resolution 1280x720
##   YCTS_STEPS="newgame,explore,panel:inventory,shot:inv,close,combat,shot:battle"
##
## 步骤指令：
##   menu                截图主菜单
##   charcreate          打开角色创建面板
##   newgame             直接开始新游戏（跳过菜单）
##   explore             关闭全部面板，回到探索
##   narrative           打开开场叙事
##   panel:<name>        打开指定面板（inventory/quest/cultivation/world_map/sect/
##                       achievement/pet/forge/shop/dialogue/combat）
##   close               关闭全部面板
##   combat              以测试敌人开战
##   attack              普通攻击一次
##   wait:<秒>           等待
##   shot:<名字>         保存一张截图到 YCTS_SHOTS/<名字>.png
##   dump:<name>         打印面板布局信息
##   quit                退出
##
## 未指定 YCTS_STEPS 时执行默认巡览（主菜单→建号→叙事→探索→各面板→战斗）。

const DEFAULT_STEPS := "menu,charcreate,newgame,explore,panel:inventory,panel:quest,panel:cultivation,panel:world_map,panel:sect,panel:achievement,panel:pet,panel:forge,close,combat,attack"

var out_dir: String = ""
var _shot_index: int = 0

func _ready() -> void:
	# Bug 巡览：YCTS_BUG_TOUR=1 时交给 bug_tour.gd 接管，不跑截图巡览
	if OS.get_environment("YCTS_BUG_TOUR") == "1":
		var bug_tour_script: Script = load("res://tools/bug_tour.gd")
		if bug_tour_script != null:
			add_child(bug_tour_script.new())
		return
	out_dir = OS.get_environment("YCTS_SHOTS")
	if out_dir.is_empty():
		queue_free()
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	call_deferred("_run")

func _find_title_panel(node: Node) -> Node:
	if node == null:
		return null
	if node.get_class() == "Control" and node.get_script() != null:
		var script_path := str(node.get_script().resource_path)
		if script_path.ends_with("region_title_panel.gd"):
			return node
	for child in node.get_children():
		var found := _find_title_panel(child)
		if found != null:
			return found
	return null

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var path := "%s/%s.png" % [out_dir, name]
		img.save_png(path)
		print("[SHOT] ", path, " ", img.get_width(), "x", img.get_height())

## 截图巡览用：造一个自带货品的掌柜，方便检查商店面板布局
func _demo_shop_npc() -> Dictionary:
	return {
		"name": "掌柜",
		"shop_name": "杂货铺",
		"shop_id": "general",
		"shop_type": "general",
		"region_id": GameState.current_region_id,
		"sell_items": ["item_baozi", "item_wine", "item_yao", "item_dan", "item_sword", "item_blade", "item_cloth"]
	}

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func _main() -> Node:
	return get_tree().current_scene

func _run() -> void:
	await _wait(1.6)
	var steps_text := OS.get_environment("YCTS_STEPS")
	if steps_text.is_empty():
		steps_text = DEFAULT_STEPS
	var steps := steps_text.split(",", false)
	for raw_step in steps:
		var step := raw_step.strip_edges()
		if step.is_empty():
			continue
		await _exec(step)
	print("[SHOT] done")
	await _wait(0.4)
	get_tree().quit()

func _exec(step: String) -> void:
	var main: Node = _main()
	if main == null:
		return
	if step == "menu":
		PanelManager.close_all()
		await _wait(0.8)
		await _shot("menu")
	elif step == "charcreate":
		PanelManager.close_all()
		await _wait(0.3)
		PanelManager.open_panel("character_creation")
		await _wait(1.0)
		await _shot("char_create")
	elif step == "newgame":
		PanelManager.close_all()
		await _wait(0.3)
		main.call("_start_new_game", {"name": "测试少侠", "origin": "游侠", "talent": "剑心"})
		await _wait(1.4)
	elif step == "narrative":
		PanelManager.open_panel("narrative", {"player_name": "测试少侠"})
		await _wait(1.2)
		await _shot("narrative")
	elif step == "explore":
		PanelManager.close_all()
		await _wait(1.2)
		await _shot("explore")
	elif step.begins_with("travel:"):
		# 直接跳到某个区域并截图：用来抽查那 70 多个区域各自长什么样
		var region_id := step.substr(7)
		var interaction: Node = SystemManager.get_system("interaction")
		if interaction != null and interaction.has_method("fast_travel_to_region"):
			interaction.call("fast_travel_to_region", region_id, main.active_map)
			await _wait(2.0)
			await _shot("travel_" + region_id)
		else:
			print("[SHOT] travel unavailable")
	elif step.begins_with("key:"):
		# 注入一次按键动作（走真实输入路径，用于验证热键/模态冲突）
		var action_name := step.substr(4).strip_edges()
		if InputMap.has_action(action_name):
			var ev := InputEventAction.new()
			ev.action = action_name
			ev.pressed = true
			Input.parse_input_event(ev)
			await _wait(0.2)
			var ev_up := InputEventAction.new()
			ev_up.action = action_name
			ev_up.pressed = false
			Input.parse_input_event(ev_up)
			await _wait(0.5)
			print("[SHOT] key ", action_name, " mode=", GameState.mode)
		else:
			print("[SHOT] key action not found: ", action_name)
	elif step.begins_with("unlock:"):
		# 只为抽查/复现：把某个区域标记为已发现 + 探索度拉满，让快速旅行可用
		var unlock_id := step.substr(7).strip_edges()
		var unlock_region: Dictionary = GameData.get_region(unlock_id)
		if not unlock_region.is_empty():
			var ust: Dictionary = GameState._ensure_region_state(unlock_id)
			ust["discovered"] = true
			ust["exploration"] = 100
			GameState.player["level"] = maxi(int(GameState.player.get("level", 1)), 10)
			GameState.player["money"] = maxi(int(GameState.player.get("money", 0)), 9999)
			print("[SHOT] unlock ", unlock_id, " discovered=true exploration=100")
		else:
			print("[SHOT] unlock region not found: ", unlock_id)
	elif step == "enter":
		# 等价于在世界地图上按 E 进入当前光标所在区域
		var enter_interaction: Node = SystemManager.get_system("interaction")
		if enter_interaction != null and enter_interaction.has_method("handle_enter_area"):
			enter_interaction.call("handle_enter_area", main.active_map)
			await _wait(1.5)
			await _shot("after_enter")
		else:
			print("[SHOT] enter unavailable")
	elif step.begins_with("panel:"):
		var pname := step.substr(6)
		if PanelManager.has_panel(pname):
			var payload := {}
			if pname == "shop":
				payload = {"npc": _demo_shop_npc()}
			PanelManager.open_panel(pname, payload)
			await _wait(1.0)
			await _shot(pname)
		else:
			print("[SHOT] missing panel ", pname)
	elif step == "close":
		PanelManager.close_all()
		await _wait(0.6)
	elif step == "combat":
		main.call("_start_combat_from_data", {
			"name": "山贼", "level": 2, "hp": 60, "max_hp": 60,
			"attack": 8, "defense": 3, "exp_reward": 20, "money_reward": 15,
			"style": "aggressive"
		})
		await _wait(1.6)
		await _shot("combat")
	elif step == "attack":
		var cs: Node = SystemManager.get_system("combat")
		if cs != null and cs.has_method("player_attack"):
			cs.call("player_attack", "normal")
			await _wait(1.4)
			await _shot("combat_attack")
	elif step.begins_with("wait:"):
		await _wait(float(step.substr(5)))
	elif step.begins_with("shot:"):
		await _shot(step.substr(5))
	elif step.begins_with("title"):
		# 自测：强制触发区域标题浮现（正常由 hud 在切换区域时调用）
		var title_node: Node = _find_title_panel(_main())
		print("[TITLE] found=", title_node, " size=", (title_node.size if title_node != null else Vector2.ZERO))
		# explore 步骤会把 hud 整个关掉，标题面板挂在 hud 下，测试时先把父链重新显示出来
		var walk: Node = title_node
		while walk != null:
			if walk is CanvasItem:
				(walk as CanvasItem).visible = true
				(walk as CanvasItem).modulate = Color(1, 1, 1, 1)
				(walk as CanvasItem).self_modulate = Color(1, 1, 1, 1)
			elif walk is CanvasLayer:
				(walk as CanvasLayer).visible = true
			walk = walk.get_parent()
		if title_node != null:
			var chain_off := true
			var chain_node: Node = title_node if not chain_off else null
			while chain_node != null:
				var line := "[CHAIN] %s %s" % [chain_node.name, chain_node.get_class()]
				if chain_node is CanvasLayer:
					line += " cl_visible=" + str((chain_node as CanvasLayer).visible) + " layer=" + str((chain_node as CanvasLayer).layer)
				elif chain_node is Control:
					var c := chain_node as Control
					line += " vis=" + str(c.visible) + " a=" + str(c.modulate.a) + " sz=" + str(c.size) + " gpos=" + str(c.global_position) + " clip=" + str(c.clip_contents)
				print(line)
				chain_node = chain_node.get_parent()
			title_node.call("show_title", "平安镇", "城镇  ·  安宁")
			await _wait(0.7)
			for cn in ([] if chain_off else title_node.get_children()):
				var c2 := cn as Control
				var l2 := cn as Label
				print("[KID] ", cn.name, " ", cn.get_class(), " vis=", (str(c2.visible) if c2 != null else "?"), " a=", (str(c2.modulate.a) if c2 != null else "?"), " sz=", (str(c2.size) if c2 != null else "?"), " txt=", (l2.text if l2 != null else "-"), " fnt=", (str(l2.get_theme_font("font")) if l2 != null else "-"))
			await _shot("title_in")
			await _wait(1.4)
			await _shot("title_hold")
	elif step == "ending":
		# 触发结局并在真实 UI 上截图（「有结束」这条验收需要实机证据）
		print("[ENDING] before mode=", GameState.mode)
		GameState.trigger_ending()
		await _wait(2.0)
		print("[ENDING] after mode=", GameState.mode)
		await _shot("ending")
	elif step.begins_with("ending:"):
		# 强制展示指定结局（按 ENDING_DEFINITIONS 里的 id 查），用于逐条截图验收
		var eid2 := step.substr(7).strip_edges()
		var ss2: Variant = GameState.story_system_node_ref
		if ss2 == null or not is_instance_valid(ss2):
			ss2 = SystemManager.get_system("story")
		if ss2 != null and ss2.has_method("get_story_system"):
			ss2 = ss2.call("get_story_system")
		var payload: Dictionary = {}
		if ss2 != null:
			var defs: Array = ss2.get("ENDING_DEFINITIONS")
			for d in defs:
				if d is Dictionary and str(d.get("id", "")) == eid2:
					payload = d.duplicate(true)
					break
		print("[ENDING] forced=", eid2, " found=", not payload.is_empty())
		var node2: Node = GameState.story_system_node_ref
		if node2 != null and is_instance_valid(node2) and node2.has_method("_show_ending_panel"):
			node2.call("_show_ending_panel", payload)
		await _wait(2.0)
		await _shot("ending_" + eid2)
	elif step.begins_with("storyevent:"):
		var eid := step.substr(11).strip_edges()
		var ss: Variant = GameState.story_system_node_ref
		if ss == null or not is_instance_valid(ss):
			ss = SystemManager.get_system("story")
		if ss != null and ss.has_method("get_story_system"):
			ss = ss.call("get_story_system")
		var ok := false
		if ss != null and ss.has_method("trigger_chapter_event"):
			ok = bool(ss.call("trigger_chapter_event", eid))
		var chs: Array = GameData.get_all_story_chapters()
		print("[STORYEVENT] ", eid, " fired=", ok, " mode=", GameState.mode, " chapters=", chs.size())
		await _wait(1.2)
		await _shot("storyevent_" + eid)
	elif step.begins_with("levelset:"):
		# 无损升级到指定等级，用来验证「主线某一章真的打得过」
		var lv2 := int(step.substr(9))
		var pp: Dictionary = GameState.player
		var delta := lv2 - int(pp.get("level", 1))
		if delta > 0:
			pp["level"] = lv2
			pp["max_hp"] = int(pp.get("max_hp", 100)) + delta * 18
			pp["hp"] = int(pp["max_hp"])
			pp["max_mp"] = int(pp.get("max_mp", 50)) + delta * 10
			pp["mp"] = int(pp["max_mp"])
			pp["attack"] = int(pp.get("attack", 10)) + delta * 3
			pp["defense"] = int(pp.get("defense", 5)) + delta * 2
		print("[LEVEL] lv=", pp.get("level"), " hp=", pp.get("max_hp"), " atk=", pp.get("attack"), " def=", pp.get("defense"))
	elif step.begins_with("combatflow"):
		var mm5: Node = _main()
		var cs: Node = SystemManager.get_system("combat")
		var enemy := {"name": "山贼", "level": 1, "hp": 30, "max_hp": 30, "mp": 0, "max_mp": 0,
			"attack": 4, "defense": 1, "damage": 4, "money": 12, "exp_reward": 25}
		var target_name := step.get_slice(":", 1).strip_edges()
		if target_name != "":
			var td: Dictionary = GameData.get_npc_by_name(target_name)
			if not td.is_empty():
				enemy = td.duplicate(true)
				var mx := int(enemy.get("max_hp", enemy.get("hp", 100)))
				enemy["max_hp"] = mx
				enemy["hp"] = mx
				print("[FLOW] target=", target_name, " lv=", enemy.get("level"), " hp=", mx, " atk=", enemy.get("attack"), " def=", enemy.get("defense"))
			else:
				print("[FLOW] target not found: ", target_name)
		mm5.call("_start_combat_from_data", enemy)
		await _wait(1.0)
		print("[FLOW] after start mode=", GameState.mode, " active=", (cs.call("snapshot").get("active", "?")), " player_hp=", int(GameState.player.get("hp", -1)), " max=", int(GameState.player.get("max_hp", -1)))
		await _shot("combat_start")
		var rounds := 0
		while rounds < 40:
			if GameState.mode != GameState.Mode.COMBAT:
				print("[FLOW] combat ended after ", rounds, " rounds")
				break
			cs.call("player_attack", "normal")
			rounds += 1
			var snap: Dictionary = cs.call("snapshot")
			var en: Dictionary = snap.get("enemy", {})
			print("[FLOW] r", rounds, " enemy_hp=", en.get("hp"), " mode=", GameState.mode, " log=", str(snap.get("log", [])[-1] if snap.get("log", []).size() > 0 else ""))
			await _wait(0.35)
		await _wait(1.2)
		print("[FLOW] mode=", GameState.mode, " level=", GameState.player.get("level"), " exp=", GameState.player.get("exp"), " money=", GameState.player.get("money"))
		await _shot("combat_after")
	elif step.begins_with("talkto:"):
		# 按名字精确对话（验证任务链必须指定 NPC，最近的是谁不可控）
		var want := step.substr(7)
		var mm5: Node = _main()
		var la5: Node = mm5.get("local_area") if mm5 != null else null
		var hit: Dictionary = {}
		if la5 != null:
			for child in la5.get_children():
				if child.get("data") is Dictionary:
					var d: Dictionary = child.get("data")
					if str(d.get("name", "")) == want:
						hit = d
						break
		if hit.is_empty():
			print("[TALKTO] not found: ", want)
		else:
			print("[TALKTO] ", want, " active_before=", str(GameState.active_quests))
			var itr2: Node = SystemManager.get_system("interaction")
			if itr2 != null:
				itr2.call("_open_dialogue", hit)
				await _wait(0.6)
			var pn: Node = Engine.get_singleton("PanelManager")
			if pn != null:
				pn.call("close_all")
			await _wait(0.3)
			print("[TALKTO] active_after=", str(GameState.active_quests), " completed=", str(GameState.completed_quests))
	elif step == "npcs":
		var mm6: Node = _main()
		var la6: Node = mm6.get("local_area") if mm6 != null else null
		if la6 != null:
			var names: Array[String] = []
			for child in la6.get_children():
				if child.get("data") is Dictionary:
					names.append(str((child.get("data") as Dictionary).get("name", "?")))
			print("[NPCS] ", str(names))
	elif step == "talk":
		var mm4: Node = _main()
		var la4: Node = mm4.get("local_area") if mm4 != null else null
		var pl4: Node = mm4.get("player_actor") if mm4 != null else null
		if la4 != null and pl4 != null and la4.has_method("get_nearest_npc"):
			var nearest: Node = la4.call("get_nearest_npc", (pl4 as Node2D).position, 900.0, false)
			if nearest != null:
				var nd: Dictionary = nearest.get("data")
				print("[TALK] nearest=", str(nd.get("name", "?")))
				var itr: Node = SystemManager.get_system("interaction")
				if itr != null:
					itr.call("_open_dialogue", nd)
					await _wait(1.0)
					await _shot("dialogue_talk")
			else:
				print("[TALK] no npc found")
	elif step == "probe":
		var mm3: Node = _main()
		var la3: Node = mm3.get("local_area") if mm3 != null else null
		var pl: Node = mm3.get("player_actor") if mm3 != null else null
		if pl != null:
			print("[PROBE] player pos=", str((pl as Node2D).global_position), " z=", (pl as Node2D).z_index, " vis=", (pl as CanvasItem).visible)
		var cam: Camera2D = _find_camera()
		if cam != null:
			print("[PROBE] camera pos=", str(cam.global_position), " zoom=", str(cam.zoom), " limit=", str(cam.limit_left), ",", str(cam.limit_top), ",", str(cam.limit_right), ",", str(cam.limit_bottom))
		if la3 != null:
			for n in (la3.get("npc_nodes") as Array):
				if n != null and is_instance_valid(n) and str(n.get("data").get("name")) == "大侠":
					var r := ColorRect.new()
					r.color = Color(1, 0, 0, 0.85)
					r.position = (n as Node2D).position + Vector2(-30, -60)
					r.size = Vector2(60, 120)
					r.z_index = 9999
					la3.add_child(r)
					print("[PROBE] marker at ", str((n as Node2D).position))
		await _wait(0.5)
		await _shot("probe")
	elif step.begins_with("hide_script:"):
		var want := step.split(":", true, 1)[1]
		var hidden := 0
		var stack: Array[Node] = [get_tree().root]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			stack.append_array(node.get_children())
			var scr: Script = node.get_script() as Script
			if scr != null and scr.resource_path.get_file() == want:
				if node is CanvasItem:
					(node as CanvasItem).visible = false
					hidden += 1
		print("[HIDE_SCRIPT] ", want, " hidden=", hidden)
		await _wait(0.4)
		await _shot("hide_" + want.replace(".gd", ""))
	elif step.begins_with("hide"):
		var mm6: Node = _main()
		var la6: Node = mm6.get("local_area") if mm6 != null else null
		if la6 != null:
			var idx := 0
			for child in la6.get_children():
				var ci := child as CanvasItem
				if ci == null:
					continue
				var script_path := ""
				var scr: Script = ci.get_script() as Script
				if scr != null:
					script_path = scr.resource_path.get_file()
				print("[HIDE] ", idx, " ", ci.get_class(), " ", script_path, " z=", ci.z_index)
				ci.visible = false
				idx += 1
		await _wait(0.4)
		await _shot(step)
	elif step == "zlayer":
		var mm2: Node = _main()
		var la2: Node = mm2.get("local_area") if mm2 != null else null
		if la2 != null:
			print("[Z] === local_area children ===")
			_dump_children_z(la2)
	elif step == "npcbump":
		var mm: Node = _main()
		var la: Node = mm.get("local_area") if mm != null else null
		if la != null:
			for n in (la.get("npc_nodes") as Array):
				if n != null and is_instance_valid(n):
					(n as Node2D).z_index = 6000
			print("[STATE] bumped npc z to 6000")
		await _wait(0.4)
		await _shot("npcbump")
	elif step == "dimstat":
		var pm = get_node_or_null("/root/PanelManager")
		var d = pm.get("_dim")
		print("[DIM] node=", d, " valid=", d != null and is_instance_valid(d))
		if d != null and is_instance_valid(d):
			print("[DIM] visible=", d.visible, " size=", d.size, " pos=", d.position, " idx=", d.get_index(), " parent=", d.get_parent())
	elif step == "panels":
		var names := ["main_menu", "narrative", "hud", "inventory", "quest", "world_map", "shop", "cultivation", "forge", "sect", "achievement", "pet", "discovery", "character_creation", "ending_credits"]
		for nm in names:
			var pn: Node = PanelManager.get_panel(nm)
			if pn == null:
				print("[PANEL] %s = <none>" % nm)
				continue
			var ci := pn as CanvasItem
			print("[PANEL] %s visible=%s alpha=%.2f children=%d size=%s" % [nm, str(ci.visible), ci.modulate.a, pn.get_child_count(), str((pn as Control).size) if pn is Control else "?"])
	elif step == "state":
		print("[STATE] mode=%d open_panel=%s has_open=%s panels=%s" % [GameState.mode, str(PanelManager.get_open_panel_name() if PanelManager.has_method("get_open_panel_name") else "?"), str(PanelManager.has_open_panel()), str(PanelManager.has_open_panel())])
		var mmain: Node = _main()
		if mmain != null:
			var amap: Node = mmain.get("active_map")
			var larea: Node = mmain.get("local_area")
			print("[STATE] active_map=", amap.name if amap != null else "<null>", " current_region_id=", GameState.current_region_id, " name=", GameState.current_region_name)
			if larea != null:
				var cr: Dictionary = larea.get("current_region")
				print("[STATE] local.current_region.id=", str(cr.get("id","<empty>")), " name=", str(cr.get("name","")))
				var npcs = larea.get("npc_nodes")
				if npcs != null:
					print("[STATE] npc_count=", (npcs as Array).size())
					for n in (npcs as Array):
						if n != null and is_instance_valid(n):
							var texinfo := "no-sprite"
							var spr = n.get("sprite_node")
							if spr != null and is_instance_valid(spr):
								var t = spr.get("texture")
								texinfo = "tex=" + (str(t.resource_path) if t != null else "<null>") + " sprvis=" + str((spr as CanvasItem).visible) + " spra=%.2f" % (spr as CanvasItem).modulate.a + " sprs=" + str((spr as Node2D).scale)
							print("    lane_y=", str(n.get("data").get("stage_lane_y")), " off=", str(n.get("data").get("stage_lane_offset_y")), " lane_idx=", str(n.get("data").get("stage_lane_index")), " pos2=", str((n as Node2D).global_position))
							print("    npc ", str(n.get("data").get("name") if n.get("data") != null else "?"), " pos=", str(n.position), " z=", str(n.z_index), " a=%.2f" % (n as Node2D).modulate.a, " s=", str((n as Node2D).scale), " ", texinfo)
		var hud: Node = PanelManager.get_panel("hud")
		if hud != null:
			print("[STATE] hud alpha=", (hud as Control).modulate.a, " visible=", (hud as Node2D).visible if hud is Node2D else (hud as CanvasItem).visible)
	elif step == "postfxoff":
		var pf: Node = get_node_or_null("/root/PostFXManager")
		if pf != null:
			var lay: Node = pf.get("_postfx_layer")
			if lay != null and lay is CanvasItem:
				(lay as CanvasItem).visible = false
			var we: Node = pf.get("world_env")
			if we != null and we is Node:
				(we as Node).queue_free()
			print("[POSTFX] off")
		else:
			print("[POSTFX] missing")
	elif step.begins_with("dumpnode:"):
		_dump_node(step.substr(9))
	elif step.begins_with("dump:"):
		_dump(step.substr(5))
	elif step == "audio":
		for i in AudioServer.bus_count:
			print("[AUDIO] bus=", AudioServer.get_bus_name(i),
				" mute=", AudioServer.is_bus_mute(i),
				" db=", AudioServer.get_bus_volume_db(i),
				" send=", AudioServer.get_bus_send(i))
		var am: Node = Engine.get_singleton("AudioManager") if Engine.has_singleton("AudioManager") else get_node_or_null("/root/AudioManager")
		if am != null:
			print("[AUDIO] master_muted=", am.call("is_master_muted"),
				" current_bgm=", str(am.get("_current_bgm_key")))
			for pl in (am.get("_bgm_players") as Array):
				if is_instance_valid(pl):
					print("[AUDIO] bgm_player playing=", (pl as AudioStreamPlayer).playing, " bus=", (pl as AudioStreamPlayer).bus, " vol=", (pl as AudioStreamPlayer).volume_db)
			var amb: AudioStreamPlayer = am.get("_ambient_player")
			if amb != null and is_instance_valid(amb):
				print("[AUDIO] ambient playing=", amb.playing, " bus=", amb.bus, " vol=", amb.volume_db)
	elif step == "musicmute":
		var am9: Node = get_node_or_null("/root/AudioManager")
		if am9 != null:
			am9.call("toggle_music_muted")
			print("[MUSICMUTE] muted=", am9.call("is_music_muted"),
				" bgm_bus_mute=", AudioServer.is_bus_mute(AudioServer.get_bus_index("BGM")))
	elif step == "sfxmute":
		var am10: Node = get_node_or_null("/root/AudioManager")
		if am10 != null:
			am10.call("toggle_sfx_muted")
			print("[SFXMUTE] muted=", am10.call("is_sfx_muted"),
				" sfx_bus_mute=", AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	elif step == "save":
		# 走 main 的真实存档入口（F5 同一条路），这样 map_context 里才带
		# map/local_position/region_id —— 直接调 GameState.save_game 会缺这些字段，
		# 读档时 restore_loaded_map() 失败并回退到世界地图，落到莫名其妙的区域。
		var mm7: Node = _main()
		var okv: bool = bool(mm7.call("_save_current_game")) if mm7 != null else false
		print("[SAVE] ok=", okv, " region=", GameState.current_region_id, " level=", GameState.player.get("level"), " money=", GameState.player.get("money"), " active=", str(GameState.active_quests.keys()))
	elif step == "loadgame":
		var before_lv: int = int(GameState.player.get("level", 0))
		var ok8: bool = GameState.load_game()
		await _wait(0.6)
		print("[LOAD] ok=", ok8, " before_level=", before_lv, " level=", GameState.player.get("level"), " money=", GameState.player.get("money"), " region=", GameState.current_region_id, " active=", str(GameState.active_quests.keys()))
	elif step == "quit":
		get_tree().quit()
	else:
		print("[SHOT] unknown step ", step)

func _find_camera() -> Camera2D:
	for child in get_tree().root.get_children():
		var cam: Camera2D = _find_camera_in(child)
		if cam != null:
			return cam
	return null

func _find_camera_in(node: Node) -> Camera2D:
	if node is Camera2D:
		return node as Camera2D
	for child in node.get_children():
		var cam: Camera2D = _find_camera_in(child)
		if cam != null:
			return cam
	return null

func _find_by_name(node: Node, target: String) -> Node:
	if node.name == target:
		return node
	for child in node.get_children():
		var found: Node = _find_by_name(child, target)
		if found != null:
			return found
	return null

func _dump_node(nodename: String) -> void:
	var root_node: Node = get_tree().root
	for child in root_node.get_children():
		var found: Node = _find_by_name(child, nodename)
		if found != null:
			_dump_tree(found, 0)
			return
	print("[LAYOUT] node ", nodename, " NOT FOUND")

func _dump_children_z(larea: Node) -> void:
	for child in larea.get_children():
		var ci := child as CanvasItem
		if ci != null:
			print("[Z] ", child.name, " (", child.get_class(), ") z=", ci.z_index, " zrel=", ci.z_as_relative, " vis=", ci.visible, " a=%.2f" % ci.modulate.a)

func _dump_tree(node: Node, depth: int) -> void:
	var pad := ""
	for i in range(depth):
		pad += "  "
	var c := node as Control
	if c != null:
		print("[LAYOUT] %s%s(%s) size=%s pos=%s vis=%s a=%.2f" % [pad, node.name, node.get_class(), str(c.size), str(c.position), str(c.visible), c.modulate.a])
	else:
		print("[LAYOUT] %s%s(%s)" % [pad, node.name, node.get_class()])
	if depth < 4:
		for child in node.get_children():
			_dump_tree(child, depth + 1)

func _dump(pname: String) -> void:
	var pn: Node = PanelManager.get_panel(pname)
	if pn == null:
		print("[LAYOUT] ", pname, " MISSING")
		return
	var c := pn as Control
	if c == null:
		print("[LAYOUT] ", pname, " not Control")
		return
	print("[LAYOUT] %s size=%s pos=%s scale=%s visible=%s" % [pname, str(c.size), str(c.position), str(c.scale), str(c.visible)])
	for ch in c.get_children():
		var cc := ch as Control
		if cc != null:
			print("    child %s %s size=%s pos=%s" % [cc.get_class(), cc.name, str(cc.size), str(cc.position)])
