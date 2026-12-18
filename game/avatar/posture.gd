extends RefCounted
## Zithoudingen van de speler (review VT-121 t/m VT-130): niet meer alleen een stemming die de romp een beetje
## voorover of achterover duwt, maar drie duidelijke, langdurige silhouetten:
##   recline   - bekken achter in de stoel, schouderbladen tegen de rugleuning, één onderarm laag op de rand;
##   social    - los op één arm: één onderarm schuin over de rand, borst iets naar de buur, vrije hand op de dij;
##   attentive - aandachtig: lichte voorwaartse heup, brede onderarmsteun op de rand, lage schouders, losse kaak.
## Puur rekenwerk (geen nodes). De AvatarActor zet dit om naar rustdoelen voor de handen, de mocap-leunstand,
## de romp/nek/schouders en het gewicht op de stoel. Per personage een vaste variant (steunzijde, polshoek,
## beenstand, ademfase) zodat dezelfde gekozen houding nooit een tweeling oplevert (VT-129).
##
## Los van stemming en emote (VT-125): de houding bepaalt steun en silhouet; de stemming kleurt gezicht, tempo en
## stem; een emote duurt één keer en laat de houding staan. Een neutrale stemming zet de stoelpositie niet terug.

const IDS := ["recline", "social", "attentive"]
const NAMES := ["Reclining", "One arm on the table", "Attentive"]
const DEFAULT := "social"
const DUR := 1.45               # seconden voor een volledige wissel (op halve snelheid dus ~2,9 s)
const STAGE_HAND := 0.28        # eerste deel: de vrije hand zoekt het nieuwe steunpunt
const STAGE_TRUNK := 0.72       # tweede deel: bekken en borst verplaatsen; daarna geeft de oude arm vrij
const RAIL_CLEAR := 0.004       # mouw/pols blijft boven de rand (m), geen verdwijnen in de leren rand

const Dims = preload("res://game/table_dims.gd")

static func valid(id) -> bool:
	return typeof(id) == TYPE_STRING and IDS.has(id)

static func clean(id) -> String:
	return String(id) if valid(id) else DEFAULT

static func index(id) -> int:
	return IDS.find(clean(id))

static func title(id: String) -> String:
	return NAMES[index(id)]

## Vaste variant per personage/seed (eigen rng, los van de bestaande AvatarActor-trekkingen):
##   support       - met welke arm iemand steunt ("R" of "L"); spiegelbaar voor de buitenste stoelen (VT-123)
##   wrist_turn    - kleine hoek van de pols (rad), begrensd zodat de mouw op de rand past
##   leg_spread    - beenstand (m), klein genoeg voor zitting en kleding
##   breath        - ademfase-offset (0..1); de actor heeft daarnaast zijn eigen fase
static func variant(seed_value: int, person := "") -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = (abs(seed_value) * 2654435761 + hash(person) * 40503 + 97) & 0x7FFFFFFF
	return {
		"support": "R" if r.randf() < 0.5 else "L",
		"wrist_turn": r.randf_range(-0.12, 0.12),
		"leg_spread": r.randf_range(0.0, 0.026),
		"breath": r.randf(),
	}

## Houdingprofiel. `v` is de vaste variant van dit personage (zie variant()).
##   support/free  - steunarm en vrije arm
##   lean_back     - gewicht van de achterover-leun-idle van de mocap (0..1)
##   spine_pitch   - extra voor/achterover van de romp (rad; + = voorover)
##   spine_yaw     - draai van de borst naar de buur (+ = naar links); teken volgt de steunzijde
##   spine_roll    - romp opzij (+ = naar links)
##   shoulder      - schouderstand (m; negatief = lager/ontspannen)
##   jaw           - losse kaak (0..1)
##   head_pitch    - kleine kincorrectie (rad; + = iets omlaag)
##   pelvis_z      - bekken naar voren (-) of achteren (+) op de zitting (m, begrensd in de rig)
##   rest_kind     - doel van de rusthanden (zie AvatarActor._rest_target)
static func config(id: String, v: Dictionary = {}) -> Dictionary:
	var pid := clean(id)
	var support: String = v.get("support", "R")
	if support != "L":
		support = "R"
	var sg := 1.0 if support == "R" else -1.0
	var turn: float = float(v.get("wrist_turn", 0.0))
	var spread: float = clampf(float(v.get("leg_spread", 0.012)), 0.0, 0.03)
	match pid:
		"recline":
			return {
				"id": "recline", "support": support, "free": "L" if support == "R" else "R",
				"lean_back": 0.5, "spine_pitch": -0.055, "spine_yaw": 0.0, "spine_roll": -sg * 0.045,
				"shoulder": -0.004, "jaw": 0.012, "head_pitch": 0.012, "pelvis_z": 0.034,
				"wrist_turn": turn, "leg_spread": spread, "rest_kind": "recline",
			}
		"attentive":
			return {
				"id": "attentive", "support": support, "free": "L" if support == "R" else "R",
				"lean_back": 0.0, "spine_pitch": 0.032, "spine_yaw": 0.0, "spine_roll": 0.0,
				"shoulder": -0.006, "jaw": 0.016, "head_pitch": 0.016, "pelvis_z": -0.014,
				"wrist_turn": turn, "leg_spread": spread, "rest_kind": "attentive",
			}
		_:
			return {
				"id": "social", "support": support, "free": "L" if support == "R" else "R",
				"lean_back": 0.14, "spine_pitch": 0.012, "spine_yaw": sg * 0.11, "spine_roll": -sg * 0.018,
				"shoulder": -0.002, "jaw": 0.009, "head_pitch": 0.01, "pelvis_z": -0.006,
				"wrist_turn": turn, "leg_spread": spread, "rest_kind": "social",
			}

