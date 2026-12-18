extends RefCounted
## Spieken en kaartleesbaarheid zijn twee aparte afspraken (review VT-044/133):
##   - kaartleesbaarheid (grote kaarten in de HUD, live kaartcamera, HUD-breedte, lettergrootte) is puur lokaal en
##     stuurt nooit iets naar de tafel;
##   - opnieuw kijken is een expliciete handeling (toets P, één druk). Alleen die handeling geeft het openbare
##     kijkgebaar ("peek") door; iedereen gebruikt daarvoor hetzelfde gebaar, ongeacht zijn weergave-instellingen.
## De tafelregel (publiek of privé) staat bij de tafelkeuze en wordt aan tafel gemeld.

const KEY := KEY_P
const ACTION := "peek"

## Het openbare signaal voor een handeling: leeg, of "peek" voor de bewuste kijkactie. De kaartweergave
## (card_preview, card_camera, hud_width) telt bewust niet mee: twee clients met verschillende weergave sturen bij
## dezelfde invoer exact hetzelfde.
static func signal_for(action: String, _card_preview := true, _card_camera := true, _hud_width := 0) -> String:
	return ACTION if action == ACTION else ""

## Mag dit openbare kijkgebaar over het net? Alleen als de tafelregel publiek spieken zegt.
static func public_signal(public_peek: bool, action: String) -> String:
	return signal_for(action) if public_peek else ""

## Tekstregel voor in het log bij de start van de tafel (uitgelegd aan iedereen, gelijk).
static func table_note(public_peek: bool) -> String:
	return TranslationServer.translate("Peeking is visible to the table: press P to look at your cards again.") if public_peek \
		else TranslationServer.translate("Peeking is private at this table: only you see your cards.")
