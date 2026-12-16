# EffectSystem.gd (autoload EffectSystem)
# Tabela única de efeitos de upgrade. Os dados (upgrades.tres, reset_upgrades/*.tres) só
# guardam o tipo e o valor; o que cada tipo faz fica aqui. Para criar um efeito novo,
# acrescente uma entrada em EFFECTS e um caso em _apply.
extends Node

var EFFECTS := {  # var (não const) para os textos passarem pelo I18n.key
	"main_bar_speed": {"name": I18n.key("Bar Speed"), "desc": I18n.key("Sets how much of the main bar each click fills (%), until the next reboot.")},
	"main_bar_points": {"name": I18n.key("Bar Points"), "desc": I18n.key("Adds /bars per completed main bar, until the next reboot.")},
	"critical_hit": {"name": I18n.key("Critical"), "desc": I18n.key("Chance to double the points of a completed bar.")},
	"permanent_main_bar_speed": {"name": I18n.key("Base System Speed %"), "desc": I18n.key("Permanently makes the main bar faster (%).")},
	"permanent_main_bar_points": {"name": I18n.key("Base System Points"), "desc": I18n.key("Permanently increases the points per completed main bar.")},
	"permanent_critical_hit": {"name": I18n.key("Base System Critical"), "desc": I18n.key("Permanently increases the critical chance.")},
	"new_bar": {"name": I18n.key("New Bar"), "desc": I18n.key("Adds a new automatic bar.")},
	"the_boss": {"name": I18n.key("Be The Boss"), "desc": I18n.key("???")},
}


func has_effect(effect_type: String) -> bool:
	return EFFECTS.has(effect_type)


func apply_effect(effect_type: String, effect_value: float, bar: Resource = null) -> void:
	if not has_effect(effect_type):
		EventBus.notify.emit("System", "Unknown effect type: '%s'" % effect_type, "error")
		return
	_apply(effect_type, effect_value, bar)


func _apply(effect_type: String, value: float, bar: Resource) -> void:
	match effect_type:
		"main_bar_speed":
			# Cada patch de velocidade define quanto um clique enche (%); comprar um mais fraco
			# depois de um mais forte não pode piorar a barra
			GameState.set_stat("main_bar_speed_multiplier", maxf(value, float(GameState.resetable_stats["main_bar_speed_multiplier"])))
		"main_bar_points":
			GameState.add_stat("main_bar_points_bonus", int(value))
		"critical_hit":
			GameState.set_stat("critical_hit", maxf(value, float(GameState.resetable_stats["critical_hit"])))
		"permanent_main_bar_speed":
			# Valor em %: "+5" deixa a barra 5% mais rápida (antes multiplicava por 6)
			GameState.add_permanent("main_bar_speed_base", value / 100.0)
		"permanent_main_bar_points":
			GameState.add_permanent("main_bar_points_base", int(value))
		"permanent_critical_hit":
			# Antes virava int e uma chance de 0.05 caía para 0
			GameState.add_permanent("permanent_critical_hit", value)
		"new_bar":
			EventBus.auto_bar_requested.emit(bar)
		"the_boss":
			EventBus.end_game_requested.emit()


func get_readable_effect_name(effect_type: String) -> String:
	return tr(EFFECTS.get(effect_type, {}).get("name", "Unknown Effect"))


func get_readable_effect(effect_type: String) -> String:
	return tr(EFFECTS.get(effect_type, {}).get("desc", "Unknown effect."))
