---
entity_id: claude-abmelden-unlesbar
type: bugfix
created: 2026-12-16
updated: 2026-12-16
status: draft
version: "1.0"
workflow: fix-388-abmelden-unlesbar
tags: [bugfix, claude-verbindung, abmelden, konto-loeschen, schluesselbund, issue-388, epic-279]
---

# Claude-Verbindung: Abmelden und Konto löschen bei unlesbarer oder nicht leerbarer Sitzungsablage (Issue #388)

## Approval

- [ ] Approved

Analyse, Entscheidungen 1 bis 4, Grenzen und der freigegebene Entwurf A: `docs/context/fix-388-abmelden-unlesbar.md` (verbindlich).
Entwurfsvorschau hell/dunkel: `docs/artifacts/fix-388-abmelden-unlesbar/entwurf.html`. Die Vorlage `docs/specs/_template.md` liegt in diesem
Stand nicht vor; Aufbau nach der Schwesterspec `docs/specs/services/claude-abmelden-nachholen.md`. Die Texte sind vom PO am 2026-12-16
freigegeben (Entwurf A); verworfen wurden B (ein Satz für beides) und C (Meldung zum Wegtippen).

## GitHub Issue

- **Issue:** #388 (Epic #279), Art: Bugfix, Befund aus der Analyse von #353 (dort gemergt, PR #391).

## Purpose

Wer sich abmeldet oder sein Konto löscht, während die App ihr Sitzungstoken nicht lesen oder nicht aus der Ablage entfernen kann, sieht heute
„abgemeldet“, obwohl die Sitzung bleibt und die App nach dem Neustart wieder angemeldet ist; beim Kontolöschen ging nicht einmal ein Request
hinaus. Diese Spec lässt die App in diesen Fällen angemeldet bleiben und das mit einem eigenen, ehrlichen Hinweis sagen.

## Source

- **File:** `SmartCart/Claude/AccountState.swift` · **Identifier:** `signOut()`, `deleteAccount()`, `enum Problem`
- **File:** `SmartCart/Views/Settings/ClaudeAccountSection.swift` · **Identifier:** `enum Hint`, `layout(status:problem:)`
- **File:** `SmartCart/Claude/AccountWiring.swift` · **Identifier:** `ClaudeService.account(info:arguments:…)` (nur Debug-Weg)

Ursache (nachgestellt, `docs/artifacts/fix-388-abmelden-unlesbar/nachstellung.txt`): `storedToken(in:)` macht aus jedem Lesefehler `nil`.
`signOut()` und `deleteAccount()` lesen das als „kein Token“ und setzen `signedOut`, ohne je `clear()` zu versuchen; `clearStore()` schluckt
zudem einen Löschfehler. Gezeigt wird `signedOut`, nach einem Neustart `signedIn`.

## Dependencies

