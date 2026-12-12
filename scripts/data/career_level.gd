class_name CareerLevel
extends Resource
## One career stage. Unlocks apps, rooms and features.

@export var level := 1
@export var title := ""
@export var xp_required := 0
@export var salary := 100
@export var unlock_apps: PackedStringArray = []
@export_multiline var unlock_text := ""
