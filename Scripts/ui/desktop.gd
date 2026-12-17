# desktop.gd: área de trabalho do "Universe 98". Organiza as Win98Window filhas de Windows,
# monta a barra de tarefas (Iniciar, um botão por janela, bandeja com contadores e relógio)
# e o menu Iniciar. Não conhece o conteúdo das janelas: tirar uma janela (ou o módulo dentro
# dela) só tira o botão dela.
#
# Dois arranjos, escolhidos pelo tamanho visível (o ScreenScaler, se existir, muda a base
# conforme a orientação; sem ele fica sempre o de mesa):
# - Mesa (largura >= 1000 e altura >= 560): janelas soltas, arrastáveis, barra de tarefas fina.
# - Compacto (celular): uma janela por vez ocupando a tela, o Boss preso numa faixa
#   (em cima no retrato, à esquerda deitado), barra de tarefas alta com botões grandes.
#   Em pé, a janela com compact_dock "peek" (o terminal) fica numa faixa baixa embaixo,
#   para ver o que está acontecendo sem trocar de janela.
extends Control

const COMPACT_WIDTH := 1000.0
const COMPACT_HEIGHT := 560.0
const TASKBAR_H := 38
const TASKBAR_H_COMPACT := 68
const STATUS_H := 40
const DOCK_PORTRAIT_H := 200
const DOCK_LANDSCAPE_W := 220
const PEEK_PORTRAIT_H := 150
const DESIGN_AREA := Vector2(1152, 610)

@export var windows_root: Control
@export var start_icon: Texture2D
## Janela que abre primeiro (no celular é a única à vista); vazio = a primeira da lista
@export var start_window: Win98Window

var compact := false
var portrait := false

var _windows: Array[Win98Window] = []
var _task_buttons: Dictionary = {}  # Win98Window -> Button
var _menu_items: Dictionary = {}    # Win98Window -> Button
var _active: Win98Window
var _laid_out_once := false
var _was_compact := false

var _taskbar: PanelContainer
var _task_row: HBoxContainer
var _tray: PanelContainer
var _status: PanelContainer
var _start_button: Button
var _start_menu: PanelContainer
var _menu_list: VBoxContainer
var _counter_labels: Array[Label] = []   # /bars
var _infinit_labels: Array[Label] = []   # /infinit/bars
var _clock_labels: Array[Label] = []


func _ready() -> void:
	theme = Win98.get_theme()
	if windows_root == null:
		windows_root = get_node_or_null("Windows")
	_build_taskbar()
	_build_status()
	_build_start_menu()
	for child in windows_root.get_children():
		if child is Win98Window:
			_register(child)
	# Janelas postas depois (ex.: por outro módulo) também entram
	windows_root.child_entered_tree.connect(func(child: Node) -> void:
		if child is Win98Window and not child in _windows:
			_register.call_deferred(child)
			_layout.call_deferred())
	EventBus.points_changed.connect(_on_points_changed)
	EventBus.reset_points_changed.connect(_on_reset_points_changed)
	_on_points_changed(GameState.points_bar)
	_on_reset_points_changed(GameState.reset_points)
	_start_clock()
	resized.connect(_layout)
	_layout()
	var first := _first_window()
	if first:
		first.activate()


# ---------------------------------------------------------------- janelas

func _register(w: Win98Window) -> void:
	_windows.append(w)
	w.activated.connect(_on_window_activated)
	w.minimized_changed.connect(_on_window_minimized)
	w.tree_exiting.connect(_unregister.bind(w))
	# Janela que perde o módulo de dentro some junto (o módulo foi removido do jogo)
	var id := w.get_instance_id()
	w.child_exiting_tree.connect(func(_c: Node) -> void: _check_empty.call_deferred(id))
	for child in w.get_children():
		if child is ScrollContainer:
			child.child_exiting_tree.connect(func(_c: Node) -> void: _check_empty.call_deferred(id))

	var b := Button.new()
	b.name = "task_" + w.name
	b.theme_type_variation = "TaskButton"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.text = w.get_taskbar_title()
	b.icon = w.icon
	b.expand_icon = true
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(_on_task_button.bind(w))
	_task_row.add_child(b)
	_task_buttons[w] = b

	var item := _make_menu_item(w.title, w.activate)
	item.name = "menu_" + w.name
	item.icon = w.icon
	_menu_list.add_child(item)
	_menu_list.move_child(item, _menu_items.size())
	_menu_items[w] = item
	if w.program:
		w.minimize()


