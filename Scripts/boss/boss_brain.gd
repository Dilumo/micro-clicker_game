# boss_brain.gd: o humor do Boss. Fica dentro da cena do Boss (grupo "boss_brain").
# Lê só sinais do EventBus e o GameState; avisa a mudança de humor pelo EventBus e fala no
# terminal com as falas de Data/boss/lines.tres (categoria = humor ou evento).
#
# Humores: sleeping -> curious -> satisfied / impatient -> furious, e revelation no fim.
# - sleeping: universo recém-ligado (poucos cliques na vida).
# - satisfied: ritmo alto de cliques ou exigência cumprida há pouco.
# - impatient / furious: tempo parado ou exigências falhadas seguidas.
# - revelation: progresso grande (muitos reboots).
# Checa a cada TICK segundos (nada por quadro). Tirar este nó deixa o olho só flutuando.
extends Node

const SAVE_KEY := "boss_brain"
const TICK := 0.5
const MOODS := ["sleeping", "curious", "satisfied", "impatient", "furious", "revelation"]

@export var lines: BossLines
## Cliques na vida até o Boss acordar
@export var wake_clicks := 8
## Cliques por segundo (média de rate_window s) para ficar satisfeito
@export var satisfied_rate := 3.0
@export var rate_window := 5.0
## Segundos parado para ficar impaciente / furioso
@export var impatient_after := 15.0
@export var furious_after := 45.0
## Exigências falhadas seguidas que deixam furioso
@export var furious_fail_streak := 2
## Segundos de satisfação depois de uma exigência cumprida
@export var pleased_time := 12.0
## /infinit/bars para a revelação
@export var revelation_reset_points := 40
## Tempo mínimo num humor antes de trocar (evita piscar entre dois)
@export var min_mood_time := 3.0
## Intervalo mínimo entre duas falas do próprio cérebro
@export var talk_cooldown := 8.0

var mood := ""
var fail_streak := 0
var seen_events: Dictionary = {}  # evento -> true (falas de "primeira vez")

var _click_times: PackedFloat64Array = []
var _last_click := 0.0
var _mood_since := -INF
var _pleased_until := -INF
var _last_talk := -INF
var _times_minimized := 0  # Nesta sessão: a partir da 3ª vez ele perde a paciência
var _last_window_talk := -INF


func _ready() -> void:
	add_to_group("boss_brain")
	add_to_group("saveable")
	var save := get_node_or_null("/root/SaveSystem")
	if save and save.has_method("peek_section"):
		load_save_data(save.peek_section(SAVE_KEY))
	_last_click = _now()
	EventBus.clicks_changed.connect(_on_click.unbind(1))
	EventBus.boss_demand_finished.connect(_on_demand_finished)
	EventBus.auto_bar_requested.connect(func(_d: Resource) -> void: _event("event_first_process"))
	EventBus.upgrade_bought.connect(func(_n: String, _l: int) -> void: _event("event_first_upgrade"))
	EventBus.points_changed.connect(_on_points)
	EventBus.universe_formatted.connect(func(_g: int) -> void: say("event_format", true))
	EventBus.program_opened.connect(func(id: String) -> void: say("event_program_" + id.to_lower()))
	EventBus.lore_file_opened.connect(func(_f: String) -> void: say("event_lore_file"))
	EventBus.process_unstable.connect(func(_k: String) -> void: say("event_process_unstable"))
	EventBus.process_state_changed.connect(func(_k: String, _e: String, halted: bool) -> void:
		say("event_process_halted" if halted else "event_process_restored", true))
	var timer := Timer.new()
	timer.wait_time = TICK
	timer.autostart = true
	timer.timeout.connect(_evaluate)
	add_child(timer)
	if GameState.clicks > 0:
		_event("event_welcome_back", true)
	_watch_window.call_deferred()
	_evaluate()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _on_click() -> void:
	var t := _now()
	_last_click = t
	_click_times.append(t)
	if _click_times.size() > 64:
		_click_times = _click_times.slice(_click_times.size() - 64)


