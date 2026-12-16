# LogSystem.gd: terminal do universo ("C:\UNIVERSE>"), estilo MS-DOS.
# Mostra o histórico do NotificationSystem (sobrevive à troca de cena) e as mensagens novas,
# digitadas letra a letra, com o prompt e o cursor piscando no fim.
# Linha: "[12:04:33] SYSTEM> mensagem", com cor por tipo. Rola sozinho até a última linha,
# guarda no máximo max_messages linhas e agrupa o som de rajadas.
# Sem o NotificationSystem, escuta o EventBus direto (sem histórico).
extends Container

@export var max_messages: int = 40
@export var log_container: VBoxContainer
@export var system_song: Node
@export var prompt_cursor: Control
## Mantido por compatibilidade; as linhas agora são criadas em código
@export var message_scene: PackedScene
## Tamanho da letra; 0 = acompanha o tema (2 pontos abaixo do padrão)
@export var font_size := 0
## Segundos por letra ao "digitar" uma linha nova (com teto por linha)
@export var type_speed := 0.012

const MAX_TYPE_TIME := 0.7
const COLORS := {
	"system": Color(0.75, 0.75, 0.75),
	"info": Color(0.35, 0.7, 1.0),
	"unlock": Color(0.3, 1.0, 0.3),
	"alert": Color(1.0, 1.0, 0.2),
	"error": Color(1.0, 0.25, 0.25),
	"boss": Color(1.0, 0.2, 0.6),
}

var _pending: Array[Dictionary] = []
var _flush_queued := false
var _scroll: ScrollContainer
var _prompt: Control
var _blink: Tween


func _ready() -> void:
	_scroll = log_container.get_parent() as ScrollContainer
	_prompt = prompt_cursor.get_parent() as Control if prompt_cursor else null
	if _prompt:
		for label in _prompt.get_children():
			if label is Label:
				label.add_theme_font_override("font", Win98.mono_font())
	_start_blink()
	var history := get_node_or_null("/root/NotificationSystem")
	if history:
		for entry in history.history:
			_queue(entry, false)
		history.notify_message.connect(_queue.bind(true))
	else:
		EventBus.notify.connect(func(sender: String, message: String, type: String) -> void:
			_queue({"time": Time.get_time_string_from_system(), "sender": sender,
				"message": message, "type": type}, true))


## Minimiza a janela onde o terminal está (ou só esconde o texto, se estiver solto).
func toggle_minimized() -> void:
	var w := get_parent()
	if w and w.has_method("minimize"):
		if w.is_minimized:
			w.activate()
		else:
			w.minimize()
	else:
		_scroll.visible = not _scroll.visible


func get_line_count() -> int:
	return log_container.get_child_count() - (1 if _prompt else 0)


# Cursor piscando: um Tween em laço de dois passos (nada por quadro)
func _start_blink() -> void:
	if prompt_cursor == null:
		return
	_blink = create_tween().set_loops()
	_blink.tween_callback(func() -> void: prompt_cursor.modulate.a = 0.0).set_delay(0.5)
	_blink.tween_callback(func() -> void: prompt_cursor.modulate.a = 1.0).set_delay(0.5)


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
		var line := _make_line(entry)
		log_container.add_child(line)
		if entry.animate and is_inside_tree():
			_type_line(line, str(entry.message))
		if _prompt:
			log_container.move_child(_prompt, -1)  # O prompt fica sempre por último
		if entry.animate and entry.type != "boss":
			play_sound = true
	_pending.clear()
	while get_line_count() > max_messages:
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


func _make_line(entry: Dictionary) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("normal_font", Win98.mono_font())
	line.add_theme_font_override("bold_font", Win98.mono_font())
	var fs := font_size if font_size > 0 else get_theme_default_font_size() - 2
	line.add_theme_font_size_override("normal_font_size", fs)
	line.add_theme_font_size_override("bold_font_size", fs)
	var color: String = COLORS.get(entry.type, Color.WHITE).to_html(false)
	line.text = "[color=#5a5a5a][%s][/color] [color=#%s]%s>[/color] [color=#%s]%s[/color]" % [
		entry.time, color, tr(str(entry.sender)).to_upper().replace(" ", "_"), color, _escape(entry.message)]
	# Já vem traduzida e montada: não deixa o RichTextLabel procurar a linha no .po
	line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return line


## Remetentes que aparecem no terminal (marcados para tradução)
static func _senders() -> Array:
	return [I18n.key("System"), I18n.key("The Boss")]


# "Digita" a linha: o Tween nasce do terminal (já na árvore); linha removida no meio só para o Tween
func _type_line(line: RichTextLabel, message: String) -> void:
	line.visible_ratio = 0.0
	var tween := create_tween()
	tween.tween_property(line, "visible_ratio", 1.0, minf((message.length() + 20) * type_speed, MAX_TYPE_TIME))


func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