func _check_empty(window_id: int) -> void:
	var w := instance_from_id(window_id) as Win98Window
	if w == null or w.is_queued_for_deletion():
		return
	for child in w.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is ScrollContainer and child.get_child_count() == 0:
			continue  # Rolagem vazia (o módulo de dentro saiu) não conta
		return
	w.queue_free()


func _unregister(w: Win98Window) -> void:
	_windows.erase(w)
	for dict in [_task_buttons, _menu_items]:
		var node: Node = dict.get(w)
		if is_instance_valid(node):
			node.queue_free()
		dict.erase(w)
	if _active == w:
		_active = null
		_activate_next.call_deferred()
	_layout.call_deferred()


func _first_window() -> Win98Window:
	if is_instance_valid(start_window) and start_window in _windows:
		return start_window
	for w in _windows:
		if w.compact_dock != "side" and not _docked(w) and not w.program:
			return w
	return _windows[0] if _windows.size() > 0 else null


func _on_window_activated(w: Win98Window) -> void:
	_active = w
	for other in _windows:
		other.set_active(other == w)
		if compact and other != w and not _docked(other) and not _docked(w):
			other.minimize()
	_refresh_task_buttons()
	_close_start_menu()


func _on_window_minimized(w: Win98Window, minimized: bool) -> void:
	if w.program and not minimized:
		EventBus.program_opened.emit(String(w.name))
	if minimized and w == _active:
		_active = null
		w.set_active(false)
		if not compact:
			_activate_next()
	_refresh_task_buttons()


func _activate_next() -> void:
	for i in range(windows_root.get_child_count() - 1, -1, -1):
		var w := windows_root.get_child(i) as Win98Window
		if w and w.visible and not w.is_queued_for_deletion():
			w.activate()
			return
	_refresh_task_buttons()


func _on_task_button(w: Win98Window) -> void:
	if w == _active and not w.is_minimized and not compact:
		w.minimize()
	else:
		w.activate()
	_refresh_task_buttons()


func _refresh_task_buttons() -> void:
	for w in _task_buttons:
		var b: Button = _task_buttons[w]
		b.set_pressed_no_signal(w == _active and not w.is_minimized)
		b.visible = not _docked(w) and not (w.program and w.is_minimized)
	_fit_task_buttons()


## Na mesa os botões têm 160 px, mas encolhem para a bandeja não sair da tela.
func _fit_task_buttons() -> void:
	if compact or _taskbar == null:
		return
	var shown := 0
	for w in _task_buttons:
		if _task_buttons[w].visible:
			shown += 1
	if shown == 0:
		return
	var free := size.x - _start_button.size.x - _tray.get_combined_minimum_size().x - 16 - shown * 4
	var width := clampf(floorf(free / shown), 48.0, 160.0)
	for w in _task_buttons:
		_task_buttons[w].custom_minimum_size.x = width


# Clique em qualquer ponto de uma janela (mesmo num botão dentro dela) a traz para a frente
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	var pos: Vector2 = event.position  # Posição do evento (o cursor do sistema pode estar em outro lugar)
	if _start_menu.visible:
		if _start_menu.get_global_rect().has_point(pos) or _start_button.get_global_rect().has_point(pos):
			return  # O próprio menu/botão cuida do clique
		_close_start_menu()
	for i in range(windows_root.get_child_count() - 1, -1, -1):
		var w := windows_root.get_child(i) as Win98Window
		if w and w.visible and w.get_global_rect().has_point(pos):
			if w != _active:
				w.activate()
			return


# ---------------------------------------------------------------- arranjo

func _layout() -> void:
	if _taskbar == null:
		return
	var s := size
	# Janela zerada (celular saindo da tela cheia, aba escondida): com stretch "expand" o motor
	# divide por zero e o tamanho vira NaN. Arrumar as janelas com isso as deixaria presas em
	# posição NaN para sempre (só o fundo aparece). Espera o próximo tamanho de verdade.
	if not s.is_finite() or s.x < 1.0 or s.y < 1.0:
		return
	compact = s.x < COMPACT_WIDTH or s.y < COMPACT_HEIGHT
	portrait = s.y > s.x
	var bar_h := TASKBAR_H_COMPACT if compact else TASKBAR_H
	var top := STATUS_H if (compact and portrait) else 0

	# Estilo antes do tamanho: o mínimo dos botões muda com o modo e limitaria a barra
	theme = Win98.get_theme(compact)
	_status.visible = compact and portrait
	_tray.visible = not (compact and portrait)
	_style_for_mode()
	_taskbar.position = Vector2(0, s.y - bar_h)
	_taskbar.size = Vector2(s.x, bar_h)
	_status.position = Vector2.ZERO
	_status.size = Vector2(s.x, STATUS_H)
	windows_root.position = Vector2(0, top)
	windows_root.size = Vector2(s.x, s.y - bar_h - top)

	for w in _windows:
		w.set_compact(compact)
	if compact:
		_layout_compact()
	elif not _laid_out_once or _was_compact or _has_broken_window():
		_layout_desktop()
	else:
		_clamp_windows()
	_was_compact = compact
	_laid_out_once = true
	_refresh_task_buttons()


