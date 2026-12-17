extends ColorRect
## Eén haarscherpe eigen kaart in de HUD (PKR-stijl): een cel uit de kaartatlas als 2D-vlak, met afgeronde hoeken,
## dunne rand, zachte glans en slagschaduw (shaders/hud_card.gdshader). Vervangt de oude live kaartcamera.

const CardArt = preload("res://game/card_art.gd")
const SHADER := preload("res://game/shaders/hud_card.gdshader")

const CARD_SIZE := Vector2(104.0, 146.0)     # logische kaartmaat (5:7, zoals de atlas)
const PAD := 12.0                            # ruimte rond de kaart voor de slagschaduw

var _mat: ShaderMaterial
var _card := -1

func _init() -> void:
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = CARD_SIZE + Vector2(PAD, PAD) * 2.0
	size = custom_minimum_size
	pivot_offset = size * 0.5
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var tex: Texture2D = load(CardArt.FACES)
	_mat.set_shader_parameter("atlas", tex)
	_mat.set_shader_parameter("rect_size", size)
	_mat.set_shader_parameter("card_size", CARD_SIZE)
	material = _mat

## Toon de kaart met deze kaartcode (core/card.gd); dezelfde codering als de 3D-kaarten.
func set_card(card: int) -> void:
	_card = card
	var tex: Texture2D = _mat.get_shader_parameter("atlas")
	if tex == null or card < 0:
		return
	var cell := CardArt.cell_for(card)
	var aw := float(tex.get_width())
	var ah := float(tex.get_height())
	_mat.set_shader_parameter("cell", Vector4((cell.x * CardArt.CW + 0.5) / aw, (cell.y * CardArt.CH + 0.5) / ah,
		CardArt.CW / aw, CardArt.CH / ah))

func card() -> int:
	return _card
