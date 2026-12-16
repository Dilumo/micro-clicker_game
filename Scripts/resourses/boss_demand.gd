# boss_demand.gd: uma exigência do Boss. Fica numa lista (Data/boss/demands.tres).
# No texto, {n} vira target e {t} vira seconds.
@tool
class_name BossDemand
extends Resource

## click_count: clicar target vezes; no_click: não clicar; buy_upgrade: comprar um patch;
## close_error: fechar o erro falso a tempo
@export_enum("click_count", "no_click", "buy_upgrade", "close_error") var type := "click_count"
@export var id := "demand"
@export_multiline var text := "Click {n} times in {t} seconds."
@export var target := 30
@export var seconds := 10.0
## Peso no sorteio (0 = nunca sai sozinha)
@export var weight := 1.0
## Só aparece com pelo menos estes /bars (ex.: para dar para comprar algo)
@export var min_points := 0
@export_group("Recompensa")
@export var reward_multiplier := 2.0
@export var reward_seconds := 15.0
@export_group("Punição")
## Segundos com a barra principal travada se falhar (0 = sem punição)
@export var penalty_lock_seconds := 0.0


func format_text() -> String:
	return tr(text).replace("{n}", str(target)).replace("{t}", str(roundi(seconds)))
