extends RefCounted
## Maten van de pokertafel en de stoelen, in meters (scheepsruimte; stoelruimte = vloer op y=0).
## Eén bron voor table_view.gd (tafel, kaarten, fiches, camera's), avatar_actor.gd (handen op de rand)
## en rocketbox_rig.gd (zithoogte).
##
## Echte 6-max-pokertafel (zie work/notes/referentie-pkr.md):
##   ovaal 2,30 x 1,20 m buitenmaat, gecapitonneerde leren rand ~12 cm breed, bovenkant rand 0,79 m,
##   vilt 0,755 m, stoelzitting 0,48 m, speler zit met de borst ~20 cm van de rand.
##   Kaarten 63 x 88 mm (poker-formaat), fiches 39 mm doorsnede, 3,3 mm dik.

const A := 1.092             # halve lengte van de tafel tot de middellijn van de leren rand (x)
const B := 0.542             # halve diepte tot de middellijn van de rand (z)
const RAIL_R := 0.058        # halve breedte van de leren rand (buis rond de middellijn)
const RAIL_FLAT := 0.85      # de rand is iets platter dan rond (hoogte = 0,85 x breedte)
const RAIL_Y := 0.742        # hoogte van de middellijn van de rand; bovenkant = RAIL_Y + RAIL_FLAT * RAIL_R = 0,791
const TOP_Y := 0.755         # bovenkant van het vilt
const TABLE_UNDER := 0.66    # onderkant van de tafelzijde (knieën en schoot eronder)

const SEAT_TOP := 0.48       # hoogte van de stoelzitting
const SEAT_RIM := 0.27       # afstand van het midden van de stoel tot de middellijn van de rand (alle stoelen gelijk)

const CARD_SIZE := Vector2(0.063, 0.088)
const CHIP_R := 0.0195
const CHIP_H := 0.0034

static func rail_top() -> float:
	return RAIL_Y + RAIL_FLAT * RAIL_R

## Tafelmaat (halve lengte A, halve diepte B tot de middellijn van de rand) voor `players` spelers.
## Vijf of zes spelers: de echte 6-max-tafel hierboven. Minder spelers: een kleinere ovale tafel, zodat er geen grote
## gaten tussen de stoelen vallen (echte heads-up-/4-handed-tafels zijn ook kleiner).
static func table_size(players: int) -> Vector2:
	match clampi(players, 1, 6):
		1, 2: return Vector2(0.74, 0.47)     # 1,60 x 1,06 m
		3: return Vector2(0.84, 0.50)        # 1,80 x 1,12 m
		4: return Vector2(0.95, 0.52)        # 2,02 x 1,16 m
		_: return Vector2(A, B)              # 2,30 x 1,20 m
