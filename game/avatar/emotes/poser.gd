extends Node
## Poser: zet tijdens een emote de handen precies neer (plek, richting van de vingers en van de handpalm, elleboog), bovenop
## wat AvatarActor al deed. Loopt elk beeld na de actor en voor de RigSync. Werkt voor elk lichaam met de proxy-botten
## (Rocketbox, MetaHuman, procedureel), zittend en staand.
##
## Gebruik vanuit emotes/<groep>.gd, op de tween van het gebaar:
##     var p = Poser.of(actor)
##     p.move(tw, {"R": {"in": "head", "at": ..., "f": ..., "p": ...}}, 0.4, {"lean_add": 0.1})
## Een doel (alles voor de rechterhand; voor links wordt x gespiegeld):
##     in  "root" (avatar, standaard), "head" (tussen de ogen, beweegt mee), "chest", "sh" (schouder, assen van de avatar)
##     at  plek; f richting van de vingers; p richting van de handpalm; e richting van de elleboog
##     r   welk deel van de hand op `at` ligt: 0 pols (standaard), 0.5 handpalm, 1 vingertop
##     d   afstand tussen botten en `at` aan de handpalmkant (dikte van de hand)
##     arc boogje omhoog onderweg (m)
## Of "clip": de arm volgt de motion capture van play_clip().
## Afbreken (inzet, fold, beurt) kan altijd: release() laat alles vanaf de huidige stand terugglijden.

const Dims = preload("res://game/table_dims.gd")

const META := "emote_poser"
const LIB := "res://assets/animations/emotes.res"
const ELBOW := Vector3(0.55, -0.8, 0.25)

const CHAIN := ["SpineLow", "SpineMid", "Spine", "Neck", "Head"]

var actor
var rig
var u_r := 0.0                   # voortgang van de lopende beweging per hand (0..1)
var u_l := 0.0
var clip_w := 0.0                # hoeveel romp en hoofd de motion capture volgen
var face := {}                   # gezicht: sleutel van AvatarActor.MOODS -> waarde, zolang de emote loopt
var shape := {}                  # extra blendshapes (bv. "MouthPucker") -> waarde
var tick := Callable()           # elk beeld (dt), voor losse spullen
var _shape_now := {}
var _joy := 0.0
var _from := {"R": null, "L": null}     # null = wat de actor doet
var _to := {"R": null, "L": null}
var _out := {}                   # kant -> laatste uitkomst [pols, hand, elleboogrichting, gewicht]
var _rel := 0.0                  # > 0: bezig met teruglaten (per seconde)
var _clip: Animation = null
var _clip_t := 0.0
var _clip_rate := 1.0
var _clip_pose := {}
var _pin := {}                   # kant -> stand van een hand die op tafel blijft terwijl de romp de clip volgt
static var _lib: AnimationLibrary = null

static func of(a) -> Node:
	if a.has_meta(META) and is_instance_valid(a.get_meta(META)):
		var p = a.get_meta(META)
		p._rel = 0.0
		return p
	var n = load("res://game/avatar/emotes/poser.gd").new()
	n.actor = a
	n.rig = a.rig
	n.name = "EmotePoser"
	n.process_priority = 50
	a.add_child(n)
	a.set_meta(META, n)
	return n

## Alles terug naar de actor, vanaf waar het nu staat. Ruimt zichzelf op.
static func release(a, secs := 0.4) -> void:
	if not a.has_meta(META) or not is_instance_valid(a.get_meta(META)):
		return
	var p = a.get_meta(META)
	if p._rel > 0.0:
		return
	for s in ["R", "L"]:
		p._begin(s, null)
	p.face = {}
	p.shape = {}
	p.tick = Callable()
	p._rel = 1.0 / secs

static func library() -> AnimationLibrary:
	if _lib == null and ResourceLoader.exists(LIB):
		_lib = load(LIB)
	return _lib

func _process(dt: float) -> void:
	if actor.avatar != null and actor.avatar.is_visible_in_tree():
		step(minf(dt, 0.1))

# ------------------------------------------------------------------ bewegingen op de tween

## Handen naar hun doel in `dur` seconden; `with`: eigenschappen van de actor die tegelijk meebewegen.
func move(tw: Tween, hands: Dictionary, dur: float, with := {}, ease := Tween.EASE_IN_OUT) -> void:
	tw.tween_callback(func():
		for s in hands:
			_begin(s, hands[s]))
	var first := true
	for s in hands:
		(tw if first else tw.parallel()).tween_property(self, "u_r" if s == "R" else "u_l", 1.0, dur).from(0.0).set_ease(ease)
		first = false
	for k in with:
		(tw if first else tw.parallel()).tween_property(actor, k, with[k], dur).set_ease(ease)
		first = false
	if first:
		tw.tween_interval(dur)

