## unit.gd — lightweight, data-driven unit entity.
##
## Stats, counters and tone come straight from the authored faction JSON. The
## simulation is deterministic and never reads a scene/node tree from these
## entities; rendering attaches its own model by reading `id`, `role` and `hex`.
##
## Usage:
##   const SimUnit = preload("res://entities/unit.gd")
##   var u: Node = SimUnit.new()
##   u.setup(entry, Vector2i(0, 3))

extends Node

var id: String = ""
var display_name: String = ""
var role: String = "infantry"
var stats: Dictionary = {}
var tone: String = "deadpan"
var lore: String = ""
var hex: Vector2i = Vector2i.ZERO
var counters: Array[String] = []
var countered_by: Array[String] = []
var ability: Dictionary = {}
var entry: Dictionary = {}


func setup(unit_entry: Dictionary, at_hex: Vector2i) -> void:
	entry = unit_entry.duplicate(true)
	id = str(entry.get("id", "")).strip_edges()
	display_name = str(entry.get("name", id))
	role = str(entry.get("role", "infantry"))
	tone = str(entry.get("tone", "deadpan"))
	lore = str(entry.get("lore", ""))
	hex = at_hex

	stats = _as_dict(entry.get("stats", {})).duplicate(true)
	ability = _as_dict(entry.get("ability", {})).duplicate(true)
	counters = _string_array(entry.get("counters", []))
	countered_by = _string_array(entry.get("countered_by", []))

	var node_name: String = display_name if not display_name.is_empty() else id
	self.name = node_name if not node_name.is_empty() else "unit"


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
		"counters": counters.duplicate(),
		"countered_by": countered_by.duplicate(),
		"ability": ability.duplicate(true),
		"entry": entry.duplicate(true),
	}


func _string_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in (value as Array):
		var text: String = str(item).strip_edges()
		if not text.is_empty():
			out.append(text)
	return out


func _as_dict(value: Variant) -> Dictionary:
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}
