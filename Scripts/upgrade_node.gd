# upgrade_node.gd: um upgrade permanente na árvore da tela de reset.
class_name UpgradeNode
extends Node2D

signal upgrade_purchased

@export var upgrade_data: ResetUpgradeData
@export var name_upgrade: Label
@export var cost_upgrade: Label
@export var tooltip: Control
@export var unlocked_color: Color = Color.GREEN
@export var locked_color: Color = Color.GRAY
@export var unlock_icon: Texture2D

@onready var button_buy := $btn_buy as Button
@onready var lock_icon := $locked_icon as TextureRect
@onready var glow_effect := $glow_effect as TextureRect
@onready var upgrade_icon := $upgrade_icon as TextureRect

var is_purchased: bool = false


func _ready() -> void:
	if upgrade_data == null:
		push_warning("[UpgradeNode] %s sem upgrade_data" % name)
		return
	name_upgrade.text = upgrade_data.name
	cost_upgrade.text = str(upgrade_data.cost)
	upgrade_icon.texture = upgrade_data.icon
	is_purchased = GameState.is_reset_upgrade_owned(upgrade_data.name)
	button_buy.pressed.connect(purchase_upgrade)
	button_buy.mouse_entered.connect(_on_button_hover)
	button_buy.mouse_exited.connect(_on_button_exit)
	if is_purchased:
		update_visual_state()


func can_purchase() -> bool:
	if is_purchased:
		return false
	for prerequisite in upgrade_data.prerequisites:
		var node := find_upgrade_node(prerequisite)
		if node == null or not node.is_purchased:
			return false
	return GameState.reset_points >= upgrade_data.cost


func purchase_upgrade() -> void:
	if not can_purchase() or not GameState.spend_reset_points(upgrade_data.cost):
		_deny()
		return
	is_purchased = true
	GameState.own_reset_upgrade(upgrade_data.name)
	var effects := get_node_or_null("/root/EffectSystem")
	if effects:
		for effect in upgrade_data.effects:
			effects.apply_effect(str(effect["type"]), str(effect["value"]).to_float())
	update_visual_state()
	upgrade_purchased.emit()
	EventBus.reset_upgrade_bought.emit(upgrade_data.name)
	EventBus.notify.emit("System", tr("Permanent patch installed: %s") % tr(upgrade_data.name), "unlock")
	EventBus.save_requested.emit()


func _deny() -> void:
	# Balança o nó: sem pontos ou sem pré-requisito
	var tween := create_tween()
	for angle in [4.0, -4.0, 2.0, 0.0]:
		tween.tween_property(self, "rotation_degrees", angle, 0.04)


func update_visual_state() -> void:
	lock_icon.visible = not is_purchased
	glow_effect.visible = is_purchased
	if unlock_icon:
		button_buy.icon = unlock_icon


func find_upgrade_node(data: ResetUpgradeData) -> UpgradeNode:
	for node in get_tree().get_nodes_in_group("UpgradeNodes"):
		if node is UpgradeNode and node.upgrade_data == data:
			return node
	return null


func _on_button_hover() -> void:
	tooltip.visible = true
	tooltip.set_text(upgrade_data.create_effect_description())
	tooltip.global_position = get_global_mouse_position() + Vector2(10, 10)


func _on_button_exit() -> void:
	tooltip.visible = false
