# control_panel.gd: programa "Control Panel". Volume geral, música, falhas de corrupção e
# ruído de tela. Aplica ao abrir o gameplay (mesmo fechado) e guarda a própria seção no save.
# Só mexe nos outros módulos por grupo e método público, e segue se eles não existirem.
# Tirar a janela tira o painel; tudo fica no padrão.
extends VBoxContainer

const SAVE_KEY := "control_panel"

var settings := {"volume": 1.0, "music": true, "corruption": true, "noise": true}

var _volume: HSlider
var _checks: Dictionary = {}


func _ready() -> void:
	add_to_group("saveable")
	add_theme_constant_override("separation", 8)
	var save := get_node_or_null("/root/SaveSystem")
	if save and save.has_method("peek_section"):
		load_save_data(save.peek_section(SAVE_KEY))
	var col := ProgramUI.scroll_column(self)
	col.add_child(ProgramUI.label(I18n.key("Master volume")))
	_volume = HSlider.new()
	_volume.name = "Volume"
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.custom_minimum_size = Vector2(0, 32)
	_volume.value = settings.volume
	_volume.value_changed.connect(func(v: float) -> void:
		settings.volume = v
		_apply())
	col.add_child(_volume)
	_check(col, "music", I18n.key("Music of the spheres"))
	_check(col, "corruption", I18n.key("Reality glitches (window corruption)"))
	_check(col, "noise", I18n.key("Screen noise (desktop only)"))
	var boss := CheckBox.new()
	boss.name = "check_mute_boss"
	boss.text = I18n.key("Mute THE BOSS (requires administrator)")
	boss.disabled = true
	boss.focus_mode = Control.FOCUS_NONE
	col.add_child(boss)
	_add_language(col)
	col.add_child(ProgramUI.label(I18n.key("Some settings cannot be changed. They were never settings."), "SmallLabel"))
	_apply.call_deferred()  # Depois que os outros módulos da cena estiverem prontos


## Idioma: só aparece com o autoload Language (fica fora do save, em user://settings.cfg)
func _add_language(col: Control) -> void:
	var lang := get_node_or_null("/root/Language")
	if lang == null:
		return
	col.add_child(ProgramUI.label(I18n.key("Language")))
	var row := HBoxContainer.new()
	row.name = "LanguageRow"
	var group := ButtonGroup.new()
	for code in lang.LANGUAGES:
		var b := Button.new()
		b.name = "lang_" + code
		b.text = lang.LANGUAGES[code]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # O nome do idioma fica no próprio idioma
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = code == lang.current
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(lang.set_language.bind(code))
		row.add_child(b)
	col.add_child(row)


func _check(col: Control, key: String, text: String) -> void:
	var c := CheckBox.new()
	c.name = "check_" + key
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.custom_minimum_size = Vector2(0, 32)
	c.button_pressed = settings[key]
	c.toggled.connect(func(on: bool) -> void:
		settings[key] = on
		_apply())
	col.add_child(c)
	_checks[key] = c


## Aplica as configurações nos módulos que existirem (público para testes).
func _apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(settings.volume, 0.0001)))
	AudioServer.set_bus_mute(0, settings.volume <= 0.0)
	for m in get_tree().get_nodes_in_group("music"):
		if m.has_method("play"):
			m.stream_paused = not settings.music
	var fx := get_tree().get_first_node_in_group("corruption_fx")
	if fx and "enabled" in fx:
		fx.enabled = settings.corruption
	for n in get_tree().get_nodes_in_group("screen_noise"):
		if n is CanvasItem and not (n.has_method("is_mobile") and n.is_mobile()):
			n.visible = settings.noise


func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	if key == "volume" and _volume:
		_volume.set_value_no_signal(value)
	elif _checks.has(key):
		_checks[key].set_pressed_no_signal(value)
	_apply()


func get_save_data() -> Dictionary:
	return settings.duplicate()


func load_save_data(saved: Dictionary) -> void:
	for k in saved:
		if settings.has(k):
			settings[k] = saved[k]
	settings.volume = float(settings.volume)
