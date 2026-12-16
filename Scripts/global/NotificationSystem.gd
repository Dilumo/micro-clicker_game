# NotificationSystem.gd (autoload NotificationSystem)
# Histórico do terminal: guarda as últimas mensagens do EventBus.notify, para o LOG
# mostrar tudo mesmo depois de trocar de cena (e mensagens enviadas fora do gameplay).
# Sem este autoload, o jogo segue; só o LOG fica sem histórico.
extends Node

signal notify_message(entry: Dictionary)

const MAX_HISTORY := 60

## Cada entrada: { "time": "12:04:33", "sender": "...", "message": "...", "type": "info" }
var history: Array[Dictionary] = []


func _ready() -> void:
	EventBus.notify.connect(_on_notify)


## Atalho mantido para código antigo: o mesmo que EventBus.notify.emit(...)
func notify(sender: String, message: String, message_type: String) -> void:
	EventBus.notify.emit(sender, message, message_type)


func _on_notify(sender: String, message: String, message_type: String) -> void:
	var entry := {
		"time": Time.get_time_string_from_system(),
		"sender": sender,
		"message": message,
		"type": message_type,
	}
	history.append(entry)
	if history.size() > MAX_HISTORY:
		history.pop_front()
	notify_message.emit(entry)
