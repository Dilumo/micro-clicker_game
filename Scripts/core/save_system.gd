# save_system.gd (autoload SaveSystem)
# Salva e carrega o jogo. Cada módulo que quer ser salvo entra no grupo "saveable" e tem:
#   const SAVE_KEY := "nome"      (ou propriedade save_key)
#   func get_save_data() -> Dictionary
#   func load_save_data(data: Dictionary) -> void
# O SaveSystem não conhece os módulos: tirar um deles só tira a seção dele do save.
#
# Formato: { "version": 2, "saved_at": "...", "sections": { "<chave>": {...} } }
# Saves antigos (v1, sem "version") são do global.gd e vão inteiros para a seção "game_state".
# Na web, user:// fica no IndexedDB do navegador.
extends Node

const VERSION := 2
const LEGACY_SECTION := "game_state"

var save_file_path: String = "user://save_data.json"
## Intervalo do autosave, em segundos. Só começa depois que o gameplay abre.
var autosave_interval: float = 120.0

var _timer: Timer
var _pending_sections: Dictionary = {}  # seções carregadas antes do módulo existir


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_timer = Timer.new()
	_timer.wait_time = autosave_interval
	_timer.timeout.connect(save_game)
	add_child(_timer)
	EventBus.gameplay_started.connect(_on_gameplay_started)
	EventBus.save_requested.connect(save_game)


func _notification(what: int) -> void:
	# Fechar a janela, trocar de aba ou o celular suspender o app: salva na hora
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not _timer.is_stopped():
				save_game(true)


func _on_gameplay_started() -> void:
	if _timer.is_stopped():
		_timer.start(autosave_interval)


func has_save() -> bool:
	return FileAccess.file_exists(save_file_path)


func save_game(silent: bool = false) -> bool:
	var sections := _pending_sections.duplicate(true)
	for node in get_tree().get_nodes_in_group("saveable"):
		var key := _key_of(node)
		if key.is_empty() or not node.has_method("get_save_data"):
			continue
		sections[key] = node.get_save_data()
		# Guarda a última versão de cada módulo: um módulo que só existe numa cena (ex.: o
		# Boss no gameplay) não perde o progresso num save feito em outra cena
		_pending_sections[key] = sections[key]
	var data := {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"sections": sections,
	}
	var file := FileAccess.open(save_file_path, FileAccess.WRITE)
	var time := Time.get_time_string_from_system().left(5)
	if file == null:
		EventBus.notify.emit("System", tr("Error saving the universe at %s") % time, "error")
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	if not silent:
		EventBus.notify.emit("System", tr("Universe saved at %s") % time, "system")
	EventBus.game_saved.emit()
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(save_file_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		EventBus.notify.emit("System", tr("Save file is corrupted"), "error")
		return false
	var sections: Dictionary
	if int(parsed.get("version", 1)) < 2:
		sections = {LEGACY_SECTION: parsed}  # Save v1 do global.gd
	else:
		sections = parsed.get("sections", {})
	_pending_sections = {}
	for key in sections:
		var node := _find_saveable(key)
		if node:
			node.load_save_data(sections[key])
		else:
			# Módulo ausente agora: guarda a seção para não perder no próximo save
			_pending_sections[key] = sections[key]
	EventBus.game_loaded.emit()
	return true


## Seção carregada para um módulo que ainda não existia no load (ex.: módulos da cena de
## gameplay). O módulo pede no _ready; vazio se não houver.
func peek_section(key: String) -> Dictionary:
	var data = _pending_sections.get(key, {})
	return data if data is Dictionary else {}


func delete_save() -> void:
	_pending_sections = {}
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file_path))


func _find_saveable(key: String) -> Node:
	for node in get_tree().get_nodes_in_group("saveable"):
		if _key_of(node) == key and node.has_method("load_save_data"):
			return node
	return null


func _key_of(node: Node) -> String:
	var script: Script = node.get_script()
	if script:
		var constants := script.get_script_constant_map()
		if constants.has("SAVE_KEY"):
			return str(constants["SAVE_KEY"])
	if "save_key" in node:
		return str(node.get("save_key"))
	return ""
