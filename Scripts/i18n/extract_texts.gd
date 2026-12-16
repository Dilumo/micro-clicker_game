# extract_texts.gd: atualiza as traduções pela linha de comando.
#   godot --headless --path . -s res://Scripts/i18n/extract_texts.gd
# A lógica fica em text_extractor.gd (a mesma do dock "Universe 98", aba Traduções).
extends SceneTree


func _init() -> void:
	var result: Dictionary = preload("res://Scripts/i18n/text_extractor.gd").new().run()
	print("[i18n] %d textos" % result.total)
	for lang in result.missing:
		print("[i18n] %s.po: %d sem tradução" % [lang, result.missing[lang]])
	quit()
