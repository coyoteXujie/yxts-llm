extends Control
## 钱庄面板 —— 展示钱袋（锭/两/文）、银钱兑换与钱庄存取。
##
## 视觉沿用 shop_panel / cultivation_panel 的水墨宣纸 + 金线风格（PanelKit + UiArt）。
## 通过 SystemManager.get_system("currency") 读取 CurrencySystem，缺失时安全降级。
## 本面板不自我注册；由协调者在 PanelManager / main.gd 中注册为 "bank"。
class_name BankPanel

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const PANEL_SIZE := Vector2(920, 620)
const MAX_AMOUNT := 100000000

var purse_label: Label
var raw_label: Label
var fee_label: Label
var bank_label: Label
var bank_raw_label: Label
var min_deposit_label: Label

var _exchange_spin: SpinBox
var _bank_spin: SpinBox
var _exchange_buttons: Array[Button] = []
var _deposit_button: Button
var _withdraw_button: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	if not EventBus.player_changed.is_connected(_on_player_changed):
		EventBus.player_changed.connect(_on_player_changed)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and visible and purse_label != null:
		_refresh()

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.SHOP)

## 与其它面板一致：同时提供 open_panel 别名
func open_panel() -> void:
	show_panel()

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

# ── 构建 ─────────────────────────────────────────────
func _build() -> void:
	var shell: Dictionary = PK.make_shell(self, PANEL_SIZE, "钱庄", "兑币 · 存取 · 生息")
	var body: VBoxContainer = shell["body"] as VBoxContainer
	body.add_theme_constant_override("separation", 12)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	body.add_child(top)
	purse_label = PK.label("钱袋：0文", 17, PK.GOLD_BRIGHT)
	top.add_child(purse_label)
	top.add_child(PK.spacer())
	raw_label = PK.label("", 12, PK.TEXT_DIM)
	top.add_child(raw_label)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)
	columns.add_child(_build_exchange_card())
	columns.add_child(_build_bank_card())

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(footer)
	var close_button := Button.new()
	close_button.text = "离开"
	close_button.custom_minimum_size = Vector2(110, 40)
	UI_ART.apply_button(close_button)
	close_button.pressed.connect(close_panel)
	footer.add_child(close_button)

func _build_exchange_card() -> Control:
	var card := PK.card(PK.PAPER_2)
	card.custom_minimum_size = Vector2(420, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.add_child(PK.section_header("银钱兑换", "按 D1 汇制"))
	box.add_child(PK.label("1 锭 = 100 两 = 100,000 文", 13, PK.TEXT_DIM))
	fee_label = PK.label("", 12, PK.TEXT_FAINT)
	fee_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(fee_label)
	box.add_child(PK.divider())

	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 8)
	box.add_child(amount_row)
	amount_row.add_child(PK.label("数量", 14, PK.TEXT_DIM))
	_exchange_spin = _make_spin(1, 1000)
	amount_row.add_child(_exchange_spin)
	var unit_hint := PK.dim_label("（按各按钮起始币种计）", 12)
	unit_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount_row.add_child(unit_hint)

	_add_exchange_button(box, "铜 → 银", "copper", "silver")
	_add_exchange_button(box, "银 → 金", "silver", "gold")
	_add_exchange_button(box, "金 → 银", "gold", "silver")
	box.add_child(PK.vspacer())
	return card

