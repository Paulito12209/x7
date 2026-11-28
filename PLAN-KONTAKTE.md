# Plan: Kontakte in Organi7er

Stand: 28.11.2026 – nur Recherche + Plan, noch nichts umgesetzt.

## Ziel
„Günther besuchen“ oder „Mama Geburtstag“ in den Composer tippen → Eintrag wird mit dem Kontakt verknüpft → die Karte zeigt das Bild der Person als Hintergrund.

## Recherche: Was erlaubt Apple?

| Was | Geht? | Wie |
|---|---|---|
| **Kontaktposter** (das Vollbild aus iOS 17+, das beim Anruf erscheint) | **Nein** | Es gibt keine öffentliche API, weder zum Lesen noch zum Schreiben. In `CNContact` gibt es kein Poster-Feld. |
| **Kontaktfoto** (das runde Profilbild) | **Ja** | `CNContactImageDataKey` (volle Auflösung) und `CNContactThumbnailImageDataKey`, nachdem der Nutzer den Zugriff erlaubt hat. |
| Name, Spitzname, **Geburtstag** | Ja | `givenName`, `familyName`, `nickname`, `birthday` |
| Nur einzelne Kontakte freigeben | Ja (ab iOS 18) | „Eingeschränkter Zugriff“: `ContactAccessButton` / `.contactAccessPicker`. Die App sieht nur die Kontakte, die der Nutzer auswählt. |
| App-Review | Ja | Nötig sind `NSContactsUsageDescription` in der Info.plist und ein klarer Zweck. Die Daten dürfen nicht hochgeladen oder für etwas anderes genutzt werden (Richtlinie 5.1.1/5.1.2). |

**Fazit:** Das Poster selbst bekommen wir nicht. Das Kontaktfoto schon, oft ist es dasselbe Motiv. Deshalb bekommt jeder Kontakt in der App zusätzlich ein **eigenes Hintergrundbild**, das man über die Fotomediathek austauschen kann. Das ersetzt das Poster.

Noch auf dem Gerät prüfen: ob `imageData` bei eingeschränktem Zugriff und über `CNContactPickerViewController` in voller Auflösung kommt, und wie gut es als Kartenhintergrund aussieht.

## Datenmodell (`Core/Models.swift`)

```swift
@Model final class Contact {
    var name: String                       // "Günther"
    var aliases: [String] = []             // ["Mama", "Mutti"] für die Erkennung im Composer
    var cnIdentifier: String?              // Verknüpfung mit Apple-Kontakte (optional)
    var birthday: DateComponents?          // aus Apple-Kontakte oder manuell
    var colorHex: String = "…"             // Ersatz, wenn kein Bild vorhanden ist
    @Attribute(.externalStorage) var photoData: Data?       // aus Apple-Kontakte
    @Attribute(.externalStorage) var backgroundData: Data?  // eigenes Bild, hat Vorrang
    var createdAt: Date = Date()
}
```

- `Event`, `TaskItem` und `Note` bekommen `var contact: Contact?` (Beziehung mit `deleteRule: .nullify`).
- Kartenbild: `backgroundData` → `photoData` → Farbverlauf mit Initialen.
- Funktioniert komplett **ohne** Kontaktzugriff, eigene Kontakte kann man von Hand anlegen.

## Kontakte anlegen und importieren
1. **Manuell:** Name, Aliase und Bild über den PhotosPicker.
2. **Aus Apple-Kontakte** (umgesetzt in `Features/Contacts/ContactImport.swift`, Import über die System-Kontaktauswahl ohne Freigabe): `ContactAccessButton` bzw. `.contactAccessPicker` → ausgewählte Kontakte übernehmen (Name, Foto, Geburtstag, `cnIdentifier`).
3. **Abgleich:** Beim App-Start und bei `CNContactStoreDidChange` werden Foto und Geburtstag über `cnIdentifier` aktualisiert. `backgroundData` wird dabei nie überschrieben.
4. Geburtstage automatisch als ganztägiger `Event` (`isBirthday`, `autoBirthday`) auf dem nächsten Geburtstag, Notiz „wird N“; abschaltbar je Kontakt („Als Termin im Kalender“). Umgesetzt in `Core/BirthdaySync.swift`.

## Composer
- Beim Tippen jedes Wort mit `name` und `aliases` vergleichen (Groß-/Kleinschreibung und Akzente egal, also „Günter“ ≈ „Günther“ per Ähnlichkeit).
- Bei einem Treffer wird automatisch verknüpft und ein Kontakt-Chip mit Bild erscheint unter dem Titel. ✕ löst die Verknüpfung für diesen Entwurf. (umgesetzt in `Core/ContactMatcher.swift` + `ComposerBar`)
- „Geburtstag“ und ein Kontakt mit bekanntem Geburtstag → Datum vorschlagen.

## Karten
- Verknüpfte Einträge zeigen das Bild als Hintergrund, mit dunklem Verlauf bzw. Blur unten, damit der Text lesbar bleibt (wie die bestehenden Blur-Karten).
- Gilt für Übersicht, Kalender und Suche.

## Navigation
- Neuer `AppTab.contacts` (Titel „Kontakte“, eigene Farbe, Icon `person.2`).
- **Edge Picker:** `order = [.overview, .events, .tasks, .notes, .contacts]`. Kontakte liegen unter Notizen, die Kerbe wird scrollbar, man muss also bewusst runterscrollen.
- **Übersicht:** neuer Abschnitt „Kontakte“ (horizontale Reihe mit runden Bildern, nächster Geburtstag zuerst).
- `ContactsScreen`: Liste mit Suche, Detailansicht mit allen verknüpften Einträgen und Bild ändern.

## Reihenfolge der Umsetzung
1. Modell `Contact` + Beziehungen, manuell anlegen, `ContactsScreen`
2. Tab + Edge Picker (scrollbar) + Abschnitt in der Übersicht
3. Erkennung im Composer + Chip
4. Kartenhintergrund
5. Import aus Apple-Kontakte + Abgleich + Info.plist-Text
6. Geburtstage automatisch
