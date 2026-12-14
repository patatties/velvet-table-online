extends RefCounted
## AvatarBuilder: interface om uit een AvatarAppearance een Node3D te bouwen.
## Elke implementatie levert een Node3D (voeten op y=0, kijkt naar -Z) met meta "rig" = AvatarRig-compatibel object
## (zie avatar_rig.gd: de methoden waarmee AvatarActor het personage aanstuurt).
##
## Implementaties:
##  - ProceduralAvatarBuilder (nu): alles uit code, eigen node-hierarchie met humanoid-botnamen.
##  - Later: GltfAvatarBuilder voor geriggde CC0-personages (Quaternius/MakeHuman, glTF met humanoid-skelet).
##    Dat laadt het model, koppelt de humanoid-bones aan dezelfde rig-methoden (Skeleton3D-poses i.p.v. Node3D-rotaties),
##    mapt AvatarAppearance op materialen/varianten, en laat AvatarActor/gebaren/stemmingen ongewijzigd.

func build(_app) -> Node3D:
	push_error("AvatarBuilder.build() is niet geimplementeerd")
	return Node3D.new()

static func rig_of(avatar: Node) -> RefCounted:
	return avatar.get_meta("rig") if avatar != null and avatar.has_meta("rig") else null
