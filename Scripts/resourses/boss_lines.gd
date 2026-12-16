# boss_lines.gd: falas do Boss por categoria (ex.: "idle"; a fase dos humores acrescenta
# "curious", "furious" etc.). Edite pelo dock "Universe 98" do editor (aba Falas do Boss).
@tool
class_name BossLines
extends Resource

## categoria -> PackedStringArray com as falas
@export var sets: Dictionary = {}


func get_lines(category: String) -> PackedStringArray:
	return sets.get(category, PackedStringArray())


func has_lines(category: String) -> bool:
	return not get_lines(category).is_empty()


## Uma fala sorteada da categoria; vazio se não houver.
func pick(category: String) -> String:
	var lines := get_lines(category)
	return lines[randi() % lines.size()] if not lines.is_empty() else ""


func categories() -> PackedStringArray:
	var keys := PackedStringArray()
	for k in sets:
		keys.append(str(k))
	keys.sort()
	return keys
