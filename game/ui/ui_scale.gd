extends RefCounted
## Globale UI-schaal voor de menu's en scherm-schermen (reviewpunt B36, opname 18-12-2026).
##
## Het spel ontwerpt de 2D-interface in een virtueel vlak van 1280 x 720 (project.godot: canvas_items, aspect expand).
## De menu's waren daardoor op 1080p/1440p relatief even klein als op 720p: tekst van 11-13 px oogt op een 1440p-venster
## veel te klein. Daarom schaalt de UI met de echte vensterhoogte: 1080p is de basis (factor 1,0), 1440p krijgt 1,2x
## (binnen de gevraagde 1,15-1,25x) en 720p blijft 1,0 zodat niets onder de minimale lettergrootte van 15 px komt.
##
## Techniek: Window.content_scale_factor. Dat vermenigvuldigt de canvas-schaal van de hele 2D-laag (menu's, store,
## creator, instellingen, LAN). De 3D-achtergrond (SubViewport/hoofdviewport) blijft op volle resolutie renderen.
## Alleen de menu-scene (scenes/main.gd) zet dit en zet het bij verlaten weer terug op 1,0, zodat de tafel-HUD zijn
## eigen schaal (rec-hud) houdt.

const BASE_HEIGHT := 1080.0      # basis: 1080p
const MIN_FACTOR := 1.0          # nooit verkleinen (720p blijft leesbaar)
const MAX_FACTOR := 1.2          # 1440p: 1,2x (binnen 1,15-1,25x); 4K blijft hierop
const MIN_FONT := 15             # minimale lettergrootte in het virtuele vlak

## Schaalfactor voor een venster met `px_height` echte pixels.
static func factor_for(px_height: float) -> float:
	return clampf(px_height / BASE_HEIGHT, MIN_FACTOR, MAX_FACTOR)

## Zet de schaal op het venster. Geeft de gebruikte factor terug.
static func apply(win: Window) -> float:
	if win == null:
		return 1.0
	var f := factor_for(float(win.size.y))
	win.content_scale_factor = f
	return f

## Virtuale (logische) schermmaat bij een venster: wat een Control met PRESET_FULL_RECT als `size` krijgt.
static func logical_size(win: Window) -> Vector2:
	if win == null:
		return Vector2(1280, 720)
	var f := maxf(win.content_scale_factor, 0.01)
	return Vector2(win.size) / f
