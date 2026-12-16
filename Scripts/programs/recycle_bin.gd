# recycle_bin.gd: programa "Recycle Bin". Arquivos que a realidade jogou fora (Data/programs/
# recycle_bin.tres) aparecem conforme o universo avança. Abrir um avisa o EventBus (o Boss
# comenta, se existir). Tirar a janela tira o programa.
extends VBoxContainer

@export var files: LoreFiles

var _list: VBoxContainer
var _viewer: RichTextLabel
var _buttons: Array[Button] = []


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	add_child(ProgramUI.label(I18n.key("Items in the bin are not deleted. Nothing is ever deleted. It just stops mattering."), "SmallLabel"))
	_list = ProgramUI.scroll_column(self, "Files")
	_list.get_parent().size_flags_stretch_ratio = 0.8
	var panel := PanelContainer.new()
	panel.theme_type_variation = "SunkenPanel"
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(panel)
	_viewer = RichTextLabel.new()
	_viewer.name = "Viewer"
	_viewer.bbcode_enabled = false
	_viewer.fit_content = false
	_viewer.scroll_active = true
	_viewer.text = I18n.key("Select a file.")
	_viewer.add_theme_color_override("default_color", Color.BLACK)
	panel.add_child(_viewer)
	if files:
		for i in files.names.size():
			var b := ProgramUI.touch_button(files.names[i])
			b.name = "file_%d" % i
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.pressed.connect(open_file.bind(i))
			_list.add_child(b)
			_buttons.append(b)
	EventBus.clicks_changed.connect(_refresh.unbind(1))
	EventBus.reset_points_changed.connect(_refresh.unbind(1))
	visibility_changed.connect(_refresh)
	_refresh()


func _progress() -> int:
	return GameState.clicks + GameState.reset_points * 1000


func is_unlocked(i: int) -> bool:
	return i < files.unlocks.size() and _progress() >= files.unlocks[i]


func _refresh() -> void:
	if not is_visible_in_tree():
		return  # Só redesenha quando alguém olha (visibility_changed chama de novo)
	for i in _buttons.size():
		var open := is_unlocked(i)
		_buttons[i].disabled = not open
		_buttons[i].text = files.names[i] if open else tr("~%s.TMP (still being written by reality)") % str(i).pad_zeros(3)


## Abre o arquivo i (público para testes). Devolve false se ainda não liberou.
func open_file(i: int) -> bool:
	if files == null or not is_unlocked(i):
		return false
	_viewer.text = "%s\n\n%s" % [tr(files.names[i]), tr(files.texts[i])]
	EventBus.lore_file_opened.emit(files.names[i])
	return true
