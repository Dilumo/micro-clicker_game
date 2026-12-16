# LogSystem.gd: janela LOG do gameplay (terminal do universo).
# Mostra o histórico do NotificationSystem (sobrevive à troca de cena) e as mensagens novas.
# Linha: "[12:04:33] System> mensagem", com cor por tipo. Rola sozinho até a última linha,
# guarda no máximo max_messages linhas na tela e agrupa o som de rajadas.
# O botão do canto minimiza/restaura a área de texto.
# Sem o NotificationSystem, escuta o EventBus direto (sem histórico).
extends Control

@export var max_messages: int = 40
@export var log_container: VBoxContainer
@export var system_song: AudioStreamPlayer2D
@export var message_scene: PackedScene

const COLORS := {
	"system": Color(0.8, 0.8, 0.8),
	"info": Color(0.35, 0.7, 1.0),
	"unlock": Color(0.3, 1.0, 0.3),
	"alert": Color(1.0, 1.0, 0.2),
	"error": Color(1.0, 0.25, 0.25),
	"boss": Color(1.0, 0.2, 0.6),
}

var _pending: Array[Dictionary] = []
var _flush_queued := false
var _scroll: ScrollContainer
var _content: Control


func _ready() -> void:
	_scroll = log_container.get_parent() as ScrollContainer
	_content = _scroll.get_parent() as Control
	var close := get_node_or_null("Panel/nine_background/btnClose") as Button
	if close:
		close.pressed.connect(toggle_minimized)
	var history := get_node_or_null("/root/NotificationSystem")
	if history:
		for entry in history.history:
			_queue(entry, false)
		history.notify_message.connect(_queue.bind(true))
	else:
		EventBus.notify.connect(func(sender: String, message: String, type: String) -> void:
			_queue({"time": Time.get_time_string_from_system(), "sender": sender,
				"message": message, "type": type}, true))


func toggle_minimized() -> void:
	_content.visible = not _content.visible


func _queue(entry: Dictionary, animate: bool) -> void:
	entry = entry.duplicate()  # Não mexe no histórico compartilhado
	entry["animate"] = animate
	_pending.append(entry)
	if not _flush_queued:
		_flush_queued = true
		_flush.call_deferred()


func _flush() -> void:
	_flush_queued = false
	var play_sound := false
	for entry in _pending:
		log_container.add_child(_make_line(entry))
		if entry.animate and entry.type != "boss":
			play_sound = true
	_pending.clear()
	# Remove o excesso na hora (antes, a contagem rodava antes do add_child adiado)
	while log_container.get_child_count() > max_messages:
		var old := log_container.get_child(0)
		log_container.remove_child(old)
		old.queue_free()
	if play_sound:
		Sfx.play(system_song)  # Um som por rajada, não por linha
	if not is_inside_tree():
		return  # Cena saindo (troca de tela): nada para rolar
	await get_tree().process_frame  # Espera o layout calcular a altura nova
	if is_instance_valid(_scroll) and is_inside_tree():
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _make_line(entry: Dictionary) -> Control:
	var line := message_scene.instantiate() as RichTextLabel
	var color: String = COLORS.get(entry.type, Color.WHITE).to_html(false)
	line.bbcode_enabled = true
	line.text = "[color=#777777][%s][/color] [b][color=#%s]%s>[/color][/b] [color=#%s]%s[/color]" % [
		entry.time, color, entry.sender, color, _escape(entry.message)]
	if entry.animate:
		line.modulate.a = 0.0
		line.create_tween().tween_property(line, "modulate:a", 1.0, 0.3)
	return line


func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
