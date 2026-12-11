extends Node
## 货币与钱庄系统 —— 钱袋换算、兑币手续费、钱庄存取与按日生息。
##
## 权威存钱字段固定为 GameState.player["money"]，按「文（铜钱）」整数存储。
## 本系统只负责换算/展示/手续费与钱庄账本，绝不改变存储口径。
## 汇制（决策 D1）：1 锭 = 100 两 = 100,000 文；1 两 = 1,000 文。
## 通过 SystemManager 以 key "currency" 注册，生命周期 init() → start() → stop()。
class_name CurrencySystem

const CONFIG_PATH := "res://data/currency_config.json"

const DEFAULT_RATES := {
	"copper_per_silver": 1000,
	"silver_per_gold": 100
}
const DEFAULT_FEES := {
	"copper_to_silver": 0.0,
	"silver_to_gold": 0.01,
	"gold_to_silver": 0.02
}
const DEFAULT_BANK := {
	"interest_per_day": 0.001,
	"min_deposit": 100
}

## 运行期配置（由 currency_config.json 覆盖默认值）
var rates: Dictionary = DEFAULT_RATES.duplicate(true)
var fees: Dictionary = DEFAULT_FEES.duplicate(true)
var bank_config: Dictionary = DEFAULT_BANK.duplicate(true)

## 钱庄存款余额（文）
var bank_balance: int = 0

# ── 生命周期 ─────────────────────────────────────────
func init() -> void:
	_load_config()

func start() -> void:
	pass

func stop() -> void:
	pass

func _load_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	var raw_rates: Variant = data.get("rates", {})
	if typeof(raw_rates) == TYPE_DICTIONARY:
		rates = (raw_rates as Dictionary).duplicate(true)
	var raw_fees: Variant = data.get("exchange_fees", {})
	if typeof(raw_fees) == TYPE_DICTIONARY:
		fees = (raw_fees as Dictionary).duplicate(true)
	var raw_bank: Variant = data.get("bank", {})
	if typeof(raw_bank) == TYPE_DICTIONARY:
		bank_config = (raw_bank as Dictionary).duplicate(true)

# ── 换算与展示 ───────────────────────────────────────
## 文 → 「X锭 Y两 Z文」，省略为零的币种；0 显示「0文」
func format_money(copper: int) -> String:
	var total := maxi(0, copper)
	if total == 0:
		return "0文"
	var breakdown := get_breakdown(total)
	var gold := int(breakdown.get("gold", 0))
	var silver := int(breakdown.get("silver", 0))
	var wen := int(breakdown.get("copper", 0))
	var parts: Array[String] = []
	if gold > 0:
		parts.append("%d锭" % gold)
	if silver > 0:
		parts.append("%d两" % silver)
	if wen > 0:
		parts.append("%d文" % wen)
	if parts.is_empty():
		return "0文"
	return " ".join(parts)

## 文 → {gold, silver, copper}
func get_breakdown(copper: int) -> Dictionary:
	var total := maxi(0, copper)
	var copper_per_gold := _copper_per_gold()
	var gold := total / copper_per_gold
	var after_gold := total % copper_per_gold
	var silver := after_gold / _copper_per_silver()
	var wen := after_gold % _copper_per_silver()
	return {"gold": gold, "silver": silver, "copper": wen}

