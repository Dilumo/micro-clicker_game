# dock.gd: dock "Universe 98" do editor. Duas abas:
# - Nova janela: cria uma Win98Window na área de trabalho da cena aberta, já com o módulo
#   (cena) dentro, ícone, nome curto e encaixe no celular. Desfaz com Ctrl+Z.
# - Falas do Boss: edita Data/boss/lines.tres por categoria, uma fala por linha.
@tool
extends VBoxContainer

const Builder := preload("res://addons/universe98_tools/window_builder.gd")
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


func _ready() -> void:
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	tabs.add_child(_build_window_tab())
	tabs.add_child(_build_lines_tab())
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
		"compact_dock": "side" if _dock_option.selected == 1 else "none",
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
