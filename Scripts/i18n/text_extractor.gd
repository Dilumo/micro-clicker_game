# text_extractor.gd: junta todos os textos do jogo para tradução. Usado pelo dock
# "Universe 98" (aba Traduções) e pela linha de comando (extract_texts.gd).
# Lê:
#   - cenas (.tscn): text, title, tooltip_text, placeholder_text;
#   - recursos de Data/ (carregados de verdade, com sub-recursos): os campos de TEXT_FIELDS;
#   - scripts (.gd): tr("...") e I18n.key("...").
# Escreve Data/i18n/textos.pot e atualiza cada .po de Data/i18n/ (mantém as traduções que já
# existem, acrescenta as novas vazias e comenta as que sumiram do jogo).
@tool
extends RefCounted

const OUT_DIR := "res://Data/i18n/"
const TEXT_FIELDS := ["name", "description", "bar_name", "bar_descripiton", "sub_descriptions",
	"halt_message", "title", "text", "names", "texts", "sets", "message"]
const SCENE_PROPS := ["text", "title", "short_title", "tooltip_text", "placeholder_text"]
## Textos de exemplo das cenas, trocados por código antes de aparecer
const SKIP := ["set description here!", "UPGRADE NAME", "This a text, to describe upgrade.",
	"Title", "Text menssage is here.", "process.exe", "Upgrade", "how is there?", "what do you do?",
	"bar/give: 1 . 5.00 s", "cost: 100", "bar/give: 10 . bar/progress/click: 20%", "/infinit/bar: 0",
	"aaaaaaaaaaaaaaaaaaaa \naaaaaaa\naaaaaaaaaaaaa\n"]

var _order: Array[String] = []
var _refs: Dictionary = {}  # msgid -> Array[String] (onde aparece)


## Varre o jogo, grava o .pot e atualiza todos os .po. overrides: {"pt_BR": {msgid: tradução}}
## troca traduções antes de gravar. Devolve {"total": n, "missing": {"pt_BR": n}}.
func run(overrides: Dictionary = {}) -> Dictionary:
	_order.clear()
	_refs.clear()
	_scan_dir("res://", _scan_file)
	_write_pot()
	var missing := {}
	for path in po_files():
		var lang := path.get_file().get_basename()
		missing[lang] = _merge_po(path, overrides.get(lang, {}))
	return {"total": _order.size(), "missing": missing}


## Textos na ordem em que aparecem no jogo (depois de run)
func texts() -> Array[String]:
	return _order


func sources_of(text: String) -> Array:
	return _refs.get(text, [])


static func po_files() -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(OUT_DIR)
	if dir:
		for f in dir.get_files():
			if f.ends_with(".po"):
				out.append(OUT_DIR + f)
	return out


func _add(text: String, where: String) -> void:
	if text.strip_edges().is_empty() or text in SKIP:
		return
	var has_letter := false
	for c in text:
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z"):
			has_letter = true
			break
	if not has_letter:
		return
	if not _refs.has(text):
		_refs[text] = []
		_order.append(text)
	if not where in _refs[text]:
		_refs[text].append(where)


func _scan_dir(path: String, fn: Callable) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for d in dir.get_directories():
		if d.begins_with(".") or d in ["addons", "debug", "marketing", "tests"]:
			continue
		_scan_dir(path.path_join(d), fn)
	for f in dir.get_files():
		fn.call(path.path_join(f))


func _scan_file(path: String) -> void:
	if path.ends_with(".tscn"):
		_scan_scene(path)
	elif path.ends_with(".tres") and path.begins_with("res://Data/"):
		_scan_resource(load(path), path, {})
	elif path.ends_with(".gd") and not "/debug/" in path and not "/marketing/" in path \
			and not path.ends_with("extract_texts.gd") and not path.ends_with("text_extractor.gd"):
		_scan_script(path)


func _scan_scene(path: String) -> void:
	var src := FileAccess.get_file_as_string(path)
	var re := RegEx.new()
	re.compile('(?m)^(%s) = "((?:[^"\\\\]|\\\\.)*)"' % "|".join(SCENE_PROPS))
	for m in re.search_all(src):
		_add(m.get_string(2).c_unescape(), path)


