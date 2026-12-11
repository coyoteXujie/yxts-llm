extends Control
## 背包面板
class_name InventoryPanel

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

var confirm_overlay: ColorRect
var _sort_mode := "type"

# ── 网格 ────────────────────────────────────────────────
const COLS := 7
const SLOT_SIZE := 76
const SLOT_GAP := 8

# ── 运行时 ──────────────────────────────────────────────
var _details: Label
var _summary: HBoxContainer
var _sort_btn: Label
var _grid: GridContainer
var _scroll: ScrollContainer
var _left_area: VBoxContainer
var _preview: PanelContainer
var _preview_icon: TextureRect
var _preview_name: Label
var _preview_desc: Label
var _preview_effects: Label
var _preview_equip: Label
var _preview_glyph: Label
var _preview_meta: Label
var _equip_rows: VBoxContainer
var _slots: Array[PanelContainer] = []
var _use_btn: Button
var _discard_btn: Button
var _discard_all_btn: Button

var _item_ids: Array[String] = []
var _empty_state: Control = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	EventBus.inventory_changed.connect(func(_inv: Dictionary) -> void: _refresh())

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.INVENTORY)

func close_panel() -> void:
	_hide_confirm()
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

# ════════════════════════════════════════════════════════
# 构建
# ════════════════════════════════════════════════════════
func _build() -> void:
	var shell := PK.make_shell(self, Vector2(1000, 660), "行囊", "随身所携")
	var body: VBoxContainer = shell["body"]

	# ── 摘要栏 ─────────────────────────────────────────
	_summary = HBoxContainer.new()
	_summary.add_theme_constant_override("separation", 10)
	body.add_child(_summary)

	# ── 排序 ───────────────────────────────────────────
	_sort_btn = PK.label("排序：类型", 13, PK.GOLD)
	_sort_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_sort_btn.gui_input.connect(_on_sort_label_input)
	var sort_row := HBoxContainer.new()
	sort_row.alignment = BoxContainer.ALIGNMENT_END
	sort_row.add_child(_sort_btn)
	body.add_child(sort_row)

	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 12)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(middle)

	# 左：网格
	_left_area = VBoxContainer.new()
	_left_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_area.add_theme_constant_override("separation", 8)
	middle.add_child(_left_area)

	var grid_head := PK.section_header("物品一览", "点选格子查看详情")
	_left_area.add_child(grid_head)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_area.add_child(_scroll)

	var grid_center := CenterContainer.new()
	grid_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(grid_center)

	_grid = GridContainer.new()
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", SLOT_GAP)
	_grid.add_theme_constant_override("v_separation", SLOT_GAP)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_center.add_child(_grid)

	# 右：详情
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	middle.add_child(right)

	_preview = PanelContainer.new()
	_preview.custom_minimum_size = Vector2(300, 190)
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.add_theme_stylebox_override("panel", PK.card_style(PK.PAPER_2))
	right.add_child(_preview)

	var preview_inner := VBoxContainer.new()
	preview_inner.add_theme_constant_override("separation", 8)
	_preview.add_child(preview_inner)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	preview_inner.add_child(head)

	_preview_icon = TextureRect.new()
	_preview_icon.custom_minimum_size = Vector2(64, 64)
	_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	head.add_child(_preview_icon)

	_preview_glyph = PK.label("物", 26, PK.TEXT_FAINT)
	_preview_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_preview_glyph.custom_minimum_size = Vector2(64, 64)
	_preview_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_preview_glyph)

	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 2)
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(name_box)

	_preview_name = PK.label("—", 18, PK.GOLD_BRIGHT)
	_preview_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_box.add_child(_preview_name)

	_preview_meta = PK.label("未选择物品", 12, PK.TEXT_DIM)
	name_box.add_child(_preview_meta)

	preview_inner.add_child(PK.divider())

	_preview_desc = PK.label("点选左侧格子，查看物件的来历与效用。", 13, PK.TEXT_DIM)
	_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_inner.add_child(_preview_desc)

	_preview_effects = PK.label("", 13, PK.OK)
	_preview_effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_effects.hide()
	preview_inner.add_child(_preview_effects)

	_preview_equip = PK.label("", 12, PK.TEXT_FAINT)
	_preview_equip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_equip.hide()
	preview_inner.add_child(_preview_equip)

	# 随身装备
	var equip_card := PanelContainer.new()
	equip_card.add_theme_stylebox_override("panel", PK.card_style(PK.PAPER_DIM))
	right.add_child(equip_card)
	var equip_box := VBoxContainer.new()
	equip_box.add_theme_constant_override("separation", 5)
	equip_card.add_child(equip_box)
	equip_box.add_child(PK.section_header("随身装备"))
	_equip_rows = VBoxContainer.new()
	_equip_rows.add_theme_constant_override("separation", 4)
	equip_box.add_child(_equip_rows)

	# ── 操作按钮 ─────────────────────────────────────────
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)

	_use_btn = Button.new()
	_use_btn.text = "使用"
	UI_ART.apply_button(_use_btn)
	_use_btn.pressed.connect(_use_selected)
	actions.add_child(_use_btn)

	_discard_btn = Button.new()
	_discard_btn.text = "丢弃"
	UI_ART.apply_button(_discard_btn)
	_discard_btn.pressed.connect(_discard_selected)
	actions.add_child(_discard_btn)

	_discard_all_btn = Button.new()
	_discard_all_btn.text = "全弃"
	UI_ART.apply_button(_discard_all_btn)
	_discard_all_btn.pressed.connect(_confirm_discard_all)
	actions.add_child(_discard_all_btn)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	UI_ART.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	actions.add_child(close_btn)

	_build_confirmation_overlay()

