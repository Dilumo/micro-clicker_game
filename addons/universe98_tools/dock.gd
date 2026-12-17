# dock.gd: dock "Universe 98" do editor. Três abas:
# - Nova janela: cria uma Win98Window na área de trabalho da cena aberta, já com o módulo
#   (cena) dentro, ícone, nome curto e encaixe no celular. Desfaz com Ctrl+Z.
# - Falas do Boss: edita Data/boss/lines.tres por categoria, uma fala por linha.
# - Traduções: atualiza o .pot e os .po de Data/i18n/ com os textos do jogo, lista o que falta
#   traduzir em cada idioma e edita uma tradução por vez (confere os marcadores %s, %d, {n}).
@tool
extends VBoxContainer

const Builder := preload("res://addons/universe98_tools/window_builder.gd")
const Extractor := preload("res://Scripts/i18n/text_extractor.gd")
const LINES_PATH := "res://Data/boss/lines.tres"
const MAX_LINE := 140  # Acima disto a fala vira parede de texto no terminal do celular

var undo_redo: EditorUndoRedoManager

# Nova janela
var _title: LineEdit
var _short: LineEdit
var _icon_path: LineEdit
var _content_path: LineEdit
var _dock_option: OptionButton
var _width: SpinBox
var _height: SpinBox
var _window_status: Label

# Falas
var _lines_res: BossLines
var _category: OptionButton
var _new_category: LineEdit
var _text: TextEdit
var _lines_status: Label
var _current_category := ""

# Traduções
var _extractor: RefCounted
var _translations: Dictionary = {}  # msgid -> tradução do idioma escolhido
var _lang: OptionButton
var _only_missing: CheckBox
var _filter: LineEdit
var _list: ItemList
var _source: TextEdit
var _translation: TextEdit
var _tr_status: Label
var _selected := ""


func _ready() -> void:
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	tabs.add_child(_build_window_tab())
	tabs.add_child(_build_lines_tab())
	tabs.add_child(_build_translation_tab())
	_load_lines()


# ================================================================ nova janela

func _build_window_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Nova janela"
	_title = _field(box, "Título", "Ex.: Cosmic Statistics")
	_short = _field(box, "Nome na barra de tarefas (curto)", "Ex.: Stats")
	_icon_path = _path_field(box, "Ícone (PNG)", "res://Assets/Sprites/popup/icon_widows.png", ["*.png ; PNG"])
	_content_path = _path_field(box, "Módulo dentro (cena .tscn, opcional)", "", ["*.tscn ; Cena"])

	box.add_child(_label("No celular"))
	_dock_option = OptionButton.new()
	_dock_option.add_item("Janela normal (uma por vez)")
	_dock_option.add_item("Presa na faixa (como o Boss)")
	_dock_option.add_item("Faixa embaixo no celular em pé (como o terminal)")
	box.add_child(_dock_option)

	box.add_child(_label("Tamanho na mesa (1152x648)"))
	var size_row := HBoxContainer.new()
	_width = _spin(size_row, 180, 1100, 420)
	_height = _spin(size_row, 110, 600, 300)
	box.add_child(size_row)

	var create := Button.new()
	create.text = "Criar na cena aberta"
	create.pressed.connect(_on_create_window)
	box.add_child(create)
	_window_status = _label("Abra a cena da área de trabalho (gameplay.tscn).")
	_window_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_window_status)
	return box


