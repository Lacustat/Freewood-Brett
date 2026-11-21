# Freewood-Brett

**Deutsch & English · German & English.** Autor · Author: Lacustat. Version 0.8.0 · Interface 16001 (World of Warcraft: Forever).

![Board](https://github.com/Lacustat/Freewood-OctoWoW-Bilder/blob/main/board.jpg)

## Inhalt · Contents
- [Deutsch](#deutsch)
- [English](#english)
- [Tastenbelegung · Key bindings](#tastenbelegung--key-bindings)

## Deutsch

### Was ist das?
Das Auftragsbrett: Spieler stellen eigene Aufträge (aus dem Creator) ein, andere sehen sie, nehmen sie an und bewerten sie. Es baut auf Core, Codex und Creator auf.

### Funktionen
- Ab 0.8.0: Erklärung der geteilten Inhalte als goldenes „i“ hinter der Überschrift (braucht Core 0.58.0), die Liste rückt hoch. Im Spiel ungeprüft.
- Ab 0.7.5: Eigener Realm über den Core; Anwesenheit unter „name-“ wird beim Anmelden auf den eigenen Realm umgeschrieben (Forever_Failure F-37).
- Aufträge einstellen, durchsuchen, annehmen, abgeben; Bewertungen.
- Verteilung über Gilde, Gruppe und Schlachtzug (der versteckte Kanal ist aus, weil Forever dort kein Senden erlaubt); weitergegebene Meldungen zählen erst, wenn zwei verschiedene Spieler sie bestätigen.
- Melden, Löschen und Sperren: Berechtigte (Eigentümer, Moderator, mit dem Modul Dev) können Aufträge löschen und Spieler sperren.
- Nachnahme-Schutz: der vereinbarte Preis wird geprüft, bevor der Auftrag abgeschlossen wird; bei Abweichung wird die Annahme verweigert.
- Wildtierdaten per Brief: werden immer geteilt; ein Import-Dialog im Briefkasten übernimmt sie.
- Neu in 0.7.0: Herausforderungen und eigene Erfolge aus dem Creator lassen sich aufs Brett stellen (Knopf „Aufs Brett“ im Creator). Andere sehen sie im Reiter „Brett: Neues“ und übernehmen sie mit einem Klick in ihre Liste (Core: Reiter „Herausforderungen“ / „Erfolge“). Es werden nur reine Daten übertragen, nie Code; jede Definition wird beim Empfang vom Core gegen die feste Liste geprüft (Datei `BrettShare.lua`, Nachrichten `H` und `G`). Der Absender setzt das Spiel; gesperrte Spieler werden ignoriert. Noch ohne Weitergabe über Dritte und ohne Prüfpflicht (das gibt es bisher nur für Quests). Test: `texlua tests/share_test.lua` (Core-Ordner per `FW_CORE`). Ungeprüft im Spiel.

### Abhängigkeiten
- Benötigt: `Freewood-Core`, `Freewood-Codex`, `Freewood-Creator`
- Optional: `Freewood-Dev`, `Freewood-Beasts`

### Befehle
- `/fwbrett`: Reiter öffnen

### Installation
Den Ordner `Freewood-Brett` nach `World of Warcraft\_forever_\Interface\AddOns\` kopieren. Neue Dateien lädt das Spiel erst nach einem kompletten Neustart; ein `/reload` genügt nur, wenn sich bestehende Dateien geändert haben. Fehler sichtbar machen: `/console scriptErrors 1`, danach `/reload`.

### Hinweise

- 0.7.2: Brett prüft Nachnahme nur noch, wenn die Einstellung in Freewood-Mail an ist (Standard jetzt aus).
- 0.7.1: Die Nachnahme-Prüfung sperrt das Entnehmen im Blizzard-Briefkasten nicht mehr, sie zeigt nur noch einen roten Hinweis (zu hoch oder kein Auftrag dazu). Sie lässt sich in den Einstellungen von Freewood-Mail ausschalten („Nachnahme mit dem Brett prüfen“). Ungeprüft im Spiel.
- Noch nicht im Live-Betrieb mit zwei Spielern getestet (Checkliste im Projekt). Die Texte in Nachrichten enthalten nie die Zeichen `|`, `~` und `,`.

### Lizenz
GPL-3.0, siehe `LICENSE`.

---

## English

### What is it?
The job board: players post their own jobs (made with the Creator), others see them, accept them and rate them. It builds on Core, Codex and Creator.

### Features
- Since 0.8.0: explanation of shared content as the golden "i" behind the heading (needs Core 0.58.0), the list moves up. Not verified in game.
- Since 0.7.5: own realm via the Core; presence under "name-" is rewritten to the own realm on login (Forever_Failure F-37).
- Post, browse, accept and turn in jobs; ratings.
- Distribution via guild, party and raid (the hidden channel is off because Forever does not allow sending there); relayed messages only count once two different players confirm them.
- Report, delete and block: authorised users (owner, moderator, with the Dev module) can delete jobs and block players.
- Cash-on-delivery protection: the agreed price is checked before the job is completed; on a mismatch the acceptance is refused.
- Beast data by letter: always shared; an import dialog at the mailbox takes it over.
- New in 0.7.0: challenges and custom achievements from the Creator can be posted on the board (button "Post on board" in the Creator). Others see them in the "Board: New" tab and take them over into their own list with one click (Core: "Challenges" / "Achievements" tabs). Only plain data is transferred, never code; on receipt the Core checks every definition against the fixed list (file `BrettShare.lua`, messages `H` and `G`). The game sets the sender; blocked players are ignored. No relaying through third parties and no review requirement yet (those exist for quests only). Test: `texlua tests/share_test.lua` (Core folder via `FW_CORE`). Unchecked in game.

### Dependencies
- Required: `Freewood-Core`, `Freewood-Codex`, `Freewood-Creator`
- Optional: `Freewood-Dev`, `Freewood-Beasts`

### Commands
- `/fwbrett`: Reiter öffnen

### Installation
Copy the folder `Freewood-Brett` to `World of Warcraft\_forever_\Interface\AddOns\`. New files only load after a full game restart; a `/reload` is enough only when existing files changed. To see errors: `/console scriptErrors 1`, then `/reload`.

### Notes

- 0.7.2: Board only checks cash on delivery when the setting in Freewood-Mail is on (default now off).
- 0.7.1: The cash-on-delivery check no longer blocks taking items in the Blizzard mailbox, it only shows a red note (too high or no quest for it). It can be switched off in the Freewood-Mail settings ("Check cash on delivery against the board"). Unchecked in game.
- Not yet tested live with two players (checklist in the project). Message texts never contain the characters `|`, `~` and `,`.

### License
GPL-3.0, see `LICENSE`.

## Tastenbelegung · Key bindings
**DE:** Unter Optionen > Tastaturbelegung gibt es einen eigenen Abschnitt für dieses Modul. Dort lässt sich eine Taste zum Öffnen und Schließen des Reiters belegen (zum Beispiel J für die Gilde). Ist der Reiter schon offen, schließt dieselbe Taste das Fenster. Nach der Installation einmal das Spiel neu starten, damit die neue Datei Bindings.xml gelesen wird.
**EN:** Options > Key Bindings has its own section for this module. Bind a key to open and close the tab (for example J for the guild). If the tab is already open, the same key closes the window. Restart the game once after installing so the new Bindings.xml file is read.