func _build_confirmation_overlay() -> void:
	confirm_overlay = ColorRect.new()
	confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_overlay.color = Color(0.025, 0.018, 0.012, 0.58)
	confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm_overlay.z_index = 120
	confirm_overlay.hide()
	add_child(confirm_overlay)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER, false)
	card.offset_left = -200
	card.offset_top = -100
	card.offset_right = 200
	card.offset_bottom = 100
	card.add_theme_stylebox_override("panel", PK.panel_style())
	confirm_overlay.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var ctitle := Label.new()
	ctitle.text = "确认操作"
	UI_ART.apply_title(ctitle)
	box.add_child(ctitle)

	var cbody := Label.new()
	cbody.name = "ConfirmBody"
	cbody.custom_minimum_size = Vector2(360, 60)
	cbody.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI_ART.apply_body_label(cbody, 16)
	box.add_child(cbody)

	var cactions := HBoxContainer.new()
	cactions.alignment = BoxContainer.ALIGNMENT_CENTER
	cactions.add_theme_constant_override("separation", 12)
	box.add_child(cactions)

	var cancel_button := Button.new()
	cancel_button.text = "取消"
	cancel_button.custom_minimum_size = Vector2(120, 36)
	UI_ART.apply_button(cancel_button)
	cancel_button.pressed.connect(_hide_confirm)
	cactions.add_child(cancel_button)

	var accept_button := Button.new()
	accept_button.name = "ConfirmAccept"
	accept_button.text = "确认"
	accept_button.custom_minimum_size = Vector2(120, 36)
	UI_ART.apply_button(accept_button)
	accept_button.pressed.connect(_execute_confirm)
	cactions.add_child(accept_button)

# ════════════════════════════════════════════════════════
# 逻辑
# ════════════════════════════════════════════════════════
func _on_sort_label_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_cycle_sort_mode()

func _cycle_sort_mode() -> void:
	var modes := ["type", "name", "quantity"]
	var idx := modes.find(_sort_mode)
	_sort_mode = modes[(idx + 1) % modes.size()]
	var names := {"type": "类型", "name": "名称", "quantity": "数量"}
	if _sort_btn != null:
		_sort_btn.text = "排序：%s" % names[_sort_mode]
	_refresh()

func _sorted_item_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in GameState.inventory.keys():
		ids.append(str(key))
	match _sort_mode:
		"name":
			ids.sort_custom(func(a: String, b: String) -> bool:
				var ia := GameData.get_item(a)
				var ib := GameData.get_item(b)
				return str(ia.get("name", a)) < str(ib.get("name", b))
			)
		"quantity":
			ids.sort_custom(func(a: String, b: String) -> bool:
				return int(GameState.inventory.get(a, 0)) > int(GameState.inventory.get(b, 0))
			)
		_:
			ids.sort()
			ids.sort_custom(func(a: String, b: String) -> bool:
				var ia := GameData.get_item(a)
				var ib := GameData.get_item(b)
				var ta := _type_rank(str(ia.get("type", "")))
				var tb := _type_rank(str(ib.get("type", "")))
				if ta != tb:
					return ta < tb
				return str(ia.get("name", a)) < str(ib.get("name", b))
			)
	return ids

