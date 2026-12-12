extends Node
## In-game clock. One real second = BASE_SPEED game minutes (x game speed
## setting). Only Monday-Friday are played; weekends are skipped overnight.
## SLA timers use `work_minutes`, which only advances during office hours.

signal minute_passed(abs_minute: int)
signal hour_passed(hour: int)
signal work_ended
signal day_forced_end

const BASE_SPEED := 0.75
const DAY_START := 8 * 60
const WORK_END := 17 * 60
const FORCED_END := 20 * 60
const LUNCH_START := 12 * 60
const LUNCH_END := 13 * 60
const WEEKDAYS := ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag"]

var day := 1
var minute_of_day := float(DAY_START)
var work_minutes := 0.0
var running := false
var _last_whole := -1
var _work_end_sent := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func reset_state() -> void:
	day = 1
	minute_of_day = float(DAY_START) - 5.0
	work_minutes = 0.0
	running = false
	_last_whole = int(minute_of_day)
	_work_end_sent = false


func _process(delta: float) -> void:
	if not running or not GameManager.game_active:
		return
	var step := delta * BASE_SPEED * SettingsManager.game_speed
	minute_of_day += step
	if is_work_hours():
		work_minutes += step
	var whole := int(minute_of_day)
	while _last_whole < whole:
		_last_whole += 1
		minute_passed.emit(get_abs_minute_int(_last_whole))
		if _last_whole % 60 == 0:
			hour_passed.emit(_last_whole / 60)
		if _last_whole == WORK_END and not _work_end_sent:
			_work_end_sent = true
			work_ended.emit()
			GameManager.notify("Feierabend! Gehe zum Ausgang am Empfang, um den Tag zu beenden.", "info")
		if _last_whole >= FORCED_END:
			running = false
			day_forced_end.emit()
			GameManager.notify("Es ist 20:00 Uhr - der Arbeitstag endet.", "warning")
			GameManager.end_day()
			break


func is_work_hours() -> bool:
	return minute_of_day >= DAY_START and minute_of_day < WORK_END


func is_lunch() -> bool:
	return minute_of_day >= LUNCH_START and minute_of_day < LUNCH_END


func is_after_work() -> bool:
	return minute_of_day >= WORK_END


func get_abs_minute() -> int:
	return get_abs_minute_int(int(minute_of_day))


func get_abs_minute_int(m: int) -> int:
	return (day - 1) * 1440 + m


func get_weekday_index() -> int:
	return (day - 1) % 5


func get_weekday_name() -> String:
	return WEEKDAYS[get_weekday_index()]


func get_week() -> int:
	return (day - 1) / 5 + 1


func get_time_string() -> String:
	return format_minutes(int(minute_of_day))


static func format_minutes(m: int) -> String:
	m = posmod(m, 1440)
	return "%02d:%02d" % [m / 60, m % 60]


func format_abs(abs_minute: int) -> String:
	var d := abs_minute / 1440 + 1
	if d == day:
		return "Heute %s" % format_minutes(abs_minute % 1440)
	return "Tag %d %s" % [d, format_minutes(abs_minute % 1440)]


## Daylight factor used for lighting (1 = full day, 0 = night).
func get_daylight() -> float:
	var m := minute_of_day
	if m < 7 * 60:
		return 0.35
	if m < 9 * 60:
		return lerpf(0.75, 1.0, (m - 7 * 60) / 120.0)
	if m < 16 * 60:
		return 1.0
	if m < 20 * 60:
		return lerpf(1.0, 0.45, (m - 16 * 60) / 240.0)
	return 0.45


func advance_to_next_day() -> void:
	day += 1
	minute_of_day = float(DAY_START) - 5.0
	_last_whole = int(minute_of_day)
	_work_end_sent = false


func to_dict() -> Dictionary:
	return {"day": day, "minute": minute_of_day, "work_minutes": work_minutes, "work_end_sent": _work_end_sent}


func from_dict(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	minute_of_day = float(d.get("minute", DAY_START))
	work_minutes = float(d.get("work_minutes", 0.0))
	_work_end_sent = bool(d.get("work_end_sent", false))
	_last_whole = int(minute_of_day)
