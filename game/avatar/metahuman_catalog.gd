extends RefCounted
## MetaHumanCatalog: de Epic MetaHuman-personages (proef). De assets staan NIET in git (Unreal Engine EULA, zie
## work\notes\metahuman.md, optie A): tools/import_metahuman.gd schrijft ze naar res://assets_private/metahuman/<id>/
## (in .gitignore). Ontbreken ze, dan is het personage niet beschikbaar en valt het spel terug op Rocketbox.
##
## Attributie (Unreal Engine EULA 5.9, §9(a)); hoort in de credits zodra er MetaHumans in een build zitten:
const ATTRIBUTION := [
	"Velvet Table uses Unreal® Engine. Unreal® is a trademark or registered trademark of Epic Games, Inc. in the United States of America and elsewhere.",
	"Unreal® Engine, Copyright 1998 - 2026, Epic Games, Inc. All rights reserved.",
]
## Disclaimer (§4): eindgebruikers krijgen de Epic-technologie zonder garanties.
const DISCLAIMER := "MetaHuman assets are Licensed Technology under the Unreal Engine End User License Agreement and are provided without any representations, warranties, conditions or liabilities from Epic Games."

const Appearance = preload("avatar_appearance.gd")
const DIR := "res://assets_private/metahuman/"

## id, frame (m/f: welke mocap-set), naam, body (optioneel: Rocketbox-lichaam in pak waarop het MetaHuman-hoofd komt,
## zie MetaHumanAvatarBuilder.build_hybrid; zonder "body" het eigen MetaHuman-lichaam). "archetype" = het standaardgezicht/-lichaam van MetaHuman Creator zonder
## eigen texturen (alleen om de pijplijn te testen); "mh01" = de echte proef-MetaHuman.
const MODELS := [
	{"id": "mh01", "frame": "m", "name": "Victor", "body": "bm01"},
	{"id": "archetype", "frame": "f", "name": "Archetype"},
]

static func scene_path(id: String) -> String:
	return DIR + id + "/" + id + ".scn"

static func dir_of(id: String) -> String:
	return DIR + id + "/"

static func entry(id: String) -> Dictionary:
	for e in MODELS:
		if e["id"] == id:
			return e
	return {}

static func available(id: String) -> bool:
	return not entry(id).is_empty() and ResourceLoader.exists(scene_path(id))

## Eerste beschikbare MetaHuman (voorkeur: de volgorde van MODELS), of "" als er geen is.
static func first_available() -> String:
	for e in MODELS:
		if available(e["id"]):
			return e["id"]
	return ""

## Zet de naam die bij de MetaHuman hoort op plek k van de botnamen (naam, stem en tells volgen uit de naam: anders
## praat een man met de stem van Isa). Is die naam bezet door de speler, dan een andere naam van hetzelfde geslacht.
static func seat_name_first(names: Array, k: int, id := "") -> void:
	if k < 0 or k >= names.size():
		return
	var mid := id if id != "" else first_available()
	if not available(mid):
		return
	var e := entry(mid)
	var j := names.find(e["name"])
	if j < 0:
		for n in names.size():
			var pr = Appearance.preset_by_name(names[n])
			if pr != null and pr.frame == e["frame"]:
				j = n
				break
	if j >= 0:
		var t = names[k]
		names[k] = names[j]
		names[j] = t
