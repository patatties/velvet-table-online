extends RefCounted
## Wie er aan tafel zit bij een nieuwe sessie tegen bots. Het menu kiest de tegenstanders vooraf en laat ze zien
## (Session.opponents); de tafel zet precies die mensen neer. Zonder keuze vooraf schudt de tafel zelf.

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")

const MAX := 5
const PORTRAITS := "res://assets/avatars/portraits/%s.png"

## Vijf namen in willekeurige volgorde, zonder de look van de speler en de dealer. `not_first` (vorige keuze) komt achteraan,
## zodat "andere tegenstanders" ook echt anderen geeft.
static func pick(not_first: Array = []) -> Array:
	var names := AvatarAppearance.bot_names([AvatarStore.load_current().model])
	names.shuffle()
	var fresh := names.filter(func(n): return not not_first.has(n))
	return (fresh + names.filter(func(n): return not_first.has(n))).slice(0, MAX)

## De namen voor `n` stoelen: eerst de gekozen tegenstanders die nog mogen (andere look gekozen?), dan de rest.
static func seat_names(chosen: Array, allowed: Array, n: int) -> Array:
	var out := chosen.filter(func(x): return allowed.has(x))
	for x in allowed:
		if not out.has(x):
			out.append(x)
	return out.slice(0, n)

static func portrait(p_name: String) -> Texture2D:
	var pr = AvatarAppearance.preset_by_name(p_name)
	if pr == null:
		return null
	var path := PORTRAITS % ("p%02d" % int(pr.model))
	return load(path) if ResourceLoader.exists(path) else null
