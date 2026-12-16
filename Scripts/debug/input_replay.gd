# input_replay.gd
# Autoload de debug: executa uma sequência de inputs lida de um arquivo JSON
# e salva capturas de tela em momentos definidos.
#
# Só roda em build de debug e quando o arquivo de roteiro existe
# (res://debug/input_replay.json). Ao iniciar, o roteiro é renomeado para
# input_replay.last.json: roda uma vez só. Sem o arquivo, não faz nada.
#
# Formato do roteiro:
# {
#   "steps": [
#     { "wait": 1.0 },                     # espera N segundos
#     { "hold": "ui_accept" },             # começa a segurar uma ação
#     { "release": "ui_accept" },          # solta uma ação
#     { "tap": "ui_accept" },              # aperta e solta no frame seguinte
#     { "press": "ui_left", "for": 0.5 },  # segura por N segundos e solta
#     { "key": "SPACE" },                  # aperta e solta uma tecla física
#     { "mouse": [120, 0] },               # movimento relativo do mouse
#     { "click": [400, 300] },             # clique esquerdo numa posição da tela
#     { "click": "Main/top_bar/btn_reset" },  # clique no centro de um Control (caminho a partir da cena atual)
#     { "click": "Lista/#0/Botao", "times": 20, "interval": 0.05 },  # "#N" = N-ésimo filho; repete o clique
#     { "click": "Lista/[upgrade_name=Extra]/Botao" },  # "[prop=valor]" = filho com essa propriedade
#     { "wait_node": "Main/top_bar", "timeout": 15 },  # espera o nó existir (ex.: troca de cena)
#     { "scene": "res://Scenes/gameplay.tscn" },        # troca de cena direto
#     { "set": ["/root/global", "save_file_path", "user://teste.json"] },  # muda uma propriedade
#     { "probe": "/root/global", "props": ["points_bar", "clicks"] },     # loga valores (vão para a linha do tempo)
#     { "call": ["/root/NotificationSystem", "notify", ["A", "oi", "info"]] },  # chama um método e loga o retorno
#     { "delete": "user://teste.json" },   # apaga um arquivo de user:// (se existir)
#     { "teleport": [0, 1, -10] },         # move o player (grupo "player"); 2 valores = 2D, 3 = 3D
#     { "shot": "nome" },                  # salva user://replay_shots/nome.png
#     { "quit": true }                     # encerra o jogo
#   ]
# }
extends Node

const SCRIPT_PATH := "res://debug/input_replay.json"
const SHOTS_DIR := "user://replay_shots"

var _held: Array[String] = []


func _ready() -> void:
	if not OS.is_debug_build() or not FileAccess.file_exists(SCRIPT_PATH):
		set_process(false)
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SCRIPT_PATH))
	# Consome o roteiro: roda uma vez só e não atrapalha quem for jogar depois
	var abs_path := ProjectSettings.globalize_path(SCRIPT_PATH)
	var last_path := abs_path.get_basename() + ".last.json"
	if FileAccess.file_exists(last_path):
		DirAccess.remove_absolute(last_path)
	DirAccess.rename_absolute(abs_path, last_path)
	if typeof(data) != TYPE_DICTIONARY or not data.has("steps"):
		push_error("[InputReplay] Roteiro inválido: %s" % SCRIPT_PATH)
		return
	DirAccess.make_dir_recursive_absolute(SHOTS_DIR)
	print("[InputReplay] Iniciando roteiro com %d passos" % data.steps.size())
	_run.call_deferred(data.steps)


