# game_state.gd (autoload GameState)
# Estado do jogo: pontos, cliques, stats e o que foi comprado. Só dados e regras de conta;
# não sabe de cenas nem de UI. Mudanças são avisadas pelo EventBus.
# O save chama get_save_data()/load_save_data() (grupo "saveable").
extends Node

const SAVE_KEY := "game_state"

# Valores que voltam ao padrão a cada reset do universo
const DEFAULT_RESETABLE := {
	"main_bar_speed_multiplier": 8.0,
	"main_bar_points_bonus": 10,
	"critical_hit": 0.0,
	"section_points_bar": 0,
	"acquired_upgrades": {},
	"auto_bars": {},
}
const DEFAULT_PERMANENT := {
	"main_bar_speed_base": 1.0,
	"main_bar_points_base": 0,
	"permanent_critical_hit": 0.0,
}

var points_bar: int = 0
var clicks: int = 0
var reset_points: int = 0
var since_started_points_bar: int = 0
var since_reset_clicks: int = 0
var points_for_next_reset: float = 100.0
var reset_progress_multiplier: float = 1.02

var resetable_stats: Dictionary = DEFAULT_RESETABLE.duplicate(true)
var permanent_upgrades: Dictionary = DEFAULT_PERMANENT.duplicate(true)
## Upgrades de reset comprados (nome -> true). Sobrevivem ao reset.
var reset_upgrades: Dictionary = {}
## Segunda camada de prestígio: /kernel/patches. Ganha ao formatar o universo, que apaga
## até os /infinit/bars e a árvore de reset. Os upgrades do kernel mudam regras do jogo.
const FORMAT_MIN_INFINIT := 20
## 2: velocidade permanente passou a ser em % (antes cada ponto somava 100%)
const BALANCE_VERSION := 2
var infinit_earned := 0        # /infinit/bars ganhos desde o último format
var kernel_patches := 0
var kernel_upgrades: Dictionary = {}  # id -> nível
var formats := 0
## Multiplicador temporário dos pontos ganhos (recompensa do Boss); não vai para o save
var boost_multiplier := 1.0
var _boost_timer: Timer


func _ready() -> void:
	add_to_group("saveable")
	# Toda fonte de pontos passa por aqui
	EventBus.points_earned.connect(func(amount: int, _source: String) -> void:
		add_points(roundi(amount * boost_multiplier)))
	EventBus.points_boost_requested.connect(apply_boost)
	_boost_timer = Timer.new()
	_boost_timer.one_shot = true
	_boost_timer.timeout.connect(func() -> void:
		boost_multiplier = 1.0
		EventBus.points_boost_changed.emit(1.0, 0.0))
	add_child(_boost_timer)


## Multiplica os pontos ganhos por um tempo. Um bônus novo substitui o anterior.
func apply_boost(multiplier: float, seconds: float) -> void:
	boost_multiplier = maxf(multiplier, 0.0)
	_boost_timer.start(maxf(seconds, 0.01))
	EventBus.points_boost_changed.emit(boost_multiplier, seconds)


# --- Pontos e cliques ----------------------------------------------------

func add_points(amount: int) -> void:
	points_bar += amount
	since_started_points_bar += amount
	resetable_stats["section_points_bar"] += amount
	_check_reset_points()
	EventBus.points_changed.emit(points_bar)


## Gasta pontos se houver saldo. Devolve true se gastou.
func spend_points(cost: int) -> bool:
	if points_bar < cost:
		return false
	points_bar -= cost
	EventBus.points_changed.emit(points_bar)
	return true


func add_click() -> void:
	clicks += 1
	since_reset_clicks += 1
	EventBus.clicks_changed.emit(clicks)


func spend_reset_points(cost: int) -> bool:
	if reset_points < cost:
		return false
	reset_points -= cost
	EventBus.reset_points_changed.emit(reset_points)
	return true


