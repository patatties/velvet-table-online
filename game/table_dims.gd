extends RefCounted
## Maten van de pokertafel en de stoelen, in meters (scheepsruimte; stoelruimte = vloer op y=0).
## Eén bron voor table_view.gd (tafel, kaarten, fiches, camera's), avatar_actor.gd (handen op de rand)
## en rocketbox_rig.gd (zithoogte).
##
## PKR-stand (implementatieplan §0.2, analyse 19-12-2026):
##   ovale teeal vilten tafel 1,65 x 1,30 m (buitenmaat), hoogte (vilt) 0,74 m, dikke donkere houten/zilveren
##   rand 13 cm breed. Fysiek altijd 8 stoelposities rond de tafel (2-6 bezet); de eigen stoel is zuid (positie 0).
##   Stoelen dicht op de tafel (knieën tegen de rand), groene kussens op een houten frame.
##   Kaarten 63 x 88 mm (poker-formaat), fiches 39 mm doorsnede, 3,3 mm dik.

const A := 0.760             # halve lengte van de tafel tot de middellijn van de rand (x); buitenmaat 2*(A+RAIL_R) = 1,65 m
const B := 0.585             # halve diepte tot de middellijn van de rand (z); buitenmaat 2*(B+RAIL_R) = 1,30 m
const RAIL_R := 0.065        # halve breedte van de rand; rand is 0,13 m breed
const RAIL_FLAT := 0.50      # platte, dikke rand (hoogte = 0,50 x breedte)
const RAIL_Y := 0.7605       # hoogte van de middellijn van de rand; bovenkant = RAIL_Y + RAIL_FLAT * RAIL_R = 0,793
const TOP_Y := 0.740         # bovenkant van het vilt (tafelhoogte 0,74 m)
const TABLE_UNDER := 0.64    # onderkant van de tafelzijde (knieën en schoot eronder)

const SEAT_TOP := 0.48       # hoogte van de stoelzitting
const SEAT_RIM := 0.27       # afstand van het midden van de stoel tot de middellijn van de rand (alle stoelen gelijk)

const CARD_SIZE := Vector2(0.063, 0.088)
const CHIP_R := 0.0195
const CHIP_H := 0.0034

## Aantal fysieke stoelposities rond de tafel. Speelbaar blijft 2-6 (net-protocol); lege posities blijven leeg.
const SEAT_SLOTS := 8

static func rail_top() -> float:
	return RAIL_Y + RAIL_FLAT * RAIL_R

## Tafelmaat (halve lengte A, halve diepte B tot de middellijn van de rand). PKR: één vaste ovale tafel,
## ongeacht het aantal spelers (2-6); de lege stoelposities blijven ongebruikt.
static func table_size(_players: int) -> Vector2:
	return Vector2(A, B)

## Welke van de 8 fysieke stoelposities bezet zijn bij `players` spelers (2-6), in klokvolgorde vanaf de eigen
## stoel (positie 0 = zuid). Posities 1..7 lopen met de klok mee gezien van bovenaf: 1 = zuidwest, 2 = west,
## 3 = noordwest, 4 = noord, 5 = noordoost, 6 = oost, 7 = zuidoost. Symmetrisch om de noord-zuidas, zodat de
## eigen stoel altijd zuid staat en de groep tegenover/links/rechts gelijk verdeeld is (zoals PKR's 8 stoelen).
static func slot_indices(players: int) -> Array:
	match clampi(players, 2, 6):
		2: return [0, 4]
		3: return [0, 3, 5]
		4: return [0, 2, 4, 6]
		5: return [0, 2, 3, 5, 6]
		_: return [0, 1, 3, 4, 5, 7]