func _run(steps: Array) -> void:
	# Espera a cena principal terminar de carregar
	await get_tree().process_frame
	await get_tree().process_frame
	for i in steps.size():
		var step: Dictionary = steps[i]
		# Cliques repetidos poluem a linha do tempo: loga só o passo, não cada clique
		print("[InputReplay] #%d %s" % [i, JSON.stringify(step)])
		if step.has("wait"):
			await _wait(float(step.wait))
		elif step.has("hold"):
			_press(str(step.hold))
		elif step.has("release"):
			_release(str(step.release))
		elif step.has("tap"):
			# Aperta no começo de um quadro, antes dos _process do jogo:
			# senão "is_action_just_pressed" nunca vê o toque
			await get_tree().process_frame
			_press(str(step.tap))
			await get_tree().process_frame
			await get_tree().process_frame
			_release(str(step.tap))
		elif step.has("press"):
			_press(str(step.press))
			await _wait(float(step.get("for", 0.1)))
			_release(str(step.press))
		elif step.has("key"):
			await _key(str(step.key))
		elif step.has("mouse"):
			var ev := InputEventMouseMotion.new()
			ev.relative = Vector2(step.mouse[0], step.mouse[1])
			Input.parse_input_event(ev)
		elif step.has("click"):
			var times := int(step.get("times", 1))
			var interval := float(step.get("interval", 0.05))
			for n in times:
				if not await _click(step.click):
					break
				if n < times - 1:
					await _wait(interval)
		elif step.has("wait_node"):
			await _wait_node(str(step.wait_node), float(step.get("timeout", 10.0)))
		elif step.has("scene"):
			get_tree().change_scene_to_file(str(step.scene))
			await get_tree().process_frame
			await get_tree().process_frame
		elif step.has("set"):
			_set_prop(step.set)
		elif step.has("call"):
			_call(step.call)
		elif step.has("probe"):
			_probe(str(step.probe), step.get("props", []))
		elif step.has("delete"):
			_delete(str(step.delete))
		elif step.has("teleport"):
			_teleport(step.teleport)
		elif step.has("shot"):
			await _shot(str(step.shot))
		elif step.has("quit"):
			break
		else:
			push_warning("[InputReplay] Passo desconhecido: %s" % step)
	for action in _held.duplicate():
		_release(action)
	print("[InputReplay] Roteiro concluído")
	if steps.size() > 0 and steps[-1].has("quit"):
		get_tree().quit()


# --- Ações ---------------------------------------------------------------

func _press(action: String) -> void:
	if not InputMap.has_action(action):
		push_error("[InputReplay] Ação inexistente: %s" % action)
		return
	# Evento de verdade: chega em _input/_unhandled_input E muda o estado da ação
	# (Input.action_press sozinho não dispara os handlers de evento do jogo).
	_send_action(action, true)
	if action not in _held:
		_held.append(action)


func _release(action: String) -> void:
	_send_action(action, false)
	_held.erase(action)


