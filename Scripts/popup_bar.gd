# popup_bar.gd: barra principal ("Universal System"). Cada clique enche a barra;
# cheia, gera pontos (com chance de crítico) pelo EventBus.
extends Control

## Mantido para quem quiser reagir só à barra principal
signal bar_full(points: int)

@export var max_progress: float = 100.0
@export var bar: TextureRect
@export var progress_bar: TextureRect
@export var progress_button: Button
@export var progres_brightness: TextureRect
@export var description_values: Label
@export var audio_click: AudioStreamPlayer2D
@export var audio_critical: AudioStreamPlayer2D
@export var shader_bar: ShaderMaterial

const FLOATING_NUMBER := preload("res://Scenes/floating_number.tscn")

var current_progress: float = 0.0
var _original_position: Vector2
var _original_color: Color
var _fx_tween: Tween


func _ready() -> void:
	_original_position = bar.position
	_original_color = bar.modulate
	progress_button.pressed.connect(_on_progress_button_pressed)
	EventBus.stats_changed.connect(update_description_values)
	reset_bar()


func reset_bar() -> void:
	current_progress = 0.0
	update_description_values()
	_update_bar()


func _on_progress_button_pressed() -> void:
	GameState.add_click()
	current_progress = minf(current_progress + GameState.get_main_bar_speed(), max_progress)
	_play_feedback()
	Sfx.play(audio_click)
	_update_bar()
	if current_progress >= max_progress:
		_complete()


func _update_bar() -> void:
	var percentage := clampf(current_progress / max_progress, 0.0, 1.0)
	progress_bar.scale.x = percentage
	progres_brightness.scale.x = percentage
	if shader_bar:
		shader_bar.set_shader_parameter("progress", percentage)


func _complete() -> void:
	var points := GameState.get_main_bar_points()
	var critical := randf() < GameState.get_critical_chance()
	if critical:
		points *= 2
		Sfx.play(audio_critical)
	EventBus.points_earned.emit(points, "main_bar")
	bar_full.emit(points)
	_show_floating_number(points, critical)
	current_progress = 0.0
	# Deixa a barra cheia aparecer por um instante antes de zerar
	get_tree().create_timer(0.1).timeout.connect(_update_bar)


func _show_floating_number(value: int, critical: bool) -> void:
	var number := FLOATING_NUMBER.instantiate()
	if critical:
		number.modulate = Color.FIREBRICK
	add_child(number)
	number.show_number(value, progress_button.get_global_rect().get_center())


func update_description_values() -> void:
	description_values.text = "bar/complited : %d............................bar/progress/click: %s%%." % [
		GameState.get_main_bar_points(), str(GameState.get_main_bar_speed())]


# Flash + tremida num único Tween (antes eram 11 timers por clique)
func _play_feedback() -> void:
	if _fx_tween:
		_fx_tween.kill()
	bar.position = _original_position
	bar.modulate = Color(1, 1, 1, 0.8)
	_fx_tween = create_tween()
	_fx_tween.tween_property(bar, "position:x", _original_position.x + 1.5, 0.02)
	_fx_tween.parallel().tween_property(bar, "modulate", _original_color, 0.1)
	_fx_tween.tween_property(bar, "position:x", _original_position.x - 1.5, 0.02)
	for i in 2:
		_fx_tween.tween_property(bar, "position:x", _original_position.x + 1.5, 0.02)
		_fx_tween.tween_property(bar, "position:x", _original_position.x - 1.5, 0.02)
	_fx_tween.tween_property(bar, "position", _original_position, 0.02)
