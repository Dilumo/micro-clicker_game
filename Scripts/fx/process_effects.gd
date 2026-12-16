# process_effects.gd: o que acontece com o universo quando um processo para.
# Escuta EventBus.process_state_changed e aplica o efeito pelo nome (halt_effect nos dados):
# - light: a tela escurece.
# - time: o tempo do universo anda pela metade (Engine.time_scale), menos o seu clique.
# - gravity: as janelas perdem o prumo e balançam.
# - entropy: a corrupção do Win98 dispara (pede ao CorruptionFx, se existir).
# Tudo por Tween, nada por quadro. Ao sair da cena desfaz tudo (time_scale volta a 1).
# Tirar este nó deixa os processos parando sem efeito colateral.
extends Node

@export var dim_alpha := 0.6
@export var slow_time_scale := 0.5
@export var sway_degrees := 1.6
@export var entropy_corruption := 0.45

var active: Dictionary = {}  # efeito -> quantidade de processos parados com ele

var _dim: ColorRect
var _dim_tween: Tween
var _sway: Dictionary = {}  # janela -> Tween


func _ready() -> void:
	add_to_group("process_effects")
	var layer := CanvasLayer.new()
	layer.layer = 15
	add_child(layer)
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0.02, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_dim)
	EventBus.process_state_changed.connect(_on_state)
	# Processos que já vieram parados do save avisaram antes deste nó existir
	for p in get_tree().get_nodes_in_group("process"):
		if p.get("halted") and p.get("autobar_data"):
			_on_state(p.autobar_data.key, p.autobar_data.halt_effect, true)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func is_active(effect: String) -> bool:
	return active.get(effect, 0) > 0


func _on_state(_key: String, effect: String, halted: bool) -> void:
	if effect.is_empty():
		return
	var before := is_active(effect)
	active[effect] = maxi(active.get(effect, 0) + (1 if halted else -1), 0)
	if is_active(effect) != before:
		_apply(effect, is_active(effect))


func _apply(effect: String, on: bool) -> void:
	match effect:
		"light":
			if _dim_tween:
				_dim_tween.kill()
			_dim_tween = create_tween()
			_dim_tween.tween_property(_dim, "color:a", dim_alpha if on else 0.0, 1.2)
		"time":
			Engine.time_scale = slow_time_scale if on else 1.0
		"gravity":
			_set_sway(on)
		"entropy":
			var fx := get_tree().get_first_node_in_group("corruption_fx")
			if fx and fx.has_method("set_bonus"):
				fx.set_bonus("entropy", entropy_corruption if on else 0.0)


func _set_sway(on: bool) -> void:
	for w in _sway:
		if is_instance_valid(_sway[w]):
			_sway[w].kill()
		if is_instance_valid(w):
			w.create_tween().tween_property(w, "rotation", 0.0, 0.6)
	_sway.clear()
	if not on:
		return
	for w in get_tree().get_nodes_in_group("win98_window"):
		if not w is Control:
			continue
		w.pivot_offset = w.size / 2.0
		var amp := deg_to_rad(sway_degrees) * randf_range(0.6, 1.0)
		var t: Tween = w.create_tween().set_loops()
		t.tween_property(w, "rotation", amp, randf_range(1.6, 2.6)).set_trans(Tween.TRANS_SINE)
		t.tween_property(w, "rotation", -amp, randf_range(1.6, 2.6)).set_trans(Tween.TRANS_SINE)
		_sway[w] = t
