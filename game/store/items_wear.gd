extends RefCounted
## Accessoires (pakket P4). Vorm van een item: zie item_catalog.gd. Nummers `n`: 100-299, nooit hergebruiken (190 en 191 zijn van de tests).
## data: {"look": naam voor de bouwer in game/avatar/wear/}; de huisbril is de bestaande accessoire "bril".

const LIST := [
	{"id": "glasses_reading", "n": 100, "kind": "glasses", "name": "Reading glasses", "desc": "Plain frames, always at hand.", "price": 0, "tier": "house", "fit": "",
		"data": {"accessory": "bril"}},
	{"id": "glasses_round", "n": 101, "kind": "glasses", "name": "Round wire glasses", "desc": "Thin gold wire around two perfect circles.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "round"}},
	{"id": "glasses_browline", "n": 102, "kind": "glasses", "name": "Browline glasses", "desc": "Dark upper rims, gold below. You have done the maths.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "browline"}},
	{"id": "glasses_tortoise", "n": 103, "kind": "glasses", "name": "Tortoise glasses", "desc": "Warm speckled frames with clear lenses.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "tortoise"}},
	{"id": "shades_pilot", "n": 104, "kind": "glasses", "name": "Pilot sunglasses", "desc": "Gold wire and dark teardrop lenses.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "pilot"}},
	{"id": "shades_classic", "n": 105, "kind": "glasses", "name": "Black sunglasses", "desc": "Nobody reads your eyes tonight.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "classic"}},
	{"id": "shades_cateye", "n": 106, "kind": "glasses", "name": "Cat-eye sunglasses", "desc": "Upswept corners, smoked lenses.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "cateye"}},

	{"id": "hat_fedora", "n": 110, "kind": "hat", "name": "Black fedora", "desc": "Soft felt with a ribbon band.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "fedora"}},
	{"id": "hat_panama", "n": 111, "kind": "hat", "name": "Straw summer hat", "desc": "Woven straw for long afternoons on deck.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "panama"}},
	{"id": "hat_visor", "n": 112, "kind": "hat", "name": "Dealer's visor", "desc": "Green shade on a leather band.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "visor"}},
	{"id": "hat_top", "n": 113, "kind": "hat", "name": "Silk top hat", "desc": "For those who arrive, rather than sit down.", "price": 2500, "tier": "signature", "fit": "", "data": {"look": "tophat"}},

	{"id": "ear_pearl", "n": 120, "kind": "earrings", "name": "Pearl studs", "desc": "Two small pearls, nothing more.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "pearl_stud"}},
	{"id": "ear_diamond", "n": 121, "kind": "earrings", "name": "Diamond studs", "desc": "Bright enough to notice across the table.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "diamond_stud"}},
	{"id": "ear_hoops", "n": 122, "kind": "earrings", "name": "Gold hoops", "desc": "Slim polished hoops.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "gold_hoop"}},
	{"id": "ear_emerald", "n": 123, "kind": "earrings", "name": "Emerald drops", "desc": "Green stones that move when you do.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "emerald_drop"}},

	{"id": "necklace_pearls", "n": 130, "kind": "necklace", "name": "Pearl necklace", "desc": "A single strand, graded towards the middle.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "pearls"}},
	{"id": "necklace_medallion", "n": 131, "kind": "necklace", "name": "Laurel medallion", "desc": "A gold coin with a laurel wreath on a twisted chain.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "gold_chain"}},
	{"id": "necklace_curb", "n": 132, "kind": "necklace", "name": "Heavy gold chain", "desc": "Flat links with real weight.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "curb"}},
	{"id": "necklace_emerald", "n": 133, "kind": "necklace", "name": "Emerald pendant", "desc": "One green stone in a halo of diamonds.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "emerald_pendant"}},
	{"id": "necklace_riviere", "n": 134, "kind": "necklace", "name": "Diamond riviere", "desc": "A river of diamonds with a pear-shaped drop.", "price": 2500, "tier": "signature", "fit": "", "data": {"look": "riviere"}},

	{"id": "watch_steel", "n": 140, "kind": "watch", "name": "Steel watch", "desc": "Blue dial, steel links, always on time.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "steel"}},
	{"id": "watch_dress", "n": 141, "kind": "watch", "name": "Dress watch", "desc": "Slim gold case on brown leather.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "dress"}},
	{"id": "watch_gold", "n": 142, "kind": "watch", "name": "Gold watch", "desc": "Solid gold, green dial, diamond hours.", "price": 2500, "tier": "signature", "fit": "", "data": {"look": "gold"}},

	{"id": "ring_band", "n": 150, "kind": "ring", "name": "Gold band", "desc": "Plain, polished, timeless.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "band"}},
	{"id": "ring_signet", "n": 151, "kind": "ring", "name": "Signet ring", "desc": "Gold and onyx, worn on the little finger.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "signet"}},
	{"id": "ring_emerald", "n": 152, "kind": "ring", "name": "Emerald ring", "desc": "A step-cut emerald between two diamonds.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "emerald"}},
	{"id": "ring_solitaire", "n": 153, "kind": "ring", "name": "Solitaire diamond", "desc": "One stone. That is the whole point.", "price": 2500, "tier": "signature", "fit": "", "data": {"look": "solitaire"}},

	{"id": "bracelet_bangle", "n": 160, "kind": "bracelet", "name": "Gold bangle", "desc": "A solid ring of gold around the wrist.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "bangle"}},
	{"id": "bracelet_tennis", "n": 161, "kind": "bracelet", "name": "Diamond bracelet", "desc": "A single line of stones.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "tennis"}},
	{"id": "bracelet_braid", "n": 162, "kind": "bracelet", "name": "Braided leather", "desc": "Brown leather with a silver clasp.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "braid"}},

	{"id": "brooch_spade", "n": 170, "kind": "brooch", "name": "Spade pin", "desc": "Black enamel edged in gold.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "spade"}},
	{"id": "brooch_laurel", "n": 171, "kind": "brooch", "name": "Laurel brooch", "desc": "A gold wreath with one small emerald.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "laurel"}},
	{"id": "brooch_star", "n": 172, "kind": "brooch", "name": "Star brooch", "desc": "Diamond rays around a sapphire.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "star"}},

	{"id": "gloves_white", "n": 180, "kind": "gloves", "name": "White cotton gloves", "desc": "Not a fingerprint on the chips.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "white"}},
	{"id": "gloves_black", "n": 181, "kind": "gloves", "name": "Black leather gloves", "desc": "Thin leather, close to the hand.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "black"}},
	{"id": "gloves_burgundy", "n": 182, "kind": "gloves", "name": "Burgundy gloves", "desc": "Wine-red leather for the evening.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "burgundy"}},

	{"id": "guard_coin", "n": 192, "kind": "card_guard", "name": "Brass spade coin", "desc": "Keeps your cards yours.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "coin"}},
	{"id": "guard_stone", "n": 193, "kind": "card_guard", "name": "Lucky pebble", "desc": "Smooth, dark, with one pale vein.", "price": 150, "tier": "classic", "fit": "", "data": {"look": "stone"}},
	{"id": "guard_anchor", "n": 194, "kind": "card_guard", "name": "Silver anchor", "desc": "Blue enamel, for players who hold on.", "price": 400, "tier": "fine", "fit": "", "data": {"look": "anchor"}},
	{"id": "guard_crystal", "n": 195, "kind": "card_guard", "name": "Cut crystal", "desc": "An absurdly large stone in a gold rim.", "price": 1000, "tier": "luxury", "fit": "", "data": {"look": "crystal"}},
]
