extends RefCounted
## Tempo aan tafel: hoe lang een bot nadenkt en hoe lang het spel na een handeling wacht voordat het verder gaat.
## Puur rekenwerk (geen scene), gedeeld door de lokale TableController en de LAN-host (NetHost): de host bepaalt het
## tempo van een LAN-tafel, de clients spelen de berichten in dat tempo af (en wachten zelf nog op hun stemmen).
##
## Denktijd van een bot (seconden, vóór de factor van "Game speed"):
##   - makkelijk (check, preflop-fold, kleine call)            ~0,6 - 1,2 s   (tempo2: was 0,8 - 2 s)
##   - inzetten, opzetten, een flinke call                     ~1,3 - 2,8 s
##   - grote beslissing (veel van de stack of meer dan de pot) ~2,2 - 5 s
##   - af en toe "tanken": een paar seconden extra, vaker bij een grote beslissing
##   - een check nadat een ander al checkte gaat vlotter (CHECK_STREAK)
## (v0.3.3, "nooit de mens blokkeren": iets korter dan in v0.3.2, en de denktijd loopt nu gelijk op met het uitpraten
## van de vorige handeling; zie TableController._await_presentation. Gemeten op Normal: zie work/notes/tools.md.)
## Het temperament van de bot (Bot.Style) kleurt dat: voorzichtig = iets trager, agressief = sneller, onvoorspelbaar =
## wisselend. Na een handeling wacht het spel minstens `action_pause` (het label is te lezen, het gebaar is bezig) en
## daarna tot stem en gebaar klaar zijn (TableView.presentation_busy), met een bovengrens.

enum Speed { FAST, NORMAL, RELAXED }     # = Settings.tempo_index (0 snel, 1 normaal, 2 rustig)

const THINK_FACTOR := [0.55, 1.0, 1.4]   # per Speed: denktijd van bots
const PAUSE_FACTOR := [0.7, 1.0, 1.3]    # per Speed: pauzes na handelingen en bordkaarten
const TANK_MAX := 9.0                    # nooit langer dan dit nadenken (normaal tempo)
const STYLE_FACTOR := [1.15, 0.8, 1.0, 1.0, 0.9, 1.05]   # Bot.Style: CAUTIOUS, AGGRESSIVE, UNPREDICTABLE, CALLER, BLUFFER, SOLID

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
			if (to_call * 3 >= st or to_call > pot) and to_call >= BIG_COST_BB * bb:
				return 2
			return 0 if to_call <= 2 * bb else 1
		"allin":
			# met een paar big blinds over is all-in gaan een gewone keuze, geen groot dilemma
			return 2 if st >= BIG_COST_BB * bb else 1
		"bet", "raise":
			var amt: int = int(choice.get("amount", 0))
			if (amt * 2 >= st or amt > pot + to_call) and amt >= BIG_COST_BB * bb:
				return 2
			return 1
	return 0

const BIG_COST_BB := 10       # pas vanaf zoveel big blinds is een beslissing groot, hoe klein de stack ook is
const TANK_COST_BB := 4       # en voor minder dan dit twijfelt niemand lang

## Wat deze keuze de speler kost (fiches); bij een fold: wat callen had gekost.
static func cost(choice: Dictionary, lg: Dictionary, stack: int) -> int:
	match str(choice.get("action", "fold")):
		"allin": return stack
		"bet", "raise": return int(choice.get("amount", 0))
		"check": return 0
	return int(lg.get("call_amount", lg.get("to_call", 0)))

## Denktijd in seconden. style = Bot.Style (-1 = onbekend), rng = RandomNumberGenerator (eigen rng voor het tempo, niet
## die van de bot, zodat de beslissingen met een vaste seed gelijk blijven). checks_before = hoeveel spelers in deze
## ronde al checkten: een check na een check gaat vlotter (CHECK_STREAK), een rondje checks zeurt dan niet.
static func think_time(choice: Dictionary, lg: Dictionary, pot: int, stack: int, big_blind: int, style: int, rng, speed := Speed.NORMAL, checks_before := 0) -> float:
	var w := weight(choice, lg, pot, stack, big_blind)
	var t: float
	match w:
		0: t = rng.randf_range(0.6, 1.1)
		1: t = rng.randf_range(1.2, 2.4)
		_: t = rng.randf_range(2.2, 4.5)
	if style >= 0 and style < STYLE_FACTOR.size():
		t *= STYLE_FACTOR[style]
		if style == 2:
			t *= rng.randf_range(0.7, 1.35)
	# af en toe tanken (iemand twijfelt lang), vaker bij een grote beslissing
	var tank_p := 0.12 if w == 2 else (0.04 if w == 1 else 0.0)     # een simpele beslissing wordt nooit lang
	if cost(choice, lg, stack) < TANK_COST_BB * maxi(big_blind, 1):
		tank_p = 0.0
	if rng.randf() < tank_p:
		t += rng.randf_range(2.0, 4.0)
	if choice.get("action", "") == "check" and checks_before > 0:
		t *= CHECK_STREAK
	t = clampf(t, MIN_THINK, TANK_MAX)
	return t * think_factor(speed)

