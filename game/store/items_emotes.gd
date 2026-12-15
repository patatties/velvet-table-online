extends RefCounted
## Emotes en winstmomenten (pakket P7). Vorm van een item: zie item_catalog.gd. Nummers `n`: 600-699, nooit hergebruiken.
## data: {"emote": key uit AvatarSocial.EMOTES}; ook voor kind "celebration".

const LIST := [
	{"id": "emote_nod", "n": 600, "kind": "emote", "name": "Nod", "desc": "A small nod across the table.", "price": 0, "tier": "house", "fit": "", "data": {"emote": "nod"}},
	{"id": "emote_thumb", "n": 601, "kind": "emote", "name": "Thumbs up", "desc": "Well played.", "price": 0, "tier": "house", "fit": "", "data": {"emote": "thumb"}},
	{"id": "emote_applaud", "n": 602, "kind": "emote", "name": "Applause", "desc": "A round of applause.", "price": 0, "tier": "house", "fit": "", "data": {"emote": "applaud"}},
	{"id": "emote_shake", "n": 603, "kind": "emote", "name": "Head shake", "desc": "Not your best idea.", "price": 0, "tier": "house", "fit": "", "data": {"emote": "shake"}},
	{"id": "emote_shrug", "n": 604, "kind": "emote", "name": "Shrug", "desc": "Who could have known?", "price": 150, "tier": "classic", "fit": "", "data": {"emote": "shrug"}},
	{"id": "emote_wave", "n": 605, "kind": "emote", "name": "Wave", "desc": "Hello, or goodbye to their chips.", "price": 150, "tier": "classic", "fit": "", "data": {"emote": "wave"}},
	{"id": "emote_knock", "n": 606, "kind": "emote", "name": "Knock on the table", "desc": "Knuckles on the felt. Nice hand.", "price": 150, "tier": "classic", "fit": "", "data": {"emote": "knock"}},
	{"id": "emote_hush", "n": 607, "kind": "emote", "name": "Hush", "desc": "A finger to the lips.", "price": 200, "tier": "classic", "fit": "", "data": {"emote": "hush"}},
	{"id": "emote_yawn", "n": 608, "kind": "emote", "name": "Yawn", "desc": "Take your time. Really.", "price": 200, "tier": "classic", "fit": "", "data": {"emote": "yawn"}},
	{"id": "emote_facepalm", "n": 609, "kind": "emote", "name": "Facepalm", "desc": "For the hands you should have folded.", "price": 250, "tier": "classic", "fit": "", "data": {"emote": "facepalm"}},
	{"id": "emote_point", "n": 610, "kind": "emote", "name": "Point", "desc": "Single out the player who is acting.", "price": 250, "tier": "classic", "fit": "", "data": {"emote": "point"}},
	{"id": "emote_bow", "n": 611, "kind": "emote", "name": "Bow", "desc": "A hand on the heart and a graceful bow.", "price": 300, "tier": "fine", "fit": "", "data": {"emote": "bow"}},
	{"id": "emote_hat", "n": 612, "kind": "emote", "name": "Tip of the hat", "desc": "Lifts your hat, or a touch to the brow without one.", "price": 350, "tier": "fine", "fit": "", "data": {"emote": "hat"}},
	{"id": "emote_cheers", "n": 613, "kind": "emote", "name": "Cheers", "desc": "Raise your glass to the table.", "price": 400, "tier": "fine", "fit": "", "data": {"emote": "cheers"}},
	{"id": "win_cool", "n": 650, "kind": "celebration", "name": "Cool nod", "desc": "A nod, and a speck of dust off the shoulder.", "price": 400, "tier": "fine", "fit": "", "data": {"emote": "cool"}},
	{"id": "win_fist", "n": 651, "kind": "celebration", "name": "Fist pump", "desc": "Yes!", "price": 600, "tier": "fine", "fit": "", "data": {"emote": "fist"}},
	{"id": "win_hug", "n": 652, "kind": "celebration", "name": "Hug the pot", "desc": "Both arms around your new chips.", "price": 800, "tier": "luxury", "fit": "", "data": {"emote": "hug"}},
	{"id": "win_rain", "n": 653, "kind": "celebration", "name": "Make it rain", "desc": "Two handfuls of chips, straight up.", "price": 1000, "tier": "luxury", "fit": "", "data": {"emote": "rain"}},
]
