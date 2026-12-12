extends Node
## JSON savegames in user://saves. Slot 0 is the automatic morning save,
## slots 1-3 are manual. Every manager serialises itself (to_dict/from_dict);
## the world (player and NPC positions) registers via the "save_world" group.

const SAVE_DIR := "user://saves"
const VERSION := 1
const SLOTS := [0, 1, 2, 3]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]


func save_slot(slot: int) -> bool:
	if not GameManager.game_active:
		return false
	var data := {
		"version": VERSION,
		"meta": {
			"day": TimeManager.day, "time": TimeManager.get_time_string(),
			"weekday": TimeManager.get_weekday_name(), "title": ProgressionManager.get_title(),
			"level": ProgressionManager.level, "money": ProgressionManager.money,
			"mode": GameManager.mode, "saved_at": Time.get_datetime_string_from_system(false, true),
		},
		"game": GameManager.to_dict(),
		"world": _world_data(),
	}
	for m in GameManager.managers():
		data[m.name] = m.to_dict()
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		GameManager.notify("Speichern fehlgeschlagen!", "error")
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	if slot > 0:
		GameManager.notify("Spiel in Slot %d gespeichert." % slot, "success")
	return true


func _world_data() -> Dictionary:
	var d := {}
	for n in get_tree().get_nodes_in_group("save_world"):
		if n.has_method("get_save_data"):
			d.merge(n.get_save_data(), true)
	return d


func read_slot(slot: int) -> Dictionary:
	if not FileAccess.file_exists(slot_path(slot)):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(slot_path(slot)))
	if parsed is Dictionary:
		return parsed
	return {}


func slot_info(slot: int) -> Dictionary:
	var d := read_slot(slot)
	return d.get("meta", {})


func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func delete_slot(slot: int) -> void:
	if has_slot(slot):
		DirAccess.remove_absolute(slot_path(slot))


func any_save() -> bool:
	for s in SLOTS:
		if has_slot(s):
			return true
	return false
