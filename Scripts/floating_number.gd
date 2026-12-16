# floating_number.gd: "+10" que sobe e some. Um Tween só (antes: um timer por quadro).
extends Control

@export var float_duration: float = 1.0
@export var float_distance: float = 50.0
@export var random_offset_range: float = 50.0
@export var vertical_offset: float = -100.0

@onready var label: Label = $Label


func show_number(value: int, at: Vector2) -> void:
	label.text = "+%d" % value
	global_position = at + Vector2(
		randf_range(-random_offset_range, random_offset_range),
		randf_range(-random_offset_range, random_offset_range) + vertical_offset)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "global_position:y", global_position.y - float_distance, float_duration)
	tween.tween_property(self, "modulate:a", 0.0, float_duration)
	tween.chain().tween_callback(queue_free)
