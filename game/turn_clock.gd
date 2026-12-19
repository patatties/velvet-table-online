extends RefCounted
## Beurtklok met tijdbank (PKR, CLD-005 / C-03). Puur rekenwerk, los testbaar.
##
## Beurt: `base` seconden (standaard 20, configureerbaar via TableController.turn_time / --turn-time).
## Tijdbank: start 30 s, +5 s per 10 gespeelde handen, max 60 s. De bank is een reserve: zodra de basisbeurt
## op is, loopt de klok door op de bank (`in_bank()`). De beurt eindigt pas als basis EN bank op zijn.
## In de laatste 5 seconden van de totale resterende tijd klinkt `time_warn` (bij 5 s) en daarna `time_tick`
## bij 4, 3, 2 en 1 s (bestaande klok-tikken; bij een beurt korter dan 6 s geen tikken, zoals de oude lead-regel).
## Time-out: de controller vertaalt dit naar check als dat kan, anders fold. Twee time-outs op rij zetten de
## speler automatisch op Away / SAT OUT (`record_timeout()` geeft true).

const BASE_DEFAULT := 20.0
const BANK_START := 30.0
const BANK_STEP := 5.0
const BANK_EVERY_HANDS := 10
const BANK_MAX := 60.0
const WARN_LEAD := 5.0
const MIN_CUE_TURN := 6.0
const TIMEOUTS_TO_AWAY := 2
const CUE_WARN := "time_warn"
const CUE_TICK := "time_tick"

var base := BASE_DEFAULT            # basisbeurt in seconden
var bank := BANK_START             # beschikbare tijdbank (seconden)
var hands_played := 0
var timeouts_streak := 0
var away := false

var _active := false
var _total := 0.0
var _elapsed := 0.0
var _base_left := 0.0
var _bank_left := 0.0
var _cues: Array = []              # [{at, ev}] in seconden sinds begin
var _cue_i := 0
var _timed_out := false

## Tijdbank na `hands` gespeelde handen: 30 + 5 per 10 handen, max 60.
static func bank_cap(hands: int) -> float:
	return minf(BANK_MAX, BANK_START + BANK_STEP * float(maxi(hands, 0) / BANK_EVERY_HANDS))

## Totale beurtduur (basis + bank) voor een gegeven basis en banksaldo.
static func total_seconds(turn_base: float, bank_seconds: float) -> float:
	return maxf(turn_base, 0.0) + maxf(bank_seconds, 0.0)

## Momenten (seconden sinds begin) waarop de waarschuwing en tikken klinken. Bij een korte beurt (< 6 s)
## geen tikken; de waarschuwing staat dan op de helft (bestaande `lead = min(5, secs * 0.5)`-regel).
static func cue_plan(secs: float) -> Array:
	if secs < MIN_CUE_TURN:
		return []
	var lead := minf(WARN_LEAD, secs * 0.5)
	var out: Array = [{"at": secs - lead, "ev": CUE_WARN}]
	for k in [4, 3, 2, 1]:
		if float(k) < lead:
			out.append({"at": secs - float(k), "ev": CUE_TICK})
	return out

func reset_session() -> void:
	base = BASE_DEFAULT
	bank = BANK_START
	hands_played = 0
	timeouts_streak = 0
	away = false
	stop()

func stop() -> void:
	_active = false
	_base_left = 0.0
	_bank_left = 0.0
	_cues = []
	_cue_i = 0

## Start een beurt. `base_override` > 0 gebruikt die basisbeurt (bv. de controller-instelling); anders `base`.
## Geeft de totale tijd (basis + bank) terug.
func begin(base_override := -1.0) -> float:
	if base_override > 0.0:
		base = base_override
	_active = true
	_elapsed = 0.0
	_timed_out = false
	_base_left = base
	_bank_left = bank
	_total = base + bank
	_cues = cue_plan(_total)
	_cue_i = 0
	return _total

func active() -> bool:
	return _active

func timed_out() -> bool:
	return _timed_out

func total() -> float:
	return _total

func elapsed() -> float:
	return _elapsed

func remaining() -> float:
	if not _active:
		return maxf(_base_left + _bank_left, 0.0)
	return maxf(_total - _elapsed, 0.0)

func base_left() -> float:
	return _base_left

func bank_left() -> float:
	return _bank_left

func bank_available() -> float:
	return bank

func transforms_remaining() -> float:
	return _base_left

## Loopt de klok nu op de tijdbank (basisbeurt op, bank nog niet op)?
func in_bank() -> bool:
	return _active and _base_left <= 0.0 and _bank_left > 0.0

## Een stap van `dt` seconden. Geeft de stand na de stap en de tikken/waarschuwing die in deze stap vielen.
## `timed_out` is true zodra basis + bank op zijn; de klok staat dan stil.
func tick(dt: float) -> Dictionary:
	var fired: Array = []
	if not _active:
		return {"remaining": remaining(), "base_left": _base_left, "bank_left": _bank_left, "in_bank": false,
			"cues": fired, "timed_out": _timed_out}
	var prev := _elapsed
	_elapsed = minf(_total, _elapsed + maxf(dt, 0.0))
	_base_left = maxf(base - _elapsed, 0.0)
	_bank_left = maxf(_total - _elapsed - _base_left, 0.0)
	while _cue_i < _cues.size() and float(_cues[_cue_i]["at"]) <= _elapsed + 0.000001:
		if float(_cues[_cue_i]["at"]) > prev + 0.000001 or prev <= 0.0:
			fired.append(_cues[_cue_i]["ev"])
		_cue_i += 1
	if _total <= 0.0 or _elapsed >= _total - 0.000001:
		_elapsed = _total
		_base_left = 0.0
		_bank_left = 0.0
		_active = false
		_timed_out = true
	return {"remaining": maxf(_total - _elapsed, 0.0), "base_left": _base_left, "bank_left": _bank_left,
		"in_bank": _elapsed >= base and _elapsed < _total, "cues": fired, "timed_out": _timed_out}

## De speler heeft gehandeld: de reeks time-outs op rij is verbroken.
func record_action() -> void:
	timeouts_streak = 0

## Een time-out: telt op rij. Geeft true als de speler nu automatisch Away / SAT OUT gaat (2 op rij).
func record_timeout() -> bool:
	timeouts_streak += 1
	if timeouts_streak >= TIMEOUTS_TO_AWAY:
		away = true
		return true
	return false

## Een hand is gespeeld: bij elke 10 handen groeit de bank met 5 s, tot de bovengrens van 60 s.
func note_hand_played(count := 1) -> void:
	var old := hands_played
	hands_played += maxi(count, 0)
	var steps := hands_played / BANK_EVERY_HANDS - old / BANK_EVERY_HANDS
	if steps > 0:
		bank = minf(BANK_MAX, bank + BANK_STEP * float(steps))

func set_away(v: bool) -> void:
	away = v
	if not v:
		timeouts_streak = 0

## BANK: ververst de bank naar de bovengrens bij een handenstand (voor tests/herstel).
func sync_bank_to_hands() -> void:
	bank = bank_cap(hands_played)