## Comenta quando os /bars passam de uma potência de 10 (1000, 10000, ...)
var _milestone := 0

func _on_points(points: int) -> void:
	if points < 1000:
		return
	var digits := str(points).length()
	if digits > _milestone:
		var first := _milestone == 0
		_milestone = digits
		if not first:
			say("event_milestone")


func click_rate() -> float:
	var t := _now()
	var count := 0
	for ct in _click_times:
		if t - ct <= rate_window:
			count += 1
	return count / rate_window


func idle_time() -> float:
	return _now() - _last_click


## O humor que as regras pedem agora (sem a histerese).
func wanted_mood() -> String:
	var t := _now()
	if GameState.reset_points >= revelation_reset_points:
		return "revelation"
	if GameState.clicks < wake_clicks and GameState.reset_points == 0:
		return "sleeping"
	if fail_streak >= furious_fail_streak or idle_time() >= furious_after:
		return "furious"
	if t < _pleased_until or click_rate() >= satisfied_rate:
		return "satisfied"
	if idle_time() >= impatient_after:
		return "impatient"
	return "curious"


func _evaluate() -> void:
	var wanted := wanted_mood()
	if wanted == mood:
		return
	if not mood.is_empty() and _now() - _mood_since < min_mood_time:
		return
	set_mood(wanted)


## Troca o humor na hora (público para testes e para quem quiser forçar).
func set_mood(new_mood: String) -> void:
	if new_mood == mood or not new_mood in MOODS:
		return
	var previous := mood
	mood = new_mood
	_mood_since = _now()
	EventBus.boss_mood_changed.emit(mood, previous)
	if previous == "sleeping" and not seen_events.has("event_first_wake"):
		_event("event_first_wake")  # "Funcionário novo!": só na primeira vez que acorda
	elif not previous.is_empty():
		say(mood)


func _on_demand_finished(_id: String, success: bool) -> void:
	say("event_demand_ok" if success else "event_demand_failed", true)
	if success:
		fail_streak = 0
		_pleased_until = _now() + pleased_time
	else:
		fail_streak += 1
	_mood_since = -INF  # Reação imediata
	_evaluate()


## Reclama quando a janela onde ele está é minimizada (e comenta quando volta). Procura a
## janela subindo pelos pais; fora de uma janela, não faz nada.
func _watch_window() -> void:
	var node := get_parent()
	while node and not node.has_signal("minimized_changed"):
		node = node.get_parent()
	if node:
		node.minimized_changed.connect(_on_window_minimized)


func _on_window_minimized(_window: Node, minimized: bool) -> void:
	if _now() - _last_window_talk < 3.0:
		return  # Minimizar e restaurar sem parar não vira metralhadora de falas
	_last_window_talk = _now()
	if minimized:
		_times_minimized += 1
		say("event_minimized_again" if _times_minimized >= 3 else "event_minimized", true)
	else:
		say("event_restored", true)


## Fala de "primeira vez" (uma vez por save) ou, com always, toda vez.
func _event(category: String, always := false) -> void:
	if not always and seen_events.has(category):
		return
	seen_events[category] = true
	say(category, true)


## Fala uma linha da categoria no terminal. force ignora o intervalo mínimo.
func say(category: String, force := false) -> bool:
	if lines == null or not lines.has_lines(category):
		return false
	if not force and _now() - _last_talk < talk_cooldown:
		return false
	_last_talk = _now()
	EventBus.notify.emit("The Boss", tr(lines.pick(category)), "boss")
	return true


func get_save_data() -> Dictionary:
	return {"seen_events": seen_events.keys(), "fail_streak": fail_streak}


func load_save_data(data: Dictionary) -> void:
	seen_events.clear()
	for e in data.get("seen_events", []):
		seen_events[str(e)] = true
	fail_streak = int(data.get("fail_streak", 0))
