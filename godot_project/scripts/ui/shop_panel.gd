extends Control
## 商店面板
class_name ShopPanel

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const MODE_BUY := "buy"
const MODE_SELL := "sell"
const MODE_BUYBACK := "buyback"
const MODE_REPAIR := "repair"
const SHOP_BUY_PRICE_MIN_FACTOR := 0.80
const MARKET_PRICE_MIN_FACTOR := 0.70
const MARKET_PRICE_MAX_FACTOR := 1.30
const TRADE_REPUTATION_BUY_DISCOUNT_PER_POINT := 0.001
const TRADE_REPUTATION_BUY_DISCOUNT_MAX := 0.04
const SHOP_BUY_PRICE_FACTORS := {
	"inn": 0.94,
	"medicine": 0.92,
	"blacksmith": 0.96,
	"tailor": 0.95,
	"market": 0.90,
	"teahouse": 0.93
}
const ITEM_TYPE_ORDER := {
	"consumable": 0,
	"weapon": 1,
	"armor": 2
}

var npc_data: Dictionary = {}
var shell_panel: PanelContainer
var title_label: Label
var money_label: Label
var market_tip_label: Label
var _list_box: VBoxContainer
var _row_cards: Array = []
var item_preview: TextureRect
var _preview_name: Label
var _preview_meta: Label
var details: Label
var buy_mode_button: Button
var sell_mode_button: Button
var buyback_mode_button: Button
var repair_mode_button: Button
var quantity_label: Label
var quantity_minus_button: Button
var quantity_plus_button: Button
var quantity_max_button: Button
var total_label: Label
var primary_button: Button
var repair_all_button: Button
var confirm_overlay: Control
var confirm_title_label: Label
var confirm_body_label: Label
var confirm_accept_button: Button
var item_ids: Array[String] = []
var buyback_stock: Dictionary = {}
var buyback_prices: Dictionary = {}
var pending_transaction: Dictionary = {}
var shop_mode := MODE_BUY
var selected_item_id := ""
var selected_item_index := -1
var quantity := 1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	if not EventBus.player_changed.is_connected(_on_player_changed):
		EventBus.player_changed.connect(_on_player_changed)
	if not EventBus.inventory_changed.is_connected(_on_inventory_changed):
		EventBus.inventory_changed.connect(_on_inventory_changed)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and visible:
		_refresh()

func show_shop(data: Dictionary) -> void:
	npc_data = data
	shop_mode = MODE_BUY
	buyback_stock.clear()
	buyback_prices.clear()
	pending_transaction.clear()
	if confirm_overlay != null:
		confirm_overlay.hide()
	_record_shop_market_clue()
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.SHOP)