var _selected_idx: int = -1

const MIN_CELLS := 35

func _refresh() -> void:
	if _grid == null:
		return
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	if _empty_state != null and is_instance_valid(_empty_state):
		_empty_state.queue_free()
	_empty_state = null
	_item_ids.clear()
	_slots.clear()

	var ids := _sorted_item_ids()
	if ids.is_empty():
		_show_empty()
		_update_summary()
		_clear_preview()
		_refresh_equipment()
		return

	_grid.show()
	var index := 0
	for item_id in ids:
		var count := int(GameState.inventory[item_id])
		var item := GameData.get_item(item_id)
		_item_ids.append(item_id)
		var slot := _make_slot(item_id, item, count, index)
		_slots.append(slot)
		_grid.add_child(slot)
		index += 1

	# 补齐空格，保持网格结构（至少五行）
	var total: int = _item_ids.size()
	var target := int(ceil(float(total) / float(COLS))) * COLS
	target = maxi(target, MIN_CELLS)
	for i in range(total, target):
		_grid.add_child(_make_empty_slot())

	_selected_idx = -1
	_update_summary()
	_clear_preview()
	_refresh_equipment()

func _show_empty() -> void:
	_grid.hide()
	_empty_state = PK.empty_state("⺮", "行囊空空，江湖路远", "去市集买些干粮，或寻个铺子添置行头")
	_left_area.add_child(_empty_state)

func _make_empty_slot() -> PanelContainer:
	var empty := PanelContainer.new()
	empty.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	empty.add_theme_stylebox_override("panel", PK.slot_style(Color(0.128, 0.114, 0.088, 0.80), Color(0.560, 0.470, 0.310, 0.20)))
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return empty

func _make_slot(item_id: String, item: Dictionary, count: int, index: int) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	var rarity := str(item.get("rarity", ""))
	var qcol := PK.quality_color(rarity)
	slot.add_theme_stylebox_override("panel", PK.slot_style(PK.PAPER_2, Color(qcol.r, qcol.g, qcol.b, 0.50)))
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.set_meta("quality_color", qcol)
	slot.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select_slot(index)
	)
	slot.mouse_entered.connect(func() -> void:
		if _selected_idx != index:
			slot.add_theme_stylebox_override("panel", PK.slot_style(PK.ROW_HOVER, Color(qcol.r, qcol.g, qcol.b, 0.90)))
	)
	slot.mouse_exited.connect(func() -> void:
		if _selected_idx != index:
			slot.add_theme_stylebox_override("panel", PK.slot_style(PK.PAPER_2, Color(qcol.r, qcol.g, qcol.b, 0.50)))
	)

	var inner := Control.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(inner)

	var path := GameData.get_item_icon_path(item_id)
	var tex := GameData.load_texture(path) if not path.is_empty() else null
	if tex != null:
		var tex_rect := TextureRect.new()
		tex_rect.texture = tex
		tex_rect.anchor_left = 0.0
		tex_rect.anchor_top = 0.0
		tex_rect.anchor_right = 1.0
		tex_rect.anchor_bottom = 1.0
		tex_rect.offset_left = 8
		tex_rect.offset_top = 8
		tex_rect.offset_right = -8
		tex_rect.offset_bottom = -8
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.modulate = Color(0.920, 0.860, 0.730)
		inner.add_child(tex_rect)
	else:
		var glyph := PK.label(PK.type_glyph(str(item.get("type", ""))), 22, Color(qcol.r, qcol.g, qcol.b, 0.90))
		glyph.anchor_left = 0.0
		glyph.anchor_top = 0.0
		glyph.anchor_right = 1.0
		glyph.anchor_bottom = 1.0
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(glyph)

	# 数量角标（右下角深色胶囊）
	if count > 1:
		var badge_bg := PanelContainer.new()
		badge_bg.anchor_left = 1.0
		badge_bg.anchor_top = 1.0
		badge_bg.anchor_right = 1.0
		badge_bg.anchor_bottom = 1.0
		badge_bg.offset_left = -34.0
		badge_bg.offset_top = -19.0
		badge_bg.offset_right = -3.0
		badge_bg.offset_bottom = -3.0
		badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_bg.add_theme_stylebox_override("panel", PK.flat(Color(0.06, 0.05, 0.04, 0.90), Color(0.620, 0.520, 0.340, 0.60), 7, 1, Vector4(3, 0, 3, 0)))
		var badge := PK.label("x%d" % count, 11, PK.GOLD_BRIGHT)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_bg.add_child(badge)
		inner.add_child(badge_bg)

	# 传说/史诗品质角标
	if rarity == "legendary" or rarity == "epic":
		var star := PK.label("◆", 10, qcol)
		star.anchor_left = 0.0
		star.anchor_top = 0.0
		star.offset_left = 5.0
		star.offset_top = 3.0
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(star)

	return slot

