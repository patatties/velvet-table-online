extends "case_base.gd"
## De dealer: altijd een vrouw (zo is de stem) in dealerkleding, nooit tegelijk speler of gast, en op LAN voor iedereen dezelfde.

const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Dealer = preload("res://game/dealer.gd")
const DealerActor = preload("res://game/avatar/dealer_actor.gd")
const TableView = preload("res://game/table_view.gd")
const NetHost = preload("res://net/net_host.gd")
const NetTableController = preload("res://game/net_table_controller.gd")
const TableMirror = preload("res://net/table_mirror.gd")

func _id(m: int) -> String:
	return str(Catalog.entry(m).get("id"))

func test_elk_dealermodel_is_een_vrouw_in_dealerkleding() -> void:
	assert_true(Catalog.DEALERS.size() > Catalog.DEALERS_RESERVED, "ook reserve als mensen de vaste dealers kiezen")
	for id in Catalog.DEALERS:
		var i := Catalog.index_of(id)
		assert_eq(Catalog.entry(i).get("frame"), "f", "%s is een vrouw" % id)
		assert_true(Catalog.available(i), "%s bestaat" % id)
		var p: String = Dealer.TEX_DIR + id + "_body_color.webp"
		assert_true(ResourceLoader.exists(p), "%s heeft dealerkleding" % id)
		if not ResourceLoader.exists(p):
			continue
		# mouw kraakhelder wit (geen grijs), romp (naast de knoopsluiting) diep zwart
		var im: Image = load(p).get_image()
		if im.is_compressed():
			im.decompress()
		for u in [0.2, 0.8]:
			var sleeve := im.get_pixel(int(u * im.get_width()), int(0.38 * im.get_height()))
			assert_true(sleeve.get_luminance() > 0.75 and sleeve.s < 0.15, "%s: kraakheldere witte mouw (%s)" % [id, sleeve])
		for at in [Vector2(0.4, 0.68), Vector2(0.6, 0.68), Vector2(0.45, 0.25)]:
			var vest := im.get_pixel(int(at.x * im.get_width()), int(at.y * im.get_height()))
			assert_true(vest.get_luminance() < 0.2, "%s: zwart vest op %s (%s)" % [id, at, vest])

## De dealer is geen poppetje: kin omhoog (tegen de mocap-tafelhouding in), een vlinderdas op de kraag en een
## barkruk in plaats van een bureaustoel met rugleuning.
func test_dealer_ziet_eruit_als_een_casino_dealer() -> void:
	assert_gt(DealerActor.HEAD_LIFT, 0.05, "de dealer houdt zijn kin hoger dan de tafel-mocap")
	assert_true(DealerActor.HEAD_LIFT <= 0.16, "maar niet te ver omhoog (review VT-065)")
	assert_gt(DealerActor.NECK_LIFT, 0.0, "en zijn nek iets gestrekt")
	var a = DealerActor.new()
	a._make_bowtie()
	assert_true(a._bowtie != null and a._bowtie.name == "BowTie", "vlinderdas op de kraag")
	assert_true(a._bowtie != null and a._bowtie.get_child_count() == 2, "twee vleugels en een knoop")
	if a._bowtie != null and a._bowtie.get_child_count() > 0:
		var mi: MeshInstance3D = a._bowtie.get_child(0)
		assert_true(mi.mesh != null and mi.mesh.get_surface_count() > 0, "de vlinderdas heeft een mes")
		assert_true(mi.material_override is StandardMaterial3D and (mi.material_override as StandardMaterial3D).albedo_color.v < 0.1, "zwart satijn")
	a.free()

## Elke keuze van de mens(en), met bots erbij: de dealer zit niet aan tafel en draagt dealerkleding.
func test_dealer_zit_nooit_ook_aan_tafel() -> void:
	var n := Catalog.count()
	for a in range(-1, n):
		for b in range(-1, n):
			var names := AvatarAppearance.bot_names([a, b])
			assert_true(names.size() >= 5, "genoeg bots bij %d en %d" % [a, b])
			var used := {a: true, b: true}
			var d := Catalog.dealer_for(used)
			for nm in names:
				var m: int = AvatarAppearance.preset_by_name(nm).model
				assert_true(not used.has(m), "bot %s heeft niet de look van een mens" % nm)
				assert_true(not Catalog.is_dealer_only(m), "bot %s is geen vaste dealer" % nm)
				used[m] = true
			assert_eq(Catalog.dealer_for(used), d, "de bots veranderen de dealer niet (%d, %d)" % [a, b])
			assert_true(not (d in [a, b]) and _id(d) in Catalog.DEALERS, "dealer %s bij %d en %d" % [_id(d), a, b])
	assert_eq(_id(Catalog.dealer_for({})), "bf01", "vrije tafel: de vaste dealer")
	assert_eq(_id(Catalog.dealer_for({Catalog.index_of("bf01"): true})), "fa09", "mens speelt haar: de andere vaste dealer")
	var all := {}
	for i in n:
		all[i] = true
	assert_true(_id(Catalog.dealer_for(all)) in Catalog.DEALERS, "alles bezet: nog steeds een vrouw in dealerkleding")

func _meta(host, seat: int, model: int) -> void:
	var app = AvatarAppearance.preset_for_model(model)
	host.meta[seat].merge({"kind": "human", "name": app.name, "conn": true, "app": app.to_wire()}, true)

func _table_of(host, seat: int):
	var c = NetTableController.new()
	c.table = TableMirror.new()
	c.table.follow_me = true
	c.table.apply(host._state_for(seat))
	return c

func _dealer(c) -> String:
	return _id(Catalog.dealer_for(TableView.models_at(c, c.table.seats.size())))

func test_lan_iedereen_dezelfde_dealer() -> void:
	var host := NetHost.new()
	host.max_players = 6
	host.num_bots = 1
	host.rng_seed = 3
	assert_eq(host.open(null), "")
	_meta(host, 0, Catalog.index_of("bm01"))
	_meta(host, 1, Catalog.index_of("bm02"))
	assert_true(host.start_game())
	var tables := [_table_of(host, 0), _table_of(host, 1)]
	for c in tables:
		assert_eq(_dealer(c), "bf01", "lege stoelen tellen niet mee")
	# tussen de handen komt iemand binnen als de vaste dealer: bestaande spelers horen dat alleen via de lobby
	var looks: Array = [tables[0].seat_appearance(0).key(), tables[1].seat_appearance(0).key()]
	_meta(host, 4, Catalog.index_of("bf01"))
	for c in tables:
		c._on_lobby(host.lobby_msg())
	tables.append(_table_of(host, 4))
	for c in tables:
		assert_eq(_dealer(c), "fa09", "nieuwkomer is bf01: de andere dealer, bij iedereen")
	assert_eq([tables[0].seat_appearance(0).key(), tables[1].seat_appearance(0).key()], looks, "bestaande spelers houden hun personage")
	assert_eq(tables[2].seat_appearance(0).model, Catalog.index_of("bf01"), "de nieuwkomer krijgt haar eigen keuze")
	# en weer weg
	host.meta[4] = host._empty_meta()
	tables.pop_back().free()
	tables.append(_table_of(host, 1))
	for c in tables:
		c._on_lobby(host.lobby_msg())
		assert_eq(_dealer(c), "bf01", "weer vrij: de vaste dealer, bij iedereen")
	for c in tables:
		c.free()