func close_panel() -> void:
	_hide_transaction_confirmation()
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _build() -> void:
	var shell := PK.make_shell(self, Vector2(1080, 690), _shop_title(), "买卖 · 回购 · 修缮")
	shell_panel = shell["panel"]
	var header: HBoxContainer = shell["header"]
	title_label = header.get_child(0) as Label
	var body: VBoxContainer = shell["body"]

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	body.add_child(top)

	money_label = PK.label("", 15, PK.GOLD_BRIGHT)
	top.add_child(money_label)
	top.add_child(PK.spacer())

	market_tip_label = PK.label("", 13, PK.TEXT_DIM)
	market_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(market_tip_label)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	body.add_child(mode_row)

	buy_mode_button = PK.tab_button("买入", Vector2(98, 32))
	buy_mode_button.pressed.connect(func() -> void: _set_shop_mode(MODE_BUY))
	mode_row.add_child(buy_mode_button)

	sell_mode_button = PK.tab_button("出售", Vector2(98, 32))
	sell_mode_button.pressed.connect(func() -> void: _set_shop_mode(MODE_SELL))
	mode_row.add_child(sell_mode_button)

	buyback_mode_button = PK.tab_button("回购", Vector2(98, 32))
	buyback_mode_button.pressed.connect(func() -> void: _set_shop_mode(MODE_BUYBACK))
	mode_row.add_child(buyback_mode_button)

	repair_mode_button = PK.tab_button("修理", Vector2(98, 32))
	repair_mode_button.pressed.connect(func() -> void: _set_shop_mode(MODE_REPAIR))
	mode_row.add_child(repair_mode_button)

	mode_row.add_child(PK.spacer())

	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 14)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(middle)

	# ── 左：货架 ───────────────────────────────────────
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	middle.add_child(left)
	left.add_child(PK.section_header("货架", "点选一件货品"))

	var scroll := PK.scroll()
	left.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_list_box)

	# ── 右：详情与结算 ─────────────────────────────────
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(338, 0)
	right.add_theme_constant_override("separation", 8)
	middle.add_child(right)

	var preview_card := PK.card(PK.PAPER_2)
	preview_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(preview_card)
	var preview_v := VBoxContainer.new()
	preview_v.add_theme_constant_override("separation", 8)
	preview_card.add_child(preview_v)

	var preview_top := HBoxContainer.new()
	preview_top.add_theme_constant_override("separation", 10)
	preview_v.add_child(preview_top)

	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(84, 84)
	preview_frame.add_theme_stylebox_override("panel", PK.slot_style(PK.PAPER_3, Color(0.560, 0.470, 0.310, 0.40), 1))
	preview_top.add_child(preview_frame)
	item_preview = TextureRect.new()
	item_preview.custom_minimum_size = Vector2(78, 78)
	item_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_frame.add_child(item_preview)

	var preview_text := VBoxContainer.new()
	preview_text.add_theme_constant_override("separation", 3)
	preview_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview_top.add_child(preview_text)
	_preview_name = PK.label("未选货品", 16, PK.TEXT)
	_preview_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_text.add_child(_preview_name)
	_preview_meta = PK.label("左侧挑一件看看", 12, PK.TEXT_DIM)
	_preview_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_text.add_child(_preview_meta)

	preview_v.add_child(PK.divider())

	details = PK.label("选择物品查看详情。", 13, PK.TEXT_DIM)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_v.add_child(details)

	# 数量与结算卡
	var settle := PK.card(PK.PAPER_DIM)
	right.add_child(settle)
	var settle_v := VBoxContainer.new()
	settle_v.add_theme_constant_override("separation", 8)
	settle.add_child(settle_v)

	var quantity_row := HBoxContainer.new()
	quantity_row.add_theme_constant_override("separation", 6)
	settle_v.add_child(quantity_row)
	quantity_row.add_child(PK.label("数量", 13, PK.TEXT_DIM))

	quantity_minus_button = Button.new()
	quantity_minus_button.text = "－"
	quantity_minus_button.tooltip_text = "减少交易数量"
	quantity_minus_button.custom_minimum_size = Vector2(34, 28)
	UI_ART.apply_button(quantity_minus_button)
	quantity_minus_button.pressed.connect(func() -> void: _set_quantity(quantity - 1))
	quantity_row.add_child(quantity_minus_button)

	quantity_label = PK.label("1", 16, PK.GOLD_BRIGHT)
	quantity_label.custom_minimum_size = Vector2(40, 0)
	quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity_row.add_child(quantity_label)

	quantity_plus_button = Button.new()
	quantity_plus_button.text = "＋"
	quantity_plus_button.tooltip_text = "增加交易数量"
	quantity_plus_button.custom_minimum_size = Vector2(34, 28)
	UI_ART.apply_button(quantity_plus_button)
	quantity_plus_button.pressed.connect(func() -> void: _set_quantity(quantity + 1))
	quantity_row.add_child(quantity_plus_button)

	quantity_max_button = Button.new()
	quantity_max_button.text = "最大"
	quantity_max_button.tooltip_text = "设为当前可交易最大数量"
	quantity_max_button.custom_minimum_size = Vector2(52, 28)
	UI_ART.apply_button(quantity_max_button)
	quantity_max_button.pressed.connect(func() -> void: _set_quantity(_max_quantity_for_selected()))
	quantity_row.add_child(quantity_max_button)

	total_label = PK.label("请选择物品", 14, PK.GOLD)
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	total_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	settle_v.add_child(total_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	settle_v.add_child(actions)

	primary_button = Button.new()
	primary_button.text = "购买"
	primary_button.custom_minimum_size = Vector2(0, 36)
	primary_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(primary_button)
	primary_button.pressed.connect(_confirm_selected)
	actions.add_child(primary_button)

	repair_all_button = Button.new()
	repair_all_button.text = "全部修理"
	repair_all_button.tooltip_text = "修理背包中所有受损装备"
	repair_all_button.custom_minimum_size = Vector2(96, 36)
	UI_ART.apply_button(repair_all_button)
	repair_all_button.pressed.connect(_execute_repair_all)
	actions.add_child(repair_all_button)

	var close_button := Button.new()
	close_button.text = "离开"
	close_button.custom_minimum_size = Vector2(78, 36)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	UI_ART.apply_button(close_button)
	close_button.pressed.connect(close_panel)
	settle_v.add_child(close_button)

	_build_confirmation_overlay()

# ── 货架行 ──────────────────────────────────────────────
func _clear_rows() -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	_row_cards.clear()

func _add_trade_row(item_id: String) -> void:
	var index := item_ids.size() - 1
	var item := GameData.get_item(item_id)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 60)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", _row_style(false))
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select_item(index)
	)
	card.mouse_entered.connect(func() -> void:
		if index != selected_item_index:
			card.add_theme_stylebox_override("panel", _row_style(false, true))
	)
	card.mouse_exited.connect(func() -> void:
		if index != selected_item_index:
			card.add_theme_stylebox_override("panel", _row_style(false))
	)
	_list_box.add_child(card)
	_row_cards.append(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	row.add_child(PK.item_icon_box(item_id, item, 40))

	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)

	var rarity := str(item.get("rarity", ""))
	var name_color := PK.TEXT
	if not rarity.is_empty():
		name_color = PK.quality_color(rarity)
	text_box.add_child(PK.label(str(item.get("name", item_id)), 15, name_color))

	var meta := _row_meta(item_id, item)
	text_box.add_child(PK.label(str(meta.get("sub", "")), 11, PK.TEXT_DIM))

	var value_box := VBoxContainer.new()
	value_box.add_theme_constant_override("separation", 0)
	value_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(value_box)
	var value_label := PK.label(str(meta.get("value", "")), 14, PK.GOLD_BRIGHT)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_box.add_child(value_label)
	var hint_label := PK.label(str(meta.get("hint", "")), 11, PK.TEXT_FAINT)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_box.add_child(hint_label)

func _row_style(selected: bool, hover: bool = false) -> StyleBoxFlat:
	if selected:
		return PK.flat(PK.ROW_SELECTED, PK.GOLD, 6, 2, Vector4(8, 5, 8, 5))
	if hover:
		return PK.flat(PK.ROW_HOVER, Color(0.560, 0.470, 0.310, 0.60), 6, 1, Vector4(8, 5, 8, 5))
	return PK.flat(PK.PAPER_2, Color(0.560, 0.470, 0.310, 0.22), 6, 1, Vector4(8, 5, 8, 5))

func _update_row_styles() -> void:
	for i in range(_row_cards.size()):
		var card: Variant = _row_cards[i]
		if card == null or not is_instance_valid(card):
			continue
		card.add_theme_stylebox_override("panel", _row_style(i == selected_item_index))

func _row_meta(item_id: String, item: Dictionary) -> Dictionary:
	var type_name := _type_name(str(item.get("type", "")))
	var rarity := str(item.get("rarity", ""))
	if not rarity.is_empty():
		type_name = "%s · %s" % [type_name, PK.quality_name(rarity)]
	if shop_mode == MODE_SELL:
		var count := int(GameState.inventory.get(item_id, 0))
		var blocked := " · 已装备" if _is_item_equipped(item_id) else ""
		return {"sub": "%s · 持有 %d%s" % [type_name, count, blocked], "value": "卖 %d 两" % _sell_price(item_id), "hint": "回收价"}
	if shop_mode == MODE_BUYBACK:
		var stock := int(buyback_stock.get(item_id, 0))
		return {"sub": "%s · 回购 %d 件" % [type_name, stock], "value": "%d 两" % _buyback_price(item_id), "hint": "回购价"}
	if shop_mode == MODE_REPAIR:
		return {
			"sub": "%s · 耐久 %d/%d" % [type_name, GameState.get_equipment_durability(item_id), GameState.EQUIPMENT_DURABILITY_MAX],
			"value": "修 %d 两" % _repair_price(item_id),
			"hint": GameState.get_equipment_condition_label(item_id)
		}
	var price := _buy_price(item_id)
	var base_price := _base_item_price(item_id)
	var hint := "平价"
	if base_price > 0 and price < base_price:
		var diff_pct := int(round((1.0 - float(price) / float(base_price)) * 100.0))
		hint = "行情跌 %d%%" % diff_pct
	elif base_price > 0 and price > base_price:
		var diff_pct := int(round((float(price) / float(base_price) - 1.0) * 100.0))
		hint = "行情涨 %d%%" % diff_pct
	return {"sub": type_name, "value": "%d 两" % price, "hint": hint}

