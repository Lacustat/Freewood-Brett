# Freewood-Brett

**Deutsch & English · German & English.** Autor · Author: Lacustat. Version 0.6.2 · Interface 16001 (World of Warcraft: Forever).

![Board](https://github.com/Lacustat/Freewood-OctoWoW-Bilder/blob/main/board.jpg)

## Inhalt · Contents
- [Deutsch](#deutsch)
- [English](#english)
- [Tastenbelegung · Key bindings](#tastenbelegung--key-bindings)

## Deutsch

### Was ist das?
Das Auftragsbrett: Spieler stellen eigene Aufträge (aus dem Creator) ein, andere sehen sie, nehmen sie an und bewerten sie. Es baut auf Core, Codex und Creator auf.

### Funktionen
- Aufträge einstellen, durchsuchen, annehmen, abgeben; Bewertungen.
- Verteilung über Gilde, Gruppe und Schlachtzug (der versteckte Kanal ist aus, weil Forever dort kein Senden erlaubt); weitergegebene Meldungen zählen erst, wenn zwei verschiedene Spieler sie bestätigen.
- Melden, Löschen und Sperren: Berechtigte (Eigentümer, Moderator, mit dem Modul Dev) können Aufträge löschen und Spieler sperren.
- Nachnahme-Schutz: der vereinbarte Preis wird geprüft, bevor der Auftrag abgeschlossen wird; bei Abweichung wird die Annahme verweigert.
- Wildtierdaten per Brief: werden immer geteilt; ein Import-Dialog im Briefkasten übernimmt sie.

### Abhängigkeiten
- Benötigt: `Freewood-Core`, `Freewood-Codex`, `Freewood-Creator`
- Optional: `Freewood-Dev`, `Freewood-Beasts`

### Befehle
- `/fwbrett`: Reiter öffnen

### Installation
Den Ordner `Freewood-Brett` nach `World of Warcraft\_forever_\Interface\AddOns\` kopieren. Neue Dateien lädt das Spiel erst nach einem kompletten Neustart; ein `/reload` genügt nur, wenn sich bestehende Dateien geändert haben. Fehler sichtbar machen: `/console scriptErrors 1`, danach `/reload`.

### Hinweise

- Noch nicht im Live-Betrieb mit zwei Spielern getestet (Checkliste im Projekt). Die Texte in Nachrichten enthalten nie die Zeichen `|`, `~` und `,`.

### Lizenz
GPL-3.0, siehe `LICENSE`.

---

## English

### What is it?
The job board: players post their own jobs (made with the Creator), others see them, accept them and rate them. It builds on Core, Codex and Creator.

### Features
- Post, browse, accept and turn in jobs; ratings.
- Distribution via guild, party and raid (the hidden channel is off because Forever does not allow sending there); relayed messages only count once two different players confirm them.
- Report, delete and block: authorised users (owner, moderator, with the Dev module) can delete jobs and block players.
- Cash-on-delivery protection: the agreed price is checked before the job is completed; on a mismatch the acceptance is refused.
- Beast data by letter: always shared; an import dialog at the mailbox takes it over.

### Dependencies
- Required: `Freewood-Core`, `Freewood-Codex`, `Freewood-Creator`
- Optional: `Freewood-Dev`, `Freewood-Beasts`

### Commands
- `/fwbrett`: Reiter öffnen

### Installation
Copy the folder `Freewood-Brett` to `World of Warcraft\_forever_\Interface\AddOns\`. New files only load after a full game restart; a `/reload` is enough only when existing files changed. To see errors: `/console scriptErrors 1`, then `/reload`.

### Notes

- Not yet tested live with two players (checklist in the project). Message texts never contain the characters `|`, `~` and `,`.

### License
GPL-3.0, see `LICENSE`.

## Tastenbelegung · Key bindings
**DE:** Unter Optionen > Tastaturbelegung gibt es einen eigenen Abschnitt für dieses Modul. Dort lässt sich eine Taste zum Öffnen und Schließen des Reiters belegen (zum Beispiel J für die Gilde). Ist der Reiter schon offen, schließt dieselbe Taste das Fenster. Nach der Installation einmal das Spiel neu starten, damit die neue Datei Bindings.xml gelesen wird.
**EN:** Options > Key Bindings has its own section for this module. Bind a key to open and close the tab (for example J for the guild). If the tab is already open, the same key closes the window. Restart the game once after installing so the new Bindings.xml file is read.
