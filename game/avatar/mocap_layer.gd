extends Node
## MocapLayer: de motion-capture-basislaag van een zittend Rocketbox-personage.
##
## Bron: Microsoft Rocketbox-animaties (MIT, echte motion capture op hetzelfde Bip01-skelet), omgezet door
## tools/import_mocap.gd naar proxy-ruimte van RocketboxRig (assets/animations/seated.res).
##
## Een AnimationTree (blend tree) speelt de clips af op een onzichtbare set Node3D's met de proxy-namen:
##     base (Transition: rustige zit-idles, overvloeien 1,6 s)
##       -> lean (Blend2 met een achterover-leunende zit-idle, stemming)
##       -> fid_* (OneShot per friemel-clip: rondkijken, gezicht aanraken, schouders ophalen, ...)
##       -> ts (TimeScale: tempo volgt de stemming)
## AvatarActor leest elk frame de houding (pose()) en legt daar de procedurele lagen bovenop (kijken, gebaren, IK).
## Iedere persoon heeft eigen startpunten, eigen tempo en een eigen planning; een gedeelde telling zorgt dat
## niet twee personages tegelijk dezelfde clip spelen.

const RbRig = preload("rocketbox_rig.gd")
const LIB_PATH := "res://assets/animations/seated.res"

const BASES := ["breathe", "neutral1", "neutral2", "relaxed", "waiting", "nervous"]
# geen "stretch" (armen omhoog past niet aan een volle tafel) en geen "touchhair" (de hand zweeft naast het hoofd:
# de opname past niet op hoofd en kapsel van deze personages)
const FIDGETS := ["look", "rollhead", "touchface", "scratch", "thoughtful", "shrug"]
const LEAN := "chair_relaxed"

static var _lib: AnimationLibrary = null
static var _lib_tried := false
static var _in_use := {}            # clipnaam (met geslacht) -> aantal personages dat hem nu speelt

var sex := "m"
var rng := RandomNumberGenerator.new()
var tree: AnimationTree
var pose_root: Node3D
var _nodes := {}                    # proxy-naam -> Node3D
var _bases: Array = []
var _fidgets: Array = []
var _base := ""
var _fid := ""
var _t := 0.0
var _next_base := 0.0
var _next_fid := 0.0
var _fid_end := 0.0
var _lean := 0.0
var _lean_target := 0.0
var _tempo := 1.0
var _tempo_target := 1.0
var suspended := false              # tijdens een gebaar: geen nieuwe friemel-clips
var quiet := false                  # stille rust (PKR): planner uit, alleen de adem-basis (set_quiet)
var fidget_scale := 1.0             # temperament: tijd tussen friemel-clips (nerveus korter, zelfverzekerd langer)
var _last_fid := ""                 # vorige friemel-clip: niet meteen weer dezelfde (VT-048/049)
var _hush_until := 0.0              # tot dan geen nieuwe friemel-clips (VT-046/047/060)
var _allowed: Array = []            # leeg = alle; anders alleen deze clips (gefolde/rustige spelers)
var max_fid_secs := 2.6             # lange clips (scratch, touchface) kort houden: de hand komt terug

static func library() -> AnimationLibrary:
	if not _lib_tried:
		_lib_tried = true
		if ResourceLoader.exists(LIB_PATH):
			_lib = load(LIB_PATH)
	return _lib

static func available() -> bool:
	return library() != null