func _show_empty_list(glyph_text: String, text_value: String, hint: String) -> void:
	var empty := PK.empty_state(glyph_text, text_value, hint)
	empty.custom_minimum_size = Vector2(0, 300)
	_list_box.add_child(empty)

func _build_confirmation_overlay() -> void:
	var overlay := ColorRect.new()
	confirm_overlay = overlay
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.025, 0.018, 0.012, 0.58)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 120
	overlay.hide()
	add_child(overlay)

	var card := PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE, 0)
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -230
	card.offset_top = -115
	card.offset_right = 230
	card.offset_bottom = 115
	card.add_theme_stylebox_override("panel", _panel_style())
	overlay.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	confirm_title_label = Label.new()
	confirm_title_label.text = "确认交易"
	UI_ART.apply_title(confirm_title_label)
	box.add_child(confirm_title_label)

	confirm_body_label = Label.new()
	confirm_body_label.custom_minimum_size = Vector2(410, 108)
	confirm_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI_ART.apply_body_label(confirm_body_label, 17)
	box.add_child(confirm_body_label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)

	var cancel_button := Button.new()
	cancel_button.text = "取消"
	UI_ART.apply_button(cancel_button)
	cancel_button.pressed.connect(_hide_transaction_confirmation)
	actions.add_child(cancel_button)

	confirm_accept_button = Button.new()
	confirm_accept_button.text = "确认交易"
	UI_ART.apply_button(confirm_accept_button)
	confirm_accept_button.pressed.connect(_confirm_pending_transaction)
	actions.add_child(confirm_accept_button)

func _refresh() -> void:
	if _list_box == null:
		return
	_clear_rows()
	item_ids.clear()
	selected_item_id = ""
	selected_item_index = -1
	quantity = 1
	if title_label != null:
		title_label.text = _shop_title()
	_update_money_label()
	_update_market_tip_label()
	if shop_mode == MODE_REPAIR and not _can_repair_shop():
		shop_mode = MODE_BUY
	_update_mode_buttons()
	if shop_mode == MODE_SELL:
		_refresh_sell_items()
	elif shop_mode == MODE_BUYBACK:
		_refresh_buyback_items()
	elif shop_mode == MODE_REPAIR:
		_refresh_repair_items()
	else:
		_refresh_buy_items()
	if shop_mode == MODE_BUYBACK and item_ids.is_empty():
		details.text = "暂无可回购物品。"
		_show_empty_list("匣", "回购置物还空着", "把不用的东西卖给他，日后还能原价买回")
	elif shop_mode == MODE_REPAIR and item_ids.is_empty():
		details.text = "没有需要修理的装备。"
		_show_empty_list("钉", "行头都还完好", "等你把兵刃磨钝了，再来找铁匠")
	elif item_ids.is_empty():
		details.text = "空空如也。"
		_show_empty_list("架", "货架空着", "换个人问问，或去别处转转")
	else:
		details.text = "选择物品查看详情。"
	if item_preview != null:
		item_preview.texture = null
	_update_transaction_controls()

func _refresh_buy_items() -> void:
	var sell_items: Array = npc_data.get("sell_items", [])
	for item_id in _sorted_buy_item_ids(sell_items):
		var item := GameData.get_item(item_id)
		var price := _buy_price(item_id)
		var base_price := _base_item_price(item_id)
		item_ids.append(item_id)
		_add_trade_row(item_id)

func _refresh_sell_items() -> void:
	for item_id in _sorted_trade_item_ids(GameState.inventory.keys(), MODE_SELL):
		var count := int(GameState.inventory.get(item_id, 0))
		if count <= 0:
			continue
		var item := GameData.get_item(item_id)
		item_ids.append(item_id)
		_add_trade_row(item_id)

func _refresh_buyback_items() -> void:
	for item_id in _sorted_trade_item_ids(buyback_stock.keys(), MODE_BUYBACK):
		var count := int(buyback_stock.get(item_id, 0))
		if count <= 0:
			continue
		var item := GameData.get_item(item_id)
		item_ids.append(item_id)
		_add_trade_row(item_id)

func _refresh_repair_items() -> void:
	for item_id in _sorted_trade_item_ids(GameState.inventory.keys(), MODE_REPAIR):
		if not GameState.is_equipment_item(item_id):
			continue
		var repair_cost := _repair_price(item_id)
		if repair_cost <= 0:
			continue
		var item := GameData.get_item(item_id)
		item_ids.append(item_id)
		_add_trade_row(item_id)

func _select_item(index: int) -> void:
	if index < 0 or index >= item_ids.size():
		return
	var item_id := item_ids[index]
	var item := GameData.get_item(item_id)
	selected_item_id = item_id
	selected_item_index = index
	quantity = clampi(quantity, 1, maxi(1, _max_quantity_for(item_id)))
	if shop_mode == MODE_SELL:
		details.text = _sell_item_detail(item_id, item)
	elif shop_mode == MODE_BUYBACK:
		details.text = _buyback_item_detail(item_id, item)
	elif shop_mode == MODE_REPAIR:
		details.text = _repair_item_detail(item_id, item)
	else:
		details.text = _buy_item_detail(item_id, item)
	if item_preview != null:
		item_preview.texture = _load_item_icon(item_id)
	_update_preview_header(item_id, item)
	_update_row_styles()
	_update_transaction_controls()

func _confirm_selected() -> void:
	_open_transaction_confirmation()

func _buy_selected() -> void:
	var index := selected_item_index
	if index < 0:
		return
	if index >= 0 and index < item_ids.size():
		var item_id := item_ids[index]
		var buy_count := clampi(quantity, 1, maxi(1, _max_quantity_for(item_id)))
		_execute_buy(item_id, buy_count)

func _sell_selected() -> void:
	var index := selected_item_index
	if index < 0:
		return
	if index >= 0 and index < item_ids.size():
		var item_id := item_ids[index]
		var sell_count := clampi(quantity, 1, maxi(1, _max_quantity_for(item_id)))
		_execute_sell(item_id, sell_count)

