extends RefCounted
## "Leave table?": Esc of het menu-icoon verlaat een tafel nooit meteen, behalve als de sessie al voorbij is. Puur gedrag
## (geen scene, geen pauze): het spel loopt tijdens de vraag gewoon door, ook in LAN, zodat de anderen niet wachten.
##   open     de vraag staat op het scherm
## Uitkomsten van request()/escape(): LEAVE (nu naar het hoofdmenu), ASK (vraag tonen), CLOSE_ASK (vraag weg, blijven
## spelen), CLOSE_PANEL (alleen het gebarenpaneel dicht), NONE.

enum { NONE, LEAVE, ASK, CLOSE_ASK, CLOSE_PANEL }

var open := false

## Menu-icoon of ander verzoek om te vertrekken.
func request(session_over: bool) -> int:
	if session_over:
		open = false
		return LEAVE
	open = true
	return ASK

## Esc: eerst de vraag sluiten, dan een open paneel, anders de vraag tonen.
func escape(emote_open: bool, session_over: bool) -> int:
	if open:
		open = false
		return CLOSE_ASK
	if emote_open:
		return CLOSE_PANEL
	return request(session_over)

## Keuze in de vraag.
func choose(leave: bool) -> int:
	open = false
	return LEAVE if leave else CLOSE_ASK