## Mengt twee houdingprofielen met gewicht w (0 = oud, 1 = nieuw). Alleen getallen; steunzijde van `b` wint
## zodra het gewicht voorbij de helft is (de handen zijn dan al op hun nieuwe steunpunt).
static func blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	var t := clampf(w, 0.0, 1.0)
	var out := b.duplicate()
	for k in ["lean_back", "spine_pitch", "spine_yaw", "spine_roll", "shoulder", "jaw", "head_pitch", "pelvis_z"]:
		out[k] = lerpf(float(a.get(k, 0.0)), float(b.get(k, 0.0)), t)
	return out

## Pasvorm van een houding op een lichaam en stoel (VT-130). Geeft de maten waar de voorvertoning en de test
## tegen controleren: zithoogte, rugvlak, armleggers, vloer, afstand tot de rand en of de gekozen pose past.
## `dims` = rig.dims (heupen, dij- en armleden), `rim_d` = afstand van stoelmidden tot middellijn van de rand.
static func fit(dims: Dictionary, rim_d: float, id: String, v: Dictionary = {}) -> Dictionary:
	var cfg := config(id, v)
	var seat := Dims.SEAT_TOP
	var back_plane := 0.31                  # voorvlak van de rugleuning (midden 0,36, dikte 0,10)
	var armrest := 0.6625                   # bovenkant armlegger (midden 0,64, dikte 0,045)
	var floor_y := 0.0
	var hip_y := float(dims.get("hips_seated", seat + 0.09))
	var thigh := float(dims.get("thigh_len", 0.42))
	var shin := float(dims.get("shin_len", 0.45))
	var arm_len := float(dims.get("upper_len", 0.29)) + float(dims.get("fore_len", 0.26))
	var ankle_h := float(dims.get("ankle_h", 0.09))
	# voeten: de benen zijn lang genoeg om met het bekken op de zitting de enkel op de vloer te zetten
	var foot_ok: bool = hip_y - floor_y <= thigh + shin + ankle_h + 0.09 and hip_y > floor_y + ankle_h
	# heup: bekkenzitting valt binnen de zitting en het bekken komt niet door de zitting of de rugleuning
	var px: float = float(cfg["pelvis_z"])
	var hip_on_seat: bool = hip_y >= seat + 0.04 and px <= 0.05 and (0.0 + px) < back_plane
	# arm: het steunpunt op de rand is bereikbaar met een licht gebogen elleboog
	var wrist_d := rim_d + 0.02
	var shoulder_fwd := 0.19 + maxf(float(cfg["spine_pitch"]), -0.06) * 0.4
	var reach_need := sqrt(maxf(wrist_d - shoulder_fwd, 0.05) * maxf(wrist_d - shoulder_fwd, 0.05) + (hip_y + 0.33 - Dims.rail_top()) * (hip_y + 0.33 - Dims.rail_top()))
	var arm_ok: bool = reach_need <= arm_len * 0.93
	var rail_top := Dims.rail_top()
	return {
		"seat": seat, "back_plane": back_plane, "armrest": armrest, "floor": floor_y,
		"rail_d": rim_d, "rail_top": rail_top, "wrist_d": wrist_d, "hip_y": hip_y,
		"thigh": thigh, "arm_len": arm_len, "ankle_h": ankle_h, "support": cfg["support"],
		"foot_ok": foot_ok, "hip_ok": hip_on_seat, "arm_ok": arm_ok,
		"ok": foot_ok and hip_on_seat and arm_ok,
		"rail_clear": RAIL_CLEAR,
	}