func _buyback_selected() -> void:
	var index := selected_item_index
	if index < 0:
		return
	if index >= 0 and index < item_ids.size():
		var item_id := item_ids[index]
		var buyback_count := clampi(quantity, 1, maxi(1, _max_quantity_for(item_id)))
		_execute_buyback(item_id, buyback_count)

func _set_shop_mode(next_mode: String) -> void:
	if next_mode == MODE_REPAIR and not _can_repair_shop():
		return
	if shop_mode == next_mode:
		return
	_hide_transaction_confirmation()
	shop_mode = next_mode
	_refresh()

func _shop_title() -> String:
	var shop_name := str(npc_data.get("shop_name", "商店"))
	var keeper := str(npc_data.get("name", "掌柜"))
	if shop_name.is_empty() or shop_name == "商店":
		return "%s的铺子" % keeper
	return "%s · %s" % [shop_name, keeper]

func _update_money_label() -> void:
	if money_label == null:
		return
	money_label.text = "银两：%d    行情：%s" % [int(GameState.player.get("money", 0)), _shop_market_summary()]

func _update_market_tip_label() -> void:
	if market_tip_label == null:
		return
	var tip := _shop_market_tip_text()
	market_tip_label.text = tip
	market_tip_label.visible = not tip.is_empty()

func _update_mode_buttons() -> void:
	var tab_pairs := [
		[buy_mode_button, MODE_BUY],
		[sell_mode_button, MODE_SELL],
		[buyback_mode_button, MODE_BUYBACK]
	]
	for pair in tab_pairs:
		var button := pair[0] as Button
		if button != null:
			button.button_pressed = shop_mode == str(pair[1])
	if repair_mode_button != null:
		var can_repair := _can_repair_shop()
		repair_mode_button.visible = can_repair
		repair_mode_button.button_pressed = shop_mode == MODE_REPAIR
		repair_mode_button.disabled = false
	_update_transaction_controls()

func _set_quantity(next_quantity: int) -> void:
	quantity = clampi(next_quantity, 1, maxi(1, _max_quantity_for_selected()))
	_update_transaction_controls()

func _max_quantity_for_selected() -> int:
	if selected_item_id.is_empty():
		return 1
	return _max_quantity_for(selected_item_id)

func _max_quantity_for(item_id: String) -> int:
	if item_id.is_empty():
		return 1
	if shop_mode == MODE_SELL:
		if _is_item_equipped(item_id):
			return 0
		return maxi(0, int(GameState.inventory.get(item_id, 0)))
	if shop_mode == MODE_BUYBACK:
		var stock := maxi(0, int(buyback_stock.get(item_id, 0)))
		var buyback_price := _buyback_price(item_id)
		if buyback_price <= 0:
			return stock
		return mini(stock, int(GameState.player.get("money", 0)) / buyback_price)
	if shop_mode == MODE_REPAIR:
		var repair_price := _repair_price(item_id)
		if repair_price <= 0:
			return 0
		return 1 if int(GameState.player.get("money", 0)) >= repair_price else 0
	var price := _buy_price(item_id)
	if price <= 0:
		return 99
	return clampi(int(GameState.player.get("money", 0)) / price, 0, 99)

func _update_transaction_controls() -> void:
	var has_selection := not selected_item_id.is_empty()
	var max_quantity := _max_quantity_for_selected()
	var can_trade := has_selection and max_quantity > 0
	quantity = clampi(quantity, 1, maxi(1, max_quantity))
	if quantity_label != null:
		quantity_label.text = str(quantity)
	if quantity_minus_button != null:
		quantity_minus_button.disabled = not can_trade or quantity <= 1
	if quantity_plus_button != null:
		quantity_plus_button.disabled = not can_trade or quantity >= max_quantity
	if quantity_max_button != null:
		quantity_max_button.disabled = not can_trade or max_quantity <= 1
	if primary_button != null:
		primary_button.disabled = not can_trade
		var verb := _trade_verb()
		primary_button.text = "%s x%d" % [verb, quantity] if can_trade else verb
	if repair_all_button != null:
		var repair_all_cost := _repair_all_price()
		repair_all_button.visible = shop_mode == MODE_REPAIR
		repair_all_button.disabled = shop_mode != MODE_REPAIR or repair_all_cost <= 0 or int(GameState.player.get("money", 0)) < repair_all_cost
		repair_all_button.text = "全部修理 %d两" % repair_all_cost if repair_all_cost > 0 else "全部修理"
	if total_label != null:
		total_label.text = _transaction_summary(selected_item_id, quantity, max_quantity)

func _transaction_summary(item_id: String, count: int, max_quantity: int) -> String:
	if item_id.is_empty():
		return "请选择物品"
	if max_quantity <= 0:
		if shop_mode == MODE_SELL and _is_item_equipped(item_id):
			return "已装备，不能出售"
		if shop_mode == MODE_REPAIR:
			return "无需修理或银两不足"
		if shop_mode == MODE_BUY or shop_mode == MODE_BUYBACK:
			return "银两不足"
		return "暂无可交易数量"
	var unit_price := _unit_price_for_mode(item_id)
	var verb := "收入" if shop_mode == MODE_SELL else "合计"
	if shop_mode == MODE_REPAIR:
		verb = "修理费"
	return "%s：%d 两" % [verb, unit_price * count]

func _trade_verb() -> String:
	if shop_mode == MODE_SELL:
		return "卖出"
	if shop_mode == MODE_BUYBACK:
		return "回购"
	if shop_mode == MODE_REPAIR:
		return "修理"
	return "购买"

func _unit_price_for_mode(item_id: String) -> int:
	if shop_mode == MODE_SELL:
		return _sell_price(item_id)
	if shop_mode == MODE_BUYBACK:
		return _buyback_price(item_id)
	if shop_mode == MODE_REPAIR:
		return _repair_price(item_id)
	return _buy_price(item_id)

func _execute_buy(item_id: String, count: int) -> void:
	if GameState.buy_item(item_id, count, _buy_price(item_id)):
		_refresh()

func _execute_sell(item_id: String, count: int) -> void:
	var price := _sell_price(item_id)
	if GameState.sell_item(item_id, count, price):
		_add_buyback_stock(item_id, count, price)
		_refresh()

