extends "case_base.gd"
## Vertalingen: Engels is vast, elke tr()-tekst staat in het .pot-bestand en er is geen Nederlands in de UI-teksten.

const Extract = preload("res://tools/i18n_extract.gd")

func test_taal_is_engels() -> void:
	assert_eq(TranslationServer.get_locale().left(2), "en")
	assert_eq(TranslationServer.translate("Play vs Bots"), "Play vs Bots")

func test_pot_is_actueel() -> void:
	var found := Extract.collect()
	assert_gt(found.size(), 150, "veel teksten gevonden")
	var pot := FileAccess.get_file_as_string(Extract.POT_PATH).replace("\r", "")
	assert_eq(pot, Extract.build_pot(found), "localization/velvet_table.pot is verouderd: draai tools/i18n_extract.gd")

func test_geen_nederlands_in_teksten() -> void:
	var found := Extract.collect()
	var dutch := RegEx.create_from_string("(?i)\\b(speel|instellingen|afsluiten|beurt|jouw|tafel|verbinden|zoeken|fiches|stemming|terug|opslaan|spelers|wint|past|callt|naar de|het|een|niet|voor)\\b")
	for id in found:
		assert_true(dutch.search(id) == null, "Nederlands in tekst: " + id)
