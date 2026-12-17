# win98_window.gd: janela do Windows 98 que embrulha um módulo do jogo.
# Os filhos postos na cena ocupam o corpo da janela; a moldura e a barra de título são
# internas (não aparecem em get_children nem mudam os caminhos dos nós de dentro).
# Arrasta pela barra de título, minimiza para a barra de tarefas e maximiza com dois cliques.
# Não conhece a área de trabalho: quem organiza (Desktop) chama os métodos públicos.
# No modo compacto (celular) fica maximizada, sem arrastar e sem os botões do título.
class_name Win98Window
extends Container

signal activated(window: Win98Window)
signal minimized_changed(window: Win98Window, is_minimized: bool)

@export var title := "Window":
	set(value):
		title = value
		if _title_label:
			_title_label.text = value
@export var icon: Texture2D
## Nome curto para o botão da barra de tarefas (vazio = título)
@export var short_title := ""
## Posição e tamanho na área de trabalho de 1152x648
@export var desktop_rect := Rect2(20, 20, 400, 300)
@export var min_window_size := Vector2(180, 110)
## No modo compacto, fica presa numa faixa em vez de disputar a tela:
## "side" sempre (em cima no celular em pé, à esquerda deitado); "peek" só no celular em pé,
## numa faixa baixa logo acima da barra de tarefas (deitado é uma janela normal)
@export_enum("none", "side", "peek") var compact_dock := "none"
## Programa: começa fechado, abre pelo menu Iniciar, tem botão de fechar e só aparece na
## barra de tarefas enquanto aberto
@export var program := false

const FRAME := 3
const TITLE_H := 24
const TITLE_H_COMPACT := 30

var active := false
var is_minimized := false
var is_maximized := false
var compact := false

var _title_bar: Control
var _title_label: Label
var _icon_rect: TextureRect
var _buttons: HBoxContainer
var _dragging := false
var _drag_offset := Vector2.ZERO
var _restore_rect := Rect2()
var _shown_title := ""


func _ready() -> void:
	add_to_group("win98_window")
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_title_bar()
	position = desktop_rect.position
	size = desktop_rect.size


func _get_minimum_size() -> Vector2:
	return min_window_size


func _title_height() -> int:
	return TITLE_H_COMPACT if compact else TITLE_H


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_SORT_CHILDREN:
			if _title_bar == null:
				return
			var th := _title_height()
			_title_bar.position = Vector2(FRAME, FRAME)
			_title_bar.size = Vector2(size.x - FRAME * 2, th)
			var body := Rect2(FRAME + 1, FRAME + th + 2, size.x - FRAME * 2 - 2, size.y - FRAME * 2 - th - 3)
			for child in get_children():
				if child is Control and child.visible and not child.top_level:
					fit_child_in_rect(child, body)
		NOTIFICATION_DRAW:
			draw_style_box(_frame_box(), Rect2(Vector2.ZERO, size))


static var _frame: BevelBox
static func _frame_box() -> BevelBox:
	if _frame == null:
		_frame = BevelBox.make(Win98.FACE, false, 0)
	return _frame


# ---------------------------------------------------------------- barra de título

func _build_title_bar() -> void:
	_title_bar = Control.new()
	_title_bar.name = "TitleBar"
	_title_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_bar.draw.connect(_draw_title_bar)
	_title_bar.gui_input.connect(_on_title_input)
	add_child(_title_bar, false, Node.INTERNAL_MODE_FRONT)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 4
	row.offset_right = -2
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_bar.add_child(row)

	_icon_rect = TextureRect.new()
	_icon_rect.texture = icon
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.custom_minimum_size = Vector2(18, 18)
	_icon_rect.visible = icon != null
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon_rect)

	_title_label = Label.new()
	_title_label.theme_type_variation = "TitleLabel"
	_title_label.text = title
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.clip_text = true
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_title_label)

	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 2)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_buttons)
	_buttons.add_child(_make_caption_button("min", minimize))
	_buttons.add_child(_make_caption_button("max", toggle_maximized))
	if program:
		_buttons.add_child(_make_caption_button("close", minimize))