func _execute_buyback(item_id: String, count: int) -> void:
	var price := _buyback_price(item_id)
	if GameState.buy_item(item_id, count, price):
		_remove_buyback_stock(item_id, count)
		_refresh()

func _execute_repair(item_id: String) -> void:
	var price := _repair_price(item_id)
	if GameState.repair_equipment(item_id, price):
		_refresh()

func _execute_repair_all() -> void:
	var item_ids := _repairable_item_ids()
	if item_ids.is_empty():
		return
	if GameState.repair_all_equipment(item_ids):
		_refresh()

func _open_transaction_confirmation() -> void:
	var index := selected_item_index
	if index < 0:
		return
	if index < 0 or index >= item_ids.size():
		return
	var item_id := item_ids[index]
	var max_quantity := _max_quantity_for(item_id)
	if max_quantity <= 0:
		return
	var tx_count := clampi(quantity, 1, max_quantity)
	var unit_price := _unit_price_for_mode(item_id)
	pending_transaction = {
		"mode": shop_mode,
		"item_id": item_id,
		"count": tx_count,
		"unit_price": unit_price
	}
	var item := GameData.get_item(item_id)
	var verb := _trade_verb()
	var total_word := "收入" if shop_mode == MODE_SELL else "合计"
	if shop_mode == MODE_REPAIR:
		total_word = "修理费"
	if confirm_title_label != null:
		confirm_title_label.text = "确认%s" % verb
	if confirm_body_label != null:
		if shop_mode == MODE_REPAIR:
			confirm_body_label.text = "%s %s\n当前耐久：%d/%d\n%s：%d 两\n当前银两：%d" % [
				verb,
				str(item.get("name", item_id)),
				GameState.get_equipment_durability(item_id),
				GameState.EQUIPMENT_DURABILITY_MAX,
				total_word,
				unit_price,
				int(GameState.player.get("money", 0))
			]
		else:
			confirm_body_label.text = "%s %s x%d\n单价：%d 两\n%s：%d 两\n当前银两：%d" % [
				verb,
				str(item.get("name", item_id)),
				tx_count,
				unit_price,
				total_word,
				unit_price * tx_count,
				int(GameState.player.get("money", 0))
			]
	if confirm_accept_button != null:
		confirm_accept_button.text = "确认%s" % verb
	if confirm_overlay != null:
		confirm_overlay.show()

func _confirm_pending_transaction() -> void:
	if pending_transaction.is_empty():
		return
	var tx := pending_transaction.duplicate(true)
	_hide_transaction_confirmation()
	var mode := str(tx.get("mode", MODE_BUY))
	var item_id := str(tx.get("item_id", ""))
	var tx_count := int(tx.get("count", 1))
	if item_id.is_empty() or tx_count <= 0:
		return
	match mode:
		MODE_SELL:
			_execute_sell(item_id, tx_count)
		MODE_BUYBACK:
			_execute_buyback(item_id, tx_count)
		MODE_REPAIR:
			_execute_repair(item_id)
		_:
			_execute_buy(item_id, tx_count)

func _hide_transaction_confirmation() -> void:
	pending_transaction.clear()
	if confirm_overlay != null:
		confirm_overlay.hide()

func _buy_price(item_id: String) -> int:
	var base_price := _base_item_price(item_id)
	if base_price <= 0:
		return 0
	var factor := _combined_buy_price_factor(item_id) * _dynamic_market_factor(item_id)
	return maxi(1, int(roundf(float(base_price) * factor)))

func _base_item_price(item_id: String) -> int:
	var item := GameData.get_item(item_id)
	if item.is_empty():
		return 0
	return int(item.get("price", 0))

func _sell_price(item_id: String) -> int:
	var base_price := GameState.get_item_sell_price(item_id)
	if base_price <= 0:
		return 0
	var factor := _region_sell_price_factor(item_id) * _dynamic_market_factor(item_id)
	return maxi(1, int(roundf(float(base_price) * factor)))

func _buyback_price(item_id: String) -> int:
	if buyback_prices.has(item_id):
		return int(buyback_prices.get(item_id, 0))
	return _sell_price(item_id)

func _repair_price(item_id: String) -> int:
	return GameState.get_equipment_repair_cost(item_id)

func _repair_all_price() -> int:
	return GameState.get_all_equipment_repair_cost(_repairable_item_ids())

func _repairable_item_ids() -> Array[String]:
	return GameState.get_repairable_equipment_item_ids()

func _add_buyback_stock(item_id: String, count: int, price: int) -> void:
	if item_id.is_empty() or count <= 0:
		return
	buyback_stock[item_id] = int(buyback_stock.get(item_id, 0)) + count
	buyback_prices[item_id] = price

func _remove_buyback_stock(item_id: String, count: int) -> void:
	if item_id.is_empty() or count <= 0:
		return
	buyback_stock[item_id] = int(buyback_stock.get(item_id, 0)) - count
	if int(buyback_stock.get(item_id, 0)) <= 0:
		buyback_stock.erase(item_id)
		buyback_prices.erase(item_id)

func _sorted_buy_item_ids(raw_ids: Array) -> Array[String]:
	return _sorted_trade_item_ids(raw_ids, MODE_BUY)

func _sorted_trade_item_ids(raw_ids: Array, mode: String) -> Array[String]:
	var entries: Array[Dictionary] = []
	for raw_id in raw_ids:
		var item_id := str(raw_id)
		var entry := _item_sort_entry(item_id, mode)
		if entry.is_empty():
			continue
		entries.append(entry)
	entries.sort_custom(Callable(self, "_compare_item_sort_entries"))
	var sorted_ids: Array[String] = []
	for entry in entries:
		sorted_ids.append(str(entry.get("item_id", "")))
	return sorted_ids

func _item_sort_entry(item_id: String, mode: String) -> Dictionary:
	var item := GameData.get_item(item_id)
	if item.is_empty():
		return {}
	return {
		"item_id": item_id,
		"name": str(item.get("name", item_id)),
		"type_rank": _item_type_rank(str(item.get("type", ""))),
		"unit_price": _sort_price_for_mode(item_id, mode),
		"equipped_rank": 1 if mode == MODE_SELL and _is_item_equipped(item_id) else 0
	}

