# test_report.gd
# Autoload de debug (TestReport): grava o que acontece no jogo e gera UM arquivo .zip
# com relatorio.md (erros com rastreio, avisos, desempenho, linha do tempo) e as capturas.
#
# Quando gera:
#   1. Ao fechar o jogo, se o teste foi pedido pelo botão "Rodar teste" do editor
#      (addon test_runner, que cria res://debug/test_report.request).
#   2. A qualquer momento jogando, com a tecla F10.
#
# Onde salva: res://debug/relatorios/ quando roda pelo editor (dentro do projeto);
# user://relatorios/ em builds exportadas. Só age em build de debug.
#
# Instalação: copie para res://Scripts/debug/ e registre o autoload
# "TestReport". Funciona junto com input_replay.gd (as capturas dele entram no relatório).
extends Node

const REQUEST_PATH := "res://debug/test_report.request"
const SHOTS_DIR := "user://replay_shots"
const HOTKEY := KEY_F10
const SAMPLE_INTERVAL := 0.5
const MAX_LOG_LINES := 4000
const MAX_SAMPLES := 2400
const MAX_TABLE_ROWS := 120


class Recorder extends Logger:
	var mutex := Mutex.new()
	var lines: Array[String] = []
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var start_ms: int = Time.get_ticks_msec()

	func stamp() -> String:
		return "%7.2fs" % ((Time.get_ticks_msec() - start_ms) / 1000.0)

	func _log_message(message: String, error: bool) -> void:
		mutex.lock()
		_push("%s %s%s" % [stamp(), "[stderr] " if error else "", message.strip_edges(false, true)])
		mutex.unlock()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array) -> void:
		var kinds := ["ERRO", "AVISO", "ERRO DE SCRIPT", "ERRO DE SHADER"]
		var kind: String = kinds[error_type] if error_type < kinds.size() else "ERRO"
		var text := "%s %s: %s\n    em %s (%s:%d)" % [stamp(), kind,
				rationale if not rationale.is_empty() else code, function, file, line]
		for bt in script_backtraces:
			if bt is ScriptBacktrace and not bt.is_empty():
				text += "\n" + bt.format(4, 4)
		mutex.lock()
		_push(text)
		if error_type == ERROR_TYPE_WARNING:
			warnings.append(text)
		else:
			errors.append(text)
		mutex.unlock()

	func _push(text: String) -> void:
		lines.append(text)
		if lines.size() > MAX_LOG_LINES:
			lines.pop_front()


var _recorder: Recorder
var _samples: Array[Dictionary] = []
var _start_unix: float = 0.0
var _requested: bool = false
var _roteiro: String = ""
var _saved_on_exit: bool = false
var _scenes: PackedStringArray = []


func _ready() -> void:
	if not OS.is_debug_build():
		set_process(false)
		set_process_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_unix = Time.get_unix_time_from_system()
	_recorder = Recorder.new()
	OS.add_logger(_recorder)
	if FileAccess.file_exists(REQUEST_PATH):
		_requested = true
		_roteiro = FileAccess.get_file_as_string(REQUEST_PATH).strip_edges()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(REQUEST_PATH))
		print("[TestReport] Teste pedido pelo editor: %s" % _roteiro)
	var timer := Timer.new()
	timer.wait_time = SAMPLE_INTERVAL
	timer.autostart = true
	timer.timeout.connect(_sample)
	add_child(timer)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == HOTKEY:
		get_viewport().set_input_as_handled()
		_save_with_shot()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _requested and not _saved_on_exit:
		_saved_on_exit = true
		save_report("janela do jogo fechada")


func _exit_tree() -> void:
	if _recorder == null:
		return
	if _requested and not _saved_on_exit:
		_saved_on_exit = true
		save_report("fim do roteiro (botão Rodar teste)")
	OS.remove_logger(_recorder)


func _sample() -> void:
	# Registra cada troca de cena (jogos com várias telas)
	var scene := get_tree().current_scene
	if scene and (_scenes.is_empty() or _scenes[-1] != scene.scene_file_path):
		_scenes.append(scene.scene_file_path)
		print("[TestReport] Cena: %s" % scene.scene_file_path)
	var player := get_tree().get_first_node_in_group("player")
	var player_pos := "-"
	if player is Node3D:
		player_pos = "%.1f, %.1f, %.1f" % [player.global_position.x, player.global_position.y, player.global_position.z]
	elif player is Node2D:
		player_pos = "%.1f, %.1f" % [player.global_position.x, player.global_position.y]
	_samples.append({
		"t": (Time.get_ticks_msec() - _recorder.start_ms) / 1000.0,
		"fps": Performance.get_monitor(Performance.TIME_FPS),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"memory_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"player": player_pos,
	})
	if _samples.size() > MAX_SAMPLES:
		_samples.pop_front()


func _save_with_shot() -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(SHOTS_DIR)
	var shot := "%s/f10_%s.png" % [SHOTS_DIR, _file_stamp()]
	get_viewport().get_texture().get_image().save_png(shot)
	save_report("tecla F10")


## Salva o relatório e devolve o caminho absoluto do .zip.
func save_report(reason: String) -> String:
	var base := "res://debug/relatorios" if OS.has_feature("editor") else "user://relatorios"
	var dir := ProjectSettings.globalize_path(base)
	DirAccess.make_dir_recursive_absolute(dir)
	var zip_path := "%s/teste_%s.zip" % [dir, _file_stamp()]
	var zip := ZIPPacker.new()
	if zip.open(zip_path) != OK:
		push_error("[TestReport] Não consegui criar %s" % zip_path)
		return ""
	var shots := _shots_of_this_session()
	zip.start_file("relatorio.md")
	zip.write_file(_build_markdown(reason, shots).to_utf8_buffer())
	zip.close_file()
	for path in shots:
		zip.start_file("capturas/" + path.get_file())
		zip.write_file(FileAccess.get_file_as_bytes(path))
		zip.close_file()
	zip.close()
	print("[TestReport] Relatório salvo: %s" % zip_path)
	return zip_path


