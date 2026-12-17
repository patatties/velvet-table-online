extends RefCounted
## Wat een speler echt WINT bij de uitslag, los van een teruggegeven inzet.
## Een niet-gecallde inzet (de pot met maar een gerechtigde) komt terug bij zijn eigenaar: dat telt mee in `payouts`
## (de stack), maar is geen winst: geen "wins", geen gloed, geen handnaam als winnaar. `refunds` houdt dat apart bij.

## Per stoel wat er teruggegeven wordt ([0, 0, ...] als het resultaat dat niet kent, bv. een oude host).
static func refunds(result: Dictionary) -> Array:
	var payouts: Array = result.get("payouts", [])
	var r: Array = result.get("refunds", [])
	var out: Array = []
	for i in payouts.size():
		out.append(int(r[i]) if i < r.size() else 0)
	return out

## Per stoel wat er echt gewonnen is: payouts min wat er teruggegeven is.
static func won(result: Dictionary) -> Array:
	var payouts: Array = result.get("payouts", [])
	var r := refunds(result)
	var out: Array = []
	for i in payouts.size():
		out.append(maxi(0, int(payouts[i]) - r[i]))
	return out

## Per stoel wat de hand netto opleverde (uitbetaling min wat die stoel in de hand legde). Leeg als het resultaat die
## informatie niet heeft (bv. een LAN-client die alleen payouts en refunds kent).
static func net(result: Dictionary) -> Array:
	var n: Array = result.get("net", [])
	var payouts: Array = result.get("payouts", [])
	return n if n.size() == payouts.size() else []

## Stoelen die echt gewonnen hebben (laagste stoelnummer eerst).
static func winners(result: Dictionary) -> Array:
	var w := won(result)
	var out: Array = []
	for i in w.size():
		if w[i] > 0:
			out.append(i)
	return out

## Refunds per stoel uit de potten (pot met een gerechtigde en meer dan een pot = teruggave).
static func refunds_from_pots(pots: Array, n: int) -> Array:
	var out: Array = []
	out.resize(n)
	out.fill(0)
	for p in pots:
		if p.get("refund", false):
			var w: Array = p.get("winners", [])
			if w.size() == 1:
				out[int(w[0])] += int(p.get("amount", 0))
	return out
