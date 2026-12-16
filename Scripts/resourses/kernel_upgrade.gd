# kernel_upgrade.gd: um upgrade do kernel (prestígio profundo), comprado com /kernel/patches.
# O efeito é lido por id em quem cuida da regra (GameState, barra principal, processos, Boss).
@tool
class_name KernelUpgrade
extends Resource

## autoclick, stable_processes, generous_boss, head_start, lazy_exponent
@export var id := "upgrade"
@export var title := "Upgrade"
@export_multiline var description := ""
@export var cost := 1
@export var cost_growth := 2.0
@export var max_level := 5


func cost_at(level: int) -> int:
	return int(round(cost * pow(cost_growth, level)))
