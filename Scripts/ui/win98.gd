# win98.gd: paleta e tema "Universe 98" (Windows 98 corrompido), montados em código uma vez
# e reaproveitados (cache estático). Quem quiser o visual aplica Win98.get_theme() na raiz.
class_name Win98
extends RefCounted

const FACE := Color("c0c0c0")
const FACE_LIGHT := Color("dfdfdf")
const SHADOW := Color("808080")
const TITLE_A := Color("000080")      # Azul do título ativo...
const TITLE_B := Color("10847e")      # ...que escorre para o verde-água da dimensão
const TITLE_INACTIVE_A := Color("808080")
const TITLE_INACTIVE_B := Color("b5b5b5")
const ACCENT := Color("73d0a6")       # Verde dos contadores do jogo
const TERMINAL_BG := Color("0c0c0c")
const TERMINAL_FG := Color("c0c0c0")
const FONT := preload("res://Assets/Fonts/Born2bSportyFS.otf")

static var _themes: Dictionary = {}  # large(bool) -> Theme
static var _mono: Font


## Fonte de terminal: monoespaçada do sistema; onde não houver (web), cai na fonte do jogo.
static func mono_font() -> Font:
	if _mono == null:
		var sys := SystemFont.new()
		sys.font_names = PackedStringArray(["Consolas", "Lucida Console", "Courier New", "DejaVu Sans Mono", "monospace"])
		sys.fallbacks = [FONT]
		_mono = sys
	return _mono


## large = textos maiores, para o modo compacto (celular)
static func get_theme(large := false) -> Theme:
	if _themes.has(large):
		return _themes[large]
	var t := Theme.new()
	var up := 4 if large else 0
	t.default_font = FONT
	t.default_font_size = 16 + up

	# Botões em relevo que afundam ao apertar
	var normal := BevelBox.make(FACE, false, 6)
	var pressed := BevelBox.make(FACE, true, 6)
	pressed.content_margin_top = 7
	pressed.content_margin_left = 7
	var hover := BevelBox.make(Color("cacaca"), false, 6)
	for type in ["Button"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, normal)
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, Color.BLACK)
		t.set_color("font_hover_color", type, Color.BLACK)
		t.set_color("font_pressed_color", type, Color.BLACK)
		t.set_color("font_hover_pressed_color", type, Color.BLACK)
		t.set_color("font_focus_color", type, Color.BLACK)
		t.set_color("font_disabled_color", type, SHADOW)
		t.set_color("icon_normal_color", type, Color.WHITE)

	# Botão da barra de tarefas: alinhado à esquerda, afundado quando é a janela ativa
	t.set_type_variation("TaskButton", "Button")
	t.set_constant("h_separation", "TaskButton", 6)
	t.set_stylebox("normal", "TaskButton", normal)
	t.set_stylebox("pressed", "TaskButton", _dithered_pressed())
	t.set_stylebox("hover_pressed", "TaskButton", _dithered_pressed())

	# Itens do menu Iniciar: chapados, azul no hover
	t.set_type_variation("MenuItem", "Button")
	var flat := StyleBoxFlat.new()
	flat.bg_color = FACE
	flat.set_content_margin_all(6)
	flat.content_margin_left = 10
	var sel := flat.duplicate() as StyleBoxFlat
	sel.bg_color = TITLE_A
	t.set_stylebox("normal", "MenuItem", flat)
	t.set_stylebox("hover", "MenuItem", sel)
	t.set_stylebox("pressed", "MenuItem", sel)
	t.set_stylebox("hover_pressed", "MenuItem", sel)
	t.set_color("font_hover_color", "MenuItem", Color.WHITE)
	t.set_color("font_pressed_color", "MenuItem", Color.WHITE)
	t.set_color("font_hover_pressed_color", "MenuItem", Color.WHITE)

	# Janelas e painéis
	t.set_stylebox("panel", "Panel", BevelBox.make(FACE, false, 4))
	t.set_stylebox("panel", "PanelContainer", BevelBox.make(FACE, false, 4))
	t.set_type_variation("SunkenPanel", "PanelContainer")
	t.set_stylebox("panel", "SunkenPanel", BevelBox.make(Color.WHITE, true, 4))
	t.set_type_variation("ScreenPanel", "PanelContainer")
	t.set_stylebox("panel", "ScreenPanel", BevelBox.make(Color("142019"), true, 2))
	t.set_type_variation("TerminalPanel", "PanelContainer")
	t.set_stylebox("panel", "TerminalPanel", BevelBox.make(TERMINAL_BG, true, 6))
	t.set_type_variation("RowPanel", "PanelContainer")
	t.set_stylebox("panel", "RowPanel", BevelBox.make(FACE, false, 8, true))

	# Texto
	t.set_color("font_color", "Label", Color.BLACK)
	t.set_type_variation("TitleLabel", "Label")
	t.set_color("font_color", "TitleLabel", Color.WHITE)
	t.set_font_size("font_size", "TitleLabel", 16 + up)
	t.set_type_variation("SmallLabel", "Label")
	t.set_font_size("font_size", "SmallLabel", 13 + up)
	t.set_color("font_color", "SmallLabel", Color("404040"))
	t.set_type_variation("ScreenLabel", "Label")
	t.set_color("font_color", "ScreenLabel", ACCENT)
	t.set_font_size("font_size", "ScreenLabel", 14 + up)
	t.set_type_variation("TrayLabel", "Label")
	t.set_color("font_color", "TrayLabel", Color.BLACK)
	t.set_font_size("font_size", "TrayLabel", 15 + up)

	# Rolagem e barra de progresso
	var track := StyleBoxFlat.new()
	track.bg_color = FACE_LIGHT
	track.set_content_margin_all(0)
	var grabber := BevelBox.make(FACE, false, 0)
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, track)
		t.set_stylebox("scroll_focus", sb, track)
		t.set_stylebox("grabber", sb, grabber)
		t.set_stylebox("grabber_highlight", sb, grabber)
		t.set_stylebox("grabber_pressed", sb, grabber)
	t.set_stylebox("background", "ProgressBar", BevelBox.make(Color.WHITE, true, 2))
	var fill := StyleBoxFlat.new()
	fill.bg_color = TITLE_A
	fill.set_expand_margin_all(-2)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_color("font_color", "ProgressBar", Color.BLACK)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 6)

	# Dica (tooltip) amarela do 98
	var tip := StyleBoxFlat.new()
	tip.bg_color = Color("ffffe1")
	tip.set_border_width_all(1)
	tip.border_color = Color.BLACK
	tip.set_content_margin_all(4)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", Color.BLACK)
	_themes[large] = t
	return t


static func _dithered_pressed() -> BevelBox:
	var b := BevelBox.make(Color("e8e8e8"), true, 6)
	return b
