extends RefCounted
## Rustig basisbeeld van de stoelcamera: waar de tegenstanders zitten en hoe ver en breed de camera staat, zodat bij 2 t/m
## 6 spelers iedereen met zijn gezicht in hetzelfde stilstaande beeld past (16:9 en ultrawide). Puur rekenwerk.

enum { CALM, FOLLOW, OFF }       # Settings.turn_camera

## Afstand (m, langs de stoelboog) tussen de tegenstanders onderling en met de dealer. Ze zitten als groep tegenover de
## speler in plaats van gelijk verdeeld over de hele tafel: dan zit niemand naast de camera met zijn rug of arm in beeld.
static func gap(players: int) -> float:
	match clampi(players, 2, 6):
		2, 3: return 1.0
		4, 5: return 0.82
		_: return 0.68

## Extra ruimte (m) voor de buitenste van drie buren op rij: die zit het dichtst bij de camera en zou anders voor de
## volgende zitten.
const OUTER_EXTRA := 0.25
## En zijn twee buren schuiven elk zoveel (m) op naar de dealer: opschuiven naar de camera toe helpt de buitenste niet (daar
## loopt de boog bijna recht op de camera af), opschuiven van de ander wel. Zo blijft het gezicht van zijn buurman vrij.
const INNER_LESS := 0.065

## Booglengte (m) van de dealer tot de k-de buur aan een kant met `side` spelers.
static func arc_of(k: int, side: int, gap_m: float) -> float:
	if side < 3:
		return gap_m * k
	return gap_m * k + OUTER_EXTRA if k >= 3 else (gap_m - INNER_LESS) * k

## Rustige stoelcamera (review VT-117): de camera staat iets verder naar achteren en hoger, met een kleinere beeldhoek.
## De terugschuif in TableView._seat_dolly volgt de beeldhoek (t.o.v. SEAT_CAM_FOV 54°), zodat het bord even groot blijft
## en de dichtstbijzijnde buur minder gewicht krijgt. Zie `comfort_check` voor de rekening.
static func lens(players: int) -> float:
	match clampi(players, 2, 6):
		2, 3: return 54.0
		4, 5: return 49.0
		_: return 51.0

## Terugschuif (m) die TableView._seat_dolly voor deze beeldhoek geeft (zelfde formule als daar, met een globale afstand
## van de stoelcamera tot de overkant). Puur voor uitleg en tests.
const REF_DIST := 2.6
static func comfortable_back(players: int) -> float:
	var t := tan(deg_to_rad(54.0) * 0.5)
	var t2 := tan(deg_to_rad(lens(players)) * 0.5)
	return 0.16 + maxf(0.0, REF_DIST * (t / maxf(t2, 0.01) - 1.0))

const FIT_EDGE := 0.80           # hoofd en schouders blijven binnen dit deel van de halve beeldbreedte (ruimte aan de rand)
const FIT_MAX := 1.65            # nooit verder dan dit naar achteren (m)

## Kleinste extra terugschuif (m) langs `back_dir` waarbij alle `heads` binnen beeld vallen. `eye`: camera zonder die
## schuif, `tan_h`: tangens van de halve horizontale beeldhoek.
static func fit_back(heads: Array, eye: Vector3, back_dir: Vector3, tan_h: float, edge := FIT_EDGE) -> float:
	var right := Vector3.UP.cross(back_dir).normalized()
	var back := 0.0
	for h: Vector3 in heads:
		var d := eye - h
		# |zijwaarts| <= edge * tan_h * (diepte + back)
		back = maxf(back, absf(d.dot(right)) / maxf(edge * tan_h, 0.01) - d.dot(back_dir))
	return minf(back, FIT_MAX)

## Bij meer spelers staat de camera iets verder weg: de bordkaarten groeien mee, zodat ze even goed te lezen blijven.
static func board_scale(players: int) -> float:
	# review VT-029: de bordkaarten waren op 1080p te klein; ~26% groter, met dezelfde verhouding per aantal spelers
	# review VT-117: met de kleinere beeldhoek (lens) staat de camera verder terug; de kaarten groeien mee zodat het bord
	# op het scherm even groot blijft (factor = oude tan(hoek/2) / nieuwe, zie tests/test_arrival_review.gd)
	# PKR-tafel (1,65 x 1,30 m): iets kleinere schaal zodat vijf bordkaarten op het 1,65 m blad passen, nog steeds
	# >= 1,25x de oude schaal (test_review_kaarten3d) en groeiend met het aantal spelers.
	match clampi(players, 2, 6):
		2, 3: return 1.95
		4, 5: return 2.25
		_: return 2.45

## Hoe ver een speler hooguit voorover buigt om ergens bij te kunnen (rad). De stoelen het dichtst bij de camera buigen
## minder diep: anders hangt hun hoofd voor dat van de buurman.
static func reach_max(players: int, seat: int) -> float:
	return 0.22 if players >= 5 and (seat == 1 or seat == players - 1) else 0.6

