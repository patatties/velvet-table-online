# Velvet Table

Een realistisch 3D-pokerspel met speelgeld (geen echt geld), gebouwd in Godot 4.
Texas Hold'em tegen bots, via LAN en later online via Steam, met VR-ondersteuning (OpenXR) als doel.

Status: prototype in ontwikkeling.

## Taal

Het spel is volledig Engels ("Velvet Table: play-money poker. No real money."). Teksten staan in de code als `tr("English text")` (gettext-stijl: de Engelse tekst is de sleutel) en de taal staat vast op Engels (`locale/test` in `project.godot`). `localization/velvet_table.pot` is het vertaalsjabloon (opnieuw maken met `godot_console --headless --path . --script tools/i18n_extract.gd`; `tests/test_i18n.gd` controleert dat het actueel is). Een nieuwe taal: `localization/<taal>.po` maken, onder Project > Instellingen > Lokalisatie toevoegen en `locale/test` aanpassen. Handnamen en actielog worden bij de ontvanger opgebouwd; het netwerkprotocol stuurt alleen codes en kaarten, op een paar vrije-tekstvelden na (reden van weigeren/sluiten, handomschrijving als terugval) die in de taal van de host staan.

## Starten

- Spelen: `godot --path .` (hoofdmenu: "Play vs Bots", "Play on LAN", "Choose Character", "Character Creator", "Settings", "Quit").
- Besturing aan tafel: knoppen of F (fold), C (check/call), R (bet/raise), A (all-in), Tab (camera), Esc (menu).
- Tests: `godot_console --headless --path . --script tests/run_tests.gd`
- Testmodus (na `--`): `--test --windowed --mute --no-input-capture --autoplay N [--bots K --stack S --seed N --fast --screenshot pad]`
  De testmodus is altijd stil; met `--sound` hoor je het geluid toch. Screenshots: `--screenshot pad --screenshot-quit` met `--view overview|close:N|pose:px,py,pz,tx,ty,tz|auto:result` (uitslag na de eerste showdown) en `--time 0..1 --freeze-time`.
