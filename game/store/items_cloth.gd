extends RefCounted
## Kleding en stoffen (pakket P5). Vorm van een item: zie item_catalog.gd. Nummers `n`: 300-499, nooit hergebruiken.
## outfit:  data {"outfit": id uit CreatorCatalog.OUTFITS}, fit = het geslacht waar die lijst bij hoort.
## pattern: data {"pattern": nummer in CreatorCatalog.PATTERNS}.

const LIST := [
	{"id": "outfit_m_tux", "n": 300, "kind": "outfit", "name": "Black tie", "desc": "The house tuxedo.", "price": 0, "tier": "house", "fit": "m", "data": {"outfit": "m_tux"}},
	{"id": "outfit_m_blazer", "n": 301, "kind": "outfit", "name": "Velvet blazer", "desc": "Velvet over a fine roll neck.", "price": 0, "tier": "house", "fit": "m", "data": {"outfit": "m_blazer"}},
	{"id": "outfit_f_gown", "n": 302, "kind": "outfit", "name": "Evening gown", "desc": "Crepe, cut for a long night.", "price": 0, "tier": "house", "fit": "f", "data": {"outfit": "f_gown"}},
	{"id": "outfit_f_blazer", "n": 303, "kind": "outfit", "name": "Dinner blazer", "desc": "A dinner jacket over silk.", "price": 0, "tier": "house", "fit": "f", "data": {"outfit": "f_blazer"}},
]
