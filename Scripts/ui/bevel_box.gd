# bevel_box.gd: StyleBox com o relevo do Windows 98 (borda clara em cima/esquerda e escura
# embaixo/direita; ao contrário quando "sunken"). Desenhada em código, sem textura.
@tool
class_name BevelBox
extends StyleBox

@export var face := Color("c0c0c0")
@export var light := Color.WHITE
@export var mid_light := Color("dfdfdf")
@export var shadow := Color("808080")
@export var dark := Color.BLACK
## Afundado (campos de texto, botão apertado)
@export var sunken := false
## Só uma linha de relevo (botões da barra de título, itens pequenos)
@export var thin := false
@export var draw_face := true


static func make(p_face := Color("c0c0c0"), p_sunken := false, margin := 4.0, p_thin := false) -> BevelBox:
	var box := BevelBox.new()
	box.face = p_face
	box.sunken = p_sunken
	box.thin = p_thin
	box.set_content_margin_all(margin)
	return box


func _draw(ci: RID, rect: Rect2) -> void:
	var rs := RenderingServer
	if draw_face:
		rs.canvas_item_add_rect(ci, rect, face)
	if sunken:
		_edge(ci, rect, shadow, light)
		if not thin:
			_edge(ci, rect.grow(-1), dark, mid_light)
	else:
		_edge(ci, rect, mid_light if not thin else light, dark)
		if not thin:
			_edge(ci, rect.grow(-1), light, shadow)


func _edge(ci: RID, r: Rect2, top_left: Color, bottom_right: Color) -> void:
	var rs := RenderingServer
	rs.canvas_item_add_rect(ci, Rect2(r.position.x, r.position.y, r.size.x, 1), top_left)
	rs.canvas_item_add_rect(ci, Rect2(r.position.x, r.position.y, 1, r.size.y), top_left)
	rs.canvas_item_add_rect(ci, Rect2(r.position.x, r.end.y - 1, r.size.x, 1), bottom_right)
	rs.canvas_item_add_rect(ci, Rect2(r.end.x - 1, r.position.y, 1, r.size.y), bottom_right)