func setup(p_sex: String, seed_value: int) -> bool:
	var lib := library()
	if lib == null:
		return false
	sex = p_sex if p_sex == "f" else "m"
	rng.seed = seed_value
	name = "MocapLayer"
	pose_root = Node3D.new()
	pose_root.name = "MocapPose"
	add_child(pose_root)
	for pr in RbRig.PROXIES:
		var n := Node3D.new()
		n.name = pr[0]
		pose_root.add_child(n)
		_nodes[pr[0]] = n
	for b in BASES:
		if lib.has_animation(_c(b)):
			_bases.append(b)
	for f in FIDGETS:
		if lib.has_animation(_c(f)):
			_fidgets.append(f)
	# eigen volgorde per persoon: niet iedereen kiest dezelfde friemel-clip als eerste (VT-049)
	for k in range(_fidgets.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp = _fidgets[k]
		_fidgets[k] = _fidgets[j]
		_fidgets[j] = tmp
	tree = AnimationTree.new()
	tree.name = "Tree"
	tree.add_animation_library("", lib)
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.deterministic = false
	add_child(tree)
	tree.root_node = tree.get_path_to(pose_root)
	tree.tree_root = _build_tree()
	tree.active = true
	_base = _pick(_bases, "")
	_use(_base, 1)
	tree.set("parameters/base/transition_request", _base)
	tree.set("parameters/lean/blend_amount", 0.0)
	tree.set("parameters/ts/scale", 1.0)
	_next_base = rng.randf_range(14.0, 30.0)
	_next_fid = rng.randf_range(3.0, 12.0)
	tree.advance(0.0)
	return true

func _c(n: String) -> String:
	return sex + "_" + n

func _anim_node(clip: String, offset_range: float) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = clip
	if offset_range > 0.0:
		a.use_custom_timeline = true
		var anim: Animation = library().get_animation(clip)
		a.timeline_length = anim.length
		a.stretch_time_scale = false
		a.start_offset = rng.randf_range(0.0, minf(offset_range, anim.length))
		a.loop_mode = anim.loop_mode
	return a

func _build_tree() -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	var tr := AnimationNodeTransition.new()
	tr.xfade_time = 1.6
	tr.allow_transition_to_self = false
	for b in _bases:
		tr.add_input(b)
	bt.add_node("base", tr, Vector2(200, 0))
	for k in _bases.size():
		var b: String = _bases[k]
		bt.add_node("a_" + b, _anim_node(_c(b), 40.0), Vector2(0, k * 120))
		bt.connect_node("base", k, "a_" + b)
	var lean := AnimationNodeBlend2.new()
	bt.add_node("lean", lean, Vector2(400, 0))
	bt.connect_node("lean", 0, "base")
	if library().has_animation(_c(LEAN)):
		bt.add_node("a_lean", _anim_node(_c(LEAN), 40.0), Vector2(200, 200))
		bt.connect_node("lean", 1, "a_lean")
	else:
		bt.connect_node("lean", 1, "base")
	var prev := "lean"
	var x := 600.0
	for f in _fidgets:
		var os := AnimationNodeOneShot.new()
		os.fadein_time = 0.7
		os.fadeout_time = 0.9
		os.fadein_curve = _ease_curve()
		os.fadeout_curve = _ease_curve()
		var nm: String = "fid_" + f
		bt.add_node(nm, os, Vector2(x, 0))
		bt.add_node("a_" + f, _anim_node(_c(f), 0.0), Vector2(x, 200))
		bt.connect_node(nm, 0, prev)
		bt.connect_node(nm, 1, "a_" + f)
		prev = nm
		x += 200.0
	var ts := AnimationNodeTimeScale.new()
	bt.add_node("ts", ts, Vector2(x, 0))
	bt.connect_node("ts", 0, prev)
	bt.connect_node("output", 0, "ts")
	return bt

static func _ease_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 0), 0, 0)
	c.add_point(Vector2(1, 1), 0, 0)
	return c

## Kiest een clip die zo weinig mogelijk anderen nu spelen (en niet `avoid` of de vorige).
func _pick(list: Array, avoid: String) -> String:
	var best: Array = []
	var best_n := 999
	for c in list:
		if c == avoid or (c == _last_fid and list.size() > 1):
			continue
		var n: int = _in_use.get(_c(c), 0)
		if n < best_n:
			best_n = n
			best = [c]
		elif n == best_n:
			best.append(c)
	if best.is_empty():
		return avoid
	return best[rng.randi() % best.size()]

func _use(clip: String, d: int) -> void:
	if clip == "":
		return
	var k := _c(clip)
	_in_use[k] = maxi(int(_in_use.get(k, 0)) + d, 0)

func _exit_tree() -> void:
	_release_clips()

## Ook zonder dat de knoop ooit in de boom stond (tests, losse opbouw): de gedeelde telling van clips in gebruik
## netjes teruggeven, anders verstoren achtergebleven tellingen de clipkeuze van volgende personages.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_clips()

func _release_clips() -> void:
	_use(_base, -1)
	_use(_fid, -1)
	_base = ""
	_fid = ""

## Tempo (1 = normaal) en achterover leunen (0..1), vloeiend.
func set_style(tempo: float, lean_back: float) -> void:
	_tempo_target = tempo
	_lean_target = clampf(lean_back, 0.0, 1.0)

## Alleen deze zit-idles en friemel-clips nog kiezen (bv. de dealer: rustig en professioneel). Lege lijst = niets.
func restrict(bases: Array, fidgets: Array) -> void:
	_bases = _bases.filter(func(b): return bases.has(b))
	_fidgets = _fidgets.filter(func(f): return fidgets.has(f))
	if not _bases.is_empty() and not _bases.has(_base):
		var nb := _pick(_bases, "")
		_use(_base, -1)
		_base = nb
		_use(_base, 1)
		tree.set("parameters/base/transition_request", _base)