func _compare_item_sort_entries(a: Dictionary, b: Dictionary) -> bool:
	var equipped_a := int(a.get("equipped_rank", 0))
	var equipped_b := int(b.get("equipped_rank", 0))
	if equipped_a != equipped_b:
		return equipped_a < equipped_b
	var type_a := int(a.get("type_rank", 99))
	var type_b := int(b.get("type_rank", 99))
	if type_a != type_b:
		return type_a < type_b
	var price_a := int(a.get("unit_price", 0))
	var price_b := int(b.get("unit_price", 0))
	if price_a != price_b:
		return price_a < price_b
	var name_a := str(a.get("name", ""))
	var name_b := str(b.get("name", ""))
	if name_a != name_b:
		return name_a < name_b
	return str(a.get("item_id", "")) < str(b.get("item_id", ""))

func _item_type_rank(item_type: String) -> int:
	return int(ITEM_TYPE_ORDER.get(item_type, 99))

func _sort_price_for_mode(item_id: String, mode: String) -> int:
	if mode == MODE_SELL:
		return _sell_price(item_id)
	if mode == MODE_BUYBACK:
		return _buyback_price(item_id)
	if mode == MODE_REPAIR:
		return _repair_price(item_id)
	return _buy_price(item_id)

func _shop_type() -> String:
	var direct_id := str(npc_data.get("shop_id", ""))
	if not direct_id.is_empty():
		return direct_id
	return str(npc_data.get("shop_type", ""))

func _can_repair_shop() -> bool:
	return _shop_type() == "blacksmith"

func _region_id() -> String:
	return str(npc_data.get("region_id", ""))

func _region_market() -> Dictionary:
	var region_id := _region_id()
	if region_id.is_empty():
		return {}
	return GameData.get_region_market(region_id)

func _shop_buy_price_factor() -> float:
	var factor := float(SHOP_BUY_PRICE_FACTORS.get(_shop_type(), 1.0))
	return clampf(factor, SHOP_BUY_PRICE_MIN_FACTOR, 1.0)

func _combined_buy_price_factor(item_id: String) -> float:
	var factor := clampf(_shop_buy_price_factor() * _region_buy_price_factor(item_id) * _trade_reputation_buy_factor(), MARKET_PRICE_MIN_FACTOR, MARKET_PRICE_MAX_FACTOR)
	return factor * (1.0 - _reputation_buy_discount())

func _region_buy_price_factor(item_id: String) -> float:
	return _region_price_factor(item_id, "buy_factor")

func _region_sell_price_factor(item_id: String) -> float:
	return _region_price_factor(item_id, "sell_factor")

func _region_price_factor(item_id: String, base_factor_key: String) -> float:
	var market := _region_market()
	if market.is_empty():
		return 1.0
	var factor := float(market.get(base_factor_key, 1.0))
	var shop_factors: Variant = market.get("shop_factors", {})
	if typeof(shop_factors) == TYPE_DICTIONARY:
		factor *= float(shop_factors.get(_shop_type(), 1.0))
	var item_factors: Variant = market.get("item_factors", {})
	if typeof(item_factors) == TYPE_DICTIONARY:
		factor *= float(item_factors.get(item_id, 1.0))
	return clampf(factor, MARKET_PRICE_MIN_FACTOR, MARKET_PRICE_MAX_FACTOR)

func _shop_discount_label() -> String:
	var factor := _shop_buy_price_factor()
	if factor >= 0.999:
		return "原价"
	return _format_discount_factor(factor)

func _shop_market_summary() -> String:
	var market := _region_market()
	var label := str(market.get("label", ""))
	var shop_label := _shop_discount_label()
	var reputation_label := _trade_reputation_market_label()
	var faction_label := _reputation_discount_label()
	if label.is_empty():
		return "%s%s%s" % [shop_label, reputation_label, faction_label]
	return "%s · 本店%s%s%s" % [label, shop_label, reputation_label, faction_label]

func _reputation_system() -> Node:
	if SystemManager == null:
		return null
	return SystemManager.get_system("reputation")

## 动态行情系统（供需/时令/事件）。未注册时返回 null，价格因子回落 1.0。
func _dynamic_market_system() -> Node:
	if SystemManager == null:
		return null
	return SystemManager.get_system("dynamic_market")

func _dynamic_market_factor(item_id: String) -> float:
	var sys := _dynamic_market_system()
	if sys == null or not sys.has_method("get_price_factor"):
		return 1.0
	var item_type := str(GameData.get_item(item_id).get("type", ""))
	return clampf(float(sys.call("get_price_factor", _region_id(), item_id, item_type)), 0.6, 1.6)

func _dynamic_market_reason(item_id: String) -> String:
	var sys := _dynamic_market_system()
	if sys == null or not sys.has_method("get_factor_reason"):
		return ""
	var item_type := str(GameData.get_item(item_id).get("type", ""))
	return str(sys.call("get_factor_reason", _region_id(), item_id, item_type))

func _dynamic_market_event_names() -> String:
	var sys := _dynamic_market_system()
	if sys == null or not sys.has_method("get_active_events"):
		return ""
	var parts: Array[String] = []
	var events: Array = sys.call("get_active_events")
	for raw_event in events:
		if typeof(raw_event) != TYPE_DICTIONARY:
			continue
		var event_name := str((raw_event as Dictionary).get("name", ""))
		if not event_name.is_empty():
			parts.append(event_name)
	return "、".join(parts)

## 商店声望归属：优先店铺 faction，其次玩家门派，最后当前/店铺地区。
func _reputation_faction_id() -> String:
	var rep := _reputation_system()
	if rep == null or not rep.has_method("has_faction"):
		return ""
	var direct := str(npc_data.get("faction", ""))
	if not direct.is_empty() and direct != "none":
		if bool(rep.call("has_faction", direct)):
			return direct
		var normalized := GameData.normalize_faction_id(direct)
		if bool(rep.call("has_faction", normalized)):
			return normalized
	var player_faction := str(GameState.player.get("faction", "none"))
	if not player_faction.is_empty() and player_faction != "none" and bool(rep.call("has_faction", player_faction)):
		return player_faction
	var region_key := _region_reputation_key()
	if not region_key.is_empty() and bool(rep.call("has_faction", region_key)):
		return region_key
	return ""

