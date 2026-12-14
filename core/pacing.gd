extends RefCounted
## Tempo aan tafel: hoe lang een bot nadenkt en hoe lang het spel na een handeling wacht voordat het verder gaat.
## Puur rekenwerk (geen scene), gedeeld door de lokale TableController en de LAN-host (NetHost): de host bepaalt het
## tempo van een LAN-tafel, de clients spelen de berichten in dat tempo af (en wachten zelf nog op hun stemmen).
##
## Denktijd van een bot (seconden, vóór de factor van "Game speed"):
##   - makkelijk (check, fold zonder inzet, kleine call)      ~0,8 - 2 s
##   - inzetten, opzetten, een flinke call                     ~1,8 - 4 s
##   - grote beslissing (veel van de stack of meer dan de pot) ~2,5 - 6 s
##   - af en toe "tanken": een paar seconden extra, vaker bij een grote beslissing
## Het temperament van de bot (Bot.Style) kleurt dat: voorzichtig = iets trager, agressief = sneller, onvoorspelbaar =
## wisselend. Na een handeling wacht het spel minstens `action_pause` (het label is te lezen, het gebaar is bezig) en
## daarna tot stem en gebaar klaar zijn (TableView.presentation_busy), met een bovengrens.

enum Speed { FAST, NORMAL, RELAXED }     # = Settings.tempo_index (0 snel, 1 normaal, 2 rustig)

const THINK_FACTOR := [0.55, 1.0, 1.4]   # per Speed: denktijd van bots
const PAUSE_FACTOR := [0.7, 1.0, 1.3]    # per Speed: pauzes na handelingen en bordkaarten
const TANK_MAX := 9.0                    # nooit langer dan dit nadenken (normaal tempo)
const STYLE_FACTOR := [1.15, 0.8, 1.0]   # Bot.Style: CAUTIOUS, AGGRESSIVE, UNPREDICTABLE

static func think_factor(speed: int) -> float:
	return THINK_FACTOR[clampi(speed, 0, 2)]

static func pause_factor(speed: int) -> float:
	return PAUSE_FACTOR[clampi(speed, 0, 2)]

## Hoe zwaar is deze beslissing? 0 makkelijk, 1 normaal (inzet/opzetten/flinke call), 2 groot.
## choice: {"action", "amount"} van Bot.decide; lg: PokerHand.legal_actions; pot: pot_total; stack: stack vóór de handeling.
static func weight(choice: Dictionary, lg: Dictionary, pot: int, stack: int, big_blind: int) -> int:
	var a: String = choice.get("action", "fold")
	var to_call: int = int(lg.get("call_amount", lg.get("to_call", 0)))
	var bb := maxi(big_blind, 1)
	var st := maxi(stack, 1)
	match a:
		"check":
			return 0
		"fold":
			# folden tegen een grote inzet is wel even nadenken; folden tegen een blind niet
			return 1 if to_call > maxi(pot / 2, 4 * bb) else 0
		"call":
			if to_call * 3 >= st or to_call > pot:
				return 2
			return 0 if to_call <= 2 * bb else 1
		"allin":
			return 2
		"bet", "raise":
			var amt: int = int(choice.get("amount", 0))
			if amt * 2 >= st or amt > pot + to_call:
				return 2
			return 1
	return 0

## Denktijd in seconden. style = Bot.Style (-1 = onbekend), rng = RandomNumberGenerator (eigen rng voor het tempo, niet
## die van de bot, zodat de beslissingen met een vaste seed gelijk blijven).
static func think_time(choice: Dictionary, lg: Dictionary, pot: int, stack: int, big_blind: int, style: int, rng, speed := Speed.NORMAL) -> float:
	var w := weight(choice, lg, pot, stack, big_blind)
	var t: float
	match w:
		0: t = rng.randf_range(0.8, 2.0)
		1: t = rng.randf_range(1.8, 4.0)
		_: t = rng.randf_range(2.5, 6.0)
	if style >= 0 and style < STYLE_FACTOR.size():
		t *= STYLE_FACTOR[style]
		if style == 2:
			t *= rng.randf_range(0.7, 1.35)
	# af en toe tanken (iemand twijfelt lang), vaker bij een grote beslissing
	var tank_p := 0.18 if w == 2 else (0.06 if w == 1 else 0.025)
	if rng.randf() < tank_p:
		t += rng.randf_range(2.5, 5.0)
	t = clampf(t, 0.6, TANK_MAX)
	return t * think_factor(speed)

## Minimale pauze na een handeling (label lezen, gebaar begint), vóór het wachten op stem en gebaar.
static func action_pause(kind: String, speed := Speed.NORMAL) -> float:
	var t := 0.8
	match kind:
		"post_sb", "post_bb": t = 0.35
		"fold", "check": t = 0.8
		"call": t = 0.95
		"bet", "raise": t = 1.15
		"allin": t = 1.4
	return t * pause_factor(speed)

## Geschatte duur van wat er hoorbaar/zichtbaar gebeurt na een handeling (stem + gebaar), voor de LAN-host: die ziet
## de stemmen van de clients niet, maar moet ze wel de tijd geven. Lokaal wacht het spel echt op de stem.
static func action_settle_estimate(kind: String, speed := Speed.NORMAL) -> float:
	var t := 0.45
	match kind:
		"post_sb", "post_bb": t = 0.35
		"fold", "check": t = 1.0
		"call": t = 1.2
		"bet", "raise": t = 1.9
		"allin": t = 1.7
	return t * pause_factor(speed)

## Pauze na het leggen van bordkaarten (dealergebaar + "Flop. Ace of hearts. ..." uitspreken).
static func board_pause(n_cards: int, speed := Speed.NORMAL) -> float:
	return (1.3 if n_cards >= 3 else 1.0) * pause_factor(speed)

## Geschatte duur van de bordmelding voor de LAN-host (kop + ~1,2 s per kaart).
static func board_settle_estimate(n_cards: int, speed := Speed.NORMAL) -> float:
	return (0.8 + 1.2 * n_cards) * pause_factor(speed)

## Hoe lang het spel hooguit op stem en gebaar wacht (daarna gaat het toch verder, zodat niets kan vastlopen).
static func settle_cap(after_board: bool, speed := Speed.NORMAL) -> float:
	return (6.0 if after_board else 4.0) * pause_factor(speed)