func _scan_script(path: String) -> void:
	var src := FileAccess.get_file_as_string(path)
	var re := RegEx.new()
	re.compile('(?:\\btr|I18n\\.key)\\(\\s*"((?:[^"\\\\]|\\\\.)*)"')
	for m in re.search_all(src):
		_add(m.get_string(1).c_unescape(), path)


func _scan_resource(res: Resource, path: String, seen: Dictionary) -> void:
	if res == null or seen.has(res.get_instance_id()):
		return
	seen[res.get_instance_id()] = true
	for p in res.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE):
			continue
		var v: Variant = res.get(p.name)
		if v is Resource and not v is Script and not v is Texture and not v is AudioStream:
			var sub: Resource = v
			if sub.resource_path.is_empty() or sub.resource_path.begins_with("res://Data/"):
				_scan_resource(sub, path, seen)
		elif v is Array:
			for item in v:
				if item is Resource:
					_scan_resource(item, path, seen)
				elif item is String and p.name in TEXT_FIELDS:
					_add(item, path)
		elif p.name in TEXT_FIELDS:
			_collect(v, path)


func _collect(v: Variant, path: String) -> void:
	if v is String:
		_add(v, path)
	elif v is PackedStringArray or v is Array:
		for s in v:
			_collect(s, path)
	elif v is Dictionary:
		for k in v:
			_collect(v[k], path)


static func _po_str(text: String) -> String:
	return '"%s"' % text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t")


func _write_pot() -> void:
	var f := FileAccess.open(OUT_DIR + "textos.pot", FileAccess.WRITE)
	f.store_string('msgid ""\nmsgstr ""\n"Content-Type: text/plain; charset=UTF-8\\n"\n\n')
	for id in _order:
		f.store_string("#: %s\nmsgid %s\nmsgstr \"\"\n\n" % [" ".join(_refs[id]), _po_str(id)])
	f.close()


## Lê um .po simples (msgid/msgstr com linhas de continuação) -> {msgid: msgstr}
static func read_po(path: String) -> Dictionary:
	var out := {}
	var src := FileAccess.get_file_as_string(path)
	var cur_id := ""
	var cur_str := ""
	var field := ""
	for raw in src.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("#") or line.is_empty():
			if field == "msgstr" and not cur_id.is_empty():
				out[cur_id] = cur_str
			if line.is_empty():
				field = ""
			continue
		if line.begins_with("msgid "):
			if field == "msgstr" and not cur_id.is_empty():
				out[cur_id] = cur_str
			field = "msgid"
			cur_id = line.substr(6).trim_prefix("\"").trim_suffix("\"").c_unescape()
			cur_str = ""
		elif line.begins_with("msgstr "):
			field = "msgstr"
			cur_str = line.substr(7).trim_prefix("\"").trim_suffix("\"").c_unescape()
		elif line.begins_with("\""):
			var part := line.trim_prefix("\"").trim_suffix("\"").c_unescape()
			if field == "msgid":
				cur_id += part
			elif field == "msgstr":
				cur_str += part
	if field == "msgstr" and not cur_id.is_empty():
		out[cur_id] = cur_str
	return out


func _merge_po(path: String, overrides: Dictionary) -> int:
	var old := read_po(path)
	old.merge(overrides, true)
	var lang := path.get_file().get_basename()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string('msgid ""\nmsgstr ""\n"Language: %s\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n\n' % lang)
	var missing := 0
	for id in _order:
		var tr_text: String = old.get(id, "")
		if tr_text.is_empty():
			missing += 1
		f.store_string("#: %s\nmsgid %s\nmsgstr %s\n\n" % [" ".join(_refs[id]), _po_str(id), _po_str(tr_text)])
	for id in old:
		if not _refs.has(id) and not str(id).is_empty() and not str(old[id]).is_empty():
			f.store_string("#~ msgid %s\n#~ msgstr %s\n\n" % [_po_str(id), _po_str(old[id])])
	f.close()
	return missing
