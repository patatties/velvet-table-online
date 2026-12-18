extends RefCounted
## Indeling en schaal van de tafel-HUD. Puur rekenwerk (geen nodes), zodat het te testen is.
##
## De HUD ontwerpt in een virtueel 1920x1080-vlak (bij 16:9) en schaalt dat met de viewporthoogte:
##   - 720p  -> factor 0.67 (kleine, goedkope letters, niets te groot)
##   - 1080p -> factor 1.00
##   - 1440p -> factor 1.33
## Zo blijft de HUD op elke resolutie even tenger ten opzichte van het spelbeeld, en nooit groter dan nodig.
## Alle panelen houden minstens SAFE_MARGIN van de rand van het veilige HUD-vlak (en dus van het scherm).

const UiTheme = preload("ui_theme.gd")

const BASE_H := 1080.0
const SAFE_MARGIN := 18.0      # ontwerp-marge in virtuele pixels (>= 12 px fysiek, ook op 720p)
const MIN_SCALE := 0.5
const MAX_SCALE := 2.2
## Vaste veilige zones in het virtuele 1920x1080-vlak (16:9). Moderne breedtes (21:9, 32:9) houden
## dezelfde hoeken aan binnen het veilige vlak van UiTheme.safe_rect.
const ZONE_TOP := 18.0
const ZONE_SIDE := 18.0

static func scale_for(viewport_h: float) -> float:
	return clampf(viewport_h / BASE_H, MIN_SCALE, MAX_SCALE)

## Virtuele ontwerpmaat (1920x1080 bij 16:9) voor een fysieke/logische viewportmaat.
static func virtual_size(vp: Vector2) -> Vector2:
	var s := scale_for(vp.y)
	return vp / maxf(s, 0.01)

## Veilig HUD-vlak in virtuele ontwerp-coördinaten (gecentreerd, begrensd door hud_width-instelling).
static func safe_rect(vp: Vector2) -> Rect2:
	return UiTheme.safe_rect(virtual_size(vp))

## Ligt een rechthoek volledig binnen het veilige vlak met minstens `margin` aan elke kant?
static func inside(rect: Rect2, vp: Vector2, margin := 12.0) -> bool:
	var r := safe_rect(vp).grow(-margin)
	return r.encloses(rect)

## Hebben twee zones overlap (met een kleine marge)? Voor de layouttest (D97).
static func overlaps(a: Rect2, b: Rect2, gap := 0.0) -> bool:
	return a.grow(gap).intersects(b)

## Eén paneelstijl voor de hele tafel-HUD: donker glas, dunne gouden hairline, vaste radius en padding (A30).
static func panel_style(alpha := 0.86, pad_x := 12, pad_y := 8) -> StyleBoxFlat:
	var sb := UiTheme.glow_box(Color(0.016, 0.038, 0.031, alpha), Color(UiTheme.GOLD_DIM, 0.55), Color(0, 0, 0, 0.38), 10, 1, 12, 0)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.shadow_size = 10
	sb.shadow_color = Color(0, 0, 0, 0.38)
	sb.anti_aliasing = true
	return sb

## Knoppen in de HUD krijgen één duidelijke gouden focusring (D89), ook als ze een eigen stijl hebben.
static func focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.bg_color = Color(0, 0, 0, 0)
	f.border_color = UiTheme.GOLD_BRIGHT
	f.set_border_width_all(2)
	f.set_corner_radius_all(10)
	f.set_expand_margin_all(2.0)
	f.anti_aliasing = true
	f.draw_center = false
	return f

## Moet de cursor verstopt zijn? Na 2 s geen muisbeweging/klik tijdens het spel (D90).
static func cursor_should_hide(idle_secs: float, playing: bool) -> bool:
	return playing and idle_secs >= 2.0
