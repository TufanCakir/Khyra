# Khyra

Khyra ist ein lokaler Code-Editor für iPhone und iPad. Projekte, Versionsstände und KI-Anfragen bleiben auf dem Gerät. Die App hat keine Konto-, Repository- oder Cloud-Anbindung. Ein expliziter Export öffnet das iOS-Teilen-Menü. Wähle dort für lokale Kopien „Auf meinem iPhone“ oder „Auf meinem iPad“. Du kannst Projekte verwalten, im Playground experimentieren, Webinhalte anzeigen und auf unterstützten Geräten Apple Intelligence zum Bearbeiten von Code verwenden.

## Schnellstart

1. Öffne auf der Startseite **Playground**, wähle eine Vorlage und tippe in den Code. Für ein dauerhaftes Projekt wähle **Neues Projekt**.
2. Tippe auf **⌘** in der oberen Leiste oder drücke **⌘K**. Suche nach einer Datei, einem Symbol oder einem Befehl.
3. Öffne für HTML, CSS und JavaScript die **Live-Vorschau**. Mit **⌘Return** öffnest du die große Vorschau.
4. Markiere für eine KI-Bearbeitung einen Abschnitt und wähle im Menü **Auswahl mit KI**. Prüfe die Änderungen vor der Übernahme.

## Hinweise für den Betatest

- Auf dem iPhone und in schmalen Fenstern öffnet sich der Dateiexplorer über dem Editor. Tippe auf die abgedunkelte Fläche, um ihn zu schließen. In breiten iPad-Fenstern bleibt er neben dem Code.
- Unter **Layout bearbeiten** lassen sich Editor und Konsole über den Systemgriff umsortieren. Bei geöffneter Konsole erscheinen die Meldungen nur dort. Bei eingeklappter Konsole können die Inline-Hinweise eingeblendet werden.
- Ein Tipp auf eine Diagnose springt zur Fundstelle. Bei unterstützten Fehlern öffnet das Werkzeug-Symbol eine Schnellkorrektur mit Vorher-Nachher-Vergleich. Die Änderung erfolgt erst nach der Bestätigung. Khyra sichert den bisherigen Stand.
- Das HTML-Beispiel `<h1>Hello World</h1` soll einen einzigen Hinweis auf das fehlende `>` zeigen. Der Linter behandelt das Tag für die weitere Analyse als abgeschlossen. Der lokale Linter arbeitet mit vereinfachten Sprachregeln und ersetzt keinen Compiler.
- Für vergleichbare Tests mit einer Hand jeweils die Berührungen bis zum Ergebnis zählen, etwa für eine duplizierte Zeile, einen eingefügten Swift-Funktionsblock und einen geschlossenen HTML-Tag. Die App erfasst keine Nutzungsstatistik.

## 1. Tastatur und Eingabe

Über der Tastatur erscheint eine horizontal verschiebbare Reihe mit Codezeichen. Die Vorgaben richten sich unter anderem nach Swift, Python, HTML, CSS und SQL. Unter **⌘ → Layout und Codezeichen** kannst du eine eigene Folge eingeben, etwa `{ ( [ : . = -> ? !`. Leerzeichen trennen die Tasten. Die ersten 24 Einträge werden angezeigt. **Automatisch je Sprache** setzt die Reihe zurück.

Öffnende Klammern und Anführungszeichen in der Reihe schließen sich paarweise und können eine Auswahl umschließen. Die normale Texteingabe unterstützt automatische Einrückung und HTML-Abschlüsse. Die horizontalen Pfeiltasten wiederholen sich beim Gedrückthalten. Die vertikalen Pfeile stehen am Ende der Zeichenreihe. Die Reihenfolge der Standardtasten berücksichtigt unter anderem Swift-Funktionsköpfe, offene HTML-Tags und CSS-Deklarationen. Eigene Tasten behalten ihre Reihenfolge.

## 2. Fokusmodus

Auf kompakten Bildschirmen ist der Fokusmodus standardmäßig aktiv. Beim Bearbeiten verschwinden Navigator, Sprachleiste, Kopfzeile, Diagnosekarten und Konsole. Am linken Rand stehen die Zeilennummern. Umgebrochene Zeilen behalten ihre Nummer. Rote Punkte markieren Fehler, orange Punkte Warnungen. Die Unterstreichungen im Text bleiben sichtbar. Im Mehr-Menü kannst du den Fokusmodus für kompakte und breite Fenster getrennt einstellen. Die App merkt sich beide Einstellungen.