func _on_create_window() -> void:
	var scene_root := EditorInterface.get_edited_scene_root()
	if scene_root == null:
		_status(_window_status, "Nenhuma cena aberta.", true)
		return
	var parent := Builder.find_windows_root(scene_root)
	if parent == null:
		_status(_window_status, "Esta cena não tem a área de trabalho (nó com desktop.gd).", true)
		return
	if _title.text.strip_edges().is_empty():
		_status(_window_status, "Dê um título à janela.", true)
		return

	var opts := {
		"title": _title.text.strip_edges(),
		"short_title": _short.text.strip_edges(),
		"compact_dock": ["none", "side", "peek"][_dock_option.selected],
		"size": Vector2(_width.value, _height.value),
	}
	if ResourceLoader.exists(_icon_path.text):
		opts["icon"] = load(_icon_path.text)
	if not _content_path.text.is_empty():
		if not ResourceLoader.exists(_content_path.text):
			_status(_window_status, "Cena do módulo não encontrada: " + _content_path.text, true)
			return
		opts["content"] = load(_content_path.text)

	var win := Builder.build_window(parent, opts)
	undo_redo.create_action("Nova janela Win98: " + opts.title, UndoRedo.MERGE_DISABLE, scene_root)
	undo_redo.add_do_method(parent, "add_child", win, true)
	undo_redo.add_do_method(self, "_set_owners", win, scene_root)
	undo_redo.add_do_reference(win)
	undo_redo.add_undo_method(parent, "remove_child", win)
	undo_redo.commit_action()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(win)
	_status(_window_status, "Criada: %s. Salve a cena (Ctrl+S)." % win.name, false)


func _set_owners(win: Node, scene_root: Node) -> void:
	Builder.set_owners(win, scene_root)


# ================================================================ falas do Boss

func _build_lines_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Falas do Boss"
	box.add_child(_label("Categoria"))
	var row := HBoxContainer.new()
	_category = OptionButton.new()
	_category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category.item_selected.connect(_on_category_selected)
	row.add_child(_category)
	var remove := Button.new()
	remove.text = "Remover"
	remove.pressed.connect(_on_remove_category)
	row.add_child(remove)
	box.add_child(row)

	var add_row := HBoxContainer.new()
	_new_category = LineEdit.new()
	_new_category.placeholder_text = "nova categoria (ex.: furious)"
	_new_category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(_new_category)
	var add := Button.new()
	add.text = "Adicionar"
	add.pressed.connect(_on_add_category)
	add_row.add_child(add)
	box.add_child(add_row)

	box.add_child(_label("Uma fala por linha"))
	_text = TextEdit.new()
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.custom_minimum_size = Vector2(0, 260)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.text_changed.connect(_on_text_changed)
	box.add_child(_text)

	var buttons := HBoxContainer.new()
	var save := Button.new()
	save.text = "Salvar falas"
	save.pressed.connect(_on_save_lines)
	buttons.add_child(save)
	var reload := Button.new()
	reload.text = "Recarregar"
	reload.pressed.connect(_load_lines)
	buttons.add_child(reload)
	box.add_child(buttons)
	_lines_status = _label("")
	_lines_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_lines_status)
	return box


