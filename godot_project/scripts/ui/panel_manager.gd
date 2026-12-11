extends Node
const PANEL_ANIM_SCRIPT := preload("res://scripts/ui/panel_anim.gd")

## 统一面板管理器 — 面板注册、堆栈管理、动画编排
## 自动加载（在 project.godot 中注册），通过 PanelManager 全局访问
##
## 职责：
##   - 注册所有 UI 面板（中央化，不再分散在各处）
##   - 面板堆栈管理：打开/关闭/返回
##   - 动画统一调度（桥接 PanelAnim）
##   - 模态面板支持
##
## 使用方式（自动加载后全局可用）：
##   PanelManager.open_panel("inventory")
##   PanelManager.close_top_panel()
##   PanelManager.close_all()

## 面板栈条目：{ panel: Node, modal: bool }
var _stack: Array[Dictionary] = []

## 已注册面板：name -> Node
var _panels: Dictionary = {}

## 全屏压暗层：功能面板下面是街头场景，不加遮罩会显得面板「浮」在画面上
var _dim: ColorRect = null

## 面板默认动画类型注册表
var _panel_anim_types: Dictionary = {}

signal panel_opened(panel_name: String)
signal panel_closed(panel_name: String)
## 所有面板全部关闭后触发（用于恢复 HUD / 游戏模式等全局状态）
signal all_panels_closed()

# ── 面板注册 ─────────────────────────────────────────

## 注册一个面板到管理器
## anim_type: 动画类型（0=SCALE_FADE, 1=SLIDE_LEFT, 2=SLIDE_RIGHT, 3=FADE_ONLY）
func register_panel(panel_name: String, panel: Node,
		anim_type: int = 0) -> void:
	_panels[panel_name] = panel
	_panel_anim_types[panel_name] = anim_type

## 批量注册面板
func register_panels(panel_map: Dictionary) -> void:
	for p_name in panel_map:
		var entry: Variant = panel_map[p_name]
		if entry is Array and entry.size() >= 2:
			register_panel(p_name, entry[0], entry[1])
		else:
			register_panel(p_name, entry)

## 是否有面板处于打开状态
func has_open_panel() -> bool:
	return not _stack.is_empty()

## 获取已注册的面板节点
func get_panel(panel_name: String) -> Node:
	return _panels.get(panel_name, null) as Node

## 检查面板是否已注册
func has_panel(panel_name: String) -> bool:
	return _panels.has(panel_name)

# ── 面板打开 ─────────────────────────────────────────

## 打开面板（通用入口）
## data 中可传 "modal": true 使面板变为模态
func open_panel(panel_name: String, data: Dictionary = {}) -> void:
	var panel: Node = _panels.get(panel_name) as Node
	if panel == null:
		push_error("PanelManager: unknown panel '%s'" % panel_name)
		return

	var is_modal: bool = bool(data.get("modal", false))
	
	# 功能面板互斥：打开背包时若「任务」还开着，两个面板会叠在一起互相盖住，
	# 视觉上就是「穿模」。所以打开任一功能面板前先关掉其它功能面板。
	if EXCLUSIVE_PANELS.has(panel_name):
		close_exclusive_except(panel_name)

	# 如果已打开同一面板，先关闭旧的
	if _is_on_stack(panel):
		_remove_from_stack(panel)

	# 调用面板的 show 方法（适配不同面板签名）
	_call_show_method(panel, panel_name, data)

	# 执行打开动画
	var anim_type: int = _panel_anim_types.get(panel_name, PANEL_ANIM_SCRIPT.EaseType.SCALE_FADE)
	if panel is Control:
		PANEL_ANIM_SCRIPT.open_panel(panel as Control, anim_type)

	# 提到前台：面板都挂在同一个 panels_root 下，z 序＝树序。
	# 不提升的话「新面板」会画在旧面板背后（实测点「新的江湖」时，
	# 角色创建面板确实生成了、visible 也是 true，但整块被主菜单盖住，
	# 玩家看到的还是主菜单，以为按钮没反应）。
	_bring_to_front(panel)

	# 推入栈
	_stack.append({"panel": panel, "modal": is_modal})
	if EXCLUSIVE_PANELS.has(panel_name):
		_show_dim(panel)
	panel_opened.emit(panel_name)

## 功能面板（同类全屏面板，互斥显示）
const EXCLUSIVE_PANELS := [
	"inventory", "quest", "shop", "cultivation", "forge",
	"world_map", "discovery", "sect", "achievement", "pet", "bank",
]

## 关闭除 keep_name 之外的所有功能面板
func close_exclusive_except(keep_name: String) -> void:
	var closed_names: Array[String] = []
	for entry in _stack.duplicate():
		var entry_panel: Node = entry.get("panel") as Node
		var entry_name := _panel_name_of(entry_panel)
		if entry_name == keep_name or not EXCLUSIVE_PANELS.has(entry_name):
			continue
		_remove_from_stack(entry_panel)
		if entry_panel != null:
			PANEL_ANIM_SCRIPT.close_panel(entry_panel as Control, _panel_anim_types.get(entry_name, PANEL_ANIM_SCRIPT.EaseType.SCALE_FADE))
		closed_names.append(entry_name)
	for closed in closed_names:
		panel_closed.emit(closed)


## 根据节点反查面板名
func _panel_name_of(panel: Node) -> String:
	for key in _panels:
		if _panels[key] == panel:
			return str(key)
	return ""


