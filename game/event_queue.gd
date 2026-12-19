extends RefCounted
## Gebeurteniswachtrij tussen spellogica en presentatie (PKR, CLD-010 / C-08). Puur, los testbaar.
##
## HUD/log gaan direct (kinds in DIRECT_KINDS worden niet in de rij gezet; de aanroeper toont ze meteen).
## Animatie/camera/audio lopen via de rij, elk met een nominale duur. Regels:
##   - achterstand (som van wat er nog in de rij staat) > 1,5 s  -> 2x tempo;
##   - achterstand > 4 s                                         -> spring naar de eindtoestand (rij leegmaken,
##     elke overgeslagen gebeurtenis krijgt een "skip"-record en roept optioneel zijn `end`-callable aan);
##   - eigen beurt wacht nooit: `begin_own_turn()` / `push_urgent()` breken de rij direct af (alles overgeslagen),
##     zodat de actiebalk en time-out-API binnen een frame (< 100 ms) beschikbaar zijn.
##
## Een gebeurtenis is een Dictionary: {"name": String, "dur": float (nominaal, s), "kind": String (anim|camera|audio|
## hud|log|direct), "priority": bool (optioneel), "data": Variant (optioneel), "end": Callable (optioneel)}.
## `tick(dt)` geeft een lijst records terug: {"phase": "start"|"done"|"skip"|"jump"|"urgent", "event": Dictionary,
## "at": float}. De aanroeper (controller/game/view) voert de presentatie uit en kan `end` toepassen bij een sprong.

const RUSH_AT := 1.5
const JUMP_AT := 4.0
const RUSH_SPEED := 2.0
const DIRECT_KINDS := ["hud", "log", "chat", "direct"]
const PRIORITY_KINDS := ["turn", "own", "ui"]

var _items: Array = []              # wachtrij; _items[0] is de lopende gebeurtenis ({ev, elapsed, started})
var _pending: Array = []            # records die bij de volgende tick alsnog gemeld worden (bv. door urgent)

## Aantal gebeurtenissen in de rij (lopende + wachtende).
func size() -> int:
	return _items.size()

func is_empty() -> bool:
	return _items.is_empty()

func busy() -> bool:
	return not _items.is_empty()

## Achterstand in seconden: wat er nog aan nominale duur in de rij staat (lopende rest + wachtende).
func backlog() -> float:
	var t := 0.0
	for i in _items.size():
		var it: Dictionary = _items[i]
		var dur := float(it["ev"].get("dur", 0.0))
		t += maxf(dur - float(it.get("elapsed", 0.0)), 0.0)
	return t

## Huidige afspeelfactor: 2x bij achterstand > 1,5 s, anders 1x.
func rate() -> float:
	return RUSH_SPEED if backlog() > RUSH_AT else 1.0

## Moet er vanwege achterstand versneld (en dus geluid overgeslagen) worden?
func should_rush() -> bool:
	return backlog() > RUSH_AT

## Is de achterstand zo groot dat we naar de eindtoestand springen?
func should_jump() -> bool:
	return backlog() > JUMP_AT

## Naam van de lopende gebeurtenis ("" als de rij leeg is).
func current_name() -> String:
	if _items.is_empty():
		return ""
	return str(_items[0]["ev"].get("name", ""))

func kinds() -> Array:
	var out: Array = []
	for it in _items:
		out.append(str(it["ev"].get("kind", "anim")))
	return out

## Zet een gebeurtenis in de rij. Directe soorten (hud/log/chat/direct) komen er niet in: return "direct".
## Anders "queued".
func enqueue(ev: Dictionary) -> String:
	if DIRECT_KINDS.has(str(ev.get("kind", "anim"))):
		return "direct"
	_items.append({"ev": ev, "elapsed": 0.0, "started": false})
	return "queued"

## Eigen beurt / urgente gebeurtenis: gaat voor alles. Bestaande rij wordt overgeslagen (eindtoestand) en de
## urgente gebeurtenis staat daarna vooraan. Een lopende of wachtende presentatie houdt de eigen beurt nooit op.
func push_urgent(ev: Dictionary, with_self := true) -> String:
	if DIRECT_KINDS.has(str(ev.get("kind", "anim"))):
		return "direct"
	if with_self:
		_skip_all("urgent")
		_items.append({"ev": ev, "elapsed": 0.0, "started": false})
	else:
		_skip_all("urgent", ev)
	return "queued"

## Begin van de eigen beurt: alles wat nog in de rij staat vervalt meteen (eindtoestand). Geeft de overgeslagen
## records terug (ook via de volgende tick gemeld).
func begin_own_turn(ev: Dictionary = {}) -> Array:
	var skipped := _skip_all("urgent", ev)
	return skipped

## Einde van de eigen beurt (alleen administratief; de rij is bij begin al leeg).
func end_own_turn() -> void:
	pass

func _skip_all(phase: String, extra_event: Dictionary = {}) -> Array:
	var out: Array = []
	while not _items.is_empty():
		var it: Dictionary = _items.pop_front()
		var ev: Dictionary = it["ev"]
		_apply_end(ev)
		var rec := {"phase": phase, "event": ev, "at": float(it.get("elapsed", 0.0))}
		out.append(rec)
		_pending.append(rec)
	if not extra_event.is_empty():
		var rec2 := {"phase": phase, "event": extra_event, "at": 0.0}
		out.append(rec2)
		_pending.append(rec2)
	return out

## Sprong naar de eindtoestand (bij > 4 s achterstand): alle gebeurtenissen overslaan, `end` toepassen.
func jump_to_end() -> Array:
	var out: Array = []
	while not _items.is_empty():
		var it: Dictionary = _items.pop_front()
		_apply_end(it["ev"])
		out.append({"phase": "skip", "event": it["ev"], "at": float(it.get("elapsed", 0.0))})
	if not out.is_empty():
		out.append({"phase": "jump", "event": out.back()["event"], "at": 0.0})
	_pending.append_array(out)
	return out

func _apply_end(ev: Dictionary) -> void:
	var end = ev.get("end")
	if end is Callable and end.is_valid():
		end.call()

## Laat de rij `dt` seconden lopen. Geeft de records (start/done/skip/jump) die in deze stap gebeurden.
func tick(dt: float) -> Array:
	var out: Array = []
	if not _pending.is_empty():
		out.append_array(_pending)
		_pending.clear()
	if _items.is_empty():
		return out
	if should_jump():
		out.append_array(jump_to_end())
		return out
	var speed := rate()
	var left := maxf(dt, 0.0) * speed
	# meerdere korte gebeurtenissen kunnen in één tick passeren
	var guard := 0
	while not _items.is_empty() and guard < 256:
		guard += 1
		if should_jump():
			out.append_array(jump_to_end())
			break
		var it: Dictionary = _items[0]
		var ev: Dictionary = it["ev"]
		if not bool(it["started"]):
			it["started"] = true
			out.append({"phase": "start", "event": ev, "at": 0.0})
		var dur := maxf(float(ev.get("dur", 0.0)), 0.0)
		var elapsed := float(it["elapsed"]) + left
		if dur <= 0.0 or elapsed >= dur - 0.000001:
			left = maxf(elapsed - dur, 0.0) / maxf(speed, 0.001)
			_items.pop_front()
			out.append({"phase": "done", "event": ev, "at": dur})
			if left <= 0.0:
				break
		else:
			it["elapsed"] = elapsed
			break
	return out

## Leegmaken zonder records (bv. bij afsluiten van de tafel).
func clear() -> void:
	while not _items.is_empty():
		_apply_end(_items.pop_front()["ev"])
	_pending.clear()