## 3. Speichern und Wiederherstellen

- Das aktive Projekt wird nach rund 800 ms ohne Änderung gespeichert. Ausstehende Änderungen werden beim Verlassen der aktiven App und beim Schließen der Ansicht gesichert.
- Beim Neustart öffnet Khyra das zuletzt gesicherte aktive Projekt, sofern es noch vorhanden ist. Die aktive Datei und die Cursorposition gehören zum Projekt. Die vertikale Scrollposition wird lokal pro Datei gespeichert und an die sichtbare Höhe angepasst.
- Ältere Projekte ohne Cursorposition starten bei Position null.
- **Entwurf fortsetzen** öffnet den letzten bearbeiteten Playground. Es gibt einen lokalen Entwurfsplatz. Änderungen in einem anderen Playground können ihn ersetzen. Speichere wichtige Entwürfe mit der Speichertaste als Projekt.
- Lokale Projekte und Entwurf liegen derzeit in UserDefaults. Große Projekte sollten zusätzlich exportiert werden. Lokales Löschen entfernt keine separat exportierten Dateien.

**Lokale Sicherung** — Öffne das Teilen-Menü des Editors und wähle **Lokale ZIP-Sicherung erstellen**. Erst danach kannst du die ZIP-Datei über das Systemmenü sichern. Unter `Project` liegen die exportierten Dateien. `Khyra.json` enthält den Projektstand, verfügbare lokale Versionen, installierte Erweiterungs-IDs und alle eigenen Snippet-Erweiterungen, auch deaktivierte. Das Archiv ist unverschlüsselt. Prüfe deshalb den Inhalt, bevor du es weitergibst. Ein automatischer ZIP-Rückimport ist noch nicht integriert.

## 4. Khyra AI und Agent

Die App unterstützt ab iOS 26 das lokale Sprachmodell auf geeigneten Geräten mit aktivierter Apple Intelligence und verfügbarem Modell. Ältere Systeme behalten die Editorfunktionen. Der App-Target hat iOS 17 als Mindestversion.

**Auswahl bearbeiten.** Erklären, Verbessern, Reparieren, Kommentieren, Tests, Konvertieren und eigene Aufträge sind über die Auswahl-KI erreichbar. Für Codeantworten zeigt Khyra einen Zeilenvergleich. Du kannst verwerfen, erneut generieren oder einen Ersatz übernehmen. Tests und konvertierter Code werden zum Kopieren angeboten. Erklärungen verändern den Text nicht.

**Chat und Agent.** Die KI erhält Projektnamen, Sprach-IDs, Dateiliste, Ordner, einen Auszug der aktiven Datei und einen begrenzten Gesprächsverlauf. Ein lokales Lesewerkzeug kann weitere Dateiausschnitte über Index und Zeichenversatz holen. Ab iOS 27 fordert der Agent bei vorhandenen Dateien mindestens einen Werkzeugaufruf. Die Generierung kann fehlschlagen, wenn Modell oder Kontextfenster nicht ausreichen.

Bei generierten Webprojekten prüft Khyra die erzeugte Startseite (bevorzugt `index.html`) auf Verweise zu erzeugten CSS- und JS-Dateien mit einfachen Dateinamen. Fehlende Einbindungen ergänzt es im Plan. Bei mehreren Seiten, Modulen oder externen Abhängigkeiten ist eine manuelle Prüfung nötig. Die deutsche Planübersicht nennt die betroffenen Dateien und Ordner sowie ergänzte Verknüpfungen.

Der Agent schlägt Dateien und Ordner auf Projektebene vor. Prüfe den Plan vor der Bestätigung. Er kann gleichnamige Dateien ersetzen. Bei der Übernahme sind bis zu 12 Ordner und 20 Dateien vorgesehen. Khyra legt vor KI-Ersetzungen vorhandener Inhalte lokale Versionen an. Die Vorschau im Playground nutzt ein eigenes Editormodell. **Neuer Chat** setzt den laufenden Gesprächskontext zurück. Ein Projekt- oder Dateiwechsel kann diesen Kontext ebenfalls zurücksetzen.

## 5. Vervollständigung

