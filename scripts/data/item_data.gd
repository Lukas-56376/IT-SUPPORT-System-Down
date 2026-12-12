class_name ItemData
extends Resource
## Definition of an inventory item (hardware part, consumable, waste).

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export_enum("hardware", "consumable", "waste", "security") var category := "hardware"
@export var price := 0
@export var icon: Texture2D
@export var stack_max := 10
## How the item must be disposed of: "" (cannot), "ewaste", "shredder", "security"
@export var disposal := ""
