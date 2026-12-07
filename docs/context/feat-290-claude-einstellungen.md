# Kontext: feat-290-claude-einstellungen (Issue #290, Epic #279 Schritt A3)

## Auftrag
Abschnitt „Claude“ in den Einstellungen: nicht verbunden (Knopf „Mit Apple anmelden“ + Satz, was Restock dem Dienst
zeigt), verbunden (letzter Abgleich mit Uhrzeit, Abmelden, Konto löschen mit Rückfrage), Fehler in Klartext. Nur im
Entwicklermodus sichtbar (UI-Test in beide Richtungen). Texte de/en, UI-Tests auch in größter Schrift. Durchlauf im
Simulator gegen `server/scripts/dev-up.sh` mit Belegbildern. ≤ 250 Zeilen App-Code. Entwurfsvorschau vor der Spec.

## Vorhandene Bausteine (main)
- `SmartCart/Claude/AccountState.swift` (#289): `@MainActor @Observable`, `status` ∈ signedOut, signingIn, signedIn,
  deleting, notAllowed, retryLater; `lastProblem` (.retryLater nach gescheitertem Löschen); `beginSignIn()` →
  gehashte Nonce, `completeSignIn(identityToken:code:)`, `cancelSignIn()`, `signOut()`, `deleteAccount()`.
- `SmartCart/Claude/AccountWiring.swift`: `ClaudeService.account(info:arguments:)` liefert `nil` ohne Schalter
  `RSClaudeEnabled`/Adresse; Debug-Weg `-claudeDebugServiceForUITests <url> -claudeDebugSessionForUITests <token>`
  (nur DEBUG, Sitzung nur im Speicher → Start im Zustand `signedIn`).
- `SmartCart/SmartCartApp.swift`: `@State private var account: AccountState?`, noch nicht in der Umgebung (A3 ergänzt
  `.environment`).
- `SettingsView` (`SmartCart/Views/Settings/SettingsView.swift`, 749 Zeilen): Abschnitt „Entwickler“ unter
  `if developerMode` (Zeile ~307), Kopf mit grünem Punkt; Farben `Color.surface`, `Color.canvas`, `Color.accent`,
  `Color.ink`, `Color.textSecondary`; Abschnittsköpfe über `settingsHeader(_:)`.
- Texte: `SmartCart/Resources/{de,en}.lproj/Localizable.strings`, `String(localized:)`; Paritätstest
  `LocalizationKeyParityTests`.

## Vorlage Loose Ends
`/Users/hem/Developer/loose-ends/LooseEnds/Views/AccountSection.swift` (Stand df675ef): reine Funktion
`layout(status:problem:)` → `Layout` (Apple-Knopf sichtbar/aktiv, Fortschritt, Zeilen „verbunden“, Hinweis-Art);
`hintText` als Fußzeile; Zeilen „Mit Apple angemeldet · Dieses Gerät“, „Abmelden“, „Konto löschen …“ mit
`confirmationDialog`; Apple-Knopf `SignInWithAppleButton` (ohne Scopes, Nonce aus `beginSignIn`), unter UI-Test ein
einfacher Ersatzknopf mit Schein-Token. Abschnitt nur, wenn `account != nil`. Kein „letzter Abgleich“ in der Vorlage.

## Lücken und Risiken
- **„Letzter Abgleich“:** Die App sendet noch nichts (A5 #292). Es gibt keinen Zeitpunkt; A3 kann nur einen Platz dafür
  schaffen („noch keiner“) bzw. einen Wert lesen, den A5 schreibt.
- **Apple-Fähigkeit fehlt:** `com.apple.developer.applesignin` steht bewusst nicht im Entitlement (B2 #296, nur auf Wort
  des PO). Der echte Apple-Knopf scheitert daher bis B2 mit einem Apple-Fehler → `cancelSignIn()` → „nicht
  verbunden“. Im Simulator ist die Apple-Anmeldung ohnehin unzuverlässig (Fehler 1000).
- **Testmodus des Dienstes** (`dev-up.sh`) hat keine Apple-Variablen → `/auth/apple` 503 → `retryLater`: damit lässt
  sich der Fehlerfall im Durchlauf zeigen; der Zustand „verbunden“ über den Debug-Weg (Testsitzung).
- **401 ist mehrdeutig** (ungültig vs. Tür): Text für `notAllowed` neutral formulieren.
- **Entwicklermodus ohne Schalter:** `account == nil` → Abschnitt nicht da (wie Vorlage) oder Hinweis.
- Projektdatei: neue Swift-Datei in `project.pbxproj` eintragen.
- Schwere Läufe nur mit Sperren `/tmp/heavy-build.lock`, `/tmp/loose-ends-testlauf.lock`; Simulator 127.0.0.1 erreicht
  den Dienst (belegt in #289, `docs/artifacts/feat-289-apple-anmeldung/live-lauf.txt`).

## Analysis

**Art:** Feature (sichtbare UI-Änderung → Entwurfsvorschau vor der Spec).

### Betroffene Dateien
| Datei | Art | Grund |
|---|---|---|
| `SmartCart/Views/Settings/ClaudeAccountSection.swift` | CREATE | Abschnitt mit reiner Funktion `layout(status:problem:)`, Hinweistexte, Zeilen, Rückfrage, Apple-Knopf (einziger Ort mit `import AuthenticationServices`), DEBUG-Ersatzknopf |
| `SmartCart/Views/Settings/SettingsView.swift` | MODIFY (~5) | Einbindung unter `if developerMode`, nur wenn ein `AccountState` in der Umgebung liegt |
| `SmartCart/SmartCartApp.swift` | MODIFY (~3) | `AccountState` in die Umgebung (Spec A2: „.environment ergänzt A3“) |
| `SmartCart/Claude/AccountState.swift` | MODIFY (~6) | `lastSync: Date?` (A5 schreibt), auf `nil` bei Abmelden/Löschen; Zeilenbudget-Test T24 beachten |
| `SmartCart/Resources/{de,en}.lproj/Localizable.strings` | MODIFY | ~15 Schlüssel `settings.claude.*` |
| `Restock.xcodeproj/project.pbxproj` | MODIFY | neue Datei im App-Ziel |
| `scripts/test_claude_folder_targets.py` | MODIFY | T25: Verbot `.environment(…account` fällt (A2-Wächter), Verbot AuthenticationServices in `SmartCart/Claude/` bleibt; neu: Import nur in der Section-Datei |
| `RestockTests/ClaudeAccountSectionTests.swift` | CREATE | layout je Zustand, Hinweis je Fall, Zeittext „noch keiner“/Uhrzeit, lastSync-Reset |
| `RestockUITests/ClaudeSettingsUITests.swift` | CREATE | sichtbar mit/ohne Entwicklermodus, verbunden/abmelden/löschen mit Rückfrage, Fehlerfall, größte Schrift, en |

### Entscheidungen (Tech Lead, Plan/Sonnet bestätigt)
- **Weg zur Ansicht:** `.environment` (≈3 Zeilen) statt Parameter durch HomeView (8–12, 3 Dateien) oder Wrapper (≈25).
- **Letzter Abgleich:** Feld `lastSync: Date?` in `AccountState`; bis A5 (#292) sendet nichts → Anzeige „Letzter Abgleich: noch keiner“. Verworfen: UserDefaults (zweite Quelle), Zeile erst ab A5 (AC darf nicht fallen). Uhrzeit-Darstellung per Unit-Test belegt; im Durchlauf optional per DEBUG-Datum.
- **Apple-Knopf:** echter `SignInWithAppleButton` + DEBUG-Ersatz unter Launch-Argument (Vorlage Loose Ends). Entitlement bleibt B2 (#296, PO-Wort); bis dahin endet der echte Knopf mit Apple-Fehler → „nicht verbunden“. Offene Grenze, kein Defekt von A3.
- **Entwicklermodus an, Schalter aus (`account == nil`):** Abschnitt fehlt (wie Vorlage). Alternative Hinweiszeile verworfen (Zusatzzustand).
- **Eigene Datei** statt SettingsView (749 Zeilen) aufzublähen.
- **Durchlauf:** `dev-up.sh` hat keine Apple-Variablen → `/auth/apple` 503 → `retryLater` zeigt den Fehlertext; „verbunden“ über `-claudeDebugServiceForUITests`/`-claudeDebugSessionForUITests`; Abmelden und Löschen gegen den echten lokalen Dienst.

### Varianten Darstellung (für Entwurfsvorschau)
- **A (Empfehlung):** eigener Abschnitt „Claude“ direkt über „Entwickler“, Zustände inline.
- **B:** eine Zeile „Claude“ im Entwickler-Abschnitt mit Status-Untertitel (wie „iCloud-Abgleich“), Unterseite mit denselben Zeilen.

### Scope
App-Code geschätzt 180–235 Zeilen (≤ 250), Tests getrennt. Risiko mittel: knapp am Limit, Apple-Knopf bis B2 nicht lauffähig.

### Reihenfolge
1. RED: T25 anpassen, Unit-Tests layout/lastSync, UI-Tests. 2. `lastSync`. 3. Section + Texte. 4. Einbindung + Umgebung. 5. Durchlauf gegen `dev-up.sh` mit Belegbildern (hell/dunkel, größte Schrift, en).

## Nachtrag PO-Entscheidung (2026-12-07)
Entwurf A, „so wie in Loose Ends“. **Abweichend von oben:** Der Abschnitt hängt NICHT am Entwicklermodus; sichtbar genau
dann, wenn ein `AccountState` existiert (Schalter `RSClaudeEnabled` + Adresse oder DEBUG-Argumente), mit und ohne
Entwicklermodus. Texte wörtlich im Issue-Kommentar 7473218801. Maßgeblich ist die Spec `docs/specs/views/claude-einstellungen.md`.
