extends Node
## XP, career levels, money and purchased upgrades.

signal xp_changed(xp: int, level: int)
signal level_up(level: int, title: String)
signal money_changed(money: int)
signal upgrades_changed

var xp := 0
var level := 1
var money := 250
var upgrades: Array = []
var levels: Array = []          # CareerLevel sorted by level
var upgrade_defs := {}          # id -> UpgradeData


func _ready() -> void:
	for r in DataLoader.load_resources("res://resources/career"):
		levels.append(r)
	levels.sort_custom(func(a, b): return a.level < b.level)
	for u in DataLoader.load_resources("res://resources/upgrades"):
		upgrade_defs[u.id] = u


func reset_state() -> void:
	xp = 0
	level = 1
	money = 250
	upgrades = []


func apply_sandbox() -> void:
	level = levels.size()
	xp = get_level_data(level).xp_required
	money = 20000


func get_level_data(lv := -1) -> CareerLevel:
	if lv < 0:
		lv = level
	return levels[clampi(lv, 1, levels.size()) - 1]


func get_title(lv := -1) -> String:
	return get_level_data(lv).title


func get_salary() -> int:
	return get_level_data().salary


func xp_for_next() -> int:
	if level >= levels.size():
		return get_level_data().xp_required
	return get_level_data(level + 1).xp_required


func level_progress() -> float:
	if level >= levels.size():
		return 1.0
	var cur := get_level_data().xp_required
	return clampf(float(xp - cur) / float(xp_for_next() - cur), 0.0, 1.0)


func add_xp(amount: int, reason := "") -> void:
	if amount <= 0:
		return
	xp += amount
	GameManager.stat("xp", amount)
	while level < levels.size() and xp >= get_level_data(level + 1).xp_required:
		level += 1
		var data := get_level_data()
		AudioManager.play("levelup")
		GameManager.notify("BEFÖRDERUNG! Du bist jetzt %s. %s" % [data.title, data.unlock_text], "levelup")
		level_up.emit(level, data.title)
	xp_changed.emit(xp, level)
	if reason != "":
		GameManager.notify("+%d XP  (%s)" % [amount, reason], "xp")


func add_money(amount: int, reason := "") -> void:
	money += amount
	if amount > 0:
		GameManager.stat("money", amount)
		AudioManager.play("coin", -6.0)
	money_changed.emit(money)
	if reason != "" and amount != 0:
		GameManager.notify("%+d € (%s)" % [amount, reason], "money")


func spend_money(amount: int, reason := "") -> bool:
	if money < amount:
		GameManager.notify("Nicht genug Budget (%d € benötigt)." % amount, "error")
		AudioManager.play("error")
		return false
	money -= amount
	money_changed.emit(money)
	if reason != "":
		GameManager.notify("-%d € (%s)" % [amount, reason], "money")
	return true


func has_app(app_id: String) -> bool:
	for lv in levels:
		if lv.level <= level and app_id in lv.unlock_apps:
			return true
	return false


func app_unlock_level(app_id: String) -> int:
	for lv in levels:
		if app_id in lv.unlock_apps:
			return lv.level
	return 99


func has_upgrade(id: String) -> bool:
	return id in upgrades


func can_buy_upgrade(id: String) -> bool:
	var u: UpgradeData = upgrade_defs.get(id)
	return u != null and not has_upgrade(id) and level >= u.min_level and money >= u.price


func buy_upgrade(id: String) -> bool:
	var u: UpgradeData = upgrade_defs.get(id)
	if u == null or has_upgrade(id):
		return false
	if level < u.min_level:
		GameManager.notify("Upgrade erst ab Stufe %s verfügbar." % get_title(u.min_level), "error")
		return false
	if not spend_money(u.price, u.display_name):
		return false
	upgrades.append(id)
	AudioManager.play("success")
	GameManager.notify("Upgrade installiert: %s" % u.display_name, "success")
	upgrades_changed.emit()
	return true


func to_dict() -> Dictionary:
	return {"xp": xp, "level": level, "money": money, "upgrades": upgrades}


func from_dict(d: Dictionary) -> void:
	xp = int(d.get("xp", 0))
	level = int(d.get("level", 1))
	money = int(d.get("money", 0))
	upgrades = d.get("upgrades", [])
