extends RefCounted
## Tempo-afspraken voor het aanschuiven en voor het einde van een hand (review VT-119/120), los van de scene zodat ze
## zonder tafel te testen zijn.
##   after_fold: na een eigen fold blijft kijken ("Watch") de standaard in de sociale stand (Game speed Relaxed) en op
##               LAN, waar de echte tafel gewoon doorloopt. Wie sneller wil, kiest het in Settings of drukt op
##               doorspoelen (tijdelijke knop/toets).
##   hand_pause: een korte adempauze tussen twee handen in het rustige tempo (kaartspel terug, button doorschuiven);
##               in het snelle tempo of met snelle animaties is die er niet.

const Pacing = preload("res://core/pacing.gd")

## Effectieve "After I fold"-stand. `override` = --after-fold (>= 0 wint, voor tests); anders de instelling, met de
## sociale stand en LAN als "Watch" als de speler niet zelf iets anders koos dan de oude standaard (Fast-forward).
static func after_fold_effective(override: int, setting: int, tempo_index: int, network: bool) -> int:
	if override >= 0:
		return override
	if network and setting == Pacing.AfterFold.FAST_FORWARD:
		return Pacing.AfterFold.WATCH
	if tempo_index >= Pacing.Speed.RELAXED and setting == Pacing.AfterFold.FAST_FORWARD:
		return Pacing.AfterFold.WATCH
	return setting

const HAND_PAUSE_BASE := 3.0        # zoals TableController.hand_pause
const BREATH_RELAXED := 1.4         # extra seconden tussen twee handen in het rustige tempo
const BREATH_NORMAL := 0.6          # en een klein beetje in het gewone tempo

## Basispauze tussen twee handen (s). Snel/--fast/snelle animaties houden de oude, korte pauze (snelle route).
static func hand_pause(tempo_index: int, fast_anim: bool, fast: bool) -> float:
	if fast or fast_anim or tempo_index <= Pacing.Speed.FAST:
		return HAND_PAUSE_BASE
	return HAND_PAUSE_BASE + (BREATH_RELAXED if tempo_index >= Pacing.Speed.RELAXED else BREATH_NORMAL)

## Hoeveel seconden van de pauze tussen handen een adempauze is (informatief, voor log/tests).
static func breath_seconds(tempo_index: int, fast_anim: bool, fast: bool) -> float:
	return hand_pause(tempo_index, fast_anim, fast) - HAND_PAUSE_BASE
