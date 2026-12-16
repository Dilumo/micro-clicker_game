# base_boss.gd: o olho do Boss. Flutua, segue o cursor (ou o último toque) e, de tempos em
# tempos, trava, treme e fala no terminal. Ocupa o centro da tela onde estiver e se reajusta
# quando a janela muda de tamanho (mesa, celular em pé ou deitado).
extends TextureRect

@export var eye_base: TextureRect  # Parte branca do olho
@export var iris: TextureRect  # Íris do olho
@export var float_amplitude: float = 5.0
@export var float_speed: float = 2.0
@export var iris_follow_mouse: bool = true
@export var iris_speed: float = 5.0
## Quanto a íris anda, em fração do tamanho do olho
@export var iris_range: float = 0.08
@export var shake_intensity: float = 3.0
@export var shake_duration: float = 0.5
@export var stop_interval_min: float = 5.0
@export var stop_interval_max: float = 10.0
@export var sound: Node
## Falas por categoria (Data/boss/lines.tres); edite no dock "Universe 98" do editor
@export var lines: BossLines
## Categoria usada nos trancos aleatórios
@export var idle_category := "idle"
## Reserva, se não houver recurso de falas
@export var messages: Array[String] = []
## Fração do menor lado da tela que o olho ocupa
@export var eye_fill: float = 0.82

const IRIS_RATIO := 0.48

var _float_offset: float = randf() * TAU
var _paused := false
var _shake_left := 0.0
var _next_pause := 0.0
var _rest := Vector2.ZERO        # Posição local do olho parado
var _iris_rest := Vector2.ZERO   # Posição local da íris olhando para frente


func _ready() -> void:
	_next_pause = randf_range(stop_interval_min, stop_interval_max)
	var holder := get_parent() as Control
	if holder:
		holder.resized.connect(_fit)
	_fit.call_deferred()


func _fit() -> void:
	var holder := get_parent() as Control
	if holder == null:
		return
	var side := floorf(minf(holder.size.x, holder.size.y) * eye_fill)
	eye_base.size = Vector2(side, side)
	_rest = ((holder.size - eye_base.size) / 2.0).floor()
	eye_base.position = _rest
	iris.size = eye_base.size * IRIS_RATIO
	_iris_rest = (eye_base.size - iris.size) / 2.0
	iris.position = _iris_rest


func _process(delta: float) -> void:
	if _paused:
		if _shake_left > 0.0:
			_shake_left -= delta
			eye_base.position = _rest + Vector2(
				randf_range(-shake_intensity, shake_intensity),
				randf_range(-shake_intensity, shake_intensity))
		else:
			eye_base.position = _rest
		return

	eye_base.position.y = _rest.y + sin(Time.get_ticks_msec() * 0.001 * float_speed + _float_offset) * float_amplitude

	var target := _iris_rest
	if iris_follow_mouse:
		var center := eye_base.global_position + eye_base.size / 2.0
		target = _iris_rest + (get_global_mouse_position() - center).limit_length(eye_base.size.x * iris_range)
	else:
		target = _iris_rest + Vector2(eye_base.size.x * iris_range, 0)
	iris.position = iris.position.lerp(target, minf(delta * iris_speed, 1.0))

	_next_pause -= delta
	if _next_pause <= 0.0:
		trigger_pause()


func trigger_pause() -> void:
	_paused = true
	_shake_left = shake_duration
	_next_pause = randf_range(stop_interval_min, stop_interval_max)
	iris.position = _iris_rest
	Sfx.play(sound)
	var line := lines.pick(idle_category) if lines else ""
	if line.is_empty() and messages.size() > 0:
		line = messages[randi() % messages.size()]
	if not line.is_empty():
		EventBus.notify.emit("The Boss", line, "boss")
	await get_tree().create_timer(shake_duration + 0.5).timeout
	_paused = false
