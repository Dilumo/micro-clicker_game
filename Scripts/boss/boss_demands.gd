# boss_demands.gd: o Boss exige coisas (Data/boss/demands.tres). De tempos em tempos sorteia
# uma exigência, mostra um diálogo Win98 com o tempo correndo e confere pelos sinais do
# EventBus. Cumpriu: pede um bônus de pontos. Falhou: pode pedir para travar a barra.
# Só age se o cérebro do Boss existir (grupo "boss_brain") e ele não estiver dormindo:
# sem o Boss na cena, este módulo fica parado. Tirar este nó tira as exigências.
extends Node

@export var demands: BossDemandList
## Espera antes da primeira exigência e intervalo entre elas (s)
@export var first_delay := 45.0
@export var interval := Vector2(60.0, 110.0)
## Intervalo quando o Boss está furioso
@export var interval_angry := Vector2(25.0, 45.0)
@export var error_icon: Texture2D
@export var boss_icon: Texture2D

const RESULT_TIME := 1.8

var active: BossDemand
var progress := 0

var _schedule: Timer
var _deadline: Timer
var _layer: CanvasLayer
var _root: Control
var _window: Container
var _text: Label
var _counter: Label
var _bar: ProgressBar
var _bar_tween: Tween


func _ready() -> void:
	_schedule = _timer(_try_start)
	_deadline = _timer(_on_deadline)
	_layer = CanvasLayer.new()
	_layer.name = "DemandLayer"
	_layer.layer = 20
	add_child(_layer)
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)
	EventBus.clicks_changed.connect(_on_click.unbind(1))
	EventBus.upgrade_bought.connect(func(_n: String, _l: int) -> void: _on_upgrade())
	_schedule.start(first_delay)


func _timer(callback: Callable) -> Timer:
	var t := Timer.new()
	t.one_shot = true
	t.timeout.connect(callback)
	add_child(t)
	return t


func _kernel(id: String) -> int:
	return GameState.get_kernel_level(id) if GameState.has_method("get_kernel_level") else 0


## "Performance Review" do kernel: mais tempo nas exigências
func _generosity() -> float:
	return 1.0 + 0.25 * _kernel("generous_boss")


func _brain() -> Node:
	return get_tree().get_first_node_in_group("boss_brain")


func _plan_next() -> void:
	var brain := _brain()
	var span := interval_angry if brain and brain.mood == "furious" else interval
	_schedule.start(randf_range(span.x, span.y))


func _try_start() -> void:
	var brain := _brain()
	if active == null and brain and brain.mood != "sleeping" and demands:
		var pick := _pick()
		if pick:
			start_demand(pick.id)
			return
	_plan_next()


func _pick() -> BossDemand:
	var pool: Array[BossDemand] = []
	var total := 0.0
	for d in demands.demands:
		if d and d.weight > 0.0 and GameState.points_bar >= d.min_points:
			pool.append(d)
			total += d.weight
	var roll := randf() * total
	for d in pool:
		roll -= d.weight
		if roll <= 0.0:
			return d
	return pool.back() if not pool.is_empty() else null


## Começa uma exigência pelo id (público para testes). Devolve false se não existir.
func start_demand(demand_id: String) -> bool:
	var d := demands.find(demand_id) if demands else null
	if d == null or active:
		return false
	active = d
	progress = 0
	_show_dialog(d)
	_deadline.start(d.seconds * _generosity())
	EventBus.boss_demand_started.emit(d.id, d.format_text(), d.seconds * _generosity())
	if d.type != "close_error":
		EventBus.notify.emit("The Boss", d.format_text(), "boss")
	return true


func _on_click() -> void:
	if active == null:
		return
	match active.type:
		"click_count":
			progress += 1
			_counter.text = "%d / %d" % [progress, active.target]
			if progress >= active.target:
				finish(true)
		"no_click":
			finish(false)


func _on_upgrade() -> void:
	if active and active.type == "buy_upgrade":
		finish(true)


func _on_deadline() -> void:
	if active:
		finish(active.type == "no_click")


