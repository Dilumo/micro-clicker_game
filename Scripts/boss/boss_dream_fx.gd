# boss_dream_fx.gd: o Boss como uma aparição num monitor, algo digital e espectral, de sonho.
# - Fantasmas RGB: duas cópias do olho (rosa e ciano) atrás dele, que seguem com atraso e se
#   afastam e voltam devagar; só a borda aparece, como aberração cromática.
# - Halo de fósforo atrás do olho, respirando.
# - Faixa de varredura descendo pela tela, como a atualização de um CRT.
# - Cintilação lenta do olho.
# Fica na cena do Boss; só lê o olho (base_boss) e desenha por cima. Halo, faixa e cintilação
# são Tweens; os fantasmas só copiam posições já calculadas (sem física nem alocação).
# Tirar este nó deixa o olho como antes.
extends Node

@export var eye: TextureRect          # base_boss
@export var screen: Control           # a tela verde onde o olho fica
@export var ghost_alpha := 0.75
@export var ghost_drift := 0.045       # fração do olho
@export var ghost_lag := 3.5          # quanto menor, mais atrasado

const GHOST_COLORS := [Color(1.0, 0.25, 0.65), Color(0.2, 1.0, 0.95)]
const PHOSPHOR := Color("73d0a6")

var _ghosts: Array[Control] = []
var _ghost_iris: Array[TextureRect] = []
var _ghost_lids: Array[Control] = []
var _halo: TextureRect
var _band: TextureRect
var _t := 0.0
var _last_lids := Vector2(-1, -1)


func _ready() -> void:
	if eye == null or screen == null:
		set_process(false)
		return
	_build_halo()
	for i in GHOST_COLORS.size():
		_build_ghost(GHOST_COLORS[i])
	_build_band()
	var flicker := eye.create_tween().set_loops()
	flicker.tween_property(eye, "self_modulate:a", 0.82, 2.3).set_trans(Tween.TRANS_SINE)
	flicker.tween_property(eye, "self_modulate:a", 1.0, 1.7).set_trans(Tween.TRANS_SINE)
	screen.resized.connect(_fit_band)
	_fit_band.call_deferred()


func _add_material() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


func _build_ghost(color: Color) -> void:
	var g := Control.new()
	g.name = "Ghost"
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Atrás do olho: só a borda deslocada aparece (aberração cromática), sem lavar as cores
	g.modulate = Color(color, ghost_alpha)
	var base := TextureRect.new()
	base.texture = eye.texture
	base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.use_parent_material = true
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_child(base)
	var iris_src: TextureRect = eye.get("iris")
	var ir := TextureRect.new()
	ir.texture = iris_src.texture if iris_src else null
	ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ir.use_parent_material = true
	ir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_child(ir)
	var lids := Control.new()
	lids.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lids.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lids.use_parent_material = true
	if eye.has_method("draw_lids_on"):
		lids.draw.connect(func() -> void: eye.draw_lids_on(lids))
	g.add_child(lids)
	screen.add_child(g)
	screen.move_child(g, eye.get_index())
	g.position = eye.position
	_ghosts.append(g)
	_ghost_iris.append(ir)
	_ghost_lids.append(lids)


func _build_halo() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(PHOSPHOR, 0.35))
	grad.set_color(1, Color(PHOSPHOR, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	_halo = TextureRect.new()
	_halo.name = "Halo"
	_halo.texture = tex
	_halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halo.material = _add_material()
	screen.add_child(_halo)
	screen.move_child(_halo, eye.get_index())
	var breathe := _halo.create_tween().set_loops()
	breathe.tween_property(_halo, "modulate:a", 0.45, 2.8).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(_halo, "modulate:a", 1.0, 2.8).set_trans(Tween.TRANS_SINE)


func _build_band() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(PHOSPHOR, 0.0), Color(PHOSPHOR, 0.10), Color(PHOSPHOR, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 4
	tex.height = 64
	_band = TextureRect.new()
	_band.name = "ScanBand"
	_band.texture = tex
	_band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_band.stretch_mode = TextureRect.STRETCH_SCALE
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.material = _add_material()
	screen.add_child(_band)


func _fit_band() -> void:
	var h := screen.size.y * 0.35
	_band.size = Vector2(screen.size.x, h)
	_band.position = Vector2(0, -h)
	var t := _band.create_tween().set_loops()
	t.tween_property(_band, "position:y", screen.size.y, 5.5).from(-h)
	t.tween_interval(1.5)
	var halo_side := eye.size.x * 1.7
	_halo.size = Vector2(halo_side, halo_side)


func _process(delta: float) -> void:
	_t += delta
	var c := eye.position + eye.size / 2.0
	_halo.position = c - _halo.size / 2.0
	var iris_src: TextureRect = eye.get("iris")
	var drift := eye.size.x * ghost_drift
	for i in _ghosts.size():
		var g := _ghosts[i]
		var phase := _t * (0.45 + 0.2 * i) + PI * i
		var target := eye.position + Vector2(cos(phase), sin(phase * 1.3) * 0.5) * drift * (1.0 if i == 0 else -1.0)
		g.position = g.position.lerp(target, minf(delta * ghost_lag, 1.0))
		if g.size != eye.size:
			g.size = eye.size
		if iris_src:
			_ghost_iris[i].position = iris_src.position
			_ghost_iris[i].size = iris_src.size
	# Pálpebras dos fantasmas: só redesenha quando as do olho mexem
	var lids := Vector2(float(eye.get("lid_top")), float(eye.get("lid_bottom")))
	if lids != _last_lids:
		_last_lids = lids
		for l in _ghost_lids:
			l.queue_redraw()
