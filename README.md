# Velvet Table

Een realistisch 3D-pokerspel met speelgeld (geen echt geld), gebouwd in Godot 4.
Texas Hold'em tegen bots, via LAN en later online via Steam, met VR-ondersteuning (OpenXR) als doel.

Status: prototype in ontwikkeling.

## Starten

- Spelen: `godot --path .` (hoofdmenu: "Speel tegen bots", "Speel op LAN", Instellingen, Afsluiten).
- Besturing aan tafel: knoppen of F (fold), C (check/call), R (bet/raise), A (all-in), Tab (camera), Esc (menu).
- Tests: `godot_console --headless --path . --script tests/run_tests.gd`
- Testmodus (na `--`): `--test --windowed --mute --no-input-capture --autoplay N [--bots K --stack S --seed N --fast --screenshot pad]`
- Personages: hoofdmenu "Kies personage" (8 presets) en "Character creator" (3D-voorvertoning, slepen om te draaien); opgeslagen in `Documenten\My Games\Velvet Table\config\avatar.cfg`. Aan tafel: toets E opent het menu met stemmingen (1-5) en emotes (6-9, 0). In LAN zien anderen je personage, stemming en emotes.
- Instellingen en logs: `Documenten\My Games\Velvet Table\{config,logs}\`.

## LAN spelen

Geen eigen servers: één speler is de host en draait de tafel; de anderen verbinden met hem.

1. Hoofdmenu > **Speel op LAN**. Vul je naam in (wordt onthouden).
2. **Tafel hosten**: kies naam, aantal stoelen (2-6), startstack (blinds horen erbij) en eventueel bots voor lege stoelen.
   In de wachtkamer zie je wie er aan tafel zit en je ip-adres; klik **Start** zodra er minstens 2 spelers (of bots) zijn.
3. Meedoen: **Tafels zoeken** toont tafels op het netwerk (UDP-beacon), of **Verbinden met IP** met `ip` of `ip:poort`.
   Een tafel met een andere versie (protocol) wordt getoond, maar je kunt er niet aan meedoen.

- Poort: 47610 (UDP, ENet). Ontdekken: UDP-beacon op poort 47611. Windows Firewall kan bij de eerste keer hosten om toestemming vragen.
- Meedoen tijdens het spel kan: je krijgt een vrije stoel en speelt vanaf de volgende hand mee.
- Verbinding weg: je stoel blijft 60 s staan (je wordt automatisch gecheckt of gefold); de client verbindt vanzelf opnieuw.
- Host weg: de tafel stopt met een melding (host-migratie komt later).
- Personage-opties (testmodus): `--avatar NAAM` (preset), `--screen lineup|creator|presets [--preset N --pose standing|seated --frame full|bust|portrait --mood N --emote nod|thumb|applaud|shake|chip]`.
- Opdrachtregel (na `--`): `--host [--port P --bind IP --min-players K --table-name T]`, `--join ip:poort`, `--name N`.
  Met `--test --autoplay N` speelt je eigen stoel via bot-logica en start de host vanzelf zodra `--min-players` mensen aan tafel zitten:

      godot_console --headless --path . -- --test --windowed --mute --no-input-capture --host --bind 127.0.0.1 --min-players 2 --autoplay 6 --fast --bots 1 --name Hester
      godot_console --headless --path . -- --test --windowed --mute --no-input-capture --join 127.0.0.1:47610 --autoplay 6 --fast --name Joris

- Tests: `tests/test_net_protocol.gd` (validatie, view-filtering), `tests/test_net_lan.gd` (host + 2 clients via ENet op loopback,
  reconnect, ander proto, rommel, host weg), `tests/test_net_processes.gd` (host en client als aparte processen).
  Alleen netwerktests: `godot_console --headless --path . --script tests/run_tests.gd -- --filter net`.
- Protocolbeschrijving: zie `net/protocol.gd` (schema's) en de projectnotities.
