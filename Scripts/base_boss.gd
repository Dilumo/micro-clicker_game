# base_boss.gd: o olho do Boss. Flutua, segue o cursor (ou o último toque) e, de tempos em
# tempos, trava, treme e fala no terminal. Ocupa o centro da tela onde estiver e se reajusta
# quando a janela muda de tamanho (mesa, celular em pé ou deitado).
# Reage ao humor (EventBus.boss_mood_changed): cor da íris, pupila, pálpebra, piscadas e
# tremor. Sem o cérebro (BossBrain) fica no jeito "curious".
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

const MOOD_LOOK := {
	"sleeping": {"iris": Color(0.55, 0.7, 0.65), "pupil": 0.42, "lid": 0.82, "low": 0.1, "float": 0.7, "tremor": 0.0, "blink": 0.0},
	"curious": {"iris": Color(1, 1, 1), "pupil": 0.48, "lid": 0.0, "low": 0.0, "float": 2.0, "tremor": 0.0, "blink": 4.5},
	"satisfied": {"iris": Color(0.75, 1.35, 0.8), "pupil": 0.56, "lid": 0.22, "low": 0.12, "float": 1.4, "tremor": 0.0, "blink": 6.0},
	"impatient": {"iris": Color(1.35, 1.15, 0.45), "pupil": 0.4, "lid": 0.1, "low": 0.0, "float": 3.5, "tremor": 0.6, "blink": 1.6},
	"furious": {"iris": Color(1.7, 0.35, 0.35), "pupil": 0.32, "lid": 0.38, "low": 0.22, "float": 5.0, "tremor": 1.8, "blink": 0.0},
	"revelation": {"iris": Color(1.45, 0.6, 1.55), "pupil": 0.64, "lid": 0.0, "low": 0.0, "float": 1.0, "tremor": 0.3, "blink": 0.0},
}

var _float_offset: float = randf() * TAU
var _paused := false
var _shake_left := 0.0
var _next_pause := 0.0
var _rest := Vector2.ZERO        # Posição local do olho parado
var _iris_rest := Vector2.ZERO   # Posição local da íris olhando para frente
var mood := "curious"
var _pupil := 0.48
var _tremor := 0.0
var _look_tween: Tween
var _blink_timer: Timer

## Pálpebras desenhadas por cima do olho (0 = aberta, 1 = fechada). O olho continua redondo;
## antes ele era achatado (scale.y) e virava um disco.
## Estilo "vidrado" do sprite (Frutiger Aero): gradiente, sombra suave e brilho na borda,
## sem contorno preto
const LID_LIGHT := Color("5fa889")
const LID_DARK := Color("1e4535")
const LID_SHINE := Color(1, 1, 1, 0.45)
## Estilo terminal: a pálpebra é feita de linhas de varredura (como um CRT de fósforo)
const PHOSPHOR := Color("73d0a6")
const SCAN_BG := Color("0f2119")
var _lid: Control
var lid_top := 0.0:
	set(v):
		lid_top = v
		if _lid: _lid.queue_redraw()
var lid_bottom := 0.0:
	set(v):
		lid_bottom = v
		if _lid: _lid.queue_redraw()


func _ready() -> void:
	_next_pause = randf_range(stop_interval_min, stop_interval_max)
	_blink_timer = Timer.new()
	_blink_timer.one_shot = true
	_blink_timer.timeout.connect(_blink)
	add_child(_blink_timer)
	_lid = Control.new()
	_lid.name = "Lids"
	_lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lid.draw.connect(_draw_lids)
	eye_base.add_child(_lid)
	_add_scanlines.call_deferred()
	EventBus.boss_mood_changed.connect(func(new_mood: String, _old: String) -> void: set_mood(new_mood))
	var holder := get_parent() as Control
	if holder:
		holder.resized.connect(_fit)
	_fit.call_deferred()
	_sync_mood.call_deferred()


func _fit() -> void:
	var holder := get_parent() as Control
	if holder == null:
		return
	var side := floorf(minf(holder.size.x, holder.size.y) * eye_fill)
	eye_base.size = Vector2(side, side)
	_rest = ((holder.size - eye_base.size) / 2.0).floor()
	eye_base.position = _rest
	eye_base.pivot_offset = eye_base.size / 2.0
	_fit_iris()


func _fit_iris() -> void:
	iris.size = (eye_base.size * _pupil).floor()
	_iris_rest = (eye_base.size - iris.size) / 2.0
	iris.position = _iris_rest


# O cérebro pode ter anunciado o humor antes de o olho existir: pergunta a ele
func _sync_mood() -> void:
	var brain := get_tree().get_first_node_in_group("boss_brain")
	set_mood(brain.mood if brain and not str(brain.mood).is_empty() else mood)