## Gezicht (en losse blendshapes) vanaf dit punt in de tween.
func look(tw: Tween, p_face: Dictionary, p_shape := {}) -> void:
	tw.tween_callback(func():
		face = p_face
		shape = p_shape)

func hand(tw: Tween, side: String, pose: String) -> void:
	tw.tween_callback(func(): rig.set_hand_pose(side, pose))

## Motion capture uit emotes.res: romp en hoofd vloeien in `fade` over, de tween loopt tot vlak voor het einde. Met `arms`
## doen ook beide armen de opname.
func play_clip(tw: Tween, clip: String, from: float, to: float, rate := 1.0, weight := 1.0, fade := 0.5, arms := false) -> bool:
	var lib := library()
	var nm := clip if lib != null and lib.has_animation(clip) else ("f_" if actor.avatar.get_meta("frame", "m") == "f" else "m_") + clip
	if lib == null or not lib.has_animation(nm):
		return false
	var an := lib.get_animation(nm)
	to = minf(to, an.length)
	tw.tween_callback(func():
		_clip = an
		_clip_t = from
		_clip_rate = rate
		if arms:
			_begin("R", {"clip": true})
			_begin("L", {"clip": true}))
	tw.tween_property(self, "clip_w", weight, fade)
	if arms:
		tw.parallel().tween_property(self, "u_r", 1.0, fade).from(0.0)
		tw.parallel().tween_property(self, "u_l", 1.0, fade).from(0.0)
	tw.tween_interval(maxf((to - from) / rate - 2.0 * fade, 0.01))
	tw.tween_property(self, "clip_w", 0.0, fade)
	return true

## Vertrekt vanaf het vorige doel als dat bereikt was (en beweegt daar dus mee, bv. met het hoofd), anders vanaf de huidige stand.
func _begin(side: String, target) -> void:
	var done: bool = (u_r if side == "R" else u_l) >= 1.0 and _to[side] is Dictionary
	_from[side] = _to[side] if done else _out.get(side)
	_to[side] = target
	set("u_r" if side == "R" else "u_l", 0.0)

# ------------------------------------------------------------------ elk beeld

func step(dt: float) -> void:
	if _rel > 0.0:
		u_r = move_toward(u_r, 1.0, dt * _rel)
		u_l = move_toward(u_l, 1.0, dt * _rel)
		clip_w = move_toward(clip_w, 0.0, dt * _rel)
	for k in face:
		actor._p[k] = lerpf(actor._p[k], face[k], 1.0 - exp(-9.0 * dt))
	for k in shape:
		if not _shape_now.has(k):
			_shape_now[k] = 0.0
	for k in _shape_now:
		_shape_now[k] = lerpf(_shape_now[k], shape.get(k, 0.0), 1.0 - exp(-9.0 * dt))
		if rig.has_method("_set_bs"):
			rig._set_bs(k, _shape_now[k] if _shape_now[k] > 0.01 else 0.0)
	# volle lach: set_mouth gaat maar tot 0,6, en dat leest op sommige gezichten (en onder een hoek) als neutraal
	_joy = lerpf(_joy, maxf(0.0, face.get("smile", 0.0) - 0.85) / 0.15, 1.0 - exp(-9.0 * dt))
	if _joy > 0.01 and rig.has_method("_set_bs"):
		var sm: float = maxf(actor._last_mouth_q.x, 0.0)
		for s in ["Left", "Right"]:
			rig._set_bs("MouthSmile" + s, sm * (0.6 + 0.4 * _joy))
			rig._set_bs("CheekSquint" + s, sm * (0.35 + 0.35 * _joy))
	if _clip != null:
		_pin = {}
		if actor.seated and clip_w > 0.0:
			for s in ["R", "L"]:
				if _to[s] == null:
					_pin[s] = actor.local_xf(rig.bone("LeftHand" if s == "L" else "RightHand"))
		_clip_t = minf(_clip_t + dt * _clip_rate * actor.last_gesture_speed, _clip.length)
		_update_clip()
	for s in ["R", "L"]:
		_arm(s)
	if actor._glass_hold:
		actor._update_glass()          # het glas volgt de hand zoals hij nu staat
	if tick.is_valid():
		tick.call(dt)
	if _rel > 0.0 and u_r >= 1.0 and u_l >= 1.0 and clip_w <= 0.0 and _joy < 0.01 and _shape_now.values().all(func(v): return v < 0.01):
		actor.remove_meta(META)
		queue_free()