func _make_caption_button(glyph: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = "btn_" + glyph
	b.custom_minimum_size = Vector2(20, 18)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", BevelBox.make(Win98.FACE, false, 0, false))
	b.add_theme_stylebox_override("hover", BevelBox.make(Win98.FACE, false, 0, false))
	b.add_theme_stylebox_override("pressed", BevelBox.make(Win98.FACE, true, 0, false))
	b.pressed.connect(action)
	b.draw.connect(_draw_glyph.bind(b, glyph))
	return b


func _draw_glyph(b: Button, glyph: String) -> void:
	var c := (b.size / 2.0).floor() + (Vector2.ONE if b.button_pressed else Vector2.ZERO)
	match glyph:
		"min":
			b.draw_rect(Rect2(c.x - 4, c.y + 2, 7, 2), Color.BLACK)
		"max":
			b.draw_rect(Rect2(c.x - 5, c.y - 5, 10, 9), Color.BLACK, false, 1.0)
			b.draw_rect(Rect2(c.x - 5, c.y - 5, 10, 2), Color.BLACK)
		"close":
			b.draw_line(c + Vector2(-4, -4), c + Vector2(4, 4), Color.BLACK, 2.0)
			b.draw_line(c + Vector2(4, -4), c + Vector2(-4, 4), Color.BLACK, 2.0)


func _draw_title_bar() -> void:
	var s := _title_bar.size
	var a := Win98.TITLE_A if active else Win98.TITLE_INACTIVE_A
	var b := Win98.TITLE_B if active else Win98.TITLE_INACTIVE_B
	_title_bar.draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]),
		PackedColorArray([a, b, b, a]))


func _on_title_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			activate()
			if event.double_click and not compact:
				toggle_maximized()
				return
			_dragging = not compact and not is_maximized
			_drag_offset = event.global_position - global_position
		else:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var area := (get_parent() as Control).size if get_parent() is Control else get_viewport_rect().size
		var target: Vector2 = event.global_position - _drag_offset - (get_parent() as Control).global_position
		# Sempre sobra um pedaço da barra de título para pegar de volta
		target.x = clampf(target.x, 60 - size.x, area.x - 60)
		target.y = clampf(target.y, 0, area.y - TITLE_H)
		position = target


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		activate()


# ---------------------------------------------------------------- API para a área de trabalho

func activate() -> void:
	if is_minimized:
		restore()
	move_to_front()
	activated.emit(self)


func set_active(value: bool) -> void:
	if active != value:
		active = value
		_title_bar.queue_redraw()


func minimize() -> void:
	if is_minimized:
		return
	is_minimized = true
	visible = false
	minimized_changed.emit(self, true)


func restore() -> void:
	if not is_minimized:
		return
	is_minimized = false
	visible = true
	minimized_changed.emit(self, false)


func toggle_maximized() -> void:
	if compact:
		return
	is_maximized = not is_maximized
	if is_maximized:
		_restore_rect = Rect2(position, size)
		var area: Vector2 = (get_parent() as Control).size
		position = Vector2.ZERO
		size = area
	else:
		position = _restore_rect.position
		size = _restore_rect.size
	activate()


## Modo compacto (celular): sem moldura móvel, sem botões; o Desktop define o retângulo.
func set_compact(value: bool) -> void:
	compact = value
	_buttons.visible = not value
	_dragging = false
	if value:
		is_maximized = false
	queue_sort()


func place(rect: Rect2) -> void:
	# Pelos offsets (âncoras no canto): com position e size, um NaN que tenha entrado num
	# deles contamina o outro e a janela nunca mais volta para a tela
	offset_left = rect.position.x
	offset_top = rect.position.y
	offset_right = rect.end.x
	offset_bottom = rect.end.y


## Título temporário (usado pela corrupção); vazio volta ao normal.
func glitch_title(text: String) -> void:
	_title_label.text = text if not text.is_empty() else title


var _glitch_tween: Tween

## Tremida curta e tinta de cor (corrupção). Volta exatamente ao lugar de antes.
func glitch_shake(strength: float, duration: float, tint := Color.WHITE) -> void:
	if _dragging or (_glitch_tween and _glitch_tween.is_running()):
		return
	var home := position
	_glitch_tween = create_tween()
	var steps := maxi(int(duration / 0.04), 1)
	for i in steps:
		_glitch_tween.tween_callback(func() -> void:
			position = home + Vector2(randf_range(-strength, strength), randf_range(-strength * 0.5, strength * 0.5)).round()
			modulate = tint)
		_glitch_tween.tween_interval(0.04)
	_glitch_tween.tween_callback(func() -> void:
		position = home
		modulate = Color.WHITE)


func get_taskbar_title() -> String:
	return short_title if not short_title.is_empty() else title