func _region_reputation_key() -> String:
	var rep := _reputation_system()
	if rep == null or not rep.has_method("has_faction"):
		return ""
	var candidates: Array[String] = [_region_id(), GameState.current_region_id]
	for raw_region in candidates:
		var region_id := str(raw_region)
		if region_id.is_empty():
			continue
		if bool(rep.call("has_faction", region_id)):
			return region_id
		var suffixes := ["_sect", "_valley", "_inn", "_pavilion"]
		for suffix in suffixes:
			if region_id.ends_with(suffix):
				var base := region_id.substr(0, region_id.length() - suffix.length())
				if bool(rep.call("has_faction", base)):
					return base
	return ""

func _reputation_buy_discount() -> float:
	var rep := _reputation_system()
	if rep == null or not rep.has_method("get_discount"):
		return 0.0
	var faction_id := _reputation_faction_id()
	if faction_id.is_empty():
		return 0.0
	return clampf(float(rep.call("get_discount", faction_id)), 0.0, 0.8)

func _reputation_discount_label() -> String:
	var discount := _reputation_buy_discount()
	if discount <= 0.0:
		return ""
	return " · 声望折扣 %d%%" % int(roundf(discount * 100.0))

func _trade_reputation_buy_factor() -> float:
	var discount := minf(TRADE_REPUTATION_BUY_DISCOUNT_MAX, float(maxi(0, GameState.trade_reputation)) * TRADE_REPUTATION_BUY_DISCOUNT_PER_POINT)
	return 1.0 - discount

func _trade_reputation_market_label() -> String:
	if GameState.trade_reputation <= 0:
		return ""
	var discount := 1.0 - _trade_reputation_buy_factor()
	if discount <= 0.0:
		return " · 商誉%s" % GameState.get_trade_reputation_title()
	return " · 商誉%s再减%.0f%%" % [GameState.get_trade_reputation_title(), discount * 100.0]

func _item_buy_market_label(item_id: String) -> String:
	var market := _region_market()
	var label := str(market.get("label", ""))
	var factor_label := _format_discount_factor(_combined_buy_price_factor(item_id))
	if label.is_empty():
		return factor_label
	return "%s · %s" % [label, factor_label]

func _shop_market_tip_text() -> String:
	var base := _base_market_tip_text()
	var event_names := _dynamic_market_event_names()
	if event_names.is_empty():
		return base
	if base.is_empty():
		return "市面风声：%s，货价随之起伏。" % event_names
	return "%s 市面风声：%s。" % [base, event_names]

func _base_market_tip_text() -> String:
	var region_id := _region_id()
	var market := _region_market()
	if region_id.is_empty() or market.is_empty():
		return ""
	var market_label := str(market.get("label", "本地行情"))
	var feature := _market_feature_item(market)
	if feature.is_empty():
		return "%s：本地价格平稳。" % market_label
	var item_id := str(feature.get("item_id", ""))
	var item := GameData.get_item(item_id)
	if item.is_empty():
		return "%s：本地价格平稳。" % market_label
	var item_name := str(item.get("name", item_id))
	var factor := float(feature.get("factor", 1.0))
	var trend := "低于常价" if factor < 1.0 else "高于常价"
	var target_text := ""
	var target_region_id := _market_clue_target_region(region_id)
	if not target_region_id.is_empty():
		var target_region := GameData.get_region(target_region_id)
		if not target_region.is_empty():
			target_text = "，可去%s询价" % str(target_region.get("name", target_region_id))
	return "%s：%s%s（%s）%s。" % [
		market_label,
		item_name,
		trend,
		_format_discount_factor(factor),
		target_text
	]

func _record_shop_market_clue() -> void:
	var region_id := _region_id()
	var market := _region_market()
	if region_id.is_empty() or market.is_empty():
		return
	var feature := _market_feature_item(market)
	if feature.is_empty():
		return
	var item_id := str(feature.get("item_id", ""))
	var item := GameData.get_item(item_id)
	if item.is_empty():
		return
	var region := GameData.get_region(region_id)
	var region_name := str(region.get("name", npc_data.get("region_name", region_id)))
	var item_name := str(item.get("name", item_id))
	var factor := float(feature.get("factor", 1.0))
	var condition := "货足价低" if factor < 1.0 else "稀缺价高"
	var target_region_id := _market_clue_target_region(region_id)
	var target_phrase := ""
	if not target_region_id.is_empty():
		var target_region := GameData.get_region(target_region_id)
		if not target_region.is_empty():
			target_phrase = "，去%s再问价也许有赚头" % str(target_region.get("name", target_region_id))
	var title := "%s货价风声" % region_name
	var description := "%s的掌柜说，%s一带%s%s%s。" % [
		str(npc_data.get("shop_name", "铺子")),
		region_name,
		item_name,
		condition,
		target_phrase
	]
	var clue_id := "market_%s_%s" % [region_id, item_id]
	GameState.record_adventure_clue(clue_id, title, description, region_id, "market", target_region_id)
	GameState.append_world_event("market", title, description, region_id, 2)

func _market_feature_item(market: Dictionary) -> Dictionary:
	var item_factors: Variant = market.get("item_factors", {})
	if typeof(item_factors) != TYPE_DICTIONARY:
		return {}
	var best_item_id := ""
	var best_factor := 1.0
	var best_delta := 0.0
	for raw_item_id in item_factors.keys():
		var item_id := str(raw_item_id)
		var factor := float(item_factors[raw_item_id])
		var delta := absf(1.0 - factor)
		if delta <= best_delta:
			continue
		best_delta = delta
		best_item_id = item_id
		best_factor = factor
	if best_item_id.is_empty() or best_delta < 0.05:
		return {}
	return {
		"item_id": best_item_id,
		"factor": best_factor
	}

func _market_clue_target_region(region_id: String) -> String:
	var region := GameData.get_region(region_id)
	if region.is_empty():
		return ""
	var parent_id := str(region.get("parent", ""))
	if not parent_id.is_empty() and parent_id != region_id and not GameData.get_region(parent_id).is_empty():
		return parent_id
	var neighbors := GameData.get_neighbor_regions(region_id, 1)
	if neighbors.is_empty():
		return ""
	var neighbor: Dictionary = neighbors[0] as Dictionary
	return str(neighbor.get("id", ""))

func _format_discount_factor(factor: float) -> String:
	var zhe := factor * 10.0
	if absf(zhe - roundf(zhe)) < 0.01:
		return "%d折" % int(roundf(zhe))
	return "%.1f折" % zhe

func _buy_price_label(price: int, base_price: int) -> String:
	if base_price > 0 and price != base_price:
		return "%d两（原%d）" % [price, base_price]
	return "%d两" % price