func _load_lines() -> void:
	if ResourceLoader.exists(LINES_PATH):
		_lines_res = ResourceLoader.load(LINES_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as BossLines
	if _lines_res == null:
		_lines_res = BossLines.new()
	_current_category = ""
	_refresh_categories(_lines_res.categories()[0] if not _lines_res.sets.is_empty() else "")


func _refresh_categories(select: String) -> void:
	_category.clear()
	var keys := _lines_res.categories()
	for i in keys.size():
		_category.add_item(keys[i])
		if keys[i] == select:
			_category.select(i)
	_show_category(select)


func _on_category_selected(index: int) -> void:
	_store_text()
	_show_category(_category.get_item_text(index))


func _show_category(category: String) -> void:
	_current_category = category
	_text.editable = not category.is_empty()
	_text.text = "\n".join(_lines_res.get_lines(category))
	_on_text_changed()


## Guarda o texto da categoria atual no recurso (sem salvar o arquivo ainda).
func _store_text() -> void:
	if _current_category.is_empty():
		return
	var lines := PackedStringArray()
	for raw in _text.text.split("\n"):
		var line := raw.strip_edges()
		if not line.is_empty() and not lines.has(line):
			lines.append(line)
	_lines_res.sets[_current_category] = lines


func _on_add_category() -> void:
	var key := _new_category.text.strip_edges().to_lower().replace(" ", "_")
	if key.is_empty() or _lines_res.sets.has(key):
		_status(_lines_status, "Nome vazio ou categoria já existe.", true)
		return
	_store_text()
	_lines_res.sets[key] = PackedStringArray()
	_new_category.text = ""
	_refresh_categories(key)
	_status(_lines_status, "Categoria '%s' criada (salve para gravar)." % key, false)


func _on_remove_category() -> void:
	if _current_category.is_empty():
		return
	_lines_res.sets.erase(_current_category)
	var keys := _lines_res.categories()
	_current_category = ""
	_refresh_categories(keys[0] if not keys.is_empty() else "")
	_status(_lines_status, "Categoria removida (salve para gravar).", false)


func _on_text_changed() -> void:
	var count := 0
	var long := 0
	for raw in _text.text.split("\n"):
		var line := raw.strip_edges()
		if line.is_empty():
			continue
		count += 1
		if line.length() > MAX_LINE:
			long += 1
	var msg := "%d fala(s)." % count
	if long > 0:
		msg += " %d com mais de %d letras (ficam longas no celular)." % [long, MAX_LINE]
	_status(_lines_status, msg, long > 0)


func _on_save_lines() -> void:
	_store_text()
	var err := ResourceSaver.save(_lines_res, LINES_PATH)
	if err != OK:
		_status(_lines_status, "Erro ao salvar (%s)." % error_string(err), true)
		return
	EditorInterface.get_resource_filesystem().update_file(LINES_PATH)
	_status(_lines_status, "Salvo em %s." % LINES_PATH, false)


# ================================================================ traduções

func _build_translation_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Traduções"
	var update := Button.new()
	update.text = "Atualizar textos do jogo (.pot e .po)"
	update.tooltip_text = "Varre cenas, Data/ e scripts (tr() e I18n.key()). Mantém as traduções que já existem."
	update.pressed.connect(_on_update_translations)
	box.add_child(update)

	var row := HBoxContainer.new()
	row.add_child(_label("Idioma"))
	_lang = OptionButton.new()
	_lang.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lang.item_selected.connect(func(_i: int) -> void: _load_translations())
	row.add_child(_lang)
	box.add_child(row)

	var filters := HBoxContainer.new()
	_only_missing = CheckBox.new()
	_only_missing.text = "Só sem tradução"
	_only_missing.toggled.connect(func(_on: bool) -> void: _fill_list())
	filters.add_child(_only_missing)
	_filter = LineEdit.new()
	_filter.placeholder_text = "buscar..."
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.text_changed.connect(func(_t: String) -> void: _fill_list())
	filters.add_child(_filter)
	box.add_child(filters)

	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(0, 200)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_text_selected)
	box.add_child(_list)

	box.add_child(_label("Original (inglês)"))
	_source = TextEdit.new()
	_source.editable = false
	_source.custom_minimum_size = Vector2(0, 70)
	_source.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(_source)
	box.add_child(_label("Tradução"))
	_translation = TextEdit.new()
	_translation.custom_minimum_size = Vector2(0, 70)
	_translation.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(_translation)
	var save := Button.new()
	save.text = "Salvar tradução"
	save.pressed.connect(_on_save_translation)
	box.add_child(save)
	_tr_status = _label("")
	_tr_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tr_status)
	_fill_languages()
	return box


func _fill_languages() -> void:
	_lang.clear()
	for path in Extractor.po_files():
		_lang.add_item(path.get_file().get_basename())
	_load_translations()


func _current_po() -> String:
	if _lang.item_count == 0:
		return ""
	return "res://Data/i18n/%s.po" % _lang.get_item_text(_lang.selected)


func _load_translations() -> void:
	var po := _current_po()
	_translations = Extractor.read_po(po) if not po.is_empty() else {}
	_translations.erase("")
	_fill_list()


