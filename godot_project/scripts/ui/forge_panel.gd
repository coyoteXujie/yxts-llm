extends Control
class_name ForgePanel
## 锻造面板：左「图谱目录」卡片列表 + 右「炉前」详情（产出、材料、状态、开炉）

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PANEL_ANIM := preload("res://scripts/ui/panel_anim.gd")
const CRAFTING_SYSTEM := preload("res://scripts/systems/crafting_system.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const ROW_HEIGHT := 60
const PANEL_SIZE := Vector2(1120, 660)

var _crafting
var _recipe_list: VBoxContainer
var _recipe_rows: Array[PanelContainer] = []
var _current_recipe_id := ""
var _status_label: Label
var _detail_btn: Button
var _status_ok: bool = true

# 右列详情区
var _detail_icon_slot: PanelContainer
var _detail_icon_holder: Control
var _detail_name: Label
var _detail_meta: Label
var _detail_quality: Control
var _detail_desc: Label
var _detail_materials: VBoxContainer
var _detail_empty: Label
var _detail_body: VBoxContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name = "ForgePanel"
	hide()
	_crafting = CRAFTING_SYSTEM.new()
	_build()

func _exit_tree() -> void:
	_crafting = null
	_recipe_rows.clear()
	_current_recipe_id = ""

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh_list()
	PK.animate_open(self)
	if OS.get_environment("YCTS_FORGE_DBG") != "":
		await get_tree().process_frame
		await get_tree().process_frame
		_debug_dump()
	GameState.set_mode(GameState.Mode.FORGE)

func close_panel() -> void:
	PK.animate_close(self)
	GameState.set_mode(GameState.Mode.EXPLORE)

func _build() -> void:
	var shell: Dictionary = PK.make_shell(self, PANEL_SIZE, "炉火", "图谱 · 材料 · 出炉")
	var body: VBoxContainer = shell["body"] as VBoxContainer
	body.add_theme_constant_override("separation", 12)

	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)

	columns.add_child(_build_catalog())
	columns.add_child(_build_detail())

func _build_catalog() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_2)
	card.custom_minimum_size = Vector2(430, 0)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	box.add_child(PK.section_header("图谱目录", "挑一卷上手"))
	_recipe_list = VBoxContainer.new()
	_recipe_list.add_theme_constant_override("separation", 6)
	_recipe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll: ScrollContainer = PK.scroll()
	scroll.add_child(_recipe_list)
	box.add_child(scroll)
	return card

