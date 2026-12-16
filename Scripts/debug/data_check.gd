# data_check.gd
# Autoload de debug (DataCheck): valida os dados do jogo uma vez, ao iniciar.
# Cada problema vira push_error (quebra o jogo) ou push_warning (suspeito):
# aparecem no Output do editor e entram sozinhos no relatório do TestReport.
#
# Não depende de nenhum outro sistema: apagar este autoload não muda nada no jogo.
# Só roda em build de debug. Custo: carrega ~35 recursos uma vez (poucos ms).
#
# O que confere:
#   - Upgrades da loja (Data/upgrades.tres): tipo de efeito conhecido (tabela do EffectSystem), condição de
#     desbloqueio válida, barra nova com dados, nome sem espaço sobrando, nome repetido.
#   - Upgrades de reset (Data/reset_upgrades/): tipo de efeito, valor numérico, pré-requisitos.
#   - Barras automáticas usadas pelos upgrades: chave, velocidade e progresso máximo.
extends Node

const UPGRADES_PATH := "res://Data/upgrades.tres"
const RESET_UPGRADES_DIR := "res://Data/reset_upgrades"

# Variáveis que o UpgradeManager passa para a expressão de desbloqueio
const CONDITION_VARS := ["points", "clicks"]

var _errors := 0
var _warnings := 0


func _ready() -> void:
	if not OS.is_debug_build():
		return
	var start := Time.get_ticks_usec()
	_check_shop_upgrades()
	_check_reset_upgrades()
	print("[DataCheck] Dados conferidos em %.1f ms: %d erro(s), %d aviso(s)" % [
		(Time.get_ticks_usec() - start) / 1000.0, _errors, _warnings])
	queue_free()  # Não precisa ficar na árvore


func _check_shop_upgrades() -> void:
	var list = load(UPGRADES_PATH) if ResourceLoader.exists(UPGRADES_PATH) else null
	if list == null or not ("upgrades" in list):
		_error("Lista de upgrades não carregou: %s" % UPGRADES_PATH)
		return
	var names := {}
	for u in list.upgrades:
		if u == null:
			_error("Upgrade vazio em %s" % UPGRADES_PATH)
			continue
		var where := "upgrade '%s'" % u.name
		_check_name(u.name, where, names)
		if not _effect_exists(u.effect_type):
			_error("%s: efeito desconhecido '%s' (a compra não faz nada)" % [where, u.effect_type])
		_check_condition(u.unlock_condition, where)
		if u.effect_type == "new_bar":
			_check_auto_bar(u.new_bar_data, where)


func _check_reset_upgrades() -> void:
	if not DirAccess.dir_exists_absolute(RESET_UPGRADES_DIR):
		return
	var names := {}
	# list_directory lida com os .remap de builds exportadas
	for file in ResourceLoader.list_directory(RESET_UPGRADES_DIR):
		if not file.ends_with(".tres"):
			continue
		var path := "%s/%s" % [RESET_UPGRADES_DIR, file]
		var u = load(path)
		if u == null or not ("effects" in u):
			_error("Upgrade de reset não carregou: %s" % path)
			continue
		var where := "upgrade de reset '%s' (%s)" % [u.name, file]
		_check_name(u.name, where, names)
		if u.effects.is_empty():
			_warning("%s: sem efeitos" % where)
		for effect in u.effects:
			var type := str(effect.get("type", ""))
			var value := str(effect.get("value", ""))
			if not _effect_exists(type):
				_error("%s: efeito desconhecido '%s'" % [where, type])
			if not value.is_valid_float():
				_error("%s: valor '%s' do efeito '%s' não é número" % [where, value, type])
		for pre in u.prerequisites:
			if pre == null:
				_error("%s: pré-requisito vazio" % where)


## A tabela de efeitos é a do EffectSystem; sem ele, não há efeito para conferir.
func _effect_exists(effect_type: String) -> bool:
	var effects := get_node_or_null("/root/EffectSystem")
	return effects == null or effects.has_effect(effect_type)


func _check_name(upgrade_name: String, where: String, seen: Dictionary) -> void:
	if upgrade_name.strip_edges().is_empty():
		_error("%s: sem nome" % where)
	elif upgrade_name != upgrade_name.strip_edges():
		# O nome é a chave no save: corrigir muda a chave dos saves antigos
		_warning("%s: nome com espaço no começo ou no fim" % where)
	if seen.has(upgrade_name):
		_error("%s: nome repetido (o save guarda compras pelo nome)" % where)
	seen[upgrade_name] = true


func _check_condition(condition: String, where: String) -> void:
	if condition.strip_edges().is_empty():
		return  # Sem condição: já começa desbloqueado
	var expr := Expression.new()
	if expr.parse(condition, CONDITION_VARS) != OK:
		_error("%s: condição inválida '%s': %s" % [where, condition, expr.get_error_text()])
		return
	var result = expr.execute([0, 0])
	if expr.has_execute_failed() or typeof(result) != TYPE_BOOL:
		_error("%s: condição '%s' não devolve verdadeiro/falso" % [where, condition])


func _check_auto_bar(bar: Resource, where: String) -> void:
	if bar == null:
		_error("%s: efeito new_bar sem new_bar_data" % where)
		return
	if str(bar.get("key")).is_empty():
		_error("%s: barra '%s' sem key (não é restaurada ao carregar o save)" % [where, bar.get("bar_name")])
	if float(bar.get("base_speed")) <= 0.0:
		_error("%s: barra com base_speed <= 0" % where)
	if int(bar.get("max_progress")) <= 0:
		_error("%s: barra com max_progress <= 0" % where)


func _error(text: String) -> void:
	_errors += 1
	push_error("[DataCheck] " + text)


func _warning(text: String) -> void:
	_warnings += 1
	push_warning("[DataCheck] " + text)
