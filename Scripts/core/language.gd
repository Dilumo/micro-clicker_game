# language.gd (autoload Language): idioma do jogo.
# Na primeira vez segue o idioma do sistema/navegador (pt -> pt_BR, o resto -> en); a escolha
# manual fica em user://settings.cfg, fora do save (formatar ou resetar não muda o idioma).
# Sem este autoload o jogo continua: o Godot usa o idioma do sistema com as traduções do projeto.
extends Node

const SETTINGS_PATH := "user://settings.cfg"
const LANGUAGES := {"en": "English", "pt_BR": "Português (Brasil)"}

var current := "en"
## Falso nos testes: troca o idioma sem gravar a escolha do jogador
var persist := true


func _ready() -> void:
	var cfg := ConfigFile.new()
	var saved := ""
	if cfg.load(SETTINGS_PATH) == OK:
		saved = str(cfg.get_value("game", "language", ""))
	current = saved if LANGUAGES.has(saved) else _from_system()
	TranslationServer.set_locale(current)


func _from_system() -> String:
	return "pt_BR" if OS.get_locale_language() == "pt" else "en"


func set_language(code: String) -> void:
	if not LANGUAGES.has(code) or code == current:
		return
	current = code
	TranslationServer.set_locale(code)
	if persist:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS_PATH)
		cfg.set_value("game", "language", code)
		cfg.save(SETTINGS_PATH)
	if "language_changed" in EventBus:
		EventBus.language_changed.emit(code)
