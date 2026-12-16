# auto_bars_container.gd: módulo das barras automáticas (fica no AutoBarsContainer do gameplay).
# Cria uma barra quando um efeito pede (EventBus.auto_bar_requested) e restaura as barras
# salvas ao abrir o gameplay. Os dados de cada barra ficam em Data/auto_bar/<key>.tres.
# Tirar este nó tira as barras automáticas; o resto do jogo segue.
extends Container

const AUTO_BAR_SCENE := preload("res://Scenes/auto_bar.tscn")
const DATA_DIR := "res://Data/auto_bar"


var _placeholder: Label


func _ready() -> void:
	_placeholder = Label.new()
	_placeholder.name = "Empty"
	_placeholder.text = I18n.key("No processes running.\nInstall one from the Patch Store.")
	_placeholder.theme_type_variation = "SmallLabel"
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_placeholder)
	_restore()
	EventBus.auto_bar_requested.connect(_on_auto_bar_requested)


func _restore() -> void:
	var saved: Dictionary = GameState.get_auto_bars()
	for bar_name in saved:
		var state: Dictionary = saved[bar_name]
		var data := _load_data(str(state.get("key", "")))
		if data == null:
			push_warning("[AutoBars] Barra salva sem dados: %s" % bar_name)
			continue
		data.bar_name = str(state.get("bar_name", data.bar_name))
		_spawn(data, state, false)


func _on_auto_bar_requested(data: Resource) -> void:
	if data is AutoBarData:
		_spawn(data.duplicate(), {}, true)


func _spawn(data: AutoBarData, state: Dictionary, announce: bool) -> void:
	var bar := AUTO_BAR_SCENE.instantiate()
	_placeholder.visible = false
	add_child(bar)
	bar.setup(data, state)
	if announce:
		bar.play_spawn_sound()
		EventBus.notify.emit("System", tr("New process online: %s") % tr(data.bar_name), "unlock")


## Cria uma barra pelos dados em Data/auto_bar/<key>.tres (público para testes e ferramentas).
func spawn_by_key(key: String) -> bool:
	var data := _load_data(key)
	if data == null:
		return false
	_spawn(data, {}, true)
	return true


func _load_data(key: String) -> AutoBarData:
	var path := "%s/%s.tres" % [DATA_DIR, key]
	if key.is_empty() or not ResourceLoader.exists(path):
		return null
	return (load(path) as AutoBarData).duplicate()
