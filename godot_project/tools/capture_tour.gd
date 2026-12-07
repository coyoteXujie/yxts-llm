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
	out_dir = OS.get_environment("YCTS_SHOTS")
	if out_dir.is_empty():
		queue_free()
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	call_deferred("_run")

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var path := "%s/%s.png" % [out_dir, name]
		img.save_png(path)
		print("[SHOT] ", path, " ", img.get_width(), "x", img.get_height())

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
	elif step.begins_with("panel:"):
		var pname := step.substr(6)
		if PanelManager.has_panel(pname):
			PanelManager.open_panel(pname)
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
	elif step.begins_with("dumpnode:"):
		_dump_node(step.substr(9))
	elif step.begins_with("dump:"):
		_dump(step.substr(5))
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
