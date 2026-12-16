# shader_layer.gd: ruído de TV por cima da tela. Desligado em celular (nativo ou navegador),
# onde um quad de tela cheia por quadro pesa mais que o efeito vale.
extends ColorRect

@export var disable_on_mobile := true


func _ready() -> void:
	add_to_group("screen_noise")
	if disable_on_mobile and is_mobile():
		visible = false


static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
