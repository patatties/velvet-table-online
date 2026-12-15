extends RefCounted
## Camerastandpunt voor het filmische all-in-shot: recht voor het gezicht van de speler, met niemand ervoor.

const ANGLES: Array[float] = [8.0, -8.0, 17.0, -17.0, 26.0, -26.0, 38.0, -38.0, 50.0, -50.0]   # graden naast zijn kijkrichting
const DISTS: Array[float] = [0.84, 0.76, 0.95]        # afstand tot het gezicht (m)
const HEAD_R := 0.17                    # hoofd met haar
const NEAR := 0.42                      # zo dicht bij de camera geen ander hoofd (m)

## -> [begin, eind] (camera, m). `head`: gezicht, `fwd`: zijn kijkrichting (horizontaal), `others`: hoofden van de anderen,
## ook de dealer en je eigen plek.
static func path(head: Vector3, fwd: Vector3, others: Array) -> Array:
	var best := []
	var best_cost := INF
	for k in DISTS.size():
		for j in ANGLES.size():
			var a := deg_to_rad(ANGLES[j])
			var p1: Vector3 = head + fwd.rotated(Vector3.UP, a) * DISTS[k] + Vector3(0, 0.02, 0)
			var p0: Vector3 = head + fwd.rotated(Vector3.UP, a + signf(a) * 0.16) * (DISTS[k] + 0.12) + Vector3(0, 0.10, 0)
			var cost := j * 0.1 + k * 0.15 + 10.0 * (blocked(p1, head, others) + blocked(p0, head, others)) + 4.0 * (crowd(p1, head, others) + crowd(p0, head, others))
			if cost < best_cost:
				best_cost = cost
				best = [p0, p1]
	return best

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

## Hoe groot anderen in beeld staan ten opzichte van de speler zelf (0 = niemand dichterbij dan hij).
static func crowd(cam: Vector3, head: Vector3, others: Array) -> float:
	var d := head - cam
	var out := 0.0
	for o: Vector3 in others:
		var rel := o - cam
		if rel.angle_to(d) < deg_to_rad(44.0):
			out += maxf(0.0, 1.3 - rel.length() / d.length())
	return out
