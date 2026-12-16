# gameplay.gd: tela principal. Só cuida do HUD de pontos e da navegação;
# barras, loja, Boss e LOG são módulos independentes dentro da cena.
extends Control

@export var button_reset: Button
@export var audio_music: AudioStreamPlayer2D

@onready var label_bar_points: Label = $Main/top_bar/lblProgressBarPoints
@onready var label_infinit_bar_points: Label = $Main/top_bar/lblInfinitBarPoints


func _ready() -> void:
	EventBus.points_changed.connect(_on_points_changed)
	EventBus.reset_points_changed.connect(_on_reset_points_changed)
	if button_reset:
		button_reset.pressed.connect(_go_to_reset_scene)
	_on_points_changed(GameState.points_bar)
	_on_reset_points_changed(GameState.reset_points)
	EventBus.gameplay_started.emit()


func _on_points_changed(points: int) -> void:
	label_bar_points.text = "/bars: %d" % points


func _on_reset_points_changed(value: int) -> void:
	label_infinit_bar_points.text = "/infinit/bars: %d" % value


func _go_to_reset_scene() -> void:
	EventBus.save_requested.emit()
	GameManagement.go_to_scene("res://Scenes/reset_upgrad_scene.tscn")
