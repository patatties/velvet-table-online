extends RefCounted
## De enige weg naar een andere scène. Godots eigen wissel (change_scene_to_*, reload_current_scene) haalt de oude scène
## eerst uit de boom en geeft hem pas een beeld later vrij. In dat ene beeld lopen coroutines van de oude scène nog door
## (`while ...: await get_tree().process_frame`) terwijl get_tree() null is. In een release-exe is dat geen fout maar een lus
## zonder einde: het spel bevriest op het zwarte beeld van de overgang (Leave table tijdens je eigen beurt, v0.5.0 en v0.5.1).
## Hier verdwijnt de oude scène in één keer, zodat er nooit een losse scène doorloopt.

const Fade = preload("res://game/fade.gd")
const GameLog = preload("res://game/game_log.gd")

const MENU := "res://scenes/main.tscn"
const TABLE := "res://scenes/table.tscn"
const LINEUP := "res://scenes/avatar_lineup.tscn"

## Wisselt aan het einde van dit beeld, dus ook veilig vanuit een knop of een coroutine van de oude scène zelf.
static func go(tree: SceneTree, path: String) -> void:
	_swap.call_deferred(tree, path)

static func _swap(tree: SceneTree, path: String) -> void:
	var packed := load(path) as PackedScene      # eerst laden: lukt dat niet, dan blijft de oude scène staan
	if packed == null or not packed.can_instantiate():
		GameLog.error("scène laden mislukt: " + path)
		Fade.fade_in(tree, 0.3)                   # nooit op zwart blijven staan
		return
	GameLog.info("scène: " + path.get_file().get_basename())
	tree.unload_current_scene()
	var err := tree.change_scene_to_packed(packed)
	if err != OK:
		GameLog.error("scène wisselen mislukt: %s (%d)" % [path, err])
