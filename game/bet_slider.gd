extends RefCounted
## Inzetschuif: een zinnig beginbedrag, fijn te doseren bij kleine bedragen, ronde stappen, muiswiel per big blind en een
## bedrag intypen. Puur rekenwerk (geen scene), zodat het te testen is. Bedragen zijn "raise to" / "bet to".

const RESOLUTION := 1000        # de schuif loopt van 0 tot RESOLUTION
const POWER := 2.0              # kromming: de eerste helft van de schuif bestrijkt de kleine bedragen

## Stapgrootte voor ronde bedragen bij dit bedrag.
static func nice_step(amount: int, bb: int) -> int:
	var b := maxi(bb, 2)
	if amount < 4 * b:
		return maxi(b / 2, 1)
	if amount < 20 * b:
		return b
	if amount < 100 * b:
		return 5 * b
	return 10 * b

## Schuifstand t (0..1) naar bedrag: begint bij `lo`, eindigt precies op `hi`, ertussen op ronde bedragen.
static func amount_for(t: float, lo: int, hi: int, bb: int) -> int:
	if hi <= lo:
		return lo
	if t <= 0.0:
		return lo
	if t >= 1.0:
		return hi
	var raw := float(lo) + float(hi - lo) * pow(t, POWER)
	var step := nice_step(int(raw), bb)
	var r := int(round(raw / float(step))) * step
	return clampi(r, lo, hi)

## Bedrag naar schuifstand (0..1), het omgekeerde van amount_for().
static func t_for(amount: int, lo: int, hi: int) -> float:
	if hi <= lo:
		return 0.0
	return pow(clampf(float(amount - lo) / float(hi - lo), 0.0, 1.0), 1.0 / POWER)

## Een pot-grote (frac = 1) of halve-pot (0.5) inzet volgens de pokerregels: de pot telt alles wat er al ligt
## (`pot_total`, inclusief de inzetten van deze ronde) plus wat jij moet bijleggen (`to_call`). Het totaal van de eigen
## inzet wordt dan `current_bet` plus dat bedrag. Zonder inzet (current_bet 0) is dit "bet pot" / "bet half pot".
static func pot_to(frac: float, current_bet: int, pot_total: int, to_call: int, lo: int, hi: int) -> int:
	var to := current_bet + int(round(frac * float(pot_total + to_call)))
	return clampi(to, lo, maxi(hi, lo))

## Beginbedrag van de schuif: ongeveer een halve pot, op een ronde stap, nooit onder het minimum.
static func start_amount(lo: int, hi: int, current_bet: int, pot_total: int, to_call: int, bb: int) -> int:
	var half := pot_to(0.5, current_bet, pot_total, to_call, lo, hi)
	var step := nice_step(half, bb)
	var r := int(round(float(half) / float(step))) * step
	return clampi(r, lo, maxi(hi, lo))

## Muiswiel: één big blind per tik, op een veelvoud van de big blind (omhoog = groter).
static func wheel(amount: int, dir: int, bb: int, lo: int, hi: int) -> int:
	var b := maxi(bb, 1)
	var r := amount
	if dir > 0:
		r = (amount / b + 1) * b
	elif dir < 0:
		r = ((amount - 1) / b) * b if amount > b else 0
	return clampi(r, lo, maxi(hi, lo))

## Ingetypt bedrag ("1,250" of "1250") naar een bedrag binnen het toegestane bereik; -1 als er geen getal staat.
static func parse_text(text: String, lo: int, hi: int) -> int:
	var digits := ""
	for ch in text:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits == "":
		return -1
	if digits.length() > 15:
		return maxi(hi, lo)
	return clampi(int(digits), lo, maxi(hi, lo))
