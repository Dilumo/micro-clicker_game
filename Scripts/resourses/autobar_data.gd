extends Resource

class_name AutoBarData

@export var key : String # Chave para carregar barra
@export var bar_name : String = "how is there?" # Nome da barra
@export var bar_descripiton : String = "what do you do?" # Descrição da barra
@export var sub_descriptions : Array[String]
@export var illustration : Texture

@export var base_speed: float = 5.0  # Tempo para preencher a barra
@export var points_per_cycle: int = 1  # Pontos ganhos ao completar a barra
@export var upgrade_cost: int = 50  # Custo inicial do upgrade
@export var speed_increase: float = 0.9  # Fator multiplicativo para velocidade
@export var points_increase: int = 5  # Pontos extras por upgrade
@export var max_progress: int = 100  # Valor máximo da barra

@export_group("Decaimento")
## Segundos para a estabilidade ir de 100 a 0 sem cuidado (0 = não decai)
@export var decay_time: float = 0.0
## Estabilidade devolvida por toque em "Repair"
@export var repair_amount: float = 20.0
## Efeito colateral quando o processo para (light, time, gravity, entropy; vazio = nenhum)
@export var halt_effect: String = ""
## Linha do sistema no terminal quando o processo para
@export var halt_message: String = ""
