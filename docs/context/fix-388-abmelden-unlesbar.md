# Kontext: #388 Abmelden bei unlesbarer Sitzungsablage

Workflow `fix-388-abmelden-unlesbar`, Epic #279, Befund aus der Analyse von #353 (dort gemergt, PR #391).

## Problem

Wer sich abmeldet, während die App ihr Sitzungstoken nicht lesen kann (Schlüsselbund-Status wie -34018), sieht
„abgemeldet“. Das Token bleibt aber gespeichert und der Dienst erfährt nichts; beim nächsten Start ist die App wieder
angemeldet. Beim Kontolöschen ist die Wirkung schwerer: die App zeigt denselben abgemeldeten Zustand wie nach einer
erfolgreichen Löschung, obwohl kein Request hinausging.

## Betroffene Stellen

- `SmartCart/Claude/AccountState.swift`: `storedToken(in:)` macht aus jedem Lesefehler `nil`. Verwender: `init`,
  `signOut()`, `deleteAccount()`, `dropSession(_:)`. `clearStore()` protokolliert einen Löschfehler nur.
- `SmartCart/Claude/KeychainSessionStore.swift`: `load()` wirft `keychain(status)` oder `corruptData` (leer, kein UTF-8);
  `errSecItemNotFound` ist kein Fehler. `clear()` liest nicht, kann also trotz Lesefehler gelingen.
- `SmartCart/Claude/SessionStore.swift`: `InMemorySessionStore.failNext(load:save:clear:)` wirft je einmal.
- `SmartCart/Views/Settings/ClaudeAccountSection.swift`: `layout(status:problem:)` bildet `Problem` auf den Hinweis ab;
  einziger Fall heute `.retryLater` („Der Dienst ist gerade nicht erreichbar …“), der hier sachlich falsch wäre.
- Texte: `SmartCart/Resources/{de,en}.lproj/Localizable.strings` (`settings.claude.hint.*`).

## Tests, die das heutige Verhalten festschreiben

- `testT10_SignOutWithoutReadableTokenSendsNothing` (Lesefehler → `signedOut`, Neustart ungeprüft).
- `testT10_SignOutWhenClearFailsStillSignsOutAndSendsOneLogout` (Token bleibt liegen, Neustart ungeprüft).
- `testT11_DeleteAccountWithoutReadableTokenEndsSignedOutWithoutRequest`,
  `testT11_DeleteAccountWhenClearFailsStillEndsSignedOut`.

## Vorhandene Muster