## 显示/更新全屏压暗层（始终紧贴最上层功能面板之下）
func _show_dim(panel: Node) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	var parent: Node = panel.get_parent()
	if parent == null:
		return
	if _dim == null or not is_instance_valid(_dim):
		_dim = ColorRect.new()
		_dim.color = Color(0.02, 0.02, 0.03, 0.62)
		_dim.mouse_filter = Control.MOUSE_FILTER_STOP
		_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.add_child(_dim)
	_dim.visible = true
	# 用 z_index 而不是 move_child 排序：打开动画/后置把面板提到前台时，
	# move_child 的索引会反过来（实测 dim=16 / panel=17）→ 压暗层盖在面板上，
	# 整块面板被压成 62% 灰（玩家看到的「发灰/穿模」）。
	_dim.z_index = -1
	if panel is CanvasItem:
		(panel as CanvasItem).z_index = 0
	parent.move_child(_dim, maxi(0, panel.get_index()))

## 没有任何功能面板打开时隐藏遮罩
func _sync_dim() -> void:
	if _dim == null or not is_instance_valid(_dim):
		return
	for entry in _stack:
		var p: Node = entry.get("panel") as Node
		if _panel_name_of(p) in EXCLUSIVE_PANELS:
			return
	_dim.visible = false


## 关闭顶层面板（堆栈返回）
func close_top_panel() -> void:
	if _stack.is_empty():
		return
	var entry: Dictionary = _stack.pop_back()
	var panel: Node = entry.get("panel") as Node
	if panel == null or not is_instance_valid(panel):
		return
	_call_close_method(panel)
	var panel_name: String = _find_panel_name(panel)
	if not panel_name.is_empty():
		panel_closed.emit(panel_name)
	_sync_dim()

## 关闭所有打开的面板（替换 _close_gameplay_panels）
func close_all() -> void:
	var closed_names: Array[String] = []
	while not _stack.is_empty():
		var entry: Dictionary = _stack.pop_back()
		var panel: Node = entry.get("panel") as Node
		if panel == null or not is_instance_valid(panel):
			continue
		_call_close_method(panel)
		var panel_name: String = _find_panel_name(panel)
		if not panel_name.is_empty():
			closed_names.append(panel_name)
	# 逐个补发 panel_closed：之前 close_all 不广播，导致监听方
	# （HUD 可见度、音乐切换等）永远收不到「面板已关闭」而卡在隐藏态。
	for name in closed_names:
		panel_closed.emit(name)
	_sync_dim()
	all_panels_closed.emit()

## 检查面板是否打开
func is_panel_open(panel_name: String) -> bool:
	var panel: Node = _panels.get(panel_name) as Node
	if panel == null:
		return false
	return _is_on_stack(panel)

## 检查是否有模态面板打开
func is_modal_open() -> bool:
	for entry in _stack:
		if bool(entry.get("modal", false)):
			return true
	return false

# ── 内部方法 ───────────────────────────────────────

func _is_on_stack(panel: Node) -> bool:
	for entry in _stack:
		if entry.get("panel") == panel:
			return true
	return false

func _remove_from_stack(panel: Node) -> void:
	for i in range(_stack.size() - 1, -1, -1):
		if _stack[i].get("panel") == panel:
			_stack.remove_at(i)
			return

func _find_panel_name(panel: Node) -> String:
	for name in _panels:
		if _panels[name] == panel:
			return name
	return ""

## 智能调用面板的 show 方法（兼容不同面板接口）
func _call_show_method(panel: Node, panel_name: String, data: Dictionary) -> void:
	# 一些面板有专用 show 方法
	match panel_name:
		"dialogue":
			if panel.has_method("show_npc") and data.has("npc"):
				panel.call("show_npc", data["npc"])
				return
		"shop":
			if panel.has_method("show_shop") and data.has("npc"):
				panel.call("show_shop", data["npc"])
				return
		"discovery":
			if panel.has_method("show_discovery") and data.has("discovery_data"):
				panel.call("show_discovery", data["discovery_data"])
				return
		"main_menu":
			var show_saved: bool = bool(data.get("show_saved", false))
			if panel.has_method("show_menu"):
				panel.call("show_menu", show_saved)
				return
		"combat":
			if panel.has_method("show_panel"):
				panel.call("show_panel")
				return
		"narrative":
			if panel.has_method("show_panel") and data.has("player_name"):
				panel.call("show_panel", str(data["player_name"]))
				return
	
	# 默认 fallback：show_panel() → show()
	if panel.has_method("show_panel"):
		panel.call("show_panel")
	elif panel.has_method("show"):
		panel.call("show")

## 智能调用面板的 close 方法
func _call_close_method(panel: Node) -> void:
	if panel.has_method("close_panel"):
		panel.call("close_panel")
	elif panel.has_method("hide"):
		panel.call("hide")
	var anim_type: int = PANEL_ANIM_SCRIPT.EaseType.SCALE_FADE
	for name in _panels:
		if _panels[name] == panel:
			anim_type = _panel_anim_types.get(name, PANEL_ANIM_SCRIPT.EaseType.SCALE_FADE)
			break
	if panel is Control and panel.visible:
		PANEL_ANIM_SCRIPT.close_panel(panel as Control, anim_type)

## 把面板提到同级最后一个（最上层）。压暗层保持紧贴面板之下。
func _bring_to_front(panel: Node) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	var parent: Node = panel.get_parent()
	if parent == null:
		return
	parent.move_child(panel, parent.get_child_count() - 1)
	if _dim != null and is_instance_valid(_dim) and _dim.get_parent() == parent:
		parent.move_child(_dim, maxi(0, panel.get_index()))
