# statistics.gd: programa "Statistics" (STATS.EXE). Conta o que você fez pelo universo ao
# longo de todas as vidas dele (sobrevive aos reboots) e diz quanto isso significa.
# Só escuta o EventBus; guarda a própria seção no save. Atualiza a tela por Timer de 1 s e só
# enquanto está visível. Tirar a janela tira o programa.
extends VBoxContainer

const SAVE_KEY := "statistics"
const HUMAN_LIFE_S := 80.0 * 365.0 * 24.0 * 3600.0
var COMMENTS := [
	I18n.key("Cosmic significance of all this: 0.0000000%."),
	I18n.key("Universes saved: 1 (unverified)."),
	I18n.key("Your contribution has been noted. The note was lost."),
	I18n.key("Ranked #1 among all known clickers. Out of 1."),
	I18n.key("These numbers will be erased by the heat death of the universe. Enjoy them."),
]

var data := {
	"clicks": 0, "bars": 0, "seconds": 0, "reboots": 0,
	"demands_ok": 0, "demands_failed": 0, "halts": 0, "best_rate": 0.0,
}

var _values: Dictionary = {}  # chave -> Label
var _comment: Label
var _last_clicks := -1
var _recent: PackedInt64Array = []


func _ready() -> void:
	add_to_group("saveable")
	add_theme_constant_override("separation", 6)
	var save := get_node_or_null("/root/SaveSystem")
	if save and save.has_method("peek_section"):
		load_save_data(save.peek_section(SAVE_KEY))
	_build()
	_last_clicks = GameState.clicks
	EventBus.clicks_changed.connect(_on_clicks)
	EventBus.points_earned.connect(func(amount: int, _s: String) -> void: data.bars += amount)
	EventBus.universe_rebooted.connect(func() -> void:
		data.reboots += 1
		_last_clicks = 0)
	EventBus.boss_demand_finished.connect(func(_id: String, ok: bool) -> void:
		data["demands_ok" if ok else "demands_failed"] += 1)
	EventBus.process_state_changed.connect(func(_k: String, _e: String, halted: bool) -> void:
		if halted: data.halts += 1)
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)
	_refresh()


func _build() -> void:
	var col := ProgramUI.scroll_column(self)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	col.add_child(grid)
	for row in [["clicks", I18n.key("Clicks, all lives")], ["bars", I18n.key("/bars produced")], ["seconds", I18n.key("Time served")],
			["reboots", I18n.key("Universe reboots")], ["best_rate", I18n.key("Best clicks/s")], ["demands", I18n.key("Boss demands (met/failed)")],
			["halts", I18n.key("Processes you let die")], ["life", I18n.key("Human lifetimes spent")]]:
		var name_l := ProgramUI.label(row[1], "SmallLabel")
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_l)
		var v := Label.new()
		v.name = "value_" + row[0]
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(v)
		_values[row[0]] = v
	col.add_child(HSeparator.new())
	_comment = ProgramUI.label("", "SmallLabel")
	_comment.name = "Comment"
	col.add_child(_comment)


func _on_clicks(total: int) -> void:
	var delta := total - _last_clicks
	_last_clicks = total
	if delta <= 0 or delta > 10:
		return  # Carregou o save ou reiniciou: não é clique novo
	data.clicks += delta
	var now := Time.get_ticks_msec()
	_recent.append(now)
	while _recent.size() > 0 and now - _recent[0] > 3000:
		_recent.remove_at(0)
	data.best_rate = maxf(data.best_rate, _recent.size() / 3.0)


func _tick() -> void:
	data.seconds += 1
	if is_visible_in_tree():
		_refresh()


func _refresh() -> void:
	_values.clicks.text = str(data.clicks)
	_values.bars.text = str(data.bars)
	var s: int = data.seconds
	_values.seconds.text = "%dh %02dm %02ds" % [s / 3600, (s / 60) % 60, s % 60]
	_values.reboots.text = str(data.reboots)
	_values.best_rate.text = "%.1f" % data.best_rate
	_values.demands.text = "%d / %d" % [data.demands_ok, data.demands_failed]
	_values.halts.text = str(data.halts)
	_values.life.text = "%.8f" % (s / HUMAN_LIFE_S)
	if s % 20 == 0 or _comment.text.is_empty():
		_comment.text = COMMENTS[(s / 20) % COMMENTS.size()]


func get_save_data() -> Dictionary:
	return data.duplicate()


func load_save_data(saved: Dictionary) -> void:
	for k in saved:
		if data.has(k):
			data[k] = saved[k]
	for k in ["clicks", "bars", "seconds", "reboots", "demands_ok", "demands_failed", "halts"]:
		data[k] = int(data[k])
	data.best_rate = float(data.best_rate)
