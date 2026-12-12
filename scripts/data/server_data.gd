class_name ServerData
extends Resource
## Static definition of a server. Runtime state lives in ServerManager.

@export var id := ""
@export var display_name := ""
@export var role := ""
@export_multiline var description := ""
@export var ip := ""
@export var os := ""
@export var cpu_cores := 8
@export var ram_gb := 32
@export var disk_gb := 500
@export var base_cpu := 20.0
@export var base_ram := 40.0
@export var base_disk_used := 200.0
@export var services: PackedStringArray = []
@export var depends_on: PackedStringArray = []
@export var room := "server"
@export_range(1, 3) var criticality := 2
