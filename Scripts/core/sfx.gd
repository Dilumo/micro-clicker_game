# sfx.gd: atalho para tocar som de UI sem depender do autoload SfxPlayer.
# Sfx.play(player) usa o SfxPlayer se ele existir; senão toca o próprio player da cena.
class_name Sfx
extends Object


static func play(player: Node) -> void:
	if player == null or not player.is_inside_tree():
		return
	var sfx := player.get_tree().root.get_node_or_null("SfxPlayer")
	if sfx:
		sfx.play_from(player)
	elif player.has_method("play"):
		player.play()
