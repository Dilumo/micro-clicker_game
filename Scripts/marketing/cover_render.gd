# cover_render.gd: gera a capa e o banner da página do itch.io a partir dos assets do jogo
# (janela Win98, olho do Boss com o efeito de sonho, fundo da área de trabalho e um cursor
# do 98 desenhado em vetor). Rode a cena Scenes/marketing/cover_render.tscn; os PNGs vão
# para marketing/itch/ (pasta ignorada pelo Godot, fora da build).
extends Node

@export var game_title := "Click for the Boss"
@export var exe_name := "click_for_the_boss.exe"
@export var tagline := "C:\\UNIVERSE> the universe only exists while you click_"

const OUT_DIR := "res://marketing/itch/"
const BG := preload("res://Assets/Sprites/background_02.png")
const BOSS_SCENE := preload("res://Scenes/the_boss.tscn")
const EYE_ICON := preload("res://Assets/Sprites/the_boss/eye_ball.png")

# Seta do Windows 98 (12 x 19 px), em pixels
const ARROW := [Vector2(0, 0), Vector2(0, 16), Vector2(4, 12), Vector2(7, 18), Vector2(9, 17), Vector2(6, 11), Vector2(11, 11)]


func _ready() -> void:
	await _render(Vector2i(630, 500), 2, "cover", _build_cover)
	await _render(Vector2i(960, 250), 2, "banner", _build_banner)
	get_tree().quit()


func _render(size: Vector2i, scale: int, file: String, build: Callable) -> void:
	var vp := SubViewport.new()
	vp.size = size * scale
	vp.size_2d_override = size
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(vp)
	var root := Control.new()
	root.size = Vector2(size)
	root.theme = Win98.get_theme()
	vp.add_child(root)
	build.call(root, Vector2(size))
	# Deixa o olho encaixar, a pálpebra abrir e os fantasmas do sonho se afastarem
	for i in 90:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + file + "@2x.png")
	img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	img.save_png(dir + file + ".png")
	print("[Capa] ", dir + file + ".png")
	vp.queue_free()


func _background(root: Control) -> void:
	var bg := TextureRect.new()
	bg.texture = BG
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.size = root.size
	root.add_child(bg)


func _boss() -> Control:
	var boss := BOSS_SCENE.instantiate()
	# Sem cérebro nem exigências: o olho fica acordado e quieto para a foto
	for n in ["BossBrain", "BossDemands"]:
		var node := boss.get_node_or_null(n)
		if node:
			boss.remove_child(node)
			node.free()
	return boss


func _window(root: Control, rect: Rect2, title: String) -> Win98Window:
	var w := Win98Window.new()
	w.title = title
	w.icon = EYE_ICON
	w.min_window_size = Vector2(100, 60)
	root.add_child(w)
	w.place(rect)
	w.set_active(true)
	return w


func _terminal_line(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Win98.mono_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Win98.ACCENT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build_cover(root: Control, size: Vector2) -> void:
	_background(root)
	var s := size.x / 630.0
	var w := _window(root, Rect2(Vector2(40, 34) * s, Vector2(550, 380) * s), exe_name)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	w.add_child(body)
	var boss := _boss()
	boss.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(boss)
	var term := PanelContainer.new()
	term.theme_type_variation = "TerminalPanel"
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", int(2 * s))
	term.add_child(lines)
	lines.add_child(_terminal_line(game_title.to_upper(), int(40 * s)))
	lines.add_child(_terminal_line(tagline, int(15 * s)))
	body.add_child(term)
	_taskbar(root, size, s)
	_cursor(root, Vector2(425, 240) * s, 4.2 * s, Vector2(-1, -0.75))
	_aim_eye.call_deferred(boss, Vector2(425, 240) * s)


func _build_banner(root: Control, size: Vector2) -> void:
	_background(root)
	var s := size.y / 250.0
	var w := _window(root, Rect2(Vector2(24, 22) * s, Vector2(size.x - 48 * s, 190 * s)), exe_name)
	var row := HBoxContainer.new()
	w.add_child(row)
	var boss := _boss()
	boss.custom_minimum_size = Vector2(240, 0) * s
	row.add_child(boss)
	var term := PanelContainer.new()
	term.theme_type_variation = "TerminalPanel"
	term.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	term.add_child(col)
	var big := _terminal_line(game_title.to_upper(), int(44 * s))
	col.add_child(big)
	col.add_child(_terminal_line(tagline, int(16 * s)))
	row.add_child(term)
	_cursor(root, Vector2(222, 128) * s, 3.0 * s, Vector2(-1, -0.6))
	_aim_eye.call_deferred(boss, Vector2(222, 128) * s)


func _taskbar(root: Control, size: Vector2, s: float) -> void:
	var bar := PanelContainer.new()
	bar.position = Vector2(0, size.y - 40 * s)
	bar.size = Vector2(size.x, 40 * s)
	root.add_child(bar)
	var row := HBoxContainer.new()
	bar.add_child(row)
	var start := Button.new()
	start.text = "Start"
	start.icon = EYE_ICON
	start.expand_icon = true
	start.theme_type_variation = "TaskButton"
	start.custom_minimum_size = Vector2(84, 30) * s
	row.add_child(start)
	var task := Button.new()
	task.text = game_title
	task.icon = EYE_ICON
	task.expand_icon = true
	task.theme_type_variation = "TaskButton"
	task.button_pressed = true
	task.toggle_mode = true
	task.custom_minimum_size = Vector2(170, 30) * s
	row.add_child(task)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var clock := Label.new()
	clock.theme_type_variation = "TrayLabel"
	clock.text = "/bars: 0   23:59 "
	row.add_child(clock)


## Seta do 98 com rastro fantasma (o mesmo sonho do olho): desenhada em vetor.
func _cursor(root: Control, tip: Vector2, scale: float, back: Vector2) -> void:
	var c := Control.new()
	c.size = root.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		for i in range(3, 0, -1):
			var off := back.normalized() * -1.0 * scale * 9.0 * i
			var col := Color(Win98.ACCENT, 0.12 + 0.06 * (3 - i))
			c.draw_colored_polygon(_arrow(tip + off, scale), col)
		var pts := _arrow(tip, scale)
		c.draw_colored_polygon(pts, Color.WHITE)
		var closed := pts.duplicate()
		closed.append(pts[0])
		c.draw_polyline(closed, Color.BLACK, maxf(1.5, scale * 0.9), false))
	root.add_child(c)


func _arrow(tip: Vector2, scale: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in ARROW:
		pts.append(tip + p * scale)
	return pts


## O olho olha para o cursor
func _aim_eye(boss: Node, target: Vector2) -> void:
	var eye: TextureRect = boss.get_node_or_null("screen/base_boss")
	if eye == null:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	eye.set("iris_follow_mouse", false)
	if eye.has_method("set_mood"):
		eye.set_mood("curious")
	var iris: TextureRect = eye.get("iris")
	var center := eye.global_position + eye.size / 2.0
	var dir := (target - center).normalized()
	eye.set_process(false)
	var rest: Vector2 = eye.get("_iris_rest")
	iris.position = rest + dir * eye.size.x * 0.09
