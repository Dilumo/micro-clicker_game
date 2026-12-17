# save_system.gd (autoload SaveSystem)
# Salva e carrega o jogo. Cada módulo que quer ser salvo entra no grupo "saveable" e tem:
#   const SAVE_KEY := "nome"      (ou propriedade save_key)
#   func get_save_data() -> Dictionary
#   func load_save_data(data: Dictionary) -> void
# O SaveSystem não conhece os módulos: tirar um deles só tira a seção dele do save.
#
# Formato: { "version": 2, "saved_at": "...", "sections": { "<chave>": {...} } }
# Saves antigos (v1, sem "version") são do global.gd e vão inteiros para a seção "game_state".
# Na web, user:// fica no IndexedDB do navegador, que o motor sincroniza só no quadro seguinte.
# Quem fecha a aba ou troca de app no celular perde esse quadro, então na web o save também vai
# para o localStorage (gravação na hora) e o load usa a cópia mais nova das duas.
extends Node

const VERSION := 2
const LEGACY_SECTION := "game_state"

var save_file_path: String = "user://save_data.json"
## Intervalo do autosave, em segundos. Só começa depois que o gameplay abre.
var autosave_interval: float = 30.0

var _timer: Timer
var _pending_sections: Dictionary = {}  # seções carregadas antes do módulo existir
var _web := OS.has_feature("web")
var _page_hidden_cb: JavaScriptObject  # referência viva do callback JS (senão o motor o solta)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_timer = Timer.new()
	_timer.wait_time = autosave_interval
	_timer.timeout.connect(save_game)
	add_child(_timer)
	EventBus.gameplay_started.connect(_on_gameplay_started)
	EventBus.save_requested.connect(save_game)
	if _web:
		_listen_page_hidden()


func _notification(what: int) -> void:
	# Fechar a janela, trocar de aba ou o celular suspender o app: salva na hora
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not _timer.is_stopped():
				save_game(true)


func _on_gameplay_started() -> void:
	if _timer.is_stopped():
		_timer.start(autosave_interval)
		# Já grava ao abrir: quem sai antes do primeiro autosave não volta para a intro
		save_game.call_deferred(true)


## Na web, aba escondida ou página fechando (o navegador não avisa o motor a tempo): salva já.
func _listen_page_hidden() -> void:
	var document := JavaScriptBridge.get_interface("document")
	var window := JavaScriptBridge.get_interface("window")
	if document == null or window == null:
		return
	_page_hidden_cb = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var leaving := args.size() > 0 and str(args[0].type) == "pagehide"
		if (leaving or str(document.visibilityState) == "hidden") and not _timer.is_stopped():
			save_game(true))
	document.addEventListener("visibilitychange", _page_hidden_cb)
	window.addEventListener("pagehide", _page_hidden_cb)


func has_save() -> bool:
	return FileAccess.file_exists(save_file_path) or not _web_read().is_empty()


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
		"saved_unix": Time.get_unix_time_from_system(),
		"sections": sections,
	}
	var text := JSON.stringify(data)
	var web_ok := _web_write(text)
	var file := FileAccess.open(save_file_path, FileAccess.WRITE)
	var time := Time.get_time_string_from_system().left(5)
	if file == null and not web_ok:
		EventBus.notify.emit("System", tr("Error saving the universe at %s") % time, "error")
		return false
	if file:
		file.store_string(text)
		file.close()
	if not silent:
		EventBus.notify.emit("System", tr("Universe saved at %s") % time, "system")
	EventBus.game_saved.emit()
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var parsed = _newest(_parse(FileAccess.get_file_as_string(save_file_path)), _parse(_web_read()))
	if parsed == null:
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
	if FileAccess.file_exists(save_file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file_path))
	_web_storage_call("removeItem")


func _parse(text: String) -> Variant:
	if text.is_empty():
		return null
	var parsed = JSON.parse_string(text)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else null


## O save mais novo entre o arquivo e a cópia da web (o que existir, se só um existir).
func _newest(a: Variant, b: Variant) -> Variant:
	if a == null:
		return b
	if b == null:
		return a
	return b if float(b.get("saved_unix", 0)) > float(a.get("saved_unix", 0)) else a


# ---------------------------------------------------------------- cópia no localStorage (web)

func _web_key() -> String:
	return "micro-clicker:" + save_file_path


func _web_write(text: String) -> bool:
	return _web_storage_call("setItem", text) != null


func _web_read() -> String:
	var value = _web_storage_call("getItem")
	return value if value is String else ""


## Chama o localStorage protegido (modo privado ou cookies bloqueados podem negar acesso).
## Devolve null se falhar.
func _web_storage_call(method: String, value: String = "") -> Variant:
	if not _web:
		return null
	var js := "(function(){try{var s=window.localStorage;%s}catch(e){return null}})()"
	var key := JSON.stringify(_web_key())
	match method:
		"setItem":
			return JavaScriptBridge.eval(js % ("s.setItem(%s,%s);return true" % [key, JSON.stringify(value)]))
		"getItem":
			return JavaScriptBridge.eval(js % ("return s.getItem(%s)" % key))
		"removeItem":
			return JavaScriptBridge.eval(js % ("s.removeItem(%s);return true" % key))
	return null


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
