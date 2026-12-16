extends RefCounted
## Opstaan en van tafel weglopen (uitgeschakeld): leunen, opkomen met de voeten op de vloer, opzij langs de stoel en
## weg; in de laatste passen lost het personage op. AvatarActor bewaart de stand (rise, stride, walked, leaving) en
## roept `pose` aan in plaats van de zithouding; `reset` zet iemand terug op zijn stoel.

const LEAN := 0.45             # s voorover leunen voor het opstaan
const STAND := 0.95            # s opkomen
const WALK := 2.0              # s lopen
const SECS := LEAN + STAND + WALK
const FADE := 0.7              # s: het laatste deel van het lopen lost hij op
const STEP := 0.6              # m per pas
const STAND_Z := -0.1          # heupen als hij staat: tussen stoel en tafel
const LIFT := 0.07             # voet optillen bij een pas (m)

## side: -1 links of 1 rechts langs zijn stoel. Geeft de tween terug (null = kan niet).
static func start(actor, side: float, speed := 1.0) -> Tween:
	if actor == null or not is_instance_valid(actor) or not actor.is_inside_tree():
		return null
	actor.begin_leave()
	var tw: Tween = actor.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.set_speed_scale(maxf(speed, 0.1))
	tw.tween_property(actor, "lean_add", 0.3, LEAN)
	tw.tween_property(actor, "rise", 1.0, STAND)
	tw.parallel().tween_property(actor, "lean_add", 0.0, STAND)
	tw.tween_method(func(t: float): walk(actor, side, t), 0.0, WALK, WALK).set_trans(Tween.TRANS_LINEAR)
	return tw

## [plek, draai] in de stoelruimte na `t` s lopen: opzij tussen stoel en tafel, dan van de tafel weg.
static func path(side: float, t: float) -> Array:
	var u := clampf(t / WALK, 0.0, 1.0)
	var a := smoothstep(0.0, 0.55, u)
	var b := smoothstep(0.35, 1.15, u) / smoothstep(0.35, 1.15, 1.0)
	var yaw := -side * PI * (0.5 * smoothstep(0.0, 0.3, u) + 0.42 * smoothstep(0.35, 0.75, u))
	return [Vector3(side * (0.66 * a + 0.1 * b), 0.0, 1.3 * b), yaw]

static func walk(actor, side: float, t: float) -> void:
	if not is_instance_valid(actor):
		return
	var p := path(side, t)
	actor.walked += (actor.position as Vector3).distance_to(p[0])
	actor.position = p[0]
	actor.rotation.y = p[1]
	actor.stride = smoothstep(0.0, 0.3, t)
	fade(actor, clampf((t - (WALK - FADE)) / FADE, 0.0, 1.0))

static func fade(actor, k: float) -> void:
	for n in actor.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).transparency = k
		# haar is alpha-scissor en blijft anders als losse ring staan: het lost zelf op, iets eerder dan het lichaam
		if n is MeshInstance3D and n.name in [&"Head", &"Hair"]:      # Hair: los haar van een gemaakt personage
			(n as GeometryInstance3D).set_instance_shader_parameter("gone", clampf(k * 1.6, 0.0, 1.0))

## Houding bij opstaan en lopen: de zithouding van de mocap gaat over in rechtop, de heupen van zit- naar stahoogte.
static func pose(actor) -> void:
	var rig = actor.rig
	var r := smoothstep(0.0, 1.0, float(actor.rise))
	for key in rig.mocap:
		if rig.mocap[key] is Basis:
			rig.mocap[key] = Basis((rig.mocap[key] as Basis).orthonormalized().get_rotation_quaternion().slerp(Quaternion.IDENTITY, r))
	var hips: Node3D = rig.bone("Hips")
	hips.basis = rig.mocap.get("Hips", Basis.IDENTITY)
	var bob: float = 0.015 * float(actor.stride) * cos(TAU * float(actor.walked) / STEP)
	var from := Vector3(0, rig.dims["hips_seated"], actor.SEAT_HIPS_Z + rig.SEAT_FORWARD)
	var to := Vector3(0, float(rig.dims["hips_standing"]) - 0.02 + bob, STAND_Z)
	hips.position = Vector3(0, lerpf(from.y, to.y, r), lerpf(from.z, to.z, smoothstep(0.0, 0.7, float(actor.rise))))
	legs(actor)
	# armen: van tafel naar langs het lichaam, bij het lopen licht meezwaaiend
	var arm := smoothstep(0.15, 0.85, float(actor.rise))
	var swing: float = 0.1 * float(actor.stride) * sin(PI * float(actor.walked) / STEP)
	for sg in [-1.0, 1.0]:
		var sh: float = hips.position.y + rig.dims["shoulder_y"]
		var hang := Vector3(sg * (rig.dims["shoulder"] + 0.05), sh - rig.dims["stand_drop"] * 0.97, hips.position.z - 0.03 + sg * swing)
		if sg > 0.0:
			actor.hand_r = (actor.leave_from["R"] as Vector3).lerp(hang, arm)
			actor.gw_r = maxf(actor.gw_r, arm)
			actor.pron_r = lerpf(0.9, 0.1, arm)
		else:
			actor.hand_l = (actor.leave_from["L"] as Vector3).lerp(hang, arm)
			actor.gw_l = maxf(actor.gw_l, arm)
			actor.pron_l = lerpf(0.9, 0.1, arm)

## Voeten: eerst waar ze stonden, bij het opkomen onder de heupen, dan om en om een pas.
static func legs(actor) -> void:
	var rig = actor.rig
	var r := smoothstep(0.0, 1.0, float(actor.rise))
	var ph: float = float(actor.walked) / STEP
	for s in ["Left", "Right"]:
		var sg := -1.0 if s == "Left" else 1.0
		var up: Node3D = rig.bone(s + "UpperLeg")
		var hip: Vector3 = rig.proxy_xf(up.get_parent()) * up.position
		var start_at: Vector3 = actor.leave_feet.get(s, Vector3(sg * 0.12, rig.dims["ankle_h"], -0.28))
		var under := Vector3(sg * 0.1, start_at.y, STAND_Z + 0.02)
		var u := fposmod(ph * 0.5 + (0.0 if s == "Left" else 0.5), 1.0)
		# helft op de vloer (naar achteren), helft in de lucht (naar voren)
		var z := lerpf(-0.5, 0.5, u * 2.0) if u < 0.5 else lerpf(0.5, -0.5, (u - 0.5) * 2.0)
		var tgt := start_at.lerp(under, r) + Vector3(0, LIFT * sin(clampf(u - 0.5, 0.0, 0.5) * TAU), z * STEP) * float(actor.stride)
		var nb: Basis = rig.solve_chain(up, rig.bone(s + "LowerLeg"), rig.bone(s + "Foot"), tgt, Vector3(sg * 0.1, 0.1, -1.0), Basis.IDENTITY, Basis.IDENTITY)
		(rig.bone(s + "Foot") as Node3D).basis = (nb.inverse() * Basis(Vector3.UP, -sg * 0.12)).orthonormalized()

## Terug op zijn stoel (nieuwe hand, of de stoel is opnieuw bezet).
static func reset(actor) -> void:
	if actor == null or not is_instance_valid(actor) or not actor.get("leaving"):
		return
	actor.position = Vector3.ZERO
	actor.rotation.y = 0.0
	fade(actor, 0.0)
	actor.end_leave()