| Entität | Art | Zweck |
|---|---|---|
| `SessionStoring`, `SessionStoreError` (`SessionStore.swift`) | nutzt unverändert | `load` wirft bei Lesefehler, liefert `nil` ohne Eintrag; `clear` liest nicht und kann trotz Lesefehler gelingen |
| `InMemorySessionStore.failNext(load:save:clear:)` | nutzt unverändert | in den Tests je ein eingespielter Fehler |
| `KeychainSessionStore` (`corruptData`, `keychain(status)`) | nutzt unverändert | echter Speicher; Test 6 mit eigenem `service` |
| `PendingLogouts` (`PendingLogout.swift`) | nutzt unverändert | offener Abmelde-Eintrag (#353): `append`, `remove`, `entries` |
| `AccountState.withSession`, `init` (Entscheidung A2), `dropSession` | bleiben unverändert | `init` bildet Lesefehler weiter auf `signedOut` ab; `dropSession` leert bei scheiterndem `clear()` weiter nicht hart |
| `ClaudeService.debugService(arguments:)` | nutzt unverändert | der Debug-Weg, in dem das neue Argument gilt |
| `ClaudeAccountSection.layout`, `hintKey`, `hintView` | geändert | bildet die zwei neuen Probleme auf zwei neue Hinweise ab |
| `docs/specs/services/claude-kontozustand.md` (T10, T11) | abgelöst | Verweis auf diese Spec |
| `docs/specs/services/claude-abschrift-senden.md`, Nr. 8 | beachtet | „ein Lesefehler der Ablage heißt nie abgemeldet“; diese Spec dehnt die Regel auf Abmelden und Löschen aus |

## Lösung

### Zustand (`AccountState.swift`)

- `Problem` bekommt `.signOutFailed` und `.deleteFailed`. `.retryLater` bleibt für den nicht erreichbaren Dienst und wird hier nie gesetzt.
- Das Lesen für `signOut()` und `deleteAccount()` unterscheidet drei Ausgänge: Token da, Token wirklich nicht da (`load` liefert `nil`),
  Ablage nicht lesbar (`load` wirft). `init` (A2) und `dropSession` lesen weiter wie bisher.
- Auf allen Fehlerpfaden unten wird `status` nie zugewiesen, auch nicht auf denselben Wert, weil das `didSet` von `status` sonst `lastSync`
  zurücksetzt. `lastSync` und `sessionEpoch` bleiben dort unberührt.

### `signOut()`

Der Rahmen (`guard status != .signingIn, status != .deleting`) bleibt.

1. Token wirklich nicht da: wie heute `signedOut`, kein Request; neu: `lastProblem = nil`.
2. Token nicht lesbar (jede Fehlerart, auch `corruptData`): `clear()` versuchen, kein Request.
   Gelingt es: `signedOut`, `lastProblem = nil`. Scheitert es: Status unverändert, `lastProblem = .signOutFailed`.
3. Token lesbar: Reihenfolge wie heute (offener Eintrag zuerst, dann Leeren; F353-T9). Gelingt das Leeren, läuft alles wie bisher
   (`signedOut`, genau ein Logout-Request, `lastProblem = nil`). Scheitert es: Status unverändert, `lastProblem = .signOutFailed`, kein
   Logout-Request, und der eben geschriebene offene Eintrag wird wieder entfernt, ohne `await` dazwischen. Scheitert auch das Entfernen,
   bleibt es bei `signedIn` mit Hinweis (Grenze 3).

### `deleteAccount()`

Der Rahmen (`guard status == .signedIn`) bleibt.

1. Token wirklich nicht da: wie heute `signedOut`, kein Request; neu: `lastProblem = nil`.
2. Token nicht lesbar: `signedIn` bleibt (nie `.deleting`), `lastProblem = .deleteFailed`, kein Request, kein `clear()`. Ein Leeren
   machte das Konto unlöschbar. Ausweg bei dauerhaft defektem Eintrag: abmelden (Nr. 2 oben leert ihn), neu anmelden, löschen.
3. Unverändert: Erfolg, 204 oder 401 mit scheiterndem `clear()` endet `signedOut`, 503 oder offline `signedIn` mit `.retryLater`.

Ein neuer Löschversuch setzt `lastProblem` zu Beginn auf `nil`; Abmelden (Erfolg) und `beginSignIn` tun es bereits bzw. neu.

### Anzeige (`ClaudeAccountSection.swift`)

- `Hint` bekommt `.signOutFailed` und `.deleteFailed`. `layout` bildet sie nur im Status `signedIn` ab (dort bleiben die Zeilen sichtbar,
  der Hinweis ersetzt den Text `signedIn`); in jedem anderen Status bleibt die Abbildung wie heute.
- Der Hinweis steht an der Stelle von `claude.hint` (Abschnittsfuß), Schlüssel `settings.claude.hint.<Hint>` über `hintKey`.

### Texte (wörtlich, freigegeben 2026-12-16, Entwurf A)

| Schlüssel | de | en |
|---|---|---|
| `settings.claude.hint.signOutFailed` | Abmelden hat nicht geklappt, du bist weiter angemeldet. Bitte später erneut versuchen. | Signing out didn’t work, you’re still signed in. Please try again later. |
| `settings.claude.hint.deleteFailed` | Dein Konto wurde nicht gelöscht. Bitte später erneut versuchen. Hilft das nicht, melde dich ab und neu an. | Your account wasn’t deleted. Please try again later. If that doesn’t help, sign out and sign in again. |

Aus 22 werden damit 24 Schlüssel `settings.claude.*` (Textliste in `ClaudeAccountSectionTests`).

### DEBUG-Argument für den UI-Test (`AccountWiring.swift`)

Neues Launch-Argument `-claudeDebugStoreErrorForUITests load|clear`, ausgewertet nur im Debug-Weg von `ClaudeService.account` (also nur
zusammen mit den beiden bestehenden Debug-Argumenten) und vollständig unter `#if DEBUG`. Der Sitzungsspeicher des Debug-Wegs wird dann in
einen Speicher gewickelt, der dauerhaft (nicht einmalig) wirft:

- `load`: der erste Lesezugriff (in `init`) gelingt, jeder weitere wirft; Leeren gelingt.
- `clear`: Lesen gelingt, jedes Leeren wirft.
- Unbekannter Wert oder kein Argument: kein Fehler, der Speicher bleibt unverändert.

Dauerhaft statt einmalig, weil der Abschrift-Sender beim Start ebenfalls liest und ein einmaliger Fehler (`failNext`) damit verbraucht würde.
Das Argument darf im Release-Binary nicht vorkommen (Nachweis per `strings`). Ein Aufräum-Argument ist nicht nötig, die Testsitzung lebt nur im
Speicher.

### Grenzen (aus der Kontextdatei, in keiner Zusage zu übergehen)

1. Nach 204 oder 401 beim Kontolöschen mit scheiterndem `clear()` (bei 401 auch, wenn das Token beim Prüfen in `dropSession` nicht lesbar ist) zeigt ein Neustart `signedIn`, bis der erste Request 401 bekommt; das
   Token ist beim Dienst ungültig. Das ist die einzige Ausnahme der Abnahme (AC-9).
2. Abmelden bei nicht lesbarem Token (Nr. 2 oben): Der Dienst erfährt vom Abmelden nichts; Sitzung und Gerätezeile bleiben dort, bis die
   Sitzung abläuft. Seit #389 (PR #396) räumt der Dienst Gerätezeilen ohne gültige Sitzung täglich auf; das begrenzt diese Grenze.
3. Scheitert das Entfernen des offenen Eintrags (Nr. 3 oben), bleibt die App `signedIn` mit Hinweis, und das nächste Nachholen
   (`flushPendingLogouts()`) beendet die Sitzung beim Dienst doch. Das ist hingenommen und harmlos (Test 4).
4. Sind schon 10 Abmeldungen offen und scheitert das Leeren, ist der älteste offene Eintrag durch den neuen verdrängt (Grenze 10 aus #353;
   das Wiederentfernen stellt ihn nicht wieder her).

### Nebenbefund, nicht Teil von #388

`completeSignIn` übernimmt das neue Konto (`ledger.adopt`) vor `store.save`. Scheitert das Speichern bei noch liegendem altem Token, passen
Liste und Konto nach einem Neustart nicht zusammen (Hypothese, nicht nachgestellt). Wird hier nicht geändert.

### Alternativen (verworfen)

- Nur bei `corruptData` leeren: Abmelden scheiterte sonst auch dort, wo das Leeren gelänge.
- Nur Abmelden ändern: der schwerere Fall Kontolöschen bliebe.
- Sofortiger zweiter Leseversuch: kein Beleg, dass er bei -34018 hilft.
- Text B (ein Satz für beides) und C (Meldung zum Wegtippen): vom PO verworfen.

## Scope

### Affected Files

| Datei | Änderung | Beschreibung |
|---|---|---|
| `SmartCart/Claude/AccountState.swift` | MODIFY | `Problem` um zwei Fälle; `signOut` und `deleteAccount` mit dreifachem Lesen, Fehlerpfade |
| `SmartCart/Claude/AccountWiring.swift` | MODIFY | DEBUG-Argument und Wickel-Speicher, nur unter `#if DEBUG` |
| `SmartCart/Views/Settings/ClaudeAccountSection.swift` | MODIFY | `Hint` um zwei Fälle, `layout` |
| `SmartCart/Resources/de.lproj/Localizable.strings` | MODIFY | zwei Schlüssel |
| `SmartCart/Resources/en.lproj/Localizable.strings` | MODIFY | zwei Schlüssel |
| `RestockTests/AccountStateTests.swift` | MODIFY | T10 (zwei Tests) und T11 (Lesefehler-Test) umschreiben, neue Tests F388-T1 bis T8; `testT11_DeleteAccountWhenClearFailsStillEndsSignedOut` unverändert |
| `RestockTests/ClaudeAccountSectionTests.swift` | MODIFY | Layout, Textliste von 22 auf 24 Schlüssel |
| `RestockTests/AccountWiringTests.swift` | MODIFY | Verdrahtung des DEBUG-Arguments |
| `RestockTests/KeychainSessionStoreTests.swift` | nur Vorbild | echter Schlüsselbund mit eigenem `service` für Test 6; Test 6 selbst steht in `AccountStateTests.swift` |
| `RestockUITests/ClaudeSettingsUITests.swift` | MODIFY | zwei UI-Tests |
| `scripts/test_claude_folder_targets.py` | MODIFY | `MAX_A2_LINES` auf den neuen Stand (von 364), mit Begründungszeile #388 |
| `docs/specs/services/claude-kontozustand.md` | MODIFY | T10 und T11 mit Verweis auf diese Spec als abgelöst kennzeichnen |
| `docs/context/projektwissen.md` | MODIFY | höchstens ein Absatz und das neue Argument |
| `docs/artifacts/fix-388-abmelden-unlesbar/` | CREATE | Screenshots hell/dunkel beider Hinweise (Test 15) |

Nicht geändert: `server/`, Vertrag, Rechtstext, Berechtigungen, `@Model`, CloudKit, `AccountState.init` (A2), `dropSession`.

### Estimated Changes

5 App-Dateien (Grenze 5), zusammen etwa +60 bis +70 Zeilen App-Code (Grenze 250).

## Side-Effects

- Neuer sichtbarer Text (zwei Hinweise); kein neuer Screen, keine neue Zeile.
- Die zwei Texte gehören zu `Localizable.strings`; die englische Datenschutzerklärung und der Rechtstext bleiben unverändert.
- Neues DEBUG-Argument; im Release-Build nicht vorhanden. Kein neuer Request, keine neue Datenart.
- Auf den Fehlerpfaden geht kein Request an den Dienst hinaus (außer dem späten Nachholen in Grenze 3).

## Test Plan

### Automated Tests (TDD RED)

Zuerst schreiben und rot belegen. Unit-Tests mit `InMemorySessionStore` für Sitzung und offene Abmeldungen und dem Test-Transport.
„Neustart“ heißt: ein neuer `AccountState` auf derselben Ablage.

- [ ] F388-T1: GIVEN angemeldet und das Lesen der Ablage wirft WHEN `signOut()` und das Leeren gelingt THEN `signedOut`, Ablage leer, 0 Requests, `lastProblem == nil`, und ein Neustart ist `signedOut`.
- [ ] F388-T2: GIVEN angemeldet mit gesetztem `lastSync`, Lesen und Leeren werfen WHEN `signOut()` THEN `signedIn`, `lastProblem == .signOutFailed`, 0 Requests, `lastSync` unverändert, und ein Neustart ist `signedIn` (passt zur Anzeige).
- [ ] F388-T3: GIVEN angemeldet, Token lesbar, das Leeren wirft WHEN `signOut()` THEN `signedIn`, `.signOutFailed`, 0 Requests, kein offener Abmelde-Eintrag übrig, `flushPendingLogouts()` sendet nichts, und ein Neustart ist `signedIn`.
- [ ] F388-T4: GIVEN wie T3, aber auch das Entfernen des offenen Eintrags scheitert WHEN `signOut()` THEN bleibt die App `signedIn` mit `.signOutFailed`, und das nächste `flushPendingLogouts()` sendet den Logout (hingenommene Grenze 3).
- [ ] F388-T5: GIVEN T2 oder T3 hat geendet WHEN ein zweiter `signOut()` ohne eingespielten Fehler läuft THEN `signedOut`, `lastProblem == nil`, und ein Neustart ist `signedOut`.
- [ ] F388-T6: GIVEN ein echter `KeychainSessionStore` mit eigenem Test-`service`, der Eintrag nach dem Anmelden unbrauchbar überschrieben (per `SecItemUpdate` mit Bytes, die kein UTF-8 sind, sodass `load()` `corruptData` wirft; eigener `service` wie in `testT10_RoundTripAgainstRealKeychain`) WHEN `signOut()` THEN ist der Eintrag weg und ein Neustart ist `signedOut`.
- [ ] F388-T7: GIVEN angemeldet mit gesetztem `lastSync`, das Lesen wirft WHEN `deleteAccount()` THEN `signedIn`, `.deleteFailed`, 0 Requests, Ablage unverändert, `lastSync` unverändert; ein zweiter Versuch ohne Fehler löscht mit genau einem Request.
- [ ] F388-T8 (Wächter, muss vor und nach der Änderung grün sein): GIVEN die Ablage hält wirklich kein Token WHEN `signOut()` oder `deleteAccount()` THEN `signedOut`, 0 Requests; GIVEN Löschen mit 204 oder 401 und scheiterndem Leeren THEN `signedOut` wie bisher; GIVEN Löschen mit 503 oder offline THEN `signedIn` mit `.retryLater` wie bisher.
- [ ] F388-T9: GIVEN `layout(status:problem:)` WHEN `.signOutFailed` oder `.deleteFailed` im Status `signedIn` THEN der eigene Hinweis mit sichtbaren Zeilen; GIVEN jeder andere Status THEN dieselbe Abbildung wie ohne Problem.
- [ ] F388-T10: GIVEN die Textliste der beiden `Localizable.strings` WHEN geprüft THEN stehen alle 24 Schlüssel mit dem wörtlichen deutschen und englischen Text, die zwei neuen so wie in der Tabelle oben.
- [ ] F388-T11: GIVEN `ClaudeService.account` im Debug-Weg WHEN das Argument `load` gesetzt ist THEN gelingt das erste Lesen und jedes weitere wirft dauerhaft; bei `clear` gelingt Lesen und jedes Leeren wirft; bei unbekanntem Wert und ohne Argument wirft nichts.
- [ ] F388-T12 (UI): GIVEN Debug-Dienst und `-claudeDebugStoreErrorForUITests clear` WHEN „Abmelden“ getippt wird THEN ist der Hinweistext für `signOutFailed` sichtbar, die Zeile „Mit Apple angemeldet“ bleibt, und es gibt keinen Apple-Knopf.
- [ ] F388-T13 (UI): GIVEN Debug-Dienst und `load` WHEN „Konto löschen“ bestätigt wird THEN ist der Hinweistext für `deleteFailed` sichtbar und die App weiter angemeldet; WHEN danach „Abmelden“ getippt wird THEN erscheinen der Apple-Knopf und der Einleitungstext.
- [ ] F388-T14: GIVEN ein Release-Build WHEN `strings` auf dem Binary läuft THEN kommt `claudeDebugStoreErrorForUITests` nicht vor.
- [ ] F388-T15 (Durchlauf im Simulator, Pflicht): GIVEN der committete Stand WHEN ein Nutzer in beiden Fehlerfällen abmeldet bzw. löscht THEN stimmen die Screenshots hell und dunkel beider Hinweise mit dem freigegebenen Entwurf überein; abgelegt unter `docs/artifacts/fix-388-abmelden-unlesbar/`.

Bestehende Tests: `testT11_DeleteAccountWhenClearFailsStillEndsSignedOut` bleibt unverändert grün. `testSignOutWithoutReadableTokenClearsLastSync`
(`ClaudeAccountSectionTests`) leert die Ablage ohne Fehler, ist also der Fall „Token wirklich nicht da“ und bleibt gültig.

## Acceptance Criteria

- **AC-1:** Given angemeldet und die Ablage ist nicht lesbar / When der Nutzer abmeldet und das Leeren gelingt / Then ist er abgemeldet, die Ablage leer, es geht kein Request hinaus, und ein Neustart bleibt abgemeldet.
  - Test: F388-T1, F388-T6
- **AC-2:** Given angemeldet und das Leeren der Ablage scheitert (Token lesbar oder nicht) / When der Nutzer abmeldet / Then bleibt er angemeldet mit dem Hinweis `signOutFailed`, `lastSync` bleibt, es geht kein Logout hinaus, und ein Neustart ist angemeldet wie die Anzeige.
  - Test: F388-T2, F388-T3, F388-T12
- **AC-3:** Given der Abmeldeversuch aus AC-2 mit lesbarem Token / When er endet / Then ist kein offener Abmelde-Eintrag zurückgeblieben, und scheitert dessen Entfernen, bleibt die App angemeldet mit Hinweis, und das nächste Nachholen sendet den Logout (hingenommene Grenze 3).
  - Test: F388-T3, F388-T4
- **AC-4:** Given der Hinweis `signOutFailed` steht / When ein zweiter Abmeldeversuch ohne Fehler gelingt / Then ist der Nutzer abgemeldet, der Hinweis weg, und ein Neustart bleibt abgemeldet.
  - Test: F388-T5, F388-T13
- **AC-5:** Given angemeldet und die Ablage ist nicht lesbar / When der Nutzer das Konto löscht / Then bleibt er angemeldet mit dem Hinweis `deleteFailed`, es geht kein Request hinaus, die Ablage und `lastSync` bleiben, und ein späterer Versuch ohne Fehler löscht mit genau einem Request.
  - Test: F388-T7, F388-T13
- **AC-6:** Given wirklich kein Token, Löschen mit 204 oder 401 und scheiterndem Leeren, oder Löschen mit 503 oder offline / When Abmelden bzw. Löschen läuft / Then verhält sich die App wie bisher (`signedOut` ohne Request, `signedOut`, `.retryLater`).
  - Test: F388-T8
- **AC-7:** Given `signOutFailed` oder `deleteFailed` / When der Abschnitt gezeichnet wird / Then erscheint der eigene Hinweis nur im Status `signedIn` (Zeilen sichtbar), `.retryLater` bleibt dem nicht erreichbaren Dienst vorbehalten, und die Texte stimmen wörtlich auf deutsch und englisch (24 Schlüssel).
  - Test: F388-T9, F388-T10, F388-T15
- **AC-8:** Given das Argument `-claudeDebugStoreErrorForUITests` / When es gesetzt oder ungültig ist / Then wirkt es nur im Debug-Weg dauerhaft wie beschrieben, und das Release-Binary enthält es nicht.
  - Test: F388-T11, F388-T14
- **AC-9:** Given ein Abmelde- oder Löschversuch mit gescheitertem Speicherzugriff / When die App danach „abgemeldet“ zeigt / Then wäre sie auch nach dem Neustart abgemeldet, ausgenommen der benannte Fall nach 204 oder 401 beim Kontolöschen mit scheiterndem Leeren (Grenze 1).
  - Test: F388-T1, F388-T2, F388-T3, F388-T5, F388-T6, F388-T7, F388-T8
- **AC-10:** Given die Änderung ist umgesetzt / When man Umfang und Rest vergleicht / Then sind es höchstens 5 App-Dateien und 250 Zeilen, `MAX_A2_LINES` ist mit Begründung angehoben, und `server/`, Vertrag, Rechtstext, Berechtigungen, `@Model`, CloudKit, `init` und `dropSession` sind unverändert.
  - Test: F388-T8, F388-T14

## Definition of Done

- Alle Tests F388-T1 bis F388-T14 grün, vorher rot belegt (Wächter T8 durchgehend grün); gesamte Unit-Suite, UI-Tests und CI grün.
- Durchlauf F388-T15 auf committetem Stand mit Screenshots hell/dunkel beider Hinweise unter `docs/artifacts/fix-388-abmelden-unlesbar/`, verglichen mit dem Entwurf.
- T10 und T11 in `claude-kontozustand.md` als abgelöst gekennzeichnet; `projektwissen.md` um höchstens einen Absatz und das neue Argument ergänzt.
- Issue #388 geschlossen, Nebenbefund `completeSignIn` bei Bedarf als eigenes Issue angelegt.

## Offene Grenzen

Siehe „Grenzen“ in der Lösung (Nr. 1 bis 4). Keine offenen Produktfragen.

## Architektur-Entscheidung (ADR)

- **ADR-Nr.:** keine
- **Rationale:** Setzt ADR 0001 um (das lokale Abmelden hängt nie von der Antwort des Dienstes ab) und stellt nur sicher, dass die App nie
  „abgemeldet“ zeigt, was es lokal nicht ist; derselbe Speicher, dasselbe Hinweismuster, Dienst und Vertrag unverändert.

## Changelog

- 2026-12-16: Erstfassung