func _layout_desktop() -> void:
	var area := windows_root.size
	var offset := ((area - DESIGN_AREA) / 2.0).max(Vector2.ZERO).floor()
	for w in _windows:
		w.place(Rect2(w.desktop_rect.position + offset, w.desktop_rect.size))
		if not w.program:
			w.restore()
	if _active:
		_active.activate()


## Janela com posição ou tamanho inválido (NaN) precisa voltar ao lugar de mesa.
func _has_broken_window() -> bool:
	for w in _windows:
		if not (w.position.is_finite() and w.size.is_finite()):
			return true
	return false


func _clamp_windows() -> void:
	var area := windows_root.size
	for w in _windows:
		w.position.x = clampf(w.position.x, 60 - w.size.x, maxf(area.x - 60, 0))
		w.position.y = clampf(w.position.y, 0, maxf(area.y - Win98Window.TITLE_H, 0))


## Presa numa faixa agora (só no modo compacto; "peek" só em pé).
func _docked(w: Win98Window) -> bool:
	if not compact:
		return false
	return w.compact_dock == "side" or (w.compact_dock == "peek" and portrait)


func _layout_compact() -> void:
	var area := windows_root.size
	var dock: Win98Window = null
	var peek: Win98Window = null
	for w in _windows:
		if not _docked(w):
			continue
		if w.compact_dock == "peek":
			if peek == null:
				peek = w
		elif dock == null:
			dock = w
	var main := Rect2(Vector2.ZERO, area)
	if peek:
		main.size.y -= PEEK_PORTRAIT_H
		peek.place(Rect2(0, main.end.y, area.x, PEEK_PORTRAIT_H))
		peek.restore()
	if dock:
		var dock_rect: Rect2
		if portrait:
			dock_rect = Rect2(0, 0, area.x, DOCK_PORTRAIT_H)
			main = Rect2(0, DOCK_PORTRAIT_H, area.x, main.size.y - DOCK_PORTRAIT_H)
		else:
			dock_rect = Rect2(0, 0, DOCK_LANDSCAPE_W, main.size.y)
			main = Rect2(DOCK_LANDSCAPE_W, 0, area.x - DOCK_LANDSCAPE_W, main.size.y)
		dock.place(dock_rect)
		dock.restore()
	for w in _windows:
		if w != dock and w != peek:
			w.place(main)
	# Uma janela principal por vez
	var shown := _active if (_active and not _docked(_active) and not _active.is_minimized) else _first_window()
	for w in _windows:
		if w != dock and w != peek and w != shown:
			w.minimize()
	if shown:
		shown.activate()


func _style_for_mode() -> void:
	var task_h := 56 if compact else 28
	var font := 17 if compact else 15
	for w in _task_buttons:
		var b: Button = _task_buttons[w]
		b.custom_minimum_size = Vector2(0 if compact else 160, task_h)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_FILL
		b.add_theme_font_size_override("font_size", font)
		b.add_theme_constant_override("icon_max_width", 28 if compact else 18)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if compact else VERTICAL_ALIGNMENT_CENTER
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if compact else HORIZONTAL_ALIGNMENT_LEFT
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER if compact else HORIZONTAL_ALIGNMENT_LEFT
	_start_button.custom_minimum_size = Vector2(76 if compact else 84, task_h)
	_start_button.add_theme_font_size_override("font_size", font)
	for item in _menu_list.get_children():
		if item is Button:
			item.custom_minimum_size = Vector2(260 if compact else 220, 52 if compact else 30)
			item.add_theme_font_size_override("font_size", 19 if compact else 16)


# ---------------------------------------------------------------- barra de tarefas