## Alleen deze friemel-clips nog toestaan (leeg = alle), bv. voor een gefolde speler die rustig moet blijven.
func set_allowed(list: Array) -> void:
	_allowed = list.duplicate()
	if _fid != "" and not _allowed.is_empty() and not _allowed.has(_fid):
		stop_fidget()

## Even geen nieuwe friemel-clips (en een grote lopende clip stoppen): rond een handstart, het openen van de
## bordkaarten of een winst (VT-046/047/060).
func hush(secs: float) -> void:
	_hush_until = maxf(_hush_until, _t + secs)
	if _fid != "" and _fid != "look":
		stop_fidget()

## Lopende friemel-clip onderbreken en even wachten (nieuwe hand: de hand gaat terug naar de tafel).
func interrupt() -> void:
	stop_fidget()
	_next_fid = maxf(_next_fid, _t + rng.randf_range(2.5, 6.0))

## Start een friemel-clip (of een willekeurige als `which` leeg is). Geeft false als er al een loopt.
func play_fidget(which := "") -> bool:
	if quiet:
		return false      # stille rust: geen friemel-clips
	if _fid != "" or _fidgets.is_empty():
		return false
	var pool: Array = _allowed if not _allowed.is_empty() else _fidgets
	pool = pool.filter(func(f): return _fidgets.has(f))
	if pool.is_empty():
		return false
	var f: String = which if which != "" and pool.has(which) else _pick(pool, "")
	_fid = f
	_last_fid = f
	_use(f, 1)
	tree.set("parameters/fid_%s/request" % f, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_fid_end = _t + minf(library().get_animation(_c(f)).length / maxf(_tempo, 0.2), max_fid_secs) + 0.2
	return true

## Lopende friemel-clip zacht stoppen (bv. bij een gebaar).
func stop_fidget() -> void:
	if _fid == "":
		return
	tree.set("parameters/fid_%s/request" % _fid, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	_use(_fid, -1)
	_fid = ""

func current() -> Dictionary:
	return {"base": _base, "fidget": _fid, "lean": _lean, "tempo": _tempo}

## Stille rust (WP3): de idle-planner uit (geen friemel-clips, geen willekeurige basiswissels); alleen de
## adem-basis blijft lopen. Zo blijft de mocap-houding steady en doen de actor-laag (ademen/knipperen) de rest.
func set_quiet(on: bool) -> void:
	quiet = on
	if on:
		stop_fidget()
		if _bases.has("breathe") and _base != "breathe":
			_use(_base, -1)
			_base = "breathe"
			_use(_base, 1)
			tree.set("parameters/base/transition_request", _base)
		_next_base = 1.0e9
		_next_fid = 1.0e9
	else:
		_next_base = _t + 12.0
		_next_fid = _t + 4.0

func advance(dt: float) -> void:
	_t += dt
	_lean = move_toward(_lean, _lean_target, dt * 0.25)
	_tempo = lerpf(_tempo, _tempo_target, 1.0 - exp(-1.5 * dt))
	tree.set("parameters/lean/blend_amount", smoothstep(0.0, 1.0, _lean))
	tree.set("parameters/ts/scale", _tempo)
	if quiet:
		# stille rust: geen friemel-clips en geen basiswissels; de adem-basis loopt rustig door
		if _fid != "":
			stop_fidget()
		tree.advance(dt)
		return
	if _fid != "" and _t >= _fid_end:
		stop_fidget()
		_next_fid = _t + rng.randf_range(6.0, 16.0) * fidget_scale
	if _t >= _next_base:
		var nb := _pick(_bases, _base)
		if nb != _base:
			_use(_base, -1)
			_base = nb
			_use(_base, 1)
			tree.set("parameters/base/transition_request", _base)
		_next_base = _t + rng.randf_range(16.0, 34.0)
	if _t >= _next_fid and _fid == "":
		if not suspended and _t >= _hush_until:
			play_fidget()
		_next_fid = _t + rng.randf_range(4.0, 9.0) * fidget_scale
	tree.advance(dt)

## Huidige houding: proxy-naam -> lokale Basis, plus "_hips" (Vector3, in dijbeenlengtes).
func pose(out: Dictionary) -> void:
	for k in _nodes:
		out[k] = Basis(_nodes[k].quaternion)
	out["_hips"] = _nodes["Hips"].position