Nach einer Eingabepause von 750 ms fordert Khyra bei leerer Auswahl automatisch eine lokale Ergänzung an. Am Dokumentende erscheinen bis zu drei Zeilen direkt am Cursor. Vor vorhandenem Code bleibt die Einblendung einzeilig, damit sie Folgezeilen nicht verdeckt. Bereits vorhandene Abschlüsse wie `</html>` werden aus Vorschlägen gefiltert. Die Zeichenreihe zeigt auch mehrzeilige Vorschläge an. Du kannst die Automatik unter **⌘ → Layout und Codezeichen → Automatische KI-Vorschläge** abschalten. Für einen manuellen Vorschlag tippe auf das Funkensymbol. Khyra fordert lokal einen kurzen Vorschlag anhand des Codes vor und nach dem Cursor an. Der Vorschlag erscheint in der Leiste. Tippe darauf, streiche über den Vorschlag nach rechts oder drücke **Tab**, um ihn einzufügen. **Verwerfen** bricht ab. Änderungen an Text, Auswahl oder Cursor machen den Vorschlag ungültig. Ohne KI-Vorschlag wechselt Tab zum nächsten Snippet-Platzhalter, übernimmt einen normalen Vorschlag oder rückt ein.

## 6. Web-Vorschau

Aktiviere **Live-Vorschau** im Mehr-Menü oder über **⌘K**. Die Ansicht aktualisiert sich nach rund 500 ms Eingabepause. **JS** zeigt die letzten 60 Konsolenmeldungen und Fehler. Die große Vorschau bietet automatische Breite, 320, 768 und 1024 CSS-Pixel sowie eigene Werte von 240 bis 2560. Khyra skaliert große Ansichten auf den verfügbaren Platz. Die einklappbare JS-Konsole meldet die echte Größe über `window.innerWidth` und `window.innerHeight`. Die Rotation tauscht Breite und Höhe. Das Farbschema beeinflusst Seiten mit `prefers-color-scheme`.

Khyra kombiniert die HTML-, CSS- und JavaScript-Dateien im Projekt. Die WebKit-Vorschau verwendet einen flüchtigen Datenspeicher und erlaubt eingebettete Skripte und Styles. Eine Content Security Policy blockiert externe Ressourcen, Verbindungen und Frames. Die Navigation ist auf die lokale Vorschauseite beschränkt. Verwende für Bilder eingebettete Daten. Externe Skripte, APIs und CDNs stehen nicht zur Verfügung. Führe nur vertrauenswürdigen Code aus.

## 7. Gesten

| Bedienung | Wirkung |
|---|---|
| Nach rechts oder links auf der Tastatur-Werkzeugleiste wischen | Einrücken oder ausrücken |
| Auf der Zeilennummer in der Zeichenreihe horizontal streichen | Cursor in Zeichenschritten bewegen |
| Zeilennummer am Rand gedrückt halten | Zeilenaktionen öffnen |
| Zeilennummer am Rand oder in der Zeichenreihe antippen | Zeile markieren |
| Zeilennummer gedrückt halten | Zeile kopieren oder duplizieren |
| Mit zwei Fingern tippen | Letzte verfügbare Undo-Aktion ausführen |
| Doppelt auf eine Klammer tippen | Zusammengehörenden Block auswählen |
| Zwei Finger auseinander- oder zusammenziehen | Schriftgröße ändern |
| Auf der sichtbaren Editor-Kopfzeile nach links oder rechts wischen | Live-Vorschau ein- oder ausblenden |

Die Blockauswahl zählt verschachtelte Klammern desselben Typs. Zeichenketten und Kommentare können das Ergebnis beeinflussen.

## 8. Befehlspalette

**⌘K** filtert Befehle, Projektdateien und erkannte Deklarationen der aktiven Datei. Du kannst Dateien anlegen und öffnen, Symbole anspringen, formatieren, die Konsole öffnen, den ersten Diagnoseeintrag bearbeiten oder die Auswahl-KI aufrufen. Neue Dateien verwenden die aktuell gewählte Sprache. Die Symbolsuche verwendet Textmuster und erkennt nur einen Teil aller Sprachkonstrukte. **⌘F** öffnet Suchen und Ersetzen, **⌘L** springt zu einer Zeile und **⌘S** speichert.

## 9. Lokale Versionsverwaltung

