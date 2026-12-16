# auto_bar.gd: uma barra automática. Enche sozinha a cada ciclo e gera pontos pelo EventBus.
# O estado (velocidade, pontos, custo) fica no GameState para sobreviver ao save.
# A barra anima por um Tween por ciclo, sem _process. Fica como uma linha da janela de processos;
# a prévia do próximo nível aparece no próprio texto (sem tooltip de hover, que não existe no toque).
# Processos com decay_time > 0 perdem estabilidade com o tempo (Timer de 1 s, nada por quadro).
# Em zero o processo para (não gera pontos) e avisa pelo EventBus; "Repair" devolve estabilidade.
extends Container

@export var autobar_data: AutoBarData

# UI
@export var progress_bar: Range
@export var upgrade_button: Button
@export var title_label: Label
@export var descripton_label: Label
@export var subdescription_label: Label
@export var cost_label: Label
@export var info_label: Label
@export var timer: Timer
@export var sound_spawn: Node

@export var increment_cust := 1.5
## Troca a frase de baixo a cada N segundos
@export var subdescription_interval := 120.0

var current_speed: float
var current_points: int
var current_cost: int
var _fill_tween: Tween

const DECAY_TICK := 1.0
const UNSTABLE_AT := 25.0
var stability := 100.0
var halted := false
var _decay_timer: Timer
var _stability_bar: ProgressBar
var _repair_button: Button
var _warned := false


func _ready() -> void:
	add_to_group("process")
	timer.timeout.connect(_on_cycle_done)
	upgrade_button.pressed.connect(_on_upgrade_pressed)
	EventBus.points_changed.connect(_refresh_button.unbind(1))


## state: valores salvos (base_speed, points_per_cycle, upgrade_cost); vazio = valores do recurso.
func setup(data: AutoBarData, state: Dictionary = {}) -> void:
	autobar_data = data
	current_speed = float(state.get("base_speed", data.base_speed))
	current_points = int(state.get("points_per_cycle", data.points_per_cycle))
	current_cost = int(state.get("upgrade_cost", data.upgrade_cost))
	progress_bar.min_value = 0
	progress_bar.max_value = data.max_progress
	title_label.text = data.bar_name
	descripton_label.text = data.bar_descripiton
	stability = float(state.get("stability", 100.0))
	_update_infos()
	if data.decay_time > 0.0:
		_build_decay_ui()
	_save_state()
	_start_cycle()
	_rotate_subdescription()
	if stability <= 0.0:
		_set_halted(true, false)


# ---------------------------------------------------------------- decaimento

func _build_decay_ui() -> void:
	var row := HBoxContainer.new()
	row.name = "Stability"
	var label := Label.new()
	label.text = "stability"
	label.theme_type_variation = "SmallLabel"
	row.add_child(label)
	_stability_bar = ProgressBar.new()
	_stability_bar.name = "StabilityBar"
	_stability_bar.show_percentage = false
	_stability_bar.custom_minimum_size = Vector2(0, 12)
	_stability_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stability_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_stability_bar)
	_repair_button = Button.new()
	_repair_button.name = "btnRepair"
	_repair_button.text = I18n.key("Repair")
	_repair_button.focus_mode = Control.FOCUS_NONE
	_repair_button.custom_minimum_size = Vector2(84, 0)
	_repair_button.pressed.connect(repair)
	row.add_child(_repair_button)
	var rows := progress_bar.get_parent()
	rows.add_child(row)
	rows.move_child(row, progress_bar.get_index() + 1)
	_decay_timer = Timer.new()
	_decay_timer.wait_time = DECAY_TICK
	_decay_timer.autostart = true
	_decay_timer.timeout.connect(_on_decay_tick)
	add_child(_decay_timer)
	_refresh_stability()


func _decay_per_tick() -> float:
	var slow := 1.0
	if GameState.has_method("get_kernel_level"):
		slow += 0.5 * GameState.get_kernel_level("stable_processes")
	return 100.0 * DECAY_TICK / (autobar_data.decay_time * slow)


func _on_decay_tick() -> void:
	if halted:
		return
	stability = maxf(stability - _decay_per_tick(), 0.0)
	if stability <= UNSTABLE_AT and not _warned:
		_warned = true
		EventBus.process_unstable.emit(autobar_data.key)
		EventBus.notify.emit("System", tr("%s is unstable. Repair it before it stops.") % tr(autobar_data.bar_name), "warning")
	if stability <= 0.0:
		_set_halted(true, true)
	_refresh_stability()


## Devolve estabilidade (botão Repair). Público para testes.
func repair() -> void:
	if autobar_data.decay_time <= 0.0:
		return
	stability = minf(stability + autobar_data.repair_amount, 100.0)
	if stability > UNSTABLE_AT:
		_warned = false
	if halted and stability > 0.0:
		_set_halted(false, true)
	_refresh_stability()
	_save_state()


func _set_halted(value: bool, announce: bool) -> void:
	halted = value
	if halted:
		stability = 0.0
		timer.paused = true
		if _fill_tween:
			_fill_tween.pause()
		modulate = Color(1.0, 0.6, 0.6)
		if announce and not autobar_data.halt_message.is_empty():
			EventBus.notify.emit("System", tr(autobar_data.halt_message), "error")
	else:
		timer.paused = false
		if _fill_tween:
			_fill_tween.play()
		modulate = Color.WHITE
		if announce:
			EventBus.notify.emit("System", tr("%s restored.") % tr(autobar_data.bar_name), "info")
	EventBus.process_state_changed.emit(autobar_data.key, autobar_data.halt_effect, halted)
	_save_state()


func _refresh_stability() -> void:
	if _stability_bar == null:
		return
	_stability_bar.value = stability
	_stability_bar.modulate = Color(1, 0.45, 0.45) if stability <= UNSTABLE_AT else Color.WHITE
	_repair_button.text = I18n.key("Restart") if halted else I18n.key("Repair")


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
	if halted:
		return
	_save_state()  # Leva a estabilidade junto no próximo save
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


func _save_state() -> void:
	GameState.set_auto_bar(autobar_data.bar_name, {
		"key": autobar_data.key,
		"bar_name": autobar_data.bar_name,
		"base_speed": current_speed,
		"points_per_cycle": current_points,
		"upgrade_cost": current_cost,
		"max_progress": autobar_data.max_progress,
		"stability": stability,
	})


func _update_infos() -> void:
	info_label.text = tr("bar/give: %d  .  %.2f s   next: %d  .  %.2f s") % [
		current_points, current_speed,
		current_points + autobar_data.points_increase, current_speed * autobar_data.speed_increase]
	cost_label.text = tr("cost: %d") % current_cost
	_refresh_button()


func _refresh_button() -> void:
	upgrade_button.disabled = GameState.points_bar < current_cost


func _rotate_subdescription() -> void:
	var lines := autobar_data.sub_descriptions
	subdescription_label.text = lines[randi() % lines.size()] if lines.size() > 0 else ""
	if lines.size() > 1:
		get_tree().create_timer(subdescription_interval).timeout.connect(_rotate_subdescription)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		if autobar_data:
			_update_infos()
