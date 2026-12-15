extends RefCounted
## Kaartspel "Laurel Royale", eigen ontwerp: 52 voorkanten in één atlas (assets/brand/card_faces.png, getekend als SVG door
## tools/brand/cards.mjs) en een kaartrug naar keuze (BACKS), samen in één gedeeld materiaal.
## Kaartcodering: cel = (rank-2, suit); achterkant = cel (0, 4). Suits: 0 klaveren, 1 ruiten, 2 harten, 3 schoppen.

const Card = preload("res://core/card.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")

const FACES := "res://assets/brand/card_faces.png"
const CW := 320              # celmaat in de atlas
const CH := 448
const COLS := 13
const ROWS := 4
## Kaartruggen in de volgorde van Settings.card_deck: Laurel Royale (standaard) en Bordeaux.
const BACKS := ["res://assets/brand/card_back.png", "res://assets/brand/card_back_bordeaux.png"]

static var _mat: ShaderMaterial = null

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://game/shaders/card.gdshader")
		_mat.set_shader_parameter("atlas", load(FACES))
		apply_deck()
	return _mat

## Zet de kaartrug van het gekozen deck; geldt meteen voor alle kaarten (gedeeld materiaal).
static func apply_deck() -> void:
	var back := back_texture()
	if _mat != null and back != null:
		_mat.set_shader_parameter("back_tex", back)
		_mat.set_shader_parameter("has_back", true)

## Achterkant in hoge resolutie (1536 x 2151, mipmaps), gemaakt door tools/brand/make_brand.gd.
static func back_texture() -> Texture2D:
	var path: String = BACKS[clampi(Session.card_deck if Session.card_deck >= 0 else Settings.card_deck, 0, BACKS.size() - 1)]
	return load(path) if ResourceLoader.exists(path) else null

static func cell_for(card: int) -> Vector2:
	return Vector2(Card.rank(card) - 2, Card.suit(card))

static func back_cell() -> Vector2:
	return Vector2(0, 4)

## De atlas is een kant-en-klare texture; blijft bestaan voor aanroepers die hem vroeg willen laden.
static func ensure(_host: Node) -> void:
	material()
