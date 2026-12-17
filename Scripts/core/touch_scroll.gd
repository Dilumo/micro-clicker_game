# touch_scroll.gd (autoload TouchScroll): rolagem por arrasto de dedo em qualquer ScrollContainer.
# O ScrollContainer do Godot só rola no toque quando o arrasto chega nele, mas os cards da loja
# e dos processos (PanelContainer + botões) seguram o toque. Aqui o arrasto é lido antes da GUI:
# - toque dentro de um ScrollContainer visível e não coberto por outra janela marca o início;
# - passou do limiar, rola o conteúdo e solta o botão que estava sendo apertado (não compra
#   nada ao arrastar); ao soltar o dedo, a rolagem continua com inércia até parar.
# Só reage a eventos de toque (InputEventScreen*): no PC com mouse nada muda.
# Sem este autoload o jogo funciona igual, só não rola pelo celular arrastando em cima dos cards.
extends Node

## Distância (em pixels da tela base) antes de virar arrasto; abaixo disso é um toque normal
const DRAG_THRESHOLD := 10.0
## Quanto da velocidade sobra por segundo na inércia (0 = para na hora)
const FRICTION := 0.04
## Velocidade (px/s) abaixo da qual a inércia para
const MIN_SPEED := 20.0

var _scrolls: Array[ScrollContainer] = []
var _target: ScrollContainer = null
var _finger := -1
var _start := Vector2.ZERO
var _dragging := false
var _swallow_release := false
var _velocity := Vector2.ZERO
var _last_time := 0


func _ready() -> void:
	set_process(false)
	# Guarda os ScrollContainers conforme entram na árvore (sem varrer a árvore a cada toque)
	get_tree().node_added.connect(_on_node_added)
	_collect(get_tree().root)


func _collect(node: Node) -> void:
	_on_node_added(node)
	for child in node.get_children():
		_collect(child)


func _on_node_added(node: Node) -> void:
	if node is ScrollContainer and not _scrolls.has(node):
		_scrolls.append(node)
		node.tree_exiting.connect(_on_scroll_exiting.bind(node), CONNECT_ONE_SHOT)


func _on_scroll_exiting(scroll: ScrollContainer) -> void:
	_scrolls.erase(scroll)
	if scroll == _target:
		_stop()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_on_touch_down(event)
		elif event.index == _finger:
			_on_touch_up()
	elif event is InputEventScreenDrag and event.index == _finger:
		_on_drag(event)
	elif event is InputEventMouseButton and _swallow_release \
			and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		# Soltar o dedo depois de arrastar não pode virar clique (compra) no botão de baixo
		_swallow_release = false
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		get_viewport().set_input_as_handled()  # Sem hover/tooltip piscando durante o arrasto


func _on_touch_down(event: InputEventScreenTouch) -> void:
	if _finger != -1:
		return  # Já há um dedo rolando; segundo dedo não interfere
	_velocity = Vector2.ZERO
	set_process(false)
	_target = _scroll_at(event.position)
	if _target == null:
		return
	_finger = event.index
	_start = event.position
	_dragging = false
	_swallow_release = false
	_last_time = Time.get_ticks_msec()


func _on_drag(event: InputEventScreenDrag) -> void:
	if not is_instance_valid(_target):
		_stop()
		return
	if not _dragging:
		if event.position.distance_to(_start) < DRAG_THRESHOLD:
			return
		_dragging = true
		_swallow_release = true
		_cancel_press()
	get_viewport().set_input_as_handled()  # O ScrollContainer não rola de novo por conta própria
	_scroll_by(-event.relative)
	var now := Time.get_ticks_msec()
	var dt := maxf((now - _last_time) / 1000.0, 0.001)
	_last_time = now
	_velocity = _velocity.lerp(-event.relative / dt, 0.5)


func _on_touch_up() -> void:
	var was_dragging := _dragging
	_finger = -1
	_dragging = false
	if not was_dragging:
		_target = null
		return
	get_viewport().set_input_as_handled()
	# Dedo parado antes de soltar: sem inércia
	if Time.get_ticks_msec() - _last_time > 80:
		_velocity = Vector2.ZERO
	if _velocity.length() > MIN_SPEED:
		set_process(true)
	else:
		_target = null


# Inércia: só roda enquanto o conteúdo está deslizando
func _process(delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_visible_in_tree():
		_stop()
		return
	var before := Vector2(_target.scroll_horizontal, _target.scroll_vertical)
	_scroll_by(_velocity * delta)
	_velocity *= pow(FRICTION, delta)
	var moved := Vector2(_target.scroll_horizontal, _target.scroll_vertical) != before
	if _velocity.length() < MIN_SPEED or not moved:
		_stop()


func _stop() -> void:
	set_process(false)
	_velocity = Vector2.ZERO
	_target = null
	_finger = -1
	_dragging = false


func _scroll_by(amount: Vector2) -> void:
	if _target.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_target.scroll_vertical = roundi(_target.scroll_vertical + amount.y)
	if _target.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_target.scroll_horizontal = roundi(_target.scroll_horizontal + amount.x)


# Solta o botão apertado com um "soltar" fora dele: o botão volta ao normal sem disparar
func _cancel_press() -> void:
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(-100000, -100000)
	release.global_position = release.position
	get_viewport().push_input(release)


# ScrollContainer mais interno sob o ponto, desde que nada na frente o cubra
func _scroll_at(pos: Vector2) -> ScrollContainer:
	var best: ScrollContainer = null
	for scroll in _scrolls:
		if not scroll.is_visible_in_tree() or not scroll.get_global_rect().has_point(pos):
			continue
		if _covered(scroll, pos):
			continue
		if best == null or best.is_ancestor_of(scroll):
			best = scroll
	return best


# Algum irmão desenhado depois (outra janela, a barra de tarefas) está por cima deste ponto?
func _covered(control: Control, pos: Vector2) -> bool:
	var node: Node = control
	while node.get_parent() != null:
		var parent := node.get_parent()
		for i in range(node.get_index() + 1, parent.get_child_count()):
			var sibling := parent.get_child(i) as Control
			if sibling and sibling.is_visible_in_tree() \
					and sibling.mouse_filter == Control.MOUSE_FILTER_STOP \
					and sibling.get_global_rect().has_point(pos):
				return true
		if node is CanvasLayer or parent is CanvasLayer or parent is Window:
			break
		node = parent
	return false