func _check_reset_points() -> void:
	var gained := false
	while since_started_points_bar >= points_for_next_reset:
		reset_points += 1
		infinit_earned += 1
		since_started_points_bar -= int(points_for_next_reset)
		points_for_next_reset *= _reset_growth()
		gained = true
	if gained:
		EventBus.reset_points_changed.emit(reset_points)


# --- Stats ---------------------------------------------------------------

func get_main_bar_speed() -> float:
	return float(resetable_stats["main_bar_speed_multiplier"]) * float(permanent_upgrades["main_bar_speed_base"])


func get_main_bar_points() -> int:
	return int(resetable_stats["main_bar_points_bonus"]) + int(permanent_upgrades["main_bar_points_base"])


func get_critical_chance() -> float:
	return float(resetable_stats["critical_hit"]) + float(permanent_upgrades["permanent_critical_hit"])


func set_stat(key: String, value: Variant) -> void:
	resetable_stats[key] = value
	EventBus.stats_changed.emit()


func add_stat(key: String, value: Variant) -> void:
	resetable_stats[key] = resetable_stats.get(key, 0) + value
	EventBus.stats_changed.emit()


func add_permanent(key: String, value: Variant) -> void:
	permanent_upgrades[key] = permanent_upgrades.get(key, 0) + value
	EventBus.stats_changed.emit()


# --- Upgrades e barras ---------------------------------------------------

func get_upgrade_level(upgrade_name: String) -> int:
	return int(resetable_stats["acquired_upgrades"].get(upgrade_name, 0))


func set_upgrade_level(upgrade_name: String, level: int) -> void:
	resetable_stats["acquired_upgrades"][upgrade_name] = level


func get_auto_bars() -> Dictionary:
	return resetable_stats["auto_bars"]


func set_auto_bar(bar_name: String, data: Dictionary) -> void:
	resetable_stats["auto_bars"][bar_name] = data


func is_reset_upgrade_owned(upgrade_name: String) -> bool:
	return reset_upgrades.get(upgrade_name, false)


func own_reset_upgrade(upgrade_name: String) -> void:
	reset_upgrades[upgrade_name] = true


# --- Kernel (prestígio profundo) ------------------------------------------

func get_kernel_level(id: String) -> int:
	return int(kernel_upgrades.get(id, 0))


func buy_kernel_upgrade(id: String, cost: int) -> bool:
	if kernel_patches < cost:
		return false
	kernel_patches -= cost
	kernel_upgrades[id] = get_kernel_level(id) + 1
	EventBus.kernel_changed.emit()
	EventBus.stats_changed.emit()
	return true


## Quantos /kernel/patches um format daria agora (0 se ainda não pode).
func format_gain() -> int:
	if infinit_earned < FORMAT_MIN_INFINIT:
		return 0
	return int(floor(sqrt(infinit_earned / 5.0)))


func _reset_growth() -> float:
	# "Lazy Exponent" no kernel: o próximo /infinit/bar fica menos caro
	return maxf(reset_progress_multiplier - 0.003 * get_kernel_level("lazy_exponent"), 1.005)


func _head_start() -> int:
	return 250 * get_kernel_level("head_start")


## Formata o universo: apaga tudo menos o kernel e dá /kernel/patches. Devolve o ganho.
func format_universe() -> int:
	var gain := format_gain()
	if gain <= 0:
		return 0
	kernel_patches += gain
	formats += 1
	infinit_earned = 0
	reset_points = 0
	since_started_points_bar = 0
	since_reset_clicks = 0
	points_for_next_reset = 100.0
	permanent_upgrades = DEFAULT_PERMANENT.duplicate(true)
	reset_upgrades = {}
	EventBus.reset_points_changed.emit(reset_points)
	EventBus.universe_formatted.emit(gain)
	EventBus.kernel_changed.emit()
	reboot()
	return gain


## Reinicia o universo: zera pontos, cliques e stats resetáveis. Mantém os permanentes.
func reboot() -> void:
	points_bar = _head_start()
	clicks = 0
	resetable_stats = DEFAULT_RESETABLE.duplicate(true)
	EventBus.points_changed.emit(points_bar)
	EventBus.clicks_changed.emit(clicks)
	EventBus.stats_changed.emit()
	EventBus.universe_rebooted.emit()