func _build_detail() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_DIM)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)

	_detail_icon_slot = PanelContainer.new()
	_detail_icon_slot.custom_minimum_size = Vector2(72, 72)
	_detail_icon_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_icon_slot.add_theme_stylebox_override("panel", PK.slot_style(PK.PAPER_3, PK.GOLD_SOFT, 1))
	head.add_child(_detail_icon_slot)
	_detail_icon_holder = CenterContainer.new()
	_detail_icon_holder.custom_minimum_size = Vector2(72, 72)
	_detail_icon_slot.add_child(_detail_icon_holder)

	var head_text: VBoxContainer = VBoxContainer.new()
	head_text.add_theme_constant_override("separation", 4)
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_text)
	_detail_name = PK.label("未选图谱", 20, PK.GOLD_BRIGHT)
	head_text.add_child(_detail_name)
	_detail_meta = PK.dim_label("左侧挑一卷图谱，看看炉火能出什么", 13)
	head_text.add_child(_detail_meta)

	_detail_quality = PK.chip("", PK.GOLD_SOFT, 12)
	_detail_quality.visible = false
	head.add_child(_detail_quality)

	box.add_child(PK.divider())

	_detail_body = VBoxContainer.new()
	_detail_body.add_theme_constant_override("separation", 10)
	_detail_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_detail_body)

	_detail_desc = PK.label("", 13, PK.TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.custom_minimum_size = Vector2(0, 40)
	_detail_body.add_child(_detail_desc)

	_detail_body.add_child(PK.section_header("所需材料", ""))
	_detail_materials = VBoxContainer.new()
	_detail_materials.add_theme_constant_override("separation", 4)
	_detail_body.add_child(_detail_materials)

	_detail_empty = PK.dim_label("材料齐了，就可以下锤。", 13)
	_detail_body.add_child(_detail_empty)

	box.add_child(PK.vspacer())
	box.add_child(_build_forge_level_card())

	_status_label = PK.label("", 13, PK.WARN)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)
	_detail_btn = Button.new()
	_detail_btn.text = "开炉锻造"
	_detail_btn.custom_minimum_size = Vector2(0, 44)
	_detail_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_btn.disabled = true
	UI_ART.apply_button(_detail_btn)
	_detail_btn.pressed.connect(_on_craft)
	actions.add_child(_detail_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "熄火离开"
	close_btn.custom_minimum_size = Vector2(150, 44)
	UI_ART.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	actions.add_child(close_btn)
	return card

func _build_forge_level_card() -> Control:
	var card: PanelContainer = PK.accent_card(PK.PAPER_2, PK.GOLD_SOFT)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	top.add_child(PK.label("锻造火候", 13, PK.TEXT_DIM))
	top.add_child(PK.vspacer())
	var level: int = int(GameState.player.get("forge_level", 0))
	top.add_child(PK.chip("Lv %d" % level, PK.GOLD_BRIGHT, 12))
	box.add_child(PK.progress_bar(level, 30, PK.GOLD, 0, 6))
	box.add_child(PK.label("多打几炉，火候涨了才接得住更重的图谱。", 12, PK.TEXT_FAINT))
	return card

func _refresh_list() -> void:
	for child in _recipe_list.get_children():
		child.queue_free()
	_recipe_rows.clear()

	var recipes: Array = _crafting.get_recipes()
	if recipes.is_empty():
		var empty: Control = PK.empty_state("锤", "图谱一卷也无", "先去书铺或老铁匠处寻些图纸来")
		_recipe_list.add_child(empty)
		return

	for recipe_data in recipes:
		var recipe: Dictionary = recipe_data as Dictionary
		var rid: String = str(recipe.get("id", ""))
		_recipe_list.add_child(_make_recipe_row(rid, recipe))

	# 保持选中项；无选中时选第一条可锻造的
	if _current_recipe_id.is_empty() or _crafting.get_recipe(_current_recipe_id).is_empty():
		var first_id := str((recipes[0] as Dictionary).get("id", ""))
		_select_recipe(first_id)
	else:
		_select_recipe(_current_recipe_id)

func _make_recipe_row(recipe_id: String, recipe: Dictionary) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, Color(0, 0, 0, 0)))
	row.set_meta("recipe_id", recipe_id)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	row.add_child(margin)

	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	margin.add_child(line)

	var result_id: String = str(recipe.get("result_id", ""))
	var result_item: Dictionary = GameData.get_item(result_id) as Dictionary
	line.add_child(PK.item_icon_box(result_id, result_item, 40))

	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(texts)

	var name_label: Label = PK.label(str(recipe.get("name", recipe_id)), 15, PK.TEXT)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(name_label)

	var check: Dictionary = _crafting.can_craft(recipe_id)
	var ok: bool = bool(check.get("ok", false))
	var materials: Dictionary = recipe.get("materials", {}) as Dictionary
	var sub: String = "需 %d 种材料 · 锻造 Lv %d" % [materials.size(), int(recipe.get("skill_req", 0))]
	if not ok:
		sub = str(check.get("reason", "材料未齐"))
	var sub_label: Label = PK.label(sub, 12, PK.TEXT_FAINT if not ok else PK.TEXT_DIM)
	sub_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_label.clip_text = true
	texts.add_child(sub_label)

	var tail: Label = PK.label("可锻" if ok else "缺料", 12, PK.OK if ok else Color(PK.BAD, 0.85))
	tail.custom_minimum_size = Vector2(34, 0)
	tail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(tail)

	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_select_recipe(recipe_id)
	)
	row.mouse_entered.connect(func() -> void:
		if _current_recipe_id != recipe_id:
			row.add_theme_stylebox_override("panel", PK.row_style(PK.ROW_HOVER, Color(0, 0, 0, 0)))
	)
	row.mouse_exited.connect(func() -> void:
		if _current_recipe_id != recipe_id:
			row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, Color(0, 0, 0, 0)))
	)
	_recipe_rows.append(row)
	return row

func _debug_dump() -> void:
	if _recipe_rows.is_empty():
		return
	var row: PanelContainer = _recipe_rows[0]
	print("[DBG] row size=", row.size, " min=", row.get_combined_minimum_size())
	for c in row.get_children():
		print("[DBG]  child ", c.get_class(), " size=", (c as Control).size, " min=", (c as Control).get_combined_minimum_size())
		for cc in c.get_children():
			if cc is Control:
				print("[DBG]    gchild ", cc.get_class(), " size=", (cc as Control).size, " min=", (cc as Control).get_combined_minimum_size())
				for ccc in cc.get_children():
					if ccc is Control:
						print("[DBG]      gg ", ccc.get_class(), " size=", (ccc as Control).size, " min=", (ccc as Control).get_combined_minimum_size(), " vis=", (ccc as Control).visible)