## Encerra a exigência atual (público para testes).
func finish(success: bool) -> void:
	if active == null:
		return
	var d := active
	active = null
	_deadline.stop()
	if _bar_tween:
		_bar_tween.kill()
	if success:
		var mult := d.reward_multiplier + 0.5 * _kernel("generous_boss")
		EventBus.points_boost_requested.emit(mult, d.reward_seconds)
		_show_result(tr("ACCEPTED. /bars x%s for %d s.") % [str(mult), roundi(d.reward_seconds)])
	else:
		if d.penalty_lock_seconds > 0.0:
			EventBus.main_bar_lock_requested.emit(d.penalty_lock_seconds)
			_show_result(tr("DISAPPOINTING. Main bar locked for %d s.") % roundi(d.penalty_lock_seconds))
		else:
			_show_result(tr("DISAPPOINTING."))
	EventBus.boss_demand_finished.emit(d.id, success)
	_plan_next()


# ---------------------------------------------------------------- diálogo

func _show_dialog(d: BossDemand) -> void:
	_close_window()
	var view := _root.get_viewport_rect().size
	var compact := view.x < 1000.0 or view.y < 560.0
	_root.theme = Win98.get_theme(compact)

	var win := Win98Window.new()
	win.name = "DemandDialog"
	var is_error := d.type == "close_error"
	win.title = "UNIVERSE.EXE" if is_error else I18n.key("Message from THE BOSS")
	win.icon = error_icon if is_error else boss_icon
	win.min_window_size = Vector2(240, 120)
	_root.add_child(win)
	win.set_compact(true)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 8)
	win.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	if win.icon:
		var pic := TextureRect.new()
		pic.texture = win.icon
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(40, 40)
		row.add_child(pic)
	_text = Label.new()
	_text.text = d.format_text()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_text)

	_counter = Label.new()
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.visible = d.type == "click_count"
	_counter.text = "0 / %d" % d.target
	box.add_child(_counter)

	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 16)
	_bar.max_value = 1.0
	_bar.value = 1.0
	box.add_child(_bar)
	_bar_tween = create_tween()
	_bar_tween.tween_property(_bar, "value", 0.0, d.seconds * _generosity())

	if is_error:
		var buttons := HBoxContainer.new()
		buttons.name = "Buttons"
		buttons.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(buttons)
		var close := Button.new()
		close.name = "btn_close"
		close.text = I18n.key("Close")
		close.custom_minimum_size = Vector2(110, 44 if compact else 32)
		close.focus_mode = Control.FOCUS_NONE
		close.pressed.connect(finish.bind(true))
		buttons.add_child(close)

	var width := minf(460.0, view.x - 16.0)
	var height := 170.0 if is_error else 132.0
	if compact:
		height += 24.0
	# Longe da barra principal (que fica no meio): no celular em pé vai para o topo, sobre
	# a faixa do Boss; nos outros casos desce para perto da barra de tarefas.
	var top := 44.0 if (compact and view.y > view.x) else view.y - height - 56.0
	win.place(Rect2(Vector2(floorf((view.x - width) / 2.0), top), Vector2(width, height)))
	_window = win
	if not is_error:
		# O recado não pode tampar a barra principal: os cliques passam através dele
		_pass_through(win)
	win.glitch_shake(3.0, 0.15)


func _pass_through(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.modulate.a = 0.92
	for child in node.get_children(true):
		_pass_through(child)


func _show_result(text: String) -> void:
	if not is_instance_valid(_window):
		return
	_text.text = text
	_counter.visible = false
	_bar.visible = false
	var btn := _window.find_child("btn_close", true, false)
	if btn:
		btn.queue_free()
	var win_id := _window.get_instance_id()
	get_tree().create_timer(RESULT_TIME).timeout.connect(func() -> void:
		if is_instance_valid(_window) and _window.get_instance_id() == win_id:
			_close_window())


func _close_window() -> void:
	if is_instance_valid(_window):
		_window.queue_free()
	_window = null


func get_active_id() -> String:
	return active.id if active else ""