## Romp, nek en hoofd uit de clip; de armen ervan staan klaar voor doelen met "clip".
func _update_clip() -> void:
	for k in _clip.get_track_count():
		if _clip.track_get_type(k) == Animation.TYPE_ROTATION_3D:
			_clip_pose[String(_clip.track_get_path(k))] = Basis(_clip.rotation_track_interpolate(k, _clip_t))
	actor._temper_lean(_clip_pose)
	if clip_w <= 0.0:
		return
	var w := smoothstep(0.0, 1.0, clip_w)
	for n in CHAIN + ["LeftShoulder", "RightShoulder"]:
		var b: Node3D = rig.bone(n)
		if b != null and _clip_pose.has(n):
			b.basis = Basis(b.basis.get_rotation_quaternion().slerp(_clip_pose[n].get_rotation_quaternion(), w))

## Pols, hand en elleboog van de clip-arm in avatar-ruimte, naar voren geschoven tot de tafelrand (zoals de actor doet).
func _clip_arm(side: String) -> Array:
	var pre := "Left" if side == "L" else "Right"
	var up: Node3D = rig.bone(pre + "UpperArm")
	var xu: Transform3D = actor.local_xf(up.get_parent()) * Transform3D(_clip_pose[pre + "UpperArm"], up.position)
	var xl := xu * Transform3D(_clip_pose[pre + "LowerArm"], rig.bone(pre + "LowerArm").position)
	var xh := xl * Transform3D(_clip_pose[pre + "Hand"], rig.bone(pre + "Hand").position)
	var off: Vector3 = actor.arm_offset(xh.origin, xl.origin, xu.origin) if actor.seated else Vector3.ZERO
	var w: Vector3 = xh.origin + off
	if actor.seated:
		w.y = maxf(w.y, Dims.rail_top() + 0.095)      # boven de rand blijven: onder de tafel door schiet de hand
		w = actor.table_safe(w, true)
	return [w, xh.basis.get_rotation_quaternion(), (xl.origin + off * 0.5 - (xu.origin + w) * 0.5).normalized(), 1.0]

## Een doel uitrekenen: [pols, handstand, elleboogrichting, gewicht].
func _eval(side: String, t, base: Array) -> Array:
	if t == null:
		return base
	if t is Array:
		return t
	if t.has("clip"):
		return _clip_arm(side) if not _clip_pose.is_empty() else base
	var sg := -1.0 if side == "L" else 1.0
	var m := Vector3(sg, 1, 1)
	var sp := Transform3D.IDENTITY
	match t.get("in", "root"):
		"head": sp = actor.local_xf(rig.head_holder).orthonormalized()
		"chest": sp = chest()
		"sh": sp = Transform3D(Basis.IDENTITY, shoulder(side))
	var f: Vector3 = (sp.basis * ((t["f"] as Vector3) * m)).normalized()
	var p: Vector3 = (sp.basis * ((t["p"] as Vector3) * m)).normalized()
	p = (p - f * p.dot(f)).normalized()
	var w: Vector3 = sp * ((t["at"] as Vector3) * m) - f * hand_len(side) * t.get("r", 0.0) - p * t.get("d", 0.0)
	if actor.seated:
		w = actor.table_safe(w)
	return [w, (actor.hand_basis(side, f, p) as Basis).get_rotation_quaternion(), ((t.get("e", ELBOW) as Vector3) * m).normalized(), 1.0]

## Romp: assen van de borst, oorsprong midden tussen de schouders.
func chest() -> Transform3D:
	var b: Basis = actor.local_xf(rig.bone("Spine")).basis.orthonormalized()
	return Transform3D(b, (shoulder("R") + shoulder("L")) * 0.5)

func shoulder(side: String) -> Vector3:
	return actor.local_xf(rig.bone("LeftUpperArm" if side == "L" else "RightUpperArm")).origin

## Pols tot vingertop van dit lichaam.
var _len := {}
func hand_len(side: String) -> float:
	if not _len.has(side):
		_len[side] = 0.17
		if rig.has_method("_bi"):
			var l := 0.0
			for k in ["", "1", "2"]:
				var i: int = rig._bi("Bip01 %s Finger2%s" % [side, k])
				if i >= 0:
					l += rig.skel.get_bone_rest(i).origin.length() * (1.8 if k == "2" else 1.0)
			if l > 0.1 and l < 0.3:
				_len[side] = l
	return _len[side]

