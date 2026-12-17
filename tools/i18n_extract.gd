extends SceneTree
## Haalt alle vertaalbare teksten uit de scripts en schrijft localization/velvet_table.pot.
## Brontaal is Engels: tr("English text") is zelf de sleutel (gettext-stijl). Een nieuwe taal toevoegen:
## kopieer het .pot-bestand naar localization/<taal>.po, vul msgstr in, voeg het toe onder
## Project > Instellingen > Lokalisatie en haal de vaste taal ("locale/test") weg of zet hem op die taal.
## Draaien: godot_console --headless --path . --script tools/i18n_extract.gd
## Zie ook tests/test_i18n.gd, die controleert dat het .pot-bestand actueel is.

const POT_PATH := "res://localization/velvet_table.pot"
const SKIP_DIRS := ["tests", "tools", ".godot", "localization", "assets", "work"]

## msgid -> Array van "bestand:regel". Ook _t("...") (vertaalhulp in game/log_text.gd).
static func collect() -> Dictionary:
	var found := {}
	var re_tr := RegEx.create_from_string("(?:\\btr|\\b_t|TranslationServer\\.translate)\\(\"((?:[^\"\\\\]|\\\\.)*)\"")
	var re_desc := RegEx.create_from_string("\"desc\": \"((?:[^\"\\\\]|\\\\.)*)\"")
	# namen van items en emotes staan in lijsten met "name"
	var re_name := RegEx.create_from_string("\"name\": \"((?:[^\"\\\\]|\\\\.)*)\"")
	for path in _scripts("res://"):
		var named: bool = path.begins_with("res://game/store/items_") or path.begins_with("res://game/avatar/emotes/") or path.ends_with("/avatar_social.gd")
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for n in lines.size():
			for re in ([re_tr, re_desc, re_name] if named else [re_tr, re_desc]):
				for m in re.search_all(lines[n]):
					var id: String = m.get_string(1)
					if not found.has(id):
						found[id] = []
					found[id].append("%s:%d" % [path.trim_prefix("res://"), n + 1])
	return found

static func _scripts(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if dir == "res://" and SKIP_DIRS.has(d):
			continue
		out.append_array(_scripts(dir.path_join(d)))
	return out

static func build_pot(found: Dictionary) -> String:
	var ids := found.keys()
	ids.sort()
	var s := "# Velvet Table - vertaalsjabloon (brontaal: Engels). Gegenereerd door tools/i18n_extract.gd; niet met de hand bewerken.\n"
	s += "msgid \"\"\nmsgstr \"\"\n\"Content-Type: text/plain; charset=UTF-8\\n\"\n\"Language: en\\n\"\n\n"
	for id in ids:
		s += "#: %s\n" % ", ".join(found[id].slice(0, 3))
		s += "msgid \"%s\"\nmsgstr \"\"\n\n" % id
	return s

func _initialize() -> void:
	var found := collect()
	var f := FileAccess.open(POT_PATH, FileAccess.WRITE)
	f.store_string(build_pot(found))
	f.close()
	print("i18n: %d teksten naar %s" % [found.size(), POT_PATH])
	quit(0)
