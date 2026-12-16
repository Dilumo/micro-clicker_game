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
