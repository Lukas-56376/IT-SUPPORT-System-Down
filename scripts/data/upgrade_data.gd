class_name UpgradeData
extends Resource
## Purchasable infrastructure / workplace upgrade.

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export var price := 0
@export var min_level := 1
@export_enum("workplace", "infrastructure", "security", "team") var category := "infrastructure"
