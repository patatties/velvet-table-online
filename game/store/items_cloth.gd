extends RefCounted
## Kleding en stoffen (pakket P5). Vorm van een item: zie item_catalog.gd. Nummers `n`: 300-499, nooit hergebruiken.
## outfit:  data {"outfit": id uit CreatorCatalog.OUTFITS}, fit = het geslacht waar die lijst bij hoort.
## pattern: data {"pattern": nummer in CreatorCatalog.PATTERNS}.

const LIST := [
	{"id": "outfit_m_tux", "n": 300, "kind": "outfit", "name": "Black tie", "desc": "The house tuxedo.", "price": 0, "tier": "house", "fit": "m", "data": {"outfit": "m_tux"}},
	{"id": "outfit_m_blazer", "n": 301, "kind": "outfit", "name": "Velvet blazer", "desc": "Velvet over a fine roll neck.", "price": 0, "tier": "house", "fit": "m", "data": {"outfit": "m_blazer"}},
	{"id": "outfit_f_gown", "n": 302, "kind": "outfit", "name": "Evening gown", "desc": "Crepe, cut for a long night.", "price": 0, "tier": "house", "fit": "f", "data": {"outfit": "f_gown"}},
	{"id": "outfit_f_blazer", "n": 303, "kind": "outfit", "name": "Dinner blazer", "desc": "A dinner jacket over silk.", "price": 0, "tier": "house", "fit": "f", "data": {"outfit": "f_blazer"}},
	{"id": "outfit_m_three", "n": 304, "kind": "outfit", "name": "Three-piece suit", "desc": "Waistcoat, silk tie, nothing left to chance.", "price": 1000, "tier": "luxury", "fit": "m", "data": {"outfit": "m_three"}},
	{"id": "outfit_m_rolled", "n": 305, "kind": "outfit", "name": "Rolled sleeves", "desc": "Black tie, five hours in.", "price": 400, "tier": "fine", "fit": "m", "data": {"outfit": "m_rolled"}},
	{"id": "outfit_m_linen", "n": 306, "kind": "outfit", "name": "Linen suit", "desc": "Open collar, soft shoulders, sea air.", "price": 400, "tier": "fine", "fit": "m", "data": {"outfit": "m_linen"}},
	{"id": "outfit_f_cocktail", "n": 307, "kind": "outfit", "name": "Cocktail dress", "desc": "A full skirt and a satin sash.", "price": 400, "tier": "fine", "fit": "f", "data": {"outfit": "f_cocktail"}},
	{"id": "outfit_f_jumpsuit", "n": 308, "kind": "outfit", "name": "Halter jumpsuit", "desc": "Open back, wide legs, one gold buckle.", "price": 1000, "tier": "luxury", "fit": "f", "data": {"outfit": "f_jumpsuit"}},
	{"id": "outfit_f_blouse", "n": 309, "kind": "outfit", "name": "Bow blouse", "desc": "Silk with a soft bow, tucked into high trousers.", "price": 400, "tier": "fine", "fit": "f", "data": {"outfit": "f_blouse"}},
	{"id": "pattern_pinstripe", "n": 320, "kind": "pattern", "name": "Pinstripe", "desc": "A fine chalk line down the cloth.", "price": 150, "tier": "classic", "fit": "", "data": {"pattern": 1}},
	{"id": "pattern_check", "n": 321, "kind": "pattern", "name": "Check", "desc": "A wide woven check.", "price": 150, "tier": "classic", "fit": "", "data": {"pattern": 2}},
	{"id": "pattern_herringbone", "n": 322, "kind": "pattern", "name": "Herringbone", "desc": "Quiet from afar, sharp up close.", "price": 400, "tier": "fine", "fit": "", "data": {"pattern": 3}},
	{"id": "pattern_brocade", "n": 323, "kind": "pattern", "name": "Brocade", "desc": "Silk flowers woven into the cloth.", "price": 1000, "tier": "luxury", "fit": "", "data": {"pattern": 4}},
	{"id": "pattern_dots", "n": 324, "kind": "pattern", "name": "Dots", "desc": "Small dots, evenly spaced.", "price": 150, "tier": "classic", "fit": "", "data": {"pattern": 5}},
]
