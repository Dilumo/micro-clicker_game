# boot_power.gd: primeira tela. O universo está desligado até alguém clicar no botão.
# Na web o navegador só libera áudio depois de um gesto do usuário: este clique é ele.
# Clique, toque ou qualquer tecla ligam.
extends Control

## Com save vai direto para o carregamento; sem save, para a intro
const LOADING_SCENE := "res://Scenes/loading.tscn"
const INTRO_SCENE := "res://Scenes/main.tscn"

@onready var power_button: Button = %PowerButton
@onready var hint: Label = %Hint

var _booting := false


## Nome público do jogo (janela e aba do navegador). O nome interno do projeto continua
## "micro-clicker" porque é ele que define a pasta do save.
const GAME_TITLE := "Click for the Boss"


func _ready() -> void:
	# Adiado: o motor grava o nome do projeto no título logo depois do primeiro _ready
	DisplayServer.window_set_title.call_deferred(GAME_TITLE)
	power_button.pressed.connect(_power_on)
	_add_language_switch()
	power_button.grab_focus()
	# Texto piscando como num monitor em standby
	var blink := create_tween().set_loops()
	blink.tween_property(hint, "modulate:a", 0.25, 0.8)
	blink.tween_property(hint, "modulate:a", 1.0, 0.8)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_power_on()


func _power_on() -> void:
	if _booting:
		return
	_booting = true
	power_button.disabled = true
	hint.text = "..."
	var tween := create_tween()
	tween.tween_property(self, "modulate", Color(1.6, 1.6, 1.6), 0.08)
	tween.tween_property(self, "modulate", Color.BLACK, 0.35)
	var next := LOADING_SCENE if SaveSystem.has_save() else INTRO_SCENE
	tween.tween_callback(GameManagement.go_to_scene.bind(next))


## Seletor de idioma discreto no rodapé (só com o autoload Language).
func _add_language_switch() -> void:
	var lang := get_node_or_null("/root/Language")
	if lang == null:
		return
	var row := HBoxContainer.new()
	row.name = "LanguageSwitch"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.offset_top = -56
	row.offset_bottom = -16
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(row)
	var group := ButtonGroup.new()
	for code in lang.LANGUAGES:
		var b := Button.new()
		b.name = "lang_" + code
		b.text = lang.LANGUAGES[code]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.flat = true
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = code == lang.current
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_color_override("font_color", Color("4d7a63"))
		b.add_theme_color_override("font_pressed_color", Color("73d0a6"))
		b.add_theme_color_override("font_hover_color", Color("a8e8c9"))
		b.add_theme_color_override("font_hover_pressed_color", Color("a8e8c9"))
		b.pressed.connect(lang.set_language.bind(code))
		row.add_child(b)
