# boss_demand_list.gd: todas as exigências que o Boss pode fazer.
@tool
class_name BossDemandList
extends Resource

@export var demands: Array[BossDemand] = []


func find(demand_id: String) -> BossDemand:
	for d in demands:
		if d and d.id == demand_id:
			return d
	return null