## Aparência do humor, com transição curta. Público (o cérebro avisa pelo EventBus).
func set_mood(new_mood: String) -> void:
	var look: Dictionary = MOOD_LOOK.get(new_mood, MOOD_LOOK.curious)
	mood = new_mood
	float_speed = look.float
	_tremor = look.tremor
	_pupil = look.pupil
	_fit_iris()
	if _look_tween:
		_look_tween.kill()
	_look_tween = create_tween().set_parallel()
	_look_tween.tween_property(iris, "self_modulate", look.iris, 0.4)
	_look_tween.tween_property(self, "lid_top", look.lid, 0.35).set_trans(Tween.TRANS_BACK)
	_look_tween.tween_property(self, "lid_bottom", look.low, 0.35)
	_schedule_blink()


## Linhas de varredura por cima da tela do Boss (desenho estático: só refaz ao redimensionar)
func _add_scanlines() -> void:
	var screen := get_parent() as Control
	if screen == null or screen.has_node("Scanlines"):
		return
	var lines := Control.new()
	lines.name = "Scanlines"
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.draw.connect(func() -> void:
		var y := 0.0
		while y < lines.size.y:
			lines.draw_rect(Rect2(0, y, lines.size.x, 1), Color(0, 0, 0, 0.28))
			y += 3.0)
	lines.resized.connect(lines.queue_redraw)
	screen.add_child(lines)


func _draw_lids() -> void:
	draw_lids_on(_lid)


## Desenha as pálpebras atuais em outro Control do tamanho do olho (público: os fantasmas
## do BossDreamFx usam para copiar o olho).
func draw_lids_on(canvas: Control) -> void:
	var prev := _lid
	_lid = canvas
	_draw_lids_impl()
	_lid = prev


func _draw_lids_impl() -> void:
	var sz := _lid.size
	var c := sz / 2.0
	var r := minf(sz.x, sz.y) * 0.47
	if lid_top > 0.001:
		_draw_lid(c, r, lid_top, true)
	if lid_bottom > 0.001:
		_draw_lid(c, r, lid_bottom, false)


## Uma pálpebra em linhas de varredura: cada linha é um retângulo cortado no círculo do
## olho, em degraus (como pixels de um CRT). A linha da borda acende em fósforo verde.
func _draw_lid(c: Vector2, r: float, amount: float, top: bool) -> void:
	var k := clampf(amount, 0.0, 1.0)
	var row := maxf(2.0, roundf(r * 0.07))
	var rows := int(ceil(2.0 * r * k / row))
	for i in rows:
		var y := (c.y - r + i * row) if top else (c.y + r - (i + 1) * row)
		var mid := y + row / 2.0 - c.y
		if absf(mid) >= r:
			continue
		var half := floorf(sqrt(r * r - mid * mid) / row) * row  # largura em degraus
		var edge := i == rows - 1
		var col := PHOSPHOR if edge else SCAN_BG.lerp(PHOSPHOR, 0.18 if i % 2 == 0 else 0.08)
		_lid.draw_rect(Rect2(c.x - half, y, half * 2.0, row), col)
		if edge:
			# Brilho do fósforo vazando para a linha de baixo/cima
			var glow_y := y + (row if top else -row)
			_lid.draw_rect(Rect2(c.x - half, glow_y, half * 2.0, row), Color(PHOSPHOR, 0.22))


func _schedule_blink() -> void:
	var every: float = MOOD_LOOK.get(mood, MOOD_LOOK.curious).blink
	if every > 0.0:
		_blink_timer.start(randf_range(every * 0.6, every * 1.4))
	else:
		_blink_timer.stop()


func _blink() -> void:
	var open: float = MOOD_LOOK.get(mood, MOOD_LOOK.curious).lid
	if not (_look_tween and _look_tween.is_running()):
		var t := create_tween()
		t.tween_property(self, "lid_top", 1.0, 0.06)
		t.tween_property(self, "lid_top", open, 0.09)
	_schedule_blink()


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
	if _tremor > 0.0:
		eye_base.position += Vector2(randf_range(-_tremor, _tremor), randf_range(-_tremor, _tremor))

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
	# Fala do humor atual, se houver; senão a categoria de sempre
	var line := ""
	if lines:
		# Metade das vezes fala do humor; na outra, uma fala solta
		var use_mood := lines.has_lines(mood) and mood != "sleeping" and randf() < 0.5
		line = lines.pick(mood) if use_mood else lines.pick(idle_category)
	if line.is_empty() and messages.size() > 0:
		line = messages[randi() % messages.size()]
	if not line.is_empty():
		EventBus.notify.emit("The Boss", tr(line), "boss")
	await get_tree().create_timer(shake_duration + 0.5).timeout
	_paused = false