func _send_action(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _key(key_name: String) -> void:
	var code := OS.find_keycode_from_string(key_name)
	if code == KEY_NONE:
		push_error("[InputReplay] Tecla desconhecida: %s" % key_name)
		return
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


# --- Mouse e UI ----------------------------------------------------------

## Clica numa posição [x, y] ou no centro de um Control/Node2D. Devolve false se o alvo não existe.
func _click(target: Variant) -> bool:
	var pos: Vector2
	if target is Array:
		pos = Vector2(target[0], target[1])
	else:
		var node := _find(str(target))
		if node is Control:
			var c := node as Control
			if not c.is_visible_in_tree():
				push_warning("[InputReplay] Clique em nó invisível: %s" % target)
			pos = c.get_global_transform_with_canvas() * (c.size / 2.0)
		elif node is Node2D:
			pos = (node as Node2D).get_global_transform_with_canvas().origin
		else:
			push_error("[InputReplay] Alvo de clique não encontrado: %s" % target)
			return false
		# Posição no canvas -> posição na janela (considera o stretch)
		pos = get_viewport().get_screen_transform() * pos
	# Move o mouse antes: hover e "mouse_entered" funcionam como num clique de verdade
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	Input.parse_input_event(motion)
	# Aperta e solta no mesmo quadro: assim o cursor real do sistema (se estiver sobre a
	# janela) não se mete entre os dois e tira o "hover" do botão
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = pos
		ev.global_position = pos
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.parse_input_event(motion.duplicate())
	await get_tree().process_frame
	return true


## Acha um nó: "/root/..." absoluto, ou relativo à cena atual. "#N" escolhe o N-ésimo filho.
func _find(path: String) -> Node:
	var node: Node = get_tree().root if path.begins_with("/") else get_tree().current_scene
	if node == null:
		return null
	for part in path.trim_prefix("/root").trim_prefix("/").split("/", false):
		if part.begins_with("#"):
			var index := int(part.substr(1))
			if index < 0 or index >= node.get_child_count():
				return null
			node = node.get_child(index)
		elif part.begins_with("[") and part.ends_with("]") and "=" in part:
			# "[prop=valor]": primeiro filho cuja propriedade tem esse valor
			var kv := part.substr(1, part.length() - 2).split("=", true, 1)
			var found: Node = null
			for child in node.get_children():
				if str(child.get(kv[0])) == kv[1] and not child.is_queued_for_deletion():
					found = child
					break
			node = found
		else:
			node = node.get_node_or_null(NodePath(part))
		if node == null:
			return null
	return node


func _wait_node(path: String, timeout: float) -> void:
	var limit := Time.get_ticks_msec() + int(timeout * 1000.0)
	while _find(path) == null:
		if Time.get_ticks_msec() > limit:
			push_error("[InputReplay] Tempo esgotado esperando o nó: %s" % path)
			return
		await get_tree().process_frame


# --- Estado --------------------------------------------------------------

func _set_prop(args: Array) -> void:
	var node := _find(str(args[0]))
	if node == null or not (str(args[1]) in node):
		push_error("[InputReplay] set: alvo ou propriedade inexistente: %s" % [args])
		return
	var value: Variant = args[2]
	# JSON só tem float: mantém int quando a propriedade é int
	if typeof(node.get(str(args[1]))) == TYPE_INT and typeof(value) == TYPE_FLOAT:
		value = int(value)
	node.set(str(args[1]), value)


func _call(args: Array) -> void:
	var node := _find(str(args[0]))
	var method := str(args[1])
	if node == null or not node.has_method(method):
		push_error("[InputReplay] call: alvo ou método inexistente: %s" % [args])
		return
	var params: Array = args[2] if args.size() > 2 else []
	print("[Probe] %s.%s(%s) = %s" % [args[0], method, ", ".join(params.map(str)),
		node.callv(method, params)])


func _probe(path: String, props: Array) -> void:
	var node := _find(path)
	if node == null:
		print("[Probe] %s: nó não existe" % path)
		return
	var parts := PackedStringArray()
	for p in props:
		parts.append("%s=%s" % [p, node.get(str(p))])
	print("[Probe] %s: %s" % [path, ", ".join(parts)])


func _delete(path: String) -> void:
	# Só apaga dentro de user://, para um roteiro nunca apagar arquivo do projeto
	if not path.begins_with("user://"):
		push_error("[InputReplay] delete só aceita caminhos user://: %s" % path)
		return
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _teleport(t: Array) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player is Node2D and t.size() >= 2:
		(player as Node2D).global_position = Vector2(t[0], t[1])
	elif player is Node3D and t.size() >= 3:
		(player as Node3D).global_position = Vector3(t[0], t[1], t[2])
	else:
		push_warning("[InputReplay] teleport: nenhum player no grupo \"player\"")


# --- Utilidades ----------------------------------------------------------

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [SHOTS_DIR, shot_name]
	img.save_png(path)
	print("[InputReplay] Captura salva: %s" % ProjectSettings.globalize_path(path))
	var player := get_tree().get_first_node_in_group("player")
	if player is Node2D or player is Node3D:
		print("[InputReplay] %s: player em %s" % [shot_name, player.global_position])