# ── 兑币 ─────────────────────────────────────────────
## 将 amount 个 from_unit 兑为 to_unit，按配置收取手续费；操作钱袋（文）。
func exchange(from_unit: String, to_unit: String, amount: int) -> bool:
	var from_key := from_unit.to_lower()
	var to_key := to_unit.to_lower()
	var from_rate := _unit_to_copper(from_key)
	var to_rate := _unit_to_copper(to_key)
	if from_rate <= 0 or to_rate <= 0:
		EventBus.emit_toast("无法兑换该币种")
		return false
	if from_key == to_key:
		EventBus.emit_toast("同为一种币，无需兑换")
		return false
	if amount <= 0:
		EventBus.emit_toast("兑换数量无效")
		return false
	var gross_copper := amount * from_rate
	var money := _money()
	if money < gross_copper:
		EventBus.emit_toast("钱袋不足，无法兑换")
		return false
	var fee_copper := int(round(float(gross_copper) * _exchange_fee(from_key, to_key)))
	if fee_copper >= gross_copper:
		EventBus.emit_toast("手续费过高，兑换失败")
		return false
	var net_copper := gross_copper - fee_copper
	var target_units := net_copper / to_rate
	if target_units <= 0:
		EventBus.emit_toast("数量太少，不足以兑成一枚%s" % _unit_name(to_key))
		return false
	_set_money(money - fee_copper)
	var fee_note := "" if fee_copper <= 0 else "，手续费%d文" % fee_copper
	EventBus.emit_toast("兑换 %d%s → %d%s%s" % [
		amount, _unit_name(from_key), target_units, _unit_name(to_key), fee_note
	])
	return true

# ── 钱庄 ─────────────────────────────────────────────
func get_bank_balance() -> int:
	return bank_balance

func deposit(amount: int) -> bool:
	if amount <= 0:
		EventBus.emit_toast("存入金额无效")
		return false
	var min_deposit := maxi(1, int(bank_config.get("min_deposit", 1)))
	if amount < min_deposit:
		EventBus.emit_toast("单笔至少存入%d文" % min_deposit)
		return false
	var money := _money()
	if money < amount:
		EventBus.emit_toast("钱袋不足，无法存入")
		return false
	_set_money(money - amount)
	bank_balance += amount
	EventBus.emit_toast("存入钱庄 %s" % format_money(amount))
	return true

func withdraw(amount: int) -> bool:
	if amount <= 0:
		EventBus.emit_toast("取出金额无效")
		return false
	if bank_balance < amount:
		EventBus.emit_toast("钱庄存银不足")
		return false
	bank_balance -= amount
	_set_money(_money() + amount)
	EventBus.emit_toast("取出存银 %s" % format_money(amount))
	return true

func accrue_interest(days: int) -> void:
	if days <= 0 or bank_balance <= 0:
		return
	var rate := float(bank_config.get("interest_per_day", 0.0))
	var gain := int(floor(float(bank_balance) * rate * float(days)))
	if gain <= 0:
		return
	bank_balance += gain

# ── 存档 ─────────────────────────────────────────────
func save_state() -> Dictionary:
	return {"bank_balance": bank_balance}

func load_state(data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var stored: Dictionary = data
	bank_balance = maxi(0, int(stored.get("bank_balance", 0)))

# ── 内部辅助 ─────────────────────────────────────────
func _copper_per_silver() -> int:
	return maxi(1, int(rates.get("copper_per_silver", 1000)))

func _copper_per_gold() -> int:
	var silver_per_gold := maxi(1, int(rates.get("silver_per_gold", 100)))
	return _copper_per_silver() * silver_per_gold

func _unit_to_copper(unit: String) -> int:
	match unit:
		"copper", "wen":
			return 1
		"silver", "liang":
			return _copper_per_silver()
		"gold", "ding":
			return _copper_per_gold()
	return -1

func _unit_name(unit: String) -> String:
	match unit:
		"copper", "wen":
			return "文"
		"silver", "liang":
			return "两"
		"gold", "ding":
			return "锭"
	return unit

func _exchange_fee(from_key: String, to_key: String) -> float:
	var key := "%s_to_%s" % [from_key, to_key]
	return clampf(float(fees.get(key, 0.0)), 0.0, 1.0)

func _money() -> int:
	if typeof(GameState.player) != TYPE_DICTIONARY:
		return 0
	return int(GameState.player.get("money", 0))

func _set_money(value: int) -> void:
	if typeof(GameState.player) != TYPE_DICTIONARY:
		return
	GameState.player["money"] = maxi(0, value)
	EventBus.player_changed.emit(GameState.player)