const MIN_THINK := 0.5         # nooit korter nadenken (ook niet bij een check na een check)
const CHECK_STREAK := 0.7    # check nadat een ander deze ronde al checkte

## Aantal checks in de huidige inzetronde (sinds de laatste bordkaarten), uit PokerHand.action_log.
static func checks_this_street(action_log: Array) -> int:
	var n := 0
	for k in range(action_log.size() - 1, -1, -1):
		var t: String = action_log[k].get("t", "")
		if t == "street":
			break
		if t == "check":
			n += 1
	return n

## Minimale pauze na een handeling (label lezen, gebaar begint), vóór het wachten op stem en gebaar.
static func action_pause(kind: String, speed := Speed.NORMAL) -> float:
	var t := 0.8
	match kind:
		"post_sb", "post_bb": t = 0.35
		"fold", "check": t = 0.65
		"call": t = 0.8
		"bet", "raise": t = 1.0
		"allin": t = 1.25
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
	return (0.9 if n_cards >= 3 else 0.65) * pause_factor(speed)

## Geschatte duur van de bordmelding voor de LAN-host (kop + ~1,2 s per kaart).
static func board_settle_estimate(n_cards: int, speed := Speed.NORMAL) -> float:
	return (0.8 + 1.2 * n_cards) * pause_factor(speed)

## Hoe lang het spel hooguit op stem en gebaar wacht (daarna gaat het toch verder, zodat niets kan vastlopen).
static func settle_cap(after_board: bool, speed := Speed.NORMAL) -> float:
	return (1.5 if after_board else 1.8) * pause_factor(speed)

# ------------------------------------------------------------------ nooit de mens blokkeren

## Is de mens aan de beurt, dan verschijnt het actiepaneel meteen: het spel wacht dan niet op stemmen, gebaren of de
## dealer van de vorige handeling (die lopen gewoon door). Alleen een heel korte pauze, zodat het label van de vorige
## handeling nog even oplicht vóór het paneel verschijnt.
const HUMAN_NEXT_PAUSE := 0.2

static func human_next_pause(kind: String) -> float:
	return 0.3 if kind.begins_with("post_") else HUMAN_NEXT_PAUSE

## Bordkaarten en daarna meteen de mens: even de kaarten zien landen, niet wachten tot de dealer ze heeft uitgesproken.
static func human_board_pause(n_cards: int) -> float:
	return 0.6 if n_cards >= 3 else 0.4

# ------------------------------------------------------------------ tussen twee handen

## Van de uitslag tot de volgende hand, als deel van de basispauze (hand_pause, gewoon 3 s). De fiches gaan intussen naar de
## winnaar; duurt dat langer, dan wacht het spel daarop. Wie zelf paste heeft de uitslag zo gezien en wacht het kortst.
const GAP_FOLDS := 0.8         # iedereen paste: geen handen om te lezen
const GAP_SHOWDOWN_SMALL := 0.9
const GAP_SAT_OUT := 0.4       # zelf gepast, na de (versnelde) uitbetaling; bij een showdown iets langer
const GAP_SAT_OUT_SHOWDOWN := 0.6

static func hand_gap(base: float, showdown: bool, stakes: float, sat_out: bool) -> float:
	if sat_out:
		return base * (GAP_SAT_OUT_SHOWDOWN if showdown else GAP_SAT_OUT)
	if not showdown:
		return base * GAP_FOLDS
	return base * lerpf(GAP_SHOWDOWN_SMALL, 1.0, clampf(stakes, 0.0, 1.0))

## Na een eigen fold ("After I fold", Settings.after_fold): de rest van de hand gewoon kijken, versneld afspelen of
## meteen doorspoelen naar de volgende hand. Alleen weergave: het model/de host bepaalt wat er gebeurt.
enum AfterFold { WATCH, FAST_FORWARD, SKIP }
const FF_SPEED := 2.5          # fast-forward: alles 2,5x zo snel (denktijd, pauzes, animaties), niet wachten op stemmen
const SKIP_SPEED := 14.0       # doorspoelen: de hand speelt in een flits uit, de uitslag blijft te zien

## Tempofactor voor de weergave. folded = de eigen stoel heeft deze hand gefold; skip = "Skip to next hand" gedrukt.
static func view_mult(after_fold: int, folded: bool, skip := false) -> float:
	if not folded:
		return 1.0
	if skip:
		return SKIP_SPEED
	match after_fold:
		AfterFold.FAST_FORWARD: return FF_SPEED
		AfterFold.SKIP: return SKIP_SPEED
	return 1.0