## All-in-runout: dichtste camerastand (kijkrichting `dir` vast) waarbij alle `points` (de hoeken van het bord en de open
## handen) binnen `safe` vallen: het stuk beeld (-1..1, y omhoog) dat vrij is van de potbalk en het eigen kaartpaneel.
## `tan_v`: tangens van de halve verticale beeldhoek. -> plek van de camera
static func fit_points(points: Array, dir: Vector3, tan_v: float, aspect: float, safe: Rect2, near: float) -> Vector3:
	var b := Basis.looking_at(dir, Vector3.UP)
	var tan_h := tan_v * aspect
	# per beeldrand: de camera moet aan de goede kant van het vlak door elk punt blijven; x en y delen de diepte
	var d := near
	var at := Vector3.ZERO
	var mid := Vector3.ZERO
	for p: Vector3 in points:
		mid += p / points.size()
	at = mid - dir.normalized() * 3.0
	for k in 24:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p: Vector3 in points:
			var q := b.inverse() * (p - at)
			var z := maxf(-q.z, 0.05)
			var n := Vector2(q.x / (z * tan_h), q.y / (z * tan_v))
			lo = lo.min(n)
			hi = hi.max(n)
		d = maxf(0.05, (mid - at).dot(dir.normalized()))
		var off := (lo + hi) * 0.5 - safe.get_center()
		var big := maxf((hi.x - lo.x) / safe.size.x, (hi.y - lo.y) / safe.size.y)
		at += b.x * off.x * tan_h * d + b.y * off.y * tan_v * d
		at -= dir.normalized() * (maxf(d * big, near) - d)
	return at

# ---- PKR-cameramodi: orbit en compass-standpunten (puur rekenwerk, zodat ze te testen zijn zonder venster)

const ORBIT_PITCH_MIN := 8.0     # graden omlaag vanaf de horizon
const ORBIT_PITCH_MAX := 65.0
const ORBIT_DIST_MIN := 2.0      # meter tot tafelcentrum
const ORBIT_DIST_MAX := 6.5
const ORBIT_REST_PITCH := 34.0
const ORBIT_REST_DIST := 4.2
const ORBIT_REST_YAW := 0.0      # vanaf de zuidkant (achter de eigen stoel)
const COMPASS_EYE_Y := 1.25      # ooghoogte (m)
const COMPASS_PITCH := 18.0      # graden omlaag
const COMPASS_BACK := 0.75       # hoe ver (m) buiten de tafelrand het standpunt staat
const CAM_LENS := 54.0           # verticale beeldhoek bij 16:9 (first person, compass, orbit)

static func clamp_orbit_pitch(deg: float) -> float:
	return clampf(deg, ORBIT_PITCH_MIN, ORBIT_PITCH_MAX)

static func clamp_orbit_dist(metres: float) -> float:
	return clampf(metres, ORBIT_DIST_MIN, ORBIT_DIST_MAX)

## Orbit-camera rond het tafelcentrum `center`: yaw (rad) draait om de verticale as, pitch (graden) omlaag.
## -> [positie, kijkpunt].
static func orbit_look(center: Vector3, yaw: float, pitch_deg: float, dist: float) -> Array:
	var p := clamp_orbit_pitch(pitch_deg)
	var d := clamp_orbit_dist(dist)
	var cp := cos(deg_to_rad(p))
	var pos := center + Vector3(sin(yaw) * cp * d, sin(deg_to_rad(p)) * d, cos(yaw) * cp * d)
	return [pos, center]

## Compass-standpunt rond de tafel: `dir` = (x, z)-richting van tafelcentrum naar het standpunt (genormaliseerd,
## bv. (0, 1) = zuid). Staat `COMPASS_BACK` buiten de rand, op ooghoogte, kijkt met `COMPASS_PITCH` omlaag naar het
## midden. -> [positie, kijkpunt].
static func compass_look(dir: Vector2, a: float, b: float, rail: float) -> Array:
	var u := dir.normalized()
	var rx := a + rail + COMPASS_BACK
	var rz := b + rail + COMPASS_BACK
	var t := 1.0 / sqrt(pow(u.x / rx, 2.0) + pow(u.y / rz, 2.0))
	var pos := Vector3(u.x * t, COMPASS_EYE_Y, u.y * t)
	var look := pos + Vector3(-u.x, 0.0, -u.y) * (COMPASS_EYE_Y - 0.70) / tan(deg_to_rad(COMPASS_PITCH)) + Vector3(0.0, -0.70 + 0.70, 0.0)
	look.y = 0.70
	return [pos, look]

## Overview-stand (PKR-look, zoals referentie u8): hoger/schuin overzicht op ~35 graden omlaag, zodat de hele tafel
## met alle stoelen, het terras, de balustrade, het zwembad en de zee in beeld komen in plaats van een steile top-down.
## Hoogte 2,90 m, pitch 35 gr omlaag, kijkpunt (0; 0,70; -0,04): 3,14 m horizontaal achter het kijkpunt (z = 3,10),
## afstand 3,84 m.
## -> [positie, kijkpunt].
const OVERVIEW_HEIGHT := 2.90
const OVERVIEW_PITCH := 35.0
const OVERVIEW_CENTER := Vector3(0.0, 0.70, -0.04)
static func overview_look(a: float, b: float, players: int) -> Array:
	var target := OVERVIEW_CENTER
	var h := OVERVIEW_HEIGHT
	var horiz := (h - target.y) / tan(deg_to_rad(OVERVIEW_PITCH))
	# kleinere bezetting: iets dichterbij langs dezelfde kijkhoek, zodat de groep het beeld vult
	var k := lerpf(0.86, 1.0, clampf((float(players) - 2.0) / 4.0, 0.0, 1.0))
	var pos := target + Vector3(0.0, h - target.y, horiz * k)
	return [pos, target]

const NUDGE := 0.06              # Calm: een duwtje van dit deel van de hoek naar de speler ...
const NUDGE_MAX := 0.026         # ... tot hooguit 1,5 graad
const NUDGE_SPEED := 0.05        # en nooit sneller dan 3 graden per seconde
static func nudge(angle: float) -> float:
	return clampf(angle * NUDGE, -NUDGE_MAX, NUDGE_MAX)
