# GameManagement.gd (autoload GameManagement): troca de cena e avisa pelo EventBus.
extends Node


func go_to_scene(scene_path: String) -> void:
	if not ResourceLoader.exists(scene_path):
		push_error("[GameManagement] Cena não existe: %s" % scene_path)
		return
	get_tree().change_scene_to_file(scene_path)
	EventBus.scene_changed.emit(scene_path)
