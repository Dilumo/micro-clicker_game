# kernel.gd: programa "KERNEL.SYS". A segunda camada de prestígio: formatar o universo apaga
# até os /infinit/bars e a árvore de reset, e paga em /kernel/patches, que compram upgrades
# que mudam as regras (Data/kernel/kernel_upgrades.tres). Formatar pede dois cliques e
# recarrega o universo pela tela de carregamento. Tirar a janela tira o prestígio profundo.
extends VBoxContainer

const RELOAD_SCENE := "res://Scenes/loading.tscn"

@export var upgrades: KernelUpgradeList

var _header: Label
var _format_button: Button
var _format_armed := false
var _rows: Dictionary = {}  # id -> {button, level}


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	_header = ProgramUI.label("")
	_header.name = "Header"
	add_child(_header)
	_format_button = ProgramUI.touch_button(I18n.key("FORMAT C:\\UNIVERSE"), 40)
	_format_button.name = "btnFormat"
	_format_button.pressed.connect(_on_format_pressed)
	add_child(_format_button)
	add_child(HSeparator.new())
	var col := ProgramUI.scroll_column(self, "Upgrades")
	if upgrades:
		for u in upgrades.upgrades:
			_add_row(col, u)
	EventBus.reset_points_changed.connect(_refresh.unbind(1))
	EventBus.kernel_changed.connect(_refresh)
	visibility_changed.connect(_refresh)
	_refresh()


func _add_row(col: Control, u: KernelUpgrade) -> void:
	var panel := PanelContainer.new()
	panel.name = "row_" + u.id
	panel.theme_type_variation = "RowPanel"
	col.add_child(panel)
	var row := HBoxContainer.new()
	panel.add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	var name_l := ProgramUI.label(u.title)
	texts.add_child(name_l)
	texts.add_child(ProgramUI.label(u.description, "SmallLabel"))
	var b := ProgramUI.touch_button("", 40)
	b.name = "btnBuy"
	b.custom_minimum_size.x = 96
	b.pressed.connect(buy.bind(u.id))
	row.add_child(b)
	_rows[u.id] = {"button": b, "name": name_l, "data": u}


func _refresh() -> void:
	if not is_inside_tree():
		return
	var gain := GameState.format_gain()
	_header.text = tr("/kernel/patches: %d\n/infinit/bars earned since last format: %d (need %d)\nFormat now: +%d /kernel/patches") % [
		GameState.kernel_patches, GameState.infinit_earned, GameState.FORMAT_MIN_INFINIT, gain]
	_format_button.disabled = gain <= 0
	if gain <= 0:
		_disarm()
	for id in _rows:
		var r: Dictionary = _rows[id]
		var u: KernelUpgrade = r.data
		var level := GameState.get_kernel_level(id)
		r.name.text = "%s  [%d/%d]" % [tr(u.title), level, u.max_level]
		var b: Button = r.button
		if level >= u.max_level:
			b.text = I18n.key("MAX")
			b.disabled = true
		else:
			var c := u.cost_at(level)
			b.text = (tr("%d patch") if c == 1 else tr("%d patches")) % c
			b.disabled = GameState.kernel_patches < c


## Compra um upgrade do kernel pelo id (público para testes).
func buy(id: String) -> bool:
	if not _rows.has(id):
		return false
	var u: KernelUpgrade = _rows[id].data
	var level := GameState.get_kernel_level(id)
	if level >= u.max_level:
		return false
	return GameState.buy_kernel_upgrade(id, u.cost_at(level))


func _on_format_pressed() -> void:
	if not _format_armed:
		_format_armed = true
		_format_button.text = I18n.key("Everything will be erased. Even the meaning. Click again.")
		get_tree().create_timer(4.0).timeout.connect(_disarm)
		return
	format_now()


func _disarm() -> void:
	_format_armed = false
	if _format_button:
		_format_button.text = I18n.key("FORMAT C:\\UNIVERSE")


## Formata já (público para testes). Devolve os patches ganhos.
func format_now() -> int:
	var gain := GameState.format_universe()
	if gain <= 0:
		return 0
	EventBus.notify.emit("System", tr("C:\\UNIVERSE formatted. %d /kernel/patches recovered from the wreckage.") % gain, "system")
	EventBus.save_requested.emit()
	GameManagement.go_to_scene(RELOAD_SCENE)
	return gain

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()
