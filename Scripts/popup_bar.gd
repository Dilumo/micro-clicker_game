# popup_bar.gd: barra principal ("Universal System"). Cada clique enche a barra;
# cheia, gera pontos (com chance de crítico) pelo EventBus.
# Pode ser travada por um tempo (EventBus.main_bar_lock_requested, punição do Boss).
extends Container

## Mantido para quem quiser reagir só à barra principal
signal bar_full(points: int)

@export var max_progress: float = 100.0
@export var bar: TextureRect
@export var progress_bar: TextureRect
@export var progress_button: Button
@export var progres_brightness: TextureRect
@export var description_values: Label
@export var audio_click: Node
@export var audio_critical: Node
@export var shader_bar: ShaderMaterial

const FLOATING_NUMBER := preload("res://Scenes/floating_number.tscn")

var current_progress: float = 0.0
var _original_color: Color
var _fx_tween: Tween
var _lock_timer: Timer
var _ghost_timer: Timer  # "Ghost Hand" do kernel: enche a barra sozinho


func _ready() -> void:
	_original_color = bar.modulate
	progress_button.pressed.connect(_on_progress_button_pressed)
	EventBus.stats_changed.connect(update_description_values)
	EventBus.main_bar_lock_requested.connect(lock)
	_lock_timer = Timer.new()
	_lock_timer.one_shot = true
	_lock_timer.timeout.connect(_unlock)
	add_child(_lock_timer)
	_ghost_timer = Timer.new()
	_ghost_timer.timeout.connect(_ghost_click)
	add_child(_ghost_timer)
	EventBus.kernel_changed.connect(_update_ghost)
	_update_ghost()
	reset_bar()


func _update_ghost() -> void:
	var level: int = GameState.get_kernel_level("autoclick") if GameState.has_method("get_kernel_level") else 0
	if level <= 0:
		_ghost_timer.stop()
	elif _ghost_timer.is_stopped() or not is_equal_approx(_ghost_timer.wait_time, 3.0 / level):
		_ghost_timer.start(3.0 / level)


## A mão fantasma enche a barra como um clique, mas não conta como clique seu
## (não quebra a exigência de silêncio do Boss nem as estatísticas).
func _ghost_click() -> void:
	if is_locked():
		return
	_advance()


## Trava o clique por um tempo (a barra fica avermelhada).
func lock(seconds: float) -> void:
	progress_button.disabled = true
	if _fx_tween:
		_fx_tween.kill()
	bar.get_parent().modulate = Color(1.0, 0.4, 0.4)
	_lock_timer.start(maxf(seconds, 0.01))


func _unlock() -> void:
	progress_button.disabled = false
	bar.get_parent().modulate = Color.WHITE


func is_locked() -> bool:
	return progress_button.disabled


func reset_bar() -> void:
	current_progress = 0.0
	update_description_values()
	_update_bar()


func _on_progress_button_pressed() -> void:
	GameState.add_click()
	_play_feedback()
	Sfx.play(audio_click)
	_advance()


func _advance() -> void:
	current_progress = minf(current_progress + GameState.get_main_bar_speed(), max_progress)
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
	number.top_level = true  # Fora do layout do container
	add_child(number)
	number.show_number(value, progress_button.get_global_rect().get_center())


func update_description_values() -> void:
	description_values.text = tr("bar/give: %d  .  bar/progress/click: %s%%") % [
		GameState.get_main_bar_points(), str(GameState.get_main_bar_speed())]


# Flash + "soco" de escala num único Tween. Escala não briga com o layout do container
# (posição seria refeita a cada redimensionamento da janela).
func _play_feedback() -> void:
	if _fx_tween:
		_fx_tween.kill()
	bar.pivot_offset = bar.size / 2.0
	bar.scale = Vector2(1.03, 1.12)
	bar.modulate = Color(1, 1, 1, 0.8)
	_fx_tween = create_tween().set_parallel()
	_fx_tween.tween_property(bar, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fx_tween.tween_property(bar, "modulate", _original_color, 0.1)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		update_description_values()
