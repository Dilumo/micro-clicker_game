# corruption_fx.gd: a dimensão vazando pelo Universe 98. Quanto mais o universo é mantido
# (cliques, reboots), mais as janelas falham: título com letras trocadas, tremida, tinta.
# Tudo por Timer, sorteado de tempos em tempos (nada por quadro). Só usa os métodos públicos
# das janelas (grupo "win98_window") e para sozinho se não houver nenhuma.
# Tirar este nó tira a corrupção; o resto do jogo segue igual.
extends Node

## Intervalo entre falhas com corrupção mínima e máxima (segundos)
@export var interval_calm := Vector2(14.0, 24.0)
@export var interval_broken := Vector2(2.0, 5.0)
## Cliques para chegar à corrupção máxima (cada reboot adiciona reboot_weight)
@export var clicks_for_max := 3000.0
@export var reboot_weight := 0.08
## Abaixo disto nada acontece (o começo do jogo fica limpo)
@export var min_level := 0.03

const GLYPHS := "#$%&?!01▓▒░¥§"
const TINTS := [Color(1.0, 0.55, 0.9), Color(0.55, 1.0, 0.85), Color(0.75, 0.75, 1.0)]

var level := 0.0
## Desligável pelo Painel de Controle
var enabled := true
var _timer: Timer
var _bonus: Dictionary = {}  # origem -> nível extra (ex.: processo de entropia parado)


func _ready() -> void:
	add_to_group("corruption_fx")
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_tick)
	add_child(_timer)
	EventBus.clicks_changed.connect(_update_level.unbind(1))
	EventBus.reset_points_changed.connect(_update_level.unbind(1))
	_update_level()
	_schedule()


func _update_level() -> void:
	var extra := 0.0
	for v in _bonus.values():
		extra += float(v)
	level = clampf(GameState.clicks / clicks_for_max + GameState.reset_points * reboot_weight + extra, 0.0, 1.0)


## Soma um nível extra vindo de outra mecânica (0 tira). Público, para módulos opcionais.
func set_bonus(source: String, amount: float) -> void:
	if amount <= 0.0:
		_bonus.erase(source)
	else:
		_bonus[source] = amount
	_update_level()
	if amount > 0.0:
		_timer.start(clampf(_timer.time_left, 0.1, 1.5))


func _schedule() -> void:
	var lo := lerpf(interval_calm.x, interval_broken.x, level)
	var hi := lerpf(interval_calm.y, interval_broken.y, level)
	_timer.start(randf_range(lo, hi))


func _on_tick() -> void:
	if enabled and level >= min_level:
		glitch_now()
	_schedule()


## Falha numa janela visível sorteada. Devolve o nome dela (vazio se não houver).
func glitch_now() -> String:
	var windows := get_tree().get_nodes_in_group("win98_window").filter(
		func(w: Node) -> bool: return w is CanvasItem and w.is_visible_in_tree())
	if windows.is_empty():
		return ""
	var w: Node = windows.pick_random()
	glitch(w)
	return w.name


## Uma falha numa janela; a intensidade cresce com o nível. Público para testes.
func glitch(window: Node) -> void:
	if window.has_method("glitch_title") and "title" in window:
		_scramble_title(window)
	if window.has_method("glitch_shake") and randf() < 0.3 + level * 0.6:
		var tint: Color = TINTS.pick_random() if randf() < level else Color.WHITE
		window.glitch_shake(1.0 + level * 5.0, 0.12 + level * 0.25, tint)


func _scramble_title(window: Node) -> void:
	var text: String = tr(window.title)
	var swaps := 1 + int(level * text.length() * 0.4)
	for i in swaps:
		var at := randi() % maxi(text.length(), 1)
		text = text.substr(0, at) + GLYPHS[randi() % GLYPHS.length()] + text.substr(at + 1)
	window.glitch_title(text)
	get_tree().create_timer(0.25 + level * 0.6).timeout.connect(func() -> void:
		if is_instance_valid(window):
			window.glitch_title(""))
