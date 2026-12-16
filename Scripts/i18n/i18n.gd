# i18n.gd: marcador de textos para tradução.
# Os Controls (Label, Button, títulos) traduzem o próprio texto sozinhos quando ele é uma chave
# do .po, e retraduzem na hora em que o idioma muda. Por isso o texto em inglês vai cru para o
# Control; I18n.key() não traduz nada, só marca o texto para o extrator (extract_texts.gd).
# Use tr() quando o texto é montado com formato ("%s restored.") ou não vai para um Control.
class_name I18n


static func key(text: String) -> String:
	return text
