# window_builder.gd: monta uma Win98Window (com o módulo dentro) numa cena da área de trabalho.
# Separado do dock para dar para usar e testar sem a interface do editor.
@tool
extends RefCounted

const WINDOW_SCRIPT := "res://Scripts/ui/win98_window.gd"
const DESKTOP_SCRIPT := "res://Scripts/ui/desktop.gd"
const DEFAULT_SIZE := Vector2(420, 300)


## Onde as janelas entram: o windows_root do Desktop da cena (ou nulo se não houver Desktop).
static func find_windows_root(scene_root: Node) -> Node:
	var desktop := _find_by_script(scene_root, DESKTOP_SCRIPT)
	if desktop == null:
		return null
	var root: Node = desktop.get("windows_root")
	if root == null:
		root = desktop.get_node_or_null("Windows")
	return root


static func _find_by_script(node: Node, path: String) -> Node:
	var script: Script = node.get_script()
	if script and script.resource_path == path:
		return node
	for child in node.get_children():
		var found := _find_by_script(child, path)
		if found:
			return found
	return null


## Nome de nó válido e único entre os irmãos ("Win" + título sem espaços).
static func make_node_name(parent: Node, title: String) -> String:
	var base := "Win"
	for word in title.split(" ", false):
		var clean := ""
		for ch in word:
			if ch.is_valid_identifier() or ch.is_valid_int():
				clean += ch
		base += clean.capitalize().replace(" ", "")
	if base == "Win":
		base = "WinNew"
	var name := base
	var n := 2
	while parent and parent.has_node(NodePath(name)):
		name = "%s%d" % [base, n]
		n += 1
	return name


## Retângulo inicial em cascata, para a janela nova não cobrir exatamente outra.
static func cascade_rect(parent: Node, size: Vector2) -> Rect2:
	var count := 0
	for child in parent.get_children():
		if child.get_script() and child.get_script().resource_path == WINDOW_SCRIPT:
			count += 1
	var step := 28.0 * (count % 8)
	return Rect2(Vector2(60, 40) + Vector2(step, step), size)


## Cria a janela (sem pôr na árvore). opts: title, short_title, icon (Texture2D),
## content (PackedScene ou nulo), compact_dock ("none"/"side"/"peek"), size (Vector2), name.
static func build_window(parent: Node, opts: Dictionary) -> Container:
	var win := Container.new()
	win.set_script(load(WINDOW_SCRIPT))
	var title: String = opts.get("title", "New Window")
	win.name = opts.get("name", "") if not str(opts.get("name", "")).is_empty() else make_node_name(parent, title)
	win.set("title", title)
	win.set("short_title", opts.get("short_title", ""))
	win.set("icon", opts.get("icon"))
	win.set("compact_dock", opts.get("compact_dock", "none"))
	win.set("desktop_rect", cascade_rect(parent, opts.get("size", DEFAULT_SIZE)))
	var content: PackedScene = opts.get("content")
	if content:
		var inst := content.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		if inst is Control:
			inst.layout_mode = 2  # Dentro de container
		win.add_child(inst)
	return win


## Põe a janela na cena e acerta o dono (para ser salva junto). Sem desfazer; o dock usa
## o EditorUndoRedoManager por cima disto.
static func attach(parent: Node, win: Node, scene_root: Node) -> void:
	parent.add_child(win, true)
	set_owners(win, scene_root)


static func set_owners(win: Node, scene_root: Node) -> void:
	win.owner = scene_root
	for child in win.get_children():
		child.owner = scene_root  # Só a raiz da cena instanciada; os filhos dela já têm dono