- `withSession` trennt Lesefehler (`AccountError.sessionUnreadable`, Status bleibt) von „kein Token“ (`signedOut`).
- Regel „ein Lesefehler der Ablage heißt nie abgemeldet“: `docs/specs/services/claude-abschrift-senden.md`, Nr. 8.
- Offene Abmeldungen (`PendingLogouts`, #353) brauchen das Token; ohne lesbares Token ist kein Nachholen möglich.
- `AccountState.init` bildet einen Lesefehler auf `signedOut` ab (Entscheidung A2, `claude-kontozustand.md` T3).

## Risiken

1. Leeren ohne gelesenes Token verliert die Sitzung, ohne dass der Dienst je davon erfährt (Gerätezeile bleibt, #353).
2. Nur „bleibt angemeldet“ bei dauerhaft unbrauchbarem Eintrag (`corruptData`) sperrt den Nutzer für immer ein.
3. Neuer sichtbarer Text: Produktfrage an den Leitstand (w2A:p3), mit Vorschau hell/dunkel und Alternative.
4. `server/` bleibt unberührt (#389 läuft dort parallel).

## Vorgaben des Leitstands (2026-12-16, gelten für alle Phasen)

- Meldeadresse Leitstand Epic #279: `w2A:p3`. Jede Phase in einem Satz melden (`herdr agent prompt w2A:p3 "#388 …"`),
  den Abschluss ausdrücklich mit dem Wort ABSCHLUSS. Intake und Phase 1 sind gemeldet.
- Keine Rückfragen an Henning, Produktfragen an `w2A:p3`. Kommt mit der nächsten App-Version; #353 ist gemergt.
- `server/` nicht anfassen (#389 läuft parallel). Nichts auf Hennings Geräten, nichts in App Store Connect.
- Erst mergen, wenn alle CI-Jobs sichtbar grün sind; abgebrochene Jobs (Rechnermangel) selbst neu starten.
- Am Ende Worktree wegräumen und den eigenen Arbeitsbereich mit `herdr workspace close` schließen (geht das nicht, melden).
- In der Analyse entscheiden, ob Kontolöschen mit Lesefehler und der scheiternde `store.clear()` dazugehören.
- Vorschlag des Leitstands, keine Entscheidung: bei `corruptData` leeren (Token unbrauchbar, sonst käme der Nutzer nie
  heraus), bei anderen Lesefehlern `signedIn` bleiben mit sichtbarem Hinweis. Alternative: immer leeren versuchen.
  `settings.claude.hint.retryLater` passt nicht; ein neuer sichtbarer Text ist eine Produktfrage an `w2A:p3`, dazu die
  Vorschau-Regel beachten.
- Der Fehler ist noch nicht nachgestellt (nur gelesen).

## Zwischenstand Analyse (2026-12-16)

- Recherche: `SecItemDelete` darf gelingen, obwohl der Eintrag gerade nicht lesbar ist (Apple-Forum, Thread 788736: auf
  gesperrtem Gerät löscht es ohne Fehler, laut Apple gewollt). -34018 tritt im Feld vereinzelt und vorübergehend auf
  (Threads 64700, 4743). „Leeren trotz Lesefehler“ ist also ein echter Weg, keine Theorie.
- Tendenz: Abmelden versucht immer zu leeren (unabhängig von der Fehlerart); scheitert das, bleibt der Status und ein Hinweis
  erscheint. Kontolöschen mit Lesefehler: `signedIn` bleibt, Hinweis, kein „abgemeldet“.

## Analysis

**Typ:** Bug. **Nachgestellt** (2026-12-16, `docs/artifacts/fix-388-abmelden-unlesbar/nachstellung.txt`): Abmelden und Kontolöschen, je mit
Lesefehler und mit scheiterndem `clear()`: gezeigt `signedOut`, nach Neustart `signedIn`. Beim Lesefehler 0 Requests.

**Ursache:** `storedToken(in:)` macht aus dem Lesefehler `nil`; `signOut()`/`deleteAccount()` lesen das als „kein Token“ und setzen
`signedOut`, ohne `clear()` zu versuchen. `clearStore()` schluckt den Löschfehler.

**Entscheidung (Tech Lead):**
1. `signOut`, Token nicht lesbar (jede Fehlerart, auch `corruptData`): `clear()` versuchen. Gelingt es → `signedOut`, kein Request.
   Scheitert es → Status nicht zuweisen, `lastProblem = .signOutFailed`.
2. `signOut`, Token lesbar, `clear()` scheitert: Status nicht zuweisen, `.signOutFailed`, kein Logout, der eben geschriebene offene
   Eintrag wird entfernt (ohne `await` dazwischen). Reihenfolge Eintrag vor Leeren bleibt (F353-T9).
3. `deleteAccount`, Token nicht lesbar: `signedIn` bleibt, `.deleteFailed`, kein Request, kein `clear()` (sonst wäre das Konto nicht mehr
   löschbar). Wirklich fehlendes Token → weiter `signedOut`. Ausweg bei defektem Eintrag: abmelden, neu anmelden, löschen.
4. Unverändert: `init` (A2) sowie `deleteAccount` nach 204/401 und `dropSession` mit scheiterndem `clear()`.

**Verworfen:** nur bei `corruptData` leeren (Abmelden scheitert sonst auch dort, wo das Leeren gelänge); nur Abmelden ändern (der
schwerere Fall Löschen bliebe); sofortiger zweiter Leseversuch (kein Beleg, dass er bei -34018 hilft). Keine ADR betroffen; T10/T11 aus
`claude-kontozustand.md` werden in der neuen Spec abgelöst.

**Grenzen, in Spec und jeder Zusage nennen:**
- Nach 204/401 mit scheiterndem `clear()` zeigt ein Neustart `signedIn`, bis der erste Request 401 bekommt; das Token ist beim Dienst ungültig.
- Nr. 1: Der Dienst erfährt vom Abmelden nichts; Sitzung und Gerätezeile bleiben dort, bis die Sitzung abläuft.
- Nr. 2: Scheitert das Entfernen des offenen Eintrags, beendet das nächste Nachholen die Sitzung doch (gewollt harmlos, Test).

**Fallstrick:** `status` auf den Fehlerpfaden nie zuweisen, auch nicht auf denselben Wert (`didSet` von `lastSync`).

**Umfang:** 4 App-Dateien (`AccountState`, `ClaudeAccountSection`, zweimal `Localizable.strings`), ca. 35 Zeilen; `MAX_A2_LINES` anheben. Tests: T10
(zwei), T11 (Lesefehler) und `testSignOutWithoutReadableTokenClearsLastSync` prüfen/umschreiben, neu Neustart, Nr. 2, Layout, Texte. Risiko mittel.

**Nebenbefund, nicht Teil von #388:** `completeSignIn` übernimmt das neue Konto (`ledger.adopt`) vor `store.save`; scheitert das Speichern bei
noch liegendem altem Token, passen Liste und Konto nach Neustart nicht zusammen (Hypothese, nicht nachgestellt).

**Freigabe (PO, 2026-12-16, über den Leitstand):** Entwurf A, zwei Sätze unter dem Abschnitt, Wortlaut de/en im Freigabe-Kommentar an #388
und in `docs/artifacts/fix-388-abmelden-unlesbar/entwurf.html`. Verworfen: B (ein Satz), C (Meldung zum Wegtippen). Keine offenen Fragen.
Seit #389 (PR #396) räumt der Dienst Gerätezeilen ohne gültige Sitzung täglich auf; das begrenzt die zweite Grenze oben.