func _select_recipe(recipe_id: String) -> void:
	_current_recipe_id = recipe_id
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty():
		return

	for row in _recipe_rows:
		if not is_instance_valid(row):
			continue
		var rid: String = str(row.get_meta("recipe_id", ""))
		if rid == recipe_id:
			row.add_theme_stylebox_override("panel", PK.row_style(PK.ROW_SELECTED, PK.GOLD))
		else:
			row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, Color(0, 0, 0, 0)))

	var result_id: String = str(recipe.get("result_id", ""))
	var result_item: Dictionary = GameData.get_item(result_id) as Dictionary
	var result_count: int = int(recipe.get("result_count", 1))
	var result_name: String = str(result_item.get("name", result_id))
	var rarity: String = str(result_item.get("rarity", ""))

	_detail_name.text = str(recipe.get("name", ""))
	_detail_meta.text = "产出 %s x%d · 锻造 Lv %d" % [result_name, result_count, int(recipe.get("skill_req", 0))]
	_detail_desc.text = str(recipe.get("description", ""))

	if rarity.is_empty() or rarity == "common":
		_detail_quality.visible = false
	else:
		_detail_quality.visible = true
		for child in _detail_quality.get_children():
			if child is Label:
				(child as Label).text = PK.quality_name(rarity)
				(child as Label).add_theme_color_override("font_color", PK.quality_color(rarity))

	for child in _detail_icon_holder.get_children():
		child.queue_free()
	_detail_icon_holder.add_child(PK.item_icon_box(result_id, result_item, 56))

	for child in _detail_materials.get_children():
		child.queue_free()

	var materials: Dictionary = recipe.get("materials", {}) as Dictionary
	var missing: int = 0
	for mat_id in materials.keys():
		var need: int = int(materials[mat_id])
		var have: int = int(GameState.inventory.get(mat_id, 0))
		var item: Dictionary = GameData.get_item(str(mat_id)) as Dictionary
		var mat_name: String = str(item.get("name", mat_id))
		var enough: bool = have >= need
		if not enough:
			missing += 1
		_detail_materials.add_child(_make_material_row(mat_name, have, need, enough))

	if materials.is_empty():
		_detail_empty.text = "此卷无需外物，随时可开炉。"
	elif missing > 0:
		_detail_empty.text = "还差 %d 种材料，去矿洞、山货摊或药铺凑一凑。" % missing
	else:
		_detail_empty.text = "材料齐了，随时可以下锤。"

	var can: Dictionary = _crafting.can_craft(recipe_id)
	var ok: bool = bool(can.get("ok", false))
	_detail_btn.disabled = not ok
	_status_ok = ok
	_status_label.text = "" if ok else str(can.get("reason", ""))
	_status_label.add_theme_color_override("font_color", PK.TEXT_FAINT)

func _make_material_row(mat_name: String, have: int, need: int, enough: bool) -> Control:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var mark: Label = PK.label("✔" if enough else "✘", 13, PK.OK if enough else PK.BAD)
	mark.custom_minimum_size = Vector2(16, 0)
	line.add_child(mark)
	var name_label: Label = PK.label(mat_name, 13, PK.TEXT_DIM if enough else PK.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	line.add_child(PK.label("%d / %d" % [have, need], 12, PK.OK if enough else PK.BAD))
	return line

func _on_craft() -> void:
	if _current_recipe_id.is_empty():
		return
	var result: Dictionary = _crafting.craft(_current_recipe_id)
	if bool(result.get("ok", false)):
		var quality: String = str(result.get("quality", ""))
		var item_name: String = str(result.get("item_name", ""))
		var item_count: int = int(result.get("item_count", 1))
		var rarity: String = str(result.get("rarity", "common"))
		var count_suffix: String = " x%d" % item_count if item_count > 1 else ""
		_status_label.text = "出炉：%s %s%s" % [quality, item_name, count_suffix]
		_status_label.add_theme_color_override("font_color", PK.quality_color(rarity))
		if bool(result.get("leveled_up", false)):
			_status_label.text += "\n火候大涨，锻造升至 Lv %d！" % int(result.get("exp_total", 0))
		elif int(result.get("exp_gain", 0)) > 0:
			_status_label.text += "\n火候 +%d（Lv %d）" % [int(result.get("exp_gain", 0)), int(result.get("exp_total", 0))]
		if AudioManager.has_sfx("hammer"):
			AudioManager.play_sfx("hammer")
		EventBus.emit_toast("锻造成功：%s%s" % [item_name, count_suffix])
		_refresh_list()
	else:
		_status_label.text = str(result.get("reason", "锻造失败"))
		_status_label.add_theme_color_override("font_color", PK.BAD)
