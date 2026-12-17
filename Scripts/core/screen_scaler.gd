# screen_scaler.gd (autoload ScreenScaler): escolhe o tamanho base da tela pela orientação,
# para o jogo ficar legível no celular. O stretch é canvas_items + expand, então a base é só
# o tamanho mínimo garantido; o lado que sobra vira área útil.
# - Deitado, tela grande: 1152x648 (o desenho original).
# - Deitado, tela baixa (celular deitado): 854x480.
# - Em pé: 540x960.
# Sem este autoload o jogo fica sempre em 1152x648 (funciona, só fica miúdo no celular).
extends Node

const LANDSCAPE := Vector2i(1152, 648)
const LANDSCAPE_SMALL := Vector2i(854, 480)
const PORTRAIT := Vector2i(540, 960)
## Abaixo desta altura (em pixels lógicos, sem a densidade da tela) usa a base pequena
const SMALL_HEIGHT := 560.0

var _current := Vector2i.ZERO
var _scale_mode := Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
## Só web e celular trocam a base; no PC a janela fica sempre na base de mesa
## (a escala do Windows faria uma janela de 648 px "parecer" baixa). simulate() liga isto.
var adaptive := OS.has_feature("web") or OS.has_feature("mobile")


func _ready() -> void:
	_scale_mode = get_tree().root.content_scale_mode
	get_tree().root.size_changed.connect(_apply)
	_apply()


func _apply() -> void:
	var win := get_tree().root
	var px := Vector2(DisplayServer.window_get_size())
	# Janela zerada (no celular, ao sair da tela cheia o canvas passa por 0x0): com stretch
	# "expand" o motor divide por zero e espalha NaN pelos Controls. Sem escala até voltar.
	if px.x < 1.0 or px.y < 1.0:
		if win.content_scale_mode != Window.CONTENT_SCALE_MODE_DISABLED:
			win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		return
	if win.content_scale_mode != _scale_mode:
		win.content_scale_mode = _scale_mode
	# Na web a escala da tela é o devicePixelRatio do navegador
	var density := maxf(DisplayServer.screen_get_scale(), 1.0)
	var logical := px / density
	var base := LANDSCAPE
	if not adaptive:
		pass
	elif logical.y > logical.x:
		base = PORTRAIT
	elif logical.y < SMALL_HEIGHT:
		base = LANDSCAPE_SMALL
	if base != _current:
		_current = base
		win.content_scale_size = base


## Só para testes: redimensiona a janela do jogo (desktop) para simular um aparelho.
## "phone_portrait", "phone_landscape", "desktop".
func simulate(preset: String) -> void:
	var sizes := {
		"phone_portrait": Vector2i(390, 844),
		"phone_landscape": Vector2i(844, 390),
		"desktop": Vector2i(1152, 648),
	}
	if sizes.has(preset):
		adaptive = preset != "desktop"
		DisplayServer.window_set_size(sizes[preset])
		_apply()
