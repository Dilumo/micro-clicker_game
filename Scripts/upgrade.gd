# upgrade.gd: um item da loja (janela "Patch Store"). Mostra nome, descrição e o preço no
# próprio botão de comprar; a loja (UpgradeManager) decide se a compra passa.
extends Container

signal upgrade_clicked(upgrade_name: String)

@export var upgrade_name: String
@export var upgrade_cost: int
@export var upgrade_description: String
@export var effect_type: String
@export var effect_value: float

@onready var label_name: Label = $Row/Texts/label_name
@onready var label_description: Label = $Row/Texts/label_description
@onready var button_upgrade: Button = $Row/button_upgrade
@onready var warning: Label = $Row/Texts/warning

var _deny_tween: Tween


func _ready() -> void:
	label_name.text = upgrade_name
	label_description.text = upgrade_description
	button_upgrade.text = "%d" % upgrade_cost
	button_upgrade.pressed.connect(func() -> void: upgrade_clicked.emit(upgrade_name))


## Sem pontos: o item pisca em vermelho e mostra o aviso por 2 s.
func cant_buy_upgrade() -> void:
	if _deny_tween:
		_deny_tween.kill()
	warning.visible = true
	modulate = Color(1, 0.6, 0.6)
	_deny_tween = create_tween()
	_deny_tween.tween_property(self, "modulate", Color.WHITE, 0.4)
	_deny_tween.tween_interval(1.6)
	_deny_tween.tween_callback(func() -> void: warning.visible = false)
