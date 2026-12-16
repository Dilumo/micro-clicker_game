# UpgradeManager.gd: loja de upgrades do gameplay (painel da direita).
# Lê os upgrades de Data/upgrades.tres, mostra os que já destravaram e vende.
# As condições ("clicks >= 100") são compiladas uma vez; o desbloqueio é conferido no
# máximo uma vez por quadro, quando pontos ou cliques mudam.
class_name UpgradeManager
extends Node

@export var upgrade_scene: PackedScene
@export var upgrades_resource: UpgradesList
## Onde os cards dos upgrades entram (padrão: ScrollContainer/VBoxContainer)
@export var list_container: Container

var _conditions: Dictionary = {}  # nome -> Expression (null = sem condição)
var _shown: Dictionary = {}       # nome -> card na lista
var _check_queued := false
var _placeholder: Label


func _ready() -> void:
	if list_container == null:
		list_container = get_node_or_null("ScrollContainer/VBoxContainer")
	_placeholder = Label.new()
	_placeholder.name = "Empty"
	_placeholder.text = I18n.key("No patches available yet.\nKeep the universe running.")
	_placeholder.theme_type_variation = "SmallLabel"
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list_container.add_child(_placeholder)
	if upgrades_resource == null:
		push_error("[UpgradeManager] upgrades_resource não configurado")
		return
	for u in upgrades_resource.upgrades:
		_conditions[u.name] = _compile(u)
	_check_unlocks()
	EventBus.points_changed.connect(_queue_check.unbind(1))
	EventBus.clicks_changed.connect(_queue_check.unbind(1))


func _compile(u: UpgradeData) -> Expression:
	if u.unlock_condition.strip_edges().is_empty():
		return null
	var expr := Expression.new()
	if expr.parse(u.unlock_condition, ["points", "clicks"]) != OK:
		EventBus.notify.emit("System", "Bad unlock condition in '%s'" % u.name, "error")
		push_error("[UpgradeManager] Condição inválida em '%s': %s" % [u.name, expr.get_error_text()])
	return expr


func _queue_check() -> void:
	if not _check_queued:
		_check_queued = true
		_check_unlocks.call_deferred()


func _check_unlocks() -> void:
	_check_queued = false
	if upgrades_resource == null:
		return
	var points := int(GameState.resetable_stats["section_points_bar"])
	for u in upgrades_resource.upgrades:
		if _shown.has(u.name) or GameState.get_upgrade_level(u.name) > 0:
			continue
		if _is_unlocked(u, points, GameState.clicks):
			_add_card(u)


func _is_unlocked(u: UpgradeData, points: int, clicks: int) -> bool:
	var expr: Expression = _conditions.get(u.name)
	if expr == null:
		return true
	var result = expr.execute([points, clicks], self)
	return not expr.has_execute_failed() and result == true


func _add_card(u: UpgradeData) -> void:
	var card := upgrade_scene.instantiate()
	card.upgrade_name = u.name
	card.upgrade_cost = calculate_cost(u, GameState.get_upgrade_level(u.name))
	card.upgrade_description = u.description
	card.effect_type = u.effect_type
	card.effect_value = u.effect_value
	card.upgrade_clicked.connect(purchase_upgrade)
	list_container.add_child(card)
	_shown[u.name] = card
	_placeholder.visible = false
	EventBus.notify.emit("System", tr("New upgrade available: %s") % tr(u.name), "unlock")


func purchase_upgrade(upgrade_name: String) -> void:
	var u := _find(upgrade_name)
	var card: Node = _shown.get(upgrade_name)
	if u == null or card == null:
		return
	var level := GameState.get_upgrade_level(upgrade_name)
	if not GameState.spend_points(calculate_cost(u, level)):
		card.cant_buy_upgrade()
		return
	var effects := get_node_or_null("/root/EffectSystem")
	if effects:
		effects.apply_effect(u.effect_type, calculate_effect(u, level), u.new_bar_data)
	GameState.set_upgrade_level(upgrade_name, level + 1)
	_shown.erase(upgrade_name)
	card.queue_free()
	_placeholder.visible = _shown.is_empty()
	EventBus.upgrade_bought.emit(upgrade_name, level + 1)
	EventBus.save_requested.emit()


func calculate_cost(u: UpgradeData, level: int) -> int:
	return int(u.base_cost * pow(u.cost_growth, level))


func calculate_effect(u: UpgradeData, level: int) -> float:
	return u.base_effect + level * u.effect_growth


func _find(upgrade_name: String) -> UpgradeData:
	for u in upgrades_resource.upgrades:
		if u.name == upgrade_name:
			return u
	return null