func _select_slot(index: int) -> void:
	if index < 0 or index >= _item_ids.size():
		return
	var previous := _selected_idx
	_selected_idx = index
	if previous >= 0 and previous < _slots.size():
		var prev_slot: PanelContainer = _slots[previous]
		var prev_q: Color = prev_slot.get_meta("quality_color", PK.quality_color(""))
		prev_slot.add_theme_stylebox_override("panel", PK.slot_style(PK.PAPER_2, Color(prev_q.r, prev_q.g, prev_q.b, 0.50)))
	if index < _slots.size():
		var slot: PanelContainer = _slots[index]
		slot.add_theme_stylebox_override("panel", PK.slot_style(PK.ROW_SELECTED, PK.GOLD_BRIGHT, 2))
	_update_preview(index)

func _update_summary() -> void:
	for c in _summary.get_children():
		_summary.remove_child(c)
		c.queue_free()
	var money := int(GameState.player.get("money", 0))
	var kinds := 0
	var total_count := 0
	for raw in GameState.inventory.keys():
		var cnt := int(GameState.inventory.get(raw, 0))
		if cnt > 0:
			kinds += 1
			total_count += cnt
	var damaged := 0
	for item_id in GameState.get_repairable_equipment_item_ids():
		if GameState.get_equipment_repair_cost(item_id) > 0:
			damaged += 1
	var repair_text := "装备完好" if damaged <= 0 else "受损装备 %d 件" % damaged
	_summary.add_child(PK.chip("银两 %d" % money, PK.GOLD))
	_summary.add_child(PK.chip("物品 %d 类 / %d 件" % [kinds, total_count], PK.TEXT_DIM, 12))
	_summary.add_child(PK.spacer())
	_summary.add_child(PK.chip(repair_text, PK.WARN if damaged > 0 else PK.OK, 12))

func _update_preview(index: int) -> void:
	if index < 0 or index >= _item_ids.size():
		_clear_preview()
		return
	var item_id := _item_ids[index]
	var item := GameData.get_item(item_id)
	var rarity := str(item.get("rarity", ""))
	var qcol := PK.quality_color(rarity)

	var path := GameData.get_item_icon_path(item_id)
	var tex := GameData.load_texture(path) if not path.is_empty() else null
	_preview_icon.texture = tex
	_preview_icon.visible = tex != null
	_preview_glyph.visible = tex == null
	if tex == null:
		_preview_glyph.text = PK.type_glyph(str(item.get("type", "")))
		_preview_glyph.add_theme_color_override("font_color", qcol)

	_preview_name.text = str(item.get("name", item_id))
	_preview_name.add_theme_color_override("font_color", PK.GOLD_BRIGHT if rarity.is_empty() else qcol)
	var meta_parts: Array[String] = []
	meta_parts.append(_type_name(str(item.get("type", ""))))
	if not rarity.is_empty():
		meta_parts.append(PK.quality_name(rarity))
	meta_parts.append("估值 %d 两" % int(item.get("price", 0)))
	meta_parts.append("持有 %d" % int(GameState.inventory.get(item_id, 0)))
	_preview_meta.text = "  ·  ".join(meta_parts)

	_preview_desc.text = str(item.get("description", ""))

	var effects := _format_effects(item)
	if effects.is_empty():
		_preview_effects.hide()
	else:
		_preview_effects.text = "效用：" + effects
		_preview_effects.show()

	var equip_info := _format_equipment_detail(item_id, item)
	if equip_info.is_empty():
		_preview_equip.hide()
	else:
		_preview_equip.text = equip_info
		_preview_equip.show()