func _shots_of_this_session() -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(SHOTS_DIR)
	if dir == null:
		return result
	for file in dir.get_files():
		var path := "%s/%s" % [SHOTS_DIR, file]
		if file.ends_with(".png") and FileAccess.get_modified_time(path) >= int(_start_unix) - 1:
			result.append(path)
	result.sort()
	return result


func _build_markdown(reason: String, shots: Array[String]) -> String:
	_recorder.mutex.lock()
	var lines := _recorder.lines.duplicate()
	var errors := _recorder.errors.duplicate()
	var warnings := _recorder.warnings.duplicate()
	_recorder.mutex.unlock()

	var md := PackedStringArray()
	var version: Dictionary = Engine.get_version_info()
	md.append("# Relatório de teste — %s" % ProjectSettings.get_setting("application/config/name", ""))
	md.append("")
	md.append("- **Data:** %s" % Time.get_datetime_string_from_system(false, true))
	md.append("- **Motivo:** %s" % reason)
	if not _roteiro.is_empty():
		md.append("- **Roteiro:** %s" % _roteiro)
	md.append("- **Duração:** %.1f s" % ((Time.get_ticks_msec() - _recorder.start_ms) / 1000.0))
	md.append("- **Godot:** %s" % version.get("string", ""))
	md.append("- **Git:** %s" % _git_info())
	md.append("- **Cenas:** %s" % (" → ".join(_scenes) if not _scenes.is_empty() else "-"))
	md.append("- **Janela:** %s" % str(get_viewport().get_visible_rect().size))
	md.append("")
	md.append("## Resumo")
	md.append("")
	md.append("- **Erros:** %d" % errors.size())
	md.append("- **Avisos:** %d" % warnings.size())
	md.append_array(_perf_summary())
	md.append("")
	md.append("## Erros (%d)" % errors.size())
	md.append("")
	md.append(_code_block(errors) if errors.size() > 0 else "Nenhum.")
	md.append("")
	md.append("## Avisos (%d)" % warnings.size())
	md.append("")
	md.append(_code_block(warnings) if warnings.size() > 0 else "Nenhum.")
	md.append("")
	md.append("## Desempenho (amostra a cada %.1f s)" % SAMPLE_INTERVAL)
	md.append("")
	md.append("| t (s) | FPS | processo (ms) | física (ms) | draw calls | nós | órfãos | memória (MB) | player |")
	md.append("|---|---|---|---|---|---|---|---|---|")
	var step := maxi(1, ceili(_samples.size() / float(MAX_TABLE_ROWS)))
	for i in range(0, _samples.size(), step):
		var s: Dictionary = _samples[i]
		md.append("| %.1f | %d | %.2f | %.2f | %d | %d | %d | %.1f | %s |" % [s.t, s.fps, s.process_ms,
				s.physics_ms, s.draw_calls, s.nodes, s.orphans, s.memory_mb, s.player])
	md.append("")
	md.append("## Capturas (%d)" % shots.size())
	md.append("")
	for path in shots:
		md.append("- capturas/%s" % path.get_file())
	md.append("")
	md.append("## Linha do tempo")
	md.append("")
	md.append(_code_block(lines))
	return "\n".join(md) + "\n"


func _perf_summary() -> PackedStringArray:
	var out := PackedStringArray()
	if _samples.is_empty():
		return out
	var fps_min := INF
	var fps_sum := 0.0
	var proc_max := 0.0
	var phys_max := 0.0
	var draws_max := 0.0
	var nodes_max := 0.0
	var mem_max := 0.0
	# Ignora a primeira amostra (carregamento)
	var data := _samples.slice(1) if _samples.size() > 1 else _samples
	for s in data:
		fps_min = minf(fps_min, s.fps)
		fps_sum += s.fps
		proc_max = maxf(proc_max, s.process_ms)
		phys_max = maxf(phys_max, s.physics_ms)
		draws_max = maxf(draws_max, s.draw_calls)
		nodes_max = maxf(nodes_max, s.nodes)
		mem_max = maxf(mem_max, s.memory_mb)
	out.append("- **FPS:** mínimo %d, média %d" % [fps_min, fps_sum / data.size()])
	out.append("- **Pico de tempo:** processo %.2f ms, física %.2f ms" % [proc_max, phys_max])
	out.append("- **Picos:** %d draw calls, %d nós, %.1f MB de memória" % [draws_max, nodes_max, mem_max])
	return out


func _code_block(items: Array) -> String:
	return "```\n%s\n```" % "\n".join(PackedStringArray(items))


func _git_info() -> String:
	var root := ProjectSettings.globalize_path("res://")
	var out: Array = []
	if OS.execute("git", ["-C", root, "rev-parse", "--abbrev-ref", "HEAD"], out) != 0 or out.is_empty():
		return "-"
	var branch := str(out[0]).strip_edges()
	out.clear()
	OS.execute("git", ["-C", root, "log", "-1", "--format=%h %s"], out)
	var commit := str(out[0]).strip_edges() if not out.is_empty() else ""
	out.clear()
	OS.execute("git", ["-C", root, "status", "--porcelain"], out)
	var dirty := " (com mudanças não commitadas)" if not out.is_empty() and not str(out[0]).strip_edges().is_empty() else ""
	return "%s @ %s%s" % [branch, commit, dirty]


func _file_stamp() -> String:
	return Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
