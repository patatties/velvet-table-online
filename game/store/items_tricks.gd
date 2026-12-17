extends RefCounted
## Fichetrucs (pakket P6). Vorm van een item: zie item_catalog.gd. Nummers `n`: 500-599, nooit hergebruiken.
## data: {"emote": key uit AvatarSocial.EMOTES}.

const LIST := [
	{"id": "trick_knuckles", "n": 500, "kind": "trick", "name": "Knuckle roll", "desc": "A chip walks across your knuckles.", "price": 0, "tier": "house", "fit": "", "data": {"emote": "chip"}},
	{"id": "trick_toss", "n": 501, "kind": "trick", "name": "Toss and catch", "desc": "Up it goes, and back into your hand.", "price": 300, "tier": "classic", "fit": "", "data": {"emote": "chip_toss"}},
	{"id": "trick_spin", "n": 502, "kind": "trick", "name": "Chip spin", "desc": "Set a chip spinning on the felt and let it ring out.", "price": 300, "tier": "classic", "fit": "", "data": {"emote": "chip_spin"}},
	{"id": "trick_flip", "n": 503, "kind": "trick", "name": "Thumb flip", "desc": "Flick a chip off your thumb and catch it.", "price": 400, "tier": "fine", "fit": "", "data": {"emote": "chip_flip"}},
	{"id": "trick_pass", "n": 504, "kind": "trick", "name": "Hand to hand", "desc": "A chip arcs from one hand to the other and back.", "price": 400, "tier": "fine", "fit": "", "data": {"emote": "chip_pass"}},
	{"id": "trick_cut", "n": 505, "kind": "trick", "name": "Stack cut", "desc": "Split a stack in two and put it back together, one-handed.", "price": 500, "tier": "fine", "fit": "", "data": {"emote": "chip_cut"}},
	{"id": "trick_shuffle", "n": 506, "kind": "trick", "name": "Chip shuffle", "desc": "Riffle two stacks into one with a single hand.", "price": 1000, "tier": "luxury", "fit": "", "data": {"emote": "chip_shuffle"}},
	{"id": "trick_vanish", "n": 507, "kind": "trick", "name": "Vanishing chip", "desc": "Now you see it. Then pluck it out of thin air.", "price": 2500, "tier": "signature", "fit": "", "data": {"emote": "chip_vanish"}},
]