func _build_bank_card() -> Control:
	var card := PK.card(PK.PAPER_DIM)
	card.custom_minimum_size = Vector2(420, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.add_child(PK.section_header("钱庄存银", "按日生息"))

	bank_label = PK.label("0文", 24, PK.GOLD_BRIGHT)
	box.add_child(bank_label)
	bank_raw_label = PK.label("", 12, PK.TEXT_DIM)
	box.add_child(bank_raw_label)
	box.add_child(PK.divider())

	var amount_row := HBoxContainer.new()
	amount_row.add_theme_constant_override("separation", 8)
	box.add_child(amount_row)
	amount_row.add_child(PK.label("金额", 14, PK.TEXT_DIM))
	_bank_spin = _make_spin(1, 100)
	amount_row.add_child(_bank_spin)
	min_deposit_label = PK.dim_label("", 12)
	min_deposit_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount_row.add_child(min_deposit_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	_deposit_button = Button.new()
	_deposit_button.text = "存入"
	_deposit_button.custom_minimum_size = Vector2(0, 40)
	_deposit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(_deposit_button)
	_deposit_button.pressed.connect(_on_deposit)
	actions.add_child(_deposit_button)

	_withdraw_button = Button.new()
	_withdraw_button.text = "取出"
	_withdraw_button.custom_minimum_size = Vector2(0, 40)
	_withdraw_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(_withdraw_button)
	_withdraw_button.pressed.connect(_on_withdraw)
	actions.add_child(_withdraw_button)
	box.add_child(PK.vspacer())
	return card

func _add_exchange_button(parent: VBoxContainer, text_value: String, from_unit: String, to_unit: String) -> void:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(0, 40)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(button)
	button.pressed.connect(func() -> void: _on_exchange(from_unit, to_unit))
	parent.add_child(button)
	_exchange_buttons.append(button)

func _make_spin(min_value: int, initial: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = min_value
	spin.max_value = MAX_AMOUNT
	spin.step = 1
	spin.value = initial
	spin.custom_minimum_size = Vector2(132, 34)
	spin.add_theme_font_size_override("font_size", 15)
	return spin

# ── 刷新 ─────────────────────────────────────────────
func _refresh() -> void:
	var currency := _currency_system()
	var money := _money()
	var balance := 0
	if currency != null:
		balance = int(currency.call("get_bank_balance"))
		purse_label.text = "钱袋：%s" % str(currency.call("format_money", money))
		bank_label.text = str(currency.call("format_money", balance))
		_update_fee_label(currency)
	else:
		purse_label.text = "钱袋：%d文" % money
		bank_label.text = "%d文" % balance
		fee_label.text = "钱庄系统未就绪"
	raw_label.text = "共 %d 文" % money
	bank_raw_label.text = "共 %d 文" % balance
	_update_limits(currency, money, balance)

func _update_fee_label(currency: Node) -> void:
	var raw_fees: Variant = currency.get("fees")
	if typeof(raw_fees) != TYPE_DICTIONARY:
		fee_label.text = ""
		return
	var fee_map: Dictionary = raw_fees
	fee_label.text = "手续费：铜→银 %.0f%%　银→金 %.0f%%　金→银 %.0f%%" % [
		float(fee_map.get("copper_to_silver", 0.0)) * 100.0,
		float(fee_map.get("silver_to_gold", 0.0)) * 100.0,
		float(fee_map.get("gold_to_silver", 0.0)) * 100.0
	]

func _update_limits(currency: Node, money: int, balance: int) -> void:
	var min_deposit := 1
	if currency != null:
		var raw_bank: Variant = currency.get("bank_config")
		if typeof(raw_bank) == TYPE_DICTIONARY:
			min_deposit = maxi(1, int((raw_bank as Dictionary).get("min_deposit", 1)))
	min_deposit_label.text = "单笔至少 %d 文" % min_deposit
	for button in _exchange_buttons:
		if is_instance_valid(button):
			button.disabled = money <= 0
	if _deposit_button != null:
		_deposit_button.disabled = money < min_deposit
	if _withdraw_button != null:
		_withdraw_button.disabled = balance <= 0

# ── 交互 ─────────────────────────────────────────────
func _on_exchange(from_unit: String, to_unit: String) -> void:
	var currency := _currency_system()
	if currency == null:
		EventBus.emit_toast("钱庄系统未就绪")
		return
	var amount := _spin_value(_exchange_spin)
	currency.call("exchange", from_unit, to_unit, amount)
	_refresh()

func _on_deposit() -> void:
	var currency := _currency_system()
	if currency == null:
		EventBus.emit_toast("钱庄系统未就绪")
		return
	var amount := _spin_value(_bank_spin)
	currency.call("deposit", amount)
	_refresh()

func _on_withdraw() -> void:
	var currency := _currency_system()
	if currency == null:
		EventBus.emit_toast("钱庄系统未就绪")
		return
	var amount := _spin_value(_bank_spin)
	currency.call("withdraw", amount)
	_refresh()

# ── 辅助 ─────────────────────────────────────────────
func _currency_system() -> Node:
	return SystemManager.get_system("currency")

func _spin_value(spin: SpinBox) -> int:
	if spin == null:
		return 0
	return int(round(spin.value))

func _money() -> int:
	if typeof(GameState.player) != TYPE_DICTIONARY:
		return 0
	return int(GameState.player.get("money", 0))

func _on_player_changed(_player: Dictionary) -> void:
	if visible:
		_refresh()
