# auto_bar.gd: uma barra automática. Enche sozinha a cada ciclo e gera pontos pelo EventBus.
# O estado (velocidade, pontos, custo) fica no GameState para sobreviver ao save.
# A barra anima por um Tween por ciclo, sem _process.
extends Control

@export var autobar_data: AutoBarData

# UI
@export var progress_bar: TextureProgressBar
@export var texture_bg: NinePatchRect
@export var upgrade_button: Button
@export var title_label: Label
@export var descripton_label: Label
@export var subdescription_label: Label
@export var illustration_texture: TextureRect
@export var cost_label: Label
@export var info_label: Label
@export var timer: Timer
@export var tooltip: Control
@export var sound_spawn: AudioStreamPlayer2D

@export var increment_cust := 1.5
## Troca a frase de baixo a cada N segundos
@export var subdescription_interval := 120.0

var current_speed: float
var current_points: int
var current_cost: int
var _fill_tween: Tween


func _ready() -> void:
	timer.timeout.connect(_on_cycle_done)
	upgrade_button.pressed.connect(_on_upgrade_pressed)
	upgrade_button.mouse_entered.connect(_on_button_hover)
	upgrade_button.mouse_exited.connect(_on_button_exit)


## state: valores salvos (base_speed, points_per_cycle, upgrade_cost); vazio = valores do recurso.
func setup(data: AutoBarData, state: Dictionary = {}) -> void:
	autobar_data = data
	current_speed = float(state.get("base_speed", data.base_speed))
	current_points = int(state.get("points_per_cycle", data.points_per_cycle))
	current_cost = int(state.get("upgrade_cost", data.upgrade_cost))
	progress_bar.min_value = 0
	progress_bar.max_value = data.max_progress
	tooltip.visible = false
	title_label.text = data.bar_name
	descripton_label.text = data.bar_descripiton
	_update_infos()
	_save_state()
	_start_cycle()
	_rotate_subdescription()


func play_spawn_sound() -> void:
	Sfx.play(sound_spawn)


func _start_cycle() -> void:
	timer.start(current_speed)
	if _fill_tween:
		_fill_tween.kill()
	progress_bar.value = 0
	_fill_tween = create_tween()
	_fill_tween.tween_property(progress_bar, "value", progress_bar.max_value, current_speed)


func _on_cycle_done() -> void:
	EventBus.points_earned.emit(current_points, "auto_bar:" + autobar_data.key)
	_start_cycle()


func _on_upgrade_pressed() -> void:
	if not GameState.spend_points(current_cost):
		return
	current_cost = int(current_cost * increment_cust)
	current_speed *= autobar_data.speed_increase
	current_points += autobar_data.points_increase
	_update_infos()
	_save_state()
	_on_button_hover()  # Atualiza o tooltip com o próximo nível


func _save_state() -> void:
	GameState.set_auto_bar(autobar_data.bar_name, {
		"key": autobar_data.key,
		"bar_name": autobar_data.bar_name,
		"base_speed": current_speed,
		"points_per_cycle": current_points,
		"upgrade_cost": current_cost,
		"max_progress": autobar_data.max_progress,
	})


func _update_infos() -> void:
	info_label.text = "bar/give : %d............................bar/progress/speed: %.2f sec." % [current_points, current_speed]
	cost_label.text = "bar/cost: %d" % current_cost


func _rotate_subdescription() -> void:
	var lines := autobar_data.sub_descriptions
	subdescription_label.text = lines[randi() % lines.size()] if lines.size() > 0 else ""
	if lines.size() > 1:
		get_tree().create_timer(subdescription_interval).timeout.connect(_rotate_subdescription)


func _on_button_hover() -> void:
	tooltip.visible = true
	tooltip.set_text("Next upgrade:\nSpeed: %.2f s\nPoints: %d" % [
		current_speed * autobar_data.speed_increase, current_points + autobar_data.points_increase])
	tooltip.global_position = get_global_mouse_position() + Vector2(10, 10)


func _on_button_exit() -> void:
	tooltip.visible = false
