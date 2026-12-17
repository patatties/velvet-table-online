extends RefCounted
## Losse spullen van een emote of truc (fiches, glas). Alles wat hier is aangemeld verdwijnt vanzelf als het gebaar klaar is
## of wordt afgebroken door een inzet, fold of beurt.

const META := "emote_props"

## Hangt node aan een bot-proxy van het personage ("RightHand", "LeftHand", "Head", ...), of met bone = "" aan de actor zelf.
static func add(actor, node: Node3D, bone := "RightHand") -> Node3D:
	var to: Node3D = actor if bone == "" else actor.rig.bone(bone)
	to.add_child(node)
	var l: Array = actor.get_meta(META, [])
	l.append(node)
	actor.set_meta(META, l)
	return node

static func clear(actor) -> void:
	if not actor.has_meta(META):
		return
	for n in actor.get_meta(META):
		if is_instance_valid(n):
			n.queue_free()
	actor.remove_meta(META)