func _on_player_changed(_player: Dictionary) -> void:
	if visible:
		_refresh()

func _on_inventory_changed(_inventory: Dictionary) -> void:
	if visible:
		_refresh()



func _panel_style() -> StyleBox:
	return UI_ART.panel_texture_style(Vector4(16, 14, 16, 14))

func _slot_style() -> StyleBox:
	return UI_ART.slot_texture_style()

func _load_item_icon(item_id: String) -> Texture2D:
	var path := GameData.get_item_icon_path(item_id)
	if path.is_empty():
		return null
	return GameData.load_texture(path)

func _format_effects(item: Dictionary) -> String:
	var effects: Dictionary = item.get("effects", {})
	var parts: Array[String] = []
	if effects.has("hp"):
		parts.append("气血 %+d" % int(effects["hp"]))
	if effects.has("mp"):
		parts.append("内力 %+d" % int(effects["mp"]))
	if effects.has("attack"):
		parts.append("攻击 %+d" % int(effects["attack"]))
	if effects.has("defense"):
		parts.append("防御 %+d" % int(effects["defense"]))
	if effects.has("pot"):
		parts.append("潜能 %+d" % int(effects["pot"]))
	if parts.is_empty():
		return "效果：无"
	return "效果：%s" % "，".join(parts)

func _sell_item_label(item_id: String, item: Dictionary, count: int) -> String:
	var equipped := "  已装备" if _is_item_equipped(item_id) else ""
	return "%s x%d  卖%d两%s" % [str(item.get("name", item_id)), count, _sell_price(item_id), equipped]

func _buyback_item_label(item_id: String, item: Dictionary, count: int) -> String:
	return "%s x%d  回购%d两" % [str(item.get("name", item_id)), count, _buyback_price(item_id)]

func _repair_item_label(item_id: String, item: Dictionary, repair_cost: int) -> String:
	var equipped := "  已装备" if _is_item_equipped(item_id) else ""
	return "%s  耐久%d/%d  修%d两%s" % [
		str(item.get("name", item_id)),
		GameState.get_equipment_durability(item_id),
		GameState.EQUIPMENT_DURABILITY_MAX,
		repair_cost,
		equipped
	]

func _sell_item_detail(item_id: String, item: Dictionary) -> String:
	var blocked := "\n已装备，不能出售" if _is_item_equipped(item_id) else ""
	var base_price := GameState.get_item_sell_price(item_id)
	var price := _sell_price(item_id)
	var sell_factor := _region_sell_price_factor(item_id)
	var market_line := "\n本地回收行情：%s" % _format_discount_factor(sell_factor)
	if price != base_price:
		var trend := "高于常价" if sell_factor > 1.0 else "低于常价"
		market_line = "\n行情 %s（%s），卖价 %s。" % [trend, _format_discount_factor(sell_factor), "划算" if sell_factor > 1.0 else "亏了"]
	var reason := _dynamic_market_reason(item_id)
	var reason_line := "" if reason.is_empty() else "\n行情缘由：%s。" % reason
	return "%s\n%s\n类型：%s    出售价：%d 两\n%s%s%s%s" % [
		str(item.get("name", item_id)),
		str(item.get("description", "")),
		_type_name(str(item.get("type", ""))),
		price,
		_format_effects(item),
		market_line,
		reason_line,
		blocked
	]

func _buy_item_detail(item_id: String, item: Dictionary) -> String:
	var price := _buy_price(item_id)
	var base_price := _base_item_price(item_id)
	var market_line := "\n本地行情：%s" % _item_buy_market_label(item_id)
	if base_price > 0 and price < base_price:
		market_line = "\n行情 %s，比常价少 %d 两，买入合算。" % [_item_buy_market_label(item_id), base_price - price]
	elif base_price > 0 and price > base_price:
		market_line = "\n行情 %s，比常价多 %d 两，不妨压价。" % [_item_buy_market_label(item_id), price - base_price]
	var reason := _dynamic_market_reason(item_id)
	var reason_line := "" if reason.is_empty() else "\n行情缘由：%s。" % reason
	return "%s\n%s\n类型：%s    价格：%s\n%s%s%s" % [
		str(item.get("name", item_id)),
		str(item.get("description", "")),
		_type_name(str(item.get("type", ""))),
		_buy_price_label(price, base_price),
		_format_effects(item),
		market_line,
		reason_line
	]

func _buyback_item_detail(item_id: String, item: Dictionary) -> String:
	return "%s\n刚刚卖出的物品，可按原出售价买回。\n类型：%s    回购价：%d 两\n%s" % [
		str(item.get("name", item_id)),
		_type_name(str(item.get("type", ""))),
		_buyback_price(item_id),
		_format_effects(item)
	]

func _repair_item_detail(item_id: String, item: Dictionary) -> String:
	var equipped := "\n当前已装备" if _is_item_equipped(item_id) else ""
	return "%s\n%s\n类型：%s    修理费：%d 两\n耐久：%d/%d（%s，加成%d%%），修理后恢复满耐久%s\n%s" % [
		str(item.get("name", item_id)),
		str(item.get("description", "")),
		_type_name(str(item.get("type", ""))),
		_repair_price(item_id),
		GameState.get_equipment_durability(item_id),
		GameState.EQUIPMENT_DURABILITY_MAX,
		GameState.get_equipment_condition_label(item_id),
		int(round(GameState.get_equipment_durability_effect_factor(item_id) * 100.0)),
		equipped,
		_format_effects(item)
	]

func _is_item_equipped(item_id: String) -> bool:
	return GameState.equipment.values().has(item_id)

func _update_preview_header(item_id: String, item: Dictionary) -> void:
	if _preview_name != null:
		_preview_name.text = str(item.get("name", item_id))
		var rarity := str(item.get("rarity", ""))
		_preview_name.add_theme_color_override("font_color", PK.quality_color(rarity) if not rarity.is_empty() else PK.TEXT)
	if _preview_meta != null:
		_preview_meta.text = str(_row_meta(item_id, item).get("sub", ""))

func _type_name(item_type: String) -> String:
	match item_type:
		"consumable": return "消耗品"
		"weapon":     return "武器"
		"armor":      return "防具"
		"accessory":  return "配饰"
		"material":   return "材料"
		"book":       return "武学秘本"
		"quest":      return "信物"
		"currency":   return "银钱"
		"treasure":   return "珍宝"
	return "物品"
