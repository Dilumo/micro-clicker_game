extends Resource

class_name ResetUpgradeData

@export var name: String
@export var description : String 
@export var cost: int
@export var icon: Texture2D
@export var prerequisites: Array[ResetUpgradeData] = []

# Lista de efeito
@export var effects: Array[Dictionary] = []

# Atualiza a descrição com base nos efeitos
func create_effect_description() -> String:
	var descriptions = []
	for effect in effects:
		var effects = Engine.get_main_loop().root.get_node_or_null("EffectSystem")
		var effect_name = effects.get_readable_effect_name(effect["type"]) if effects else str(effect["type"])
		var effect_value = effect["value"]
		descriptions.append("%s: +%s" % [tr(effect_name), effect_value])
	return "%s\n%s\n---\n%s" % [tr(name), tr(description), "\n".join(descriptions)]
