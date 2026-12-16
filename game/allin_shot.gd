extends RefCounted
## Kader voor het filmische all-in-shot: voor het gezicht van de speler, met niemand ervoor en met de buren buiten beeld
## of aan de rand. Standpunt, lens en de plek in beeld worden samen gekozen, voor de beeldverhouding van dit scherm: op
## ultrawide is er naast het gezicht veel meer ruimte waar een buur in kan komen. Puur rekenwerk.

const ANGLES: Array[float] = [8.0, -8.0, 16.0, -16.0, 24.0, -24.0, 32.0, -32.0, 40.0, -40.0, 48.0, -48.0, 56.0, -56.0]   # graden naast zijn kijkrichting
const DISTS: Array[float] = [0.60, 0.54]              # afstand tot het gezicht (m): dichtbij met een gewone lens schuiven de buren het beeld uit
const SIZES: Array[float] = [0.64, 0.74, 0.84]                    # zoveel van de beeldhoogte vult zijn hoofd; bepaalt de lens
const SHIFTS: Array[float] = [0.0, 0.2, -0.2, 0.35, -0.35, 0.5, -0.5]  # plek in beeld: 0 = midden, 1 = rechterrand
const HEAD_R := 0.17                    # hoofd met haar
const NEAR := 0.42                      # zo dicht bij de camera geen ander hoofd (m)
const AIM := Vector3(0, -0.02, 0)       # de camera kijkt net onder het midden van het gezicht: kruin in beeld, ruimte voor naam en bedrag

## -> [begin, eind (camera, m), lens (verticale beeldhoek, graden), plek in beeld]. `head`: gezicht, `fwd`: zijn
## kijkrichting (horizontaal), `others`: hoofden van de anderen, ook de dealer en je eigen plek.
static func path(head: Vector3, fwd: Vector3, others: Array, aspect := 16.0 / 9.0) -> Array:
	var best := []
	var best_cost := INF
	for k in DISTS.size():
		for j in ANGLES.size():
			var a := deg_to_rad(ANGLES[j])
			var p1: Vector3 = head + fwd.rotated(Vector3.UP, a) * DISTS[k] + Vector3(0, 0.02, 0)
			var p0: Vector3 = head + fwd.rotated(Vector3.UP, a + signf(a) * 0.08) * (DISTS[k] + 0.06) + Vector3(0, 0.05, 0)
			var base := j * 0.05 + k * 0.08 + 10.0 * (blocked(p1, head, others) + blocked(p0, head, others))
			if base >= best_cost:
				continue
			for z in SIZES.size():
				var t := HEAD_R / (SIZES[z] * DISTS[k])      # tangens van de halve beeldhoek
				for s in SHIFTS.size():
					var cost := base + z * 0.1 + s * 0.06
					for p: Vector3 in [p0, p1]:
						if cost >= best_cost:
							break      # wordt alleen maar duurder: zonder dit kostte het kiezen 10 ms en haperde het begin van het shot
						cost += 3.0 * neighbours(aim(p, head, SHIFTS[s], t * aspect), head, others, t, aspect)
					if cost < best_cost:
						best_cost = cost
						best = [p0, p1, rad_to_deg(2.0 * atan(t)), SHIFTS[s]]
	return best

## Camerastand op `cam` met het gezicht op `shift` (-1..1) van de beeldbreedte. `tan_h`: tangens van de halve beeldbreedte.
static func aim(cam: Vector3, head: Vector3, shift: float, tan_h: float) -> Transform3D:
	var dir := (head + AIM - cam).rotated(Vector3.UP, atan(shift * tan_h))
	return Transform3D(Basis.looking_at(dir, Vector3.UP), cam)

## Beeldvlak dat anderen innemen, opgeteld, ten opzichte van het hoofd van de speler zelf (0 = niemand in beeld). Hun
## schouders tellen half mee.
static func neighbours(cam: Transform3D, head: Vector3, others: Array, tan_v: float, aspect: float) -> float:
	var inv := cam.affine_inverse()
	var me := _seen(inv * head, HEAD_R, tan_v, aspect)
	var out := 0.0
	for o: Vector3 in others:
		out += _seen(inv * o, HEAD_R + 0.08, tan_v, aspect) + 0.5 * _seen(inv * (o + Vector3(0, -0.36, 0)), 0.22, tan_v, aspect)
	return out / maxf(me, 1e-4)

## Deel van het beeld dat een bol (m) inneemt, voor zover hij binnen beeld valt.
static func seen(cam: Transform3D, at: Vector3, radius: float, tan_v: float, aspect: float) -> float:
	return _seen(cam.affine_inverse() * at, radius, tan_v, aspect)

## Zoals seen, met het punt al in cameracoördinaten.
static func _seen(q: Vector3, radius: float, tan_v: float, aspect: float) -> float:
	if q.z > -0.05:
		return 0.0
	var r := radius / (-q.z * tan_v)
	var c := Vector2(q.x, q.y) / (-q.z * tan_v)
	var w := minf(c.x + r, aspect) - maxf(c.x - r, -aspect)
	var h := minf(c.y + r, 1.0) - maxf(c.y - r, -1.0)
	return maxf(w, 0.0) * maxf(h, 0.0) / (4.0 * aspect)

## Hoeveel er in de weg zit tussen `cam` en `head` (0 = vrij zicht).
static func blocked(cam: Vector3, head: Vector3, others: Array) -> float:
	var d := head - cam
	var out := 0.0
	for o: Vector3 in others:
		var rel := o - cam
		var w := rel.dot(d) / d.length_squared()
		if rel.length() < NEAR:
			out += 1.0 - rel.length() / NEAR
		if w > 0.0 and w < 0.95:
			out += maxf(0.0, 1.0 - (rel - d * w).length() / (HEAD_R + 0.13 * w))
	return out