func _build_taskbar() -> void:
	_taskbar = PanelContainer.new()
	_taskbar.name = "Taskbar"
	_taskbar.add_theme_stylebox_override("panel", BevelBox.make(Win98.FACE, false, 3))
	add_child(_taskbar)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 4)
	_taskbar.add_child(row)

	_start_button = Button.new()
	_start_button.name = "btn_start"
	_start_button.text = I18n.key("Start")
	_start_button.icon = start_icon
	_start_button.expand_icon = true
	_start_button.add_theme_constant_override("icon_max_width", 20)
	_start_button.toggle_mode = true
	_start_button.focus_mode = Control.FOCUS_NONE
	_start_button.toggled.connect(_on_start_toggled)
	row.add_child(_start_button)

	_task_row = HBoxContainer.new()
	_task_row.name = "Tasks"
	_task_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_task_row.add_theme_constant_override("separation", 4)
	row.add_child(_task_row)

	_tray = PanelContainer.new()
	_tray.name = "Tray"
	_tray.add_theme_stylebox_override("panel", BevelBox.make(Win98.FACE, true, 6, true))
	row.add_child(_tray)
	_tray.add_child(_make_counters(15))


func _build_status() -> void:
	_status = PanelContainer.new()
	_status.name = "Status"
	_status.add_theme_stylebox_override("panel", BevelBox.make(Color("101814"), false, 6))
	add_child(_status)
	_status.add_child(_make_counters(20, true))


func _make_counters(font_size: int, on_dark := false) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	var bars := _counter(font_size, on_dark)
	var infinit := _counter(font_size, on_dark)
	var clock := _counter(font_size, on_dark)
	if on_dark:
		bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		infinit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(bars)
	box.add_child(infinit)
	box.add_child(clock)
	bars.name = "lbl_bars"
	infinit.name = "lbl_infinit"
	clock.name = "lbl_clock"
	_counter_labels.append(bars)
	_infinit_labels.append(infinit)
	_clock_labels.append(clock)
	return box


func _counter(font_size: int, on_dark: bool) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Win98.ACCENT if on_dark else Color.BLACK)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _on_points_changed(points: int) -> void:
	for l in _counter_labels:
		l.text = "/bars: %d" % points


func _on_reset_points_changed(value: int) -> void:
	for l in _infinit_labels:
		l.text = "/infinit/bars: %d" % value


# Relógio da bandeja: um Timer de 15 s em vez de checar por quadro
func _start_clock() -> void:
	var t := Timer.new()
	t.wait_time = 15.0
	t.autostart = true
	t.timeout.connect(_update_clock)
	add_child(t)
	_update_clock()


func _update_clock() -> void:
	var now := Time.get_time_dict_from_system()
	for l in _clock_labels:
		l.text = "%02d:%02d" % [now.hour, now.minute]


# ---------------------------------------------------------------- menu Iniciar

func _build_start_menu() -> void:
	_start_menu = PanelContainer.new()
	_start_menu.name = "StartMenu"
	_start_menu.visible = false
	add_child(_start_menu)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 0)
	_start_menu.add_child(row)
	# Faixa lateral do 98, com o nome do sistema na vertical
	var band := ColorRect.new()
	band.color = Win98.TITLE_A
	band.custom_minimum_size = Vector2(26, 0)
	row.add_child(band)
	var band_label := Label.new()
	band_label.text = "Universe98"
	band_label.add_theme_color_override("font_color", Color("c0c0c0"))
	band_label.add_theme_font_size_override("font_size", 18)
	band_label.rotation = -PI / 2
	band.add_child(band_label)
	band.resized.connect(func() -> void: band_label.position = Vector2(3, band.size.y - 6))

	_menu_list = VBoxContainer.new()
	_menu_list.name = "Items"
	_menu_list.add_theme_constant_override("separation", 0)
	row.add_child(_menu_list)
	_menu_list.add_child(HSeparator.new())
	var save := _make_menu_item(I18n.key("Save Universe"), func() -> void:
		EventBus.save_requested.emit())
	save.name = "menu_save"
	_menu_list.add_child(save)
	var shutdown := _make_menu_item(I18n.key("Shut Down Universe..."), func() -> void:
		EventBus.shutdown_requested.emit())
	shutdown.name = "menu_shutdown"
	_menu_list.add_child(shutdown)


func _make_menu_item(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.theme_type_variation = "MenuItem"
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 22)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		_close_start_menu()
		action.call())
	return b


func _on_start_toggled(on: bool) -> void:
	if not on:
		_start_menu.visible = false
		return
	_style_for_mode()
	_start_menu.reset_size()
	_start_menu.visible = true
	_start_menu.move_to_front()
	_start_menu.position = Vector2(2, _taskbar.position.y - _start_menu.get_combined_minimum_size().y)


func _close_start_menu() -> void:
	if _start_menu and _start_menu.visible:
		_start_menu.visible = false
		_start_button.set_pressed_no_signal(false)
