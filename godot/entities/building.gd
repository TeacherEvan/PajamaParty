## building.gd — lightweight, data-driven building entity.
##
## No scene dependencies: the renderer can instance a model separately and read
## `hex`, `id` and `tone`. `name` is the inherited Node.name and is set to the
## authored display name; `display_name` is also exposed explicitly because a
## scene tree may rename the node later.
##
## Usage:
##   const SimBuilding = preload("res://entities/building.gd")
##   var b: Node = SimBuilding.new()
##   b.setup(entry, Vector2i(2, -1))

extends Node

var id: String = ""
var display_name: String = ""
var role: String = "building"
var stats: Dictionary = {}
var tone: String = "deadpan"
var lore: String = ""
var hex: Vector2i = Vector2i.ZERO
var tier: int = 1
var hex_footprint: int = 1
var entry: Dictionary = {}


func setup(building_entry: Dictionary, at_hex: Vector2i) -> void:
	entry = building_entry.duplicate(true)
	id = str(entry.get("id", "")).strip_edges()
	display_name = str(entry.get("name", id))
	role = str(entry.get("role", "building"))
	tone = str(entry.get("tone", "deadpan"))
	lore = str(entry.get("lore", ""))
	hex = at_hex
	tier = int(entry.get("tier", 1))
	hex_footprint = int(entry.get("hex_footprint", 1))

	stats = _as_dict(entry.get("stats", {})).duplicate(true)
	stats["tier"] = tier
	stats["hex_footprint"] = hex_footprint

	var node_name: String = display_name if not display_name.is_empty() else id
	self.name = node_name if not node_name.is_empty() else "building"


func get_hex() -> Vector2i:
	return hex


func stat(key: String, default_value: float = 0.0) -> float:
	return float(stats.get(key, default_value))


## JSON-friendly snapshot for saving.
func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": display_name,
		"role": role,
		"stats": stats.duplicate(true),
		"tone": tone,
		"lore": lore,
		"hex": [hex.x, hex.y],
		"q": hex.x,
		"r": hex.y,
		"tier": tier,
		"hex_footprint": hex_footprint,
		"entry": entry.duplicate(true),
	}


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}