Öffne **⌘K → Konsole und Fehler** und wechsle zu den Versionen. Mit **+** speicherst du einen benannten Stand der aktiven Datei. Du kannst ihn mit dem aktuellen Code vergleichen und bei Bedarf wiederherstellen. Khyra behält die letzten 30 Versionen pro Datei und Projekt. Diese Historie funktioniert ohne Server und ohne Anmeldung.

## 10. Lokale Ausführung und Vorschau

| Sprache | Was bei ⌘Return passiert |
|---|---|
| SQL | SQLite führt das Skript in einer neuen In-Memory-Datenbank aus. Ergebnisse erscheinen als Tabelle mit Spaltennamen und Zeilenzahl. Die Textansicht erlaubt das Kopieren. |
| JavaScript | WebKit führt eingebettetes JavaScript aus und zeigt Konsolenmeldungen unter der Webseite. |
| HTML und CSS | WebKit rendert die lokale Seite. |
| JSON | Der lokale Parser prüft die Syntax und zeigt formatiertes JSON oder eine Fehlermeldung. |
| Markdown | Die Vorschau zeigt Inline-Formatierungen und Zeilenumbrüche. Links sind deaktiviert. |
| Swift, Python und PHP | Bearbeiten und Speichern funktionieren. Es ist keine lokale Laufzeit eingebunden. |

**SQL ausprobieren.** Öffne im Playground die Vorlage **SQL Query** und wähle **SQL ausführen**. Das Beispiel erzeugt seine eigene Tabelle und liefert Ada und Mira. Jeder Lauf beginnt leer. Tabellen und Daten müssen im selben Skript angelegt werden. Das Skript bleibt im Editor erhalten. Die Datenbank wird nach der Ausführung verworfen. Dateianhänge, PRAGMAs und das Laden von Erweiterungen sind gesperrt. Die Anzeige ist auf 200 Ergebniszeilen begrenzt. Ein Schritt- und Zeitlimit bricht aufwendige Abfragen ab.

**KI offline.** Apple Intelligence und das lokale Modell müssen bereits auf dem Gerät eingerichtet sein. Falls das Modell fehlt, sind Editor, lokale Versionen und Vorschau weiterhin verfügbar. Es gibt keinen externen KI-Ersatzdienst.

## 11. Lokaler Erweiterungsmarktplatz

Öffne **Erweiterungen** auf der Startseite, in den Einstellungen oder im Mehr-Menü des Editors. Im **Marktplatz** findest du alle mitgelieferten und selbst erstellten Pakete. **Installiert** zeigt die aktiven Erweiterungen. Du kannst nach Namen oder Kürzeln suchen. Die Auswahl wird auf dem Gerät gespeichert und gilt für alle Projekte und den Playground. Eine Neuinstallation der App ist dafür nicht nötig.

Alle sieben Pakete sind anfangs optional und in der App enthalten. **Installieren** aktiviert ein Paket sofort. **Entfernen** deaktiviert es. Bereits eingefügter Code bleibt erhalten. Der Katalog lädt weder Daten noch ausführbaren Code nach.

| Paket | Verwendung |
|---|---|
| Swift Snippets | `xguard`, `xtask`, `xview` |
| Web Snippets | `xcard` in HTML, `xcenter` in CSS, `xlog` in JavaScript |
| Python Snippets | `xmain`, `xdef` |
| SQL Snippets | `xcount`, `xtop` |
| Code-Autokorrektur | Korrigiert festgelegte Tippfehler beim Leerzeichen nach dem ersten Wort einer Zeile, etwa `retrun` in Swift, JavaScript, Python und PHP. Rückgängig ist möglich. |
| Vier Leerzeichen | Ändert Tab-Einrückung, Ein- und Ausrücken von Zeilen, neue Blöcke nach `{` und unterstützte Formatierer. |
| JSON formatieren | Nutze **Formatieren** in einer JSON-Datei. Der Formatierer erhält Schlüsselreihenfolge und Zahlenliterale. Ungültiges JSON bleibt unverändert. |

**Eigene Erweiterung erstellen** — Wähle **Eigenes Snippet erstellen**, die Sprache, ein Kürzel wie `xhello` und den Code. Beispiel für Swift:

```swift
print("Hallo, ${1:Name}!")${0}
```

Wähle **Installieren**, tippe in einer Swift-Datei `xhello` und wähle den Vorschlag. Tab springt zum nächsten Platzhalter. Unter **Code ansehen** kannst du ein eigenes Snippet nach Bestätigung dauerhaft löschen. Die eigene Erweiterung ist eine lokale Codevorlage. Sie hat keinen Zugriff auf andere Projekte und wird beim Installieren nicht ausgeführt.

