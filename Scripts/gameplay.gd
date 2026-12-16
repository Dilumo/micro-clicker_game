# gameplay.gd: tela principal (a área de trabalho do Universe 98). Só cuida da navegação;
# contadores, janelas e módulos (barra, processos, loja, Boss, terminal) vivem em Desktop.
extends Control

@export var audio_music: Node


func _ready() -> void:
	if audio_music:
		audio_music.add_to_group("music")
	EventBus.shutdown_requested.connect(_go_to_reset_scene)
	EventBus.gameplay_started.emit()


func _go_to_reset_scene() -> void:
	EventBus.save_requested.emit()
	GameManagement.go_to_scene("res://Scenes/reset_upgrad_scene.tscn")