func _clear_preview() -> void:
	_preview_icon.texture = null
	_preview_icon.visible = false
	_preview_glyph.visible = true
	_preview_glyph.text = "物"
	_preview_glyph.add_theme_color_override("font_color", PK.TEXT_FAINT)
	_preview_name.text = "—"
	_preview_name.add_theme_color_override("font_color", PK.GOLD_BRIGHT)
	_preview_meta.text = "未选择物品"
	_preview_desc.text = "点选左侧格子，查看物件的来历与效用。"
	_preview_effects.hide()
	_preview_equip.hide()

func _refresh_equipment() -> void:
	if _equip_rows == null:
		return
	for c in _equip_rows.get_children():
		_equip_rows.remove_child(c)
		c.queue_free()
	var slots := [["weapon", "兵刃"], ["armor", "衣甲"], ["accessory", "配饰"]]
	for entry in slots:
		var slot_key := str(entry[0])
		var slot_name := str(entry[1])
		var equipped_id := str(GameState.equipment.get(slot_key, ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var name_label := PK.label(slot_name, 13, PK.TEXT_DIM)
		name_label.custom_minimum_size = Vector2(42, 0)
		row.add_child(name_label)
		if equipped_id.is_empty():
			row.add_child(PK.label("空", 13, PK.TEXT_FAINT))
		else:
			var item := GameData.get_item(equipped_id)
			row.add_child(PK.label(str(item.get("name", equipped_id)), 13, PK.TEXT))
			row.add_child(PK.spacer())
			var durability := GameState.get_equipment_durability(equipped_id)
			var ratio := float(durability) / float(maxi(1, int(GameState.EQUIPMENT_DURABILITY_MAX)))
			var dcolor := PK.OK if ratio > 0.6 else (PK.WARN if ratio > 0.25 else PK.BAD)
			row.add_child(PK.progress_bar(durability, int(GameState.EQUIPMENT_DURABILITY_MAX), dcolor, 56, 5))
			row.add_child(PK.label("%d%%" % durability, 11, dcolor))
		_equip_rows.add_child(row)

func _use_selected() -> void:
	if _selected_idx < 0 or _selected_idx >= _item_ids.size():
		return
	GameState.use_item(_item_ids[_selected_idx])
	_refresh()

var _pending_confirm: Callable

func _discard_selected() -> void:
	if _selected_idx < 0 or _selected_idx >= _item_ids.size():
		return
	var item_id := _item_ids[_selected_idx]
	var item := GameData.get_item(item_id)
	var count := int(GameState.inventory.get(item_id, 0))
	var item_name := str(item.get("name", item_id))
	if count <= 1:
		_pending_confirm = func():
			GameState.remove_item(item_id, 1)
			_refresh()
	else:
		_pending_confirm = func():
			GameState.remove_item(item_id, 1)
			_refresh()
	var body := _confirm_internal_text()
	if body != null:
		if count <= 1:
			body.text = "丢弃 %s 吗？\n此操作不可撤销。" % item_name
		else:
			body.text = "丢弃 1 个 %s 吗？\n当前持有 %d 个。此操作不可撤销。" % [item_name, count]
	confirm_overlay.show()

func _confirm_discard_all() -> void:
	var has_discardable := false
	for item_id in GameState.inventory.keys():
		if not GameState.is_equipment_item(item_id) and int(GameState.inventory.get(item_id, 0)) > 0:
			has_discardable = true
			break
	if not has_discardable:
		EventBus.emit_toast("没有可丢弃的非装备物品")
		return
	_pending_confirm = func():
		for item_id in GameState.inventory.keys():
			var count := int(GameState.inventory.get(item_id, 0))
			if count > 0 and not GameState.is_equipment_item(item_id):
				GameState.remove_item(item_id, count)
		_refresh()
	var cb := _confirm_internal_text()
	if cb != null:
		cb.text = "丢弃所有非装备物品吗？\n此操作不可撤销。"
	confirm_overlay.show()

func _confirm_internal_text() -> Label:
	for child in confirm_overlay.get_children():
		if child is PanelContainer:
			for c2 in child.get_children():
				if c2 is VBoxContainer:
					for c3 in c2.get_children():
						if c3 is Label and c3.name == "ConfirmBody":
							return c3
	return null

func _hide_confirm() -> void:
	_pending_confirm = Callable()
	if confirm_overlay != null:
		confirm_overlay.hide()

func _execute_confirm() -> void:
	var cb: Variant = _pending_confirm
	_hide_confirm()
	if cb:
		cb.call()

func _type_name(item_type: String) -> String:
	match item_type:
		"consumable": return "消耗品"
		"weapon":     return "兵器"
		"armor":      return "护具"
		"accessory":  return "配饰"
		"material":   return "材料"
		"book":       return "武学秘本"
		"quest":      return "信物"
		"currency":   return "银钱"
		"treasure":   return "珍宝"
	return "杂物"

func _type_rank(item_type: String) -> int:
	match item_type:
		"consumable":    return 0
		"weapon":        return 1
		"armor":         return 2
		"head":          return 3
		"hands":         return 4
		"feet":          return 5
		"accessory":     return 6
	return 99

func _format_effects(item: Dictionary) -> String:
	var effects: Dictionary = item.get("effects", {})
	var parts: Array[String] = []
	if effects.has("hp"):        parts.append("气血 %+d" % int(effects["hp"]))
	if effects.has("mp"):        parts.append("内力 %+d" % int(effects["mp"]))
	if effects.has("attack"):    parts.append("攻击 %+d" % int(effects["attack"]))
	if effects.has("defense"):   parts.append("防御 %+d" % int(effects["defense"]))
	if effects.has("pot"):       parts.append("潜能 %+d" % int(effects["pot"]))
	if parts.is_empty():
		return ""
	return "".join(parts)

func _format_equipment_detail(item_id: String, item: Dictionary) -> String:
	var slot := _equipment_slot_for_item(item)
	if slot.is_empty():
		return ""
	var slot_name := _equipment_slot_name(slot)
	var current_id := str(GameState.equipment.get(slot, ""))
	var current_name := "无"
	if not current_id.is_empty():
		var current_item := GameData.get_item(current_id)
		current_name = str(current_item.get("name", current_id))
	var status := "已装备：%s" % slot_name if current_id == item_id else "可装备：%s" % slot_name
	var stat_line := _format_equipment_bonus(item_id) if current_id == item_id else _format_equipment_delta(item_id, current_id)
	var durability := GameState.get_equipment_durability(item_id)
	var repair_cost := GameState.get_equipment_repair_cost(item_id)
	var condition := GameState.get_equipment_condition_label(item_id)
	var effect_percent := int(round(GameState.get_equipment_durability_effect_factor(item_id) * 100.0))
	var durability_line := "耐久：%d/%d（%s，%d%%效果）" % [durability, GameState.EQUIPMENT_DURABILITY_MAX, condition, effect_percent]
	if repair_cost > 0:
		durability_line = "%s（修理 %d两）" % [durability_line, repair_cost]
	return "%s\n当前%s：%s\n%s\n%s" % [status, slot_name, current_name, stat_line, durability_line]

func _equipment_slot_for_item(item: Dictionary) -> String:
	if GameState.has_method("get_equipment_slot_for_item"):
		return str(GameState.get_equipment_slot_for_item(item))
	return str(item.get("slot", ""))

func _equipment_slot_name(slot: String) -> String:
	match slot:
		"weapon":    return "武器"
		"armor":     return "防具"
		"head":      return "头盔"
		"hands":     return "护腕"
		"feet":      return "靴子"
		"accessory": return "饰品"
	return "装备"

func _format_equipment_delta(next_item_id: String, current_item_id: String) -> String:
	var next_effects := GameState.get_equipment_scaled_effects(next_item_id)
	var current_effects := GameState.get_equipment_scaled_effects(current_item_id) if not current_item_id.is_empty() else {}
	var parts: Array[String] = []
	for stat in ["attack", "defense"]:
		var next_value := int(next_effects.get(stat, 0))
		var current_value := int(current_effects.get(stat, 0))
		var delta := next_value - current_value
		if current_item_id.is_empty() and next_value == 0:
			continue
		if not current_item_id.is_empty() and delta == 0:
			continue
		var stat_name := "攻击" if stat == "attack" else "防御"
		if current_item_id.is_empty():
			parts.append("%s %+d" % [stat_name, next_value])
		else:
			parts.append("%s %+d" % [stat_name, delta])
	if parts.is_empty():
		return "无变化"
	return "相比：%s" % "，".join(parts)

func _format_equipment_bonus(item_id: String) -> String:
	var effects := GameState.get_equipment_scaled_effects(item_id)
	var parts: Array[String] = []
	if effects.has("attack"):  parts.append("攻击 %+d" % int(effects["attack"]))
	if effects.has("defense"): parts.append("防御 %+d" % int(effects["defense"]))
	if parts.is_empty():
		return ""
	return "加成：%s" % "，".join(parts)