## Entwicklung und Prüfung

Öffne `Khyra.xcodeproj` in Xcode, wähle das Scheme **Khyra** und einen iOS-Simulator oder ein Gerät. Für die verwendeten Foundation-Models-APIs ist ein SDK mit iOS-27-Unterstützung erforderlich. Die Verfügbarkeit auf dem Gerät wird zur Laufzeit geprüft.

| Bereich | Einstieg im Quellcode |
|---|---|
| Editor, Tastatur, Gesten | `EditorWorkspaceView.swift`, `MobileEditorTools.swift` |
| Projekte, Sitzungen, Versionen | `EditorModel.swift`, `ProjectStore.swift`, `VersionStore.swift` |
| Assistent, Auswahl und Diff | `AIAssistantView.swift`, `AIAgentModels.swift`, `EditorEnhancementsView.swift`, `CodeDiff.swift` |
| WebKit, Start und Playground | `RootView.swift`, `WelcomeView.swift`, `PlaygroundView.swift` |
| Lokale SQLite-Ausführung | `LocalSQL.swift` |
| Lokaler Erweiterungskatalog | `EditorExtensions.swift`, `ExtensionMarketplaceView.swift`, `CodeFormatter.swift` |
| Sprachkatalog | `Khyra/Ressource/code.json` |

**Geprüft im Entwicklungsdurchlauf**

- iPhone-Simulator mit iOS 27.3. WebKit meldete 320, 768 und 1024 CSS-Pixel Breite. Nach dem Drehen wurden 1362 × 1024 gemeldet. Die SQLite-Vorlage zeigte Ada und Mira in Tabellen- und Textansicht.
- Temporäre Prüfungen für HTML-Fehlerbehebung mit CRLF und Emoji in Zeile 8, doppelte HTML-Abschlüsse, CSS-/JS-Verknüpfungen, ZIP-Signatur und enthaltene Dateinamen sowie 10.000 HTML-Zeilen. WebKit meldete blockierte Anfragen für Fetch, Skripte, Stylesheets, Bilder und Frames. Das ist kein vollständiger Nachweis für alle Netzwerkpfade.
- Der Editor bündelt Eingaben vor der Syntaxhervorhebung (90 ms), der Diagnose im Hintergrund (220 ms), der Web-Vorschau (500 ms) und automatischen KI-Anfragen (750 ms). Das sind Wartezeiten vor der Verarbeitung, keine gemessenen Antwortzeiten.

- Erweiterungen im iPhone-Simulator öffnen, installieren, nach „Installiert“ filtern, entfernen und den Snippet-Editor öffnen. Separat geprüft wurden das Neuladen der lokalen Auswahl, sprachabhängige Vorschläge, eigene Snippets, Autokorrektur und JSON-Formatierung.
- Xcode-Build und Prüfung der Xcode-Diagnosen.
- iPhone-18-Pro-Simulator mit iOS 27.3. App-Start, lokale Startseite, Zeilennummern, Swift-Playground, Befehlspalette, Layout-Einstellungen, Fokusmodus, HTML-Zeichenreihe und Live-Vorschau mit JS-Konsole.
- Temporäre Swift-Prüfungen für verschachtelte Klammern mit Emoji, fehlende Gegenklammer, altes Projektformat, Cursorwiederherstellung, Diff, SQLite-Isolation, Laufzeitbegrenzung und blockierte Datenbankanhänge. Eine WebKit-Prüfung bestätigte lokale JavaScript-Ausführung und die Blockierung einer Fetch-Anfrage durch `connect-src`.

**Noch zu prüfen und auszubauen**

- Physische Geräte mit und ohne Apple Intelligence, ältere iOS-Versionen, iPad, externe Tastatur und längere Bearbeitungssitzungen.
- Automatische KI-Vorschläge, Positionierung am Cursor und Stromverbrauch bei längerer Nutzung auf einem Gerät mit lokalem Modell.
- Automatische Tests für Speichern, App-Neustart, Gesten und lokale Laufzeiten. Die bisherigen Swift-Prüfungen liefen als temporäre Xcode-Snippets.
- Zusätzliche lokale Laufzeiten für Swift, Python und PHP sowie eine sprachspezifische Symbolanalyse.