func _arm(side: String) -> void:
	var pre := "Left" if side == "L" else "Right"
	var up: Node3D = rig.bone(pre + "UpperArm")
	var low: Node3D = rig.bone(pre + "LowerArm")
	var hd: Node3D = rig.bone(pre + "Hand")
	var xu: Transform3D = actor.local_xf(up)
	var xl := xu * low.transform
	var xh := xl * hd.transform
	var base := [xh.origin, xh.basis.get_rotation_quaternion(), (xl.origin - (xu.origin + xh.origin) * 0.5).normalized(), 0.0]
	if _from[side] == null and _to[side] == null:
		_out.erase(side)
		if _clip != null and _pin.has(side):
			_solve(up, low, hd, xu, xl, _pin[side].origin, _pin[side].basis.orthonormalized(), base[2], 1.0)
		return
	var u: float = clampf(u_r if side == "R" else u_l, 0.0, 1.0)
	if _rel > 0.0:
		u = smoothstep(0.0, 1.0, u)
	var a := _eval(side, _from[side], base)
	var b := _eval(side, _to[side], base)
	var pos: Vector3 = (a[0] as Vector3).lerp(b[0], u)
	if _to[side] is Dictionary:
		pos.y += sin(u * PI) * _to[side].get("arc", 0.0)
	if not actor.seated and not (_from[side] is Dictionary and _to[side] is Dictionary):
		pos += Vector3(-0.04 if side == "L" else 0.04, 0, -0.16) * sin(u * PI)      # van en naar de heup: om de buik heen
	if actor.seated:
		pos = actor.table_safe(pos) if b[3] > 0.0 or u < 1.0 else pos
	var q: Quaternion = (a[1] as Quaternion).slerp(b[1], u)
	var pole: Vector3 = (a[2] as Vector3).lerp(b[2], u)
	var k: float = lerpf(a[3], b[3], u)
	_out[side] = [pos, q, pole, k]
	if k <= 0.0:
		return
	_solve(up, low, hd, xu, xl, pos, Basis(q), pole, k)
	if "guard" in actor and actor.guard != null:
		actor.guard._fin[side] = Basis(q)        # HandGuard leest de vingers in de stand die de hand echt heeft

## Twee-botten-IK; boven- en onderarm krijgen de rol die bij het scharnier van de elleboog past.
func _solve(up: Node3D, low: Node3D, hd: Node3D, xu: Transform3D, xl: Transform3D, pos: Vector3, hb: Basis, pole: Vector3, k: float) -> void:
	var s := xu.origin
	var l1 := low.position.length()
	var l2 := hd.position.length()
	var v := pos - s
	var dist := clampf(v.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var dir := v.normalized() if v.length() > 0.0001 else Vector3.DOWN
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var perp := pole - dir * pole.dot(dir)
	perp = perp.normalized() if perp.length() > 0.001 else Vector3.DOWN
	var e := s + dir * a + perp * sqrt(maxf(l1 * l1 - a * a, 0.0))
	var t := s + dir * dist
	var d1 := (e - s).normalized()
	var d2 := (t - e).normalized()
	var bu := xu.basis.orthonormalized()
	var bl := xl.basis.orthonormalized()
	var n := d1.cross(d2)
	var kk := k * smoothstep(0.05, 0.3, n.length())
	if kk > 0.0:
		n = n.normalized()
		bu = Basis(bu.get_rotation_quaternion().slerp(Basis(n, -d1, n.cross(-d1)).get_rotation_quaternion(), kk))
		bl = Basis(bl.get_rotation_quaternion().slerp(Basis(n, -d2, n.cross(-d2)).get_rotation_quaternion(), kk))
	bu = _along(bu, d1)
	bl = _along(bl, d2)
	if not "_twist" in rig:
		# zonder twist-botten (Rocketbox) draait de onderarm half mee met de pols, anders knijpt de pols dicht
		var q := (bl.inverse() * hb).get_rotation_quaternion()
		bl = bl * Basis(Vector3.UP, wrapf(2.0 * atan2(q.y, q.w), -PI, PI) * 0.5 * k)
	up.basis = (actor.local_xf(up.get_parent()).basis.orthonormalized().inverse() * bu).orthonormalized()
	low.basis = (bu.inverse() * bl).orthonormalized()
	hd.basis = (bl.inverse() * hb).orthonormalized()

static func _along(b: Basis, d: Vector3) -> Basis:
	var cur := -b.y.normalized()
	if cur.dot(d) > 0.99999:
		return b
	if cur.dot(d) < -0.9999:
		return Basis(b.x.normalized(), PI) * b
	return (Basis(Quaternion(cur, d)) * b).orthonormalized()
