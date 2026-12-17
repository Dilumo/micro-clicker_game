# boss_lines.gd: falas do Boss por categoria (ex.: "idle"; a fase dos humores acrescenta
# "curious", "furious" etc.). Edite pelo dock "Universe 98" do editor (aba Falas do Boss).
@tool
class_name BossLines
extends Resource

## categoria -> PackedStringArray com as falas
@export var sets: Dictionary = {}

## categoria -> índices das últimas falas (só na sessão, não vai para o arquivo)
var _recent: Dictionary = {}


func get_lines(category: String) -> PackedStringArray:
	return sets.get(category, PackedStringArray())


func has_lines(category: String) -> bool:
	return not get_lines(category).is_empty()


## Uma fala sorteada da categoria; vazio se não houver. Não repete as últimas falas da
## categoria (metade dela), para o Boss não soar como disco riscado.
func pick(category: String) -> String:
	var lines := get_lines(category)
	if lines.is_empty():
		return ""
	var recent: Array = _recent.get(category, [])
	var options: Array[int] = []
	for i in lines.size():
		if not i in recent:
			options.append(i)
	if options.is_empty():
		options.append(randi() % lines.size())
	var index: int = options.pick_random()
	recent.append(index)
	while recent.size() > lines.size() / 2:
		recent.pop_front()
	_recent[category] = recent
	return lines[index]


func categories() -> PackedStringArray:
	var keys := PackedStringArray()
	for k in sets:
		keys.append(str(k))
	keys.sort()
	return keys
