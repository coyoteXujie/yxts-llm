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
	elif step.begins_with("dump:"):
		_dump(step.substr(5))
	elif step == "quit":
		get_tree().quit()
	else:
		print("[SHOT] unknown step ", step)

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
