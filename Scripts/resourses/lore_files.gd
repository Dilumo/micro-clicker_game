# lore_files.gd: arquivos da Lixeira. Cada entrada aparece quando o progresso chega ao
# unlock (cliques desta vida + 1000 por /infinit/bars).
@tool
class_name LoreFiles
extends Resource

@export var names: PackedStringArray = []
@export var texts: PackedStringArray = []
@export var unlocks: PackedInt32Array = []