func _fill_list() -> void:
	_list.clear()
	var needle := _filter.text.to_lower()
	var missing := 0
	for id in _translations:
		var done: bool = not str(_translations[id]).is_empty()
		if not done:
			missing += 1
		if _only_missing.button_pressed and done:
			continue
		if not needle.is_empty() and not (needle in str(id).to_lower() or needle in str(_translations[id]).to_lower()):
			continue
		var i := _list.add_item(("" if done else "● ") + str(id).replace("\n", " ⏎ ").left(90))
		_list.set_item_metadata(i, id)
		if not done:
			_list.set_item_custom_fg_color(i, Color(1, 0.7, 0.4))
	_status(_tr_status, "%d textos, %d sem tradução." % [_translations.size(), missing], missing > 0)


func _on_text_selected(index: int) -> void:
	_selected = _list.get_item_metadata(index)
	_source.text = _selected
	_translation.text = _translations.get(_selected, "")


func _on_update_translations() -> void:
	_extractor = Extractor.new()
	var result: Dictionary = _extractor.run()
	_after_write(result)
	var parts := PackedStringArray()
	for lang in result.missing:
		parts.append("%s: %d sem tradução" % [lang, result.missing[lang]])
	_status(_tr_status, "%d textos no jogo. %s." % [result.total, ", ".join(parts)], false)


func _on_save_translation() -> void:
	if _selected.is_empty():
		_status(_tr_status, "Escolha um texto na lista.", true)
		return
	var text := _translation.text
	if not text.is_empty() and _markers(text) != _markers(_selected):
		_status(_tr_status, "Os marcadores não batem com o original: %s." % ", ".join(_markers(_selected)), true)
		return
	var lang := _lang.get_item_text(_lang.selected)
	_extractor = Extractor.new()
	var result: Dictionary = _extractor.run({lang: {_selected: text}})
	_after_write(result)
	_status(_tr_status, "Salvo. %s: %d sem tradução." % [lang, result.missing.get(lang, 0)], false)


## Recarrega a lista e avisa o editor que os arquivos mudaram
func _after_write(_result: Dictionary) -> void:
	var fs := EditorInterface.get_resource_filesystem()
	fs.update_file("res://Data/i18n/textos.pot")
	for path in Extractor.po_files():
		fs.update_file(path)
	var keep := _selected
	var keep_lang := _lang.selected
	_fill_languages()
	if keep_lang >= 0 and keep_lang < _lang.item_count:
		_lang.select(keep_lang)
		_load_translations()
	_selected = keep


## %s, %d, %.2f, %% e {n}/{t}, na ordem em que aparecem
static func _markers(text: String) -> PackedStringArray:
	var re := RegEx.new()
	re.compile("%[-+0-9.]*[sdfxX%]|\\{[a-z]+\\}")
	var out := PackedStringArray()
	for m in re.search_all(text):
		out.append(m.get_string())
	return out


# ================================================================ utilidades de UI

func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _field(box: Control, caption: String, placeholder: String) -> LineEdit:
	box.add_child(_label(caption))
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	box.add_child(edit)
	return edit


func _path_field(box: Control, caption: String, default: String, filters: PackedStringArray) -> LineEdit:
	box.add_child(_label(caption))
	var row := HBoxContainer.new()
	var edit := LineEdit.new()
	edit.text = default
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	var pick := Button.new()
	pick.text = "..."
	pick.pressed.connect(_open_picker.bind(edit, filters))
	row.add_child(pick)
	box.add_child(row)
	return edit


func _open_picker(target: LineEdit, filters: PackedStringArray) -> void:
	var dialog := EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	dialog.access = EditorFileDialog.ACCESS_RESOURCES
	dialog.filters = filters
	dialog.file_selected.connect(func(path: String) -> void:
		target.text = path
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	EditorInterface.get_base_control().add_child(dialog)
	dialog.popup_file_dialog()


func _spin(row: Control, lo: float, hi: float, value: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.value = value
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spin)
	return spin


func _status(label: Label, text: String, warn: bool) -> void:
	label.text = text
	label.modulate = Color(1, 0.7, 0.4) if warn else Color(0.7, 1, 0.7)