# --- Save ----------------------------------------------------------------

func get_save_data() -> Dictionary:
	return {
		"points_bar": points_bar,
		"clicks": clicks,
		"reset_points": reset_points,
		"since_started_points_bar": since_started_points_bar,
		"since_reset_clicks": since_reset_clicks,
		"points_for_next_reset": points_for_next_reset,
		"reset_progress_multiplier": reset_progress_multiplier,
		"resetable_stats": resetable_stats,
		"permanent_upgrades": permanent_upgrades,
		"reset_upgrades": reset_upgrades,
		"infinit_earned": infinit_earned,
		"kernel_patches": kernel_patches,
		"kernel_upgrades": kernel_upgrades,
		"formats": formats,
		"balance": BALANCE_VERSION,
	}


## Aceita o formato novo e o antigo (save "flat" do global.gd, com "upgrades_state").
func load_save_data(data: Dictionary) -> void:
	points_bar = int(data.get("points_bar", 0))
	clicks = int(data.get("clicks", 0))
	reset_points = int(data.get("reset_points", 0))
	since_started_points_bar = int(data.get("since_started_points_bar", 0))
	since_reset_clicks = int(data.get("since_reset_clicks", 0))
	points_for_next_reset = float(data.get("points_for_next_reset", 100.0))
	reset_progress_multiplier = float(data.get("reset_progress_multiplier", 1.02))
	resetable_stats = _merge_defaults(data.get("resetable_stats", {}), DEFAULT_RESETABLE)
	permanent_upgrades = _merge_defaults(data.get("permanent_upgrades", {}), DEFAULT_PERMANENT)
	if int(data.get("balance", 1)) < 2:
		# Save antigo: 1 + soma dos valores vira 1 + soma/100 (mesmos upgrades, conta nova)
		var base := float(permanent_upgrades["main_bar_speed_base"])
		permanent_upgrades["main_bar_speed_base"] = 1.0 + (base - 1.0) / 100.0
	reset_upgrades = data.get("reset_upgrades", data.get("upgrades_state", {}))
	# Saves de antes do kernel: conta os /infinit/bars atuais como ganhos
	infinit_earned = int(data.get("infinit_earned", reset_points))
	kernel_patches = int(data.get("kernel_patches", 0))
	formats = int(data.get("formats", 0))
	kernel_upgrades = {}
	var ku: Dictionary = data.get("kernel_upgrades", {})
	for k in ku:
		kernel_upgrades[str(k)] = int(ku[k])
	# Nomes antigos tinham espaço sobrando ("Critical Hits "): normaliza as chaves
	# JSON devolve todo número como float: volta os inteiros para int
	for key in ["main_bar_points_bonus", "section_points_bar"]:
		resetable_stats[key] = int(resetable_stats[key])
	permanent_upgrades["main_bar_points_base"] = int(permanent_upgrades["main_bar_points_base"])
	resetable_stats["acquired_upgrades"] = _strip_keys(resetable_stats["acquired_upgrades"])
	for key in resetable_stats["acquired_upgrades"]:
		resetable_stats["acquired_upgrades"][key] = int(resetable_stats["acquired_upgrades"][key])
	reset_upgrades = _strip_keys(reset_upgrades)
	EventBus.points_changed.emit(points_bar)
	EventBus.clicks_changed.emit(clicks)
	EventBus.reset_points_changed.emit(reset_points)
	EventBus.stats_changed.emit()


func _merge_defaults(saved: Dictionary, defaults: Dictionary) -> Dictionary:
	var result := defaults.duplicate(true)
	for key in saved:
		result[key] = saved[key]
	return result


func _strip_keys(dict: Dictionary) -> Dictionary:
	var result := {}
	for key in dict:
		result[str(key).strip_edges()] = dict[key]
	return result