- Geluid en muziek: eigen synthese (`tools/make_audio.gd`, opnieuw maken met `godot_console --headless --path . --script tools/make_audio.gd`). Instellingen: volume totaal, muziek, effecten, omgeving (zee, wind, meeuwen, kraken); verder "Fast animations", "Camera reacts to all-in" en "Own cards in the HUD".
- Stemmen: de personages zeggen hun handelingen hardop ("Check.", "Raise to four hundred.", "All in!") en af en toe iets aan tafel ("Good luck, everyone.", "Nice hand.", "Thank you."); elk personage een eigen stem, ruimtelijk vanaf de stoel, met een kleine mondbeweging. Een dealerstem meldt de kaarten (flop, turn, river), jouw beurt en desgewenst alle handelingen en de winnaar (handig om het spel op geluid te volgen, ook later bij open mic). Instellingen: "Voices" (volume), "Character voices" (handelingen + praat / alleen handelingen / uit) en "Dealer announces" (uit / kaarten en jouw beurt / alles). In de Character Creator kies je een stem (met "Listen") of spreek je zelf in via de microfoon (9 zinnen, opgeslagen in `Documenten\My Games\Velvet Table\voice\`; bedragen en overgeslagen zinnen spreekt je automatische stem). In LAN gaat je stemkeuze mee (veld `vc`); eigen opnames hoor je voorlopig alleen zelf. De clips zijn gemaakt met ElevenLabs (eigen ontworpen stemmen, model eleven_v4; knippen met `tools/voices/build_voices.py`, cast in `tools/voices/cast.json`) en staan als Ogg Vorbis met de extensie `.vox` in `assets/voices/` (geen Godot-import; het spel laadt de bytes zelf).
- Hoofdmenu: het jachtdek bij zonsondergang als 3D-achtergrond; zwarte overgang naar de tafel.
- Personages: realistische mensen (Microsoft Rocketbox, MIT; zie Credits). Hoofdmenu "Choose Character" (12 presets) en "Character Creator" (basispersonage, naam, bril; 3D-voorvertoning, slepen om te draaien); opgeslagen in `Documenten\My Games\Velvet Table\config\avatar.cfg`. Aan tafel: toets E opent het menu met stemmingen (1-5) en emotes (6-9, 0). In LAN zien anderen je personage, stemming en emotes.
- Instellingen en logs: `Documenten\My Games\Velvet Table\{config,logs}\`.

## LAN spelen

Geen eigen servers: één speler is de host en draait de tafel; de anderen verbinden met hem.

1. Hoofdmenu > **Play on LAN**. Vul je naam in (wordt onthouden).
2. **Host a Table**: kies naam, aantal stoelen (2-6), startstack (blinds horen erbij) en eventueel bots voor lege stoelen.
   In de wachtkamer zie je wie er aan tafel zit en je ip-adres; klik **Start** zodra er minstens 2 spelers (of bots) zijn.
3. Meedoen: **Find Tables** toont tafels op het netwerk (UDP-beacon), of **Connect to IP** met `ip` of `ip:poort`.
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

## Versie, bouwen en updates

- **Versie:** één bron: `application/config/version` in `project.godot` (semver). Het hoofdmenu toont `v0.1.0` in een release-build en `v0.1.0-dev+<hash>` in een ontwikkelbuild. `twofly.json` moet dezelfde versie hebben (het buildscript controleert dat).
- **Bouwen:** `powershell -File tools\build.ps1` draait de tests, schrijft `build_info.json`, exporteert Windows (`Velvet Table.exe`, pck ingebed) en maakt in `..\work\build\<versie>\release\`: `VelvetTable-<versie>-windows-x64.zip`, `checksums.txt` (SHA-256) en `twofly.json`. **Linux-ondersteuning is geschrapt (19-12-2026); er worden geen Linux-assets meer gebouwd of gepubliceerd.** **Deze bestandsnamen, de tag `v<versie>` en de regels `<sha256>  <bestand>` zijn vast:** uitgebrachte versies vinden hun updates eraan. `tools\pack_release.ps1` controleert de vorm. Vereist Godot 4.8-stable met export templates (zie `work\notes\tools.md`). Opties: `-Dev` (dev-label), `-SkipTests` (alleen met `-Dev`), `-Godot <pad>`. Het script maakt geen tags of releases; dat doet de release-agent. macOS staat alleen als (ongetekende) preset klaar, Android/Quest is nog niet opgezet.
- **Huisstijl "Emerald Salon":** het gekozen ontwerp (logo, icoon, kaartdeck "Laurel Royale") staat in `assets/brand/set/bron/`. `node tools/brand/render_masters.mjs` maakt daar met headless Edge de masters in `assets/brand/set/` van (zonder de gloed van het ontwerp); `godot_console --headless --path . --script tools/brand/make_brand.gd` maakt er de speltexturen van (menulogo, opstartscherm, opdruk op vilt en fiches, beide kaartruggen). De kaartrug is te kiezen onder Settings > Card deck: Laurel Royale (standaard) of Bordeaux.
- **Icoon:** `assets/icon/velvet_table.ico` (16/24/32/48/64/128/256 px) wordt gemaakt door `tools/make_icon.gd` (`godot_console --headless --path . --script tools/make_icon.gd`); tot en met 64 px een eigen, vettere tekening zodat het klein leesbaar blijft.
- **Auto-update:** bij het starten (achtergrond-thread, ± 3 s time-out) leest het spel `https://github.com/patatties/velvet-table-online/releases/latest/download/checksums.txt`: de versie staat in de bestandsnamen daarin. Alleen als dat niet lukt, vraagt het de GitHub-API (`releases/latest`); die laat zonder inlog maar 60 verzoeken per uur per internetaansluiting toe. Is er een nieuwere versie, dan wordt het pakket voor dit platform gedownload naar `Documenten\My Games\Velvet Table\cache\update\`, de SHA-256 vergeleken met `checksums.txt` uit de vaste map van die release (`releases/download/v<versie>/`) (klopt het niet: niet installeren), de nieuwe exe klaargezet als `Velvet Table.exe.new`, en verschijnt "Update v… is ready" met "Restart now". Pas bij het afsluiten of "Restart now" wordt gewisseld (draaiende exe wordt `.old`); tijdens het spelen nooit, want het spel leest al zijn data uit die exe. Is het spel afgebroken voor dat kon, dan controleert de volgende start de SHA-256 opnieuw, wisselt en herstart meteen. `.old` wordt bij de volgende start opgeruimd. Geen internet, GitHub onbereikbaar of een niet-beschrijfbare exe-map: het spel start gewoon (zie het log). Uitzetten: instelling **Defer updates** (Settings), opdrachtregel `--no-update`; testmodus (`--test`) en de editor updaten nooit.
- **TwoFly:** `twofly.json` in de root beschrijft het spel voor de launcher: `type: game` (eigen spel, geen vanilla en geen repack), entry `Velvet Table.exe`, updates via GitHub Releases van `patatties/velvet-table-online`, saves in `Documenten\My Games\Velvet Table`, LAN ja, Steam nog niet (AppID 480 gereserveerd).
- **Opdrachtregel van de exe:** opties voor het spel staan na `--`, omdat Godot zelf ook opties kent (bv. `--test`): `"Velvet Table.exe" -- --test --windowed --mute --no-input-capture --autoplay 3 --no-update`.

## Credits
- Lettertypes: [Cormorant Garamond](https://github.com/google/fonts/tree/main/ofl/cormorantgaramond) (Copyright 2015 the Cormorant Project Authors) en [Jost](https://github.com/google/fonts/tree/main/ofl/jost) (Copyright 2020 The Jost Project Authors), beide SIL Open Font License 1.1; zie `assets/fonts/`.
- Geluid en muziek: eigen werk, procedureel gemaakt (geen samples van derden); zie `assets/audio/LICENSE.txt`.
- Stemmen: synthetisch, gemaakt met [ElevenLabs](https://elevenlabs.io) (betaald abonnement met commercieel gebruik); de 17 stemmen zijn zelf ontworpen met Voice Design, geen kloon of nabootsing van bestaande personen of spellen. Zie `assets/voices/LICENSE.txt`.
- Personages: [Microsoft Rocketbox Avatar Library](https://github.com/microsoft/Microsoft-Rocketbox), Copyright (c) 2020 Microsoft, MIT-licentie. Licentietekst en gebruikte modellen: `assets/avatars/LICENSE-Rocketbox.txt`. Omgezet met `tools/import_rocketbox.gd` (textures verkleind naar WebP, 25 ARKit-blendshapes per gezicht). De oude procedurele personages blijven als fallback (model -1, of als de modelbestanden ontbreken).
