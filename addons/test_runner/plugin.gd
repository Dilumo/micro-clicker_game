# Test Runner: botão "Rodar teste" na barra superior do editor.
# 1. Escolha o roteiro na lista (arquivos res://tests/roteiros/*.json, formato do input_replay.gd).
# 2. Clique em "Rodar teste": o jogo abre, executa o roteiro e fecha sozinho.
# 3. O relatório .zip (relatorio.md + capturas) fica em res://debug/relatorios e a pasta abre.
# O botão "Relatórios" abre a pasta a qualquer momento.
#
# Requisitos: autoloads InputReplay (input_replay.gd) e TestReport (test_report.gd).
# O roteiro precisa terminar com { "quit": true } para o relatório ser salvo.
@tool
extends EditorPlugin

const ROTEIROS_DIR := "res://tests/roteiros"
const REPLAY_PATH := "res://debug/input_replay.json"
const REQUEST_PATH := "res://debug/test_report.request"
const REPORTS_DIR := "res://debug/relatorios"
const START_TIMEOUT_S := 20.0

var _box: HBoxContainer
var _options: OptionButton
var _run_button: Button
var _timer: Timer
var _started_unix: float = 0.0
var _seen_playing: bool = false


func _enter_tree() -> void:
	_box = HBoxContainer.new()
	_options = OptionButton.new()
	_options.tooltip_text = "Roteiro de teste (%s)" % ROTEIROS_DIR
	_options.fit_to_longest_item = true
	_options.get_popup().about_to_popup.connect(_refresh_list)
	_run_button = Button.new()
	_run_button.text = "Rodar teste"
	_run_button.tooltip_text = "Roda o roteiro escolhido e gera um relatório .zip em %s" % REPORTS_DIR
	_run_button.pressed.connect(_run_test)
	var open_button := Button.new()
	open_button.text = "Relatórios"
	open_button.tooltip_text = "Abre a pasta dos relatórios"
	open_button.pressed.connect(_open_reports)
	_box.add_child(_options)
	_box.add_child(_run_button)
	_box.add_child(open_button)
	add_control_to_container(CONTAINER_TOOLBAR, _box)
	_timer = Timer.new()
	_timer.wait_time = 0.5
	_timer.timeout.connect(_poll)
	add_child(_timer)
	_refresh_list()


func _exit_tree() -> void:
	if _box:
		remove_control_from_container(CONTAINER_TOOLBAR, _box)
		_box.queue_free()
	if _timer:
		_timer.queue_free()


func _refresh_list() -> void:
	var selected := _options.get_item_text(_options.selected) if _options.selected >= 0 else ""
	_options.clear()
	var dir := DirAccess.open(ROTEIROS_DIR)
	if dir == null:
		_options.add_item("(sem roteiros)")
		_options.disabled = true
		return
	var files := Array(dir.get_files()).filter(func(f): return f.ends_with(".json"))
	files.sort()
	for file in files:
		_options.add_item(file.get_basename())
		if file.get_basename() == selected:
			_options.select(_options.item_count - 1)
	_options.disabled = files.is_empty()
	if files.is_empty():
		_options.add_item("(sem roteiros)")


func _run_test() -> void:
	_refresh_list()
	if _options.disabled:
		push_warning("[Test Runner] Nenhum roteiro em %s" % ROTEIROS_DIR)
		return
	var roteiro := _options.get_item_text(_options.selected)
	var source := "%s/%s.json" % [ROTEIROS_DIR, roteiro]
	var content := FileAccess.get_file_as_string(source)
	if JSON.parse_string(content) == null:
		push_error("[Test Runner] Roteiro com JSON inválido: %s" % source)
		return
	if EditorInterface.is_playing_scene():
		EditorInterface.stop_playing_scene()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://debug"))
	_write(REPLAY_PATH, content)
	_write(REQUEST_PATH, roteiro)
	_started_unix = Time.get_unix_time_from_system()
	_seen_playing = false
	print("[Test Runner] Rodando o roteiro '%s'..." % roteiro)
	EditorInterface.play_main_scene()
	_timer.start()


func _poll() -> void:
	if EditorInterface.is_playing_scene():
		_seen_playing = true
		return
	if not _seen_playing and Time.get_unix_time_from_system() - _started_unix < START_TIMEOUT_S:
		return
	_timer.stop()
	var report := _newest_report()
	if report.is_empty():
		push_warning("[Test Runner] O jogo fechou sem gerar relatório. O roteiro termina com {\"quit\": true}? O jogo foi parado pelo botão de parar antes do fim?")
		return
	print("[Test Runner] Relatório: %s" % report)
	OS.shell_show_in_file_manager(report)


func _newest_report() -> String:
	var dir_path := ProjectSettings.globalize_path(REPORTS_DIR)
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return ""
	var newest := ""
	var newest_time := int(_started_unix) - 1
	for file in dir.get_files():
		if not file.ends_with(".zip"):
			continue
		var path := "%s/%s" % [dir_path, file]
		var modified := FileAccess.get_modified_time(path)
		if modified >= newest_time:
			newest_time = modified
			newest = path
	return newest


func _open_reports() -> void:
	var dir_path := ProjectSettings.globalize_path(REPORTS_DIR)
	DirAccess.make_dir_recursive_absolute(dir_path)
	OS.shell_open(dir_path)


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(content)
		file.close()
