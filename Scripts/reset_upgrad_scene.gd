# reset_upgrad_scene.gd: tela de reset ("Continue boot..."). Mostra a árvore de upgrades
# permanentes; continuar reinicia o universo e volta ao gameplay.
extends Control

@export var label_infinit_bar: Label
@export var node_upgrades: GridContainer
@export var button_continue: Button


func _ready() -> void:
	button_continue.pressed.connect(_on_continue)
	EventBus.reset_points_changed.connect(_update_label)
	EventBus.end_game_requested.connect(_on_end_game)
	_update_label(GameState.reset_points)


func _update_label(value: int) -> void:
	label_infinit_bar.text = "/infinit/bars: %d" % value


func _on_continue() -> void:
	GameState.reboot()
	EventBus.save_requested.emit()
	GameManagement.go_to_scene("res://Scenes/gameplay.tscn")


func _on_end_game() -> void:
	GameManagement.go_to_scene("res://Scenes/endgame.tscn")
